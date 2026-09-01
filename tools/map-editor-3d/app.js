/**
 * Tactical RPG — Map Editor (Phase 1: terrain, Phase 2: combat spawn tiles,
 * Phase 3: mobs, Decorations: grid-snapped props/floor variety)
 *
 * Produces JSON matching the schema documented in
 * docs/features/context.md:
 *
 * {
 *   "coords": { "x": 0, "y": 0 },
 *   "level_min": 1, "level_max": 1,
 *   "rows": 10, "cols": 10,
 *   "terrain": [[0, 0, 1, ...], ...],
 *   "mobs": [ { "row":6, "col":6, "id":"mob_0", "roster": ["skeleton", ...] } ],
 *   "npcs": [ { "row":4, "col":4, "id":"npc_4_4", "name":"Innkeeper",
 *              "info":"Runs the inn.", "sprite":"res://...",
 *              "dialogue":["Welcome.", "Rooms are upstairs."] } ],
 *   "combat_spawns": {
 *     "player": [{"row":1,"col":1}, ...up to 8],
 *     "enemy":  [{"row":8,"col":8}, ...up to 8]
 *   },
 *   "decorations": [
 *     { "row":3, "col":4, "model":"floor-detail", "rotation":0, "layer":"floor", "pack":"mini_arena" },
 *     { "row":6, "col":6, "model":"statue", "rotation":90, "pack":"mini_arena" }
 *   ],
 *   "ramps": [
 *     { "row":5, "col":3, "dir":"east", "from":0, "to":2 }
 *   ]
 * }
 *
 * Two modes, same underlying map:
 * - Exploration mode: paint terrain (height brush / gap tool), place mobs
 *   (each with a roster of ≤ 8 enemy types, picked from enemy_types.json --
 *   the same enemy types that exist in the game, see
 *   data/models/world/stats/mob/*.tres -- kept in sync by hand for now), and
 *   place decorations (grid-snapped models from decoration_models.json).
 *   A decoration's "layer" is either "floor" (replaces the tile's default ground look) or
 *   "prop" (default -- an additive object, any number per cell). Whether a
 *   decoration blocks movement is entirely a consequence of the underlying
 *   terrain: place it on a Gap cell and it's an obstacle (no walkable tile
 *   exists there anyway); place it on a normal tile and it's pure decoration.
 * - Combat mode: terrain shown dimmed as reference; click to assign up to 8
 *   numbered player-spawn tiles and 8 numbered enemy-spawn tiles. This layout
 *   is bound to the map and reused for every fight that happens on it.
 */

// ES module imports — must be at top of file
import * as Scene3D from "/map-editor-3d/scene.js";
import { getProjectRoot, pickProjectRoot, resPathToBlobUrl } from "/shared/fs-store.js";
import { DECORATION_PACKS } from "/map-editor/decoration_packs.js";
import { isSquareMap, rotateMap } from "/map-editor/rotate-map.js";
import { attachNpcLookPicker } from "/map-editor/npc-look-picker.js";
import { LIGHT_PRESETS, LIGHT_LIFT_STEP, clampLightLift, makeLightEntry } from "/map-editor/light-presets.js";

// ---------------------------------------------------------------------------
// Constants — mirrors ProceduralTacticsArena.FLOOR_COLORS (procedural_arena.gd)
// ---------------------------------------------------------------------------

const GAP_VALUE = -1;
const MAX_SPAWNS_PER_SIDE = 8;
const MAX_MOB_ROSTER = 8;
const RAMP_DIRS = ["north", "south", "east", "west"];
const EDGE_DIRS = ["north", "south", "east", "west"];
const EDGE_OPPOSITE = { north: "south", south: "north", east: "west", west: "east" };
const RAMP_GLYPH = { north: "↑", south: "↓", east: "→", west: "←" };
const RAMP_GRADIENT = {
  north: "to top",
  south: "to bottom",
  east: "to right",
  west: "to left",
};

// Same base palette as Godot's FLOOR_COLORS (0..1 floats converted to 0..255).
const BASE_HEIGHT_COLORS = [
  [77, 133, 117],   // level 0 -- Color(0.30, 0.52, 0.46)
  [107, 166, 150],  // level 1 -- Color(0.42, 0.65, 0.59)
  [138, 186, 173],  // level 2 -- Color(0.54, 0.73, 0.68)
  [166, 204, 191],  // level 3 -- Color(0.65, 0.80, 0.75)
];

// Godot's ProceduralTacticsArena clamps any level beyond the last defined
// color to that last color. The editor instead keeps lightening further so
// very tall terrain stays visually distinguishable while painting -- this is
// purely a authoring-time convenience, it does not change exported data.
function heightColor(level) {
  if (level < BASE_HEIGHT_COLORS.length) {
    return BASE_HEIGHT_COLORS[level];
  }
  const base = BASE_HEIGHT_COLORS[BASE_HEIGHT_COLORS.length - 1];
  const extra = level - (BASE_HEIGHT_COLORS.length - 1);
  const t = Math.min(0.08 * extra, 0.6); // lighten towards white, capped
  return base.map((c) => Math.round(c + (255 - c) * t));
}

