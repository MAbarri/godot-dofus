import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { DECORATION_PACK_DIRS } from "/map-editor/decoration_packs.js";
import { isWaterDecoration, makeWaterMesh, updateWater, WATER_Y_OFFSET } from "/map-editor/water-mesh.js";
import { applyRampSurfacePose, decorationFollowsRamp, rampSurfacePose } from "/map-editor/ramp-align.js";

const TILE_SIZE = 1.0;
const HEIGHT_STEP = 0.5;
const GAP_VALUE = -1;
const FLOOR_BASELINE = -0.1;
const NUDGE_MAX = 0.45;

function clampNudge(n) {
  const v = Number(n);
  if (!Number.isFinite(v)) return 0;
  return Math.max(-NUDGE_MAX, Math.min(NUDGE_MAX, v));
}

function decorationXZ(row, col, entry) {
  return {
    x: col + clampNudge(entry?.nudge_e),
    z: row - clampNudge(entry?.nudge_n),
  };
}

const BASE_HEIGHT_COLORS = [
  new THREE.Color(0.30, 0.52, 0.46),
  new THREE.Color(0.42, 0.65, 0.59),
  new THREE.Color(0.54, 0.73, 0.68),
  new THREE.Color(0.65, 0.80, 0.75),
];

function tileColor(level) {
  if (level < BASE_HEIGHT_COLORS.length) return BASE_HEIGHT_COLORS[level].clone();
  const base = BASE_HEIGHT_COLORS[BASE_HEIGHT_COLORS.length - 1].clone();
  const t = Math.min(0.08 * (level - BASE_HEIGHT_COLORS.length + 1), 0.6);
  return base.lerp(new THREE.Color(1, 1, 1), t);
}

function surfaceY(level) {
  return Math.max(0, level) * HEIGHT_STEP;
}

function rampSurfaceY(ramp) {
  return ((ramp.from + ramp.to) * HEIGHT_STEP) / 2;
}

let _renderer = null;
let _scene = null;
let _camera = null;
let _controls = null;
let _canvas = null;
let _tileGroup = null;
let _pickGroup = null;
let _hoverGroup = null;
let _markerGroup = null;
let _decoGroup = null;
let _gridHelper = null;
let _onStatus = null;
let _projectRoot = null;
let _lastDecoKey = "";
let _mapDecorations = [];
let _mapState = null;
let _fittedKey = "";

const _glbCache = new Map();
const _glbScenes = new Map();
const _texCache = new Map();
const _tileMats = new Map();
let _orbit = null;
const _clock = new THREE.Clock();
let _previewToken = 0;
let _lastPreviewKey = "";
const _ghostMats = new Map();
const _raycaster = new THREE.Raycaster();
const _pointer = new THREE.Vector2();

const _hoverMat = new THREE.MeshBasicMaterial({
  color: 0x5aa9e6,
  transparent: true,
  opacity: 0.35,
  depthWrite: false,
});
const _pickMat = new THREE.MeshBasicMaterial({
  transparent: true,
  opacity: 0,
  depthWrite: false,
  side: THREE.DoubleSide,
});
const _gapMat = new THREE.MeshLambertMaterial({
  color: 0x1a1c22,
  transparent: true,
  opacity: 0.35,
});
const _walkwayMat = new THREE.MeshLambertMaterial({
  color: 0xb88440,
  transparent: true,
  opacity: 0.55,
});
const _walkwayGhostMat = new THREE.MeshBasicMaterial({
  color: 0xe8b45a,
  transparent: true,
  opacity: 0.5,
  depthWrite: false,
});
const _blockedEdgeMat = new THREE.MeshLambertMaterial({
  color: 0xe05656,
  transparent: true,
  opacity: 0.85,
});
const _blockedEdgeGhostMat = new THREE.MeshBasicMaterial({
  color: 0xff6b6b,
  transparent: true,
  opacity: 0.7,
  depthWrite: false,
});
const _mobMat = new THREE.MeshLambertMaterial({ color: 0xc77dff });
const _npcMat = new THREE.MeshLambertMaterial({ color: 0x5a9be6 });
const _playerSpawnMat = new THREE.MeshLambertMaterial({ color: 0x4f8ef7 });
const _enemySpawnMat = new THREE.MeshLambertMaterial({ color: 0xf0555f });
const _lightMat = new THREE.MeshBasicMaterial({
  color: 0xffc266,
  side: THREE.DoubleSide,
  transparent: true,
  opacity: 0.92,
  depthWrite: false,
});

