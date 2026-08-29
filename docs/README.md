# Godot Tactical RPG — Documentation

This is the master documentation index. Read `AGENTS.md` at the repo root
first for the quick-start orientation guide.

Story, party, and progression live in [storyline/](storyline/README.md)
(separate from the technical feature docs below).

---

## Current system state (as of last documentation pass)

### What is built and working

| System | Status | Key files |
|---|---|---|
| Procedural tile arena | ✅ | `ProceduralTacticsArena`, maps JSON |
| Exploration mode (free-roam) | ✅ | `exploration_level.gd` |
| Combat mode (turn-based) | ✅ | `combat_level.gd`, `turn.gd` |
| Map/mob/decoration JSON pipeline | ✅ | `data/models/world/exploration/maps/` |
| Decoration packs (2 Kenney kits) | ✅ | `assets/models/kenney_mini_arena/`, `kenney_nature_kit/` |
| AP/MP resource system | ✅ | `pawn_res.gd`, `stats_res.gd` |
| Spell system (up to 6 spells/class × 7 classes) | ✅ | `data/models/world/spells/` |
| Shield mechanic | ✅ | `TacticsPawnResource.shield_current` |
| 16-slot adaptive spell grid (8×2 landscape / 4×4 portrait) | ✅ | `controls.gd`, `controls.tscn` |
| AI spell selection (attack-first) | ✅ | `oppnt_serv.gd` |
| Always-visible 3-section HUD bar | ✅ | `controls.gd`, `controls.tscn` |
| Portrait/landscape adaptive HUD scaling | ✅ | `controls.gd::_update_hud_height()` |
| Fantasy UI theme (Kenney borders) | ✅ | `data/models/view/ui/theme.tres` |
| Compass widget (N/S/E/W) | ✅ | `compass.gd`, `main.tscn` |
| Click-and-drag camera pan | ✅ | `panning.gd`, `t_cam_res.gd` |
| Orientation-aware camera zoom (landscape = 50% more zoomed in) | ✅ | `t_cam_res.gd`, `t_cam_serv.gd` |
| Spell-targeting zoom-out (camera pulls back when a spell is selected) | ✅ | `zoom.gd`, `selection.gd`, `combat.gd` |
| Mobile portrait/landscape support | ✅ | `project.godot`, `main.gd` |
| Browser admin hub | ✅ | `tools/admin/index.html` |
| Browser map editor | ✅ | `tools/map-editor/` |
| Browser spell editor | ✅ | `tools/spell-editor/` |
| Browser character editor | ✅ | `tools/character-editor/` |
| Shared browser fs-store (one folder pick, all tools) | ✅ | `tools/shared/fs-store.js` |
| Player roster manifest (`player_roster.json`) | ✅ | `data/models/world/stats/player_roster.json` |
| Inventory system (equip + consumables + materials + quest, Fils, bag 80) | ✅ | `data/models/world/items/`, `docs/features/11-inventory-system.md` |
| Crafting / trading (recipes, vendors, set bonuses) | ✅ | `docs/features/17-crafting-trading.md` |
| Browser item editor | ✅ | `tools/item-editor/` |
| Parchment map background (3D quad behind arena) | ✅ | `assets/scene/main.tscn` (`BackgroundQuad` + `WorldEnvironment`) |
| Directional shadows (mobile-tuned, both arena scenes) | ✅ | `procedural_arena.tscn`, `test_arena.tscn` |
| Glow + color adjustment + subtle fog | ✅ | `assets/scene/main.tscn` (`Environment_bg`) |
| Nature_kit prop rotation/scale randomization (seeded) | ✅ | `procedural_arena.gd::_place_decorations_for_cell()` |
| Textured floor overlay (floor.glb/floor-detail.glb) | ✅ | `procedural_arena.gd::_make_textured_floor_overlay()` |
| Inverted-hull outline shader on all decorations | ✅ | `data/shaders/outline.gdshader`, `procedural_arena.gd::_apply_outline()` |
| Story start flow (New Game prelude → palace Reversi → graveyard wake) | ✅ | `main.gd`, `prelude_panel.gd`, `intro_ship.json` / `palace_reversi.json` / `graveyard_wake.json` — `docs/features/14-story-pipeline.md` |
| Playthrough save (`user://game_save.json`) Continue / New Game | ✅ | `GameSaveService`, `main.gd` |
| NPC dialogue with per-page speakers + portraits, dialogue-triggered combat (`starts_combat`/`combat_roster`) | ✅ | `dialogue_panel.gd`, `controls.gd`, `exploration_level.gd` |
| Audio system (3-track music crossfade playlist, SFX singleton, auto-button click sounds) | ✅ | `data/modules/audio/` — `docs/features/13-audio-system.md` |
| Day/night cycle (sun/moon, sky/fog gradients, night lanterns, water dimming) | ✅ | `data/modules/world/day_night_cycle.gd` — `docs/features/12-day-night-cycle.md` |
| Progression: persistent hero XP/levels (`player_progress.json`) + battle XP grants | ✅ | `progress_serv.gd`, `combat_level.gd` — `docs/features/15-progression-xp-loot.md` |
| Loot drops (`loot_items`/`loot_chances` independent rolls into party bag) | ✅ | `stats_res.gd::roll_loot()`, `combat_level.gd::collect_battle_results()` |
| Night lantern lights authored per map (`lights[]` JSON) | ✅ | `map_layouts.gd` schema, `day_night_cycle.gd` |
| 3D map editor (Three.js interactive viewport editor) | ✅ | `tools/map-editor-3d/` — `docs/features/16-map-editor-3d.md` |
| Map enemy level range (`level_min`/`level_max`) | ✅ | `MobLevel`, `map_layouts.gd::get_level_range()`, both map editors — palace `2_0` is 40–50 |