function rgbString([r, g, b]) {
  return `rgb(${r}, ${g}, ${b})`;
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

const state = {
  coords: { x: 0, y: 0 },
  rows: 10,
  cols: 10,
  level_min: 1,
  level_max: 1,
  terrain: [],
  mobs: [],
  npcs: [],
  combat_spawns: { player: [], enemy: [] },
  decorations: [],
  ramps: [],
  walkways: [],
  gaps: [],
  blocked_edges: [],
  lights: [],
};

let mode = "exploration"; // or "combat"
let currentTool = { type: "height", level: 0 };
let terrainLayer = { type: "height", level: 0 };
let decorationLayer = null;
let terrainSticky = false;
const EXCLUSIVE_TOOL_TYPES = new Set(["walkway", "blocked-edge", "ramp", "mob", "npc", "light", "player-spawn", "enemy-spawn"]);
const SETUPS_KEY = "me3d_setups";
const UI_KEY = "me3d_ui";
let rampToolDir = "auto"; // "auto" | "north" | "south" | "east" | "west"
let isPainting = false;
let paintButtonHeld = -1; // which mouse button started the current paint stroke
let enemyTypes = []; // loaded from enemy_types.json: [{id, label, ...}]
let npcSprites = []; // loaded from npc_sprites.json: [{id, label, sprite, icon}]
let activeMobCell = null; // {row, col} currently open in the mob panel, or null
let activeNpcCell = null; // {row, col} currently open in the npc panel, or null
let decorationModels = []; // loaded from decoration_models.json: [{id, label, category, pack, icon}]
let decorationToolRotation = 0;
let decorationToolElevation = 0;
let decorationToolScale = 1;
let decorationToolNudgeE = 0;
let decorationToolNudgeN = 0;
const NUDGE_MAX = 0.45;
let lightToolPreset = "torch";
let lightToolElevation = 0;
let walkwayToolHeight = 0;
let currentDecorationPack = "mini_arena"; // which pack's swatches are currently shown in the sidebar
let paintedDecorationCellsThisStroke = new Set();
let paintedEdgesThisStroke = new Set(); // "row,col" keys already painted this drag stroke (avoids stacking duplicate props)
let decorationMix = [];
let decorationMixBag = [];
let decorationMixScaleMin = 0.75;
let decorationMixScaleMax = 1.25;
const MIX_ROTATIONS = [0, 90, 180, 270];
let brushSize = 1;
let hoverCell = null;

function makeBlankTerrain(rows, cols, fill = 0) {
  return Array.from({ length: rows }, () => Array.from({ length: cols }, () => fill));
}

state.terrain = makeBlankTerrain(state.rows, state.cols);

// ---------------------------------------------------------------------------
// DOM refs
// ---------------------------------------------------------------------------

const el = {
  coordX: document.getElementById("coord-x"),
  coordY: document.getElementById("coord-y"),
  levelMin: document.getElementById("level-min"),
  levelMax: document.getElementById("level-max"),
  rowsInput: document.getElementById("rows-input"),
  colsInput: document.getElementById("cols-input"),
  resizeBtn: document.getElementById("resize-btn"),
  rotateCcwBtn: document.getElementById("rotate-ccw-btn"),
  rotateCwBtn: document.getElementById("rotate-cw-btn"),
  newBtn: document.getElementById("new-btn"),
  importBtn: document.getElementById("import-btn"),
  importFile: document.getElementById("import-file"),
  exportBtn: document.getElementById("export-btn"),
  heightSwatches: document.getElementById("height-swatches"),
  customLevelInput: document.getElementById("custom-level-input"),
  customLevelBtn: document.getElementById("custom-level-btn"),
  gapToolBtn: document.getElementById("gap-tool-btn"),
  walkwayToolBtn: document.getElementById("walkway-tool-btn"),
  walkwayHeightInput: document.getElementById("walkway-height-input"),
  blockedEdgeToolBtn: document.getElementById("blocked-edge-tool-btn"),
  brushSizeInput: document.getElementById("brush-size-input"),
  brushSizeButtons: document.getElementById("brush-size-buttons"),
  brushSizeLabel: document.getElementById("brush-size-label"),
  legendList: document.getElementById("legend-list"),
  currentToolLabel: document.getElementById("current-tool-label"),
  canvas: document.getElementById("editor3d-canvas"),
  previewLoadBtn: document.getElementById("preview-load-btn"),
  statusText: document.getElementById("status-text"),
  modeExplorationBtn: document.getElementById("mode-exploration-btn"),
  modeCombatBtn: document.getElementById("mode-combat-btn"),
  explorationTools: document.getElementById("exploration-tools"),
  combatTools: document.getElementById("combat-tools"),
  playerSpawnToolBtn: document.getElementById("player-spawn-tool-btn"),
  enemySpawnToolBtn: document.getElementById("enemy-spawn-tool-btn"),
  clearAllSpawnsBtn: document.getElementById("clear-all-spawns-btn"),
  playerSpawnCount: document.getElementById("player-spawn-count"),
  enemySpawnCount: document.getElementById("enemy-spawn-count"),
  mobToolBtn: document.getElementById("mob-tool-btn"),
  mobPanel: document.getElementById("mob-panel"),
  mobPanelCoords: document.getElementById("mob-panel-coords"),
  mobEnemyTypeSelect: document.getElementById("mob-enemy-type-select"),
  mobAddEnemyBtn: document.getElementById("mob-add-enemy-btn"),
  mobRosterList: document.getElementById("mob-roster-list"),
  mobRosterCount: document.getElementById("mob-roster-count"),
  mobRemoveBtn: document.getElementById("mob-remove-btn"),
  mobDoneBtn: document.getElementById("mob-done-btn"),
  npcToolBtn: document.getElementById("npc-tool-btn"),
  npcPanel: document.getElementById("npc-panel"),
  npcPanelCoords: document.getElementById("npc-panel-coords"),
  npcNameInput: document.getElementById("npc-name-input"),
  npcInfoInput: document.getElementById("npc-info-input"),
  npcSpriteSearch: document.getElementById("npc-sprite-search"),
  npcSpriteMenu: document.getElementById("npc-sprite-menu"),
  npcSpritePreview: document.getElementById("npc-sprite-preview"),
  npcStationaryInput: document.getElementById("npc-stationary-input"),
  npcDialogueList: document.getElementById("npc-dialogue-list"),
  npcAddLineBtn: document.getElementById("npc-add-line-btn"),
  npcRemoveBtn: document.getElementById("npc-remove-btn"),
  npcDoneBtn: document.getElementById("npc-done-btn"),
  lightToolBtn: document.getElementById("light-tool-btn"),
  lightPresetButtons: document.getElementById("light-preset-buttons"),
  lightElevationButtons: document.getElementById("light-elevation-buttons"),
  lightElevationLabel: document.getElementById("light-elevation-label"),
  floorSwatches: document.getElementById("floor-swatches"),
  propSwatches: document.getElementById("prop-swatches"),
  decorationMixBtn: document.getElementById("decoration-mix-btn"),
  decorationMixClearBtn: document.getElementById("decoration-mix-clear-btn"),
  decorationMixCount: document.getElementById("decoration-mix-count"),
  decorationMixScaleMin: document.getElementById("decoration-mix-scale-min"),
  decorationMixScaleMax: document.getElementById("decoration-mix-scale-max"),
  decorationEraserBtn: document.getElementById("decoration-eraser-btn"),
  decorationRotationButtons: document.getElementById("decoration-rotation-buttons"),
  decorationElevationButtons: document.getElementById("decoration-elevation-buttons"),
  decorationElevationLabel: document.getElementById("decoration-elevation-label"),
  decorationScaleButtons: document.getElementById("decoration-scale-buttons"),
  decorationScaleLabel: document.getElementById("decoration-scale-label"),
  decorationNudgeEButtons: document.getElementById("decoration-nudge-e-buttons"),
  decorationNudgeELabel: document.getElementById("decoration-nudge-e-label"),
  decorationNudgeNButtons: document.getElementById("decoration-nudge-n-buttons"),
  decorationNudgeNLabel: document.getElementById("decoration-nudge-n-label"),
  packToggle: document.getElementById("decoration-pack-toggle"),
  rampToolBtn: document.getElementById("ramp-tool-btn"),
  rampDirButtons: document.getElementById("ramp-dir-buttons"),
  raiseToolBtn: document.getElementById("raise-tool-btn"),
  lowerToolBtn: document.getElementById("lower-tool-btn"),
  setupNameInput: document.getElementById("setup-name-input"),
  setupSaveBtn: document.getElementById("setup-save-btn"),
  setupList: document.getElementById("setup-list"),
};

const npcLookPicker = attachNpcLookPicker({
  searchEl: el.npcSpriteSearch,
  menuEl: el.npcSpriteMenu,
  getItems: () => npcSprites,
  onSelect: (sprite) => updateActiveNpcSprite(sprite),
});

// ---------------------------------------------------------------------------
// Mode toggle
// ---------------------------------------------------------------------------

function setMode(newMode) {
  mode = newMode;
  el.modeExplorationBtn.classList.toggle("active", mode === "exploration");
  el.modeCombatBtn.classList.toggle("active", mode === "combat");
  el.explorationTools.hidden = mode !== "exploration";
  el.combatTools.hidden = mode !== "combat";

  if (mode === "exploration") {
    decorationLayer = null;
    terrainLayer = null;
    setTool({ type: "height", level: 0 });
    terrainSticky = false;
  } else {
    setTool({ type: "player-spawn" });
  }

  renderScene();
}

el.modeExplorationBtn.addEventListener("click", () => setMode("exploration"));
el.modeCombatBtn.addEventListener("click", () => setMode("combat"));

// ---------------------------------------------------------------------------
// Toolbar: height swatches + gap tool (exploration mode)
// ---------------------------------------------------------------------------

const QUICK_LEVELS = [0, 1, 2, 3, 4];

function buildToolbar() {
  el.heightSwatches.innerHTML = "";
  QUICK_LEVELS.forEach((level) => {
    const btn = document.createElement("button");
    btn.className = "tool-btn";
    btn.dataset.tool = "height";
    btn.dataset.level = String(level);
    btn.innerHTML = `<span class="swatch" style="background:${rgbString(heightColor(level))}"></span> Level ${level} <kbd>${level}</kbd>`;
    btn.addEventListener("click", () => setTool({ type: "height", level }));
    el.heightSwatches.appendChild(btn);
  });

  el.gapToolBtn.addEventListener("click", () => setTool({ type: "gap" }));
  el.walkwayToolBtn.addEventListener("click", () => setTool({ type: "walkway" }));
  el.blockedEdgeToolBtn.addEventListener("click", () => setTool({ type: "blocked-edge" }));
  el.walkwayHeightInput.addEventListener("input", () => {
    setWalkwayHeight((parseFloat(el.walkwayHeightInput.value) || 0) / 0.5, { keepInput: true });
  });
  el.walkwayHeightInput.addEventListener("change", () => {
    setWalkwayHeight((parseFloat(el.walkwayHeightInput.value) || 0) / 0.5);
  });
  el.raiseToolBtn.addEventListener("click", () => setTool({ type: "raise" }));
  el.lowerToolBtn.addEventListener("click", () => setTool({ type: "lower" }));
  el.brushSizeButtons.querySelectorAll("button").forEach((btn) => {
    btn.addEventListener("click", () => setBrushSize(parseInt(btn.dataset.size, 10)));
  });
  el.brushSizeInput.addEventListener("change", () => {
    setBrushSize(parseInt(el.brushSizeInput.value, 10) || 1);
  });
  el.rampToolBtn.addEventListener("click", () => setTool({ type: "ramp" }));
  el.rampDirButtons.querySelectorAll("button").forEach((btn) => {
    btn.addEventListener("click", () => {
      rampToolDir = btn.dataset.dir;
      el.rampDirButtons.querySelectorAll("button").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      if (currentTool.type === "ramp") updateToolLabel();
    });
  });

  el.customLevelBtn.addEventListener("click", () => {
    const level = Math.max(0, parseInt(el.customLevelInput.value, 10) || 0);
    setTool({ type: "height", level });
  });

  el.playerSpawnToolBtn.addEventListener("click", () => setTool({ type: "player-spawn" }));
  el.enemySpawnToolBtn.addEventListener("click", () => setTool({ type: "enemy-spawn" }));
  el.clearAllSpawnsBtn.addEventListener("click", clearAllSpawns);
  el.mobToolBtn.addEventListener("click", () => setTool({ type: "mob" }));
  el.npcToolBtn.addEventListener("click", () => setTool({ type: "npc" }));
  el.lightToolBtn.addEventListener("click", () => setTool({ type: "light" }));
  el.lightPresetButtons.querySelectorAll("button").forEach((btn) => {
    btn.addEventListener("click", () => setLightPreset(btn.dataset.preset));
  });
  el.lightElevationButtons.querySelectorAll("button").forEach((btn) => {
    btn.addEventListener("click", () => setLightElevation(parseFloat(btn.dataset.elevation)));
  });

  el.mobAddEnemyBtn.addEventListener("click", addEnemyToActiveMobRoster);
  el.mobRemoveBtn.addEventListener("click", removeActiveMob);
  el.mobDoneBtn.addEventListener("click", closeMobPanel);
  el.npcNameInput.addEventListener("input", () => updateActiveNpcField("name", el.npcNameInput.value));
  el.npcInfoInput.addEventListener("input", () => updateActiveNpcField("info", el.npcInfoInput.value));
  el.npcStationaryInput.addEventListener("change", () => updateActiveNpcField("stationary", el.npcStationaryInput.checked));
  el.npcAddLineBtn.addEventListener("click", addNpcDialogueLine);
  el.npcRemoveBtn.addEventListener("click", removeActiveNpc);
  el.npcDoneBtn.addEventListener("click", closeNpcPanel);

  el.decorationMixBtn.addEventListener("click", () => setTool({ type: "decoration-mix" }));
  el.decorationMixClearBtn.addEventListener("click", clearDecorationMix);
  el.setupSaveBtn.addEventListener("click", saveCurrentSetup);
  el.setupNameInput.addEventListener("keydown", (e) => {
    if (e.key === "Enter") {
      e.preventDefault();
      saveCurrentSetup();
    }
  });
  el.decorationMixScaleMin.addEventListener("change", () => setDecorationMixScaleRange(el.decorationMixScaleMin.value, decorationMixScaleMax));
  el.decorationMixScaleMax.addEventListener("change", () => setDecorationMixScaleRange(decorationMixScaleMin, el.decorationMixScaleMax.value));
  el.decorationEraserBtn.addEventListener("click", () => setTool({ type: "decoration-erase" }));
  setupRotationButtons(el.decorationRotationButtons, (deg) => {
    decorationToolRotation = deg;
    refreshBrushPreview();
  });
  setupElevationButtons(el.decorationElevationButtons, setDecorationElevation);
  setupScaleButtons(el.decorationScaleButtons, setDecorationScale);
  setupNudgeButtons(el.decorationNudgeEButtons, (v, step) => {
    setDecorationNudgeE(step ? decorationToolNudgeE + v : v);
  });
  setupNudgeButtons(el.decorationNudgeNButtons, (v, step) => {
    setDecorationNudgeN(step ? decorationToolNudgeN + v : v);
  });

  buildDecorationPackToggle();

  buildLegend();
  refreshToolButtons();
}

// ---------------------------------------------------------------------------
// Rotation button group (shared by every decoration painted)
// ---------------------------------------------------------------------------

function setupRotationButtons(container, onChange) {
  const buttons = [...container.querySelectorAll("button")];
  buttons.forEach((btn) => {
    btn.addEventListener("click", () => {
      buttons.forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      onChange(parseInt(btn.dataset.rotation, 10));
    });
  });
}

function setupElevationButtons(container, onChange) {
  const buttons = [...container.querySelectorAll("button")];
  buttons.forEach((btn) => {
    btn.addEventListener("click", () => {
      onChange(parseInt(btn.dataset.elevation, 10));
    });
  });
}

function setupScaleButtons(container, onChange) {
  const buttons = [...container.querySelectorAll("button")];
  buttons.forEach((btn) => {
    btn.addEventListener("click", () => {
      onChange(parseFloat(btn.dataset.scale));
    });
  });
}

function setupNudgeButtons(container, onChange) {
  const buttons = [...container.querySelectorAll("button")];
  buttons.forEach((btn) => {
    btn.addEventListener("click", () => {
      if (btn.dataset.nudgeStep !== undefined) {
        onChange(parseFloat(btn.dataset.nudgeStep), true);
        return;
      }
      onChange(parseFloat(btn.dataset.nudge), false);
    });
  });
}

// ---------------------------------------------------------------------------
// Enemy type manifest (mirrors data/models/world/stats/mob/*.tres -- see
// enemy_types.json, kept in sync by hand)
// ---------------------------------------------------------------------------

async function loadEnemyTypes() {
  try {
    const res = await fetch("/map-editor/enemy_types.json");
    enemyTypes = await res.json();
  } catch (err) {
    console.error("Failed to load enemy_types.json", err);
    enemyTypes = [];
  }

  el.mobEnemyTypeSelect.innerHTML = "";
  enemyTypes.forEach((type) => {
    const opt = document.createElement("option");
    opt.value = type.id;
    opt.textContent = type.label;
    el.mobEnemyTypeSelect.appendChild(opt);
  });
}

async function loadNpcSprites() {
  try {
    const res = await fetch("/map-editor/npc_sprites.json");
    npcSprites = await res.json();
  } catch (err) {
    console.error("Failed to load npc_sprites.json", err);
    npcSprites = [];
  }
  mergeEnemyLooks();
  npcLookPicker.refresh();
}

function mergeEnemyLooks() {
  const seen = new Set(npcSprites.map((t) => t.sprite));
  enemyTypes.forEach((type) => {
    if (!type.sprite || seen.has(type.sprite)) return;
    npcSprites.push({
      id: `mob_${type.id}`,
      label: type.label,
      group: "Mobs",
      sprite: type.sprite,
      icon: type.icon,
    });
    seen.add(type.sprite);
  });
}

let npcPreviewUrl = null;

async function refreshNpcSpritePreview(sprite) {
  if (npcPreviewUrl) {
    URL.revokeObjectURL(npcPreviewUrl);
    npcPreviewUrl = null;
  }
  const img = el.npcSpritePreview;
  if (!img) return;
  const blobUrl = await resPathToBlobUrl(sprite);
  if (blobUrl) {
    npcPreviewUrl = blobUrl;
    img.src = blobUrl;
    img.hidden = false;
    return;
  }
  const type = npcSprites.find((t) => t.sprite === sprite);
  img.src = type?.icon || "";
  img.hidden = !type?.icon;
}

// ---------------------------------------------------------------------------
// Decoration model manifest (mirrors the Kenney "Mini Arena" kit imported into
// res://assets/models/kenney_mini_arena/ -- see decoration_models.json)
// ---------------------------------------------------------------------------

async function loadDecorationModels() {
  try {
    const res = await fetch("/map-editor/decoration_models.json");
    decorationModels = await res.json();
  } catch (err) {
    console.error("Failed to load decoration_models.json", err);
    decorationModels = [];
  }

  refreshDecorationSwatches();
}

// Rebuilds the Floor/Prop swatch grids from whichever pack is currently selected
// (see the "Mini Arena" / "Nature Kit" toggle above them).
function refreshDecorationSwatches() {
  const inCurrentPack = decorationModels.filter((m) => m.pack === currentDecorationPack);
  buildDecorationSwatches(el.floorSwatches, inCurrentPack.filter((m) => m.category === "floor"));
  buildDecorationSwatches(el.propSwatches, inCurrentPack.filter((m) => m.category === "prop"));
  refreshMixSwatchMarks();
}

function setDecorationPack(pack) {
  currentDecorationPack = pack;
  el.packToggle.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", btn.dataset.pack === pack);
  });
  refreshDecorationSwatches();
}