export function init(canvas, onStatusChange) {
  _canvas = canvas;
  _onStatus = onStatusChange || null;

  _renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
  _renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  _renderer.shadowMap.enabled = true;
  _renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  _renderer.outputColorSpace = THREE.SRGBColorSpace;
  _setSize();

  _scene = new THREE.Scene();
  _scene.background = new THREE.Color(0x1a1c22);
  _scene.fog = new THREE.Fog(0x1a1c22, 50, 120);

  _scene.add(new THREE.HemisphereLight(0xd0e8ff, 0x3a4830, 1.0));
  const sun = new THREE.DirectionalLight(0xfff4e0, 1.6);
  sun.position.set(10, 18, 8);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.camera.near = 0.5;
  sun.shadow.camera.far = 120;
  sun.shadow.camera.left = sun.shadow.camera.bottom = -40;
  sun.shadow.camera.right = sun.shadow.camera.top = 40;
  _scene.add(sun);

  _camera = new THREE.PerspectiveCamera(50, _aspect(), 0.1, 300);
  _camera.position.set(8, 14, 16);

  _controls = new OrbitControls(_camera, canvas);
  _controls.enableDamping = true;
  _controls.dampingFactor = 0.08;
  _controls.minDistance = 2;
  _controls.maxDistance = 140;
  _controls.maxPolarAngle = Math.PI * 0.49;
  _controls.screenSpacePanning = true;
  _controls.mouseButtons.LEFT = THREE.MOUSE.ROTATE;
  _controls.mouseButtons.MIDDLE = THREE.MOUSE.ROTATE;
  _controls.mouseButtons.RIGHT = THREE.MOUSE.PAN;

  _tileGroup = new THREE.Group();
  _pickGroup = new THREE.Group();
  _hoverGroup = new THREE.Group();
  _markerGroup = new THREE.Group();
  _decoGroup = new THREE.Group();
  _scene.add(_tileGroup, _pickGroup, _hoverGroup, _markerGroup, _decoGroup);

  (function loop() {
    requestAnimationFrame(loop);
    _applyOrbit(_clock.getDelta());
    updateWater(_clock.elapsedTime);
    _controls.update();
    _renderer.render(_scene, _camera);
  })();
}

export function orbitBy(degrees) {
  if (!_controls || !_camera) return;
  const extra = THREE.MathUtils.degToRad(degrees);
  if (_orbit) _orbit.remaining += extra;
  else _orbit = { remaining: extra, speed: THREE.MathUtils.degToRad(90) / 0.28 };
}

function _applyOrbit(delta) {
  if (!_orbit) return;
  const step = Math.sign(_orbit.remaining) * Math.min(Math.abs(_orbit.remaining), _orbit.speed * delta);
  const offset = _camera.position.clone().sub(_controls.target);
  offset.applyAxisAngle(new THREE.Vector3(0, 1, 0), step);
  _camera.position.copy(_controls.target).add(offset);
  _orbit.remaining -= step;
  if (Math.abs(_orbit.remaining) < 1e-4) _orbit = null;
}

export function setProjectRoot(root) {
  _projectRoot = root;
  _glbCache.clear();
  _texCache.clear();
  _lastDecoKey = "";
}

export function sync(mapState, opts = {}) {
  if (!_renderer) return;
  _mapState = mapState;
  _renderTiles(mapState);
  _renderMarkers(mapState);
  if (opts.decorations !== false) _renderDecorations(mapState);
  const fitKey = `${mapState.rows}x${mapState.cols}`;
  if (opts.refitCamera || fitKey !== _fittedKey) {
    _fitCamera(mapState);
    _fittedKey = fitKey;
  }
}

export function pickCell(clientX, clientY) {
  if (!_camera || !_canvas || !_pickGroup) return null;
  const rect = _canvas.getBoundingClientRect();
  if (rect.width <= 0 || rect.height <= 0) return null;
  _pointer.x = ((clientX - rect.left) / rect.width) * 2 - 1;
  _pointer.y = -((clientY - rect.top) / rect.height) * 2 + 1;
  _raycaster.setFromCamera(_pointer, _camera);
  const hits = _raycaster.intersectObjects(_pickGroup.children, false);
  if (!hits.length) return null;
  const data = hits[0].object.userData;
  const point = hits[0].point;
  return { row: data.row, col: data.col, x: point.x, z: point.z };
}

