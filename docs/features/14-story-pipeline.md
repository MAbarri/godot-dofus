# 14 — Story Pipeline (Act 1, implemented parts)

## What this covers
The code path from the title screen's **New Game** / **Continue** through the
prelude cutscene, exploration to the palace, the Act 1 prologue fight
(war-band, round-4 Reversi cutscene, fair loss), and the graveyard wake
on `-2_0`. Narrative canon still lives in `docs/storyline/`.

---

## Key files

```
data/main.gd                                 — New Game / Continue, palace rosters,
                                               cutscene kinds, graveyard routing
data/modules/ui/story/prelude_panel.gd       — PreludePanel.play(beats_path)
data/modules/ui/story/prelude.tscn           — cutscene scene (LoadingScreen, BeatImage,
                                               DialoguePanel, Continue/Skip buttons, Music player)
data/models/world/story/intro_ship.json      — Act-1 opening beat sheet
data/models/world/story/palace_reversi.json  — General / Rhovan talk before the flip
data/models/world/story/graveyard_wake.json  — Rhovan waking on -2_0
assets/backgrounds/prelude-{1..4}.jpeg       — shared placeholder art for all three sheets
data/modules/tactics/level/combat_level.gd   — scripted_reversi, round 4, mass convert
data/modules/tactics/level/exploration_level.gd — initial_spawn_cell, input_locked
data/models/world/exploration/map_layouts.gd — decoration/walkable-neighbor helpers
data/modules/tactics/controls/dialogue_panel.gd  — in-exploration NPC dialogue card
data/modules/tactics/controls/controls.gd    — open_npc_dialogue() + npc_dialogue_finished signal
```

---

## Flow: New Game → exploration

1. Title screen (`UI/MapSelector` in `main.tscn`) has **Continue** (disabled
   until `user://game_save.json` exists) and **New Game** (confirmation panel).
   **New Game** resets Rhovan to level 45 (allocated tank stats), starting
   inventory/hotbar, then plays the intro. Handler chain:
   `main.gd::_on_new_game_confirmed()` → `_start_new_game()` → `_on_start_story_pressed()`.
   That hides the menu, HUD, compass, minimap and map-coords label; disables the
   parchment background; sets `_story_cutscene_kind = "intro"`; calls
   `prelude.play()`. **Continue** loads `user://game_save.json` (map, spawn,
   progress, inventory, hotbar) and skips the intro.
2. `PreludePanel.play(beats_path)` shows a loading screen (minimum 0.7s)
   while it parses the beat JSON and preloads images/music. Default path is
   `intro_ship.json`.
3. Beats play one by one; **Continue** first completes the typewriter, then
   advances; after the last beat the panel fades out over 1.2s and emits
   `finished`. **Skip** ends immediately with a 0.4s fade.
4. `main.gd::_on_prelude_finished()` branches on `_story_cutscene_kind`:
   `intro` loads exploration at `Vector2i.ZERO` (port `0_0`).

Rhovan starts Act 1 at **level 45** (New Game writes this into progress and
the playthrough save). Allocated tank stats are applied via `ProgressService`.
Base `hero/knight.tres` stats are the fallen-prince kit used after the fall.

### Beat JSON schema

```json
{ "beats": [ { "speaker": "King Guard", "text": "...", "image": "res://assets/backgrounds/prelude-1.jpeg" } ] }
```

- `image` paths under `/actor/` are treated as sprite sheets: the panel crops
  the top-left half-height square via `AtlasTexture` (first animation frame).
  Backgrounds (`/backgrounds/`) are used whole.
- Typewriter speed is 38 chars/sec (`TYPE_CPS`).
- Music: `road-to-capital.mp3`, forced loop, faded out on exit.
- Dialogue anchors are portrait/landscape-aware (`_layout()` reads
  `DisplayServer.window_get_size()`).

---

## NPC dialogue in exploration