function buildDecorationPackToggle() {
  el.packToggle.innerHTML = "";
  DECORATION_PACKS.forEach((pack) => {
    const btn = document.createElement("button");
    btn.className = "mode-btn";
    btn.dataset.pack = pack.id;
    btn.textContent = pack.label;
    if (pack.id === currentDecorationPack) btn.classList.add("active");
    btn.addEventListener("click", () => setDecorationPack(pack.id));
    el.packToggle.appendChild(btn);
  });
}

// Builds one icon-button "swatch" per decoration model, exactly like the terrain height
// swatches -- clicking one selects it as the current paint brush.
function buildDecorationSwatches(container, models) {
  container.innerHTML = "";
  models.forEach((model) => {
    const btn = document.createElement("button");
    btn.className = "decoration-swatch-btn";
    btn.dataset.tool = "decoration";
    btn.dataset.model = model.id;
    btn.dataset.pack = model.pack;
    btn.title = model.label;
    btn.innerHTML = `<img src="/map-editor/${model.icon}" alt="${model.label}">`;
    btn.addEventListener("click", () => {
      if (decorationLayer?.type === "decoration-mix") {
        toggleDecorationMix(model);
        return;
      }
      setTool({ type: "decoration", model: model.id, category: model.category, pack: model.pack });
    });
    container.appendChild(btn);
  });
}

function buildLegend() {
  el.legendList.innerHTML = "";
  QUICK_LEVELS.forEach((level) => {
    const li = document.createElement("li");
    li.innerHTML = `<span class="swatch" style="background:${rgbString(heightColor(level))}"></span> Level ${level} (y = ${(level * 0.5).toFixed(1)}m)`;
    el.legendList.appendChild(li);
  });
  const gapLi = document.createElement("li");
  gapLi.innerHTML = `<span class="swatch gap-pattern"></span> Gap (no tile)`;
  el.legendList.appendChild(gapLi);
  const rampLi = document.createElement("li");
  rampLi.innerHTML = `<span class="swatch ramp-swatch"></span> Ramp (full cell between two flats)`;
  el.legendList.appendChild(rampLi);
  const walkLi = document.createElement("li");
  walkLi.innerHTML = `<span class="swatch walkway-swatch"></span> Walkable gap (bridge tile)`;
  el.legendList.appendChild(walkLi);
  const edgeLi = document.createElement("li");
  edgeLi.innerHTML = `<span class="swatch blocked-edge-swatch"></span> Blocked edge`;
  el.legendList.appendChild(edgeLi);
  const npcLi = document.createElement("li");
  npcLi.innerHTML = `<span class="swatch npc-swatch"></span> NPC (talk)`;
  el.legendList.appendChild(npcLi);
}

function isTerrainTool(tool) {
  return !!tool && (tool.type === "height" || tool.type === "gap" || tool.type === "raise" || tool.type === "lower");
}

function isDecorationTool(tool) {
  return !!tool && (tool.type === "decoration" || tool.type === "decoration-mix" || tool.type === "decoration-erase");
}

function isExclusiveTool(tool) {
  return !!tool && EXCLUSIVE_TOOL_TYPES.has(tool.type);
}

function sameTool(a, b) {
  if (!a || !b || a.type !== b.type) return false;
  if (a.type === "height") return a.level === b.level;
  if (a.type === "decoration") return a.model === b.model && a.pack === b.pack;
  return true;
}

function cloneTool(tool) {
  return tool ? { ...tool } : null;
}

function describeTerrain(tool) {
  if (!tool) return "";
  if (tool.type === "gap") return "gap";
  if (tool.type === "raise") return "raise +1";
  if (tool.type === "lower") return "lower −1";
  if (tool.type === "height") return `level ${tool.level}`;
  return tool.type;
}

function describeDecoration(tool) {
  if (!tool) return "";
  if (tool.type === "decoration-mix") return decorationMixLabel();
  if (tool.type === "decoration-erase") return "decoration eraser";
  if (tool.type === "decoration") {
    const model = findDecorationModel(tool.model, tool.pack);
    return decorationSingleLabel(model ? model.label : tool.model);
  }
  return tool.type;
}

function updateToolLabel() {
  const t = currentTool?.type;
  if (t === "walkway") {
    el.currentToolLabel.textContent = walkwayToolLabel();
    return;
  }
  if (t === "blocked-edge") {
    el.currentToolLabel.textContent = "block edge";
    return;
  }
  if (t === "ramp") {
    el.currentToolLabel.textContent = rampToolLabel();
    return;
  }
  if (t === "player-spawn") {
    el.currentToolLabel.textContent = "player spawn";
    return;
  }
  if (t === "enemy-spawn") {
    el.currentToolLabel.textContent = "enemy spawn";
    return;
  }
  if (t === "mob") {
    el.currentToolLabel.textContent = "place / edit mob";
    return;
  }
  if (t === "npc") {
    el.currentToolLabel.textContent = "place / edit npc";
    return;
  }
  if (t === "light") {
    el.currentToolLabel.textContent = `light: ${LIGHT_PRESETS[lightToolPreset]?.label || lightToolPreset} · ${lightLiftLabel()}`;
    return;
  }
  const parts = [];
  if (terrainLayer) parts.push(describeTerrain(terrainLayer));
  if (decorationLayer) parts.push(describeDecoration(decorationLayer));
  el.currentToolLabel.textContent = parts.join(" + ") || describeTerrain({ type: "height", level: 0 });
}

function setTool(tool) {
  if (mode === "combat" || isExclusiveTool(tool)) {
    currentTool = tool;
    refreshAfterToolChange();
    return;
  }
  if (isTerrainTool(tool)) {
    terrainSticky = true;
    if (sameTool(terrainLayer, tool) && decorationLayer) {
      terrainLayer = null;
      terrainSticky = false;
      currentTool = decorationLayer;
    } else {
      terrainLayer = cloneTool(tool);
      currentTool = tool;
    }
  } else if (isDecorationTool(tool)) {
    if (!terrainSticky) terrainLayer = null;
    if (sameTool(decorationLayer, tool) && terrainLayer) {
      decorationLayer = null;
      currentTool = terrainLayer;
    } else {
      decorationLayer = cloneTool(tool);
      currentTool = tool;
    }
  } else {
    currentTool = tool;
  }
  refreshAfterToolChange();
}

function refreshAfterToolChange() {
  refreshToolButtons();
  updateToolLabel();
  if (currentTool.type !== "mob") closeMobPanel();
  if (currentTool.type !== "npc") closeNpcPanel();
  refreshBrushPreview();
}

function setBrushSize(n) {
  brushSize = Math.max(1, Math.min(9, n || 1));
  el.brushSizeInput.value = String(brushSize);
  el.brushSizeLabel.textContent = `${brushSize}×${brushSize}`;
  el.brushSizeButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", parseInt(btn.dataset.size, 10) === brushSize);
  });
  refreshBrushPreview();
}

function usesAreaBrush() {
  const t = currentTool.type;
  if (t === "ramp" || t === "mob" || t === "npc" || t === "blocked-edge" || t === "player-spawn" || t === "enemy-spawn") return false;
  if (t === "walkway" || t === "light") return true;
  return true;
}

function forEachBrushCell(row, col, fn) {
  if (!usesAreaBrush() || brushSize <= 1) {
    fn(row, col);
    return;
  }
  const r0 = row - Math.floor((brushSize - 1) / 2);
  const c0 = col - Math.floor((brushSize - 1) / 2);
  for (let r = r0; r < r0 + brushSize; r++) {
    for (let c = c0; c < c0 + brushSize; c++) {
      if (r >= 0 && c >= 0 && r < state.rows && c < state.cols) fn(r, c);
    }
  }
}

function clearBrushPreview() {
  Scene3D.setToolPreview(null);
}

function refreshBrushPreview() {
  if (!hoverCell || mode !== "exploration") {
    Scene3D.setToolPreview(null);
    return;
  }
  if (isExclusiveTool(currentTool)) {
    refreshExclusivePreview();
    return;
  }
  const deco = decorationLayer;
  const terrain = terrainLayer;
  const kind = deco?.type || terrain?.type || currentTool.type;
  const cells = [];
  forEachBrushCell(hoverCell.row, hoverCell.col, (r, c) => {
    const cell = { row: r, col: c, y: predictedPaintY(r, c, terrain, deco) };
    if (terrain?.type === "raise") {
      const v = state.terrain[r][c];
      cell.level = v === GAP_VALUE ? 0 : v + 1;
    } else if (terrain?.type === "lower") {
      const v = state.terrain[r][c];
      if (v === GAP_VALUE || v <= 0) cell.gap = true;
      else cell.level = v - 1;
    } else if (terrain?.type === "height") {
      cell.level = terrain.level;
    } else if (terrain?.type === "gap") {
      cell.gap = true;
    }
    cells.push(cell);
  });

  if (deco?.type === "decoration") {
    Scene3D.setToolPreview({
      kind: "decoration",
      cells,
      decoration: {
        model: deco.model,
        pack: deco.pack,
        rotation: decorationToolRotation,
        elevation: decorationToolElevation,
        scale: decorationToolScale,
        nudge_e: decorationToolNudgeE,
        nudge_n: decorationToolNudgeN,
        layer: deco.category === "floor" ? "floor" : "prop",
      },
    });
    return;
  }
  if (deco?.type === "decoration-mix") {
    if (!decorationMix.length) {
      Scene3D.setToolPreview({ kind: terrain?.type === "gap" ? "gap" : "hover", cells });
      return;
    }
    cells.forEach((cell) => {
      cell.decoration = mixPreviewDecoration(cell.row, cell.col);
    });
    Scene3D.setToolPreview({
      kind: "decoration",
      cells,
      decoration: cells[0]?.decoration || null,
    });
    return;
  }
  if (deco?.type === "decoration-erase") {
    Scene3D.setToolPreview({ kind: "erase", cells });
    return;
  }
  if (terrain?.type === "gap") {
    Scene3D.setToolPreview({ kind: "gap", cells });
    return;
  }
  if (terrain?.type === "height" || terrain?.type === "raise" || terrain?.type === "lower") {
    Scene3D.setToolPreview({ kind: "height", level: terrain.level, cells });
    return;
  }
  Scene3D.setToolPreview({ kind: "hover", cells });
}

function predictedPaintY(row, col, terrain, deco) {
  if (deco) {
    if (terrain?.type === "height") return terrain.level * 0.5;
    if (terrain?.type === "raise") {
      const v = state.terrain[row][col];
      return (v === GAP_VALUE ? 0 : v + 1) * 0.5;
    }
    if (terrain?.type === "lower") {
      const v = state.terrain[row][col];
      if (v === GAP_VALUE || v <= 0) return 0;
      return (v - 1) * 0.5;
    }
    return cellDecorationBaseY(row, col);
  }
  return cellTopY(row, col);
}