export function pickEdge(clientX, clientY) {
  if (!_camera || !_canvas || !_pickGroup || !_tileGroup || !_mapState) return null;
  const rect = _canvas.getBoundingClientRect();
  if (rect.width <= 0 || rect.height <= 0) return null;
  _pointer.x = ((clientX - rect.left) / rect.width) * 2 - 1;
  _pointer.y = -((clientY - rect.top) / rect.height) * 2 + 1;
  _raycaster.setFromCamera(_pointer, _camera);
  const hits = _raycaster.intersectObjects(_pickGroup.children.concat(_tileGroup.children), false);
  if (!hits.length) return null;
  const rows = _mapState.rows;
  const cols = _mapState.cols;
  let best = null;
  let bestScore = Infinity;
  for (const hit of hits) {
    const data = hit.object.userData || {};
    if (data.ghostGeo) continue;
    let row = data.row;
    let col = data.col;
    if (!Number.isInteger(row) || !Number.isInteger(col)) {
      col = Math.round(hit.point.x);
      row = Math.round(hit.point.z);
    }
    if (row < 0 || col < 0 || row >= rows || col >= cols) continue;
    if (data.dir === "north" || data.dir === "south" || data.dir === "east" || data.dir === "west") {
      const score = hit.distance * 0.002;
      if (score < bestScore) {
        bestScore = score;
        best = { row, col, dir: data.dir, x: hit.point.x, z: hit.point.z };
      }
      continue;
    }
    const dx = hit.point.x - col;
    const dz = hit.point.z - row;
    const sides = [
      { dir: "east", dist: Math.abs(0.5 - dx), interior: col + 1 < cols },
      { dir: "west", dist: Math.abs(0.5 + dx), interior: col - 1 >= 0 },
      { dir: "south", dist: Math.abs(0.5 - dz), interior: row + 1 < rows },
      { dir: "north", dist: Math.abs(0.5 + dz), interior: row - 1 >= 0 },
    ];
    const pool = sides.filter((s) => s.interior);
    if (!pool.length) continue;
    pool.sort((a, b) => a.dist - b.dist);
    const score = pool[0].dist + hit.distance * 0.002;
    if (score < bestScore) {
      bestScore = score;
      best = { row, col, dir: pool[0].dir, x: hit.point.x, z: hit.point.z };
    }
  }
  return best;
}

export function setToolPreview(preview) {
  if (!_hoverGroup) return;
  const key = preview && preview.cells && preview.cells.length ? JSON.stringify(preview) : "";
  if (key === _lastPreviewKey) return;
  _lastPreviewKey = key;
  _previewToken += 1;
  const token = _previewToken;
  _clearHover();
  if (!key) return;

  if (preview.kind === "decoration") {
    _setDecorationPreview(preview, token);
    return;
  }

  if (preview.kind === "walkway") {
    const height = Number(preview.height) || 0;
    const top = surfaceY(height);
    const boxH = Math.max(top - FLOOR_BASELINE, 0.12);
    preview.cells.forEach((cell) => {
      const column = new THREE.Mesh(
        new THREE.BoxGeometry(TILE_SIZE * 0.88, boxH, TILE_SIZE * 0.88),
        _walkwayGhostMat
      );
      column.userData.ghostGeo = true;
      column.position.set(cell.col, FLOOR_BASELINE + boxH / 2, cell.row);
      column.renderOrder = 3;
      _hoverGroup.add(column);
      const deck = new THREE.Mesh(new THREE.BoxGeometry(TILE_SIZE * 0.96, 0.08, TILE_SIZE * 0.96), _walkwayGhostMat);
      deck.userData.ghostGeo = true;
      deck.position.set(cell.col, top + 0.06, cell.row);
      deck.renderOrder = 4;
      _hoverGroup.add(deck);
    });
    return;
  }

  if (preview.kind === "blocked-edge") {
    preview.cells.forEach((cell) => {
      if (!cell.dir) return;
      _addEdgeWall(_hoverGroup, cell.row, cell.col, cell.dir, cell.y ?? 0, _blockedEdgeGhostMat, true);
    });
    return;
  }

  preview.cells.forEach((cell) => {
    if (preview.kind === "hover") {
      const mesh = new THREE.Mesh(new THREE.BoxGeometry(TILE_SIZE * 0.98, 0.06, TILE_SIZE * 0.98), _hoverMat);
      mesh.userData.ghostGeo = true;
      mesh.position.set(cell.col, (cell.y ?? 0) + 0.04, cell.row);
      _hoverGroup.add(mesh);
      return;
    }
    if (preview.kind === "gap" || preview.kind === "erase" || cell.gap) {
      const mesh = new THREE.Mesh(new THREE.BoxGeometry(TILE_SIZE * 0.98, 0.08, TILE_SIZE * 0.98), _ghostMat(null, true));
      mesh.userData.ghostGeo = true;
      mesh.position.set(cell.col, (cell.y ?? 0) + 0.05, cell.row);
      _hoverGroup.add(mesh);
      return;
    }
    const level = cell.level ?? preview.level ?? 0;
    const top = surfaceY(level);
    const boxH = Math.max(top - FLOOR_BASELINE, 0.08);
    const mesh = new THREE.Mesh(new THREE.BoxGeometry(TILE_SIZE * 1.04, boxH, TILE_SIZE * 1.04), _ghostMat(level, false));
    mesh.userData.ghostGeo = true;
    mesh.position.set(cell.col, FLOOR_BASELINE + boxH / 2, cell.row);
    mesh.renderOrder = 2;
    _hoverGroup.add(mesh);
  });
}

export function setHoverCells(cells) {
  setToolPreview({ kind: "hover", cells });
}

