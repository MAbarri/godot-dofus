/**
 * Item Editor — app.js
 *
 * Uses the File System Access API (Chrome/Edge) to read/write ItemResource
 * .tres files directly from/to data/models/world/items/.
 *
 * .tres format written (ItemResource schema):
 *   ItemType:   0=EQUIPMENT, 1=CONSUMABLE, 2=CRAFTING, 3=QUEST
 *   EquipSlot:  0=WEAPON, 1=HELMET, 2=CHESTPLATE, 3=BRACELET_LEFT, 4=BRACELET_RIGHT, 5=PANTS, 6=BOOTS
 *   EffectType: 0=DAMAGE, 1=HEAL, 2=SHIELD, 3=RESTORE
 *
 * Equipment with a granted_spell uses load_steps=3 and an ext_resource for the
 * spell .tres.  All other items use load_steps=2.
 */

import { getReadyDir, getOrPickReadyDir, clearProjectRoot, resPathToBlobUrl } from "../shared/fs-store.js";

// ── UIDs (from .uid sidecar files written by Godot editor)
const ITEM_SCRIPT_UID  = "uid://btfykqdu2u351";
const ITEM_SCRIPT_PATH = "res://data/models/world/items/item_res.gd";
const SPELL_SCRIPT_UID  = "uid://cp26xmvmk3vuh";
const SPELL_SCRIPT_PATH = "res://data/models/world/spells/spell_res.gd";

const ITEMS_SUBPATH   = "data/models/world/items";
const ICON_BASE_PATH  = "res://assets/textures/ui/icons/items/";

const EQUIP_SLOT_LABELS   = ["Weapon", "Helmet", "Chestplate", "L. Bracelet", "R. Bracelet", "Pants", "Boots"];
const EFFECT_LABELS       = ["Damage", "Heal", "Shield", "Restore"];
const EFFECT_CLASSES      = ["damage", "heal", "shield", "heal"];
const ITEM_TYPE_LABELS    = ["Equipment", "Consumable", "Crafting", "Quest"];

// ─────────────────────────────────────────────────────────────────────────────
// State
// ─────────────────────────────────────────────────────────────────────────────

/** @type {FileSystemDirectoryHandle|null} */
let dirHandle = null;

/**
 * @typedef {{
 *   filename: string,
 *   fileHandle: FileSystemFileHandle|null,
 *   item_name: string,
 *   icon: string,
 *   description: string,
 *   item_type: number,       // 0=EQUIPMENT 1=CONSUMABLE 2=CRAFTING 3=QUEST
 *   min_level: number,
 *   set_id: string,
 *   buy_price: number,
 *   sell_price: number,
 *   region: string,
 *   equip_slot: number,      // 0=WEAPON 1=HELMET 2=CHESTPLATE 3=BRACELET_LEFT 4=BRACELET_RIGHT 5=PANTS 6=BOOTS
 *   stat_modifiers: Object,  // { "attack_power": 5, ... }
 *   granted_spell: string,   // res:// path or ""
 *   target_type: number,
 *   effect_type: number,
 *   ap_cost: number,
 *   min_range: number,
 *   max_range: number,
 *   damage: number,
 *   heal_amount: number,
 *   shield_amount: number,
 *   mp_amount: number,
 *   ap_amount: number,
 *   max_stack: number,
 *   isNew: boolean,
 *   isModified: boolean,
 *   isDeleted: boolean,
 *   _previewUrl: string,
 * }} ItemEntry
 */

/** @type {ItemEntry[]} */
let items = [];

/** @type {ItemEntry|null} */
let activeItem = null;