function refreshExclusivePreview() {
  const cells = [];
  const kind = currentTool.type;
  if (kind === "walkway") {
    forEachBrushCell(hoverCell.row, hoverCell.col, (r, c) => {
      cells.push({ row: r, col: c, y: cellTopY(r, c) });
    });
    Scene3D.setToolPreview({ kind: "walkway", height: walkwayToolHeight, cells });
    return;
  }
  cells.push({ row: hoverCell.row, col: hoverCell.col, y: cellTopY(hoverCell.row, hoverCell.col) });
  if (kind === "blocked-edge") {
    const dir = hoverEdgeDir(hoverCell);
    if (!dir) {
      Scene3D.setToolPreview({ kind: "hover", cells });
      return;
    }
    Scene3D.setToolPreview({
      kind: "blocked-edge",
      cells: [{ row: hoverCell.row, col: hoverCell.col, dir, y: cellTopY(hoverCell.row, hoverCell.col) }],
    });
    return;
  }
  Scene3D.setToolPreview({ kind: "hover", cells });
}

function setDecorationRotation(deg) {
  decorationToolRotation = ((deg % 360) + 360) % 360;
  el.decorationRotationButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", parseInt(btn.dataset.rotation, 10) === decorationToolRotation);
  });
  refreshBrushPreview();
}

function setDecorationElevation(n) {
  const steps = Number(n);
  decorationToolElevation = Number.isFinite(steps) ? Math.max(-8, Math.min(8, Math.round(steps))) : 0;
  el.decorationElevationButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", parseInt(btn.dataset.elevation, 10) === decorationToolElevation);
  });
  el.decorationElevationLabel.textContent = decorationLiftLabel();
  refreshDecorationToolLabel();
  refreshBrushPreview();
}

function decorationLiftLabel() {
  const m = decorationToolElevation * 0.5;
  return `${m >= 0 ? "+" : ""}${m.toFixed(1)}m`;
}

function decorationScaleLabel() {
  return `×${decorationToolScale.toFixed(2)}`;
}

function setDecorationScale(n) {
  decorationToolScale = Math.max(0.25, Math.min(4, Math.round((n || 1) * 4) / 4));
  el.decorationScaleButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", parseFloat(btn.dataset.scale) === decorationToolScale);
  });
  el.decorationScaleLabel.textContent = decorationScaleLabel();
  refreshDecorationToolLabel();
  refreshBrushPreview();
}

function snapNudge(n) {
  return Math.max(-NUDGE_MAX, Math.min(NUDGE_MAX, Math.round((Number(n) || 0) * 20) / 20));
}

function formatNudge(m) {
  return `${m > 0 ? "+" : ""}${m.toFixed(2)}`;
}

function decorationNudgeLabel() {
  return `E ${formatNudge(decorationToolNudgeE)} N ${formatNudge(decorationToolNudgeN)}`;
}

function decorationMixNudgeLabel() {
  return `E ±${Math.abs(decorationToolNudgeE).toFixed(2)} N ±${Math.abs(decorationToolNudgeN).toFixed(2)}`;
}

function decorationSingleLabel(name) {
  return `decoration: ${name} · ${decorationLiftLabel()} · ${decorationScaleLabel()} · ${decorationNudgeLabel()}`;
}

function refreshDecorationToolLabel() {
  updateToolLabel();
}

function refreshNudgeButtons(container, value) {
  container.querySelectorAll("button").forEach((btn) => {
    if (btn.dataset.nudge === undefined) {
      btn.classList.remove("active");
      return;
    }
    btn.classList.toggle("active", snapNudge(btn.dataset.nudge) === value);
  });
}

function setDecorationNudgeE(n) {
  decorationToolNudgeE = snapNudge(n);
  el.decorationNudgeELabel.textContent = formatNudge(decorationToolNudgeE);
  refreshNudgeButtons(el.decorationNudgeEButtons, decorationToolNudgeE);
  refreshDecorationToolLabel();
  refreshBrushPreview();
}

function setDecorationNudgeN(n) {
  decorationToolNudgeN = snapNudge(n);
  el.decorationNudgeNLabel.textContent = formatNudge(decorationToolNudgeN);
  refreshNudgeButtons(el.decorationNudgeNButtons, decorationToolNudgeN);
  refreshDecorationToolLabel();
  refreshBrushPreview();
}

function randomMixNudge(base) {
  const span = Math.abs(base);
  if (!span) return 0;
  return snapNudge((Math.random() * 2 - 1) * span);
}

function mixNudgeForCell(row, col, base, salt) {
  const span = Math.abs(base);
  if (!span) return 0;
  const t = (((row * 29 + col * 37 + salt) >>> 0) % 1000) / 999;
  return snapNudge((t * 2 - 1) * span);
}

function walkwayToolLabel() {
  return `walkable · +${formatWalkwayMeters(walkwayToolHeight * 0.5)}m`;
}

function formatWalkwayMeters(m) {
  return String(Number((Math.round(m * 1000) / 1000).toFixed(3)));
}

function setWalkwayHeight(n, opts = {}) {
  const steps = Number(n);
  walkwayToolHeight = Number.isFinite(steps) ? Math.max(0, Math.min(198, steps)) : 0;
  if (!opts.keepInput) {
    el.walkwayHeightInput.value = formatWalkwayMeters(walkwayToolHeight * 0.5);
  }
  if (currentTool.type === "walkway") updateToolLabel();
  refreshBrushPreview();
}

function makePaintedDecoration(row, col, layer, overrides = {}) {
  const src = decorationLayer?.type === "decoration" ? decorationLayer : currentTool;
  const entry = {
    row,
    col,
    model: overrides.model ?? src.model,
    rotation: overrides.rotation ?? decorationToolRotation,
    layer,
    pack: overrides.pack ?? src.pack,
  };
  if (decorationToolElevation) entry.elevation = decorationToolElevation;
  const scale = overrides.scale ?? decorationToolScale;
  if (scale !== 1) entry.scale = scale;
  const nudgeE = overrides.nudge_e ?? decorationToolNudgeE;
  const nudgeN = overrides.nudge_n ?? decorationToolNudgeN;
  if (nudgeE) entry.nudge_e = nudgeE;
  if (nudgeN) entry.nudge_n = nudgeN;
  return entry;
}

function decorationMixKey(entry) {
  return `${entry.pack || "mini_arena"}/${entry.model}`;
}

function decorationMixLabel() {
  const n = decorationMix.length;
  return `mix brush: ${n} ${n === 1 ? "item" : "items"} · random rot · ${decorationLiftLabel()} · ${decorationMixScaleLabel()} · ${decorationMixNudgeLabel()}`;
}

function snapMixScale(n) {
  return Math.max(0.25, Math.min(4, Math.round((Number(n) || 1) * 20) / 20));
}

function decorationMixScaleLabel() {
  const lo = Math.min(decorationMixScaleMin, decorationMixScaleMax);
  const hi = Math.max(decorationMixScaleMin, decorationMixScaleMax);
  if (lo === hi) return `×${lo.toFixed(2)}`;
  return `×${lo.toFixed(2)}–${hi.toFixed(2)}`;
}

function setDecorationMixScaleRange(min, max) {
  decorationMixScaleMin = snapMixScale(min);
  decorationMixScaleMax = snapMixScale(max);
  el.decorationMixScaleMin.value = String(decorationMixScaleMin);
  el.decorationMixScaleMax.value = String(decorationMixScaleMax);
  if (decorationLayer?.type === "decoration-mix" || currentTool.type === "decoration-mix") {
    updateToolLabel();
    refreshBrushPreview();
  }
}

function randomMixScale() {
  const lo = Math.min(decorationMixScaleMin, decorationMixScaleMax);
  const hi = Math.max(decorationMixScaleMin, decorationMixScaleMax);
  if (hi <= lo) return lo;
  return snapMixScale(lo + Math.random() * (hi - lo));
}

function mixScaleForCell(row, col) {
  const lo = Math.min(decorationMixScaleMin, decorationMixScaleMax);
  const hi = Math.max(decorationMixScaleMin, decorationMixScaleMax);
  if (hi <= lo) return lo;
  const t = (((row * 19 + col * 23) >>> 0) % 1000) / 999;
  return snapMixScale(lo + (hi - lo) * t);
}

function refreshMixSwatchMarks() {
  const keys = new Set(decorationMix.map(decorationMixKey));
  [...el.floorSwatches.querySelectorAll(".decoration-swatch-btn"), ...el.propSwatches.querySelectorAll(".decoration-swatch-btn")].forEach((btn) => {
    btn.classList.toggle("in-mix", keys.has(`${btn.dataset.pack}/${btn.dataset.model}`));
  });
  el.decorationMixCount.textContent = decorationMix.length ? `${decorationMix.length} selected` : "none selected";
}

function toggleDecorationMix(model) {
  const entry = { model: model.id, pack: model.pack, category: model.category };
  const key = decorationMixKey(entry);
  const idx = decorationMix.findIndex((item) => decorationMixKey(item) === key);
  if (idx === -1) decorationMix.push(entry);
  else decorationMix.splice(idx, 1);
  decorationMixBag = [];
  refreshMixSwatchMarks();
  setTool({ type: "decoration-mix" });
}

function clearDecorationMix() {
  decorationMix = [];
  decorationMixBag = [];
  refreshMixSwatchMarks();
  if (decorationLayer?.type === "decoration-mix" || currentTool.type === "decoration-mix") {
    updateToolLabel();
    refreshBrushPreview();
  }
}

function shuffleInPlace(items) {
  for (let i = items.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const tmp = items[i];
    items[i] = items[j];
    items[j] = tmp;
  }
  return items;
}

function takeMixDecoration() {
  if (!decorationMix.length) return null;
  if (!decorationMixBag.length) decorationMixBag = shuffleInPlace(decorationMix.slice());
  return decorationMixBag.pop();
}

function mixPreviewDecoration(row, col) {
  if (!decorationMix.length) return null;
  const pick = decorationMix[((row * 31 + col * 17) >>> 0) % decorationMix.length];
  return {
    model: pick.model,
    pack: pick.pack,
    rotation: MIX_ROTATIONS[((row * 13 + col * 7) >>> 0) % MIX_ROTATIONS.length],
    elevation: decorationToolElevation,
    scale: mixScaleForCell(row, col),
    nudge_e: mixNudgeForCell(row, col, decorationToolNudgeE, 3),
    nudge_n: mixNudgeForCell(row, col, decorationToolNudgeN, 11),
    layer: pick.category === "floor" ? "floor" : "prop",
  };
}

function cellTopY(row, col) {
  const ramp = findRamp(row, col);
  if (ramp) return ((ramp.from + ramp.to) * 0.5) * 0.5;
  const v = state.terrain[row]?.[col];
  if (v === GAP_VALUE) {
    const walkway = findWalkway(row, col);
    if (walkway) return (Number(walkway.height) || 0) * 0.5;
    return 0;
  }
  if (v === undefined) return 0;
  return v * 0.5;
}

function cellDecorationBaseY(row, col) {
  const ramp = findRamp(row, col);
  if (ramp) return ((ramp.from + ramp.to) * 0.5) * 0.5;
  const v = state.terrain[row]?.[col];
  if (v === GAP_VALUE || v === undefined) return 0;
  return v * 0.5;
}