function _ghostMat(level, erase) {
  const key = erase ? "erase" : `h${level}`;
  if (_ghostMats.has(key)) return _ghostMats.get(key);
  const mat = new THREE.MeshBasicMaterial({
    color: erase ? new THREE.Color(0xb03a3a) : tileColor(level),
    transparent: true,
    opacity: erase ? 0.45 : 0.55,
    depthWrite: false,
    polygonOffset: true,
    polygonOffsetFactor: -2,
    polygonOffsetUnits: -2,
  });
  _ghostMats.set(key, mat);
  return mat;
}

function _previewDecoration(preview, cell) {
  return cell.decoration || preview.decoration || null;
}

function _setDecorationPreview(preview, token) {
  const items = preview.cells
    .map((cell) => ({ cell, deco: _previewDecoration(preview, cell) }))
    .filter((item) => item.deco);
  if (!items.length) return;

  items.forEach(({ cell, deco }) => {
    const placeholder = new THREE.Mesh(
      new THREE.BoxGeometry(0.7, 0.7, 0.7),
      _ghostMat(2, false)
    );
    placeholder.userData.ghostGeo = true;
    const xz = decorationXZ(cell.row, cell.col, deco);
    placeholder.position.set(xz.x, _previewY(cell, deco, 0.4), xz.z);
    _hoverGroup.add(placeholder);
  });

  const unique = [];
  const seen = new Set();
  items.forEach(({ deco }) => {
    const cacheKey = `${deco.pack}/${deco.model}`;
    if (seen.has(cacheKey)) return;
    seen.add(cacheKey);
    unique.push({ deco, cacheKey });
  });

  Promise.all(unique.map(({ deco, cacheKey }) => {
    if (isWaterDecoration(deco)) return Promise.resolve({ cacheKey, template: null, water: true });
    const ready = _glbScenes.get(cacheKey);
    if (ready) return Promise.resolve({ cacheKey, template: ready });
    const packDir = DECORATION_PACK_DIRS[deco.pack] || DECORATION_PACK_DIRS.mini_arena;
    return _loadGlb(packDir, deco.model, cacheKey).then((template) => ({ cacheKey, template }));
  })).then((loaded) => {
    if (token !== _previewToken) return;
    const templates = new Map(loaded.filter((entry) => entry.template).map((entry) => [entry.cacheKey, entry.template]));
    _clearHover();
    items.forEach(({ cell, deco }) => {
      if (isWaterDecoration(deco)) {
        const mesh = makeWaterMesh();
        const xz = decorationXZ(cell.row, cell.col, deco);
        mesh.position.set(xz.x, _previewY(cell, deco, WATER_Y_OFFSET), xz.z);
        applyRampSurfacePose(
          mesh,
          rampSurfacePose(_cellRamp(cell.row, cell.col, deco), deco.rotation || 0, 1),
          true
        );
        mesh.renderOrder = 3;
        _hoverGroup.add(mesh);
        return;
      }
      const template = templates.get(`${deco.pack}/${deco.model}`);
      if (template) _placeDecorationGhost(template, cell, deco);
    });
  }).catch(() => {});
}

function _placeDecorationGhost(template, cell, deco) {
  const rotation = deco?.rotation || 0;
  const scale = Number(deco?.scale) || 1;
  const clone = template.clone(true);
  const xz = decorationXZ(cell.row, cell.col, deco);
  clone.position.set(xz.x, _previewY(cell, deco), xz.z);
  applyRampSurfacePose(
    clone,
    rampSurfacePose(_cellRamp(cell.row, cell.col, deco), rotation, scale)
  );
  clone.traverse((child) => {
    if (!child.isMesh) return;
    const src = child.material;
    if (Array.isArray(src)) {
      child.material = src.map((m) => _ghostCloneMaterial(m));
    } else {
      child.material = _ghostCloneMaterial(src);
    }
    child.castShadow = false;
    child.receiveShadow = false;
    child.renderOrder = 3;
  });
  _hoverGroup.add(clone);
}

function _ghostCloneMaterial(src) {
  const mat = src ? src.clone() : new THREE.MeshBasicMaterial({ color: 0xe0a94e });
  mat.transparent = true;
  mat.opacity = 0.55;
  mat.depthWrite = false;
  mat.userData.ghostMat = true;
  return mat;
}

function _clearHover() {
  if (!_hoverGroup) return;
  while (_hoverGroup.children.length > 0) {
    const child = _hoverGroup.children[0];
    _hoverGroup.remove(child);
    child.traverse((obj) => {
      if (!obj.isMesh) return;
      if (obj.userData.ghostGeo) obj.geometry?.dispose();
      const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
      mats.forEach((m) => {
        if (m?.userData?.ghostMat) m.dispose();
      });
    });
  }
}

export function resize() {
  if (!_renderer || !_camera) return;
  _setSize();
  _camera.aspect = _aspect();
  _camera.updateProjectionMatrix();
}

