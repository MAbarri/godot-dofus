# 10 — Visual Improvements

## Status: PLANNED (not yet implemented)

This document is the implementation spec for six visual improvements reviewed
and approved after consultation with an external AI advisor. Improvements are
ordered by implementation batch — batch A is trivial resource edits, batch B is
trivial script edits, batch C is the medium-effort procedural arena changes.

---

## Renderer context / constraints

- **Godot 4.7.1, Forward Mobile renderer** (`renderer/rendering_method="mobile"`).
- SSAO, SSIL, SSR, SDFGI are **not supported** on Forward Mobile — do not attempt to enable them.
- Glow, Environment adjustment (color grading), Fog, and directional shadows **are** supported on Forward Mobile.
- The single global `WorldEnvironment` lives in `assets/scene/main.tscn` as `SubResource("Environment_bg")`. There is **no** `WorldEnvironment` in the individual arena scenes.

---

## Batch A — Trivial resource edits (items 1, 3, 6)

### Item 1 — Directional shadows (hard/light, mobile-tuned)

**Why:** Both arena `DirectionalLight3D` nodes have `shadow_enabled` unset (defaults `false`). No shadows = flat, depth-less look. Enabling with mobile-friendly settings gives immediate depth at minimal GPU cost.

**Files to change:**
- `assets/maps/exploration/arena/procedural_arena.tscn` — `DirectionalLight3D` node `"s"` (line 8)
- `assets/maps/level/arena/test_arena.tscn` — `DirectionalLight3D` node `"s"` (line 2827)

**Exact changes (both files, identical):**
```ini
shadow_enabled = true
directional_shadow_mode = 0        # SHADOW_ORTHOGONAL — cheapest, fine for small arenas
directional_shadow_max_distance = 30.0
shadow_blur = 0.5                  # lower = harder/cheaper edge vs default 1.0
```
Keep existing `light_indirect_energy = 0.0` and `light_volumetric_fog_energy = 0.0` unchanged.

**Verification:** Run combat or exploration map — tile/pawn shadows should be visible on the floor.

---

### Item 3 — Glow + Color Adjustment

**Why:** Glow makes bright spell VFX and UI highlights pop. Color adjustment adds a slight warmth/contrast pass that unifies the scene tonally (parchment background, fantasy color palette). Both confirmed supported on Forward Mobile.

**File to change:** `assets/scene/main.tscn` — `Environment_bg` sub-resource (currently lines 18-20).

**Exact properties to add:**
```ini
# Glow
glow_enabled = true
glow_intensity = 0.6
glow_bloom = 0.1
glow_blend_mode = 2                # GLOW_BLEND_MODE_ADDITIVE
glow_hdr_threshold = 1.0

# Color adjustment
adjustment_enabled = true
adjustment_brightness = 1.0
adjustment_contrast = 1.05
adjustment_saturation = 1.1
```

**Tuning guidance:**
- `glow_intensity` and `glow_bloom` are the most visible knobs — dial down if the scene looks overblown.
- `adjustment_saturation = 1.1` gives a subtle +10% color vividness — safe starting point.
- These are applied globally (all modes: menu, exploration, combat), which is intentional.

**Verification:** Run combat, cast a spell — the spell hit effects should have a subtle glow halo. Scene should look slightly warmer/more vivid overall.

---

### Item 6 — Subtle Fog

**Why:** Adds depth cueing — tiles/props far from the camera fade slightly into the background, making the arena feel embedded in a world rather than floating. Low density intentionally so gameplay-critical tiles/pawns are never obscured.

**File to change:** `assets/scene/main.tscn` — same `Environment_bg` sub-resource as item 3 (do both together).

**Exact properties to add:**
```ini
fog_enabled = true
fog_light_color = Color(0.55, 0.6, 0.65)   # cool neutral, complements warm parchment background
fog_density = 0.008                          # very subtle — depth cue only, not a thick haze
fog_sky_affect = 0.0                         # background_mode=COLOR, sky fog not applicable
```

**Verification:** Look at a large map from maximum zoom-out. Far edges of the arena should have a very faint cool haze. Close tiles should be completely clear.

---

## Batch B — Trivial script edit (item 2)

### Item 2 — Prop Rotation/Scale Randomization (nature_kit only, seeded)

**Why:** All `nature_kit` props (trees, rocks, etc.) are placed at 0° rotation with scale 1.0, making them look like identical clones. Grid-snapped `mini_arena` props (walls, borders, floors) are excluded — they need exact alignment.

**File to change:** `data/modules/tactics/level/arena/procedural_arena.gd`
**Function:** `_place_decorations_for_cell()` (lines 348-358)

