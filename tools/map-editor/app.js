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
 *   ],
 *   "walkways": [
 *     { "row":5, "col":3, "height":1 }
 *   ],
 *   "gaps": [
 *     { "row":4, "col":3 }
 *   ]
 * }
 *
 * Two modes, same underlying map:
 * - Exploration mode: paint terrain (height brush / gap tool), place mobs
 *   and NPCs (name, info, conversation), and
 *   place decorations (grid-snapped models from decoration_models.json).
 *   A decoration's "layer" is either "floor" (replaces the tile's default ground look) or
 *   "prop" (default -- an additive object, any number per cell). Optional "scale"
 *   (float, omit when 1) resizes the model. Whether a decoration blocks movement is
 *   a consequence of the underlying terrain: Gap with no walkway = obstacle;
 *   Gap with a walkway = walkable bridge tile (water/hole still shows underneath).
 * - Combat mode: terrain shown dimmed as reference; click to assign up to 8
 *   numbered player-spawn tiles and 8 numbered enemy-spawn tiles. This layout
 *   is bound to the map and reused for every fight that happens on it.
 */

// ES module imports — must be at top of file
import * as Preview3D from "/map-editor/preview3d.js";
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
let currentTool = { type: "height", level: 0 }; // exploration: {type:"height",level}|{type:"gap"}|{type:"ramp"}|{type:"mob"}|{type:"npc"}|{type:"decoration",model,category}|{type:"decoration-erase"}; combat: {type:"player-spawn"}|{type:"enemy-spawn"}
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
let lightToolPreset = "torch";
let lightToolElevation = 0;
let walkwayToolHeight = 0;
let currentDecorationPack = "mini_arena"; // which pack's swatches are currently shown in the sidebar
let paintedDecorationCellsThisStroke = new Set(); // "row,col" keys already painted this drag stroke (avoids stacking duplicate props)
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
  brushSizeInput: document.getElementById("brush-size-input"),
  brushSizeButtons: document.getElementById("brush-size-buttons"),
  brushSizeLabel: document.getElementById("brush-size-label"),
  legendList: document.getElementById("legend-list"),
  currentToolLabel: document.getElementById("current-tool-label"),
  grid: document.getElementById("grid"),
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
  decorationEraserBtn: document.getElementById("decoration-eraser-btn"),
  decorationRotationButtons: document.getElementById("decoration-rotation-buttons"),
  decorationElevationButtons: document.getElementById("decoration-elevation-buttons"),
  decorationElevationLabel: document.getElementById("decoration-elevation-label"),
  decorationScaleButtons: document.getElementById("decoration-scale-buttons"),
  decorationScaleLabel: document.getElementById("decoration-scale-label"),
  packToggle: document.getElementById("decoration-pack-toggle"),
  rampToolBtn: document.getElementById("ramp-tool-btn"),
  rampDirButtons: document.getElementById("ramp-dir-buttons"),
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
    setTool({ type: "height", level: 0 });
  } else {
    setTool({ type: "player-spawn" });
  }

  renderGrid();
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
    btn.innerHTML = `<span class="swatch" style="background:${rgbString(heightColor(level))}"></span> Level ${level}`;
    btn.addEventListener("click", () => setTool({ type: "height", level }));
    el.heightSwatches.appendChild(btn);
  });

  el.gapToolBtn.addEventListener("click", () => setTool({ type: "gap" }));
  el.walkwayToolBtn.addEventListener("click", () => setTool({ type: "walkway" }));
  el.walkwayHeightInput.addEventListener("input", () => {
    setWalkwayHeight((parseFloat(el.walkwayHeightInput.value) || 0) / 0.5, { keepInput: true });
  });
  el.walkwayHeightInput.addEventListener("change", () => {
    setWalkwayHeight((parseFloat(el.walkwayHeightInput.value) || 0) / 0.5);
  });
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
      if (currentTool.type === "ramp") {
        el.currentToolLabel.textContent = rampToolLabel();
      }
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

  el.decorationEraserBtn.addEventListener("click", () => setTool({ type: "decoration-erase" }));
  setupRotationButtons(el.decorationRotationButtons, (deg) => { decorationToolRotation = deg; });
  setupElevationButtons(el.decorationElevationButtons, setDecorationElevation);
  setupScaleButtons(el.decorationScaleButtons, setDecorationScale);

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
    btn.addEventListener("click", () => setTool({ type: "decoration", model: model.id, category: model.category, pack: model.pack }));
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
  const npcLi = document.createElement("li");
  npcLi.innerHTML = `<span class="swatch npc-swatch"></span> NPC (talk)`;
  el.legendList.appendChild(npcLi);
  const lightLi = document.createElement("li");
  lightLi.innerHTML = `<span class="swatch light-swatch"></span> Night light`;
  el.legendList.appendChild(lightLi);
}

