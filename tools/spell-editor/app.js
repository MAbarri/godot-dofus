/**
 * Spell Editor — app.js
 *
 * Uses the File System Access API (Chrome/Edge) to read/write SpellResource
 * .tres files directly from/to data/models/world/spells/.
 *
 * .tres format written (SpellResource schema):
 *   [gd_resource type="Resource" script_class="SpellResource" load_steps=2 format=3]
 *   [ext_resource type="Script" uid="<UID>" path="res://data/models/world/spells/spell_res.gd" id="1_spell"]
 *   [resource]
 *   script = ExtResource("1_spell")
 *   spell_name = "<name>"
 *   ap_cost = <int>
 *   min_range = <int>
 *   max_range = <int>
 *   requires_line_of_sight = <bool>
 *   target_type = <0-3>
 *   effect_type = <0-2>
 *   damage = <int>
 *   life_steal_amount = <int>
 *   heal_amount = <int>
 *   shield_amount = <int>
 *   max_casts_per_turn = <int>
 *   vfx_delivery = <0-1>
 *   caster_vfx / impact_vfx / projectile_vfx = "<res:// path>"
 *   projectile_speed = <float>
 */

import { getReadyDir, getOrPickReadyDir, clearProjectRoot, resPathToBlobUrl } from "../shared/fs-store.js";

// ── Known UID of spell_res.gd (from .uid sidecar written by Godot editor)
const SPELL_SCRIPT_UID = "uid://cp26xmvmk3vuh";
const SPELL_SCRIPT_PATH = "res://data/models/world/spells/spell_res.gd";
const SPELLS_SUBPATH    = "data/models/world/spells";
const ICON_BASE_PATH = "res://assets/textures/ui/icons/spells/";

const TARGET_LABELS = ["Enemies Only", "Self Only", "Self + Team", "Everyone"];
const EFFECT_LABELS = ["Damage", "Heal", "Shield"];
const EFFECT_CLASSES = ["damage", "heal", "shield"];

// ─────────────────────────────────────────────────────────────────────────────
// State
// ─────────────────────────────────────────────────────────────────────────────

/** @type {FileSystemDirectoryHandle|null} */
let dirHandle = null;

/**
 * @typedef {{
 *   filename: string,
 *   fileHandle: FileSystemFileHandle,
 *   spell_name: string,
 *   icon: string,
 *   ap_cost: number,
 *   min_range: number,
 *   max_range: number,
 *   requires_line_of_sight: boolean,
 *   target_type: number,
 *   effect_type: number,
 *   damage: number,
 *   life_steal_amount: number,
 *   heal_amount: number,
 *   shield_amount: number,
 *   max_casts_per_turn: number,
 *   vfx_delivery: number,
 *   caster_vfx: string,
 *   impact_vfx: string,
 *   projectile_vfx: string,
 *   projectile_speed: number,
 *   isNew: boolean,
 *   isModified: boolean,
 *   isDeleted: boolean,
 * }} SpellEntry
 */

/** @type {SpellEntry[]} */
let spells = [];

/** @type {SpellEntry|null} */
let activeSpell = null;

