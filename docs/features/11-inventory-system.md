# Feature 10 — Inventory System

## Overview

A persistent party inventory supporting four item types:
- **Equipment** — passive gear worn in 7 slots (Weapon / Helmet / Chestplate / Left Bracelet / Right Bracelet / Pants / Boots). Grants flat stat modifiers and optionally a bonus spell. `min_level` gates equip. Matching `set_id` on all 7 slots applies a panoply bonus from `sets.json`.
- **Consumables** — stackable items used in combat at an AP cost. Apply Damage / Heal / Shield / Restore effects using the same dispatch path as spells.
- **Crafting** — stackable materials (max stack 99). Used by recipes; sold/bought at vendors.
- **Quest** — bag display only. Not equipped, used, sold, or crafted.

Inventory persists across combat encounters via `data/models/world/items/player_inventory.json` (`party_bag`, `equipment`, `fils`). The shared party bag has a hard cap of **80 distinct item stacks** (`InventoryService.MAX_BAG_STACKS`). Currency is **Fils** (`PartyInventoryResource.fils`); a new game starts with 80.

Equip/unequip is a fully in-game operation via the Inventory panel. Crafting and trading are NPC services — see [17-crafting-trading.md](17-crafting-trading.md).

---

## Architecture

### Resource + Service pattern (mirrors spell system)

| File | Class | Role |
|---|---|---|
| `data/models/world/items/item_res.gd` | `ItemResource` | Static data: name, icon, type, equip slot, stat modifiers, granted spell, consumable effect fields |
| `data/models/world/items/party_inventory_res.gd` | `PartyInventoryResource` | Runtime state: `party_bag` dict (res_path→qty), `equipment` dict (hero_id→{slot→ItemResource}) |
| `data/models/world/items/service/inventory_serv.gd` | `InventoryService` | Load/save JSON, equip/unequip, stat modifier aggregation, consumable use |
| `data/models/world/items/player_inventory.json` | — | Persisted party bag quantities + per-hero equipped items |

### Key `ItemResource` fields

```gdscript
enum ItemType   { EQUIPMENT, CONSUMABLE, CRAFTING, QUEST }  # append-only
enum EquipSlot  { WEAPON, HELMET, CHESTPLATE, BRACELET_LEFT, BRACELET_RIGHT, PANTS, BOOTS }
enum EffectType { DAMAGE, HEAL, SHIELD, RESTORE }

# Common
@export var item_name: String
@export var icon: String           # res:// png
@export var description: String
@export var item_type: ItemType
@export var min_level: int
@export var set_id: String
@export var buy_price / sell_price: int
@export var region: String

# Equipment-only
@export var equip_slot: EquipSlot
@export var stat_modifiers: Dictionary  # includes resist_* / crit_rate / crit_damage
@export var granted_spell: SpellResource  # optional bonus skill, null = none

# Consumable-only (shares field names with SpellResource for duck-typing)
@export var target_type: SpellResource.TargetType
@export var effect_type: EffectType
@export var ap_cost: int
@export var min_range / max_range: int
@export var damage / heal_amount / shield_amount: int
@export var max_stack: int
```

---

## Equip / unequip

`InventoryService.equip(hero_id, item)` / `.unequip(hero_id, slot)` are the only entry
points that mutate `PartyInventoryResource.equipment` — used by both the in-game
Inventory panel and (indirectly, via direct JSON edits) the browser Character Editor.

- **`equip()`** requires the item to currently be in the shared `party_bag` (qty > 0).
  It consumes one unit from the bag, and if the target slot already holds an item,
  that item is returned to the bag first (a same-slot swap) — items are never
  silently deleted.
- **`unequip()`** returns the removed item to the bag.
- Both respect `MAX_BAG_STACKS` (80) — an `add_item()` call that would exceed the cap
  fails (returns `false`, logs a warning) rather than silently dropping the item or
  ignoring the cap.
- `equip()` also fails when the hero's persisted level is below `item.min_level`.
- After piece modifiers, a complete 7/7 matching `set_id` applies `sets.json` bonuses (resists, crit, vitality, etc.).
- `get_bag_items()` returns every item currently in the bag — used by the Inventory panel's bag grid. `get_available_consumables()` (consumables only) is still used by the combat hotbar.

### NOTE: `EquipSlot` enum indices are persisted data

`player_inventory.json` and `equip_slot` on every `.tres` item store the enum's
**integer** value, not its name. Do not reorder existing `EquipSlot` entries —
only append new ones at the end — or all authored equipment data will silently
point at the wrong slot.

---

## Stats integration

`InventoryService.apply_equipment_to_stats(hero_id, stats)` is called by `Stats.apply_equipment()` (new method), which is called from `Expertise._ready()` immediately after `Stats.import_stats()`.

