/**
 * preview3d.js — Three.js 3D preview for the Map Editor.
 *
 * Renders the current map state (terrain tiles at correct heights + decorations
 * as real .glb models) into a WebGL canvas using Three.js.
 *
 * Public API:
 *   init(canvas, onStatusChange)  — call once, passing the <canvas> element.
 *   render(mapState)              — rebuild scene from map state.
 *   resize()                      — call when canvas container size changes.
 *   setProjectRoot(root)          — pass the FileSystemDirectoryHandle for the
 *                                   repo root so .glb + textures can be loaded.
 *
 * Coordinate system (matches Godot's arena):
 *   X → col  (east)   Y → height (up, HEIGHT_STEP=0.5/level)   Z → row (south)
 *
 * Texture notes:
 *   mini_arena GLBs reference an EXTERNAL "Textures/colormap.png" (sibling of
 *   the .glb in the pack directory).  GLTFLoader cannot follow a relative URI
 *   from a blob: URL, so we use a custom LoadingManager that intercepts those
 *   relative paths and resolves them through the FileSystem handle.
 *   nature_kit GLBs use embedded baseColorFactor only — no external textures.
 */

import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { DECORATION_PACK_DIRS } from "/map-editor/decoration_packs.js";
import { isWaterDecoration, makeWaterMesh, updateWater, WATER_Y_OFFSET } from "/map-editor/water-mesh.js";
import { applyRampSurfacePose, decorationFollowsRamp, rampSurfacePose } from "/map-editor/ramp-align.js";

// ---------------------------------------------------------------------------
// Constants — stay in sync with AGENTS.md / ProceduralTacticsArena
// ---------------------------------------------------------------------------

const TILE_SIZE   = 1.0;
const HEIGHT_STEP = 0.5;
const GAP_VALUE   = -1;
const FLOOR_BASELINE = -0.1;

const BASE_HEIGHT_COLORS = [
  new THREE.Color(0.30, 0.52, 0.46),
  new THREE.Color(0.42, 0.65, 0.59),
  new THREE.Color(0.54, 0.73, 0.68),
  new THREE.Color(0.65, 0.80, 0.75),
];

function tileColor(level) {
  if (level < BASE_HEIGHT_COLORS.length) return BASE_HEIGHT_COLORS[level].clone();
  const base  = BASE_HEIGHT_COLORS[BASE_HEIGHT_COLORS.length - 1].clone();
  const t     = Math.min(0.08 * (level - BASE_HEIGHT_COLORS.length + 1), 0.6);
  return base.lerp(new THREE.Color(1, 1, 1), t);
}


// ---------------------------------------------------------------------------
// Module state
// ---------------------------------------------------------------------------

let _renderer       = null;
let _scene          = null;
let _camera         = null;
let _controls       = null;
let _canvas         = null;
let _tileGroup      = null;
let _decoGroup      = null;
let _onStatus       = null;   // (msg: string) => void
let _projectRoot    = null;   // FileSystemDirectoryHandle
const _clock        = new THREE.Clock();

// GLB cache:  cacheKey → Promise<THREE.Group>
// Keyed by "pack/modelId".  Cleared when projectRoot changes.
const _glbCache = new Map();

// Texture blob-URL cache:  absolute res-like path → Promise<string|null>
// e.g. "assets/models/kenney_mini_arena/Textures/colormap.png" → blob:...
const _texCache = new Map();

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

export function init(canvas, onStatusChange) {
  _canvas   = canvas;
  _onStatus = onStatusChange || null;

  _renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
  _renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  _renderer.shadowMap.enabled = true;
  _renderer.shadowMap.type    = THREE.PCFSoftShadowMap;
  _renderer.outputColorSpace  = THREE.SRGBColorSpace;
  _setSize();

  _scene            = new THREE.Scene();
  _scene.background = new THREE.Color(0x1a1c22);
  _scene.fog        = new THREE.Fog(0x1a1c22, 40, 100);

  // Lighting
  _scene.add(new THREE.HemisphereLight(0xd0e8ff, 0x3a4830, 1.0));
  const sun = new THREE.DirectionalLight(0xfff4e0, 1.6);
  sun.position.set(10, 18, 8);
  sun.castShadow              = true;
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.camera.near      = 0.5;
  sun.shadow.camera.far       = 120;
  sun.shadow.camera.left      = sun.shadow.camera.bottom = -40;
  sun.shadow.camera.right     = sun.shadow.camera.top   =  40;
  _scene.add(sun);

  _camera = new THREE.PerspectiveCamera(50, _aspect(), 0.1, 300);
  _camera.position.set(5, 12, 18);

  _controls                   = new OrbitControls(_camera, canvas);
  _controls.enableDamping     = true;
  _controls.dampingFactor     = 0.08;
  _controls.minDistance       = 2;
  _controls.maxDistance       = 120;
  _controls.maxPolarAngle     = Math.PI * 0.48;
  _controls.screenSpacePanning = false;

  _tileGroup = new THREE.Group();
  _decoGroup = new THREE.Group();
  _scene.add(_tileGroup, _decoGroup);

  (function loop() {
    requestAnimationFrame(loop);
    updateWater(_clock.getElapsedTime());
    _controls.update();
    _renderer.render(_scene, _camera);
  })();
}

