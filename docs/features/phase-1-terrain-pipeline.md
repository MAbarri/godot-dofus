# Phase 1 — JSON Terrain Pipeline & Browser Terrain Editor

> See [context.md](context.md) for the full background, architecture
> investigation, and the overall unified map JSON schema.

## Scope

Establish the foundation the rest of the feature builds on: a data-driven,
file-based terrain format that Godot loads directly, and a browser tool to
paint that terrain. **No combat changes in this phase** — exploration mode
only, and only the `terrain` part of the unified schema (`mobs` and
`combat_spawns` are reserved fields for later phases, but should be emitted
as empty defaults so files are forward-compatible).

## Godot-side changes

### 1. Replace the static grid dictionary with per-file JSON loading

Currently `data/models/world/exploration/map_layouts.gd` hardcodes every
map's grid in a GDScript `static var GRIDS: Dictionary`. Replace this with:

- A new maps folder: `res://data/models/world/exploration/maps/`, one JSON
  file per map, named `{x}_{y}.json` (e.g. `0_0.json`, `1_-1.json`).
- `ExplorationMapLayouts.get_grid(map_coords: Vector2i) -> Variant` changes
  from a dictionary lookup to:
  1. Build the path `res://data/models/world/exploration/maps/%d_%d.json % [x, y]`.
  2. Return `null` if the file doesn't exist (same "map not defined" contract
     as today, callers already handle this).
  3. Otherwise read the file (`FileAccess.open` + `get_as_text()`), parse with
     `JSON.parse_string()`, and return the `terrain` field's 2D array (or the
     whole parsed dictionary — decide based on what Phase 2/3 need to reuse
     from the same parse; avoid parsing the file twice per map load).
- Keep `TILE_SIZE` and `HEIGHT_STEP` as GDScript constants (they're engine
  constraints, not per-map data — see context.md's hard constraint note).
- Migrate all 9 existing hand-coded grids (`(0,0)`, `(1,0)`, `(-1,0)`,
  `(0,-1)`, `(0,1)`, `(1,1)`, `(-1,-1)`, `(1,-1)`, `(-1,1)`) into
  `{x}_{y}.json` files with identical values, wrapped in the schema shape
  (`{"coords": {...}, "rows": 10, "cols": 10, "terrain": [...], "mobs": [], "combat_spawns": {"player": [], "enemy": []}}`).
  This is a pure data migration — visuals/behavior must be identical after.

### 2. No changes needed to `ProceduralTacticsArena`

`_generate_tiles()` already consumes whatever `ExplorationMapLayouts.get_grid()`
returns without caring where it came from — confirm this still holds once the
loader changes, but no code changes expected here in this phase.

### 3. Sanity check

After the refactor, run the project, load the exploration map at `(0,0)`
("Explore Map" button) and confirm the terrain renders identically to before
the refactor (same shape, same heights, same walkability).

## Browser editor (new `tools/map-editor/`)

A static HTML/CSS/JS page, no server or build step required (open the HTML
file directly, or serve statically).

### Features (this phase only)

- **Map settings panel**: rows, cols (regenerates the grid on change), map
  coordinates `x`/`y` (used for the exported filename).
- **Grid canvas**: one cell per tile, click/drag to paint.
- **Height brush**: numeric selector (0..N, no hardcoded upper limit), paints
  the selected height level onto clicked/dragged cells.
- **Gap/eraser tool**: sets a cell to `-1` (no tile).
- **Live color-coded preview**: color each cell by height level, using the
  same palette semantics as `ProceduralTacticsArena.FLOOR_COLORS` (darker at
  low elevation, lighter at higher levels; gaps rendered distinctly, e.g.
  transparent/hatched).
- **Export JSON**: writes the full schema from context.md, with `terrain`
  populated and `mobs: []`, `combat_spawns: {"player": [], "enemy": []}` as
  empty placeholders.
- **Import JSON**: loads an existing map file back in for editing
  (round-trip), ignoring/preserving the `mobs`/`combat_spawns` fields it
  doesn't yet edit (must not silently drop them from a re-exported file once
  Phase 2/3 add data there — round-trip must be lossless for fields this
  phase doesn't touch).

### Out of scope for this phase

- Combat mode toggle (Phase 2).
- Mob placement (Phase 3).
- Any enemy-type catalog/manifest (Phase 3).

## Deliverable / acceptance criteria

- [ ] All 9 existing exploration maps migrated to JSON files, game behaves
      identically to before the refactor.
- [ ] `map_layouts.gd`'s `GRIDS` static dictionary is removed (or reduced to
      just the constants, if kept for `TILE_SIZE`/`HEIGHT_STEP`).
- [ ] A new map can be drawn from scratch in the browser tool, exported, and
      dropped into `res://data/models/world/exploration/maps/` with **zero**
      Godot code changes required to see it in-game.
- [ ] Map dimensions other than 10×10 work correctly (e.g. a 6×14 map loads
      and renders with no errors).
- [ ] Re-importing an exported JSON into the editor reproduces the exact
      same grid (round-trip correctness).