// ─────────────────────────────────────────────────────────────────────────────
// DOM refs
// ─────────────────────────────────────────────────────────────────────────────
const el = {
  openFolderBtn:   document.getElementById("open-folder-btn"),
  changeFolderBtn: document.getElementById("change-folder-btn"),
  newItemBtn:      document.getElementById("new-item-btn"),
  itemSearch:      document.getElementById("item-search"),
  itemList:        document.getElementById("item-list"),
  emptyState:      document.getElementById("empty-state"),
  itemForm:        document.getElementById("item-form"),
  formItemName:    document.getElementById("form-item-name"),
  formFilename:    document.getElementById("form-filename"),
  apiWarning:      document.getElementById("api-warning"),
  statusBar:       document.getElementById("status-bar"),
  // Tabs
  tabEquipment:    document.getElementById("tab-equipment"),
  tabConsumable:   document.getElementById("tab-consumable"),
  tabCrafting:     document.getElementById("tab-crafting"),
  tabQuest:        document.getElementById("tab-quest"),
  fItemType:       document.getElementById("f-item-type"),
  sectionEquip:    document.getElementById("section-equip"),
  sectionConsumable:document.getElementById("section-consumable"),
  fMinLevel:       document.getElementById("f-min-level"),
  fSetId:          document.getElementById("f-set-id"),
  fBuyPrice:       document.getElementById("f-buy-price"),
  fSellPrice:      document.getElementById("f-sell-price"),
  fRegion:         document.getElementById("f-region"),
  // Common
  fName:           document.getElementById("f-name"),
  fDescription:    document.getElementById("f-description"),
  fIconPath:       document.getElementById("f-icon-path"),
  fIconFile:       document.getElementById("f-icon-file"),
  iconPreviewBox:  document.getElementById("icon-preview-box"),
  // Equipment
  fEquipSlot:      document.getElementById("f-equip-slot"),
  statModsList:    document.getElementById("stat-mods-list"),
  addStatModBtn:   document.getElementById("add-stat-mod-btn"),
  fGrantedSpell:   document.getElementById("f-granted-spell"),
  // Consumable
  fTargetType:     document.getElementById("f-target-type"),
  fEffectType:     document.getElementById("f-effect-type"),
  fApCost:         document.getElementById("f-ap-cost"),
  fMinRange:       document.getElementById("f-min-range"),
  fMaxRange:       document.getElementById("f-max-range"),
  fDamage:         document.getElementById("f-damage"),
  fHeal:           document.getElementById("f-heal"),
  fShield:         document.getElementById("f-shield"),
  fMpAmount:       document.getElementById("f-mp-amount"),
  fApAmount:       document.getElementById("f-ap-amount"),
  fMaxStack:       document.getElementById("f-max-stack"),
  blockDamage:     document.getElementById("block-damage"),
  blockHeal:       document.getElementById("block-heal"),
  blockShield:     document.getElementById("block-shield"),
  blockRestore:    document.getElementById("block-restore"),
  revertBtn:       document.getElementById("revert-btn"),
  deleteBtn:       document.getElementById("delete-btn"),
};

// ─────────────────────────────────────────────────────────────────────────────
// Init
// ─────────────────────────────────────────────────────────────────────────────

if (!("showDirectoryPicker" in window)) {
  el.apiWarning.style.display = "block";
  el.openFolderBtn.disabled = true;
  setStatus("⚠️ File System Access API not supported — use Chrome or Edge.", true);
} else {
  autoLoad();
}

el.openFolderBtn.addEventListener("click", openFolder);
el.changeFolderBtn.addEventListener("click", changeFolder);
el.newItemBtn.addEventListener("click", createNewItem);
el.itemSearch.addEventListener("input", () => renderList(el.itemSearch.value));
el.itemForm.addEventListener("submit", saveItem);
el.revertBtn.addEventListener("click", revertForm);
el.deleteBtn.addEventListener("click", deleteItem);
el.tabEquipment.addEventListener("click", () => setItemType(0));
el.tabConsumable.addEventListener("click", () => setItemType(1));
el.tabCrafting.addEventListener("click", () => setItemType(2));
el.tabQuest.addEventListener("click", () => setItemType(3));
el.fEffectType.addEventListener("change", updateEffectBlocks);
el.addStatModBtn.addEventListener("click", addStatModRow);
el.fIconFile.addEventListener("change", handleIconFilePicked);
el.fName.addEventListener("input", () => {
  el.formItemName.textContent = el.fName.value || "Item Name";
  markModified();
});
[el.fDescription, el.fIconPath, el.fEquipSlot, el.fGrantedSpell,
 el.fTargetType, el.fEffectType, el.fApCost, el.fMinRange, el.fMaxRange,
 el.fDamage, el.fHeal, el.fShield, el.fMpAmount, el.fApAmount, el.fMaxStack,
 el.fMinLevel, el.fSetId, el.fBuyPrice, el.fSellPrice, el.fRegion].forEach(f => {
  f.addEventListener("change", markModified);
});