// ─────────────────────────────────────────────────────────────────────────────
// DOM refs
// ─────────────────────────────────────────────────────────────────────────────
const el = {
  openFolderBtn:   document.getElementById("open-folder-btn"),
  changeFolderBtn: document.getElementById("change-folder-btn"),
  newSpellBtn:     document.getElementById("new-spell-btn"),
  spellSearch:    document.getElementById("spell-search"),
  spellList:      document.getElementById("spell-list"),
  emptyState:     document.getElementById("empty-state"),
  spellForm:      document.getElementById("spell-form"),
  formSpellName:  document.getElementById("form-spell-name"),
  formFilename:   document.getElementById("form-filename"),
  apiWarning:     document.getElementById("api-warning"),
  statusBar:      document.getElementById("status-bar"),
  // Form fields
  fName:          document.getElementById("f-name"),
  fApCost:        document.getElementById("f-ap-cost"),
  fMaxCasts:      document.getElementById("f-max-casts"),
  fMinRange:      document.getElementById("f-min-range"),
  fMaxRange:      document.getElementById("f-max-range"),
  fLos:           document.getElementById("f-los"),
  fTargetType:    document.getElementById("f-target-type"),
  fEffectType:    document.getElementById("f-effect-type"),
  fDamage:        document.getElementById("f-damage"),
  fLifesteal:     document.getElementById("f-lifesteal"),
  fHeal:          document.getElementById("f-heal"),
  fShield:        document.getElementById("f-shield"),
  fVfxDelivery:   document.getElementById("f-vfx-delivery"),
  fCasterVfx:     document.getElementById("f-caster-vfx"),
  fImpactVfx:     document.getElementById("f-impact-vfx"),
  fProjectileVfx: document.getElementById("f-projectile-vfx"),
  fProjectileSpeed: document.getElementById("f-projectile-speed"),
  fIconPath:      document.getElementById("f-icon-path"),
  fIconFile:      document.getElementById("f-icon-file"),
  iconPreviewBox: document.getElementById("icon-preview-box"),
  blockDamage:    document.getElementById("block-damage"),
  blockHeal:      document.getElementById("block-heal"),
  blockShield:    document.getElementById("block-shield"),
  revertBtn:      document.getElementById("revert-btn"),
  deleteBtn:      document.getElementById("delete-btn"),
};

// ─────────────────────────────────────────────────────────────────────────────
// Init
// ─────────────────────────────────────────────────────────────────────────────

if (!("showDirectoryPicker" in window)) {
  el.apiWarning.style.display = "block";
  el.openFolderBtn.disabled = true;
  setStatus("⚠️ File System Access API not supported — please use Chrome or Edge.", true);
} else {
  // Try to auto-load from stored project root
  autoLoad();
}

el.openFolderBtn.addEventListener("click", openFolder);
el.changeFolderBtn.addEventListener("click", changeFolder);
el.newSpellBtn.addEventListener("click", createNewSpell);
el.spellSearch.addEventListener("input", () => renderList(el.spellSearch.value));
el.spellForm.addEventListener("submit", saveSpell);
el.revertBtn.addEventListener("click", revertForm);
el.deleteBtn.addEventListener("click", deleteSpell);
el.fEffectType.addEventListener("change", updateEffectBlocks);
el.fIconFile.addEventListener("change", handleIconFilePicked);
el.fName.addEventListener("input", () => {
  el.formSpellName.textContent = el.fName.value || "Spell Name";
  markModified();
});
// Mark modified on any field change
[el.fApCost, el.fMaxCasts, el.fMinRange, el.fMaxRange, el.fLos,
 el.fTargetType, el.fEffectType, el.fDamage, el.fLifesteal,
 el.fHeal, el.fShield, el.fIconPath,
 el.fVfxDelivery, el.fCasterVfx, el.fImpactVfx, el.fProjectileVfx, el.fProjectileSpeed].forEach(f => {
  f.addEventListener("change", markModified);
});

// ─────────────────────────────────────────────────────────────────────────────
// Folder access
// ─────────────────────────────────────────────────────────────────────────────

async function autoLoad() {
  try {
    const { dir } = await getReadyDir(SPELLS_SUBPATH);
    dirHandle = dir;
    setStatus(`Auto-loaded spells — loading…`);
    await loadSpellsFromDir();
    el.newSpellBtn.disabled = false;
    el.openFolderBtn.style.display = "none";
    el.changeFolderBtn.style.display = "";
  } catch (e) {
    if (e.message === "NO_ROOT") {
      setStatus("Click \"Load Spells\" to pick your project folder once.");
    } else if (e.message === "PERMISSION_DENIED") {
      setStatus("Permission denied — click \"Load Spells\" to re-authorise.", true);
    } else {
      // Sub-folder not found — project root stored but path wrong
      setStatus("Could not find spells folder in stored project root. Click \"Load Spells\".", true);
    }
  }
}

