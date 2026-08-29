/**
 * Character Editor — app.js
 *
 * Reads/writes StatsResource .tres files from
 *   data/models/world/stats/hero/   (type = "hero")
 *   data/models/world/stats/mob/    (type = "mob")
 *
 * On mob save/delete also keeps tools/map-editor/enemy_types.json in sync.
 * Manages the player roster manifest at data/models/world/stats/player_roster.json.
 *
 * StatsResource .tres format (mirrors archer.tres / skeleton.tres):
 *
 *   [gd_resource type="Resource" script_class="StatsResource" load_steps=N format=3 uid="uid://..."]
 *   [ext_resource type="Script" path="res://data/models/world/stats/stats_res.gd" id="1_xxxxx"]
 *   [ext_resource type="Resource" path="res://data/models/world/spells/X.tres" id="spell_1"]
 *   ...
 *   [resource]
 *   script = ExtResource("1_xxxxx")
 *   override_name = ""
 *   expertise = "Knight"
 *   strategy = 0
 *   level = 1
 *   sprite = "res://assets/textures/actor/character/chr_pawn_knight.png"
 *   movement = 4
 *   jump = 2.0
 *   max_health = 40
 *   attack_range = 1
 *   attack_power = 10
 *   mp_max = 4
 *   ap_max = 18
 *   spells = [ExtResource("spell_1"), ...]
 *   loot_items = [ExtResource("drop_1"), ...]      (mobs)
 *   loot_chances = Array[float]([60.0, 12.0])     (mobs)
 */

import { getReadyDir, getOrPickReadyDir, clearProjectRoot, resPathToBlobUrl } from "../shared/fs-store.js";

// ── Path constants (relative to project root)
const STATS_SUBPATH      = "data/models/world/stats";
const SPELLS_SUBPATH     = "data/models/world/spells";
const ITEMS_SUBPATH      = "data/models/world/items";
const INVENTORY_FILENAME = "player_inventory.json";
const STATS_SCRIPT_PATH  = "res://data/models/world/stats/stats_res.gd";
const ENEMY_TYPES_PATH   = ["tools", "map-editor"]; // path segments under project root
const ROSTER_FILENAME    = "player_roster.json";
const SPRITE_BASE_HERO   = "res://assets/textures/actor/character/";
const SPRITE_BASE_MOB    = "res://assets/textures/actor/mob/";

const STRATEGY_LABELS    = ["Tank", "Flank", "Physical", "Distance", "Support"];

// ─────────────────────────────────────────────────────────────────────────────
// State
// ─────────────────────────────────────────────────────────────────────────────

/** @type {FileSystemDirectoryHandle|null} root project handle */
let rootHandle    = null;
/** @type {FileSystemDirectoryHandle|null} stats/ handle */
let statsHandle   = null;
/** @type {FileSystemDirectoryHandle|null} stats/hero/ handle */
let heroHandle    = null;
/** @type {FileSystemDirectoryHandle|null} stats/mob/ handle */
let mobHandle     = null;
/** @type {FileSystemDirectoryHandle|null} spells/ handle */
let spellsHandle  = null;
/** @type {FileSystemDirectoryHandle|null} items/ handle */
let itemsHandle   = null;

/** @type {string|null} UID of stats_res.gd, read from .uid sidecar */
let statsScriptUID = null;
/** @type {string|null} internal ref id for stats_res.gd in .tres, e.g. "1_ednwr" */
let statsScriptRefId = null;

/**
 * @typedef {{
 *   filename: string,
 *   type: "hero"|"mob",
 *   fileHandle: FileSystemFileHandle|null,
 *   uid: string,
 *   override_name: string,
 *   expertise: string,
 *   strategy: number,
 *   level: number,
 *   sprite: string,
 *   _spritePreviewUrl: string,
 *   movement: number,
 *   jump: number,
 *   max_health: number,
 *   mp_max: number,
 *   ap_max: number,
 *   attack_range: number,
 *   attack_power: number,
 *   xp_reward: number,
 *   spells: string[],   // filenames of assigned spell .tres files, in order
 *   loot_drops: { res_path: string, chance: number }[],  // mob drop table
 *   isNew: boolean,
 *   isModified: boolean,
 *   isDeleted: boolean,
 * }} CharEntry
 */

/** @type {CharEntry[]} */
let characters = [];
/** @type {CharEntry|null} */
let activeChar = null;

/** @type {{ filename, spell_name, ap_cost, icon, uid }[]} all loaded spells (for picker) */
let availableSpells = [];

/** @type {string[]} hero filenames (without extension) in roster order */
let roster = [];
let rosterModified = false;

/**
 * @typedef {{ res_path: string, item_name: string, item_type: number, equip_slot: number, ap_cost: number, icon: string, uid: string, previewUrl: string }} ItemMeta
 */
/** @type {ItemMeta[]} all loaded ItemResource entries (from items/ directory) */
let availableItems = [];
/** Inventory data: { party_bag, equipment, fils } */
let inventoryData = { party_bag: {}, equipment: {}, fils: 0 };
let inventoryModified = false;

/** Active type filter: "all" | "hero" | "mob" */
let typeFilter = "all";

// ─────────────────────────────────────────────────────────────────────────────
// DOM refs
// ─────────────────────────────────────────────────────────────────────────────
const el = {
  loadBtn:         document.getElementById("load-btn"),
  changeFolderBtn: document.getElementById("change-folder-btn"),
  newCharBtn:      document.getElementById("new-char-btn"),
  charSearch:      document.getElementById("char-search"),
  charList:        document.getElementById("char-list"),
  typeBtns:        document.querySelectorAll(".filter-btn"),
  apiWarning:      document.getElementById("api-warning"),
  emptyState:      document.getElementById("empty-state"),
  charForm:        document.getElementById("char-form"),
  formCharName:    document.getElementById("form-char-name"),
  formFilename:    document.getElementById("form-filename"),
  formTypeBadge:   document.getElementById("form-type-badge"),
  statusBar:       document.getElementById("status-bar"),
  // Identity
  fOverrideName:   document.getElementById("f-override-name"),
  fExpertise:      document.getElementById("f-expertise"),
  fType:           document.getElementById("f-type"),
  fStrategy:       document.getElementById("f-strategy"),
  fLevel:          document.getElementById("f-level"),
  // Sprite
  fSpritePath:     document.getElementById("f-sprite-path"),
  fSpriteFile:     document.getElementById("f-sprite-file"),
  fIdleSpritePath: document.getElementById("f-idle-sprite-path"),
  fWalkSpritePath: document.getElementById("f-walk-sprite-path"),
  fBackIdleSpritePath: document.getElementById("f-back-idle-sprite-path"),
  fBackWalkSpritePath: document.getElementById("f-back-walk-sprite-path"),
  fIdleFrames:     document.getElementById("f-idle-frames"),
  fIdleFps:        document.getElementById("f-idle-fps"),
  fWalkFrames:     document.getElementById("f-walk-frames"),
  fWalkFps:        document.getElementById("f-walk-fps"),
  spritePreview:   document.getElementById("sprite-preview-box"),
  // Base stats
  fMaxHealth:      document.getElementById("f-max-health"),
  fMovement:       document.getElementById("f-movement"),
  fMpMax:          document.getElementById("f-mp-max"),
  fApMax:          document.getElementById("f-ap-max"),
  fVitality:       document.getElementById("f-vitality"),
  fStrength:       document.getElementById("f-strength"),
  fAgility:        document.getElementById("f-agility"),
  fIntelligence:   document.getElementById("f-intelligence"),
  fWisdom:         document.getElementById("f-wisdom"),
  fCritRate:       document.getElementById("f-crit-rate"),
  fCritDamage:     document.getElementById("f-crit-damage"),
  fCastRange:      document.getElementById("f-cast-range"),
  fPower:          document.getElementById("f-power"),
  fXpReward:       document.getElementById("f-xp-reward"),
  // Spell assignment
  spellSlots:      document.getElementById("spell-slots"),
  spellSelect:     document.getElementById("spell-select"),
  spellAddBtn:     document.getElementById("spell-add-btn"),
  lootSection:     document.getElementById("loot-section"),
  lootRows:        document.getElementById("loot-rows"),
  lootEmptyHint:   document.getElementById("loot-empty-hint"),
  lootItemSearch:  document.getElementById("loot-item-search"),
  lootItemResults: document.getElementById("loot-item-results"),
  lootAddBtn:      document.getElementById("loot-add-btn"),
  // Form actions
  revertBtn:       document.getElementById("revert-btn"),
  deleteBtn:       document.getElementById("delete-btn"),
  // Roster
  rosterPanel:     document.getElementById("roster-panel"),
  rosterList:      document.getElementById("roster-list"),
  rosterSaveBtn:   document.getElementById("roster-save-btn"),
  rosterHeroSelect:document.getElementById("roster-hero-select"),
  rosterAddBtn:    document.getElementById("roster-add-btn"),
  // Inventory
  invToggleBtn:    document.getElementById("inv-toggle-btn"),
  inventoryPanel:  document.getElementById("inventory-panel"),
  invSaveBtn:      document.getElementById("inv-save-btn"),
  invEquipList:    document.getElementById("inv-equip-list"),
  invBagList:      document.getElementById("inv-bag-list"),
  invItemSelect:   document.getElementById("inv-item-select"),
  invItemQty:      document.getElementById("inv-item-qty"),
  invAddBtn:       document.getElementById("inv-add-btn"),
  fFils:           document.getElementById("f-fils"),
};