Map JSON supports an optional `npcs` array (see `map_layouts.gd` header):

```json
{ "row": 4, "col": 4, "id": "npc_4_4", "name": "Innkeeper", "info": "Runs the inn.",
  "sprite": "res://assets/textures/actor/npc/npc_pawn_innkeeper_cpt.png",
  "dialogue": ["Welcome.", "Speaker :: Rooms are upstairs."],
  "stationary": false,
  "starts_combat": false,
  "combat_roster": [] }
```

- Clicking an NPC's tile opens the dialogue (`exploration_level.gd::
  _open_npc_dialogue_data(npc.npc_data)` → `hud.open_npc_dialogue(data)`).
- `stationary: true` keeps the NPC on its tile instead of wandering.
- Pages may use `"Speaker :: text"` to change the displayed speaker per page;
  otherwise the NPC's `name` is used. The dialogue card shows a portrait:
  hero sprites are matched from `stats/hero/*.tres`, NPCs use their own
  `sprite`.
- Reward items may be granted when a dialogue finishes (existing behavior,
  handled inside `controls.gd`).

### NPC-triggered combat

When a dialogue finishes, `controls.gd` emits
`npc_dialogue_finished(data)` with the full NPC data dict.
`exploration_level.gd::_on_npc_dialogue_finished()` checks:

- `starts_combat: true`, and
- non-empty `combat_roster: ["general", ...]` (mob ids from
  `data/models/world/stats/mob/*.tres`)

and emits `mob_encountered(roster)` → `main.gd` loads combat on this same
map with that enemy roster.

On coords `(2, 0)` that fight is the palace prologue: player roster is
Rhovan plus the war-band (not `player_roster.json`),
`CombatLevel.scripted_reversi` is set, and AI CONVERT is blocked.

---

## Palace fight (coords 2, 0)

**Player (8):** Rhovan (`hero/knight.tres`) + 3 King Soldiers + 2 King Guards
+ 2 King Archers, all war-band units scaled to **level 40** (`MobLevel`).

**Enemy (8):** General + 2 King Guards + 2 King Soldiers + 2 King Archers
+ 1 King Priest (`2_0.json` `combat_roster`). Each enemy rolls a level in
the map's `level_min`/`level_max` range (**40–50**) via `MobLevel`; the
shared king `.tres` files stay the level-1 kit. The war-band is not scaled.

Turns 1–3 are normal tactics. At the start of **round 4** the turn loop
freezes, `palace_reversi.json` plays on `PreludePanel`, then every living
player pawn **except Rhovan** is reparented onto `TacticsOpponent`
(`SpellResolver.convert_to_side`). Combat then continues. There is no
force-loss: the fight ends when Rhovan dies (`_has_living_pawns(player)`).

Debug Combat Test was removed from the title menu. Wandering fights still
use `player_roster.json`.

---

## Palace loss → graveyard wake

Other combat losses still reload port `0_0`.

A palace (`scripted_reversi`) loss:

1. Shows battle results as usual.
2. Resets knight progress to level 1 / xp 0 / empty allocated stats
   (`ProgressService.set_hero_progress`). Companions are unchanged.
3. Loads exploration `-2_0` with `initial_spawn_cell` on the first walkable
   neighbor of the first `grave-border` decoration (row 19, col 2 → spawn
   at 19, 3).
4. Locks exploration input and plays `graveyard_wake.json`.
5. On finish, unlocks input — Act 2 exploration starts.

---

## Known gaps vs the storyline design

- Named companions Lysara / Varek / Brug joining the party (sprites exist
  in `assets/textures/actor/character/` but no recruitment logic).
- Dedicated art for palace / wake cutscenes (currently reuse prelude
  images).
- NPC dialogue rewrite beyond the First General's existing beat sheet.

There is no branching/stateful story system yet — the pipeline is linear:
prelude → explore `0_0` / `1_0` → palace fight → fair loss → `-2_0` wake.
