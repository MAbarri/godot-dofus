# 17 — Equipment Sets, Crafting, and Trading

## What this covers
Four item types, Fils currency, 14 region panoplies with 7-piece set bonuses,
crafting materials and recipes, vendor NPCs (Handyman / Alchemist), and the
Craft / Trade panels opened from dialogue.

---

## Key files

```
data/models/world/items/item_res.gd                 — ItemType EQUIPMENT/CONSUMABLE/CRAFTING/QUEST
data/models/world/items/party_inventory_res.gd      — fils
data/models/world/items/player_inventory.json       — party_bag + equipment + fils
data/models/world/items/recipes.json                — craft recipes (not .tres)
data/models/world/items/sets.json                   — panoply names + full-set bonuses
data/models/world/items/region_loot.json            — map-theme material drops
data/models/world/items/service/inventory_serv.gd   — bag cap 80, min_level, set bonus, Fils
data/models/world/items/service/recipe_serv.gd      — RecipeService
data/models/world/items/service/economy_serv.gd     — buy / sell / vendor stock
data/models/world/items/service/region_loot.gd      — RegionLoot rolls + fils_for_kill()
data/modules/tactics/controls/craft_panel.gd        — Craft overlay
data/modules/tactics/controls/trade_panel.gd        — Trade overlay
data/modules/tactics/controls/dialogue_panel.gd     — Craft / Trade / Leave on last page
tools/item-editor/                                  — four types + prices / set / region
test_economy.gd                                     — headless economy/craft/set tests
```

---

## Item types

`ItemResource.ItemType` is append-only: `EQUIPMENT`, `CONSUMABLE`, **`CRAFTING`**, **`QUEST`**.
Do not reorder existing values.

New fields on every item:

| Field | Role |
|---|---|
| `min_level` | Equip gate (equipment). Ignored for other types. |
| `set_id` | Panoply id (`""` = none). |
| `buy_price` | Fils; `0` = not sold by vendors. |
| `sell_price` | Fils; quest items stay `0`. |
| `region` | `skeleton \| thief \| animal \| rock \| fish \| tree \| craftsman \| starter` |

Quest items appear in the bag Quest filter only. They are not equipped, used, sold, or crafted.

---

## Fils and bag

- `PartyInventoryResource.fils` persists in `player_inventory.json` and in playthrough save (`inventory` dict from `InventoryService.to_dict()`).
- New game starts with **80 Fils** (`InventoryService.NEW_GAME_FILS`) plus starter iron sword / leather armor / potions.
- `MAX_BAG_STACKS` is **80**.
- `equip()` fails when `ProgressService.get_level(hero_id) < item.min_level`. The inventory UI shows `Need lv N`.

---

## Set bonuses

Each panoply is 7 slots (weapon, helmet, chest, both bracelets, pants, boots).
After applying piece modifiers, `apply_equipment_to_stats()` applies the set bonus from `sets.json` **only** when all 7 equipped items share the same non-empty `set_id`. Six matching pieces do nothing extra.

| Region (maps) | Element | Good set (min lv) | Rare set (min lv) |
|---|---|---|---|
| Skeletons `-2_0/1/2` | Physical | Bone Watch (1) | Unfinished Crown (8) |
| Thieves `-1_1/2`, `0_1/2` | Air | Cutpurse (10) | Imperial Tithe (18) |
| Animals `1_2`, `2_2` | Physical | Farmyard (15) | Stampede (22) |
| Rocks `-2_-2/-1`, `-1_-2/-1` | Earth | Pebblehide (20) | Bedrock (32) |
| Fish `0_-2/-1` | Water | Tidewell (22) | Codfather (32) |
| Trees `1_-2/-1` | Earth | Sapwood (32) | Old Growth (42) |
| Craftsmen `2_-2/-1` | Fire | Workshop (40) | Union Charter (48) |

Good sets are craftable/sold at the region's lower band. Rare sets are stronger, higher `min_level`, `buy_price = 0`.

---

## Crafting

`RecipeService` loads `recipes.json`. A recipe is craftable iff:

1. `recipe.craft_level <= npc.craft_level_max`
2. The bag has every ingredient qty
3. Fils cost is payable
4. The result fits in the bag

Craft consumes mats, spends Fils, and `add_item(result)`.

---

## Trading

`EconomyService.buy` / `sell`:

- Quest items are never bought or sold.
- Vendor stock = items with `buy_price > 0`, type matching NPC `craft_kind` (`equipment` vs `consumable`+`crafting`), and `min_level <= craft_level_max`.

---

## Region loot

On victory, `combat_level.gd::collect_battle_results()`:

- Adds `RegionLoot.fils_for_kill(level)` per enemy kill (`3 + max(1, level)`).
- Rolls the map's region material table **once per victory** (not per kill) into the party bag.

---

## Vendor NPCs

JSON fields on `npcs[]` (see `map_layouts.gd` header):

```
"services": ["craft","trade"],
"craft_kind": "equipment",
"craft_level_max": 10
```

| Map | NPC | Kind | Cap |
|---|---|---|---|
| `0_0` | Handyman Oren | equipment | 10 |
| `0_0` | Alchemist Pell | consumable | 10 |
| `0_1` | Handyman Brann | equipment | 20 |
| `2_-1` | Handyman Voss | equipment | 50 |

Last dialogue page with non-empty `services` shows **Craft / Trade / Leave** instead of Continue. Leave still grants `reward_item` if set.

---

## UI

- **CraftPanel** — recipes filtered by NPC cap; locked rows show “Need a better crafter (lv X)”.
- **TradePanel** — vendor stock left, sellable bag right, Fils in the header.
- **Inventory** — Fils, set progress `Name N/7`, bag filters All / Gear / Use / Mats / Quest.

Both overlays are wired in `controls.tscn` (`%CraftPanel`, `%TradePanel`).

---

## Tooling

`tools/item-editor/` authors the four types plus `min_level`, `set_id`, prices, and `region`.
`tools/character-editor/` inventory save round-trips `fils` and walks nested item folders.

Catalog generation: `tools/generate_item_catalog.py` (writes `.tres` + 128px icons under `assets/textures/ui/icons/items/`).

---

## Tests

```bash
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --script test_economy.gd
```
