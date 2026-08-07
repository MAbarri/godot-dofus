# Feature 07 — Character Editor

## Overview

The **Character Editor** is a browser-based tool at `tools/character-editor/` that
lets you create, edit, and delete characters (heroes and mobs) by reading and writing
`StatsResource` `.tres` files directly from/to disk, without opening Godot.

It is accessible from the Admin hub at `/character-editor/`.

---

## Folder structure

```
tools/
  shared/
    fs-store.js                   — shared IndexedDB handle persistence (all tools)
  character-editor/
    index.html                    — editor UI
    style.css                     — dark theme styles
    app.js                        — all editor logic (module)
data/models/world/stats/
  hero/  *.tres                   — player-side StatsResource files
  mob/   *.tres                   — enemy-side StatsResource files
  player_roster.json              — editable player team manifest (new)
```

---

## First-time setup (all browser tools)

All three browser tools (Map / Spell / Character editors) now share a single
**project-root handle** stored in IndexedDB via `tools/shared/fs-store.js`:

1. Open any tool for the first time → click the **"Load …"** button.
2. A folder picker appears — navigate to and select the **repo root** (the folder
   containing `data/`, `tools/`, `assets/` etc.) once.
3. The handle is stored in IndexedDB for the current browser profile.
4. On every subsequent page load the tool auto-navigates to its subfolder and
   loads immediately, with only a single lightweight browser permission prompt.
5. Use the **"↩ Change Folder…"** button to clear the stored handle and re-pick.

---

## Character type toggle

Characters are split into two subfolders:

| Type | Subfolder | Badge |
|---|---|---|
| **Hero** | `stats/hero/*.tres` | Blue |
| **Mob**  | `stats/mob/*.tres`  | Red |

Type is **inferred from the subfolder** — there is no separate field.
The sidebar shows an **All / Heroes / Mobs** filter row.
When saving, the editor writes to `hero/` or `mob/` based on the **Type** dropdown
in the form — allowing you to convert a character between types.

---

## StatsResource form fields

| Field | GDScript property | Notes |
|---|---|---|
| Display Name | `override_name` | Shown in-game if non-empty; else uses Expertise |
| Class / Expertise | `expertise` | Free text — shown in stats panel and on pawn list |
| Type | (subfolder) | Hero or Mob — determines save location |
| Strategy | `strategy` | 0=Tank 1=Flank 2=Physical 3=Distance 4=Support |
| Level | `level` | Integer |
| Sprite | `sprite` | `res://` path to PNG; file picker for preview |
| Max Health | `max_health` | |
| Movement | `movement` | Tiles. `jump` is auto-derived as `floor(movement/2)` |
| MP Max | `mp_max` | Movement points per turn |
| AP Max | `ap_max` | Action points per turn |
| Attack Range | `attack_range` | Legacy — spells have their own range |
| Attack Power | `attack_power` | Legacy — actual damage is per-spell |
| Spells | `spells: Array[SpellResource]` | Ordered (hotbar order), drag to reorder, max 6 |

---

## Spell assignment

The spell picker loads all `.tres` files from `data/models/world/spells/` automatically.
- Select a spell from the dropdown and click **＋ Add**.
- Drag slots to reorder (first slot = leftmost hotbar button).
- Maximum 6 spells per character.
- When saving, each spell is written as an `ExtResource` ref using the spell's
  own UID (read from the spell `.tres` header), matching the format Godot expects.

---

## .tres serialization format

Matches the format produced by the Godot editor (see `archer.tres` as reference):

```
[gd_resource type="Resource" script_class="StatsResource" load_steps=N format=3 uid="uid://..."]

[ext_resource type="Script" uid="..." path="res://data/models/world/stats/stats_res.gd" id="1_stats"]
[ext_resource type="Resource" uid="..." path="res://data/models/world/spells/X.tres" id="spell_1"]
...

[resource]
script = ExtResource("1_stats")
override_name = ""
expertise = "Knight"
strategy = 0
level = 1
sprite = "res://assets/textures/actor/character/chr_pawn_knight.png"
movement = 4
jump = 2.0
max_health = 40
attack_range = 1
attack_power = 10
mp_max = 4
ap_max = 18
spells = [ExtResource("spell_1"), ExtResource("spell_2"), ExtResource("spell_3")]
```

`jump` is always written as `floor(movement / 2.0)` — matching `stats_res.gd::set_jump()`.

---

## Auto-sync `enemy_types.json`

Every time a **mob** character is saved or removed from the session list, the editor
rewrites `tools/map-editor/enemy_types.json` from scratch based on all currently
loaded, non-deleted mob `.tres` files.

This removes the previous "kept in sync by hand" caveat — new mob characters
appear in the Map Editor's mob-roster picker immediately after saving.

Entry format (unchanged):
```json
{
  "id":            "skeleton",
  "label":         "Skeleton",
  "resource_path": "res://data/models/world/stats/mob/skeleton.tres",
  "sprite":        "res://assets/textures/actor/mob/chr_pawn_skeleton.png",
  "icon":          "../../assets/textures/actor/mob/chr_pawn_skeleton.png"
}
```

---

## Player Roster panel

The **Player Roster** section lives in the sidebar below the character list.
It edits `data/models/world/stats/player_roster.json`:

```json
{ "heroes": ["archer", "chemist", "cleric"] }
```

- **Add**: select a hero from the dropdown, click **＋**.
- **Remove**: click ✕ on any entry.
- **Reorder**: drag items.
- **Save Roster**: writes the JSON file. Click **💾 Save Roster** explicitly.

The default file ships with the 3-hero fallback (`archer`, `chemist`, `cleric`).

### Runtime loading in Godot

`main.gd::_default_test_player_roster()` now reads this file at runtime:

```gdscript
const ROSTER_PATH = "res://data/models/world/stats/player_roster.json"
```

It uses `FileAccess` + `JSON.parse_string()` (same pattern as `map_layouts.gd`),
falling back to the hardcoded 3-hero default if the file is absent, unreadable, or
produces an empty roster.  Unknown hero IDs are skipped with a `push_warning`.

---

## Spell Editor — auto-load update

`tools/spell-editor/` was updated at the same time:

- Button changed from **"📂 Open Spells Folder"** → **"📂 Load Spells"**.
- On page load the editor tries to auto-navigate to `data/models/world/spells/`
  using the shared stored project-root handle — no folder browsing needed after
  the first-ever setup.
- A **"↩ Change Folder…"** button appears after loading to allow re-picking.