function refreshToolButtons() {
  const explorationBtns = [
    ...el.heightSwatches.querySelectorAll(".tool-btn"),
    el.gapToolBtn,
    el.walkwayToolBtn,
    el.blockedEdgeToolBtn,
    el.raiseToolBtn,
    el.lowerToolBtn,
    el.rampToolBtn,
    el.mobToolBtn,
    el.npcToolBtn,
    el.lightToolBtn,
    ...el.floorSwatches.querySelectorAll(".decoration-swatch-btn"),
    ...el.propSwatches.querySelectorAll(".decoration-swatch-btn"),
    el.decorationMixBtn,
    el.decorationEraserBtn,
  ];
  const combatBtns = [el.playerSpawnToolBtn, el.enemySpawnToolBtn];
  [...explorationBtns, ...combatBtns].forEach((btn) => btn.classList.remove("active"));

  if (isExclusiveTool(currentTool)) {
    if (currentTool.type === "walkway") el.walkwayToolBtn.classList.add("active");
    else if (currentTool.type === "blocked-edge") el.blockedEdgeToolBtn.classList.add("active");
    else if (currentTool.type === "ramp") el.rampToolBtn.classList.add("active");
    else if (currentTool.type === "player-spawn") el.playerSpawnToolBtn.classList.add("active");
    else if (currentTool.type === "enemy-spawn") el.enemySpawnToolBtn.classList.add("active");
    else if (currentTool.type === "mob") el.mobToolBtn.classList.add("active");
    else if (currentTool.type === "npc") el.npcToolBtn.classList.add("active");
    else if (currentTool.type === "light") el.lightToolBtn.classList.add("active");
    refreshMixSwatchMarks();
    return;
  }

  if (terrainLayer?.type === "gap") {
    el.gapToolBtn.classList.add("active");
  } else if (terrainLayer?.type === "raise") {
    el.raiseToolBtn.classList.add("active");
  } else if (terrainLayer?.type === "lower") {
    el.lowerToolBtn.classList.add("active");
  } else if (terrainLayer?.type === "height") {
    const match = [...el.heightSwatches.querySelectorAll(".tool-btn")].find(
      (btn) => parseInt(btn.dataset.level, 10) === terrainLayer.level
    );
    if (match) match.classList.add("active");
  }

  if (decorationLayer?.type === "decoration") {
    const match = [...el.floorSwatches.querySelectorAll(".decoration-swatch-btn"), ...el.propSwatches.querySelectorAll(".decoration-swatch-btn")].find(
      (btn) => btn.dataset.model === decorationLayer.model && btn.dataset.pack === decorationLayer.pack
    );
    if (match) match.classList.add("active");
  } else if (decorationLayer?.type === "decoration-mix") {
    el.decorationMixBtn.classList.add("active");
  } else if (decorationLayer?.type === "decoration-erase") {
    el.decorationEraserBtn.classList.add("active");
  }
  refreshMixSwatchMarks();
}

// ---------------------------------------------------------------------------
// Combat spawn tiles
// ---------------------------------------------------------------------------

function findSpawnSlot(side, row, col) {
  return state.combat_spawns[side].findIndex((s) => s.row === row && s.col === col);
}

function findSpawnSide(row, col) {
  if (findSpawnSlot("player", row, col) !== -1) return "player";
  if (findSpawnSlot("enemy", row, col) !== -1) return "enemy";
  return null;
}

function toggleSpawn(side, row, col) {
  const existingSide = findSpawnSide(row, col);

  if (existingSide === side) {
    // Clicking an already-assigned tile of the SAME side removes it, and
    // renumbers the remaining slots to stay contiguous (0..n-1) -- this
    // matters because CombatSpawnService looks up "spawn_{side}_N" groups
    // by contiguous index, not by whatever number was originally assigned.
    const idx = findSpawnSlot(side, row, col);
    state.combat_spawns[side].splice(idx, 1);
    updateSpawnCountLabels();
    renderScene();
    setStatus(`Removed ${side} spawn slot at (${row}, ${col}).`);
    return;
  }

  if (existingSide) {
    setStatus(`Tile (${row}, ${col}) is already a ${existingSide} spawn -- remove it first.`);
    return;
  }

  if (state.combat_spawns[side].length >= MAX_SPAWNS_PER_SIDE) {
    setStatus(`${side === "player" ? "Player" : "Enemy"} spawns are full (${MAX_SPAWNS_PER_SIDE}/${MAX_SPAWNS_PER_SIDE}).`);
    return;
  }

  state.combat_spawns[side].push({ row, col });
  updateSpawnCountLabels();
    renderScene();
    setStatus(`Assigned ${side} spawn slot ${state.combat_spawns[side].length} at (${row}, ${col}).`);
}

function updateSpawnCountLabels() {
  el.playerSpawnCount.textContent = String(state.combat_spawns.player.length);
  el.enemySpawnCount.textContent = String(state.combat_spawns.enemy.length);
}

function clearAllSpawns() {
  const count = state.combat_spawns.player.length + state.combat_spawns.enemy.length;
  if (count === 0) {
    setStatus("No spawn tiles to clear.");
    return;
  }
  state.combat_spawns = { player: [], enemy: [] };
  updateSpawnCountLabels();
  renderScene();
  setStatus("Cleared all combat spawn tiles.");
}

// ---------------------------------------------------------------------------
// Mobs
// ---------------------------------------------------------------------------

function findMob(row, col) {
  return state.mobs.find((m) => m.row === row && m.col === col) || null;
}

function findMobIndex(row, col) {
  return state.mobs.findIndex((m) => m.row === row && m.col === col);
}

// Click a tile with the mob tool selected: opens the panel for editing (creating
// the mob entry immediately, even with an empty roster, so the panel has
// something to point at -- an empty-roster mob is dropped again on "Done" if
// nothing was ever added, see closeMobPanel).
function openMobPanel(row, col) {
  if (findNpc(row, col)) {
    setStatus(`Tile (${row}, ${col}) already has an NPC — remove it before placing a mob.`);
    return;
  }
  let mob = findMob(row, col);
  if (!mob) {
    mob = { row, col, id: `mob_${row}_${col}`, roster: [] };
    state.mobs.push(mob);
  }
  activeMobCell = { row, col };
  el.mobPanel.hidden = false;
  el.mobPanelCoords.textContent = `${row}, ${col}`;
  renderMobRosterList();
  renderScene();
}

function closeMobPanel() {
  if (activeMobCell) {
    // Drop the mob entry if its roster is still empty -- avoids leaving
    // "ghost" mobs with nothing in them from an accidental click.
    const mob = findMob(activeMobCell.row, activeMobCell.col);
    if (mob && mob.roster.length === 0) {
      const idx = findMobIndex(activeMobCell.row, activeMobCell.col);
      state.mobs.splice(idx, 1);
    }
  }
  activeMobCell = null;
  el.mobPanel.hidden = true;
  renderScene();
}

function addEnemyToActiveMobRoster() {
  if (!activeMobCell) return;
  const mob = findMob(activeMobCell.row, activeMobCell.col);
  if (!mob) return;

  if (mob.roster.length >= MAX_MOB_ROSTER) {
    setStatus(`This mob's roster is full (${MAX_MOB_ROSTER}/${MAX_MOB_ROSTER}).`);
    return;
  }

  const enemyId = el.mobEnemyTypeSelect.value;
  if (!enemyId) return;
  mob.roster.push(enemyId);
  renderMobRosterList();
  renderScene();
  setStatus(`Added ${enemyId} to mob at (${mob.row}, ${mob.col}).`);
}

function removeEnemyFromActiveMobRoster(index) {
  if (!activeMobCell) return;
  const mob = findMob(activeMobCell.row, activeMobCell.col);
  if (!mob) return;
  mob.roster.splice(index, 1);
  renderMobRosterList();
  renderScene();
}

function removeActiveMob() {
  if (!activeMobCell) return;
  const idx = findMobIndex(activeMobCell.row, activeMobCell.col);
  if (idx !== -1) state.mobs.splice(idx, 1);
  setStatus(`Removed mob at (${activeMobCell.row}, ${activeMobCell.col}).`);
  activeMobCell = null;
  el.mobPanel.hidden = true;
  renderScene();
}

function renderMobRosterList() {
  if (!activeMobCell) return;
  const mob = findMob(activeMobCell.row, activeMobCell.col);
  if (!mob) return;

  el.mobRosterList.innerHTML = "";
  mob.roster.forEach((enemyId, index) => {
    const type = enemyTypes.find((t) => t.id === enemyId);
    const li = document.createElement("li");

    const label = document.createElement("span");
    label.textContent = type ? type.label : enemyId;
    li.appendChild(label);

    const removeBtn = document.createElement("button");
    removeBtn.textContent = "x";
    removeBtn.addEventListener("click", () => removeEnemyFromActiveMobRoster(index));
    li.appendChild(removeBtn);

    el.mobRosterList.appendChild(li);
  });

  el.mobRosterCount.textContent = String(mob.roster.length);
}

function defaultNpcSprite() {
  return npcSprites[0]?.sprite || "res://assets/textures/actor/chr_pawn_placeholder.png";
}

function findNpc(row, col) {
  return state.npcs.find((n) => n.row === row && n.col === col) || null;
}

function findNpcIndex(row, col) {
  return state.npcs.findIndex((n) => n.row === row && n.col === col);
}

function openNpcPanel(row, col) {
  if (findMob(row, col)) {
    setStatus(`Tile (${row}, ${col}) already has a mob — remove it before placing an NPC.`);
    return;
  }
  let npc = findNpc(row, col);
  if (!npc) {
    npc = {
      row,
      col,
      id: `npc_${row}_${col}`,
      name: "",
      info: "",
      sprite: defaultNpcSprite(),
      dialogue: [""],
      stationary: false,
    };
    state.npcs.push(npc);
  }
  if (!Array.isArray(npc.dialogue) || npc.dialogue.length === 0) npc.dialogue = [""];
  activeNpcCell = { row, col };
  el.npcPanel.hidden = false;
  el.npcPanelCoords.textContent = `${row}, ${col}`;
  el.npcNameInput.value = npc.name || "";
  el.npcInfoInput.value = npc.info || "";
  const sprite = npc.sprite || defaultNpcSprite();
  npcLookPicker.setValue(sprite);
  refreshNpcSpritePreview(sprite);
  el.npcStationaryInput.checked = Boolean(npc.stationary);
  renderNpcDialogueList();
  renderScene();
}

function closeNpcPanel() {
  if (activeNpcCell) {
    const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
    if (npc) {
      npc.name = (npc.name || "").trim();
      npc.info = (npc.info || "").trim();
      npc.dialogue = (npc.dialogue || []).map((line) => String(line).trim()).filter(Boolean);
      if (!npc.name && npc.dialogue.length === 0) {
        const idx = findNpcIndex(activeNpcCell.row, activeNpcCell.col);
        if (idx !== -1) state.npcs.splice(idx, 1);
      } else if (!npc.name) {
        npc.name = "NPC";
      }
    }
  }
  activeNpcCell = null;
  el.npcPanel.hidden = true;
  renderScene();
}

function updateActiveNpcField(field, value) {
  if (!activeNpcCell) return;
  const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
  if (!npc) return;
  npc[field] = value;
}

function updateActiveNpcSprite(sprite) {
  if (!activeNpcCell) return;
  const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
  if (!npc) return;
  npc.sprite = sprite;
  refreshNpcSpritePreview(sprite);
}

function addNpcDialogueLine() {
  if (!activeNpcCell) return;
  const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
  if (!npc) return;
  if (!Array.isArray(npc.dialogue)) npc.dialogue = [];
  npc.dialogue.push("");
  renderNpcDialogueList();
}

function updateNpcDialogueLine(index, value) {
  if (!activeNpcCell) return;
  const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
  if (!npc || !Array.isArray(npc.dialogue)) return;
  npc.dialogue[index] = value;
}

function removeNpcDialogueLine(index) {
  if (!activeNpcCell) return;
  const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
  if (!npc || !Array.isArray(npc.dialogue)) return;
  npc.dialogue.splice(index, 1);
  if (npc.dialogue.length === 0) npc.dialogue.push("");
  renderNpcDialogueList();
}

function removeActiveNpc() {
  if (!activeNpcCell) return;
  const idx = findNpcIndex(activeNpcCell.row, activeNpcCell.col);
  if (idx !== -1) state.npcs.splice(idx, 1);
  setStatus(`Removed NPC at (${activeNpcCell.row}, ${activeNpcCell.col}).`);
  activeNpcCell = null;
  el.npcPanel.hidden = true;
  renderScene();
}