function setTool(tool) {
  currentTool = tool;
  refreshToolButtons();
  if (tool.type === "gap") {
    el.currentToolLabel.textContent = "gap / no tile";
  } else if (tool.type === "walkway") {
    el.currentToolLabel.textContent = walkwayToolLabel();
  } else if (tool.type === "height") {
    el.currentToolLabel.textContent = `level ${tool.level}`;
  } else if (tool.type === "ramp") {
    el.currentToolLabel.textContent = rampToolLabel();
  } else if (tool.type === "player-spawn") {
    el.currentToolLabel.textContent = "player spawn";
  } else if (tool.type === "enemy-spawn") {
    el.currentToolLabel.textContent = "enemy spawn";
  } else if (tool.type === "mob") {
    el.currentToolLabel.textContent = "place / edit mob";
  } else if (tool.type === "npc") {
    el.currentToolLabel.textContent = "place / edit npc";
  } else if (tool.type === "light") {
    el.currentToolLabel.textContent = `light: ${LIGHT_PRESETS[lightToolPreset]?.label || lightToolPreset} · ${lightLiftLabel()}`;
  } else if (tool.type === "decoration") {
    const model = findDecorationModel(tool.model, tool.pack);
    el.currentToolLabel.textContent = `decoration: ${model ? model.label : tool.model} · ${decorationLiftLabel()} · ${decorationScaleLabel()}`;
  } else if (tool.type === "decoration-erase") {
    el.currentToolLabel.textContent = "decoration eraser";
  }
  if (tool.type !== "mob") closeMobPanel();
  if (tool.type !== "npc") closeNpcPanel();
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
  return currentTool.type === "height"
    || currentTool.type === "gap"
    || currentTool.type === "walkway"
    || currentTool.type === "decoration"
    || currentTool.type === "decoration-erase"
    || currentTool.type === "light";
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
  el.grid.querySelectorAll(".brush-preview").forEach((cell) => cell.classList.remove("brush-preview"));
}

function refreshBrushPreview() {
  clearBrushPreview();
  if (!hoverCell || mode !== "exploration" || !usesAreaBrush()) return;
  forEachBrushCell(hoverCell.row, hoverCell.col, (r, c) => {
    const cellDiv = el.grid.children[r * state.cols + c];
    if (cellDiv) cellDiv.classList.add("brush-preview");
  });
}

