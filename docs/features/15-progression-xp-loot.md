# 15 — Progression: XP, Levels, and Loot Drops

## What this covers
Persistent hero levels/XP (`ProgressService` + `player_progress.json`), the
XP curve, per-enemy XP rewards and loot tables on `StatsResource`, and how
battle results aggregate both into the post-fight summary.

---

## Key files

```
data/models/world/stats/service/progress_serv.gd   — ProgressService (load/save/add_xp)
data/models/world/stats/service/mob_level.gd       — MobLevel: map range roll + enemy kit scaling
data/models/world/stats/player_progress.json       — persisted hero levels/xp (live data)
data/modules/tactics/level/combat_level.gd         — collect_battle_results() aggregation
data/models/world/stats/stats_res.gd               — xp_reward, loot_items, loot_chances, roll_loot()
data/modules/tactics/controls/battle_results_panel.gd — victory/defeat UI
data/modules/tactics/controls/inventory_panel.gd   — reads level/xp for display
data/modules/stats/stats.gd                        — apply_progress() (level applied to Stats)
test_xp_progress.gd / test_loot_drops.gd / test_mob_level.gd — headless tests (repo root)
```

---

## ProgressService (`progress_serv.gd`)

`RefCounted`, instantiated once in `main.gd` (`main.progress_service`) and
loaded at ready via `load_or_default()`.

### Persistence format (`player_progress.json`)

```json
{ "heroes": { "archer": { "level": 6, "xp": 97 }, ... } }
```

- Written with `JSON.stringify(data, "\t")`; `res://` path is globalized for
  writing. Malformed JSON → warning + empty progress (not a crash).
- **This is live user data** — it currently holds playtest values (all four
  heroes at level 6). Don't reset or delete it casually.

### XP curve

```
xp_to_next(level) = max(1, floor(20 * pow(level + 1, 1.5)))     # XP_BASE=20, XP_EXPONENT=1.5
```

L0 → 20 XP, L1 → ~56 XP, L2 → ~104 XP… `MAX_LEVEL = 99` (returns 0 at cap;
overflow XP while leveling is consumed loop-style by `add_xp()`).

### API

- `add_xp(hero_id, amount)` — applies level-ups immediately and **saves to
  disk every call**; returns a summary dict `{hero_id, xp_gained,
  level_before, level_after, xp_after, xp_to_next}`.
- `get_level(hero_id)` / `get_xp(hero_id)`
- `apply_to_stats(hero_id, stats)` — writes only `stats.level`. Called from
  `Stats.apply_progress()`; `Stats` and `Expertise` fetch the singleton from
  `main.progress_service` themselves when spawning pawns.

Hero `.tres` kits stay the level-1 base. Allocated attribute points live in
`player_progress.json` and are added by `apply_to_stats()`. Map enemies do
**not** use that file — they scale from the same `.tres` kits via `MobLevel`
when combat starts.

---

## Map enemy levels (`MobLevel`)

Maps may set `level_min` / `level_max` (ints, inclusive, default `1`/`1`).
`ExplorationMapLayouts.get_level_range()` reads them (swaps if inverted,
clamps 1–100). Missing maps and missing fields are `1`–`1`.

When `main.gd` loads an enemy roster (wandering `mobs[].roster` **and** NPC
`combat_roster`), each enemy rolls a fresh level in that range (`RandomNumberGenerator`,
not seeded) and `MobLevel.scaled_copy()` duplicates the cached `.tres` before
mutating:

- `delta = placed_level - 1`
- `max_health += 2 * delta`
- 5 attribute points per extra level, by `StatsResource.strategy`:
  - 0 Tank: 2 vit, 2 str, 1 wis
  - 1 Flank: 2 agi, 2 str, 1 vit
  - 2 Physical: 3 str, 1 vit, 1 agi
  - 3 Distance: 3 agi, 1 str, 1 vit
  - 4 Support: 2 int, 2 wis, 1 vit
- `spells` trimmed to `ProgressService.unlocked_class_spells` (every 5 levels)
- `xp_reward *= placed_level` when the base reward is > 0

Player-side rosters are not scaled except the Act 1 war-band, which is
placed at level 40. Palace `2_0` enemies are authored `40`–`50`. 2D and 3D
map editors expose **Lv min** / **Lv max** next to the X/Y coords.

---

## Loot & XP rewards on enemies (`stats_res.gd`)

Per-`StatsResource` exports:

| Field | Meaning |
|---|---|
| `xp_reward: int` | XP granted (per enemy) into the shared pool on player victory |
| `loot_items: Array[ItemResource]` | Candidate drops |
| `loot_chances: Array[float]` | Drop chance per entry, 0–100 |

- `roll_loot(rng)` performs an **independent percent roll per entry** (not a
  weighted pick); arrays are zipped by index, extras ignored.
- Example: `skeleton.tres` ships 2 loot entries; `general.tres` /
  `kingsoldier.tres` drop leather_armor @35% + health_potion @40%.

---

## Battle results flow

`combat_level.gd::collect_battle_results(player_won, inventory_service,
progress_service)` runs once when `combat_ended` fires:

1. For each **dead enemy pawn**: summarize it; if the player won, add its
   `xp_reward` to a shared `xp_pool` and `roll_loot()`, pushing rolled items
   into the party inventory via `InventoryService.add_item(item, 1)`
   (drops report `"added": false` if the bag was full).
2. For each **player pawn** (living or dead): resolve its hero id from
   `pawn.stats.expertise` (fallback: stats resource filename); if won, grant
   the whole `xp_pool` to that hero via `progress.add_xp()` and record the
   level-up deltas in the entry.
3. Returns a Dictionary consumed by `battle_results_panel.gd`
   (via `main.gd::_on_combat_ended`) which displays XP gained, level-ups,
   and loot per enemy.

On defeat: no XP, no loot — but the panel still shows current progress.

---

## Gotchas

- `add_xp()` saves on every call — granting XP to N heroes does N disk
  writes. Fine at current scale, don't call it in a hot loop.
- The full `xp_pool` is granted to **every** hero (not split).
- `player_progress.json` lives under `res://` and is written via globalized
  path — works in editor/desktop builds, not in exported sandboxed builds.
