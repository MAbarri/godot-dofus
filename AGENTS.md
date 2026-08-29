# AGENTS.md — AI Agent Orientation Guide
# Godot Tactical RPG

This file is the entry point for any AI coding agent working on this project.
Read it first. Then read `docs/README.md` for the full current-state picture.
If the work is story, maps, NPCs, or player progression, also read
`docs/storyline/`.

---

## Session Log & Doc-Sync Convention

**Whenever the user says "update the docs for AI":**
1. Update this file (`AGENTS.md`) — fix any stale key-file descriptions, gaps, or constraints.
2. Update `docs/README.md` — "What is built" table, gaps list, feature docs index.
3. Add or update the relevant `docs/features/NN-*.md` files for each major feature touched.
4. The goal is that a brand-new session with zero prior context can pick up exactly where the last one left off.

---

## Project in one sentence

A **turn-based tactical RPG** built on Godot 4.7 (mobile renderer), with a
procedural tile-based arena, an AP/MP resource system, a full spell system,
an inventory system (equipment, consumables, crafting materials, quest items), Fils currency, crafting/trading NPCs, exploration/combat modes, a
browser-based admin toolset for authoring maps, spells, characters, and items,
and a fantasy-themed adaptive HUD.

---

## Stack

| Layer | Technology |
|---|---|
| Engine | Godot 4.7.1 (`config/features=["4.7","Mobile"]`, `renderer/rendering_method="mobile"`) |
| Language | GDScript (strict typing preferred, `@export` on all resource fields) |
| Maps | JSON files at `res://data/models/world/exploration/maps/{x}_{y}.json` |
| Browser tools | Plain HTML/CSS/JS (ES modules, no framework), served via `serve` from `tools/` |
| UI theme | Kenney Fantasy UI Borders (CC0) — `assets/textures/ui/kenney_fantasy_borders/` |

---

## Hard constraints — never violate these

- **`TILE_SIZE = 1.0`** — every map tile is exactly 1 metre. Baked into
  `tile_raycasting.tscn` raycast offsets. Do not change.
- **`HEIGHT_STEP = 0.5`** — each height level adds 0.5m. Integer terrain
  values in JSON, `-1` = gap, `0` = ground, `≥1` = stepped up.
- **`ATTACK_AP_COST = 7` is a legacy constant** — actual spell costs are now
  per-`SpellResource.ap_cost`. Do not use the constant for new spells.
- **Never `queue_free()` a dead pawn** — dead pawns are hidden
  (`visible=false`, collision off, `set_physics_process(false)`). Use-after-
  free risk if freed. See `pawn_serv.gd::_handle_death()`.
- **Test maps `0_0.json`, `1_0.json`, `1_1.json`** contain live user data.
  Never overwrite. Use coordinates like `77_77` for throwaway tests, always
  clean up after.
- **`cast_spell_on_pawn()` one-shot guard** — `TacticsPawnCombatService::
  cast_spell_on_pawn()` uses `pawn.res.has_applied_spell_effect: bool` to
  ensure the spell effect and AP spend fire **exactly once** per cast (not once
  per frame during the animation window). If refactoring this function, keep
  the guard. Removing it causes damage/heal/shield and full AP drain to apply
  every frame (~45× per cast). See `pawn/service/combat.gd` +
  `pawn_res.gd::has_applied_spell_effect`.
- **`InventoryService.use_consumable()` uses the same one-shot guard** —
  `TacticsPawnResource.has_applied_spell_effect` is reused for consumable use
  in `inventory_serv.gd`. The same guard must be respected; do not call
  `use_consumable()` without checking it first.

---

## Architecture conventions

### Resource + Service pattern (used everywhere)
```
SomeResource  (extends Resource, @export fields, static vars for cross-script state)
SomeService   (extends RefCounted, pure logic, injected Resource in _init)
SomeNode      (extends Node3D/Control, holds a Service, calls it in _process)
```
Key resources: `TacticsCameraResource`, `TacticsParticipantResource`,
`TacticsPawnResource`, `TacticsControlsResource`, `StatsResource`,
`SpellResource`.