function renderNpcDialogueList() {
  if (!activeNpcCell) return;
  const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
  if (!npc) return;
  el.npcDialogueList.innerHTML = "";
  (npc.dialogue || []).forEach((line, index) => {
    const li = document.createElement("li");
    const area = document.createElement("textarea");
    area.rows = 2;
    area.value = line;
    area.placeholder = "What they say…";
    area.addEventListener("input", () => updateNpcDialogueLine(index, area.value));
    li.appendChild(area);
    const removeBtn = document.createElement("button");
    removeBtn.textContent = "x";
    removeBtn.addEventListener("click", () => removeNpcDialogueLine(index));
    li.appendChild(removeBtn);
    el.npcDialogueList.appendChild(li);
  });
}

// ---------------------------------------------------------------------------
// Decorations
// ---------------------------------------------------------------------------

// Looks up a decoration's manifest entry by (id, pack). Entries with no "pack" field
// (e.g. loaded from a map authored before a second pack existed) default to "mini_arena",
// matching ProceduralTacticsArena's own DEFAULT_DECORATION_PACK fallback in Godot.
function findDecorationModel(id, pack) {
  const effectivePack = pack || "mini_arena";
  return decorationModels.find((m) => m.id === id && m.pack === effectivePack) || null;
}

function findFloorDecoration(row, col) {
  return state.decorations.find((d) => d.row === row && d.col === col && d.layer === "floor") || null;
}

function findPropDecorations(row, col) {
  return state.decorations.filter((d) => d.row === row && d.col === col && d.layer !== "floor");
}

function paintDecoration(row, col, button) {
  const tool = decorationLayer || currentTool;
  if (button === 2 || tool.type === "decoration-erase") {
    const before = state.decorations.length;
    state.decorations = state.decorations.filter((d) => !(d.row === row && d.col === col));
    if (state.decorations.length !== before) updateCellVisual(row, col);
    return;
  }

  if (tool.type === "decoration-mix") {
    const picked = takeMixDecoration();
    if (!picked) return;
    const key = `${row},${col}`;
    if (paintedDecorationCellsThisStroke.has(key)) return;
    paintedDecorationCellsThisStroke.add(key);
    const layer = picked.category === "floor" ? "floor" : "prop";
    const rotation = MIX_ROTATIONS[Math.floor(Math.random() * MIX_ROTATIONS.length)];
    state.decorations.push(makePaintedDecoration(row, col, layer, {
      model: picked.model,
      pack: picked.pack,
      rotation,
      scale: randomMixScale(),
      nudge_e: randomMixNudge(decorationToolNudgeE),
      nudge_n: randomMixNudge(decorationToolNudgeN),
    }));
    updateCellVisual(row, col);
    return;
  }

  if (tool.type !== "decoration") return;

  const key = `${row},${col}`;
  if (paintedDecorationCellsThisStroke.has(key)) return;
  paintedDecorationCellsThisStroke.add(key);
  const layer = tool.category === "floor" ? "floor" : "prop";
  state.decorations.push(makePaintedDecoration(row, col, layer));
  updateCellVisual(row, col);
}

function rampToolLabel() {
  return rampToolDir === "auto" ? "ramp (auto)" : `ramp (${rampToolDir})`;
}

function findRamp(row, col) {
  return state.ramps.find((r) => r.row === row && r.col === col) || null;
}

function findRampIndex(row, col) {
  return state.ramps.findIndex((r) => r.row === row && r.col === col);
}

function removeRamp(row, col) {
  const idx = findRampIndex(row, col);
  if (idx === -1) return false;
  state.ramps.splice(idx, 1);
  return true;
}

function findWalkway(row, col) {
  return state.walkways.find((w) => w.row === row && w.col === col) || null;
}

function findWalkwayIndex(row, col) {
  return state.walkways.findIndex((w) => w.row === row && w.col === col);
}

function removeWalkway(row, col) {
  const idx = findWalkwayIndex(row, col);
  if (idx === -1) return false;
  state.walkways.splice(idx, 1);
  return true;
}

function findGapIndex(row, col) {
  return state.gaps.findIndex((g) => g.row === row && g.col === col);
}

function isGapCell(row, col) {
  if (state.terrain[row]?.[col] === GAP_VALUE) return true;
  return findGapIndex(row, col) !== -1;
}

function addGap(row, col) {
  if (findGapIndex(row, col) === -1) state.gaps.push({ row, col });
}

function removeGap(row, col) {
  const idx = findGapIndex(row, col);
  if (idx === -1) return false;
  state.gaps.splice(idx, 1);
  return true;
}

function paintWalkway(row, col, button) {
  if (button === 2) {
    if (removeWalkway(row, col)) updateCellVisual(row, col);
    return;
  }
  removeRamp(row, col);
  addGap(row, col);
  const entry = { row, col, height: Math.round(walkwayToolHeight * 1000) / 1000 };
  const idx = findWalkwayIndex(row, col);
  if (idx === -1) state.walkways.push(entry);
  else state.walkways[idx] = entry;
  updateCellVisual(row, col);
}

function findLightIndex(row, col) {
  return state.lights.findIndex((l) => l.row === row && l.col === col);
}

function lightLiftLabel() {
  const m = lightToolElevation;
  return `${m >= 0 ? "+" : ""}${m.toFixed(1)}m`;
}

function setLightPreset(id) {
  lightToolPreset = LIGHT_PRESETS[id] ? id : "torch";
  el.lightPresetButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", btn.dataset.preset === lightToolPreset);
  });
  updateToolLabel();
}

function setLightElevation(meters) {
  lightToolElevation = clampLightLift(meters);
  el.lightElevationButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", clampLightLift(btn.dataset.elevation) === lightToolElevation);
  });
  el.lightElevationLabel.textContent = lightLiftLabel();
  updateToolLabel();
}

function paintLight(row, col, button) {
  const idx = findLightIndex(row, col);
  if (button === 2) {
    if (idx !== -1) state.lights.splice(idx, 1);
    return;
  }
  const entry = makeLightEntry(row, col, lightToolPreset, lightToolElevation);
  if (idx === -1) state.lights.push(entry);
  else state.lights[idx] = entry;
}

function hoverEdgeDir(cell) {
  if (!cell) return null;
  if (EDGE_DIRS.includes(cell.dir) && isInteriorEdge(cell.row, cell.col, cell.dir)) return cell.dir;
  if (!Number.isFinite(cell.x) || !Number.isFinite(cell.z)) {
    return EDGE_DIRS.find((d) => isInteriorEdge(cell.row, cell.col, d)) || null;
  }
  const dx = cell.x - cell.col;
  const dz = cell.z - cell.row;
  const sides = [
    { dir: "east", dist: Math.abs(0.5 - dx) },
    { dir: "west", dist: Math.abs(0.5 + dx) },
    { dir: "south", dist: Math.abs(0.5 - dz) },
    { dir: "north", dist: Math.abs(0.5 + dz) },
  ];
  const pool = sides.filter((s) => isInteriorEdge(cell.row, cell.col, s.dir));
  if (!pool.length) return null;
  pool.sort((a, b) => a.dist - b.dist);
  return pool[0].dir;
}

function neighborCell(row, col, dir) {
  if (dir === "east") return { row, col: col + 1 };
  if (dir === "west") return { row, col: col - 1 };
  if (dir === "south") return { row: row + 1, col };
  if (dir === "north") return { row: row - 1, col };
  return null;
}

function isInteriorEdge(row, col, dir) {
  const n = neighborCell(row, col, dir);
  return !!n && n.row >= 0 && n.col >= 0 && n.row < state.rows && n.col < state.cols;
}

function edgeInBounds(e, rows, cols) {
  if (!e || !EDGE_DIRS.includes(e.dir)) return false;
  if (e.row < 0 || e.col < 0 || e.row >= rows || e.col >= cols) return false;
  const n = neighborCell(e.row, e.col, e.dir);
  return !!n && n.row >= 0 && n.col >= 0 && n.row < rows && n.col < cols;
}

function findBlockedEdgeIndex(row, col, dir) {
  const direct = state.blocked_edges.findIndex((e) => e.row === row && e.col === col && e.dir === dir);
  if (direct !== -1) return direct;
  const n = neighborCell(row, col, dir);
  if (!n) return -1;
  const opp = EDGE_OPPOSITE[dir];
  return state.blocked_edges.findIndex((e) => e.row === n.row && e.col === n.col && e.dir === opp);
}

function addBlockedEdge(row, col, dir) {
  if (!EDGE_DIRS.includes(dir) || !isInteriorEdge(row, col, dir)) return false;
  if (findBlockedEdgeIndex(row, col, dir) !== -1) return true;
  state.blocked_edges.push({ row, col, dir });
  return true;
}

function removeBlockedEdge(row, col, dir) {
  if (!EDGE_DIRS.includes(dir)) return false;
  const idx = findBlockedEdgeIndex(row, col, dir);
  if (idx === -1) return false;
  state.blocked_edges.splice(idx, 1);
  return true;
}

function paintBlockedEdge(row, col, dir, button) {
  if (!dir) return;
  const key = `${row},${col},${dir}`;
  if (paintedEdgesThisStroke.has(key)) return;
  const n = neighborCell(row, col, dir);
  if (n) paintedEdgesThisStroke.add(`${n.row},${n.col},${EDGE_OPPOSITE[dir]}`);
  paintedEdgesThisStroke.add(key);
  if (button === 2) {
    if (removeBlockedEdge(row, col, dir)) setStatus(`Removed ${dir} wall at ${row},${col}.`);
    return;
  }
  if (!isInteriorEdge(row, col, dir)) {
    setStatus("Map-border sides cannot be blocked. Click a shared edge between two tiles.");
    return;
  }
  if (addBlockedEdge(row, col, dir)) setStatus(`Blocked ${dir} edge at ${row},${col}. Right-click to remove.`);
}

function heightAt(row, col) {
  if (row < 0 || col < 0 || row >= state.rows || col >= state.cols) return null;
  if (isGapCell(row, col)) return null;
  if (findRamp(row, col)) return null;
  return state.terrain[row][col];
}

function pairForDir(row, col, dir) {
  let a;
  let b;
  if (dir === "east" || dir === "west") {
    a = heightAt(row, col - 1);
    b = heightAt(row, col + 1);
    if (a === null || b === null || a === b) return null;
    return b > a ? { dir: "east", from: a, to: b } : { dir: "west", from: b, to: a };
  }
  a = heightAt(row - 1, col);
  b = heightAt(row + 1, col);
  if (a === null || b === null || a === b) return null;
  return b > a ? { dir: "south", from: a, to: b } : { dir: "north", from: b, to: a };
}

function resolveRamp(row, col) {
  if (rampToolDir !== "auto") {
    const locked = pairForDir(row, col, rampToolDir);
    if (!locked) return null;
    if (locked.dir !== rampToolDir) return null;
    return { row, col, ...locked };
  }
  const ew = pairForDir(row, col, "east");
  const ns = pairForDir(row, col, "north");
  if (ew && ns) {
    const pick = (ew.to - ew.from) >= (ns.to - ns.from) ? ew : ns;
    return { row, col, ...pick };
  }
  if (ew) return { row, col, ...ew };
  if (ns) return { row, col, ...ns };
  return null;
}

function paintRamp(row, col, button) {
  if (button === 2) {
    if (removeRamp(row, col)) updateCellVisual(row, col);
    return;
  }
  const ramp = resolveRamp(row, col);
  if (!ramp) {
    const dirHint = rampToolDir === "auto" ? "two opposite flats of different height" : `flat neighbors to the ${rampToolDir === "east" || rampToolDir === "west" ? "east and west" : "north and south"}`;
    setStatus(`Cannot place ramp at (${row}, ${col}): need ${dirHint}.`);
    return;
  }
  const idx = findRampIndex(row, col);
  if (idx === -1) state.ramps.push(ramp);
  else state.ramps[idx] = ramp;
  removeWalkway(row, col);
  removeGap(row, col);
  state.terrain[row][col] = ramp.from;
  updateCellVisual(row, col);
  setStatus(`Ramp ${ramp.from}→${ramp.to} ${ramp.dir} at (${row}, ${col}).`);
}

// ---------------------------------------------------------------------------
// Grid rendering + painting
// ---------------------------------------------------------------------------