function _renderTiles(mapState) {
  _clearGroup(_tileGroup, true);
  _clearGroup(_pickGroup, true);
  if (_gridHelper) {
    _scene.remove(_gridHelper);
    _gridHelper.geometry?.dispose();
    _gridHelper.material?.dispose?.();
    _gridHelper = null;
  }

  const { rows, cols, terrain, ramps, walkways } = mapState;
  const rampByCell = new Map();
  (ramps || []).forEach((r) => rampByCell.set(`${r.row},${r.col}`, r));
  const walkwayByCell = new Map();
  (walkways || []).forEach((w) => walkwayByCell.set(`${w.row},${w.col}`, w));
  const gapByCell = new Map();
  (mapState.gaps || []).forEach((g) => gapByCell.set(`${g.row},${g.col}`, true));

  _gridHelper = new THREE.GridHelper(Math.max(rows, cols), Math.max(rows, cols), 0x3a3d48, 0x2a2d36);
  _gridHelper.position.set((cols - 1) / 2, 0.001, (rows - 1) / 2);
  _scene.add(_gridHelper);

  const matByLevel = _tileMats;
  for (let row = 0; row < rows; row++) {
    for (let col = 0; col < cols; col++) {
      const ramp = rampByCell.get(`${row},${col}`);
      const v = terrain[row][col];
      let topY = 0;
      if (ramp) {
        const avg = Math.round((ramp.from + ramp.to) / 2);
        if (!matByLevel.has(`r${avg}`)) {
          matByLevel.set(`r${avg}`, new THREE.MeshLambertMaterial({ color: tileColor(avg) }));
        }
        const mesh = new THREE.Mesh(_makeRampGeometry(ramp.from, ramp.to, ramp.dir), matByLevel.get(`r${avg}`));
        mesh.position.set(col, 0, row);
        mesh.userData = { row, col };
        mesh.receiveShadow = true;
        mesh.castShadow = true;
        _tileGroup.add(mesh);
        topY = rampSurfaceY(ramp);
      } else if (v === GAP_VALUE || gapByCell.has(`${row},${col}`) || walkwayByCell.has(`${row},${col}`)) {
        const gap = new THREE.Mesh(new THREE.PlaneGeometry(TILE_SIZE * 0.96, TILE_SIZE * 0.96), _gapMat);
        gap.rotation.x = -Math.PI / 2;
        gap.position.set(col, 0.01, row);
        gap.userData = { row, col };
        _tileGroup.add(gap);
        const walkway = walkwayByCell.get(`${row},${col}`);
        if (walkway) {
          topY = surfaceY(Number(walkway.height) || 0);
          const deck = new THREE.Mesh(new THREE.BoxGeometry(TILE_SIZE * 0.92, 0.05, TILE_SIZE * 0.92), _walkwayMat);
          deck.position.set(col, topY + 0.03, row);
          deck.userData = { row, col };
          deck.receiveShadow = true;
          _tileGroup.add(deck);
        } else {
          topY = v === GAP_VALUE ? 0 : surfaceY(Math.max(0, v));
        }
      } else {
        if (!matByLevel.has(v)) {
          matByLevel.set(v, new THREE.MeshLambertMaterial({ color: tileColor(v) }));
        }
        const top = surfaceY(v);
        const boxH = Math.max(top - FLOOR_BASELINE, 0.08);
        const mesh = new THREE.Mesh(new THREE.BoxGeometry(TILE_SIZE, boxH, TILE_SIZE), matByLevel.get(v));
        mesh.position.set(col, FLOOR_BASELINE + boxH / 2, row);
        mesh.userData = { row, col };
        mesh.receiveShadow = true;
        mesh.castShadow = true;
        _tileGroup.add(mesh);
        topY = top;
      }

      const pick = new THREE.Mesh(new THREE.PlaneGeometry(TILE_SIZE, TILE_SIZE), _pickMat);
      pick.rotation.x = -Math.PI / 2;
      pick.position.set(col, topY + 0.02, row);
      pick.userData = { row, col };
      _pickGroup.add(pick);
    }
  }

  (mapState.blocked_edges || []).forEach((edge) => {
    if (!edge || typeof edge.dir !== "string") return;
    const y = _cellTop(mapState, edge.row, edge.col);
    _addEdgeWall(_tileGroup, edge.row, edge.col, edge.dir, y, _blockedEdgeMat, false);
    const n = _neighborCell(edge.row, edge.col, edge.dir);
    if (!n) return;
    const y2 = _cellTop(mapState, n.row, n.col);
    const opp = { north: "south", south: "north", east: "west", west: "east" }[edge.dir];
    _addEdgeWall(_tileGroup, n.row, n.col, opp, y2, _blockedEdgeMat, false);
  });
}

