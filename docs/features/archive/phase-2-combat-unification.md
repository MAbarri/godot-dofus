# Phase 2 — Combat Unification: Shared Terrain & 8+8 Spawn Tiles

> See [context.md](context.md) for the full background and unified map JSON
> schema. Depends on [Phase 1](phase-1-terrain-pipeline.md) being complete
> (JSON terrain pipeline in place).

## Scope

Make combat maps consume the **same terrain JSON** as exploration maps, and
introduce the fixed 8-player / 8-enemy spawn-tile system. By the end of this
phase, any map's terrain can be battled on using its own designated spawn
tiles — but there is still no automatic trigger connecting exploration to
combat (that's Phase 3); combat is loaded manually/directly by coordinates
for testing purposes.

## Godot-side changes

### 1. Extend the JSON schema consumption: `combat_spawns`

Read the `combat_spawns.player` (8 entries) and `combat_spawns.enemy`
(8 entries) arrays from the same per-map JSON file used for terrain. Each
entry is a `{row, col}` tile coordinate.

In tile generation (`ProceduralTacticsArena._generate_tiles()` or a new step
called right after), tag the corresponding generated tiles with Godot groups:
`spawn_player_0` .. `spawn_player_7` and `spawn_enemy_0` .. `spawn_enemy_7`,
one group per slot index. This generalizes the existing special-cased
`spawn_default` tagging (today hardcoded to only tag the center tile of map
`(0,0)`) into a fully data-driven mechanism for any map.

### 2. Spawn-placement service

New logic (either a new script/service class, or additions to
`TacticsParticipant`/`TacticsPlayer`/`TacticsOpponent`) that, given:

- an ordered list of player units (stats/expertise — **unchanged from how
  the game already sources the player roster today**, this phase does not
  touch that system), and
- an ordered list of enemy units (for this phase, a fixed/test roster is
  fine — Phase 3 wires this up to real mob data),

does the following at combat start:

1. Collect the 8 `spawn_player_N` tiles and 8 `spawn_enemy_N` tiles present
   in the arena (via groups, same lookup pattern as
   `ExplorationLevel._find_tile_in_group`).
2. Shuffle each side's available slot indices.
3. Assign each incoming unit to one shuffled, unused slot on its side.
   If a team has fewer than 8 units, the remaining slots are simply left
   empty — no placeholder/dummy units, no error.
4. Instantiate `pawn.tscn` + a configured `expertise.tscn` (with
   `starting_stats` pointing at the correct `StatsResource`) for each unit,
   and position it at its assigned tile's `global_position`.

This replaces the current pattern of hand-placed `Pawn`/`Pawn2`/... children
with hardcoded transforms in `test_level.tscn` — but **that scene should be
left alone**; this new service is used by the new generic template described
next, not retrofitted onto the legacy hand-authored combat map.

### 3. Generic combat scene template

Build one reusable combat level scene (e.g.
`assets/maps/level/combat_level_template.tscn`), parameterized at runtime by
map coordinates, that:

- Uses a `ProceduralTacticsArena`-style arena to load the same terrain JSON
  as exploration for those coordinates.
- Uses the new spawn-placement service (point 2) instead of hand-authored
  pawn children.

This means combat no longer needs one hand-made `.tscn` file per map — the
same template works for every map coordinate, exactly like
`procedural_arena.tscn` already does for exploration.

### 4. `main.gd`: load combat by coordinates

Add a method mirroring `load_exploration_map(coords: Vector2i)`, e.g.
`load_combat_map(coords: Vector2i)`, building the path to (or parameterizing)
the generic combat template, for **manual testing** in this phase (e.g. a
temporary debug button, or reusing the existing "Map 1" button to point at
coordinates instead of the hardcoded `"test"` level). The real
exploration→combat handoff trigger is built in Phase 3.

## Editor changes (`tools/map-editor/`)

### New: Combat mode toggle

Add a mode switch at the top of the editor: **Exploration** / **Combat**,
both editing the same in-memory map.

- **Combat mode view**: the terrain grid is still shown (dimmed / reference
  only, not paintable in this mode) so spawn tiles can be placed with full
  visual context of the map shape.
- **Player spawn tool**: click a cell to assign it as the next numbered
  player slot (1-8). Clicking an already-assigned cell removes/reassigns it.
  Must enforce exactly 8 slots total (UI should make it clear how many of the
  8 are currently placed, and prevent assigning a 9th).
- **Enemy spawn tool**: identical mechanic, separate set of 8 slots.
- Both tools' assignments feed into `combat_spawns.player` /
  `combat_spawns.enemy` on export, using the schema from context.md.

### Export/Import

Update export to include populated `combat_spawns` (still empty `mobs: []`
until Phase 3). Import must correctly restore spawn tile assignments back
into Combat mode.

## Deliverable / acceptance criteria

- [ ] A map's JSON file can carry a full `combat_spawns` assignment (8+8)
      authored in the browser tool.
- [ ] Loading that map via the new generic combat template correctly places
      a test roster of player + enemy units on their assigned tiles.
- [ ] Teams smaller than 8 do not error and simply leave slots empty.
- [ ] The existing hand-authored `test_arena.tscn` / `test_level.tscn` demo
      continues to work completely unchanged (no regressions to the legacy
      path).
- [ ] The same map's terrain renders identically whether loaded through
      exploration or through the new combat template.