function refreshToolButtons() {
  const explorationBtns = [
    ...el.heightSwatches.querySelectorAll(".tool-btn"),
    el.gapToolBtn,
    el.walkwayToolBtn,
    el.rampToolBtn,
    el.mobToolBtn,
    el.npcToolBtn,
    el.lightToolBtn,
    ...el.floorSwatches.querySelectorAll(".decoration-swatch-btn"),
    ...el.propSwatches.querySelectorAll(".decoration-swatch-btn"),
    el.decorationEraserBtn,
  ];
  const combatBtns = [el.playerSpawnToolBtn, el.enemySpawnToolBtn];
  [...explorationBtns, ...combatBtns].forEach((btn) => btn.classList.remove("active"));

  if (currentTool.type === "gap") {
    el.gapToolBtn.classList.add("active");
  } else if (currentTool.type === "walkway") {
    el.walkwayToolBtn.classList.add("active");
  } else if (currentTool.type === "ramp") {
    el.rampToolBtn.classList.add("active");
  } else if (currentTool.type === "height") {
    const match = [...el.heightSwatches.querySelectorAll(".tool-btn")].find(
      (btn) => parseInt(btn.dataset.level, 10) === currentTool.level
    );
    if (match) match.classList.add("active");
  } else if (currentTool.type === "player-spawn") {
    el.playerSpawnToolBtn.classList.add("active");
  } else if (currentTool.type === "enemy-spawn") {
    el.enemySpawnToolBtn.classList.add("active");
  } else if (currentTool.type === "mob") {
    el.mobToolBtn.classList.add("active");
  } else if (currentTool.type === "npc") {
    el.npcToolBtn.classList.add("active");
  } else if (currentTool.type === "light") {
    el.lightToolBtn.classList.add("active");
  } else if (currentTool.type === "decoration") {
    const match = [...el.floorSwatches.querySelectorAll(".decoration-swatch-btn"), ...el.propSwatches.querySelectorAll(".decoration-swatch-btn")].find(
      (btn) => btn.dataset.model === currentTool.model
    );
    if (match) match.classList.add("active");
  } else if (currentTool.type === "decoration-erase") {
    el.decorationEraserBtn.classList.add("active");
  }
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
    renderGrid();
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
  renderGrid();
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
  renderGrid();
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
  renderGrid();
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
  renderGrid();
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
  renderGrid();
  setStatus(`Added ${enemyId} to mob at (${mob.row}, ${mob.col}).`);
}

function removeEnemyFromActiveMobRoster(index) {
  if (!activeMobCell) return;
  const mob = findMob(activeMobCell.row, activeMobCell.col);
  if (!mob) return;
  mob.roster.splice(index, 1);
  renderMobRosterList();
  renderGrid();
}

function removeActiveMob() {
  if (!activeMobCell) return;
  const idx = findMobIndex(activeMobCell.row, activeMobCell.col);
  if (idx !== -1) state.mobs.splice(idx, 1);
  setStatus(`Removed mob at (${activeMobCell.row}, ${activeMobCell.col}).`);
  activeMobCell = null;
  el.mobPanel.hidden = true;
  renderGrid();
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
  renderGrid();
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
  renderGrid();
}

function updateActiveNpcField(field, value) {
  if (!activeNpcCell) return;
  const npc = findNpc(activeNpcCell.row, activeNpcCell.col);
  if (!npc) return;
  npc[field] = value;
  if (field === "name") renderGrid();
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
  renderGrid();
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

function findFloorDecorations(row, col) {
  return state.decorations.filter((d) => d.row === row && d.col === col && d.layer === "floor");
}

function findPropDecorations(row, col) {
  return state.decorations.filter((d) => d.row === row && d.col === col && d.layer !== "floor");
}

function paintDecoration(row, col, button) {
  if (button === 2 || currentTool.type === "decoration-erase") {
    const before = state.decorations.length;
    state.decorations = state.decorations.filter((d) => !(d.row === row && d.col === col));
    if (state.decorations.length !== before) updateCellVisual(row, col);
    return;
  }

  if (currentTool.type !== "decoration") return;

  const key = `${row},${col}`;
  if (paintedDecorationCellsThisStroke.has(key)) return;
  paintedDecorationCellsThisStroke.add(key);
  const layer = currentTool.category === "floor" ? "floor" : "prop";
  state.decorations.push(makePaintedDecoration(row, col, layer));
  updateCellVisual(row, col);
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
  if (currentTool.type === "decoration") {
    const model = findDecorationModel(currentTool.model, currentTool.pack);
    el.currentToolLabel.textContent = `decoration: ${model ? model.label : currentTool.model} · ${decorationLiftLabel()} · ${decorationScaleLabel()}`;
  }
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
  if (currentTool.type === "walkway") {
    el.currentToolLabel.textContent = walkwayToolLabel();
  }
}

function setDecorationElevation(n) {
  const steps = Number(n);
  decorationToolElevation = Number.isFinite(steps) ? Math.max(-8, Math.min(8, Math.round(steps))) : 0;
  el.decorationElevationButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", parseInt(btn.dataset.elevation, 10) === decorationToolElevation);
  });
  el.decorationElevationLabel.textContent = decorationLiftLabel();
  if (currentTool.type === "decoration") {
    const model = findDecorationModel(currentTool.model, currentTool.pack);
    el.currentToolLabel.textContent = `decoration: ${model ? model.label : currentTool.model} · ${decorationLiftLabel()} · ${decorationScaleLabel()}`;
  }
}