// ─────────────────────────────────────────────────────────────────────────────
// Folder access
// ─────────────────────────────────────────────────────────────────────────────

async function autoLoad() {
  try {
    const { dir } = await getReadyDir(ITEMS_SUBPATH);
    dirHandle = dir;
    await loadItemsFromDir();
    el.newItemBtn.disabled = false;
    el.openFolderBtn.style.display = "none";
    el.changeFolderBtn.style.display = "";
  } catch (e) {
    if (e.message === "NO_ROOT") {
      setStatus("Click \"Load Items\" to pick your project folder once.");
    } else if (e.message === "PERMISSION_DENIED") {
      setStatus("Permission denied — click \"Load Items\" to re-authorise.", true);
    } else {
      setStatus("Could not find items folder. Click \"Load Items\".", true);
    }
  }
}

async function openFolder() {
  try {
    const { dir } = await getOrPickReadyDir(ITEMS_SUBPATH);
    dirHandle = dir;
    await loadItemsFromDir();
    el.newItemBtn.disabled = false;
    el.openFolderBtn.style.display = "none";
    el.changeFolderBtn.style.display = "";
  } catch (e) {
    if (e.name === "AbortError") return;
    setStatus(e.message, true);
  }
}

async function changeFolder() {
  await clearProjectRoot();
  el.openFolderBtn.style.display = "";
  el.changeFolderBtn.style.display = "none";
  el.newItemBtn.disabled = true;
  dirHandle = null;
  items = [];
  renderList();
  setStatus("Project root cleared. Click \"Load Items\" to pick again.");
}

async function loadItemsFromDir() {
  items = [];
  await collectItems(dirHandle, "");
  items.sort((a, b) => a.item_name.localeCompare(b.item_name));
  renderList();
  setStatus(`Loaded ${items.length} item(s) from ${dirHandle.name}`);
}