### Combat stage machine
`TacticsParticipantResource.stage` is the single integer driving the entire
combat turn loop, dispatched every frame in `turn.gd::handle_player_turn()`:

| Stage | Constant | Meaning |
|---|---|---|
| 0 | `STAGE_SELECT_PAWN` | Waiting for player to click a pawn |
| 1 | `STAGE_SHOW_ACTIONS` | Pawn selected — show hotbar + highlight reachable tiles |
| 2 | `STAGE_SHOW_MOVEMENTS` | **Dead/unreachable** — merged into stage 1 |
| 3 | `STAGE_SELECT_LOCATION` | Waiting for player to click a move tile |
| 4 | `STAGE_MOVE_PAWN` | Pawn is walking |
| 5 | `STAGE_DISPLAY_TARGETS` | Spell selected — mark targetable tiles |
| 6 | `STAGE_SELECT_ATTACK_TARGET` | Waiting for player to click a target |
| 7 | `STAGE_ATTACK` | Spell animation resolving |

Player's turn **never ends automatically** — only `end_pawn_turn()` (End Turn
button) or `skip_turn()` trigger it. The "Debug: Skip All" button was removed
from the HUD in the session that restructured the bottom bar; `_player_wants_to_skip_turn()` still exists as a method but has no UI trigger.

### Team / faction detection
There is no team-ID field. Allegiance is determined by node parentage:
- `pawn.get_parent()` is either `TacticsPlayer` or `TacticsOpponent`.
- Ally = same parent; Enemy = different parent; Self = same pawn reference.

### Spell system
Spells are `SpellResource` `.tres` files in `data/models/world/spells/`.
Each class has spells assigned via `StatsResource.spells: Array[SpellResource]`
(up to 6 per character, shown in hotbar order).
`SpellResource.effect_type` is mutually exclusive: `DAMAGE / HEAL / SHIELD`.
`SpellResource.target_type`: `ENEMIES_ONLY / SELF_ONLY / SELF_AND_TEAM / EVERYONE`.
Cast tracking per-turn lives in `TacticsPawnResource.spell_casts: Dictionary`.
Spell icons: PNG files in `assets/textures/ui/icons/spells/` — **no `.gdignore`
in that folder** (was mistakenly present, now removed). Godot imports them
normally. Reference them via `res://` path in `SpellResource.icon`.

### AP / MP system
- `mp_current` — remaining movement tiles this turn (1 MP = 1 tile stepped).
- `ap_current` — remaining action points (cast costs `SpellResource.ap_cost`).
- `turn_ended: bool` — set by End Turn; `can_act()` is `not turn_ended and is_alive()`.
- Pools reset in `reset_turn(stats)` at the start of each round.

### Shield mechanic
`TacticsPawnResource.shield_current` absorbs incoming damage before health.
Use `stats.apply_damage(amount, pawn_res)`, not `apply_to_curr_health(-amount)`.
Shield stacks additively and persists across turns until spent by damage
(`reset_turn()` must not clear it).

### Pathfinding / tile marking
- `process_surrounding_tiles(root, distance, allies=[])` — BFS flood-fill.
  `pf_distance` = true graph-hop distance (obstacle and height aware).
- `mark_reachable_tiles(arena, root, distance)` — origin tile excluded
  intentionally (pf_distance=0 fails `_has_dist` check).
- `get_pathfinding_tilestack(to)` — stops BEFORE the origin tile
  (`while to and to.pf_root`), so origin is never in the returned stack.
- `mark_spell_targets(arena, caster_tile, spell, caster_pawn)` — marks ALL
  in-range tiles for visual display. Faction check happens at click time in
  `selection.gd::_is_valid_spell_target()`.