**Current code:**
```gdscript
func _place_decorations_for_cell(parent_node: Node3D, entries: Array, world_position: Vector3) -> void:
    for entry: Dictionary in entries:
        var model_path: String = _resolve_decoration_model_path(entry)
        if not ResourceLoader.exists(model_path):
            push_error(...)
            continue
        var instance: Node3D = load(model_path).instantiate()
        instance.position = world_position
        instance.rotation.y = deg_to_rad(float(entry.get("rotation", 0)))
        parent_node.add_child(instance)
```

**New code:**
```gdscript
func _place_decorations_for_cell(parent_node: Node3D, entries: Array, world_position: Vector3) -> void:
    for entry: Dictionary in entries:
        var model_path: String = _resolve_decoration_model_path(entry)
        if not ResourceLoader.exists(model_path):
            push_error(...)
            continue
        var instance: Node3D = load(model_path).instantiate()
        instance.position = world_position
        var base_rot: float = deg_to_rad(float(entry.get("rotation", 0)))
        instance.rotation.y = base_rot

        # Randomize organic props only — mini_arena walls/floors must stay grid-aligned
        if entry.get("pack", DEFAULT_DECORATION_PACK) == "nature_kit":
            var rng: RandomNumberGenerator = RandomNumberGenerator.new()
            # Seed is deterministic per map + cell so reloads look identical
            rng.seed = hash(str(map_coords) + str(entry.get("row", 0)) + str(entry.get("col", 0)))
            instance.rotation.y = base_rot + deg_to_rad(rng.randf_range(-15.0, 15.0))
            instance.scale = Vector3.ONE * rng.randf_range(0.85, 1.15)

        parent_node.add_child(instance)
```

**Note on `rng.seed`:** uses `map_coords` (`@export var` on `ProceduralTacticsArena`) so different maps produce different variation, and the same map/cell always produces the same rotation/scale across reloads. The `hash()` of a string is deterministic in GDScript.

**Verification:** Load a map with `nature_kit` trees. Trees should have slight size and angle variation. Reload the map — variation should be identical (same seed). `mini_arena` walls/borders should be pixel-perfect aligned, no jitter.

---

## Batch C — Medium effort (items 4, 5)

### Item 4 — Textured Floor Default (floor.glb / floor-detail.glb overlay)

**Why:** Tiles currently use a flat solid-color `BoxMesh` floor (`FLOOR_COLORS` array). The Kenney Mini Arena kit already includes `floor.glb` and `floor-detail.glb` scaled to exactly 1m × 1m — same as one tile. Adding a GLB overlay on top of the existing structural box gives a textured, detailed surface without touching the box geometry (which still provides the structural "column fill" between tile height steps).

**Files to change:**
- `data/modules/tactics/level/arena/procedural_arena.gd`
  - `_attach_floor_meshes()` — add one new call per tile
  - New method `_make_textured_floor_overlay() -> Node3D`

**`_attach_floor_meshes()` — add one line per tile:**
```gdscript
func _attach_floor_meshes() -> void:
    for tile: TacticsTile in $Tiles.get_children():
        if tile.get_meta("has_custom_floor", false):
            continue
        var level: int = roundi(tile.position.y / ExplorationMapLayouts.HEIGHT_STEP)
        tile.add_child(_make_floor_mesh(level))           # unchanged — structural color box
        tile.add_child(_make_textured_floor_overlay())    # NEW — visual surface overlay
```

**New `_make_textured_floor_overlay()` method:**
```gdscript
## Adds a Kenney floor.glb or floor-detail.glb model as a visual surface overlay
## on top of the structural color box. Randomly alternates between the two variants
## (seeded by tile position so it is deterministic across reloads) for visual variety.
func _make_textured_floor_overlay() -> Node3D:
    var options: Array[String] = [
        "res://assets/models/kenney_mini_arena/floor.glb",
        "res://assets/models/kenney_mini_arena/floor-detail.glb",
    ]
    # Deterministic random selection: pick from options based on tile's world position
    # (tile.position is already set before _attach_floor_meshes() runs)
    # This is called per-tile, so we use a local rng seeded by tile index
    var overlay: Node3D = load(options[randi() % options.size()]).instantiate()
    overlay.name = "FloorOverlay"
    overlay.position = Vector3.ZERO  # sits at tile surface (parent tile's position)
    return overlay
```

**Determinism note:** The `_make_textured_floor_overlay()` call does not have direct access to the tile's map coordinates at this point (the for-loop iterates `TacticsTile` nodes). For full determinism, seed by the tile's `global_position` hash or pass a per-tile seed. Alternatively, accept that floor-type alternation is random each load (visual-only, non-gameplay). This is a low-stakes decision — flag at implementation time.