export function setProjectRoot(root) {
  _projectRoot = root;
  _glbCache.clear();
  _texCache.clear();
}

export function render(mapState) {
  if (!_renderer) return;

  _clearGroup(_tileGroup);
  _clearGroup(_decoGroup);

  const { rows, cols, terrain, decorations, ramps, walkways, gaps } = mapState;
  const rampByCell = new Map();
  if (ramps) {
    ramps.forEach((r) => rampByCell.set(`${r.row},${r.col}`, r));
  }
  const walkwayByCell = new Map();
  (walkways || []).forEach((w) => walkwayByCell.set(`${w.row},${w.col}`, w));
  const gapByCell = new Map();
  (gaps || []).forEach((g) => gapByCell.set(`${g.row},${g.col}`, true));

  const matByLevel = new Map();
  const walkwayMat = new THREE.MeshLambertMaterial({ color: 0xb88440, transparent: true, opacity: 0.55 });
  for (let row = 0; row < rows; row++) {
    for (let col = 0; col < cols; col++) {
      const v = terrain[row][col];
      const markedGap = v === GAP_VALUE || gapByCell.has(`${row},${col}`);
      if (markedGap && !rampByCell.has(`${row},${col}`) && !walkwayByCell.has(`${row},${col}`)) continue;

      const ramp = rampByCell.get(`${row},${col}`);
      if (ramp) {
        const avg = Math.round((ramp.from + ramp.to) / 2);
        if (!matByLevel.has(avg)) {
          matByLevel.set(avg, new THREE.MeshLambertMaterial({ color: tileColor(avg) }));
        }
        const geo = _makeRampGeometry(ramp.from, ramp.to, ramp.dir);
        const mesh = new THREE.Mesh(geo, matByLevel.get(avg));
        mesh.position.set(col, 0, row);
        mesh.receiveShadow = true;
        mesh.castShadow = true;
        _tileGroup.add(mesh);
        continue;
      }

      const walkway = walkwayByCell.get(`${row},${col}`);
      if (walkway) {
        const top = (Number(walkway.height) || 0) * HEIGHT_STEP;
        const deck = new THREE.Mesh(new THREE.BoxGeometry(TILE_SIZE * 0.92, 0.05, TILE_SIZE * 0.92), walkwayMat);
        deck.position.set(col, top + 0.03, row);
        deck.receiveShadow = true;
        _tileGroup.add(deck);
        continue;
      }

      if (!matByLevel.has(v)) {
        matByLevel.set(v, new THREE.MeshLambertMaterial({ color: tileColor(v) }));
      }
      const top = Math.max(0, v) * HEIGHT_STEP;
      const boxH = Math.max(top - FLOOR_BASELINE, 0.08);
      const mesh = new THREE.Mesh(
        new THREE.BoxGeometry(TILE_SIZE, boxH, TILE_SIZE),
        matByLevel.get(v)
      );
      mesh.position.set(col, FLOOR_BASELINE + boxH / 2, row);
      mesh.receiveShadow = true;
      _tileGroup.add(mesh);
    }
  }

  // ── Decorations ────────────────────────────────────────────────────────────
  if (decorations && decorations.length > 0) {
    const glbEntries = [];
    decorations.forEach((entry, index) => {
      const ramp   = ramps?.find((r) => r.row === entry.row && r.col === entry.col);
      const tv     = terrain[entry.row]?.[entry.col] ?? 0;
      const tileTop = ramp
        ? ((ramp.from + ramp.to) * HEIGHT_STEP) / 2
        : (tv === GAP_VALUE ? 0 : tv * HEIGHT_STEP);
      const lift = (Number(entry.elevation) || 0) * HEIGHT_STEP;
      let floorBias = 0;
      if (entry.layer === "floor" && !isWaterDecoration(entry)) {
        let n = 0;
        for (let i = 0; i < index; i++) {
          const other = decorations[i];
          if (other.row === entry.row && other.col === entry.col && other.layer === "floor" && !isWaterDecoration(other)) {
            n += 1;
          }
        }
        floorBias = 0.002 + n * 0.003;
      }
      if (isWaterDecoration(entry)) {
        const mesh = makeWaterMesh();
        mesh.position.set(entry.col + (Number(entry.nudge_e) || 0), tileTop + WATER_Y_OFFSET + lift, entry.row - (Number(entry.nudge_n) || 0));
        applyRampSurfacePose(
          mesh,
          rampSurfacePose(decorationFollowsRamp(entry, ramp) ? ramp : null, entry.rotation || 0, 1),
          true
        );
        _decoGroup.add(mesh);
        return;
      }
      glbEntries.push({ entry, tileTop: tileTop + lift + floorBias, ramp });
    });

    if (glbEntries.length === 0) {
      _setStatus("Ready.");
    } else if (!_projectRoot) {
      _setStatus("Load the project folder to see decoration models in 3D.");
    } else {
      let total = glbEntries.length;
      let done  = 0;
      _setStatus(`Loading ${total} decoration model(s)...`);

      glbEntries.forEach(({ entry, tileTop, ramp }) => {
        const pack     = entry.pack || "mini_arena";
        const packDir  = DECORATION_PACK_DIRS[pack] || DECORATION_PACK_DIRS.mini_arena;
        const cacheKey = `${pack}/${entry.model}`;

        _loadGlb(packDir, entry.model, cacheKey).then((template) => {
          if (template) {
            const clone = _deepClone(template);
            clone.position.set(entry.col + (Number(entry.nudge_e) || 0), tileTop, entry.row - (Number(entry.nudge_n) || 0));
            applyRampSurfacePose(
              clone,
              rampSurfacePose(decorationFollowsRamp(entry, ramp) ? ramp : null, entry.rotation || 0, Number(entry.scale) || 1)
            );
            clone.traverse((child) => {
              if (child.isMesh) {
                child.castShadow    = true;
                child.receiveShadow = true;
              }
            });
            _decoGroup.add(clone);
          }
        }).catch((err) => {
          console.warn("[preview3d] decoration load failed:", entry.model, err);
        }).finally(() => {
          done++;
          if (done >= total) _setStatus("Ready.");
        });
      });
    }
  } else {
    _setStatus("Ready.");
  }

  // ── Camera target ──────────────────────────────────────────────────────────
  const cx = (cols - 1) / 2;
  const cz = (rows - 1) / 2;
  const d  = Math.max(rows, cols);
  _controls.target.set(cx, 0, cz);
  _camera.position.set(cx, d * 1.1, cz + d * 1.2);
  _controls.update();
}