### What does NOT exist yet

- **Touch input** — no `InputEventScreenTouch/Drag`. Camera pan/zoom use mouse/keyboard/gamepad only.
- **Line-of-sight** — `SpellResource.requires_line_of_sight` is stubbed (check always passes).
- **Persistent mob defeat** — mobs respawn every exploration reload. Only hero levels/XP
  persist (`player_progress.json`); no world/party save system.
- **Surrender button logic** — button exists in HUD, wired to a stub. No logic implemented.
- **Exploration HUD content** — Actions section shows "Btn1/Btn2/Btn3" placeholders.
  CharacterInfo and SpellTable are empty during exploration. Content TBD.
- **Shield/AP/MP bars** — text labels only. No ProgressBar for shield or AP/MP (only HP has a bar).
- **Story Act-1 palace beat** — war-band, round-4 Reversi cutscene, fair loss,
  wake on `-2_0` are implemented. Companion recruitment (Lysara / Varek / Brug)
  is still missing. See `docs/features/14-story-pipeline.md`.
- **SSAO / SSIL / SSR / SDFGI** — permanently excluded (Forward+ only; Mobile renderer silently ignores them).

---

## Per-class spell assignments

| Class | Normal Attack | High Damage | Support | MP | AP |
|---|---|---|---|---|---|
| Archer | Shot (7 AP ×2) | Power Shot (14 AP) | Brace — Shield +15 (10 AP) | 6 | 15 |
| Chemist | Throw (7 AP ×2) | Volatile Mix (11 AP) | Tonic — Heal +15 (8 AP) | 5 | 12 |
| Cleric | Strike (7 AP ×2) | Smite (11 AP) | Heal +20 (8 AP) | 5 | 12 |
| Knight | Slash (7 AP ×2) | Cleave (14 AP) | Shield Wall — Shield +25 (10 AP) | 4 | 18 |
| Skeleton | Bone Shot (7 AP ×2) | Power Shot (14 AP) | Brace — Shield +15 (10 AP) | 6 | 15 |
| Skeleton Captain | Slash (7 AP ×2) | Cleave (12 AP) | Shield Wall — Shield +20 (8 AP) | 4 | 14 |
| Skeleton Mage | Dark Bolt (7 AP ×2) | Void Bolt (11 AP) | Life Drain — Heal +15 (8 AP) | 5 | 12 |