**`_add_arena_ground_plane()`:** Leave as flat color — it is a below-all-tiles safety net slab rarely visible directly; texturing it adds cost with no visible gain.

**Verification:** Load exploration map. Tile surfaces should show the Kenney floor texture/detail pattern instead of plain flat green. Height-step columns should still have the flat colored sides (unchanged).

---

### Item 5 — Outline/Toon Shader (all decorations, thin black)

**Why:** 2D `Sprite3D` pawns contrast with untextured low-poly GLB decoration models. A thin black outline on all 3D decorations visually unifies them — the outline reads as a "drawn" quality similar to the sprite art style.

**Technique:** Standard backface-expansion outline (also called "inverted hull"). Works via `next_pass` on the existing material — no changes to the models themselves. Fully mobile-compatible (it's just geometry, no screen-space passes).

**New file:** `data/shaders/outline.gdshader`

```glsl
// Inverted-hull outline shader.
// Applied as next_pass on all 3D decoration mesh surfaces.
// Renders only backfaces, expanded outward along vertex normals.
// Produces a clean black outline visible from all angles.
shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

uniform float outline_width : hint_range(0.0, 0.1) = 0.015;
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void vertex() {
    VERTEX += NORMAL * outline_width;
}

void fragment() {
    ALBEDO = outline_color.rgb;
    ALPHA = outline_color.a;
}
```

**Note on `outline_width = 0.015`:** at Kenney model scale (1m tile grid), 0.015 ≈ 1.5cm world-space expansion — visually equivalent to ~1-2px at typical gameplay zoom. Tune up for more prominent outlines.

**New helper method in `procedural_arena.gd`:**

```gdscript
## Loads the outline ShaderMaterial once and caches it for the lifetime of this arena.
## Must be called before _place_decorations_for_cell() iterates.
var _outline_material: ShaderMaterial = null

func _get_outline_material() -> ShaderMaterial:
    if _outline_material:
        return _outline_material
    var shader: Shader = load("res://data/shaders/outline.gdshader")
    _outline_material = ShaderMaterial.new()
    _outline_material.shader = shader
    return _outline_material


## Recursively applies the outline shader as next_pass on every MeshInstance3D
## surface within the given node subtree.
func _apply_outline(node: Node) -> void:
    if node is MeshInstance3D:
        var mesh_inst := node as MeshInstance3D
        for i: int in range(mesh_inst.get_surface_override_material_count()):
            var mat: Material = mesh_inst.get_active_material(i)
            if mat and not mat.next_pass:
                mat.next_pass = _get_outline_material()
        # If no surface overrides, use mesh's own material surfaces
        if mesh_inst.mesh:
            for i: int in range(mesh_inst.mesh.get_surface_count()):
                var mat: Material = mesh_inst.mesh.surface_get_material(i)
                if mat and not mat.next_pass:
                    mat.next_pass = _get_outline_material()
    for child: Node in node.get_children():
        _apply_outline(child)
```

**Changes to `_place_decorations_for_cell()`:** after `parent_node.add_child(instance)`, call:
```gdscript
_apply_outline(instance)
```

**Also applies to:** the `_make_textured_floor_overlay()` from item 4 — call `_apply_outline(overlay)` after instantiation.

**Known risk:** Kenney GLB models bake their materials directly into mesh surfaces. `get_active_material(i)` may return a resource shared across all instances of the same model — setting `next_pass` on a shared material mutates it globally (which is fine here since we want the outline on every instance anyway). However, if any model surface has a `null` material (some Kenney GLBs use vertex colors with no explicit material), `next_pass` cannot be set — the `if mat` guard handles this gracefully.

**Verification:** Load a map with walls/trees. All 3D decoration models should have a thin black border visible from all angles. Outline should not appear on the 3D floor tiles from the Kenney kit (unless they are placed as floor overlay instances, which also receive the outline — acceptable).

---

## File index for this feature

| File | Role | Status |
|---|---|---|
| `assets/maps/exploration/arena/procedural_arena.tscn` | Enable shadows on DirectionalLight3D | Not yet changed |
| `assets/maps/level/arena/test_arena.tscn` | Enable shadows on DirectionalLight3D | Not yet changed |
| `assets/scene/main.tscn` (`Environment_bg`) | Add glow, color adjustment, fog | Not yet changed |
| `data/modules/tactics/level/arena/procedural_arena.gd` | Prop randomization, floor overlay, outline apply | Not yet changed |
| `data/shaders/outline.gdshader` | New file — inverted-hull outline shader | Not yet created |