async function collectItems(dir, prefix) {
  for await (const [name, handle] of dir.entries()) {
    if (handle.kind === "directory") {
      if (name.startsWith(".")) continue;
      await collectItems(handle, prefix + name + "/");
      continue;
    }
    if (!name.endsWith(".tres")) continue;
    try {
      const file = await handle.getFile();
      const text = await file.text();
      const item = parseTres(text);
      item.filename  = prefix + name;
      item.fileHandle = handle;
      item.isNew      = false;
      item.isModified = false;
      item.isDeleted  = false;
      item._previewUrl = await resPathToBlobUrl(item.icon);
      items.push(item);
    } catch (e) {
      console.warn("Skipping", prefix + name, e);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// .tres parser
// ─────────────────────────────────────────────────────────────────────────────

function parseTres(text) {
  const get = (key, fallback) => {
    const re = new RegExp(`^${key}\\s*=\\s*(.+)$`, "m");
    const m = text.match(re);
    if (!m) return fallback;
    const v = m[1].trim();
    if (v.startsWith('"') && v.endsWith('"')) return v.slice(1, -1);
    if (v === "true") return true;
    if (v === "false") return false;
    const n = Number(v);
    if (!isNaN(n)) return n;
    return fallback;
  };

  // Parse stat_modifiers dictionary: { "key": value, ... }
  const statMods = {};
  const dictMatch = text.match(/^stat_modifiers\s*=\s*\{([^}]*)\}/m);
  if (dictMatch) {
    for (const pair of dictMatch[1].matchAll(/"(\w+)":\s*(-?\d+(?:\.\d+)?)/g)) {
      statMods[pair[1]] = Number(pair[2]);
    }
  }

  // Parse granted_spell: either null or ExtResource path from header ext_resources
  let grantedSpell = "";
  const grantedLine = text.match(/^granted_spell\s*=\s*(.+)$/m);
  if (grantedLine && grantedLine[1].trim() !== "null") {
    // Extract id from ExtResource("id_here")
    const extId = grantedLine[1].match(/ExtResource\("([^"]+)"\)/)?.[1];
    if (extId) {
      // Find the path for this id in the ext_resource headers
      const pathMatch = text.match(new RegExp(`\\[ext_resource[^\\]]*id="${extId}"[^\\]]*\\]`));
      if (!pathMatch) {
        // try alternate header order
        const pathMatch2 = text.match(new RegExp(`path="([^"]+)"[^\\]]*id="${extId}"`));
        if (pathMatch2) grantedSpell = pathMatch2[1];
      } else {
        const pM = pathMatch[0].match(/path="([^"]+)"/);
        if (pM) grantedSpell = pM[1];
      }
    }
  }

  return {
    item_name:    get("item_name",    "Unnamed Item"),
    icon:         get("icon",         ""),
    description:  get("description",  ""),
    item_type:    get("item_type",    0),
    min_level:    get("min_level",    1),
    set_id:       get("set_id",       ""),
    buy_price:    get("buy_price",    0),
    sell_price:   get("sell_price",   0),
    region:       get("region",       ""),
    equip_slot:   get("equip_slot",   2),
    stat_modifiers: statMods,
    granted_spell:  grantedSpell,
    target_type:  get("target_type",  1),
    effect_type:  get("effect_type",  1),
    ap_cost:      get("ap_cost",      3),
    min_range:    get("min_range",    0),
    max_range:    get("max_range",    0),
    damage:       get("damage",       0),
    heal_amount:  get("heal_amount",  0),
    shield_amount:get("shield_amount",0),
    mp_amount:    get("mp_amount",    0),
    ap_amount:    get("ap_amount",    0),
    max_stack:    get("max_stack",    5),
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// .tres serializer
// ─────────────────────────────────────────────────────────────────────────────

function serializeTres(item) {
  const s = v => `"${v}"`;
  const hasSpell = item.granted_spell && item.granted_spell.trim() !== "";
  const loadSteps = hasSpell ? 3 : 2;

  const spellExtResource = hasSpell
    ? `[ext_resource type="Resource" uid="${SPELL_SCRIPT_UID}" path="${item.granted_spell}" id="2_spell"]\n`
    : "";

  // Stat modifiers dict
  const modEntries = Object.entries(item.stat_modifiers)
    .map(([k, v]) => `"${k}": ${Number.isInteger(v) ? v : Number(v)}`)
    .join(", ");
  const modDict = `{ ${modEntries} }`;

  const grantedSpellLine = hasSpell
    ? `granted_spell = ExtResource("2_spell")`
    : `granted_spell = null`;

  return `[gd_resource type="Resource" script_class="ItemResource" load_steps=${loadSteps} format=3]

[ext_resource type="Script" uid="${ITEM_SCRIPT_UID}" path="${ITEM_SCRIPT_PATH}" id="1_item"]
${spellExtResource}
[resource]
script = ExtResource("1_item")
item_name = ${s(item.item_name)}
icon = ${s(item.icon)}
description = ${s(item.description)}
item_type = ${item.item_type}
min_level = ${item.min_level}
set_id = ${s(item.set_id || "")}
buy_price = ${item.buy_price}
sell_price = ${item.sell_price}
region = ${s(item.region || "")}
equip_slot = ${item.equip_slot}
stat_modifiers = ${modDict}
${grantedSpellLine}
target_type = ${item.target_type}
effect_type = ${item.effect_type}
ap_cost = ${item.ap_cost}
min_range = ${item.min_range}
max_range = ${item.max_range}
damage = ${item.damage}
heal_amount = ${item.heal_amount}
shield_amount = ${item.shield_amount}
mp_amount = ${item.mp_amount || 0}
ap_amount = ${item.ap_amount || 0}
max_stack = ${item.max_stack}
`;
}

// ─────────────────────────────────────────────────────────────────────────────
// Item list rendering
// ─────────────────────────────────────────────────────────────────────────────

function renderList(filter = "") {
  el.itemList.innerHTML = "";
  const q = filter.toLowerCase();
  const visible = items.filter(i => !i.isDeleted && i.item_name.toLowerCase().includes(q));

  if (visible.length === 0) {
    el.itemList.innerHTML = `<div style="color:var(--muted);font-size:0.8rem;padding:0.5rem;text-align:center">
      ${items.length === 0 ? "No items loaded" : "No results"}
    </div>`;
    return;
  }

  for (const item of visible) {
    const card = document.createElement("div");
    card.className = "spell-card" + (item === activeItem ? " active" : "");

    const iconEl = document.createElement("div");
    iconEl.className = "spell-card-icon placeholder";
    if (item._previewUrl) {
      const img = document.createElement("img");
      img.src = item._previewUrl;
      img.className = "spell-card-icon";
      img.style.background = "var(--border)";
      img.onerror = () => { img.style.display = "none"; iconEl.textContent = itemEmoji(item); };
      card.appendChild(img);
    } else {
      iconEl.textContent = itemEmoji(item);
      card.appendChild(iconEl);
    }

    const info = document.createElement("div");
    info.className = "spell-card-info";
    const tagHtml = item.isNew ? '<span class="tag-new">NEW</span>' :
                    item.isModified ? '<span class="tag-modified">MODIFIED</span>' : "";
    const typeLabel = ITEM_TYPE_LABELS[item.item_type] ?? "?";
    const subLabel  = item.item_type === 0
      ? EQUIP_SLOT_LABELS[item.equip_slot] ?? "?"
      : item.item_type === 1
        ? `${EFFECT_LABELS[item.effect_type] ?? "?"} · ${item.ap_cost} AP`
        : (item.region || item.set_id || `lv ${item.min_level || 1}`);
    info.innerHTML = `
      <div class="spell-card-name">${esc(item.item_name)}${tagHtml}</div>
      <div class="spell-card-meta">${typeLabel} · ${subLabel}</div>
    `;
    card.appendChild(info);

    const badge = document.createElement("span");
    badge.className = `effect-badge ${item.item_type === 0 ? "shield" : EFFECT_CLASSES[item.effect_type]}`;
    badge.textContent = typeLabel;
    card.appendChild(badge);

    card.addEventListener("click", () => selectItem(item));
    el.itemList.appendChild(card);
  }
}

function itemEmoji(item) {
  if (item.item_type === 0) return ["⚔️","🛡️","💍"][item.equip_slot] ?? "🗡️";
  if (item.item_type === 2) return "🪨";
  if (item.item_type === 3) return "📜";
  return ["💥","🧪","✨","⚡"][item.effect_type] ?? "🎒";
}
function esc(s) {
  return s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;");
}

// ─────────────────────────────────────────────────────────────────────────────
// Form
// ─────────────────────────────────────────────────────────────────────────────

function selectItem(item) {
  activeItem = item;
  populateForm(item);
  renderList(el.itemSearch.value);
  el.emptyState.style.display = "none";
  el.itemForm.style.display = "flex";
}

function populateForm(item) {
  el.formItemName.textContent = item.item_name;
  el.formFilename.textContent  = item.filename;
  el.fName.value        = item.item_name;
  el.fDescription.value = item.description;
  el.fIconPath.value    = item.icon;
  setItemType(item.item_type, false);
  el.fMinLevel.value    = item.min_level ?? 1;
  el.fSetId.value       = item.set_id || "";
  el.fBuyPrice.value    = item.buy_price ?? 0;
  el.fSellPrice.value   = item.sell_price ?? 0;
  el.fRegion.value      = item.region || "";
  // Equipment
  el.fEquipSlot.value   = item.equip_slot;
  renderStatMods(item.stat_modifiers);
  el.fGrantedSpell.value = item.granted_spell || "";
  // Consumable
  el.fTargetType.value  = item.target_type;
  el.fEffectType.value  = item.effect_type;
  el.fApCost.value      = item.ap_cost;
  el.fMinRange.value    = item.min_range;
  el.fMaxRange.value    = item.max_range;
  el.fDamage.value      = item.damage;
  el.fHeal.value        = item.heal_amount;
  el.fShield.value      = item.shield_amount;
  el.fMpAmount.value    = item.mp_amount || 0;
  el.fApAmount.value    = item.ap_amount || 0;
  el.fMaxStack.value    = item.max_stack;
  updateEffectBlocks();
  refreshIconPreview(item._previewUrl || item.icon);
}

function readForm() {
  const statMods = {};
  for (const row of el.statModsList.querySelectorAll(".stat-mod-row")) {
    const key = row.querySelector("select").value;
    const val = Number(row.querySelector("input").value);
    if (key && val !== 0 && !Number.isNaN(val)) statMods[key] = val;
  }

  return {
    item_name:     el.fName.value.trim() || "Unnamed Item",
    icon:          el.fIconPath.value.trim(),
    description:   el.fDescription.value.trim(),
    item_type:     parseInt(el.fItemType.value),
    min_level:     Number.isNaN(parseInt(el.fMinLevel.value)) ? 1 : parseInt(el.fMinLevel.value),
    set_id:        el.fSetId.value.trim(),
    buy_price:     parseInt(el.fBuyPrice.value) || 0,
    sell_price:    parseInt(el.fSellPrice.value) || 0,
    region:        el.fRegion.value,
    equip_slot:    parseInt(el.fEquipSlot.value),
    stat_modifiers: statMods,
    granted_spell: el.fGrantedSpell.value.trim(),
    target_type:   parseInt(el.fTargetType.value),
    effect_type:   parseInt(el.fEffectType.value),
    ap_cost:       Number.isNaN(parseInt(el.fApCost.value)) ? 3 : parseInt(el.fApCost.value),
    min_range:     parseInt(el.fMinRange.value) || 0,
    max_range:     parseInt(el.fMaxRange.value) || 0,
    damage:        parseInt(el.fDamage.value) || 0,
    heal_amount:   parseInt(el.fHeal.value) || 0,
    shield_amount: parseInt(el.fShield.value) || 0,
    mp_amount:     parseInt(el.fMpAmount.value) || 0,
    ap_amount:     parseInt(el.fApAmount.value) || 0,
    max_stack:     parseInt(el.fMaxStack.value) || 5,
  };
}

function setItemType(type, triggerMarkModified = true) {
  el.fItemType.value = type;
  el.tabEquipment.classList.toggle("active", type === 0);
  el.tabConsumable.classList.toggle("active", type === 1);
  el.tabCrafting.classList.toggle("active", type === 2);
  el.tabQuest.classList.toggle("active", type === 3);
  el.sectionEquip.classList.toggle("visible", type === 0);
  el.sectionConsumable.classList.toggle("visible", type === 1);
  if (triggerMarkModified) markModified();
}

function updateEffectBlocks() {
  const t = parseInt(el.fEffectType.value);
  el.blockDamage.classList.toggle("hidden", t !== 0);
  el.blockHeal.classList.toggle("hidden",   t !== 1);
  el.blockShield.classList.toggle("hidden", t !== 2);
  el.blockRestore.classList.toggle("hidden", t !== 3);
}

// ── Stat modifier rows ────────────────────────────────────────────────────────

const STAT_KEYS = ["vitality","strength","agility","intelligence","wisdom","max_health","mp_max","ap_max","movement","range","cast_range","power","resist_physical","resist_earth","resist_water","resist_fire","resist_air","crit_rate","crit_damage"];

function renderStatMods(mods) {
  el.statModsList.innerHTML = "";
  for (const [key, val] of Object.entries(mods)) {
    addStatModRow(key, val);
  }
}

function addStatModRow(key = "strength", val = 0) {
  const row = document.createElement("div");
  row.className = "stat-mod-row";

  const sel = document.createElement("select");
  for (const k of STAT_KEYS) {
    const opt = document.createElement("option");
    opt.value = k;
    opt.textContent = k;
    if (k === key) opt.selected = true;
    sel.appendChild(opt);
  }

  const inp = document.createElement("input");
  inp.type = "number";
  inp.min = "-999";
  inp.max = "999";
  inp.step = "any";
  inp.value = val;

  const rm = document.createElement("button");
  rm.type = "button";
  rm.textContent = "✕";
  rm.addEventListener("click", () => { row.remove(); markModified(); });

  sel.addEventListener("change", markModified);
  inp.addEventListener("input", markModified);

  row.appendChild(sel);
  row.appendChild(inp);
  row.appendChild(rm);
  el.statModsList.appendChild(row);
}

function markModified() {
  if (!activeItem) return;
  if (!activeItem.isNew) activeItem.isModified = true;
}

function revertForm() {
  if (!activeItem) return;
  populateForm(activeItem);
  activeItem.isModified = false;
  renderList(el.itemSearch.value);
  setStatus("Reverted to saved state.");
}

// ─────────────────────────────────────────────────────────────────────────────
// Icon picker
// ─────────────────────────────────────────────────────────────────────────────

function handleIconFilePicked() {
  const file = el.fIconFile.files[0];
  if (!file) return;
  const url = URL.createObjectURL(file);
  el.fIconPath.value = ICON_BASE_PATH + file.name;
  refreshIconPreview(url);
  if (activeItem) {
    activeItem._previewUrl = url;
    markModified();
  }
}

function refreshIconPreview(src) {
  if (src) {
    el.iconPreviewBox.innerHTML = `<img src="${src}" alt="icon preview" />`;
    el.iconPreviewBox.querySelector("img").onerror = () => {
      el.iconPreviewBox.textContent = "🗡️";
    };
  } else {
    el.iconPreviewBox.textContent = "🗡️";
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Save
// ─────────────────────────────────────────────────────────────────────────────

async function saveItem(e) {
  e.preventDefault();
  if (!activeItem) return;
  if (!dirHandle) { setStatus("No folder open.", true); return; }

  const data = readForm();
  Object.assign(activeItem, data);

  const tres = serializeTres(activeItem);

  try {
    if (activeItem.isNew) {
      const filename = slugify(activeItem.item_name) + ".tres";
      const finalName = await resolveFilenameCollision(filename);
      activeItem.filename   = finalName;
      activeItem.fileHandle = await dirHandle.getFileHandle(finalName, { create: true });
    }
    const writable = await activeItem.fileHandle.createWritable();
    await writable.write(tres);
    await writable.close();

    activeItem.isNew = false;
    activeItem.isModified = false;
    el.formFilename.textContent = activeItem.filename;
    renderList(el.itemSearch.value);
    setStatus(`✅ Saved: ${activeItem.filename}`);
  } catch (err) {
    setStatus("Error saving: " + err.message, true);
  }
}

async function resolveFilenameCollision(filename) {
  let candidate = filename;
  let i = 1;
  while (items.some(it => it.filename === candidate && it !== activeItem)) {
    candidate = filename.replace(".tres", `_${i}.tres`);
    i++;
  }
  return candidate;
}

function slugify(name) {
  return name.toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_|_$/g, "") || "item";
}

// ─────────────────────────────────────────────────────────────────────────────
// Create new item
// ─────────────────────────────────────────────────────────────────────────────

function createNewItem() {
  if (!dirHandle) return;
  const newItem = {
    filename:        "new_item.tres",
    fileHandle:      null,
    item_name:       "New Item",
    icon:            "",
    description:     "",
    item_type:       1,       // default to consumable
    min_level:       1,
    set_id:          "",
    buy_price:       0,
    sell_price:      0,
    region:          "",
    equip_slot:      2,
    stat_modifiers:  {},
    granted_spell:   "",
    target_type:     1,
    effect_type:     1,
    ap_cost:         3,
    min_range:       0,
    max_range:       0,
    damage:          0,
    heal_amount:     0,
    shield_amount:   0,
    mp_amount:       0,
    ap_amount:       0,
    max_stack:       5,
    isNew:           true,
    isModified:      false,
    isDeleted:       false,
    _previewUrl:     "",
  };
  items.unshift(newItem);
  selectItem(newItem);
  renderList(el.itemSearch.value);
  el.fName.focus();
  el.fName.select();
  setStatus("New item created — fill in the fields and click Save.");
}

// ─────────────────────────────────────────────────────────────────────────────
// Delete (soft)
// ─────────────────────────────────────────────────────────────────────────────

function deleteItem() {
  if (!activeItem) return;
  const name = activeItem.item_name || activeItem.filename;
  if (!confirm(`Remove "${name}" from the editor list?\n\nThe file on disk is NOT deleted. Reload the page to restore it.`)) return;
  activeItem.isDeleted = true;
  activeItem = null;
  el.itemForm.style.display = "none";
  el.emptyState.style.display = "flex";
  renderList(el.itemSearch.value);
  setStatus(`Removed from list (file unchanged on disk).`);
}

// ─────────────────────────────────────────────────────────────────────────────
// Status bar
// ─────────────────────────────────────────────────────────────────────────────

function setStatus(msg, isError = false) {
  el.statusBar.textContent = msg;
  el.statusBar.style.color = isError ? "var(--danger)" : "var(--muted)";
}