// ─────────────────────────────────────────────────────────────────────────────
// Init
// ─────────────────────────────────────────────────────────────────────────────

if (!("showDirectoryPicker" in window)) {
  el.apiWarning.style.display = "block";
  el.loadBtn.disabled = true;
  setStatus("⚠️ File System Access API not supported — please use Chrome or Edge.", true);
} else {
  autoLoad();
}

el.loadBtn.addEventListener("click", openFolder);
el.changeFolderBtn.addEventListener("click", changeFolder);
el.newCharBtn.addEventListener("click", createNewChar);
el.charSearch.addEventListener("input", () => renderList());
el.charForm.addEventListener("submit", saveChar);
el.revertBtn.addEventListener("click", revertForm);
el.deleteBtn.addEventListener("click", deleteChar);
el.fSpriteFile.addEventListener("change", handleSpritePicked);
el.spellAddBtn.addEventListener("click", addSpellSlot);
el.lootAddBtn.addEventListener("click", addLootDrop);
el.lootItemSearch.addEventListener("input", () => {
  lootSearchHighlight = 0;
  renderLootItemResults(el.lootItemSearch.value);
});
el.lootItemSearch.addEventListener("focus", () => renderLootItemResults(el.lootItemSearch.value));
el.lootItemSearch.addEventListener("keydown", handleLootSearchKeydown);
document.addEventListener("click", (e) => {
  if (el.lootSection && !el.lootSection.contains(e.target)) hideLootItemResults();
});
el.rosterSaveBtn.addEventListener("click", saveRoster);
el.rosterAddBtn.addEventListener("click", addToRoster);
el.rosterHeroSelect.addEventListener("change", () => {
  el.rosterAddBtn.disabled = !el.rosterHeroSelect.value;
});
el.invToggleBtn.addEventListener("click", toggleInventoryPanel);
el.invSaveBtn.addEventListener("click", saveInventory);
el.invAddBtn.addEventListener("click", addItemToBag);
el.invItemSelect.addEventListener("change", () => {
  el.invAddBtn.disabled = !el.invItemSelect.value;
});
el.fFils.addEventListener("change", () => {
  inventoryData.fils = Math.max(0, parseInt(el.fFils.value) || 0);
  inventoryModified = true;
});

el.typeBtns.forEach(btn => {
  btn.addEventListener("click", () => {
    el.typeBtns.forEach(b => b.classList.remove("active"));
    btn.classList.add("active");
    typeFilter = btn.dataset.type;
    renderList();
  });
});

// Mark modified on any form field change
[el.fOverrideName, el.fExpertise, el.fType, el.fStrategy, el.fLevel,
 el.fSpritePath, el.fIdleSpritePath, el.fWalkSpritePath, el.fBackIdleSpritePath, el.fBackWalkSpritePath,
 el.fIdleFrames, el.fIdleFps, el.fWalkFrames, el.fWalkFps,
 el.fMaxHealth, el.fMovement, el.fMpMax, el.fApMax,
 el.fVitality, el.fStrength, el.fAgility, el.fIntelligence, el.fWisdom, el.fCritRate, el.fCritDamage, el.fXpReward].forEach(f => {
  f.addEventListener("change", markModified);
});
el.fOverrideName.addEventListener("input", () => {
  el.formCharName.textContent = displayName(
    el.fOverrideName.value, el.fExpertise.value
  );
  markModified();
});
el.fExpertise.addEventListener("input", () => {
  el.formCharName.textContent = displayName(
    el.fOverrideName.value, el.fExpertise.value
  );
  markModified();
});
el.fType.addEventListener("change", () => {
  updateTypeBadge(el.fType.value);
  markModified();
});

// ─────────────────────────────────────────────────────────────────────────────
// Auto-load / folder access
// ─────────────────────────────────────────────────────────────────────────────

async function autoLoad() {
  try {
    const { root, dir } = await getReadyDir(STATS_SUBPATH);
    rootHandle  = root;
    statsHandle = dir;
    await initSubHandles();
    setStatus("Auto-loaded — loading characters and spells…");
    await Promise.all([loadAvailableSpells(), loadAllCharacters()]);
    await loadRoster();
    await loadInventory();
    el.newCharBtn.disabled = false;
    el.invToggleBtn.disabled = false;
    el.loadBtn.style.display       = "none";
    el.changeFolderBtn.style.display = "";
  } catch (e) {
    if (e.message === "NO_ROOT") {
      setStatus("Click \"Load Characters\" to pick your project folder once.");
    } else if (e.message === "PERMISSION_DENIED") {
      setStatus("Permission denied — click \"Load Characters\" to re-authorise.", true);
    } else {
      setStatus("Could not find stats folder in stored project root. Click \"Load Characters\".", true);
    }
  }
}

async function openFolder() {
  try {
    const { root, dir } = await getOrPickReadyDir(STATS_SUBPATH);
    rootHandle  = root;
    statsHandle = dir;
    await initSubHandles();
    setStatus("Loading characters and spells…");
    await Promise.all([loadAvailableSpells(), loadAllCharacters()]);
    await loadRoster();
    await loadInventory();
    el.newCharBtn.disabled = false;
    el.invToggleBtn.disabled = false;
    el.loadBtn.style.display         = "none";
    el.changeFolderBtn.style.display = "";
  } catch (e) {
    if (e.name === "AbortError") return; // user cancelled picker — silent
    setStatus(e.message, true);
  }
}

async function changeFolder() {
  await clearProjectRoot();
  rootHandle = statsHandle = heroHandle = mobHandle = spellsHandle = itemsHandle = null;
  characters = []; activeChar = null; availableSpells = []; roster = [];
  availableItems = []; inventoryData = { party_bag: {}, equipment: {}, fils: 0 };
  el.loadBtn.style.display         = "";
  el.changeFolderBtn.style.display = "none";
  el.newCharBtn.disabled = true;
  el.invToggleBtn.disabled = true;
  el.rosterSaveBtn.disabled = true;
  el.rosterHeroSelect.disabled = true;
  el.rosterAddBtn.disabled = true;
  renderList();
  renderRoster();
  el.charForm.style.display  = "none";
  el.emptyState.style.display = "flex";
  setStatus("Project root cleared. Click \"Load Characters\" to pick again.");
}

async function initSubHandles() {
  heroHandle   = await statsHandle.getDirectoryHandle("hero",  { create: false });
  mobHandle    = await statsHandle.getDirectoryHandle("mob",   { create: false });
  spellsHandle = await rootHandle.getDirectoryHandle("data", { create: false })
                   .then(d => d.getDirectoryHandle("models", { create: false }))
                   .then(d => d.getDirectoryHandle("world",  { create: false }))
                   .then(d => d.getDirectoryHandle("spells", { create: false }));
  try {
    itemsHandle = await rootHandle.getDirectoryHandle("data", { create: false })
                   .then(d => d.getDirectoryHandle("models", { create: false }))
                   .then(d => d.getDirectoryHandle("world",  { create: false }))
                   .then(d => d.getDirectoryHandle("items",  { create: false }));
  } catch (_) {
    itemsHandle = null; // items folder may not exist yet — graceful fallback
  }

  // Read stats_res.gd UID from .uid sidecar
  try {
    const uidFile = await statsHandle.getFileHandle("stats_res.gd.uid", { create: false });
    const text = await (await uidFile.getFile()).text();
    const m = text.match(/uid:\/\/[a-z0-9]+/);
    if (m) statsScriptUID = m[0];
  } catch (_) { /* sidecar absent — uid will be omitted from ext_resource */ }
}

// ─────────────────────────────────────────────────────────────────────────────
// Load available spells (for picker + slot rendering)
// ─────────────────────────────────────────────────────────────────────────────