function renderScene(opts = {}) {
  Scene3D.sync(state, opts);
  refreshBrushPreview();
}

function handleCellAction(row, col, button) {
  if (mode === "combat") {
    if (button !== 2) {
      const side = currentTool.type === "enemy-spawn" ? "enemy" : "player";
      toggleSpawn(side, row, col);
    }
    return;
  }
  if (currentTool.type === "mob") {
    if (button !== 2) {
      if (activeMobCell && activeMobCell.row === row && activeMobCell.col === col) {
        closeMobPanel();
      } else {
        closeMobPanel();
        closeNpcPanel();
        openMobPanel(row, col);
      }
    }
    return;
  }
  if (currentTool.type === "npc") {
    if (button !== 2) {
      if (activeNpcCell && activeNpcCell.row === row && activeNpcCell.col === col) {
        closeNpcPanel();
      } else {
        closeNpcPanel();
        closeMobPanel();
        openNpcPanel(row, col);
      }
    }
    return;
  }
  paintAtCell(row, col, button);
}

function paintAtCell(row, col, button) {
  if (isExclusiveTool(currentTool)) {
    forEachBrushCell(row, col, (r, c) => {
      if (currentTool.type === "ramp") paintRamp(r, c, button);
      else if (currentTool.type === "walkway") paintWalkway(r, c, button);
      else if (currentTool.type === "blocked-edge") paintBlockedEdge(r, c, hoverEdgeDir(hoverCell), button);
      else if (currentTool.type === "light") paintLight(r, c, button);
    });
    renderScene();
    return;
  }
  const deco = decorationLayer;
  const terrain = terrainLayer;
  forEachBrushCell(row, col, (r, c) => {
    if (button === 2 && deco) {
      paintDecoration(r, c, 2);
      return;
    }
    if (terrain) paintCell(r, c, button, terrain);
    if (deco && button !== 2) paintDecoration(r, c, button);
  });
  renderScene();
}

function paintCell(row, col, button, tool = terrainLayer || currentTool) {
  removeRamp(row, col);
  if (button === 2 || tool.type === "gap") {
    addGap(row, col);
    return;
  }
  if (tool.type === "raise") {
    const v = state.terrain[row][col];
    state.terrain[row][col] = v === GAP_VALUE ? 0 : v + 1;
    removeWalkway(row, col);
    removeGap(row, col);
    return;
  }
  if (tool.type === "lower") {
    const v = state.terrain[row][col];
    if (v === GAP_VALUE) return;
    if (v <= 0) {
      addGap(row, col);
      return;
    }
    state.terrain[row][col] = v - 1;
    removeWalkway(row, col);
    removeGap(row, col);
    return;
  }
  removeWalkway(row, col);
  removeGap(row, col);
  state.terrain[row][col] = tool.level ?? 0;
}

function updateCellVisual(_row, _col) {}

window.addEventListener("mouseup", () => {
  isPainting = false;
  paintButtonHeld = -1;
  paintedDecorationCellsThisStroke.clear();
  paintedEdgesThisStroke.clear();
});

// ---------------------------------------------------------------------------
// Resize / New
// ---------------------------------------------------------------------------

function resizeTerrain(newRows, newCols) {
  const resized = makeBlankTerrain(newRows, newCols, 0);
  for (let row = 0; row < Math.min(newRows, state.rows); row++) {
    for (let col = 0; col < Math.min(newCols, state.cols); col++) {
      resized[row][col] = state.terrain[row][col];
    }
  }
  state.terrain = resized;
  state.rows = newRows;
  state.cols = newCols;
}

el.resizeBtn.addEventListener("click", () => {
  const newRows = Math.max(1, parseInt(el.rowsInput.value, 10) || state.rows);
  const newCols = Math.max(1, parseInt(el.colsInput.value, 10) || state.cols);
  resizeTerrain(newRows, newCols);
  // Resizing can leave previously-assigned spawn tiles/mobs/decorations out of bounds --
  // drop any that no longer fit, and renumber spawn slots to stay contiguous.
  for (const side of ["player", "enemy"]) {
    state.combat_spawns[side] = state.combat_spawns[side].filter((s) => s.row < newRows && s.col < newCols);
  }
  state.mobs = state.mobs.filter((m) => m.row < newRows && m.col < newCols);
  state.npcs = state.npcs.filter((n) => n.row < newRows && n.col < newCols);
  state.lights = state.lights.filter((l) => l.row < newRows && l.col < newCols);
  state.decorations = state.decorations.filter((d) => d.row < newRows && d.col < newCols);
  state.ramps = state.ramps.filter((r) => r.row < newRows && r.col < newCols);
  state.walkways = state.walkways.filter((w) => w.row < newRows && w.col < newCols);
  state.gaps = state.gaps.filter((g) => g.row < newRows && g.col < newCols);
  state.blocked_edges = (state.blocked_edges || []).filter((e) => edgeInBounds(e, newRows, newCols));
  closeMobPanel();
  closeNpcPanel();
  updateSpawnCountLabels();
  updateRotateButtons();
  renderScene({ refitCamera: true });
  setStatus(`Resized to ${newRows}x${newCols} (existing terrain preserved where possible).`);
});

function updateRotateButtons() {
  const square = isSquareMap(state);
  el.rotateCwBtn.disabled = !square;
  el.rotateCcwBtn.disabled = !square;
}

function rotateWholeMap(clockwise) {
  if (!isSquareMap(state)) {
    setStatus("Map rotation needs a square grid (rows = cols).");
    return;
  }
  closeMobPanel();
  closeNpcPanel();
  rotateMap(state, clockwise);
  hoverCell = null;
  renderScene();
  setStatus(`Rotated map 90° ${clockwise ? "clockwise" : "counter-clockwise"}.`);
}

el.rotateCwBtn.addEventListener("click", () => rotateWholeMap(true));
el.rotateCcwBtn.addEventListener("click", () => rotateWholeMap(false));

el.newBtn.addEventListener("click", () => {
  if (!confirm("Clear the current map and start a new blank one?")) return;
  closeMobPanel();
  closeNpcPanel();
  state.coords = { x: 0, y: 0 };
  setLevelRange(1, 1);
  state.rows = 10;
  state.cols = 10;
  state.terrain = makeBlankTerrain(10, 10, 0);
  state.mobs = [];
  state.npcs = [];
  state.lights = [];
  state.combat_spawns = { player: [], enemy: [] };
  state.decorations = [];
  state.ramps = [];
  state.walkways = [];
  state.gaps = [];
  state.blocked_edges = [];
  el.coordX.value = "0";
  el.coordY.value = "0";
  el.rowsInput.value = "10";
  el.colsInput.value = "10";
  updateSpawnCountLabels();
  setMode("exploration");
  renderScene({ refitCamera: true });
  updateRotateButtons();
  setStatus("New blank 10x10 map.");
});

// ---------------------------------------------------------------------------
// Import / Export
// ---------------------------------------------------------------------------

function currentFileName() {
  const x = parseInt(el.coordX.value, 10) || 0;
  const y = parseInt(el.coordY.value, 10) || 0;
  return `${x}_${y}.json`;
}

function parseMapLevel(value) {
  const n = parseInt(value, 10);
  if (!Number.isFinite(n)) return 1;
  return Math.max(1, Math.min(100, n));
}

function setLevelRange(minVal, maxVal) {
  let lo = parseMapLevel(minVal);
  let hi = parseMapLevel(maxVal);
  if (lo > hi) {
    const swap = lo;
    lo = hi;
    hi = swap;
  }
  state.level_min = lo;
  state.level_max = hi;
  el.levelMin.value = String(lo);
  el.levelMax.value = String(hi);
}

el.exportBtn.addEventListener("click", () => {
  state.coords.x = parseInt(el.coordX.value, 10) || 0;
  state.coords.y = parseInt(el.coordY.value, 10) || 0;
  setLevelRange(el.levelMin.value, el.levelMax.value);

  const payload = {
    coords: state.coords,
    level_min: state.level_min,
    level_max: state.level_max,
    rows: state.rows,
    cols: state.cols,
    terrain: state.terrain,
    mobs: state.mobs,
    npcs: state.npcs,
    lights: state.lights,
    combat_spawns: state.combat_spawns,
    decorations: state.decorations,
    ramps: state.ramps,
    walkways: state.walkways,
    gaps: state.gaps,
    blocked_edges: state.blocked_edges,
  };

  const json = JSON.stringify(payload, null, 2);
  const blob = new Blob([json], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = currentFileName();
  document.body.appendChild(anchor);
  anchor.click();
  document.body.removeChild(anchor);
  URL.revokeObjectURL(url);

  setStatus(`Exported ${currentFileName()}. Drop it into res://data/models/world/exploration/maps/`);
});

el.importBtn.addEventListener("click", () => el.importFile.click());

el.importFile.addEventListener("change", (e) => {
  const file = e.target.files[0];
  if (!file) return;

  const reader = new FileReader();
  reader.onload = () => {
    try {
      const data = JSON.parse(reader.result);
      loadMapData(data);
      setStatus(`Imported ${file.name}.`);
    } catch (err) {
      alert("Failed to parse JSON: " + err.message);
    }
  };
  reader.readAsText(file);
  el.importFile.value = ""; // allow re-importing the same file later
});

function loadMapData(data) {
  if (!data || !Array.isArray(data.terrain)) {
    alert("Invalid map file: missing 'terrain' array.");
    return;
  }

  closeMobPanel();
  closeNpcPanel();

  state.coords = data.coords || { x: 0, y: 0 };
  setLevelRange(data.level_min ?? 1, data.level_max ?? 1);
  state.rows = data.rows || data.terrain.length;
  state.cols = data.cols || (data.terrain[0] ? data.terrain[0].length : 0);
  state.terrain = data.terrain;
  state.mobs = Array.isArray(data.mobs) ? data.mobs : [];
  state.npcs = Array.isArray(data.npcs) ? data.npcs : [];
  state.lights = Array.isArray(data.lights) ? data.lights : [];
  state.combat_spawns = data.combat_spawns && Array.isArray(data.combat_spawns.player) && Array.isArray(data.combat_spawns.enemy)
    ? data.combat_spawns
    : { player: [], enemy: [] };
  state.decorations = Array.isArray(data.decorations) ? data.decorations : [];
  state.ramps = Array.isArray(data.ramps) ? data.ramps.filter((r) => RAMP_DIRS.includes(r.dir)) : [];
  state.walkways = Array.isArray(data.walkways) ? data.walkways : [];
  state.gaps = Array.isArray(data.gaps) ? data.gaps : [];
  state.blocked_edges = Array.isArray(data.blocked_edges)
    ? data.blocked_edges.filter((e) => e && EDGE_DIRS.includes(e.dir))
    : [];

  el.coordX.value = String(state.coords.x);
  el.coordY.value = String(state.coords.y);
  el.rowsInput.value = String(state.rows);
  el.colsInput.value = String(state.cols);

  updateSpawnCountLabels();
  updateRotateButtons();
  renderScene({ refitCamera: true });
}

// ---------------------------------------------------------------------------
// Misc
// ---------------------------------------------------------------------------

function setStatus(text) {
  el.statusText.textContent = text;
}

function clearCookie(name) {
  document.cookie = `${name}=; path=/; max-age=0; SameSite=Lax`;
}

function readCookie(name) {
  const parts = `; ${document.cookie}`.split(`; ${name}=`);
  if (parts.length < 2) return null;
  return decodeURIComponent(parts.pop().split(";").shift());
}

function readJsonStore(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (raw) return JSON.parse(raw);
  } catch (_err) {}
  try {
    const cookieRaw = readCookie(key);
    if (!cookieRaw) return fallback;
    const parsed = JSON.parse(cookieRaw);
    try { localStorage.setItem(key, JSON.stringify(parsed)); } catch (_err) {}
    clearCookie(key);
    return parsed;
  } catch (_err) {
    return fallback;
  }
}

function writeJsonStore(key, value) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
    return true;
  } catch (_err) {
    return false;
  }
}