### HUD bar — always visible, mode-driven content
`TacticsControls` is a **single persistent instance** parented at the `Main`
level, never recreated between mode changes. The `HUDBar` is **always visible**.
- `controls.gd::set_hud_mode(is_exploration: bool)` — called by `main.gd` at
  every mode transition; switches labels/content between combat and exploration
  placeholder state.
- `ui.gd::set_actions_menu_visibility()` is a **no-op** — bar visibility is
  never toggled; only content/enabled-state changes.
- Portrait vs landscape: `_update_hud_height()` is triggered by
  `get_tree().root.size_changed` and `NOTIFICATION_WM_SIZE_CHANGED`. It reads
  `DisplayServer.window_get_size()` (not `get_viewport().get_visible_rect()`
  which returns the virtual canvas size). Guard with `is_node_ready()`.
- Spell grid: always 16 slots — 8×2 landscape, 4×4 portrait (same total).

### Audio — static singletons, no autoloads
There are **no autoloads** in `project.godot`. Audio uses node-based
singletons instead:
- `SfxPlayer.instance` (static) — call `SfxPlayer.play_ui_click()` /
  `play_footstep()` from anywhere. Every `BaseButton` is auto-hooked to a
  click sound via `node_added`; don't add manual click sounds to buttons.
- Music buses are soft-resolved ("Music"/"SFX" if they exist, else Master).
- `ExplorationMusic.start()/stop()` is wired by `main.gd` on exploration
  enter/leave — the prelude cutscene uses its own music player.

### NPC dialogue → combat trigger
Clicking an NPC in exploration opens the dialogue via
`controls.gd::open_npc_dialogue(data)`. Last page with `services: ["craft","trade"]`
shows Craft / Trade / Leave instead of Continue. Leave (and combat-trigger NPCs)
still emit `npc_dialogue_finished(data)` → `exploration_level.gd` checks
`starts_combat` + non-empty `combat_roster` (mob ids) and emits
`mob_encountered(roster)` → combat loads on the same map.
NPC schema lives in map JSON `npcs[]` (see `map_layouts.gd` header).
Dialogue pages support `"Speaker :: text"` per-page speaker overrides.

### Progression (XP/levels/loot)
- `ProgressService` (injected, lives at `main.progress_service`) persists
  hero levels/xp to `player_progress.json`. `add_xp()` saves to disk on
  every call. XP curve: `20 × (level+1)^1.5`, cap level 99.
- Enemy `StatsResource.xp_reward` pools into shared XP granted to **every**
  hero on victory; `roll_loot()` does independent percent rolls per entry of
  `loot_items`/`loot_chances`, results go into the party bag via
  `InventoryService.add_item()`.
- Aggregation happens in `combat_level.gd::collect_battle_results()`,
  displayed by `battle_results_panel.gd`.

### Browser tools — shared project-root handle
All browser tools (Map / 3D Map / Spell / Character / Item editors) share a
single `FileSystemDirectoryHandle` stored in IndexedDB via
`tools/shared/fs-store.js`.
- First use: user clicks "Load …" → `showDirectoryPicker()` → pick the **repo
  root** folder (the one containing `data/`, `tools/`, `assets/`, `project.godot`).
- Subsequent uses: `getOrPickReadyDir(subPath)` silently reuses the stored
  handle (at most a lightweight browser permission re-confirmation click).
- If wrong folder picked: `getOrPickReadyDir` catches the failed `getSubDir`
  call, clears the bad handle from IndexedDB, and throws a descriptive error.
- Icon/sprite previews: `resPathToBlobUrl(resPath)` in `fs-store.js` converts
  any `res://` path to a blob URL by walking the stored handle — used on load
  in both the spell editor and character editor.

---

## Key file locations