function _neighborCell(row, col, dir) {
  if (dir === "east") return { row, col: col + 1 };
  if (dir === "west") return { row, col: col - 1 };
  if (dir === "south") return { row: row + 1, col };
  if (dir === "north") return { row: row - 1, col };
  return null;
}

function _addEdgeWall(group, row, col, dir, y, mat, ghost) {
  const half = TILE_SIZE * 0.5;
  const thick = 0.09;
  const wallH = 0.62;
  let x = col;
  let z = row;
  let sx = TILE_SIZE * 0.94;
  let sz = thick;
  if (dir === "east") {
    x = col + half - thick * 0.5;
    sx = thick;
    sz = TILE_SIZE * 0.94;
  } else if (dir === "west") {
    x = col - half + thick * 0.5;
    sx = thick;
    sz = TILE_SIZE * 0.94;
  } else if (dir === "south") {
    z = row + half - thick * 0.5;
  } else if (dir === "north") {
    z = row - half + thick * 0.5;
  } else {
    return;
  }
  const mesh = new THREE.Mesh(new THREE.BoxGeometry(sx, wallH, sz), mat);
  mesh.userData = { row, col, dir, ghostGeo: ghost };
  mesh.position.set(x, y + wallH * 0.5 + 0.02, z);
  mesh.renderOrder = ghost ? 5 : 1;
  group.add(mesh);
}

function _renderMarkers(mapState) {
  _clearGroup(_markerGroup, true);
  const { terrain, ramps, mobs, npcs, combat_spawns, lights } = mapState;
  const rampByCell = new Map();
  (ramps || []).forEach((r) => rampByCell.set(`${r.row},${r.col}`, r));

  function yAt(row, col) {
    return _cellTop(mapState, row, col);
  }

  (mobs || []).forEach((mob) => {
    const mesh = new THREE.Mesh(new THREE.ConeGeometry(0.18, 0.55, 8), _mobMat);
    mesh.position.set(mob.col, yAt(mob.row, mob.col) + 0.45, mob.row);
    _markerGroup.add(mesh);
  });

  (npcs || []).forEach((npc) => {
    const mesh = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.16, 0.55, 10), _npcMat);
    mesh.position.set(npc.col, yAt(npc.row, npc.col) + 0.45, npc.row);
    _markerGroup.add(mesh);
  });

  (combat_spawns?.player || []).forEach((s, i) => {
    const mesh = new THREE.Mesh(new THREE.SphereGeometry(0.16, 12, 10), _playerSpawnMat);
    mesh.position.set(s.col, yAt(s.row, s.col) + 0.28, s.row);
    mesh.userData.slot = i;
    _markerGroup.add(mesh);
  });

  (combat_spawns?.enemy || []).forEach((s, i) => {
    const mesh = new THREE.Mesh(new THREE.SphereGeometry(0.16, 12, 10), _enemySpawnMat);
    mesh.position.set(s.col, yAt(s.row, s.col) + 0.28, s.row);
    mesh.userData.slot = i;
    _markerGroup.add(mesh);
  });

  (lights || []).forEach((light) => {
    const color = new THREE.Color(light.color || "#ff9e4d");
    const mat = _lightMat.clone();
    mat.color.copy(color);
    const mesh = new THREE.Mesh(new THREE.CircleGeometry(0.28, 20), mat);
    mesh.rotation.x = -Math.PI / 2;
    const lift = 1.15 + (Number(light.elevation) || 0);
    mesh.position.set(light.col, yAt(light.row, light.col) + lift, light.row);
    mesh.renderOrder = 6;
    _markerGroup.add(mesh);
  });
}

