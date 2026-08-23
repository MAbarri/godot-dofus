# 12 — Day/Night Cycle

## What this covers
The real-time day/night lighting system that runs during exploration: sun/moon
movement, sky/fog/ambient color gradients, night lanterns, water dimming, and
the Skip-Time debug button.

---

## Key files

```
data/modules/world/day_night_cycle.gd        — DayNightCycle node (all logic)
assets/scene/main.tscn                       — DayNightCycle node + SkipTimeBtn (UI)
data/modules/tactics/level/arena/procedural_arena.gd — get_shared_water_material()
data/modules/ui/lighting_tuner/lighting_tuner.gd     — LightingTuner (cycle pauses while open)
data/shaders/water.gdshader                  — has "night_amount" shader parameter
```

---

## How it works

`DayNightCycle` extends `Node`, is parented under `Main` in `main.tscn`, and
drives everything from a single normalized `time_of_day: float` (0.0–1.0,
starts at 0.38 ≈ late morning).

- **Day length**: 420 seconds per full cycle (`DAY_LENGTH`). `_process()`
  advances `time_of_day` every frame but only re-applies lighting every
  0.1s (`APPLY_INTERVAL`) as a perf guard.
- **Sun**: the first non-moon `DirectionalLight3D` found under `Main/World`
  is rotated per time of day (yaw = `time_of_day * 360 - 90°`; pitch follows
  a sine elevation curve; yaw flips +180° at night so the light comes from
  the other horizon). Sun color and energy are sampled from gradient curves.
- **Moon**: created at runtime as a child `DirectionalLight3D` named `"Moon"`
  (no shadows, specular 0.18, energy 0.78 × night factor, cool blue color).
- **Environment**: samples sky background color, ambient light color/energy
  and fog light color/energy from gradients onto the `WorldEnvironment`'s
  `Environment` resource (found via `get_parent().get_node_or_null("WorldEnvironment")`).
- **Lanterns**: every `OmniLight3D` in the scene-tree group
  `"night_tile_light"` fades in at dusk. Each light stores its authored
  brightness in meta `base_energy` (set by the arena from map JSON
  `lights[]` entries); the cycle multiplies it by a dusk factor.
- **Water**: sets the shared water `ShaderMaterial`'s `night_amount`
  parameter (retrieved via static `ProceduralTacticsArena.get_shared_water_material()`),
  making water darker/bluer at night.

### Time-of-day helpers

- `skip_forward(fraction = 0.125)` — advances time by a fraction of the full
  cycle (default ⅛ = 52.5 s). Wired to the floating **Skip Time** debug
  button (`SkipTimeBtn` in `main.tscn`, handler `main.gd::_on_skip_time_pressed()`).

### LightingTuner interaction

While the LightingTuner window (a visible `CanvasItem` named
`LightingTuner`) is open, `_process()` returns early — the author's manual
lighting edits are not fought over by the cycle.

---

## Map-authored night lights

Map JSON supports an optional top-level `lights` array:

```json
{ "row": 4, "col": 2, "elevation": 0.0, "color": "#ff9e4d", "energy": 3.0, "range": 7.0 }
```

The arena instantiates each entry as an `OmniLight3D` on that tile, adds it to
the `night_tile_light` group, stores `energy` in meta `base_energy`.
`elevation` is extra height in meters (may be negative). These lights are
invisible during the day and fade in/out with the cycle's dusk factor.

See `data/models/world/exploration/map_layouts.gd` header for the authoritative
map schema.

---

## Gotchas

- The moon is created in `_ready()` and parented to `World` if present,
  otherwise to the DayNightCycle node itself — don't hardcode assumptions
  about its parent when searching for lights (`_find_light()` skips any
  `DirectionalLight3D` named `"Moon"`).
- Gradient offsets/colors are hardcoded in `_ready()`. Changing the palette
  means editing those arrays, not resources.
- The cycle writes directly into the shared `Environment` resource
  (background color, ambient source/color/energy, fog) — anything else that
  mutates these at runtime will fight with it.