```
data/
  main.gd                                      — root scene script (loads maps, routes outcomes,
                                                  calls set_hud_mode() on transitions)
  models/
    world/
      spells/
        spell_res.gd                           — SpellResource class (TargetType/EffectType enums)
        *.tres                                 — spell files (3+ per class × 7 classes)
      stats/
        stats_res.gd                           — StatsResource (mp_max, ap_max, spells array,
                                                  xp_reward, loot_items/loot_chances + roll_loot())
        hero/*.tres  mob/*.tres                — per-class stats (level-1 kits; maps scale enemies)
        player_roster.json                     — editable player team manifest (read by main.gd)
        player_progress.json                   — persisted hero levels/xp — LIVE DATA, don't reset
        service/progress_serv.gd               — ProgressService: load/save progress, xp_to_next()
                                                  curve (20 × (level+1)^1.5), add_xp() saves on every call
        service/mob_level.gd                   — MobLevel: roll map level_min/max, duplicate+scale
                                                  enemy StatsResource (HP, strategy points, spells, XP)
      save/
        game_save_serv.gd                      — GameSaveService: user://game_save.json playthrough
                                                  (map, spawn cell, progress, inventory, hotbar)
      story/
        intro_ship.json                        — prelude beat sheet ({beats: [{speaker,text,image}]})
      exploration/maps/{x}_{y}.json            — map terrain+mobs+npcs+spawns+decorations+ramps+
                                                  walkways+gaps+blocked_edges+lights+level_min/max
                                                  (authoritative schema: map_layouts.gd header)
      items/
        item_res.gd                            — ItemResource class (ItemType EQUIPMENT/CONSUMABLE/CRAFTING/QUEST)
        party_inventory_res.gd                 — PartyInventoryResource (party_bag, equipment, fils)
        player_inventory.json                  — persisted party bag + per-hero equipped items + fils
        recipes.json / sets.json / region_loot.json
        service/inventory_serv.gd              — InventoryService: load/save JSON, equip/unequip,
                                                  min_level gate, 7-piece set bonus, Fils, bag cap 80,
                                                  apply_equipment_to_stats(), use_consumable() ONE-SHOT GUARD
        service/recipe_serv.gd                 — RecipeService: recipes.json craft consume/pay
        service/economy_serv.gd                — EconomyService: buy/sell, vendor stock by NPC cap
        service/region_loot.gd                 — RegionLoot: map-theme mat drops + Fils per kill
      combat/participant/
        particpt_res.gd                        — stage constants, curr_pawn, selected_spell,
                                                  selected_item (ItemResource|null) — set mutually exclusively
        pawn/pawn_res.gd                       — mp_current, ap_current, turn_ended,
                                                  shield_current, has_applied_spell_effect
        pawn/service/combat.gd                 — cast_spell_on_pawn() — ONE-SHOT GUARD HERE
        service/turn.gd                        — handle_player_turn() stage dispatcher
        service/combat.gd                      — attack_pawn() orchestrator (handles both spell & item paths)
        player_service/plyr_serv.gd            — show_available_pawn_actions(), display_attackable_targets()
                                                  (duck-types over SpellResource|ItemResource for targeting)
        opponent_service/oppnt_serv.gd         — AI spell selection (attack-first heuristic)
    view/
      camera/tactics/
        t_cam_res.gd                           — is_dragging, drag_delta, accept_pressed();
                                                  also: base_fov, LANDSCAPE_ZOOM_FACTOR (0.5),
                                                  is_portrait (static) — orientation zoom state
        service/zoom.gd                        — zoom_camera(), apply_zoom_smoothing(),
                                                  zoom_out_for_targeting(), restore_baseline_zoom(),
                                                  reset_cam_zoom() (legacy, orientation-unaware)
        service/t_cam_serv.gd                  — setup() connects size_changed → _apply_orientation_zoom();
                                                  _apply_orientation_zoom() sets FOV per orientation
        service/panning.gd                     — drag_pan() (click-and-drag camera)
      control/tactics/
        t_ctrl_res.gd                          — actions dict (EndTurn/Cancel only now),
                                                   called_update_stats_preview signal
        service/selection.gd                   — player_wants_to_cast(), player_wants_to_use_item(),
                                                  _is_valid_spell_target() (duck-types Resource action)
        service/ui.gd                          — set_actions_menu_visibility() → NO-OP (bar always visible)
      ui/
        theme.tres                             — global Theme resource (fantasy border buttons/panels)
  modules/
    tactics/
      level/
        arena/
          tactics_arena.gd                     — mark_spell_targets(), get_best_spell_target()
          tile/tactics_tile.gd                 — reachable, attackable, pf_distance, pf_root
          procedural_arena.gd                  — generates tiles+floor meshes+decorations at runtime;
                                                  _place_decorations_for_cell() — nature_kit props get
                                                  ±15° rotation jitter + ±15% scale (seeded RNG per
                                                  map_coords+cell), then _apply_outline() on every instance;
                                                  _attach_floor_meshes() — structural color box PLUS
                                                  _make_textured_floor_overlay() (floor.glb/floor-detail.glb,
                                                  y=-0.002 to avoid z-fight); _apply_outline() + 
                                                  _get_outline_material() — cached ShaderMaterial pointing
                                                  to outline.gdshader, applied recursively to all GLB surfaces;
                                                  FLOOR_COLORS, FLOOR_THICKNESS, FLOOR_BASELINE constants
        pawn/pawn.gd                           — can_cast_spell(), cast_spell_on_pawn(), can_act()
        participants/player/tactics_player.gd
        participants/opponent/tactics_opponent.gd
    controls/
      controls.gd                              — HUD logic: set_hud_mode(), _update_hud_height(),
                                                  16-slot spell grid, portrait/landscape scaling
      controls.tscn                            — HUDBar (CharacterInfo 1/4 | SpellTable 2/4 | Actions 1/4)
                                                   + CraftPanel + TradePanel overlays
    ui/
      compass/compass.gd                       — N/S/E/W compass (exploration only)
      stats_panel/stats_panel.gd               — CharacterInfo section script (inside HUDBar)
assets/
  scene/main.tscn                              — root scene (UI, Camera, TacticsControls, World,
                                                  WorldEnvironment, BackgroundQuad MeshInstance3D)
  maps/exploration/{x}_{y}.tscn               — exploration level scenes
  maps/exploration/arena/procedural_arena.tscn — DirectionalLight3D "s" (shadow_enabled=true,
                                                  orthogonal mode, max_distance=30, blur=0.5)
  maps/level/arena/test_arena.tscn             — DirectionalLight3D "s" (same shadow settings)
  models/kenney_mini_arena/  kenney_nature_kit/ — decoration 3D assets
  textures/ui/icons/spells/                    — spell icon PNGs (no .gdignore — Godot imports normally)
  textures/ui/kenney_fantasy_borders/          — fantasy border PNGs + StyleBoxTexture .tres files
  textures/ui/backgrounds/maps-background.png  — parchment fantasy map image used as 3D background quad
  backgrounds/prelude-{1..4}.jpeg              — prelude cutscene backgrounds
  soundtracks/                                 — music (capital-{1,2,3}.mp3 playlist, road-to-capital.mp3 prelude)
  sfx/ui/click{1..5}.ogg, sfx/footsteps/*.ogg  — SFX sets (see docs/features/13-audio-system.md)
data/
  modules/
    audio/
      exploration_music.gd                     — ExplorationMusic: 3-track crossfade playlist,
                                                  start()/stop() wired by main.gd on exploration enter/leave
      sfx_player.gd                            — SfxPlayer STATIC SINGLETON (SfxPlayer.instance):
                                                  8-player round-robin pool, auto-hooks every BaseButton
                                                  pressed → click sound (meta "sfx_click_hooked" guard)
    world/day_night_cycle.gd                   — DayNightCycle node: sun/moon rotation, sky/fog/ambient
                                                  gradients, "night_tile_light" group lanterns, water
                                                  night_amount; pauses while LightingTuner is open;
                                                  skip_forward(0.125) = Skip Time button
    ui/story/prelude_panel.gd (+prelude.tscn)  — intro cutscene player (beats JSON, typewriter 38cps,
                                                  loading screen min 0.7s, Continue/Skip, own music player);
                                                  emits finished → main.gd loads exploration 0_0
data/
  shaders/outline.gdshader                     — inverted-hull outline shader (backface expansion, unshaded
                                                  black, outline_width=0.03); applied as next_pass on all
                                                  decoration + floor overlay MeshInstance3D surfaces via
                                                  _apply_outline() in procedural_arena.gd
tools/
  serve.json                                   — serve routing config (/ → /admin/)
  shared/fs-store.js                           — IndexedDB project-root handle (shared by all tools)
  admin/index.html                             — hub page (Maps / 3D Maps / Spells / Characters / Items editors)
  map-editor/                                  — terrain/mob/decoration browser editor; also hosts shared
                                                  helpers imported by map-editor-3d: decoration_packs.js,
                                                  rotate-map.js, npc-look-picker.js (+npc_sprites.json),
                                                  light-presets.js
  map-editor-3d/                               — Three.js interactive 3D editor (docs/features/16-*.md)
  spell-editor/                                — spell CRUD editor (auto-loads via fs-store)
  character-editor/                            — character/stats CRUD, spell assignment, player roster,
                                                  inventory equipment + party bag + fils
  item-editor/                                 — ItemResource CRUD (4 types, min_level, set_id, prices, region)
```