async function openFolder() {
  try {
    const { dir } = await getOrPickReadyDir(SPELLS_SUBPATH);
    dirHandle = dir;
    setStatus(`Loading spells…`);
    await loadSpellsFromDir();
    el.newSpellBtn.disabled = false;
    el.openFolderBtn.style.display = "none";
    el.changeFolderBtn.style.display = "";
  } catch (e) {
    if (e.name === "AbortError") return; // user cancelled picker — silent
    setStatus(e.message, true);
  }
}

async function changeFolder() {
  await clearProjectRoot();
  el.openFolderBtn.style.display = "";
  el.changeFolderBtn.style.display = "none";
  el.newSpellBtn.disabled = true;
  dirHandle = null;
  spells = [];
  renderList();
  setStatus("Project root cleared. Click \"Load Spells\" to pick again.");
}

async function loadSpellsFromDir() {
  spells = [];
  for await (const [name, handle] of dirHandle.entries()) {
    if (handle.kind !== "file" || !name.endsWith(".tres")) continue;
    try {
      const file = await handle.getFile();
      const text = await file.text();
      const spell = parseTres(text);
      spell.filename = name;
      spell.fileHandle = handle;
      spell.isNew = false;
      spell.isModified = false;
      spell.isDeleted = false;
      spell._previewUrl = await resPathToBlobUrl(spell.icon);
      spells.push(spell);
    } catch (e) {
      console.warn("Skipping", name, e);
    }
  }
  spells.sort((a, b) => a.spell_name.localeCompare(b.spell_name));
  renderList();
  setStatus(`Loaded ${spells.length} spell(s) from ${dirHandle.name}`);
}

// ─────────────────────────────────────────────────────────────────────────────
// .tres parser
// ─────────────────────────────────────────────────────────────────────────────