async function loadAvailableSpells() {
  availableSpells = [];
  for await (const [name, handle] of spellsHandle.entries()) {
    if (handle.kind !== "file" || !name.endsWith(".tres")) continue;
    try {
      const text = await (await handle.getFile()).text();
      const spell_name = parseTresValue(text, "spell_name") || name.replace(".tres", "");
      const ap_cost    = parseInt(parseTresValue(text, "ap_cost") ?? "7");
      const icon       = parseTresValue(text, "icon") || "";
      const uid        = extractResourceUid(text);
      const previewUrl = await resPathToBlobUrl(icon);
      availableSpells.push({ filename: name, spell_name, ap_cost, icon, uid, previewUrl });
    } catch (e) { console.warn("Skipping spell", name, e); }
  }
  availableSpells.sort((a, b) => a.spell_name.localeCompare(b.spell_name));
  rebuildSpellSelect();
}

function rebuildSpellSelect() {
  el.spellSelect.innerHTML = '<option value="">— pick a spell to add —</option>';
  for (const s of availableSpells) {
    const opt = document.createElement("option");
    opt.value = s.filename;
    opt.textContent = `${s.spell_name} (${s.ap_cost} AP)`;
    el.spellSelect.appendChild(opt);
  }
}

/** Extract uid="uid://..." from the [gd_resource ...] header line. */
function extractResourceUid(text) {
  const m = text.match(/\[gd_resource[^\]]*uid="(uid:\/\/[^"]+)"/);
  return m ? m[1] : "";
}

// ─────────────────────────────────────────────────────────────────────────────
// Load all characters
// ─────────────────────────────────────────────────────────────────────────────

async function loadAllCharacters() {
  characters = [];
  await loadFromDir(heroHandle, "hero");
  await loadFromDir(mobHandle,  "mob");
  characters.sort((a, b) => displayName(a.override_name, a.expertise)
    .localeCompare(displayName(b.override_name, b.expertise)));
  renderList();
  setStatus(`Loaded ${characters.length} character(s).`);
}

