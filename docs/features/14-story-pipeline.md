# 14 — Story Pipeline (Act 1, implemented parts)

## What this covers
The code path from the title screen's **Start Story** button through the
prelude cutscene into exploration, plus NPC dialogue and its ability to
trigger combat. Only what is actually implemented is documented here — for
the full narrative design (including unimplemented beats like the Domi
Reversi scripted loss), see `docs/storyline/`.

---

## Key files

```
data/main.gd                                 — Start Story wiring, prelude→exploration handoff
data/modules/ui/story/prelude_panel.gd       — PreludePanel (cutscene player)
data/modules/ui/story/prelude.tscn           — cutscene scene (LoadingScreen, BeatImage,
                                               DialoguePanel, Continue/Skip buttons, Music player)
data/models/world/story/intro_ship.json      — Act-1 opening beat sheet (6 beats)
assets/backgrounds/prelude-{1..4}.jpeg       — per-beat background images
data/modules/tactics/controls/dialogue_panel.gd  — in-exploration NPC dialogue card
data/modules/tactics/controls/controls.gd    — open_npc_dialogue() + npc_dialogue_finished signal
data/modules/tactics/level/exploration_level.gd  — NPC click handling → combat trigger
data/modules/world/exploration/map_layouts.gd    — map JSON `npcs[]` schema (authoritative)
```

---

## Flow: Start Story → exploration

1. Title screen (`UI/MapSelector` in `main.tscn`) has a **Start Story**
   button (default focus). Handler: `main.gd::_on_start_story_pressed()` —
   hides the menu, HUD, compass, minimap and map-coords label; disables the
   parchment background; calls `prelude.play()`.
2. `PreludePanel.play()` shows a loading screen (minimum 0.7s) while it parses
   the beat JSON and preloads images/music.
3. Beats play one by one; **Continue** first completes the typewriter, then
   advances; after the last beat the panel fades out over 1.2s and emits
   `finished`. **Skip** ends immediately with a 0.4s fade.
4. `main.gd::_on_prelude_finished()` loads exploration at `Vector2i.ZERO`
   (the port map `0_0`) and re-shows the HUD.

### Beat JSON schema (`intro_ship.json`)

```json
{ "beats": [ { "speaker": "King Guard", "text": "...", "image": "res://assets/backgrounds/prelude-1.jpeg" } ] }
```

- `image` paths under `/actor/` are treated as sprite sheets: the panel crops
  the top-left half-height square via `AtlasTexture` (first animation frame).
  Backgrounds (`/backgrounds/`) are used whole.
- Typewriter speed is 38 chars/sec (`TYPE_CPS`).
- Prelude music: `road-to-capital.mp3`, forced loop, faded out on exit.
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
map with that enemy roster. This implements the "talk to the General →
palace fight starts" beat of Act 1.

---

## Known gaps vs the storyline design

Per `docs/storyline/05-intro-sequence.md` and `02-world-and-maps.md`,
these Act-1 beats are designed but **not implemented**:

- The palace fight's scripted loss — turn-4 King Priest casting
  "Domi Reversi" to flip Rhovan's soldiers against the player.
- Forced-defeat routing to the graveyard map (start of Act 2).
- Named companions Lysara / Varek / Brug joining the party (their sprites
  exist in `assets/textures/actor/character/` but no recruitment logic).

There is no branching/stateful story system yet — the pipeline above is
linear: prelude → explore → talk → fight.