/** Parses a SpellResource .tres file text into a plain object. */
function parseTres(text) {
  const get = (key, fallback) => {
    const re = new RegExp(`^${key}\\s*=\\s*(.+)$`, "m");
    const m = text.match(re);
    if (!m) return fallback;
    const v = m[1].trim();
    // string: "value"
    if (v.startsWith('"') && v.endsWith('"')) return v.slice(1, -1);
    // bool
    if (v === "true") return true;
    if (v === "false") return false;
    // number
    const n = Number(v);
    if (!isNaN(n)) return n;
    return fallback;
  };

  return {
    spell_name:            get("spell_name",            "Unnamed Spell"),
    icon:                  get("icon",                  ""),
    ap_cost:               get("ap_cost",               7),
    min_range:             get("min_range",             1),
    max_range:             get("max_range",             1),
    requires_line_of_sight:get("requires_line_of_sight",false),
    target_type:           get("target_type",           0),
    effect_type:           get("effect_type",           0),
    damage:                get("damage",                0),
    life_steal_amount:     get("life_steal_amount",     0),
    heal_amount:           get("heal_amount",           0),
    shield_amount:         get("shield_amount",         0),
    max_casts_per_turn:    get("max_casts_per_turn",    1),
    vfx_delivery:          get("vfx_delivery",          0),
    caster_vfx:            get("caster_vfx",            ""),
    impact_vfx:            get("impact_vfx",            ""),
    projectile_vfx:        get("projectile_vfx",        ""),
    projectile_speed:      get("projectile_speed",      8),
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// .tres serializer
// ─────────────────────────────────────────────────────────────────────────────

/** Serializes a SpellEntry back to valid Godot .tres text. */
function serializeTres(spell) {
  const b = (v) => v ? "true" : "false";
  const s = (v) => `"${v}"`;
  return `[gd_resource type="Resource" script_class="SpellResource" load_steps=2 format=3]

[ext_resource type="Script" uid="${SPELL_SCRIPT_UID}" path="${SPELL_SCRIPT_PATH}" id="1_spell"]

[resource]
script = ExtResource("1_spell")
spell_name = ${s(spell.spell_name)}
icon = ${s(spell.icon)}
ap_cost = ${spell.ap_cost}
min_range = ${spell.min_range}
max_range = ${spell.max_range}
requires_line_of_sight = ${b(spell.requires_line_of_sight)}
target_type = ${spell.target_type}
effect_type = ${spell.effect_type}
damage = ${spell.damage}
life_steal_amount = ${spell.life_steal_amount}
heal_amount = ${spell.heal_amount}
shield_amount = ${spell.shield_amount}
max_casts_per_turn = ${spell.max_casts_per_turn}
vfx_delivery = ${spell.vfx_delivery ?? 0}
caster_vfx = ${s(spell.caster_vfx || "")}
impact_vfx = ${s(spell.impact_vfx || "")}
projectile_vfx = ${s(spell.projectile_vfx || "")}
projectile_speed = ${spell.projectile_speed ?? 8}
`;
}

// ─────────────────────────────────────────────────────────────────────────────
// Spell list rendering
// ─────────────────────────────────────────────────────────────────────────────

function renderList(filter = "") {
  el.spellList.innerHTML = "";
  const q = filter.toLowerCase();
  const visible = spells.filter(s => !s.isDeleted && s.spell_name.toLowerCase().includes(q));

  if (visible.length === 0) {
    el.spellList.innerHTML = `<div style="color:var(--muted);font-size:0.8rem;padding:0.5rem;text-align:center">
      ${spells.length === 0 ? "No spells loaded" : "No results"}
    </div>`;
    return;
  }

  for (const spell of visible) {
    const card = document.createElement("div");
    card.className = "spell-card" + (spell === activeSpell ? " active" : "");
    card.dataset.filename = spell.filename;

    // Icon
    const iconEl = document.createElement("div");
    iconEl.className = "spell-card-icon placeholder";
    if (spell._previewUrl) {
      const img = document.createElement("img");
      img.src = spell._previewUrl;
      img.className = "spell-card-icon";
      img.style.background = "var(--border)";
      img.onerror = () => { img.style.display = "none"; iconEl.textContent = effectEmoji(spell.effect_type); };
      card.appendChild(img);
    } else {
      iconEl.textContent = effectEmoji(spell.effect_type);
      card.appendChild(iconEl);
    }

    const info = document.createElement("div");
    info.className = "spell-card-info";
    const tagHtml = spell.isNew ? '<span class="tag-new">NEW</span>' :
                    spell.isModified ? '<span class="tag-modified">MODIFIED</span>' : "";
    info.innerHTML = `
      <div class="spell-card-name">${esc(spell.spell_name)}${tagHtml}</div>
      <div class="spell-card-meta">AP ${spell.ap_cost} · ×${spell.max_casts_per_turn} · ${targetLabel(spell.target_type)}</div>
    `;
    card.appendChild(info);

    const badge = document.createElement("span");
    badge.className = `effect-badge ${EFFECT_CLASSES[spell.effect_type]}`;
    badge.textContent = EFFECT_LABELS[spell.effect_type];
    card.appendChild(badge);

    card.addEventListener("click", () => selectSpell(spell));
    el.spellList.appendChild(card);
  }
}

function effectEmoji(type) {
  return ["⚔️", "💚", "🛡️"][type] ?? "✨";
}
function targetLabel(t) {
  return ["Enemies", "Self", "Self+Team", "Everyone"][t] ?? "?";
}
function esc(s) {
  return s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;");
}

// ─────────────────────────────────────────────────────────────────────────────
// Form
// ─────────────────────────────────────────────────────────────────────────────

function selectSpell(spell) {
  activeSpell = spell;
  populateForm(spell);
  renderList(el.spellSearch.value);
  el.emptyState.style.display = "none";
  el.spellForm.style.display = "flex";
}

function populateForm(spell) {
  el.formSpellName.textContent = spell.spell_name;
  el.formFilename.textContent  = spell.filename;
  el.fName.value        = spell.spell_name;
  el.fApCost.value      = spell.ap_cost;
  el.fMaxCasts.value    = spell.max_casts_per_turn;
  el.fMinRange.value    = spell.min_range;
  el.fMaxRange.value    = spell.max_range;
  el.fLos.checked       = spell.requires_line_of_sight;
  el.fTargetType.value  = spell.target_type;
  el.fEffectType.value  = spell.effect_type;
  el.fDamage.value      = spell.damage;
  el.fLifesteal.value   = spell.life_steal_amount;
  el.fHeal.value        = spell.heal_amount;
  el.fShield.value      = spell.shield_amount;
  el.fIconPath.value    = spell.icon;
  el.fVfxDelivery.value = spell.vfx_delivery ?? 0;
  el.fCasterVfx.value   = spell.caster_vfx || "";
  el.fImpactVfx.value   = spell.impact_vfx || "";
  el.fProjectileVfx.value = spell.projectile_vfx || "";
  el.fProjectileSpeed.value = spell.projectile_speed ?? 8;
  updateEffectBlocks();
  refreshIconPreview(spell._previewUrl || spell.icon);
}

function readForm() {
  return {
    spell_name:             el.fName.value.trim() || "Unnamed Spell",
    icon:                   el.fIconPath.value.trim(),
    ap_cost:                parseInt(el.fApCost.value) || 7,
    min_range:              parseInt(el.fMinRange.value) || 0,
    max_range:              parseInt(el.fMaxRange.value) || 1,
    requires_line_of_sight: el.fLos.checked,
    target_type:            parseInt(el.fTargetType.value),
    effect_type:            parseInt(el.fEffectType.value),
    damage:                 parseInt(el.fDamage.value) || 0,
    life_steal_amount:      parseInt(el.fLifesteal.value) || 0,
    heal_amount:            parseInt(el.fHeal.value) || 0,
    shield_amount:          parseInt(el.fShield.value) || 0,
    max_casts_per_turn:     parseInt(el.fMaxCasts.value) || 1,
    vfx_delivery:           parseInt(el.fVfxDelivery.value) || 0,
    caster_vfx:             el.fCasterVfx.value.trim(),
    impact_vfx:             el.fImpactVfx.value.trim(),
    projectile_vfx:         el.fProjectileVfx.value.trim(),
    projectile_speed:       parseFloat(el.fProjectileSpeed.value) || 8,
  };
}

function updateEffectBlocks() {
  const t = parseInt(el.fEffectType.value);
  el.blockDamage.classList.toggle("hidden", t !== 0);
  el.blockHeal.classList.toggle("hidden",   t !== 1);
  el.blockShield.classList.toggle("hidden", t !== 2);
}

function markModified() {
  if (!activeSpell) return;
  if (!activeSpell.isNew) activeSpell.isModified = true;
}

function revertForm() {
  if (!activeSpell) return;
  populateForm(activeSpell);
  activeSpell.isModified = false;
  renderList(el.spellSearch.value);
  setStatus("Reverted to saved state.");
}

// ─────────────────────────────────────────────────────────────────────────────
// Icon picker
// ─────────────────────────────────────────────────────────────────────────────

function handleIconFilePicked() {
  const file = el.fIconFile.files[0];
  if (!file) return;
  const url = URL.createObjectURL(file);
  // Auto-fill the res:// path from the filename
  el.fIconPath.value = ICON_BASE_PATH + file.name;
  refreshIconPreview(url);
  if (activeSpell) {
    activeSpell._previewUrl = url;
    markModified();
  }
}

function refreshIconPreview(src) {
  if (src) {
    el.iconPreviewBox.innerHTML = `<img src="${src}" alt="icon preview" />`;
    el.iconPreviewBox.querySelector("img").onerror = () => {
      el.iconPreviewBox.textContent = "🔮";
    };
  } else {
    el.iconPreviewBox.textContent = "🔮";
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Save
// ─────────────────────────────────────────────────────────────────────────────

async function saveSpell(e) {
  e.preventDefault();
  if (!activeSpell) return;
  if (!dirHandle) { setStatus("No folder open.", true); return; }

  const data = readForm();
  Object.assign(activeSpell, data);

  const tres = serializeTres(activeSpell);

  try {
    if (activeSpell.isNew) {
      // Create new file
      const filename = slugify(activeSpell.spell_name) + ".tres";
      const finalName = await resolveFilenameCollision(filename);
      activeSpell.filename = finalName;
      activeSpell.fileHandle = await dirHandle.getFileHandle(finalName, { create: true });
    }
    const writable = await activeSpell.fileHandle.createWritable();
    await writable.write(tres);
    await writable.close();

    activeSpell.isNew = false;
    activeSpell.isModified = false;
    el.formFilename.textContent = activeSpell.filename;
    renderList(el.spellSearch.value);
    setStatus(`✅ Saved: ${activeSpell.filename}`);
  } catch (err) {
    setStatus("Error saving: " + err.message, true);
  }
}

async function resolveFilenameCollision(filename) {
  let candidate = filename;
  let i = 1;
  // Check if a file with this name already exists among loaded spells
  while (spells.some(s => s.filename === candidate && s !== activeSpell)) {
    candidate = filename.replace(".tres", `_${i}.tres`);
    i++;
  }
  return candidate;
}

function slugify(name) {
  return name.toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_|_$/g, "") || "spell";
}

// ─────────────────────────────────────────────────────────────────────────────
// Create new spell
// ─────────────────────────────────────────────────────────────────────────────

function createNewSpell() {
  if (!dirHandle) return;

  const newSpell = {
    filename:              "new_spell.tres",
    fileHandle:            null,
    spell_name:            "New Spell",
    icon:                  "",
    ap_cost:               7,
    min_range:             1,
    max_range:             1,
    requires_line_of_sight:false,
    target_type:           0,
    effect_type:           0,
    damage:                0,
    life_steal_amount:     0,
    heal_amount:           0,
    shield_amount:         0,
    max_casts_per_turn:    1,
    vfx_delivery:          0,
    caster_vfx:            "",
    impact_vfx:            "",
    projectile_vfx:        "",
    projectile_speed:      8,
    isNew:                 true,
    isModified:            false,
    isDeleted:             false,
    _previewUrl:           "",
  };

  spells.unshift(newSpell);
  selectSpell(newSpell);
  renderList(el.spellSearch.value);
  el.fName.focus();
  el.fName.select();
  setStatus("New spell created — fill in the fields and click Save.");
}

// ─────────────────────────────────────────────────────────────────────────────
// Delete (soft — from session list only)
// ─────────────────────────────────────────────────────────────────────────────

function deleteSpell() {
  if (!activeSpell) return;
  const name = activeSpell.spell_name || activeSpell.filename;
  if (!confirm(`Remove "${name}" from the editor list?\n\nThe file on disk is NOT deleted. Reload the page to restore it.`)) return;

  activeSpell.isDeleted = true;
  activeSpell = null;
  el.spellForm.style.display = "none";
  el.emptyState.style.display = "flex";
  renderList(el.spellSearch.value);
  setStatus(`Removed from list (file unchanged on disk).`);
}

// ─────────────────────────────────────────────────────────────────────────────
// Status bar
// ─────────────────────────────────────────────────────────────────────────────

function setStatus(msg, isError = false) {
  el.statusBar.textContent = msg;
  el.statusBar.style.color = isError ? "var(--danger)" : "var(--muted)";
}