async function loadFromDir(dirHandle, type) {
  for await (const [name, handle] of dirHandle.entries()) {
    if (handle.kind !== "file" || !name.endsWith(".tres")) continue;
    try {
      const text = await (await handle.getFile()).text();
      const char = parseCharTres(text, name, type);
      char.fileHandle = handle;
      const fullUrl = await resPathToBlobUrl(char.sprite);
      char._spritePreviewUrl = await cropTopFrameToDataUrl(fullUrl);
      characters.push(char);
    } catch (e) { console.warn("Skipping", name, e); }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// .tres parser
// ─────────────────────────────────────────────────────────────────────────────

function parseTresValue(text, key, fallback = null) {
  const re = new RegExp(`^${key}\\s*=\\s*(.+)$`, "m");
  const m = text.match(re);
  if (!m) return fallback;
  const v = m[1].trim();
  if (v.startsWith('"') && v.endsWith('"')) return v.slice(1, -1);
  if (v === "true") return "true";
  if (v === "false") return "false";
  return v;
}

/** Parse the spells array line: spells = [ExtResource("spell_1"), ...] → filenames */
function parseSpellsArray(text) {
  // Build a map: id → path from ext_resource lines
  const pathMap = {};
  const extRe = /\[ext_resource type="Resource"[^\]]*path="([^"]+\.tres)"[^\]]*id="([^"]+)"\]/g;
  let m;
  while ((m = extRe.exec(text)) !== null) {
    const path = m[1]; // e.g. res://data/models/world/spells/archer_shot.tres
    const id   = m[2]; // e.g. spell_1
    pathMap[id] = path.split("/").pop(); // filename only
  }

  // Parse the spells = [...] line
  const spellsLine = text.match(/^spells\s*=\s*\[([^\]]*)\]/m);
  if (!spellsLine || !spellsLine[1].trim()) return [];

  const ids = [...spellsLine[1].matchAll(/ExtResource\("([^"]+)"\)/g)].map(x => x[1]);
  return ids.map(id => pathMap[id]).filter(Boolean);
}

/** Parse loot_items + loot_chances into [{ res_path, chance }]. */
function parseLootDrops(text) {
  const pathMap = {};
  const extRe = /\[ext_resource type="Resource"[^\]]*path="([^"]+\.tres)"[^\]]*id="([^"]+)"\]/g;
  let m;
  while ((m = extRe.exec(text)) !== null) {
    pathMap[m[2]] = m[1];
  }

  const itemsRaw = parseTresValue(text, "loot_items", "");
  const chancesRaw = parseTresValue(text, "loot_chances", "");
  if (!itemsRaw) return [];

  const ids = [...String(itemsRaw).matchAll(/ExtResource\("([^"]+)"\)/g)].map(x => x[1]);
  const strippedChances = String(chancesRaw)
    .replace(/^Array\[float\]\(/, "")
    .replace(/^PackedFloat32Array\(/, "");
  const chances = [...strippedChances.matchAll(/-?\d+(?:\.\d+)?/g)].map(x => parseFloat(x[0]));

  return ids.map((id, i) => ({
    res_path: pathMap[id] || "",
    chance: Number.isFinite(chances[i]) ? chances[i] : 100,
  })).filter(d => d.res_path);
}

/** Extract the stats_res.gd ext_resource id (e.g. "1_ednwr") */
function parseStatsScriptRefId(text) {
  const m = text.match(/\[ext_resource type="Script"[^\]]*path="[^"]*stats_res\.gd"[^\]]*id="([^"]+)"\]/);
  return m ? m[1] : null;
}

function parseCharTres(text, filename, type) {
  const uid = extractResourceUid(text);
  return {
    filename,
    type,
    fileHandle: null,
    uid,
    override_name: parseTresValue(text, "override_name") ?? "",
    expertise:     parseTresValue(text, "expertise")     ?? "",
    strategy:      parseInt(parseTresValue(text, "strategy") ?? "0"),
    level:         parseInt(parseTresValue(text, "level")    ?? "1"),
    sprite:        parseTresValue(text, "sprite")         ?? "",
    idle_sprite:   parseTresValue(text, "idle_sprite")    ?? "",
    walk_sprite:   parseTresValue(text, "walk_sprite")    ?? "",
    back_idle_sprite: parseTresValue(text, "back_idle_sprite") ?? "",
    back_walk_sprite: parseTresValue(text, "back_walk_sprite") ?? "",
    idle_frames:   parseInt(parseTresValue(text, "idle_frames") ?? "0"),
    idle_fps:      parseFloat(parseTresValue(text, "idle_fps") ?? "8"),
    walk_frames:   parseInt(parseTresValue(text, "walk_frames") ?? "0"),
    walk_fps:      parseFloat(parseTresValue(text, "walk_fps") ?? "10"),
    _spritePreviewUrl: "",
    movement:      parseInt(parseTresValue(text, "movement")     ?? "3"),
    max_health:    parseInt(parseTresValue(text, "max_health")   ?? "30"),
    mp_max:        parseInt(parseTresValue(text, "mp_max")       ?? "6"),
    ap_max:        parseInt(parseTresValue(text, "ap_max")       ?? "15"),
    vitality:      parseInt(parseTresValue(text, "vitality")     ?? "0"),
    strength:      parseInt(parseTresValue(text, "strength")     ?? "0"),
    agility:       parseInt(parseTresValue(text, "agility")      ?? "0"),
    intelligence:  parseInt(parseTresValue(text, "intelligence") ?? "0"),
    wisdom:        parseInt(parseTresValue(text, "wisdom")       ?? "0"),
    crit_rate:     parseFloat(parseTresValue(text, "crit_rate")  ?? "10"),
    crit_damage:   parseFloat(parseTresValue(text, "crit_damage")?? "50"),
    cast_range:    parseInt(parseTresValue(text, "cast_range")   ?? "0"),
    power:         parseInt(parseTresValue(text, "power")        ?? "0"),
    xp_reward:     parseInt(parseTresValue(text, "xp_reward")    ?? "0"),
    spells:        parseSpellsArray(text),
    loot_drops:    parseLootDrops(text),
    isNew:         false,
    isModified:    false,
    isDeleted:     false,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// .tres serializer
// ─────────────────────────────────────────────────────────────────────────────

function serializeCharTres(char) {
  // Resolve each spell's UID from the availableSpells list
  const spellEntries = char.spells.map((filename, i) => {
    const spell = availableSpells.find(s => s.filename === filename);
    const path  = `res://data/models/world/spells/${filename}`;
    const uid   = spell?.uid ? ` uid="${spell.uid}"` : "";
    return { id: `spell_${i + 1}`, path, uid };
  });

  const lootDrops = char.type === "mob" ? (char.loot_drops || []) : [];
  const dropPathToId = {};
  const dropEntries = [];
  for (const drop of lootDrops) {
    if (!drop.res_path) continue;
    if (!dropPathToId[drop.res_path]) {
      const item = availableItems.find(i => i.res_path === drop.res_path);
      const id = `drop_${dropEntries.length + 1}`;
      dropPathToId[drop.res_path] = id;
      dropEntries.push({
        id,
        path: drop.res_path,
        uid: item?.uid ? ` uid="${item.uid}"` : "",
      });
    }
  }

  const scriptRefId = statsScriptRefId || "1_stats";
  const uidAttr     = statsScriptUID ? ` uid="${statsScriptUID}"` : "";
  const loadSteps   = 2 + spellEntries.length + dropEntries.length;
  const charUidAttr = char.uid ? ` uid="${char.uid}"` : "";


  let out = `[gd_resource type="Resource" script_class="StatsResource" load_steps=${loadSteps} format=3${charUidAttr}]\n\n`;
  out += `[ext_resource type="Script"${uidAttr} path="${STATS_SCRIPT_PATH}" id="${scriptRefId}"]\n`;

  for (const e of spellEntries) {
    out += `[ext_resource type="Resource"${e.uid} path="${e.path}" id="${e.id}"]\n`;
  }
  for (const e of dropEntries) {
    out += `[ext_resource type="Resource"${e.uid} path="${e.path}" id="${e.id}"]\n`;
  }

  out += `\n[resource]\n`;
  out += `script = ExtResource("${scriptRefId}")\n`;
  out += `override_name = "${char.override_name}"\n`;
  out += `expertise = "${char.expertise}"\n`;
  out += `strategy = ${char.strategy}\n`;
  out += `level = ${char.level}\n`;
  out += `sprite = "${char.sprite}"\n`;
  out += `idle_sprite = "${char.idle_sprite ?? ""}"\n`;
  out += `walk_sprite = "${char.walk_sprite ?? ""}"\n`;
  out += `back_idle_sprite = "${char.back_idle_sprite ?? ""}"\n`;
  out += `back_walk_sprite = "${char.back_walk_sprite ?? ""}"\n`;
  out += `idle_frames = ${char.idle_frames ?? 0}\n`;
  out += `idle_fps = ${Number(char.idle_fps ?? 8)}\n`;
  out += `walk_frames = ${char.walk_frames ?? 0}\n`;
  out += `walk_fps = ${Number(char.walk_fps ?? 10)}\n`;
  out += `movement = ${char.movement}\n`;
  out += `max_health = ${char.max_health}\n`;
  out += `vitality = ${char.vitality ?? 0}\n`;
  out += `strength = ${char.strength ?? 0}\n`;
  out += `agility = ${char.agility ?? 0}\n`;
  out += `intelligence = ${char.intelligence ?? 0}\n`;
  out += `wisdom = ${char.wisdom ?? 0}\n`;
  out += `crit_rate = ${Number(char.crit_rate ?? 10)}\n`;
  out += `crit_damage = ${Number(char.crit_damage ?? 50)}\n`;
  out += `cast_range = ${char.cast_range ?? 0}\n`;
  out += `power = ${char.power ?? 0}\n`;
  out += `mp_max = ${char.mp_max}\n`;
  out += `ap_max = ${char.ap_max}\n`;

  const xpReward = char.type === "mob" ? (parseInt(char.xp_reward) || 0) : 0;
  out += `xp_reward = ${xpReward}\n`;

  if (spellEntries.length === 0) {
    out += `spells = []\n`;
  } else {
    out += `spells = [${spellEntries.map(e => `ExtResource("${e.id}")`).join(", ")}]\n`;
  }

  const validDrops = lootDrops.filter(d => d.res_path && dropPathToId[d.res_path]);
  if (validDrops.length === 0) {
    out += `loot_items = []\n`;
    out += `loot_chances = []\n`;
  } else {
    out += `loot_items = [${validDrops.map(d => `ExtResource("${dropPathToId[d.res_path]}")`).join(", ")}]\n`;
    out += `loot_chances = Array[float]([${validDrops.map(d => {
      const n = Number(d.chance);
      return (Number.isFinite(n) ? Math.min(100, Math.max(0, n)) : 100).toFixed(1);
    }).join(", ")}])\n`;
  }

  return out;
}

// ─────────────────────────────────────────────────────────────────────────────
// Character list rendering
// ─────────────────────────────────────────────────────────────────────────────

function renderList() {
  el.charList.innerHTML = "";
  const q = el.charSearch.value.toLowerCase();

  const visible = characters.filter(c => {
    if (c.isDeleted) return false;
    if (typeFilter !== "all" && c.type !== typeFilter) return false;
    const name = displayName(c.override_name, c.expertise).toLowerCase();
    return name.includes(q) || c.filename.toLowerCase().includes(q);
  });

  if (visible.length === 0) {
    el.charList.innerHTML = `<div style="color:var(--muted);font-size:0.8rem;padding:0.5rem;text-align:center">
      ${characters.length === 0 ? "No characters loaded" : "No results"}
    </div>`;
    return;
  }

  for (const char of visible) {
    const card = document.createElement("div");
    card.className = "char-card" + (char === activeChar ? " active" : "");

    // Sprite
    const spriteEl = document.createElement("div");
    spriteEl.className = "char-card-sprite";
    if (char._spritePreviewUrl) {
      const img = document.createElement("img");
      img.src = char._spritePreviewUrl;
      img.onerror = () => { spriteEl.textContent = typeEmoji(char.type); };
      spriteEl.appendChild(img);
    } else {
      spriteEl.textContent = typeEmoji(char.type);
    }
    card.appendChild(spriteEl);

    // Info
    const tagHtml = char.isNew ? '<span class="tag-new">NEW</span>' :
                    char.isModified ? '<span class="tag-modified">MOD</span>' : "";
    const info = document.createElement("div");
    info.className = "char-card-info";
    info.innerHTML = `
      <div class="char-card-name">${esc(displayName(char.override_name, char.expertise))}${tagHtml}</div>
      <div class="char-card-meta">${esc(char.expertise || "—")} · Lv${char.level} · ${STRATEGY_LABELS[char.strategy] || "?"}</div>
    `;
    card.appendChild(info);

    // Type badge
    const badge = document.createElement("span");
    badge.className = `type-badge ${char.type}`;
    badge.textContent = char.type === "hero" ? "Hero" : "Mob";
    card.appendChild(badge);

    card.addEventListener("click", () => selectChar(char));
    el.charList.appendChild(card);
  }
}

function typeEmoji(type) { return type === "hero" ? "🧙" : "💀"; }
function displayName(override, expertise) {
  return (override && override.trim()) ? override.trim()
       : (expertise && expertise.trim()) ? expertise.trim()
       : "Unnamed";
}
function esc(s) {
  return String(s).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;");
}

// ─────────────────────────────────────────────────────────────────────────────
// Form
// ─────────────────────────────────────────────────────────────────────────────

function selectChar(char) {
  activeChar = char;
  populateForm(char);
  renderList();
  el.emptyState.style.display = "none";
  el.charForm.style.display   = "flex";
}

function populateForm(char) {
  el.formCharName.textContent  = displayName(char.override_name, char.expertise);
  el.formFilename.textContent  = `${char.type}/${char.filename}`;
  el.fOverrideName.value = char.override_name;
  el.fExpertise.value    = char.expertise;
  el.fType.value         = char.type;
  el.fStrategy.value     = char.strategy;
  el.fLevel.value        = char.level;
  el.fSpritePath.value   = char.sprite;
  el.fIdleSpritePath.value = char.idle_sprite ?? "";
  el.fWalkSpritePath.value = char.walk_sprite ?? "";
  el.fBackIdleSpritePath.value = char.back_idle_sprite ?? "";
  el.fBackWalkSpritePath.value = char.back_walk_sprite ?? "";
  el.fIdleFrames.value   = char.idle_frames ?? 0;
  el.fIdleFps.value      = char.idle_fps ?? 8;
  el.fWalkFrames.value   = char.walk_frames ?? 0;
  el.fWalkFps.value      = char.walk_fps ?? 10;
  el.fMaxHealth.value    = char.max_health;
  el.fMovement.value     = char.movement;
  el.fMpMax.value        = char.mp_max;
  el.fApMax.value        = char.ap_max;
  el.fVitality.value     = char.vitality ?? 0;
  el.fStrength.value     = char.strength ?? 0;
  el.fAgility.value      = char.agility ?? 0;
  el.fIntelligence.value = char.intelligence ?? 0;
  el.fWisdom.value       = char.wisdom ?? 0;
  el.fCritRate.value     = char.crit_rate ?? 10;
  el.fCritDamage.value   = char.crit_damage ?? 50;
  el.fCastRange.value    = char.cast_range ?? 0;
  el.fPower.value        = char.power ?? 0;
  el.fXpReward.value     = char.xp_reward ?? 0;
  updateTypeBadge(char.type);
  refreshSpritePreview(char._spritePreviewUrl || char.sprite);
  renderSpellSlots(char.spells);
  renderLootRows(char.loot_drops || []);
  selectedLootItemPath = "";
  el.lootItemSearch.value = "";
  el.lootAddBtn.disabled = true;
  hideLootItemResults();
}

function readForm() {
  return {
    override_name: el.fOverrideName.value.trim(),
    expertise:     el.fExpertise.value.trim(),
    type:          el.fType.value,
    strategy:      parseInt(el.fStrategy.value) || 0,
    level:         parseInt(el.fLevel.value) || 1,
    sprite:        el.fSpritePath.value.trim(),
    idle_sprite:   el.fIdleSpritePath.value.trim(),
    walk_sprite:   el.fWalkSpritePath.value.trim(),
    back_idle_sprite: el.fBackIdleSpritePath.value.trim(),
    back_walk_sprite: el.fBackWalkSpritePath.value.trim(),
    idle_frames:   parseInt(el.fIdleFrames.value) || 0,
    idle_fps:      parseFloat(el.fIdleFps.value) || 8,
    walk_frames:   parseInt(el.fWalkFrames.value) || 0,
    walk_fps:      parseFloat(el.fWalkFps.value) || 10,
    max_health:    parseInt(el.fMaxHealth.value) || 30,
    movement:      parseInt(el.fMovement.value) || 3,
    mp_max:        parseInt(el.fMpMax.value) || 6,
    ap_max:        parseInt(el.fApMax.value) || 15,
    vitality:      parseInt(el.fVitality.value) || 0,
    strength:      parseInt(el.fStrength.value) || 0,
    agility:       parseInt(el.fAgility.value) || 0,
    intelligence:  parseInt(el.fIntelligence.value) || 0,
    wisdom:        parseInt(el.fWisdom.value) || 0,
    crit_rate:     parseFloat(el.fCritRate.value) || 10,
    crit_damage:   parseFloat(el.fCritDamage.value) || 50,
    cast_range:    parseInt(el.fCastRange.value) || 0,
    power:         parseInt(el.fPower.value) || 0,
    xp_reward:     parseInt(el.fXpReward.value) || 0,
    // spells read from rendered slot list
    spells:        readSpellSlots(),
  };
}

function updateTypeBadge(type) {
  el.formTypeBadge.textContent = type === "hero" ? "Hero" : "Mob";
  el.formTypeBadge.className   = `type-badge ${type}`;
  el.lootSection.style.display = type === "mob" ? "" : "none";
}

function markModified() {
  if (!activeChar) return;
  if (!activeChar.isNew) activeChar.isModified = true;
}

function revertForm() {
  if (!activeChar) return;
  populateForm(activeChar);
  activeChar.isModified = false;
  renderList();
  setStatus("Reverted to saved state.");
}

// ─────────────────────────────────────────────────────────────────────────────
// Sprite picker
// ─────────────────────────────────────────────────────────────────────────────

function handleSpritePicked() {
  const file = el.fSpriteFile.files[0];
  if (!file) return;
  const url = URL.createObjectURL(file);
  const base = activeChar?.type === "mob" ? SPRITE_BASE_MOB : SPRITE_BASE_HERO;
  el.fSpritePath.value = base + file.name;
  cropTopFrameToDataUrl(url).then((cropped) => {
    refreshSpritePreview(cropped);
    if (activeChar) {
      activeChar._spritePreviewUrl = cropped;
      markModified();
    }
  });
}

function refreshSpritePreview(src) {
  if (src && (src.startsWith("blob:") || src.startsWith("http") || src.startsWith("data:"))) {
    el.spritePreview.innerHTML = `<img src="${src}" alt="sprite preview" />`;
    el.spritePreview.querySelector("img").onerror = () => {
      el.spritePreview.textContent = "👤";
    };
  } else {
    el.spritePreview.textContent = "👤";
  }
}

// `chr_pawn_*.png` character sheets are a vertical 2-frame stack (matches
// Sprite3D.vframes = 2 on pawn.tscn's Character node, used by both combat and
// exploration pawns) — the top half (frame 0) is the front-facing view. Crop
// to just that frame for preview thumbnails instead of showing the whole
// uncropped sheet (both frames squashed together).
function cropTopFrameToDataUrl(url, vframes = 2) {
  return new Promise((resolve) => {
    if (!url) { resolve(url); return; }
    const img = new Image();
    img.onload = () => {
      const w = img.naturalWidth;
      const h = Math.floor(img.naturalHeight / vframes);
      if (!w || !h) { resolve(url); return; }
      const canvas = document.createElement("canvas");
      canvas.width = w;
      canvas.height = h;
      canvas.getContext("2d").drawImage(img, 0, 0, w, h, 0, 0, w, h);
      resolve(canvas.toDataURL());
    };
    img.onerror = () => resolve(url);
    img.src = url;
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Spell slots (drag-to-reorder)
// ─────────────────────────────────────────────────────────────────────────────

function renderSpellSlots(spellFilenames) {
  el.spellSlots.innerHTML = "";
  spellFilenames.forEach((filename, idx) => {
    const spell = availableSpells.find(s => s.filename === filename);
    const li = document.createElement("li");
    li.className   = "spell-slot";
    li.draggable   = true;
    li.dataset.idx = idx;

    const idxEl = document.createElement("span");
    idxEl.className   = "slot-idx";
    idxEl.textContent = idx + 1;

    const iconEl = document.createElement("div");
    iconEl.className = "slot-icon";
    if (spell?.previewUrl) {
      const img = document.createElement("img");
      img.src = spell.previewUrl;
      img.onerror = () => { iconEl.textContent = "✨"; };
      iconEl.appendChild(img);
    } else {
      iconEl.textContent = "✨";
    }

    const nameEl = document.createElement("span");
    nameEl.className   = "slot-name";
    nameEl.textContent = spell?.spell_name || filename.replace(".tres","");

    const metaEl = document.createElement("span");
    metaEl.className   = "slot-meta";
    metaEl.textContent = spell ? `${spell.ap_cost} AP` : "";

    const removeBtn = document.createElement("button");
    removeBtn.type      = "button";
    removeBtn.className = "remove-spell";
    removeBtn.textContent = "✕";
    removeBtn.title     = "Remove spell";
    removeBtn.addEventListener("click", () => {
      if (!activeChar) return;
      activeChar.spells.splice(idx, 1);
      markModified();
      renderSpellSlots(activeChar.spells);
    });

    li.append(idxEl, iconEl, nameEl, metaEl, removeBtn);
    setupSlotDrag(li);
    el.spellSlots.appendChild(li);
  });
}

let dragSrcIdx = null;
function setupSlotDrag(li) {
  li.addEventListener("dragstart", () => {
    dragSrcIdx = parseInt(li.dataset.idx);
    li.style.opacity = "0.5";
  });
  li.addEventListener("dragend", () => { li.style.opacity = ""; });
  li.addEventListener("dragover", (e) => {
    e.preventDefault();
    li.classList.add("drag-over");
  });
  li.addEventListener("dragleave", () => li.classList.remove("drag-over"));
  li.addEventListener("drop", (e) => {
    e.preventDefault();
    li.classList.remove("drag-over");
    const targetIdx = parseInt(li.dataset.idx);
    if (dragSrcIdx === null || dragSrcIdx === targetIdx || !activeChar) return;
    const arr = activeChar.spells;
    const [moved] = arr.splice(dragSrcIdx, 1);
    arr.splice(targetIdx, 0, moved);
    markModified();
    renderSpellSlots(arr);
  });
}

function readSpellSlots() {
  return activeChar ? [...activeChar.spells] : [];
}

function addSpellSlot() {
  if (!activeChar || !el.spellSelect.value) return;
  if (activeChar.spells.length >= 20) {
    setStatus("Maximum 20 spells per character.", true);
    return;
  }
  const filename = el.spellSelect.value;
  activeChar.spells.push(filename);
  el.spellSelect.value = "";
  markModified();
  renderSpellSlots(activeChar.spells);
}

// ─────────────────────────────────────────────────────────────────────────────
// Loot drops (mobs)
// ─────────────────────────────────────────────────────────────────────────────

const ITEM_TYPE_LABELS = ["Equipment", "Consumable"];
/** @type {string} res_path of the item currently picked in the search box */
let selectedLootItemPath = "";
let lootSearchHighlight = 0;

function renderLootRows(drops) {
  el.lootRows.innerHTML = "";
  const list = drops || [];
  el.lootEmptyHint.style.display = list.length === 0 ? "" : "none";

  list.forEach((drop, idx) => {
    const item = availableItems.find(i => i.res_path === drop.res_path);
    const li = document.createElement("li");
    li.className = "loot-row";

    const iconEl = document.createElement("div");
    iconEl.className = "slot-icon";
    if (item?.previewUrl) {
      const img = document.createElement("img");
      img.src = item.previewUrl;
      img.onerror = () => { iconEl.textContent = "🎒"; };
      iconEl.appendChild(img);
    } else {
      iconEl.textContent = "🎒";
    }

    const nameEl = document.createElement("span");
    nameEl.className = "slot-name";
    nameEl.textContent = item?.item_name || drop.res_path.split("/").pop().replace(".tres", "");

    const metaEl = document.createElement("span");
    metaEl.className = "slot-meta";
    metaEl.textContent = item ? (ITEM_TYPE_LABELS[item.item_type] || "") : "";

    const chanceInp = document.createElement("input");
    chanceInp.type = "number";
    chanceInp.min = "0";
    chanceInp.max = "100";
    chanceInp.step = "1";
    chanceInp.className = "loot-chance";
    chanceInp.value = String(drop.chance ?? 100);
    chanceInp.title = "Drop chance %";
    chanceInp.addEventListener("change", () => {
      if (!activeChar) return;
      let v = parseFloat(chanceInp.value);
      if (!Number.isFinite(v)) v = 0;
      v = Math.min(100, Math.max(0, v));
      chanceInp.value = String(v);
      activeChar.loot_drops[idx].chance = v;
      markModified();
    });

    const pct = document.createElement("span");
    pct.className = "loot-chance-suffix";
    pct.textContent = "%";

    const removeBtn = document.createElement("button");
    removeBtn.type = "button";
    removeBtn.className = "remove-loot";
    removeBtn.textContent = "✕";
    removeBtn.title = "Remove drop";
    removeBtn.addEventListener("click", () => {
      if (!activeChar) return;
      activeChar.loot_drops.splice(idx, 1);
      markModified();
      renderLootRows(activeChar.loot_drops);
    });

    li.append(iconEl, nameEl, metaEl, chanceInp, pct, removeBtn);
    el.lootRows.appendChild(li);
  });
}

function filterAvailableItems(query) {
  const q = (query || "").trim().toLowerCase();
  if (!q) return availableItems.slice();
  return availableItems.filter(it => {
    const typeLabel = ITEM_TYPE_LABELS[it.item_type] || "";
    return it.item_name.toLowerCase().includes(q)
      || it.res_path.toLowerCase().includes(q)
      || typeLabel.toLowerCase().includes(q);
  });
}

function hideLootItemResults() {
  el.lootItemResults.hidden = true;
  el.lootItemResults.innerHTML = "";
}

function renderLootItemResults(query) {
  const matches = filterAvailableItems(query);
  el.lootItemResults.innerHTML = "";
  el.lootItemResults.hidden = false;

  if (availableItems.length === 0) {
    const empty = document.createElement("li");
    empty.className = "item-search-empty";
    empty.textContent = "No items loaded — open the project folder first.";
    el.lootItemResults.appendChild(empty);
    return;
  }
  if (matches.length === 0) {
    const empty = document.createElement("li");
    empty.className = "item-search-empty";
    empty.textContent = "No items match that search.";
    el.lootItemResults.appendChild(empty);
    return;
  }

  lootSearchHighlight = Math.min(lootSearchHighlight, matches.length - 1);
  matches.forEach((it, i) => {
    const li = document.createElement("li");
    if (it.res_path === selectedLootItemPath || i === lootSearchHighlight) li.classList.add("active");
    const icon = document.createElement("div");
    icon.className = "item-search-icon";
    if (it.previewUrl) {
      const img = document.createElement("img");
      img.src = it.previewUrl;
      img.onerror = () => { icon.textContent = "🎒"; };
      icon.appendChild(img);
    } else {
      icon.textContent = "🎒";
    }
    const name = document.createElement("span");
    name.className = "item-search-name";
    name.textContent = it.item_name;
    const type = document.createElement("span");
    type.className = "item-search-type";
    type.textContent = ITEM_TYPE_LABELS[it.item_type] || "";
    li.append(icon, name, type);
    li.addEventListener("mousedown", (e) => {
      e.preventDefault();
      selectLootSearchItem(it);
    });
    el.lootItemResults.appendChild(li);
  });
}

function selectLootSearchItem(it) {
  selectedLootItemPath = it.res_path;
  el.lootItemSearch.value = it.item_name;
  el.lootAddBtn.disabled = false;
  hideLootItemResults();
}

function handleLootSearchKeydown(e) {
  if (e.key === "Escape") {
    hideLootItemResults();
    return;
  }
  const matches = filterAvailableItems(el.lootItemSearch.value);
  if (e.key === "ArrowDown") {
    e.preventDefault();
    if (el.lootItemResults.hidden) renderLootItemResults(el.lootItemSearch.value);
    lootSearchHighlight = Math.min(lootSearchHighlight + 1, Math.max(0, matches.length - 1));
    renderLootItemResults(el.lootItemSearch.value);
    return;
  }
  if (e.key === "ArrowUp") {
    e.preventDefault();
    lootSearchHighlight = Math.max(lootSearchHighlight - 1, 0);
    renderLootItemResults(el.lootItemSearch.value);
    return;
  }
  if (e.key === "Enter") {
    e.preventDefault();
    if (!el.lootItemResults.hidden && matches[lootSearchHighlight]) {
      selectLootSearchItem(matches[lootSearchHighlight]);
    } else if (selectedLootItemPath) {
      addLootDrop();
    }
  }
}

function addLootDrop() {
  if (!activeChar || !selectedLootItemPath) return;
  if (!activeChar.loot_drops) activeChar.loot_drops = [];
  activeChar.loot_drops.push({ res_path: selectedLootItemPath, chance: 100 });
  selectedLootItemPath = "";
  el.lootItemSearch.value = "";
  el.lootAddBtn.disabled = true;
  markModified();
  renderLootRows(activeChar.loot_drops);
}

// ─────────────────────────────────────────────────────────────────────────────
// Save
// ─────────────────────────────────────────────────────────────────────────────

async function saveChar(e) {
  e.preventDefault();
  if (!activeChar) return;

  const data = readForm();

  // If type changed, we need to move the file across subfolders
  const typeChanged = !activeChar.isNew && activeChar.type !== data.type;

  Object.assign(activeChar, data);

  // Re-read spells from form (already updated in readForm via readSpellSlots)
  activeChar.spells = data.spells;

  const tres = serializeCharTres(activeChar);
  const targetDirHandle = activeChar.type === "hero" ? heroHandle : mobHandle;

  try {
    if (activeChar.isNew || typeChanged) {
      // Determine filename from expertise or override_name
      const baseName = slugify(activeChar.expertise || activeChar.override_name || "character");
      const finalName = await resolveFilenameCollision(baseName + ".tres", targetDirHandle);
      activeChar.filename   = finalName;
      activeChar.fileHandle = await targetDirHandle.getFileHandle(finalName, { create: true });

      // If type changed and old file existed, we skip deleting old — user keeps both (safe)
    }

    const writable = await activeChar.fileHandle.createWritable();
    await writable.write(tres);
    await writable.close();

    activeChar.isNew      = false;
    activeChar.isModified = false;
    el.formFilename.textContent = `${activeChar.type}/${activeChar.filename}`;
    renderList();
    setStatus(`✅ Saved: ${activeChar.type}/${activeChar.filename}`);

    // Sync enemy_types.json if this is a mob
    if (activeChar.type === "mob") {
      await syncEnemyTypes();
    }

    // Rebuild roster hero select
    rebuildRosterHeroSelect();

  } catch (err) {
    setStatus("Error saving: " + err.message, true);
  }
}

async function resolveFilenameCollision(filename, dirHandle) {
  let candidate = filename;
  let i = 1;
  while (characters.some(c => c.filename === candidate && c !== activeChar)) {
    candidate = filename.replace(".tres", `_${i}.tres`);
    i++;
  }
  return candidate;
}

function slugify(name) {
  return name.toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_|_$/g, "") || "character";
}

// ─────────────────────────────────────────────────────────────────────────────
// Create new character
// ─────────────────────────────────────────────────────────────────────────────

function createNewChar() {
  if (!heroHandle) return;
  const defaultType = typeFilter === "mob" ? "mob" : "hero";

  const newChar = {
    filename: "new_character.tres",
    type: defaultType,
    fileHandle: null,
    uid: "",
    override_name: "",
    expertise:     "New Character",
    strategy:      0,
    level:         1,
    sprite:        "",
    idle_sprite:   "",
    walk_sprite:   "",
    back_idle_sprite: "",
    back_walk_sprite: "",
    idle_frames:   0,
    idle_fps:      8,
    walk_frames:   0,
    walk_fps:      10,
    _spritePreviewUrl: "",
    movement:      3,
    max_health:    30,
    mp_max:        6,
    ap_max:        15,
    vitality:      0,
    strength:      0,
    agility:       0,
    intelligence:  0,
    wisdom:        0,
    crit_rate:     10,
    crit_damage:   50,
    cast_range:    0,
    power:         0,
    xp_reward:     0,
    spells:        [],
    loot_drops:    [],
    isNew:         true,
    isModified:    false,
    isDeleted:     false,
  };

  characters.unshift(newChar);
  selectChar(newChar);
  renderList();
  el.fExpertise.focus();
  el.fExpertise.select();
  setStatus("New character created — fill in the fields and click Save.");
}

// ─────────────────────────────────────────────────────────────────────────────
// Delete (soft)
// ─────────────────────────────────────────────────────────────────────────────

async function deleteChar() {
  if (!activeChar) return;
  const name = displayName(activeChar.override_name, activeChar.expertise);
  if (!confirm(`Remove "${name}" from the editor list?\n\nThe file on disk is NOT deleted. Reload the page to restore it.`)) return;

  const wasMob = activeChar.type === "mob";
  activeChar.isDeleted = true;
  activeChar = null;
  el.charForm.style.display   = "none";
  el.emptyState.style.display = "flex";
  renderList();
  setStatus("Removed from list (file unchanged on disk).");

  if (wasMob) await syncEnemyTypes();
  rebuildRosterHeroSelect();
}

// ─────────────────────────────────────────────────────────────────────────────
// Sync enemy_types.json
// ─────────────────────────────────────────────────────────────────────────────

async function syncEnemyTypes() {
  if (!rootHandle) return;
  try {
    // Navigate to tools/map-editor/
    let dir = rootHandle;
    for (const seg of ENEMY_TYPES_PATH) {
      dir = await dir.getDirectoryHandle(seg, { create: false });
    }
    const fileHandle = await dir.getFileHandle("enemy_types.json", { create: true });

    // Read existing (best effort)
    let existing = [];
    try {
      const text = await (await fileHandle.getFile()).text();
      existing = JSON.parse(text);
    } catch (_) { existing = []; }

    // Rebuild from live mob characters
    const mobs = characters.filter(c => c.type === "mob" && !c.isDeleted && !c.isNew);
    const entries = mobs.map(c => {
      const id    = c.filename.replace(".tres", "");
      const label = displayName(c.override_name, c.expertise);
      const spritePath = c.sprite; // res:// path
      // Convert res:// sprite path to relative icon path for map-editor
      const icon  = spritePath.replace("res://", "../../");
      return {
        id,
        label,
        resource_path: `res://data/models/world/stats/mob/${c.filename}`,
        sprite: spritePath,
        icon,
      };
    });

    const writable = await fileHandle.createWritable();
    await writable.write(JSON.stringify(entries, null, 2) + "\n");
    await writable.close();
    setStatus(`✅ Saved + synced enemy_types.json (${entries.length} mob(s))`);
  } catch (err) {
    setStatus(`⚠️ Saved, but enemy_types.json sync failed: ${err.message}`, true);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Player Roster
// ─────────────────────────────────────────────────────────────────────────────

async function loadRoster() {
  if (!statsHandle) return;
  try {
    const fh   = await statsHandle.getFileHandle(ROSTER_FILENAME, { create: false });
    const text = await (await fh.getFile()).text();
    const data = JSON.parse(text);
    roster = Array.isArray(data.heroes) ? data.heroes : [];
  } catch (_) {
    // File doesn't exist yet — use the default 3-hero roster from main.gd
    roster = ["archer", "chemist", "cleric"];
  }
  rosterModified = false;
  renderRoster();
  rebuildRosterHeroSelect();
  el.rosterSaveBtn.disabled   = false;
  el.rosterHeroSelect.disabled = false;
}

function renderRoster() {
  el.rosterList.innerHTML = "";
  if (roster.length === 0) {
    el.rosterList.innerHTML = `<li style="color:var(--muted);font-size:0.8rem;padding:0.3rem">No heroes in roster</li>`;
    return;
  }
  roster.forEach((id, idx) => {
    const char = characters.find(c => c.type === "hero" && c.filename === id + ".tres" && !c.isDeleted);
    const label = char ? displayName(char.override_name, char.expertise) : id;

    const li = document.createElement("li");
    li.className   = "roster-item";
    li.draggable   = true;
    li.dataset.idx = idx;

    const handle = document.createElement("span");
    handle.className   = "drag-handle";
    handle.textContent = "⠿";

    const name = document.createElement("span");
    name.textContent = label;

    const removeBtn = document.createElement("button");
    removeBtn.className = "remove-from-roster";
    removeBtn.textContent = "✕";
    removeBtn.title = "Remove from roster";
    removeBtn.addEventListener("click", () => {
      roster.splice(idx, 1);
      rosterModified = true;
      renderRoster();
    });

    li.append(handle, name, removeBtn);
    setupRosterDrag(li);
    el.rosterList.appendChild(li);
  });
}

function rebuildRosterHeroSelect() {
  el.rosterHeroSelect.innerHTML = '<option value="">— add hero —</option>';
  const heroes = characters.filter(c => c.type === "hero" && !c.isDeleted && !c.isNew);
  for (const h of heroes) {
    const id = h.filename.replace(".tres", "");
    if (roster.includes(id)) continue; // already in roster
    const opt = document.createElement("option");
    opt.value = id;
    opt.textContent = displayName(h.override_name, h.expertise);
    el.rosterHeroSelect.appendChild(opt);
  }
  el.rosterAddBtn.disabled = true;
}

function addToRoster() {
  const id = el.rosterHeroSelect.value;
  if (!id || roster.includes(id)) return;
  roster.push(id);
  rosterModified = true;
  renderRoster();
  rebuildRosterHeroSelect();
}

async function saveRoster() {
  if (!statsHandle) return;
  try {
    const fh = await statsHandle.getFileHandle(ROSTER_FILENAME, { create: true });
    const writable = await fh.createWritable();
    await writable.write(JSON.stringify({ heroes: roster }, null, 2) + "\n");
    await writable.close();
    rosterModified = false;
    setStatus(`✅ Saved player_roster.json (${roster.length} hero(es))`);
  } catch (err) {
    setStatus("Error saving roster: " + err.message, true);
  }
}

let rosterDragSrcIdx = null;
function setupRosterDrag(li) {
  li.addEventListener("dragstart", () => {
    rosterDragSrcIdx = parseInt(li.dataset.idx);
    li.style.opacity = "0.5";
  });
  li.addEventListener("dragend", () => { li.style.opacity = ""; });
  li.addEventListener("dragover", (e) => {
    e.preventDefault();
    li.classList.add("drag-over");
  });
  li.addEventListener("dragleave", () => li.classList.remove("drag-over"));
  li.addEventListener("drop", (e) => {
    e.preventDefault();
    li.classList.remove("drag-over");
    const targetIdx = parseInt(li.dataset.idx);
    if (rosterDragSrcIdx === null || rosterDragSrcIdx === targetIdx) return;
    const [moved] = roster.splice(rosterDragSrcIdx, 1);
    roster.splice(targetIdx, 0, moved);
    rosterModified = true;
    renderRoster();
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Inventory
// ─────────────────────────────────────────────────────────────────────────────

async function loadInventory() {
  inventoryData = { party_bag: {}, equipment: {}, fils: 0 };
  availableItems = [];

  if (itemsHandle) {
    await collectItemTres(itemsHandle, "res://data/models/world/items/");
    availableItems.sort((a, b) => a.item_name.localeCompare(b.item_name));
    await Promise.all(availableItems.map(async (it) => {
      if (it.icon) it.previewUrl = await resPathToBlobUrl(it.icon);
    }));
  }

  if (itemsHandle) {
    try {
      const invFh = await itemsHandle.getFileHandle(INVENTORY_FILENAME, { create: false });
      const data = JSON.parse(await (await invFh.getFile()).text());
      inventoryData = {
        party_bag: data.party_bag || {},
        equipment: data.equipment || {},
        fils: Number.isFinite(data.fils) ? data.fils : 0,
      };
    } catch (_) {}
  }

  inventoryModified = false;
  if (el.fFils) el.fFils.value = inventoryData.fils || 0;
  rebuildItemPicker();
  renderInventoryPanel();
  el.invSaveBtn.disabled = false;
}

async function collectItemTres(dirHandle, prefix) {
  for await (const [name, handle] of dirHandle.entries()) {
    if (handle.kind === "directory") {
      if (name.startsWith(".")) continue;
      await collectItemTres(handle, prefix + name + "/");
      continue;
    }
    if (!name.endsWith(".tres")) continue;
    try {
      const text = await (await handle.getFile()).text();
      const get = (key, fb) => {
        const m = text.match(new RegExp(`^${key}\\s*=\\s*(.+)$`, "m"));
        if (!m) return fb;
        const v = m[1].trim();
        if (v.startsWith('"') && v.endsWith('"')) return v.slice(1, -1);
        const n = Number(v);
        return isNaN(n) ? fb : n;
      };
      availableItems.push({
        res_path:  prefix + name,
        item_name: get("item_name",  "Unknown"),
        item_type: get("item_type",  1),
        equip_slot:get("equip_slot", 2),
        ap_cost:   get("ap_cost",    3),
        icon:      get("icon", ""),
        uid:       extractResourceUid(text),
        previewUrl: "",
      });
    } catch (_) {}
  }
}

function toggleInventoryPanel() {
  const visible = el.inventoryPanel.style.display !== "none";
  el.inventoryPanel.style.display = visible ? "none" : "";
  if (!visible) renderInventoryPanel();
}

function renderInventoryPanel() {
  if (el.fFils) el.fFils.value = inventoryData.fils || 0;
  renderInventoryEquip();
  renderInventoryBag();
}

function renderInventoryEquip() {
  el.invEquipList.innerHTML = "";
  const SLOT_NAMES = ["Weapon", "Helmet", "Chestplate", "L. Bracelet", "R. Bracelet", "Pants", "Boots"];
  const heroes = characters.filter(c => c.type === "hero" && !c.isDeleted);
  if (heroes.length === 0) {
    el.invEquipList.innerHTML = `<div style="color:var(--muted);font-size:0.75rem;padding:0 0.5rem">No heroes loaded.</div>`;
    return;
  }
  for (const hero of heroes) {
    const heroId = hero.filename.replace(".tres", "");
    const heroEquip = inventoryData.equipment[heroId] || {};
    const section = document.createElement("div");
    section.className = "inv-equip-hero";
    const nameEl = document.createElement("div");
    nameEl.className = "inv-equip-hero-name";
    nameEl.textContent = hero.override_name || hero.expertise || heroId;
    section.appendChild(nameEl);
    for (let slot = 0; slot < SLOT_NAMES.length; slot++) {
      const row = document.createElement("div");
      row.className = "inv-slot-row";
      const lbl = document.createElement("span");
      lbl.className = "inv-slot-label";
      lbl.textContent = SLOT_NAMES[slot] + ":";
      row.appendChild(lbl);
      const equipped = heroEquip[slot];
      const equippedItem = availableItems.find(i => i.res_path === equipped && i.item_type === 0 && i.equip_slot === slot);
      const sel = document.createElement("select");
      sel.style.flex = "1";
      sel.style.fontSize = "0.73rem";
      const emptyOpt = document.createElement("option");
      emptyOpt.value = "";
      emptyOpt.textContent = "— none —";
      sel.appendChild(emptyOpt);
      for (const it of availableItems.filter(i => i.item_type === 0 && i.equip_slot === slot)) {
        const opt = document.createElement("option");
        opt.value = it.res_path;
        opt.textContent = it.item_name;
        if (it.res_path === equipped) opt.selected = true;
        sel.appendChild(opt);
      }
      sel.addEventListener("change", () => {
        if (!inventoryData.equipment[heroId]) inventoryData.equipment[heroId] = {};
        if (sel.value) {
          inventoryData.equipment[heroId][slot] = sel.value;
        } else {
          delete inventoryData.equipment[heroId][slot];
          if (Object.keys(inventoryData.equipment[heroId]).length === 0)
            delete inventoryData.equipment[heroId];
        }
        inventoryModified = true;
      });
      row.appendChild(sel);
      section.appendChild(row);
    }
    el.invEquipList.appendChild(section);
  }
}

function renderInventoryBag() {
  el.invBagList.innerHTML = "";
  const entries = Object.entries(inventoryData.party_bag);
  if (entries.length === 0) {
    el.invBagList.innerHTML = `<div style="color:var(--muted);font-size:0.75rem;padding:0 0.5rem">(empty)</div>`;
    return;
  }
  for (const [path, qty] of entries) {
    const meta = availableItems.find(i => i.res_path === path);
    const row = document.createElement("div");
    row.className = "inv-bag-row";
    const name = document.createElement("span");
    name.className = "inv-bag-name";
    name.textContent = meta ? meta.item_name : path.split("/").pop();
    const qtyInp = document.createElement("input");
    qtyInp.type = "number";
    qtyInp.min = "0";
    qtyInp.max = "99";
    qtyInp.value = qty;
    qtyInp.className = "inv-bag-qty";
    qtyInp.style.width = "48px";
    qtyInp.addEventListener("change", () => {
      const v = parseInt(qtyInp.value);
      if (isNaN(v) || v <= 0) {
        delete inventoryData.party_bag[path];
        row.remove();
      } else {
        inventoryData.party_bag[path] = v;
      }
      inventoryModified = true;
    });
    const rmBtn = document.createElement("button");
    rmBtn.textContent = "✕";
    rmBtn.className = "btn btn-sm btn-danger";
    rmBtn.style.padding = "1px 5px";
    rmBtn.addEventListener("click", () => {
      delete inventoryData.party_bag[path];
      inventoryModified = true;
      row.remove();
    });
    row.append(name, qtyInp, rmBtn);
    el.invBagList.appendChild(row);
  }
}

function rebuildItemPicker() {
  el.invItemSelect.innerHTML = '<option value="">— add item —</option>';
  const TYPE_LABELS = ["gear", "use", "mat", "quest"];
  for (const it of availableItems) {
    const opt = document.createElement("option");
    opt.value = it.res_path;
    const kind = TYPE_LABELS[it.item_type] || "?";
    opt.textContent = `${it.item_name} (${kind})`;
    el.invItemSelect.appendChild(opt);
  }
  el.invItemSelect.disabled = availableItems.length === 0;
}

function addItemToBag() {
  const path = el.invItemSelect.value;
  const qty = parseInt(el.invItemQty.value) || 1;
  if (!path) return;
  inventoryData.party_bag[path] = (inventoryData.party_bag[path] || 0) + qty;
  inventoryModified = true;
  renderInventoryBag();
}

async function saveInventory() {
  if (!itemsHandle) { setStatus("Items folder not found — cannot save inventory.", true); return; }
  try {
    // Serialise (mirrors GDScript InventoryService.save())
    const out = { party_bag: {}, equipment: {}, fils: Math.max(0, parseInt(inventoryData.fils) || 0) };
    for (const [p, q] of Object.entries(inventoryData.party_bag)) {
      if (q > 0) out.party_bag[p] = q;
    }
    for (const [hid, slots] of Object.entries(inventoryData.equipment)) {
      const slotOut = {};
      for (const [slot, path] of Object.entries(slots)) {
        if (path) slotOut[slot] = path;
      }
      if (Object.keys(slotOut).length > 0) out.equipment[hid] = slotOut;
    }
    const fh = await itemsHandle.getFileHandle(INVENTORY_FILENAME, { create: true });
    const w = await fh.createWritable();
    await w.write(JSON.stringify(out, null, "\t") + "\n");
    await w.close();
    inventoryModified = false;
    setStatus(`✅ Saved ${INVENTORY_FILENAME}`);
  } catch (err) {
    setStatus("Error saving inventory: " + err.message, true);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status bar
// ─────────────────────────────────────────────────────────────────────────────

function setStatus(msg, isError = false) {
  el.statusBar.textContent = msg;
  el.statusBar.style.color = isError ? "var(--danger)" : "var(--muted)";
}
