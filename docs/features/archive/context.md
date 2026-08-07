# Feature: Unified Map Editor & Combat/Exploration Convergence

## Goal

Build a browser-based, interactive map editor that lets us design a single map
which works in **both** exploration mode (free-roam) and combat mode
(turn-based tactics) — instead of maintaining two disconnected authoring
pipelines like we do today.

The editor outputs plain JSON. Godot loads that JSON directly (no build step,
no hand-editing GDScript files) to generate the map at runtime.

## Why this is needed (findings from investigation)

### Two pre-existing, incompatible map systems

- **Exploration maps** (`assets/maps/exploration/{x}_{y}.tscn`, driven by
  `exploration_level.gd`) are **procedural**: a `ProceduralTacticsArena`
  generates flat tile meshes at runtime from a 2D grid of integers defined in
  `data/models/world/exploration/map_layouts.gd` (`ExplorationMapLayouts.GRIDS`,
  keyed by `Vector2i(x, y)`). `-1` = gap, `0` = ground, `1..n` = height steps
  (`HEIGHT_STEP = 0.5` per level). Adding a new map means hand-editing a
  GDScript dictionary.
- **Combat maps** (`assets/maps/level/test_level.tscn`, driven by
  `tactics_level.gd`) are **hand-authored**: a Blender-modeled mesh is
  exported and imported into a `TacticsArena` scene (`test_arena.tscn`),
  containing a `Tiles` node full of individually-placed `MeshInstance3D`
  meshes plus a separate always-visible `Terrain` mesh. Player/enemy pawns are
  direct scene children with **hardcoded `Transform3D` positions** baked at
  authoring time.

These two pipelines share the same low-level building blocks
(`TacticsArena` / `TacticsArenaService` / `TacticsTileService` / `TacticsTile`
/ pathfinding / hover / attack-range marking are all already generic and
mesh-shape-agnostic — confirmed by direct code reading), but nothing ties a
given exploration map to a combat map at the same coordinates, and combat has
no way to spawn pawns onto a procedurally-generated (i.e. not fixed-in-advance)
tile layout.

### What blocks combat + exploration sharing one map today

1. **Combat pawn spawning is fully hand-authored.** `TacticsPlayer` /
   `TacticsOpponent` expect pawns as direct scene children with baked
   `Transform3D` values. There is no `spawn_default`-style group lookup like
   exploration has (`ExplorationLevel._find_tile_in_group("spawn_default")`).
   Since a procedural map's tile positions aren't known until `_ready()`,
   hardcoded transforms can't work for it.
2. **No per-coordinate combat level loading convention** exists in `main.gd`
   (only a hardcoded `"test"` level name). Exploration already has this
   pattern (`load_exploration_map(coords)` → `"res://assets/maps/exploration/%d_%d.tscn"`).
3. **No encounter-trigger system** connects an exploration coordinate to a
   combat encounter. Nothing like this exists anywhere in the repo today.

### What is already compatible, no changes needed

- `TacticsArena` / `TacticsArenaService` / `TacticsTileService` / `TacticsTile`
  — fully generic, shared unchanged by both `TacticsArena` and
  `ProceduralTacticsArena`.
- `arena.tres` (`TacticsArenaResource`) — a map-agnostic signal bus.
- Arbitrary map **dimensions** (rows × cols) — already fully supported;
  `ProceduralTacticsArena._generate_tiles()` loops generically off
  `grid.size()` / `grid[0].size()`, no hardcoded 10×10 assumption in code.
- Map-size-independent border transitions — crossing between exploration maps
  already uses physical raycast adjacency + closest-XZ-distance tile matching
  (`ExplorationLevel._find_closest_border_tile`), which tolerates mismatched
  map dimensions gracefully. **No changes needed for "any map size" support.**

### Hard constraint to respect

`TILE_SIZE` **must stay 1.0m for every map.** This is not a soft default — it
is literally baked as `±1.0` local-position offsets on the four `RayCast3D`
children inside `tile_raycasting.tscn` (the neighbor-detection rig used for
pathfinding, movement and border-crossing). This is orthogonal to map
**dimensions** (rows × cols can be anything) — only the physical scale of one
tile must never vary between maps, unless we later parameterize the raycast
rig (out of scope for now).

