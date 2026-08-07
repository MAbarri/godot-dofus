# 01 — Map Decorations & Asset Packs

## What this covers
The decoration system lets the map editor place 3D prop/floor models onto map
tiles. Two Kenney CC0 asset packs are integrated. The editor uses a paint-brush
workflow with a pack selector toggle.

---

## Decoration data model

Decorations live in the map JSON under the `"decorations"` array:

```json
{ "row": 3, "col": 4, "model": "wall", "rotation": 0, "layer": "prop", "pack": "mini_arena" }
```

| Field | Values | Notes |
|---|---|---|
| `model` | string id | matches the `id` field in `decoration_models.json` |
| `rotation` | 0, 90, 180, 270 | degrees, Y-axis |
| `layer` | `"floor"` or `"prop"` | floor replaces tile surface; prop stacks on top |
| `pack` | `"mini_arena"` or `"nature_kit"` | defaults to `"mini_arena"` if absent (backward compat) |

**Blocking / obstacles**: decorations have no physics collision of their own.
An obstacle is a decoration placed on a gap tile (`terrain = -1`): the tile
never exists, so nothing can walk there. This is the only mechanism for
blocking movement with a decoration.

---

## Asset packs

### Kenney Mini Arena (`"mini_arena"`)
- **22 models** in `assets/models/kenney_mini_arena/`
- Each model is natively 1×1 tile — designed exactly for this grid
- Shared texture atlas: `Textures/colormap.png`
- License: CC0

### Kenney Nature Kit (`"nature_kit"`)
- **329 models** in `assets/models/kenney_nature_kit/`
- NOT grid-uniform (organic shapes, varying sizes), but they simply anchor to
  the tile center — this is correct, not an error
- Self-contained textures baked into each `.glb` (no shared atlas)
- License: CC0
- Floor-category models: `ground_*`, `path_*`, `platform_*` prefixes (~39 entries)
- Everything else: `"prop"` category

### Preview icons for the editor
Icons live in `tools/map-editor/icons/decorations/`:
- Mini Arena: flat in that folder (e.g. `floor.png`)
- Nature Kit: in subfolder `nature_kit/` (e.g. `nature_kit/tree_default.png`)
- 7 nature-kit models had no preview in the downloaded pack — substituted with
  visually-similar sibling icons. See `decoration_models.json` for the exact
  substitution mapping.

### decoration_models.json manifest
`tools/map-editor/decoration_models.json` — 351 entries total (22 + 329).
Each entry:
```json
{ "id": "wall", "label": "Wall", "category": "prop", "pack": "mini_arena",
  "icon": "icons/decorations/wall.png" }
```
This file must be regenerated via a Python script if new models are added.

---

## Godot-side: ProceduralTacticsArena

`data/modules/tactics/level/arena/procedural_arena.gd`:

- `DECORATION_PACK_DIRS` — dict mapping pack name → `res://assets/models/...`
- `_resolve_decoration_model_path(entry)` — resolves via `entry.get("pack", DEFAULT_DECORATION_PACK)`
- `_place_decorations_for_cell(cell, decorations)` — instantiates the GLB scene
- `_attach_floor_meshes(tile)` — skips default colored-box floor on tiles that
  have a `layer="floor"` decoration (sets `has_custom_floor` meta on the tile)
- `show_mob_markers: @export bool` — set false in combat template so mob markers
  don't render during fights

**Backward compatibility**: entries without a `pack` field default to
`"mini_arena"` in both the Godot resolver and the JS `findDecorationModel(id, pack)`
helper in `app.js`.

---

## Browser editor UX

The map editor (`tools/map-editor/`) uses a **paint-brush** workflow:

1. Select a swatch from the Floor or Prop grid
2. Click/drag over map cells to paint — floor replaces any existing floor
   decoration, props stack unlimited per cell (but only once per drag stroke
   for the same cell, preventing duplicates)
3. Right-click or select the Eraser tool to remove all decorations from a cell

**Pack selector toggle**: "Mini Arena" / "Nature Kit" buttons above the swatch
grids filter which pack's models are shown. Current pack is stored in
`currentDecorationPack` state variable. Switching packs rebuilds the swatches
but doesn't affect already-painted cells.

**Rotation buttons**: a shared rotation value (`decorationToolRotation`) applies
to every paint stroke regardless of which spell is selected.

---

## Known limitations / future work
- Decorations have no health/destructibility — they're visual only
- No stacking limit for props (by design for now)
- Nature-kit models can visually overlap each other on adjacent tiles since they
  aren't grid-sized — this is expected behavior, not a bug