function _renderDecorations(mapState) {
  const decorations = mapState.decorations || [];
  _mapDecorations = decorations;
  const key = JSON.stringify(decorations);
  if (key === _lastDecoKey && _decoGroup.children.length === decorations.length) {
    _updateDecorationHeights(mapState);
    return;
  }
  _lastDecoKey = key;
  _clearGroup(_decoGroup, false);

  if (decorations.length === 0) {
    _setStatus("Ready.");
    return;
  }

  const glbEntries = [];
  decorations.forEach((entry) => {
    if (!isWaterDecoration(entry)) {
      glbEntries.push(entry);
      return;
    }
    const mesh = makeWaterMesh();
    mesh.userData.row = entry.row;
    mesh.userData.col = entry.col;
    mesh.userData.entry = entry;
    mesh.userData.water = true;
    const lift = _decorationLift(entry);
    mesh.userData.yOffset = WATER_Y_OFFSET + lift;
    const xz = decorationXZ(entry.row, entry.col, entry);
    mesh.position.set(xz.x, _cellDecorationBase(mapState, entry.row, entry.col) + WATER_Y_OFFSET + lift, xz.z);
    _applyDecorationPose(mesh, entry, mapState);
    _decoGroup.add(mesh);
  });

  if (glbEntries.length === 0) {
    _setStatus("Ready.");
    return;
  }
  if (!_projectRoot) {
    _setStatus("Load the project folder to see decoration models in 3D.");
    return;
  }

  let done = 0;
  const total = glbEntries.length;
  _setStatus(`Loading ${total} decoration model(s)...`);
  glbEntries.forEach((entry) => {
    const pack = entry.pack || "mini_arena";
    const packDir = DECORATION_PACK_DIRS[pack] || DECORATION_PACK_DIRS.mini_arena;
    const cacheKey = `${pack}/${entry.model}`;
    _loadGlb(packDir, entry.model, cacheKey).then((template) => {
      if (!template) return;
      const clone = template.clone(true);
      clone.userData.row = entry.row;
      clone.userData.col = entry.col;
      clone.userData.entry = entry;
      clone.userData.yOffset = _decorationLift(entry) + _floorBias(entry);
      const xz = decorationXZ(entry.row, entry.col, entry);
      clone.position.set(xz.x, _cellDecorationBase(mapState, entry.row, entry.col) + clone.userData.yOffset, xz.z);
      _applyDecorationPose(clone, entry, mapState);
      clone.traverse((child) => {
        if (child.isMesh) {
          child.castShadow = true;
          child.receiveShadow = true;
        }
      });
      _decoGroup.add(clone);
    }).catch((err) => {
      console.warn("[map-editor-3d] decoration load failed:", entry.model, err);
    }).finally(() => {
      done += 1;
      if (done >= total) _setStatus("Ready.");
    });
  });
}

function _updateDecorationHeights(mapState) {
  _decoGroup.children.forEach((clone) => {
    const entry = clone.userData.entry;
    const xz = decorationXZ(clone.userData.row, clone.userData.col, entry);
    clone.position.x = xz.x;
    clone.position.z = xz.z;
    clone.position.y = _cellDecorationBase(mapState, clone.userData.row, clone.userData.col) + (clone.userData.yOffset || 0);
    if (entry) {
      _applyDecorationPose(clone, entry, mapState);
    }
  });
}

function _applyDecorationPose(object, entry, mapState) {
  const ramp = _findRamp(mapState, entry.row, entry.col);
  applyRampSurfacePose(
    object,
    rampSurfacePose(decorationFollowsRamp(entry, ramp) ? ramp : null, entry.rotation || 0, Number(entry.scale) || 1),
    Boolean(object.userData.water) || isWaterDecoration(entry)
  );
}

function _findRamp(mapState, row, col) {
  return (mapState?.ramps || []).find((r) => r.row === row && r.col === col) || null;
}

function _cellRamp(row, col, entry) {
  const ramp = _findRamp(_mapState, row, col);
  return decorationFollowsRamp(entry, ramp) ? ramp : null;
}

function _decorationLift(entry) {
  const n = Number(entry?.elevation);
  return (Number.isFinite(n) ? n : 0) * HEIGHT_STEP;
}

function _floorBias(entry, cell) {
  if ((entry?.layer || "prop") !== "floor" || isWaterDecoration(entry)) return 0;
  const row = cell?.row ?? entry.row;
  const col = cell?.col ?? entry.col;
  let n = 0;
  for (const other of _mapDecorations) {
    if (other === entry) break;
    if (other.row === row && other.col === col && other.layer === "floor" && !isWaterDecoration(other)) {
      n += 1;
    }
  }
  return 0.002 + n * 0.003;
}

function _previewY(cell, decoration, extra = 0) {
  return (cell.y ?? 0) + extra + _decorationLift(decoration) + _floorBias(decoration, cell);
}

function _cellTop(mapState, row, col) {
  const walkway = (mapState.walkways || []).find((w) => w.row === row && w.col === col);
  if (walkway) return surfaceY(Number(walkway.height) || 0);
  const ramp = (mapState.ramps || []).find((r) => r.row === row && r.col === col);
  if (ramp) return rampSurfaceY(ramp);
  const v = mapState.terrain[row]?.[col];
  if (v === GAP_VALUE || v === undefined) return 0;
  return surfaceY(v);
}

function _cellDecorationBase(mapState, row, col) {
  const ramp = (mapState.ramps || []).find((r) => r.row === row && r.col === col);
  if (ramp) return rampSurfaceY(ramp);
  const v = mapState.terrain[row]?.[col];
  if (v === GAP_VALUE || v === undefined) return 0;
  return surfaceY(v);
}

function _fitCamera(mapState) {
  const cx = (mapState.cols - 1) / 2;
  const cz = (mapState.rows - 1) / 2;
  const d = Math.max(mapState.rows, mapState.cols, 6);
  _controls.target.set(cx, 0, cz);
  _camera.position.set(cx + d * 0.35, d * 1.05, cz + d * 1.15);
  _controls.update();
}