---

## Testing convention

Headless Godot scripts (no display required):
```bash
# Run a test script
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --script test_foo.gd

# Refresh global class cache / trigger asset import after adding new files
timeout 30 /Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot --headless --path . --editor --quit
```
Test scripts extend `SceneTree`, use `_process()` as a frame-counter, `quit(0/1)`
to signal pass/fail. Always clean up disposable test map files (use coords like
`77_77`) after each test run.

**Godot binary location (this machine):** `/Users/abarri/Downloads/Godot.app/Contents/MacOS/Godot`

---

## What does NOT exist yet (known gaps)

- **Touch input** — no `InputEventScreenTouch/Drag` handling. Camera pan/zoom
  are keyboard/mouse/gamepad only for now.
- **Line-of-sight** — `SpellResource.requires_line_of_sight` field exists but
  the check always passes (stubbed). No occlusion system implemented.
- **Companion recruitment** — party roster is Rhovan-only until companions
 are added to `player_roster.json`.
- **Party/save system** — playthrough save (`user://game_save.json`) stores map,
 spawn, `world_time`, mob encounter defeat/respawn state, progress, inventory,
 hotbar. Recruited-companion world flags beyond the roster are still missing.
- **Surrender button logic** — button exists in the HUD (Actions section) and
  is wired to `_player_wants_to_surrender()` stub. No logic implemented.
- **Exploration HUD content** — Actions section shows "Btn1/Btn2/Btn3" placeholders
  in exploration mode. CharacterInfo and SpellTable are empty. Content TBD.
- **Shield/AP/MP bars** — currently text labels only. No ProgressBar widgets for
  shield or AP/MP (only HP has a bar). Deferred from UI reskin pass.
- **AI item use** — opponent AI does not use consumables; item use is player-only.
- **No slot-icon art** — the Inventory panel's equipment silhouette uses text-label
  placeholders for empty slots; no humanoid-silhouette/slot-icon art sourced yet.
- **Story Act-1 palace beat** — implemented: war-band fight on `2_0`, round-4
  Reversi cutscene + mass flip, fair loss, wake on `-2_0` at grave-border,
  Rhovan level 45 → 1. See `docs/features/14-story-pipeline.md`.
  **Still missing:** companion recruitment (Lysara/Varek/Brug — sprites exist).
- **SSAO / SSIL / SSR / SDFGI** — **permanently excluded**. These are Forward+ only
  features; this project uses the Forward Mobile renderer and they are silently
  ignored if enabled. Do not attempt to add them.

---

## Full feature documentation

See `docs/README.md` and the numbered files in `docs/features/`.
Story and progression: `docs/storyline/`.