function captureSections() {
  const sections = {};
  document.querySelectorAll(".tool-section[data-section]").forEach((node) => {
    sections[node.dataset.section] = node.open;
  });
  return sections;
}

function restoreSections(sections) {
  if (!sections) return;
  document.querySelectorAll(".tool-section[data-section]").forEach((node) => {
    if (sections[node.dataset.section] !== undefined) node.open = !!sections[node.dataset.section];
  });
}

function saveUiState() {
  writeJsonStore(UI_KEY, { sections: captureSections() });
}

function restoreUiState() {
  const saved = readJsonStore(UI_KEY, null);
  if (saved?.sections) restoreSections(saved.sections);
}

function loadSetups() {
  const data = readJsonStore(SETUPS_KEY, { setups: [] });
  return Array.isArray(data.setups) ? data.setups : [];
}

function persistSetups(setups) {
  return writeJsonStore(SETUPS_KEY, { setups });
}

function captureSetup() {
  return {
    terrainLayer: cloneTool(terrainLayer),
    decorationLayer: cloneTool(decorationLayer),
    currentTool: cloneTool(currentTool),
    terrainSticky,
    brushSize,
    decorationToolRotation,
    decorationToolElevation,
    decorationToolScale,
    decorationToolNudgeE,
    decorationToolNudgeN,
    decorationMix: decorationMix.map((item) => ({ ...item })),
    decorationMixScaleMin,
    decorationMixScaleMax,
    currentDecorationPack,
    walkwayToolHeight,
    lightToolPreset,
    lightToolElevation,
    rampToolDir,
    sections: captureSections(),
  };
}

function setupDisplayName(setup) {
  if (setup.name) return setup.name;
  const parts = [];
  if (setup.terrainLayer) parts.push(describeTerrain(setup.terrainLayer));
  if (setup.decorationLayer) {
    if (setup.decorationLayer.type === "decoration") parts.push(setup.decorationLayer.model);
    else parts.push(setup.decorationLayer.type.replace("decoration-", ""));
  }
  return parts.join(" + ") || "Setup";
}

function saveCurrentSetup() {
  const name = (el.setupNameInput.value || "").trim() || setupDisplayName(captureSetup());
  const setups = loadSetups();
  const entry = { id: `${Date.now()}`, name, ...captureSetup() };
  const existing = setups.findIndex((s) => s.name === name);
  if (existing !== -1) setups[existing] = entry;
  else setups.push(entry);
  if (!persistSetups(setups)) {
    setStatus("Could not save setup — browser storage is full.");
    return;
  }
  el.setupNameInput.value = "";
  renderSetupList();
  setStatus(`Saved setup “${name}”.`);
}

function applySetup(setup) {
  if (setup.currentDecorationPack) setDecorationPack(setup.currentDecorationPack);
  decorationMix = Array.isArray(setup.decorationMix) ? setup.decorationMix.map((item) => ({ ...item })) : [];
  decorationMixBag = [];
  setBrushSize(setup.brushSize ?? 1);
  setDecorationRotation(setup.decorationToolRotation ?? 0);
  setDecorationElevation(setup.decorationToolElevation ?? 0);
  setDecorationScale(setup.decorationToolScale ?? 1);
  setDecorationNudgeE(setup.decorationToolNudgeE ?? 0);
  setDecorationNudgeN(setup.decorationToolNudgeN ?? 0);
  setDecorationMixScaleRange(setup.decorationMixScaleMin ?? 0.75, setup.decorationMixScaleMax ?? 1.25);
  setWalkwayHeight(setup.walkwayToolHeight ?? 0);
  setLightPreset(setup.lightToolPreset || "torch");
  setLightElevation(setup.lightToolElevation ?? 0);
  rampToolDir = setup.rampToolDir || "auto";
  el.rampDirButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", btn.dataset.dir === rampToolDir);
  });
  restoreSections(setup.sections);
  terrainLayer = cloneTool(setup.terrainLayer);
  decorationLayer = cloneTool(setup.decorationLayer);
  terrainSticky = !!setup.terrainSticky;
  currentTool = cloneTool(setup.currentTool) || cloneTool(terrainLayer) || cloneTool(decorationLayer) || { type: "height", level: 0 };
  refreshMixSwatchMarks();
  refreshAfterToolChange();
  setStatus(`Loaded setup “${setupDisplayName(setup)}”.`);
}

function deleteSetup(id) {
  persistSetups(loadSetups().filter((s) => s.id !== id));
  renderSetupList();
}

function renderSetupList() {
  if (!el.setupList) return;
  el.setupList.innerHTML = "";
  loadSetups().forEach((setup) => {
    const row = document.createElement("div");
    row.className = "setup-chip";
    const name = setupDisplayName(setup);
    const loadBtn = document.createElement("button");
    loadBtn.type = "button";
    loadBtn.className = "setup-load-btn";
    loadBtn.title = name;
    const nameSpan = document.createElement("span");
    nameSpan.className = "setup-load-name";
    nameSpan.textContent = name;
    loadBtn.appendChild(nameSpan);
    loadBtn.addEventListener("click", () => applySetup(setup));
    const delBtn = document.createElement("button");
    delBtn.type = "button";
    delBtn.className = "setup-delete-btn";
    delBtn.textContent = "×";
    delBtn.title = `Delete “${name}”`;
    delBtn.setAttribute("aria-label", `Delete ${name}`);
    delBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      deleteSetup(setup.id);
    });
    row.appendChild(loadBtn);
    row.appendChild(delBtn);
    el.setupList.appendChild(row);
  });
}

function initCollapsibleSections() {
  document.querySelectorAll(".tool-section[data-section]").forEach((node) => {
    node.addEventListener("toggle", saveUiState);
  });
  restoreUiState();
}

// ---------------------------------------------------------------------------
// Init
// ---------------------------------------------------------------------------

buildToolbar();
setTool({ type: "height", level: 0 });
terrainSticky = false;
setBrushSize(1);
updateSpawnCountLabels();
updateRotateButtons();
initCollapsibleSections();
renderSetupList();
loadEnemyTypes().then(() => loadNpcSprites());
loadDecorationModels();

Scene3D.init(el.canvas, (msg) => { el.statusText.textContent = msg; });
requestAnimationFrame(() => Scene3D.resize());
getProjectRoot().then((root) => {
  if (root) Scene3D.setProjectRoot(root);
  renderScene({ refitCamera: true });
});
setStatus("Ready. Left-click paints in 3D. Load the project folder to see decoration models.");

let lastPaintedKey = "";
let rightDown = false;
let rightMoved = false;
let rightStart = null;

function pickFromEvent(e) {
  if (mode === "exploration" && currentTool.type === "blocked-edge") {
    return Scene3D.pickEdge(e.clientX, e.clientY);
  }
  return Scene3D.pickCell(e.clientX, e.clientY);
}

el.canvas.addEventListener("pointerdown", (e) => {
  if (e.button === 2) {
    rightDown = true;
    rightMoved = false;
    rightStart = { x: e.clientX, y: e.clientY };
    return;
  }
  if (e.button !== 0 || e.altKey) return;
  e.stopImmediatePropagation();
  const cell = pickFromEvent(e);
  if (!cell) return;
  hoverCell = cell;
  if (mode === "combat" || currentTool.type === "mob" || currentTool.type === "npc") {
    handleCellAction(cell.row, cell.col, e.button);
    return;
  }
  isPainting = true;
  paintButtonHeld = e.button;
  paintedDecorationCellsThisStroke.clear();
  paintedEdgesThisStroke.clear();
  decorationMixBag = [];
  lastPaintedKey = currentTool.type === "blocked-edge"
    ? `${cell.row},${cell.col},${hoverEdgeDir(cell)}`
    : `${cell.row},${cell.col}`;
  hoverCell = cell;
  handleCellAction(cell.row, cell.col, e.button);
}, true);

el.canvas.addEventListener("pointermove", (e) => {
  if (rightDown && rightStart) {
    const dx = e.clientX - rightStart.x;
    const dy = e.clientY - rightStart.y;
    if (dx * dx + dy * dy > 36) rightMoved = true;
  }
  const cell = pickFromEvent(e);
  if (!cell) {
    hoverCell = null;
    refreshBrushPreview();
    return;
  }
  hoverCell = cell;
  refreshBrushPreview();
  if (!isPainting) return;
  const key = currentTool.type === "blocked-edge"
    ? `${cell.row},${cell.col},${hoverEdgeDir(cell)}`
    : `${cell.row},${cell.col}`;
  if (key === lastPaintedKey) return;
  lastPaintedKey = key;
  handleCellAction(cell.row, cell.col, paintButtonHeld);
});

el.canvas.addEventListener("pointerup", (e) => {
  if (e.button === 2) {
    if (rightDown && !rightMoved) {
      const cell = pickFromEvent(e);
      if (cell && mode === "exploration") {
        paintedDecorationCellsThisStroke.clear();
        handleCellAction(cell.row, cell.col, 2);
      }
    }
    rightDown = false;
    rightMoved = false;
    rightStart = null;
  }
});

el.canvas.addEventListener("pointerleave", () => {
  hoverCell = null;
  refreshBrushPreview();
});

el.previewLoadBtn.addEventListener("click", async () => {
  try {
    const root = await pickProjectRoot();
    Scene3D.setProjectRoot(root);
    renderScene();
    setStatus("Project folder loaded. Rendering decorations…");
  } catch (err) {
    setStatus(`Error: ${err.message}`);
  }
});

window.addEventListener("resize", () => Scene3D.resize());

window.addEventListener("keydown", (e) => {
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  const typing = e.target.closest("input, textarea, select");
  if (typing) return;

  const key = e.key.toLowerCase();
  if (e.repeat && key !== "arrowup" && key !== "arrowdown") return;
  if (key === "a") {
    e.preventDefault();
    Scene3D.orbitBy(-90);
    return;
  }
  if (key === "e") {
    e.preventDefault();
    Scene3D.orbitBy(90);
    return;
  }
  if (key === "[" || key === "]") {
    e.preventDefault();
    setBrushSize(brushSize + (key === "]" ? 1 : -1));
    return;
  }
  if (key === "arrowleft" || key === "arrowright" || key === "," || key === ".") {
    e.preventDefault();
    const dir = (key === "arrowright" || key === ".") ? 1 : -1;
    setDecorationRotation(decorationToolRotation + dir * 90);
    return;
  }
  if (e.shiftKey && (key === "arrowup" || key === "arrowdown")) {
    e.preventDefault();
    setDecorationScale(decorationToolScale + (key === "arrowup" ? 0.25 : -0.25));
    return;
  }
  if (key === "arrowup" || key === "arrowdown") {
    e.preventDefault();
    const delta = key === "arrowup" ? 1 : -1;
    if (currentTool.type === "walkway") setWalkwayHeight(walkwayToolHeight + delta);
    else if (currentTool.type === "light") setLightElevation(lightToolElevation + delta * LIGHT_LIFT_STEP);
    else setDecorationElevation(decorationToolElevation + delta);
    return;
  }

  if (mode === "combat") {
    if (key === "p") setTool({ type: "player-spawn" });
    else if (key === "n") setTool({ type: "enemy-spawn" });
    return;
  }

  if (key >= "0" && key <= "4") {
    setTool({ type: "height", level: parseInt(key, 10) });
    return;
  }
  if (key === "g") setTool({ type: "gap" });
  else if (key === "b") setTool({ type: "walkway" });
  else if (key === "x") setTool({ type: "blocked-edge" });
  else if (key === "+" || key === "=") setTool({ type: "raise" });
  else if (key === "-" || key === "_") setTool({ type: "lower" });
  else if (key === "r") setTool({ type: "ramp" });
  else if (key === "m") setTool({ type: "mob" });
  else if (key === "n") setTool({ type: "npc" });
  else if (key === "l") setTool({ type: "light" });
  else if (key === "c") setTool({ type: "decoration-mix" });
  else if (key === "d") setTool({ type: "decoration-erase" });
});