function _rampCornerYs(fromH, toH, dir) {
  const fromY = fromH * HEIGHT_STEP;
  const toY = toH * HEIGHT_STEP;
  if (dir === "east") return { nw: fromY, ne: toY, se: toY, sw: fromY };
  if (dir === "west") return { nw: toY, ne: fromY, se: fromY, sw: toY };
  if (dir === "south") return { nw: fromY, ne: fromY, se: toY, sw: toY };
  return { nw: toY, ne: toY, se: fromY, sw: fromY };
}

function _makeRampGeometry(fromH, toH, dir) {
  const hw = TILE_SIZE * 0.5;
  const ys = _rampCornerYs(fromH, toH, dir);
  const bot = FLOOR_BASELINE;
  const v = [
    -hw, bot, hw, hw, bot, hw, hw, bot, -hw, -hw, bot, -hw,
    -hw, ys.sw, hw, hw, ys.se, hw, hw, ys.ne, -hw, -hw, ys.nw, -hw,
  ];
  const idx = [
    4, 5, 6, 4, 6, 7,
    0, 2, 1, 0, 3, 2,
    3, 7, 6, 3, 6, 2,
    0, 1, 5, 0, 5, 4,
    0, 4, 7, 0, 7, 3,
    1, 2, 6, 1, 6, 5,
  ];
  const geo = new THREE.BufferGeometry();
  geo.setAttribute("position", new THREE.Float32BufferAttribute(v, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  return geo;
}

function _flattenNatureKitPivot(packDir, scene) {
  if (!packDir || !packDir.includes("kenney_nature_kit")) return;
  scene.children.forEach((child) => {
    child.position.y += 0.05;
  });
}

function _loadGlb(packDir, modelId, cacheKey) {
  if (_glbCache.has(cacheKey)) return _glbCache.get(cacheKey);
  const promise = (async () => {
    if (!_projectRoot) return null;
    const glbPath = `${packDir}/${modelId}.glb`.split("/");
    let dir = _projectRoot;
    try {
      for (const seg of glbPath.slice(0, -1)) {
        dir = await dir.getDirectoryHandle(seg, { create: false });
      }
      const fh = await dir.getFileHandle(glbPath[glbPath.length - 1], { create: false });
      const file = await fh.getFile();
      const glbBlobUrl = URL.createObjectURL(file);
      const manager = new THREE.LoadingManager();
      manager.setURLModifier((url) => {
        if (url.includes("Textures/") || url.includes("textures/")) {
          const match = url.match(/[Tt]extures\/([^/?#]+)/);
          if (match) {
            const texRelPath = `${packDir}/Textures/${match[1]}`;
            const cached = _texCache.get(texRelPath);
            if (cached) return cached;
          }
        }
        return url;
      });
      const colormapPath = `${packDir}/Textures/colormap.png`;
      if (!_texCache.has(colormapPath)) {
        const blobUrl = await _loadTexBlobUrl(colormapPath);
        if (blobUrl) _texCache.set(colormapPath, blobUrl);
      }
      return await new Promise((resolve, reject) => {
        const loader = new GLTFLoader(manager);
        loader.load(
          glbBlobUrl,
          (gltf) => {
            URL.revokeObjectURL(glbBlobUrl);
            _flattenNatureKitPivot(packDir, gltf.scene);
            _glbScenes.set(cacheKey, gltf.scene);
            resolve(gltf.scene);
          },
          undefined,
          (err) => {
            URL.revokeObjectURL(glbBlobUrl);
            reject(err);
          }
        );
      });
    } catch (err) {
      console.warn(`[map-editor-3d] Could not read ${packDir}/${modelId}.glb:`, err);
      return null;
    }
  })();
  _glbCache.set(cacheKey, promise);
  return promise;
}

async function _loadTexBlobUrl(relPath) {
  if (!_projectRoot) return null;
  try {
    const parts = relPath.split("/").filter(Boolean);
    let dir = _projectRoot;
    for (const seg of parts.slice(0, -1)) {
      dir = await dir.getDirectoryHandle(seg, { create: false });
    }
    const fh = await dir.getFileHandle(parts[parts.length - 1], { create: false });
    const file = await fh.getFile();
    return URL.createObjectURL(file);
  } catch (_) {
    return null;
  }
}

function _setSize() {
  if (!_canvas) return;
  const w = _canvas.clientWidth || _canvas.parentElement?.clientWidth || 800;
  const h = _canvas.clientHeight || _canvas.parentElement?.clientHeight || 600;
  _renderer.setSize(w, h, false);
}

function _aspect() {
  const w = _canvas?.clientWidth || 800;
  const h = _canvas?.clientHeight || 600;
  return w / h;
}

function _clearGroup(group, disposeGeo = true) {
  while (group.children.length > 0) {
    const child = group.children[0];
    group.remove(child);
    if (!disposeGeo) continue;
    child.traverse((obj) => {
      if (obj.isMesh) obj.geometry?.dispose();
    });
  }
}

function _setStatus(msg) {
  if (_onStatus) _onStatus(msg);
}