function setDecorationRotation(deg) {
  decorationToolRotation = ((deg % 360) + 360) % 360;
  el.decorationRotationButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", parseInt(btn.dataset.rotation, 10) === decorationToolRotation);
  });
}

function makePaintedDecoration(row, col, layer) {
  const entry = {
    row,
    col,
    model: currentTool.model,
    rotation: decorationToolRotation,
    layer,
    pack: currentTool.pack,
  };
  if (decorationToolElevation) entry.elevation = decorationToolElevation;
  if (decorationToolScale !== 1) entry.scale = decorationToolScale;
  return entry;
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
  const entry = { row, col };
  const h = Math.round(walkwayToolHeight * 1000) / 1000;
  if (h) entry.height = h;
  const idx = findWalkwayIndex(row, col);
  if (idx === -1) state.walkways.push(entry);
  else state.walkways[idx] = entry;
  updateCellVisual(row, col);
}

function findLightIndex(row, col) {
  return state.lights.findIndex((l) => l.row === row && l.col === col);
}

function findLight(row, col) {
  return state.lights.find((l) => l.row === row && l.col === col) || null;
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
  if (currentTool.type === "light") {
    el.currentToolLabel.textContent = `light: ${LIGHT_PRESETS[lightToolPreset].label} · ${lightLiftLabel()}`;
  }
}

function setLightElevation(meters) {
  lightToolElevation = clampLightLift(meters);
  el.lightElevationButtons.querySelectorAll("button").forEach((btn) => {
    btn.classList.toggle("active", clampLightLift(btn.dataset.elevation) === lightToolElevation);
  });
  el.lightElevationLabel.textContent = lightLiftLabel();
  if (currentTool.type === "light") {
    el.currentToolLabel.textContent = `light: ${LIGHT_PRESETS[lightToolPreset].label} · ${lightLiftLabel()}`;
  }
}