### Enemy type data

There is no formal "enemy type" registry/enum in the project. Today's *entire*
enemy roster is 3 files:

```
data/models/world/stats/mob/
├── skeleton.tres
├── skeleton_cpn.tres
└── skeleton_mage.tres
```

Each is a `StatsResource` (`data/models/world/stats/stats_res.gd`):
`override_name`, `expertise`, `strategy` (enum), `level`, `sprite` (png path),
`movement`, `jump`, `max_health`, `attack_range`, `attack_power`. There's no
in-file "name" field currently populated — identity is implied by filename.
The editor's enemy-type list will be a hand-maintained JSON manifest mirroring
this folder (see Phase 3), updated manually whenever a new enemy `.tres` is
added in Godot.

## Product requirements (from stakeholder conversation)

- One browser-based editor, with a mode toggle: **Exploration** / **Combat**,
  editing the same underlying map.
- **Exploration mode**: paint terrain (height grid), place **mobs** (enemy
  encounter markers with a roster of enemy types, ≤ 8 total). NPCs are
  explicitly **out of scope** for this pass (dialogue/interaction system is a
  future iteration — do not build any NPC placement UI or data field now).
- **Combat mode** (same map): assign exactly **8 player spawn tiles** and
  **8 enemy spawn tiles**. This layout is bound to the map and reused for
  every fight that happens on it (not per-mob).
- **Trigger**: stepping onto the same tile as a mob starts combat immediately
  (no separate contact/collision object needed — a tile-based check is
  sufficient).
- **Team size**: player and enemy teams are always ≤ 8. At combat start,
  Godot randomly assigns each unit to an available slot on its side; unused
  slots are simply ignored (no error, no placeholder units).
- **Player roster**: the editor is **not** concerned with player-side data at
  all — player-team composition/stats stay exactly as they work today in
  Godot (no change to that system).
- **Outcome routing** (temporary, to be revisited later): win → return to the
  same exploration map; lose → reload the exploration map at `(0, 0)`. Mobs do
  **not** disappear/persist after being fought yet — that's a deliberate
  deferral, not an oversight.
- Map size (rows/cols) must be freely choosable per map and must not affect
  border-crossing behavior between maps (already true architecturally, see
  above).
- Output format: the editor exports **JSON directly**; Godot consumes that
  JSON with no transformation/build step in between.

## Unified map JSON schema (v1)

```json
{
  "coords": { "x": 0, "y": 0 },
  "rows": 10,
  "cols": 10,
  "terrain": [[0, 0, 1, "..."], ["..."]],
  "mobs": [
    { "row": 6, "col": 6, "id": "mob_0", "roster": ["skeleton", "skeleton", "skeleton_mage"] }
  ],
  "combat_spawns": {
    "player": [{ "row": 1, "col": 1 }, "... 8 total ..."],
    "enemy": [{ "row": 8, "col": 8 }, "... 8 total ..."]
  }
}
```

- `terrain`: same semantics as the current `ExplorationMapLayouts.GRIDS`
  entries (`-1` = gap, `0` = ground, `1..n` = height step).
- `mobs[].roster`: flat list of enemy-type ids (filenames from
  `data/models/world/stats/mob/`, without extension), ≤ 8 entries.
- `combat_spawns.player` / `.enemy`: always exactly 8 entries each, one per
  fixed slot.

This file lives at `res://data/models/world/exploration/maps/{x}_{y}.json`
and is the single source of truth for a map, consumed identically by both
exploration and combat.

## Phased delivery plan

1. **[Phase 1](phase-1-terrain-pipeline.md)** — JSON terrain pipeline +
   browser terrain editor. Replaces the hand-coded `GRIDS` dictionary; no
   combat changes yet.
2. **[Phase 2](phase-2-combat-unification.md)** — Combat unification: shared
   terrain, 8+8 spawn tiles, generic combat scene template, random
   spawn-placement service. Testable independently of mobs.
3. **[Phase 3](phase-3-mobs-and-encounters.md)** — Mob placement, enemy-type
   manifest, automatic encounter trigger, win/lose routing.

Each phase document describes its own scope, Godot-side changes, editor-side
changes, and the deliverable/acceptance criteria for that phase.
