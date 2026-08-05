# Phase 3 — Mobs, Enemy-Type Manifest & Automatic Encounter Trigger

> See [context.md](context.md) for the full background and unified map JSON
> schema. Depends on [Phase 1](phase-1-terrain-pipeline.md) (JSON terrain
> pipeline) and [Phase 2](phase-2-combat-unification.md) (combat spawn-tile
> system, spawn-placement service, generic combat template).

## Scope

Close the loop: place mobs on the map in the editor, walk into one during
exploration, automatically fight using that mob's roster on the map's
existing spawn-tile layout, and route back out afterward. NPCs remain
explicitly out of scope (no data field, no editor UI, no game logic — a
future iteration).

## Godot-side changes

### 1. Enemy-type manifest (hand-maintained)

Create `tools/map-editor/enemy_types.json` (or similar path inside the editor
tool's own folder — it's editor-only data, not consumed by Godot), a flat
list mirroring the current mob roster in
`data/models/world/stats/mob/*.tres`:

```json
[
  { "id": "skeleton", "label": "Skeleton" },
  { "id": "skeleton_cpn", "label": "Skeleton Captain" },
  { "id": "skeleton_mage", "label": "Skeleton Mage" }
]
```

This is **maintained by hand** going forward — whenever a new enemy
`StatsResource` `.tres` is added under `data/models/world/stats/mob/`, add a
matching entry here manually. No auto-generation tooling for this in scope.

### 2. Extend the JSON schema consumption: `mobs`

Read the `mobs` array from the per-map JSON (`{row, col, id, roster}` per
entry, `roster` a list of ≤8 enemy-type ids matching the manifest above).

In tile generation, for each mob entry:
- Tag the corresponding tile with an identifying group/marker (e.g.
  `mob_marker`), and attach the mob's `id` + `roster` data to it (e.g. as
  metadata on the generated tile node, or a side-table keyed by tile,
  whichever fits the existing `TacticsTile`/tile-service conventions best).
- Instantiate a simple visible marker (sprite or basic mesh — doesn't need
  full pawn animation/UI, just needs to be visibly present on the tile) so
  the mob is visible during exploration.

### 3. Encounter trigger in `exploration_level.gd`

In `_handle_moving()`, at the point where `pathfinding_tilestack` becomes
empty (the leader has just finished arriving at its destination tile — same
place `_check_for_transition()` is already called from), additionally check
if the landed tile carries a mob marker:

- If yes: instead of (or before) the border-transition check, hand off to
  `main.gd` with the current exploration coordinates and the mob's roster,
  to start combat. (Border-transition and mob-trigger checks are mutually
  exclusive per tile — a tile is either a map edge or a mob tile, not both,
  so ordering between the two checks is not expected to matter in practice,
  but mob-trigger should take priority if it ever does.)

### 4. Combat launch with the mob's roster

Extend the Phase 2 generic combat template / spawn-placement service call so
the "enemy units" list passed in is built from the triggering mob's
`roster` field: for each enemy-type id, look up its `StatsResource` file
under `data/models/world/stats/mob/{id}.tres` and construct/configure a
enemy unit from it (see context.md's "Full Resource/Scene Chain" notes for
the exact `pawn.tscn` + `expertise.tscn` + `StatsResource` wiring). Player
units continue to come from wherever the existing player-roster system
already sources them (no change, per product requirement).

### 5. Outcome routing in `main.gd`

- **Win** → return to the same exploration map, at the same coordinates the
  player was on before combat started.
- **Lose** → reload the exploration map at `(0, 0)`.
- Mobs are **not** removed/marked-defeated after the fight — the same mob
  will trigger combat again if the player walks into that tile again. This
  is a deliberate, temporary simplification (deferred to a later iteration,
  not a bug).

## Editor changes (`tools/map-editor/`)

### New: Mob placement tool (Exploration mode)

- Load `enemy_types.json` on startup to populate a dropdown/list of
  available enemy types.
- Click a tile in Exploration mode → opens a small side panel to build that
  tile's mob roster: add/remove enemy-type entries (from the dropdown),
  capped at 8 total entries.
- The tile shows a marker + a count badge (e.g. "3") indicating a mob is
  placed there and how many units are in its roster.
- Clicking an existing mob tile again re-opens the panel for editing/removal.

### Export/Import

Update export to include the populated `mobs` array. Import must restore mob
markers + rosters correctly onto their tiles.

## Deliverable / acceptance criteria

- [ ] A mob can be placed on a tile in the editor with a roster of 1-8 enemy
      types, and exported correctly in the map JSON.
- [ ] The mob is visibly present on that tile when the map loads in
      exploration mode.
- [ ] Walking the leader onto the mob's tile automatically starts combat on
      the same map, with the mob's roster as the enemy team, placed on the
      map's `combat_spawns.enemy` tiles (random assignment per Phase 2).
- [ ] Player team is sourced exactly as it already is today — no changes to
      that system.
- [ ] Winning the fight returns the player to the same exploration map they
      left; losing reloads the `(0,0)` exploration map.
- [ ] Re-triggering the same mob (walking into it again after a win) starts
      combat again — confirming no persistence/removal logic was
      accidentally added.
- [ ] Re-importing an exported map JSON into the editor reproduces the exact
      same mob placements/rosters (round-trip correctness).
