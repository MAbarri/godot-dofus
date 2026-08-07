# Feature 10 — Inventory System

## Overview

A persistent party inventory supporting two item types:
- **Equipment** — passive gear worn in slots (Weapon / Armor / Accessory). Grants flat stat modifiers and optionally a bonus spell to the hero while equipped.
- **Consumables** — stackable items used in combat at an AP cost. Apply Damage / Heal / Shield effects using the same dispatch path as spells.

Inventory persists across combat encounters via `data/models/world/items/player_inventory.json`.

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
enum ItemType   { EQUIPMENT, CONSUMABLE }
enum EquipSlot  { WEAPON, ARMOR, ACCESSORY }
enum EffectType { DAMAGE, HEAL, SHIELD }

# Common
@export var item_name: String
@export var icon: String           # res:// png
@export var description: String
@export var item_type: ItemType

# Equipment-only
@export var equip_slot: EquipSlot
@export var stat_modifiers: Dictionary  # { "attack_power": 5, "max_health": 20 }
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

## Stats integration

`InventoryService.apply_equipment_to_stats(hero_id, stats)` is called by `Stats.apply_equipment()` (new method), which is called from `Expertise._ready()` immediately after `Stats.import_stats()`.

- Applies `stat_modifiers` as flat additions to the matching `Stats` fields.
- Appends `granted_spell` to `stats.spells` (deduped — won't add if already present as a base spell).
- `hero_id` = `stats.expertise.to_lower()` (e.g. `"knight"`), matching the key used in `player_inventory.json`.

`Stats.import_stats()` was also changed to `.duplicate()` the spells array so that appended granted spells do not mutate the shared `StatsResource`.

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
- **Inventory popup**: `InventoryPanel` node added to `controls.tscn`. Toggle via new "Inventory" button in the Actions section. Displays:
  - Equipment section: all equipped items per hero with slot labels, stat modifier summary, and granted-spell badge.
  - Party bag section: consumables with qty, and "Use (N AP)" buttons in combat mode. Clicking "Use" triggers the standard targeting flow.

---

## Tooling

### `tools/item-editor/`
- ES module browser tool (Chrome/Edge only) at `/item-editor/index.html`.
- CRUD for `ItemResource` `.tres` files in `data/models/world/items/`.
- Shares `tools/shared/fs-store.js` (same project-root handle as all tools).
- Tab UI switches between Equipment and Consumable field sets.
- Dynamic stat-modifier rows (add/remove key→value pairs).
- Granted-spell path field for equipment.

### `tools/character-editor/` additions
- **Inventory toggle** button in header opens the "🎒 Party Inventory" sidebar panel.
- Equipment section: per-hero dropdowns for each equip slot, sourced from loaded `ItemResource` `.tres` files.
- Party bag section: editable qty for each consumable in the bag; "add consumable" picker.
- "💾 Save" writes `data/models/world/items/player_inventory.json` directly.

### `tools/admin/index.html`
- Added "🗡️ Items Editor" tile linking to `/item-editor/index.html`.

---

## Test files

| File | What it tests |
|---|---|
| `test_item_resource.gd` | Loads all three test `.tres` items; verifies fields and enum values. |
| `test_inventory_service.gd` | Load from JSON, equip stat modifiers (+8 attack / +20 health), granted spell dedup, party bag consume, save/reload round-trip. |

Both are headless and can be run with:
```bash
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --script test_item_resource.gd
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --script test_inventory_service.gd
```

---

## Test items

| File | Type | Effect |
|---|---|---|
| `iron_sword.tres` | EQUIPMENT / WEAPON | +8 attack_power, grants Shield Wall spell |
| `leather_armor.tres` | EQUIPMENT / ARMOR | +20 max_health |
| `health_potion.tres` | CONSUMABLE (HEAL) | Heals 40 HP, 4 AP cost, max stack 5 |

Default inventory (in `player_inventory.json`): knight has iron sword + leather armor equipped; party bag has 3 health potions.

---

## Known gaps / not yet implemented

- **AI item use** — `TacticsOpponentService` does not use consumables. Item use is player-only for now.
- **Equipment UI in combat** — equipping/unequipping during combat is not supported (exploration mode only in the Inventory popup).
- **Loot/drops** — no system for mobs to drop items on defeat yet.
- **Crafting** — deferred to a future feature.