Attack AP cost: 7 per cast. All spells at `data/models/world/spells/`.

---

## Map JSON schema (current)

```json
{
  "coords": { "x": 0, "y": 0 },
  "level_min": 1,
  "level_max": 1,
  "rows": 10, "cols": 10,
  "terrain": [[ -1, 0, 1, ... ]],
  "mobs": [
    { "row": 6, "col": 6, "id": "mob_0", "roster": ["skeleton", "skeleton_mage"] }
  ],
  "combat_spawns": {
    "player": [{ "row": 1, "col": 1 }, ...],
    "enemy":  [{ "row": 8, "col": 8 }, ...]
  },
  "decorations": [
    { "row": 3, "col": 4, "model": "wall", "rotation": 0, "layer": "prop", "pack": "mini_arena" },
    { "row": 5, "col": 5, "model": "tree_default", "rotation": 0, "layer": "prop", "pack": "nature_kit" }
  ],
  "ramps": [ { "row": 5, "col": 3, "dir": "east", "from": 0, "to": 2 } ],
  "npcs": [
    { "row": 4, "col": 4, "id": "npc_4_4", "name": "Innkeeper", "info": "...",
      "sprite": "res://...", "dialogue": ["page 1", "Speaker :: page 2"],
      "stationary": false, "starts_combat": false, "combat_roster": [] }
  ],
  "lights": [
    { "row": 2, "col": 7, "elevation": 0.0, "color": "#ff9e4d", "energy": 3.0, "range": 7.0 }
  ]
}
```

Terrain values: `-1` = gap, `0` = ground, `≥1` = height step (0.5m each).
Decoration `layer`: `"floor"` replaces tile surface; `"prop"` stacks on top (unlimited).
Decoration `pack`: `"mini_arena"` (default) or `"nature_kit"`.
Optional arrays also supported: `walkways[]` (walkable gap cells),
`gaps[]` (unwalkable without terrain change), `blocked_edges[]`
(per-edge movement blocks). NPC `starts_combat` + `combat_roster` start a
fight after the dialogue's last page. Lights only turn on at night
(see `12-day-night-cycle.md`).
Optional `level_min` / `level_max` (ints, default 1): wandering mobs and NPC
`combat_roster` enemies each roll a level in that inclusive range when combat
starts. Character-editor `.tres` files stay the level-1 kit; `MobLevel`
scales HP, strategy attributes, unlocked spells, and XP. Palace `2_0` is
40–50. Missing both fields is `1`–`1` (existing maps unchanged).
**Authoritative schema**: header comment of `map_layouts.gd`.
Files live at `res://data/models/world/exploration/maps/{x}_{y}.json`.

---

## Player Roster manifest

`data/models/world/stats/player_roster.json` — editable in the Characters Editor:

```json
{ "heroes": ["archer", "chemist", "cleric"] }
```

Hero IDs match filenames in `data/models/world/stats/hero/` (without `.tres`).
Read at runtime by `main.gd::_default_test_player_roster()` via `FileAccess` + `JSON.parse_string`.
Falls back to the 3-hero default if absent or empty.

---

## SpellResource schema

```
spell_name: String
icon: String              # res:// path to PNG in assets/textures/ui/icons/spells/
ap_cost: int
min_range: int            # 0 = self tile valid
max_range: int
requires_line_of_sight: bool  # stubbed, always passes
target_type: enum         # ENEMIES_ONLY=0, SELF_ONLY=1, SELF_AND_TEAM=2, EVERYONE=3
effect_type: enum         # DAMAGE=0, HEAL=1, SHIELD=2
damage: int               # used if DAMAGE
life_steal_amount: int    # used if DAMAGE; caster recovers this much HP per hit
heal_amount: int          # used if HEAL
shield_amount: int        # used if SHIELD; stacks additively on target
max_casts_per_turn: int   # default 1
```

---

## HUD bar layout

The bottom HUD is a single always-visible `HUDBar` (`PanelContainer`), split 1:2:1:

```
┌────────────────┬───────────────────────────────┬────────────────┐
│ CharacterInfo  │         SpellTable             │    Actions     │
│ Name           │ [S1][S2][S3][S4][S5][S6][S7][S8] │  [ Cancel  ]   │
│ HP ████ 35/35  │ [S9][..][  ][  ][  ][  ][  ][  ] │  [ End Turn]   │
│ AP 15  MP 6    │      (landscape: 8×2)           │  [Surrender]   │
└────────────────┴───────────────────────────────┴────────────────┘
```

Portrait mode: 4×4 grid, bar height = 30% of screen height, fonts/buttons scale.
Landscape mode: 8×2 grid, bar height = 148px fixed.
Empty slots are disabled placeholder buttons.
Mode switching: `main.gd` calls `controls.set_hud_mode(is_exploration)` on every map load.

---

## Feature docs index

| Doc | What it covers |
|---|---|
| [01-map-decorations-and-assets.md](features/01-map-decorations-and-assets.md) | Decoration system, Kenney packs, paint-brush editor UX, pack selector |
| [02-mobile-responsive-layout.md](features/02-mobile-responsive-layout.md) | Portrait/landscape support, canvas_items stretch, KEEP_WIDTH camera, orientation toggle |
| [03-camera-controls.md](features/03-camera-controls.md) | Compass widget, click-and-drag panning, drag threshold / ui_accept suppression, orientation-aware zoom, spell-targeting zoom-out |
| [04-combat-resource-and-spell-system.md](features/04-combat-resource-and-spell-system.md) | AP/MP system, spell system, shield mechanic, AI heuristic, dynamic hotbar, one-shot cast guard bug fix |
| [05-stats-panel-ui.md](features/05-stats-panel-ui.md) | Stats panel history (now merged into HUDBar CharacterInfo section) |
| [06-dev-tooling.md](features/06-dev-tooling.md) | Admin hub, map editor, spell editor, serve.json routing, fs-store shared handle |
| [07-character-editor.md](features/07-character-editor.md) | Character editor, StatsResource form, spell assignment, enemy_types.json auto-sync, player roster JSON |
| [08-ui-reskin.md](features/08-ui-reskin.md) | Kenney Fantasy UI Borders import, 9-slice StyleBoxTexture, global Theme.tres, panel/button reskin |
| [09-hud-restructure.md](features/09-hud-restructure.md) | Always-visible HUDBar, 3-section layout, portrait/landscape adaptive scaling, set_hud_mode() |
| [10-visual-improvements.md](features/10-visual-improvements.md) | Directional shadows, nature_kit prop randomization, glow/color adjustment/fog, textured floor overlay, inverted-hull outline shader |
| [11-inventory-system.md](features/11-inventory-system.md) | Inventory system, ItemResource (4 types), equipment/consumables/materials/quest, Fils, InventoryService, item editor, one-shot use guard |
| [12-day-night-cycle.md](features/12-day-night-cycle.md) | Sun/moon rotation, sky/fog/ambient gradients, night lanterns (`lights[]` JSON), water dimming, Skip Time button |
| [13-audio-system.md](features/13-audio-system.md) | ExplorationMusic playlist crossfade, SfxPlayer static singleton, auto-button click sounds, Music/SFX bus fallback |
| [14-story-pipeline.md](features/14-story-pipeline.md) | New Game → prelude, palace war-band fight, round-4 Reversi cutscene, fair loss to `-2_0` wake |
| [15-progression-xp-loot.md](features/15-progression-xp-loot.md) | ProgressService persistence, XP curve, map enemy level scaling (`MobLevel`), xp_reward pooling, loot rolls, battle results aggregation |
| [16-map-editor-3d.md](features/16-map-editor-3d.md) | Three.js interactive 3D map editor, shared helper modules with tools/map-editor |
| [17-crafting-trading.md](features/17-crafting-trading.md) | Four item types, Fils, 14 panoplies, recipes, vendor NPCs, Craft/Trade panels |

---

## Archive

`docs/features/archive/` contains the original phase planning documents
(Phases 1–3: terrain pipeline, combat unification, mobs/encounters). These
describe design decisions and the *why* behind the initial architecture — still
useful as historical context, though the implementation details may be
partially superseded by later changes.