export function resize() {
  if (!_renderer || !_camera) return;
  _setSize();
  _camera.aspect = _aspect();
  _camera.updateProjectionMatrix();
}

// ---------------------------------------------------------------------------
// GLB loading with texture interception
// ---------------------------------------------------------------------------

/**
 * Load a GLB from the filesystem and return a THREE.Group template.
 * Uses a custom LoadingManager so that relative texture URIs (e.g.
 * "Textures/colormap.png" in mini_arena GLBs) are resolved through the
 * FileSystem handle rather than being fetched as HTTP URLs — which would
 * fail when the base URL is a blob:.
 */
function _loadGlb(packDir, modelId, cacheKey) {
  if (_glbCache.has(cacheKey)) return _glbCache.get(cacheKey);

  const promise = (async () => {
    if (!_projectRoot) return null;

    // ── Read the .glb file ───────────────────────────────────────────────────
    const glbPath  = `${packDir}/${modelId}.glb`.split("/");
    let   dir      = _projectRoot;
    try {
      for (const seg of glbPath.slice(0, -1)) {
        dir = await dir.getDirectoryHandle(seg, { create: false });
      }
      const fh  = await dir.getFileHandle(glbPath[glbPath.length - 1], { create: false });
      const file = await fh.getFile();
      const glbBlobUrl = URL.createObjectURL(file);

      // ── Build a LoadingManager that intercepts texture URIs ────────────────
      // When GLTFLoader tries to resolve a relative path like
      // "Textures/colormap.png" from the blob: base URL it produces a
      // path like "blob:<origin>/Textures/colormap.png" which doesn't exist.
      // We intercept it, read the real file from the FS handle, and return
      // a fresh blob URL.
      const manager = new THREE.LoadingManager();

      manager.setURLModifier((url) => {
        // Intercept relative texture paths like "Textures/colormap.png".
        // By the time this is called, _loadTexBlobUrl has already resolved
        // and stored the blob URL in _texCache synchronously below.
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

      // ── Pre-warm the texture cache before loading the GLB ─────────────────
      // This is the key fix: we eagerly fetch colormap.png so that by the
      // time GLTFLoader calls setURLModifier for the texture, the blob URL
      // is already in _texCache and can be returned synchronously.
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
            if (packDir && packDir.includes("kenney_nature_kit")) {
              gltf.scene.children.forEach((child) => {
                child.position.y += 0.05;
              });
            }
            resolve(gltf.scene);
          },
          undefined,
          (err) => {
            URL.revokeObjectURL(glbBlobUrl);
            console.warn(`[preview3d] GLTFLoader error for ${modelId}:`, err);
            reject(err);
          }
        );
      });

    } catch (err) {
      console.warn(`[preview3d] Could not read ${packDir}/${modelId}.glb:`, err);
      return null;
    }
  })();

  _glbCache.set(cacheKey, promise);
  return promise;
}