function paintLight(row, col, button) {
  const idx = findLightIndex(row, col);
  if (button === 2) {
    if (idx !== -1) {
      state.lights.splice(idx, 1);
      updateCellVisual(row, col);
    }
    return;
  }
  const entry = makeLightEntry(row, col, lightToolPreset, lightToolElevation);
  if (idx === -1) state.lights.push(entry);
  else state.lights[idx] = entry;
  updateCellVisual(row, col);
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

function cellStyleFor(row, col) {
  const value = state.terrain[row][col];
  const gap = isGapCell(row, col);
  const background = value === GAP_VALUE ? "" : rgbString(heightColor(Math.max(0, value)));
  return { className: gap ? "cell gap" : "cell", background };
}

function renderGrid() {
  el.grid.innerHTML = "";
  el.grid.style.gridTemplateColumns = `repeat(${state.cols}, 32px)`;
  el.grid.style.gridTemplateRows = `repeat(${state.rows}, 32px)`;

  for (let row = 0; row < state.rows; row++) {
    for (let col = 0; col < state.cols; col++) {
      const cellDiv = document.createElement("div");
      cellDiv.dataset.row = String(row);
      cellDiv.dataset.col = String(col);
      applyCellVisual(cellDiv, row, col);

      cellDiv.addEventListener("mousedown", (e) => {
        e.preventDefault();
        if (mode === "combat") {
          // Single click only -- no drag-painting for spawn tiles, to avoid
          // accidentally assigning many slots at once while dragging.
          if (e.button !== 2) {
            const side = currentTool.type === "enemy-spawn" ? "enemy" : "player";
            toggleSpawn(side, row, col);
          }
          return;
        }
        if (currentTool.type === "mob") {
          if (e.button !== 2) {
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
          if (e.button !== 2) {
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
        isPainting = true;
        paintButtonHeld = e.button;
        paintedDecorationCellsThisStroke.clear();
        paintAtCell(row, col, e.button);
      });
      cellDiv.addEventListener("mouseenter", () => {
        hoverCell = { row, col };
        refreshBrushPreview();
        if (mode === "exploration" && isPainting) paintAtCell(row, col, paintButtonHeld);
      });
      cellDiv.addEventListener("contextmenu", (e) => e.preventDefault());

      el.grid.appendChild(cellDiv);
    }
  }
  refreshBrushPreview();
}

// Dispatches a paint action at (row, col) to the right handler for the currently
// selected tool -- terrain (height/gap) or decorations (prop/floor/eraser).
function paintAtCell(row, col, button) {
  forEachBrushCell(row, col, (r, c) => {
    if (currentTool.type === "decoration" || currentTool.type === "decoration-erase") {
      paintDecoration(r, c, button);
    } else if (currentTool.type === "ramp") {
      paintRamp(r, c, button);
    } else if (currentTool.type === "walkway") {
      paintWalkway(r, c, button);
    } else if (currentTool.type === "light") {
      paintLight(r, c, button);
    } else {
      paintCell(r, c, button);
    }
  });
  refreshBrushPreview();
}

function paintCell(row, col, button) {
  removeRamp(row, col);
  const isGap = button === 2 || currentTool.type === "gap";
  if (isGap) {
    addGap(row, col);
    updateCellVisual(row, col);
    return;
  }
  removeWalkway(row, col);
  removeGap(row, col);
  state.terrain[row][col] = currentTool.level;
  updateCellVisual(row, col);
}

function applyCellVisual(cellDiv, row, col) {
  const value = state.terrain[row][col];
  const ramp = findRamp(row, col);
  const style = cellStyleFor(row, col);
  cellDiv.className = style.className;
  cellDiv.style.backgroundColor = style.background || "";
  cellDiv.style.backgroundImage = "";
  cellDiv.innerHTML = "";
  cellDiv.title = isGapCell(row, col)
    ? `(${row}, ${col}) unwalkable · height ${Math.max(0, value)}`
    : `(${row}, ${col}) = ${value}`;

  if (ramp) {
    cellDiv.classList.add("ramp");
    cellDiv.style.background = `linear-gradient(${RAMP_GRADIENT[ramp.dir]}, ${rgbString(heightColor(ramp.from))}, ${rgbString(heightColor(ramp.to))})`;
    const glyph = document.createElement("span");
    glyph.className = "ramp-glyph";
    glyph.textContent = RAMP_GLYPH[ramp.dir];
    cellDiv.appendChild(glyph);
    cellDiv.title = `(${row}, ${col}) ramp ${ramp.from}→${ramp.to} ${ramp.dir}`;
  }

  const walkway = findWalkway(row, col);
  if (walkway && !ramp) {
    cellDiv.classList.add("walkway");
    const glyph = document.createElement("span");
    glyph.className = "walkway-glyph";
    glyph.textContent = "═";
    cellDiv.appendChild(glyph);
    cellDiv.title = `(${row}, ${col}) walkable gap · +${((Number(walkway.height) || 0) * 0.5).toFixed(2)}m`;
  }

  if (mode === "combat") {
    cellDiv.classList.add("dimmed");
    const side = findSpawnSide(row, col);
    if (side) {
      const idx = findSpawnSlot(side, row, col);
      const badge = document.createElement("span");
      badge.className = `spawn-badge ${side}`;
      badge.textContent = String(idx + 1);
      cellDiv.appendChild(badge);
      cellDiv.title = `(${row}, ${col}) -- ${side} spawn slot ${idx + 1}`;
    }
  } else {
    const mob = findMob(row, col);
    if (mob) {
      const marker = document.createElement("span");
      marker.className = "mob-marker";
      marker.textContent = String(mob.roster.length);
      cellDiv.appendChild(marker);
      cellDiv.title = `(${row}, ${col}) -- mob with ${mob.roster.length} enem${mob.roster.length === 1 ? "y" : "ies"}`;
    }

    const npc = findNpc(row, col);
    if (npc) {
      const marker = document.createElement("span");
      marker.className = "npc-marker";
      const label = (npc.name || "NPC").trim();
      marker.textContent = label ? label[0].toUpperCase() : "?";
      cellDiv.appendChild(marker);
      cellDiv.title = `(${row}, ${col}) -- NPC ${label || "untitled"}`;
    }

    const light = findLight(row, col);
    if (light) {
      const marker = document.createElement("span");
      marker.className = "light-marker";
      marker.style.background = `radial-gradient(circle, #fff6c8 0%, ${light.color || "#ff9e4d"} 70%)`;
      cellDiv.appendChild(marker);
    }

    const floors = findFloorDecorations(row, col);
    floors.forEach((floor) => {
      const model = findDecorationModel(floor.model, floor.pack);
      if (!model) return;
      const overlay = document.createElement("div");
      overlay.className = "cell-floor-overlay";
      overlay.style.backgroundImage = `url("/map-editor/${model.icon}")`;
      overlay.style.transform = `rotate(${floor.rotation}deg)`;
      cellDiv.appendChild(overlay);
    });
    if (floors.length > 1) {
      cellDiv.title = `(${row}, ${col}) -- ${floors.length} floors`;
    }

    const props = findPropDecorations(row, col);
    if (props.length > 0) {
      const badgeContainer = document.createElement("div");
      badgeContainer.className = "cell-prop-badges";
      props.forEach((entry) => {
        const model = findDecorationModel(entry.model, entry.pack);
        const icon = document.createElement("img");
        icon.className = "prop-badge-icon";
        icon.src = model ? "/map-editor/" + model.icon : "";
        icon.alt = "";
        icon.style.transform = `rotate(${entry.rotation}deg)`;
        badgeContainer.appendChild(icon);
      });
      cellDiv.appendChild(badgeContainer);
      cellDiv.title = `(${row}, ${col}) -- ${props.length} prop${props.length === 1 ? "" : "s"}`;
    }
  }
}

function updateCellVisual(row, col) {
  const cellDiv = el.grid.children[row * state.cols + col];
  if (!cellDiv) return;
  applyCellVisual(cellDiv, row, col);
}

window.addEventListener("mouseup", () => {
  isPainting = false;
  paintButtonHeld = -1;
  paintedDecorationCellsThisStroke.clear();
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
  state.blocked_edges = (state.blocked_edges || []).filter((e) => e && e.row < newRows && e.col < newCols);
  closeMobPanel();
  closeNpcPanel();
  updateSpawnCountLabels();
  updateRotateButtons();
  renderGrid();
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
  renderGrid();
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
  state.blocked_edges = Array.isArray(data.blocked_edges) ? data.blocked_edges : [];

  el.coordX.value = String(state.coords.x);
  el.coordY.value = String(state.coords.y);
  el.rowsInput.value = String(state.rows);
  el.colsInput.value = String(state.cols);

  updateSpawnCountLabels();
  updateRotateButtons();
  renderGrid();
}

// ---------------------------------------------------------------------------
// Misc
// ---------------------------------------------------------------------------

function setStatus(text) {
  el.statusText.textContent = text;
}

// ---------------------------------------------------------------------------
// Init
// ---------------------------------------------------------------------------

buildToolbar();
renderGrid();
setTool({ type: "height", level: 0 });
setBrushSize(1);
updateSpawnCountLabels();
updateRotateButtons();
loadEnemyTypes().then(() => loadNpcSprites());
loadDecorationModels();
setStatus("Ready. Paint the terrain, then Export JSON.");
el.grid.addEventListener("mouseleave", () => {
  hoverCell = null;
  clearBrushPreview();
});

// ---------------------------------------------------------------------------
// 3D Preview Tab
// ---------------------------------------------------------------------------

const elTabEditorBtn   = document.getElementById("tab-editor-btn");
const elTabPreviewBtn  = document.getElementById("tab-preview-btn");
const elPreviewPanel   = document.getElementById("preview-panel");
const elPreviewCanvas  = document.getElementById("preview3d-canvas");
const elPreviewStatus  = document.getElementById("preview-status");
const elPreviewLoadBtn = document.getElementById("preview-load-btn");
const elPreviewRefresh = document.getElementById("preview-refresh-btn");

let _previewInitialised = false;
let _currentTab = "editor"; // "editor" | "preview"

function showTab(tab) {
  _currentTab = tab;
  const isPreview = tab === "preview";

  document.getElementById("app-main").hidden = isPreview;
  elPreviewPanel.classList.toggle("visible", isPreview);

  elTabEditorBtn.classList.toggle("active",  !isPreview);
  elTabPreviewBtn.classList.toggle("active",  isPreview);

  if (isPreview) {
    if (!_previewInitialised) {
      Preview3D.init(elPreviewCanvas, (msg) => { elPreviewStatus.textContent = msg; });
      _previewInitialised = true;
      // Auto-load project root from IndexedDB (silent, best-effort)
      getProjectRoot().then((root) => {
        if (root) {
          Preview3D.setProjectRoot(root);
          elPreviewStatus.textContent = "Project folder loaded. Rendering…";
        }
        Preview3D.render(state);
      });
    } else {
      Preview3D.resize();
      Preview3D.render(state);
    }
  }
}

elTabEditorBtn.addEventListener("click",  () => showTab("editor"));
elTabPreviewBtn.addEventListener("click", () => showTab("preview"));

elPreviewLoadBtn.addEventListener("click", async () => {
  try {
    const root = await pickProjectRoot();
    Preview3D.setProjectRoot(root);
    elPreviewStatus.textContent = "Project folder loaded. Rendering…";
    Preview3D.render(state);
  } catch (err) {
    elPreviewStatus.textContent = `Error: ${err.message}`;
  }
});

elPreviewRefresh.addEventListener("click", () => {
  Preview3D.resize();
  Preview3D.render(state);
});

window.addEventListener("resize", () => {
  if (_currentTab === "preview") Preview3D.resize();
});

window.addEventListener("keydown", (e) => {
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  const typing = e.target.closest("input, textarea, select");
  if (typing) return;
  const key = e.key.toLowerCase();
  if (e.repeat && key !== "arrowup" && key !== "arrowdown") return;
  if (key === "arrowleft" || key === "arrowright" || key === "," || key === ".") {
    e.preventDefault();
    setDecorationRotation(decorationToolRotation + ((key === "arrowright" || key === ".") ? 90 : -90));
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
    if (currentTool.type === "light") setLightElevation(lightToolElevation + delta * LIGHT_LIFT_STEP);
    else setDecorationElevation(decorationToolElevation + delta);
    return;
  }
  if (key === "b") setTool({ type: "walkway" });
  if (key === "l") setTool({ type: "light" });
});