- Applies `stat_modifiers` as flat additions to the matching `Stats` fields (including `resist_physical/earth/water/fire/air`, `crit_rate`, `crit_damage`).
- If all 7 equipped pieces share a `set_id`, applies that set's bonus dict the same way.
- Appends `granted_spell` to `stats.spells` (deduped — won't add if already present as a base spell).
- `hero_id` = `stats.expertise.to_lower()` (e.g. `"knight"`), matching the key used in `player_inventory.json`.

`Stats.import_stats()` was also changed to `.duplicate()` the spells array so that appended granted spells do not mutate the shared `StatsResource`.

### Live recompute for equip changes made mid-session

`apply_equipment_to_stats()` is additive and was historically only ever run once,
at spawn (`Expertise._ready()`). Equipping from the new in-game panel needed a way
to reflect a change on an **already-spawned** pawn without waiting for the next spawn:

- `Stats.recompute(base_stats, inv_service)` (new) resets every field from `base_stats`
  via `import_stats()`, then re-runs `apply_equipment()`. It preserves `curr_health` as
  a *fraction* of the (possibly changed) max_health, so equipping mid-combat doesn't
  act as a free full heal.
- `TacticsPawn.recompute_stats(inv_service)` (new) is the pawn-level entry point —
  looks up its own `Expertise.starting_stats` and calls `stats.recompute()`.
- `TacticsControls._on_inventory_equipment_changed(hero_id)` (new, in `controls.gd`)
  is called via the panel's new `equipment_changed` signal. It searches the tree for
  a live player-side `TacticsPawn` matching `hero_id` (case-insensitive) and, if found,
  calls `recompute_stats()` on it. If that pawn is also the currently-selected combat
  pawn, the spell hotbar is force-rebuilt (a `granted_spell` may have appeared/vanished)
  and the CharacterInfo stats panel is refreshed immediately.
- If no live pawn matches (e.g. equipping in exploration mode, or for a hero not in
  the current fight), this is a no-op — the change still applies correctly at the
  *next* spawn via the normal `Expertise._ready()` path.
- The Inventory panel itself never depends on a live pawn to show stats: it always
  builds an off-tree preview `Stats` object from `hero/{hero_id}.tres` + current
  equipment (`InventoryPanel._compute_preview_stats()`), so the readout works
  identically whether or not that hero is currently spawned.

---

## Combat: consumable use

Consumables reuse the existing combat stage machine with minimal changes:

- `TacticsParticipantResource` gained `selected_item: ItemResource` alongside the existing `selected_spell`.
- `TacticsPlayerService.display_attackable_targets()` reads `selected_item` when `selected_spell` is null (both share `target_type`, `min_range`, `max_range`).
- `TacticsControlsSelectionService.select_pawn_to_attack()` and `_is_valid_spell_target()` similarly duck-type over the active action.
- `TacticsParticipantCombatService.attack_pawn()` routes to `InventoryService.use_consumable()` when `selected_item` is set; otherwise the original spell path runs unchanged.
- `use_consumable()` follows the same **one-shot guard** (`has_applied_spell_effect`) used by `cast_spell_on_pawn()` — critical to prevent per-frame reapplication. Decrements party bag qty and saves immediately.

### Flow to use a consumable in combat

1. Player clicks a consumable button in the spell hotbar (added after spell slots in `_rebuild_spell_hotbar`).
   OR opens Inventory popup → clicks "Use (N AP)" on an item.
2. `selection.gd::player_wants_to_use_item(item, inv_service)` is called — sets `selected_item`, enters `STAGE_DISPLAY_TARGETS`.
3. Normal targeting stages run (DISPLAY_TARGETS → SELECT_ATTACK_TARGET → ATTACK) using `target_type`/`max_range` from `ItemResource`.
4. `combat.gd::attack_pawn()` item path resolves; `InventoryService.use_consumable()` fires the effect once.
5. Returns to `STAGE_SHOW_ACTIONS`.

---

## HUD

- **Consumable hotbar buttons**: `_rebuild_spell_hotbar(pawn)` in `controls.gd` now fills slots after all spell buttons with consumable buttons (from `InventoryService.get_available_consumables()`). Shows item name + qty badge. Disabled when qty = 0 or insufficient AP.
- **Inventory panel** (`inventory_panel.gd`): a big overlay that fills the screen **above the HUDBar** — it never overlaps the bottom action bar. Sizing/position is recomputed every time the panel opens and on every window resize (`_reposition()`, mirrors `TacticsControls._update_hud_height()`'s landscape/portrait math so its bottom edge always sits `GAP_ABOVE_HUD` px above the real HUDBar height). Margins shrink in portrait (`MARGIN_PORTRAIT` vs `MARGIN_LANDSCAPE`) so content fills more of the narrower screen. Fully interactive, not just a read-only display. Toggle via the "Inventory" button in the Actions section, available in both combat and exploration mode. Contents:
  - **Hero portrait tabs** across the top — one per `player_roster.json` entry (archer/chemist/cleric/knight), using the existing `chr_pawn_*.png` sprites as tab icons. Clicking a tab switches which hero's equipment/stats are shown. Defaults to the currently-selected combat pawn's hero when opened mid-combat.
  - **Equipment silhouette** (left pane) — the active hero's 7 equip slots laid out in an anatomical arrangement (Weapon to the side; Helmet/Chestplate/Pants/Boots in a center column; Bracelets flanking the chest). Empty slots show a plain label placeholder (no slot-icon art exists yet, see Known gaps); filled slots show the item's icon (or a text fallback) and a tooltip with its full stat/spell summary. **Clicking a filled slot unequips it** back into the bag.
  - **Live stats readout** (right of the silhouette) — HP / Attack / Atk Range / Movement / MP / AP / spell count for the active hero, recomputed from base stats + current equipment on every rebuild (see [Stats integration](#stats-integration) above). Updates instantly on every equip/unequip, no panel close/reopen needed.
  - **Party bag grid** (right pane) — 80-cell scrollable grid showing every item in the shared bag as an icon/text button with a qty badge (`get_bag_items()`). Header shows Fils and `Party Bag (n/80)`. Filter chips: All / Gear / Consumables / Materials / Quest. Empty cells are inert placeholders.
  - **Layout**: side-by-side (equipment pane | bag pane) in landscape; stacked vertically (equipment pane above bag pane, each full-width) in portrait so neither pane is squeezed — re-evaluated automatically if the device is rotated while the panel is open.
    - Clicking an **equipment** cell equips it onto the active hero tab's matching slot (swapping out any occupant back into the grid) and emits `equipment_changed` so a live pawn (if spawned) recomputes immediately.
    - Clicking a **consumable** cell in combat mode fires the same "Use" flow as before (`item_use_requested` → targeting stages); in exploration mode it's inert (no combat to use it in).

---

## Tooling

### `tools/item-editor/`
- ES module browser tool (Chrome/Edge only) at `/item-editor/index.html`.
- CRUD for `ItemResource` `.tres` files in `data/models/world/items/`.
- Shares `tools/shared/fs-store.js` (same project-root handle as all tools).
- Tab UI switches between Equipment, Consumable, Crafting, and Quest.
- Fields: `min_level`, `set_id`, `buy_price`, `sell_price`, `region`, max stack.
- Loads nested folders (`equipment/`, `materials/`, `consumables/`, `quest/`).
- Dynamic stat-modifier rows (add/remove key→value pairs).
- Granted-spell path field for equipment.
- Equip slot dropdown has 7 options (Weapon/Helmet/Chestplate/L. Bracelet/R. Bracelet/Pants/Boots).

### `tools/character-editor/` additions
- **Inventory toggle** button in header opens the "🎒 Party Inventory" sidebar panel.
- Equipment section: per-hero dropdowns for each of the 7 equip slots, sourced from loaded `ItemResource` `.tres` files.
- Party bag section: editable qty for bag items of any type; Fils field; picker walks nested `.tres` folders.
- "💾 Save" writes `data/models/world/items/player_inventory.json` (including `fils`).
- This tool remains a valid alternative way to force-set a hero's equipment (e.g. for
  testing/authoring), independent of the in-game panel — both write the same JSON schema.

### `tools/admin/index.html`
- Added "🗡️ Items Editor" tile linking to `/item-editor/index.html`.

---

## Test files

| File | What it tests |
|---|---|
| `test_item_resource.gd` | Loads starter `.tres` items; verifies fields and enum values. |
| `test_inventory_service.gd` | Load from JSON, equip stat modifiers, party bag consume, save/reload, bag cap. |
| `test_economy.gd` | Fils, buy/sell, quest rejection, craft consume, NPC cap, min_level equip, 7-piece set bonus. |

Both are headless and can be run with:
```bash
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --script test_item_resource.gd
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --script test_inventory_service.gd
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --script test_economy.gd
```

---

## Test items

| File | Type | Effect |
|---|---|---|
| `iron_sword.tres` | EQUIPMENT / WEAPON | +8 attack_power, grants Shield Wall spell |
| `leather_armor.tres` | EQUIPMENT / CHESTPLATE | +20 max_health |
| `health_potion.tres` | CONSUMABLE (HEAL) | Heals 40 HP, 4 AP cost, max stack 5 |

Default inventory (in `player_inventory.json`): knight has iron sword + leather armor equipped; party bag has health potions; purse starts at 80 Fils.

---

## Known gaps / not yet implemented

- **AI item use** — `TacticsOpponentService` does not use consumables. Item use is player-only for now.
- **No slot-icon art** — the equipment silhouette uses plain text-label placeholders for empty slots (Helmet/Chestplate/etc.); no humanoid-silhouette or slot-icon art has been sourced yet.
- **Equip during combat is now supported** but changes only propagate to a live pawn if one is currently spawned matching that hero — if the hero isn't in the current fight (or in exploration mode), the equip is saved and takes effect at their next spawn.