/**
 * Read a texture file from the FS handle and return a blob URL.
 * Returns null on any error (missing file, permission denied, etc.)
 */
async function _loadTexBlobUrl(relPath) {
  if (!_projectRoot) return null;
  try {
    const parts = relPath.split("/").filter(Boolean);
    let dir = _projectRoot;
    for (const seg of parts.slice(0, -1)) {
      dir = await dir.getDirectoryHandle(seg, { create: false });
    }
    const fh   = await dir.getFileHandle(parts[parts.length - 1], { create: false });
    const file = await fh.getFile();
    return URL.createObjectURL(file);
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function _setSize() {
  if (!_canvas) return;
  const w = _canvas.clientWidth  || _canvas.parentElement?.clientWidth  || 800;
  const h = _canvas.clientHeight || _canvas.parentElement?.clientHeight || 600;
  _renderer.setSize(w, h, false);
}

function _rampCornerYs(fromH, toH, dir) {
  const fromY = fromH * HEIGHT_STEP;
  const toY = toH * HEIGHT_STEP;
  if (dir === "east")  return { nw: fromY, ne: toY,   se: toY,   sw: fromY };
  if (dir === "west")  return { nw: toY,   ne: fromY, se: fromY, sw: toY };
  if (dir === "south") return { nw: fromY, ne: fromY, se: toY,   sw: toY };
  return { nw: toY, ne: toY, se: fromY, sw: fromY };
}

function _makeRampGeometry(fromH, toH, dir) {
  const hw = TILE_SIZE * 0.5;
  const ys = _rampCornerYs(fromH, toH, dir);
  const v = [
    -hw, 0, hw,   hw, 0, hw,   hw, 0, -hw,   -hw, 0, -hw,
    -hw, ys.sw, hw,   hw, ys.se, hw,   hw, ys.ne, -hw,   -hw, ys.nw, -hw,
  ];
  const idx = [
    4, 5, 6,  4, 6, 7,
    0, 2, 1,  0, 3, 2,
    3, 7, 6,  3, 6, 2,
    0, 1, 5,  0, 5, 4,
    0, 4, 7,  0, 7, 3,
    1, 2, 6,  1, 6, 5,
  ];
  const geo = new THREE.BufferGeometry();
  geo.setAttribute("position", new THREE.Float32BufferAttribute(v, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  return geo;
}

function _aspect() {
  const w = _canvas?.clientWidth  || 800;
  const h = _canvas?.clientHeight || 600;
  return w / h;
}

/**
 * Deep-clone a THREE.Group preserving materials (not disposing shared ones).
 * THREE's built-in clone() shares material references, which is fine for
 * rendering but means we must NOT dispose materials when clearing the group
 * if those materials are still referenced by the template in _glbCache.
 * This clone keeps the shared references — disposal is skipped for clones.
 */
function _deepClone(source) {
  return source.clone(true);
}

/**
 * Remove all children from a group.
 * Only disposes geometries — materials are shared with the _glbCache template
 * and must NOT be disposed here.
 */
function _clearGroup(group) {
  while (group.children.length > 0) {
    const child = group.children[0];
    group.remove(child);
    child.traverse((obj) => {
      if (obj.isMesh) {
        obj.geometry?.dispose();
        // Do NOT dispose materials — they may be shared with the cache template
      }
    });
  }
}

function _setStatus(msg) {
  if (_onStatus) _onStatus(msg);
}
