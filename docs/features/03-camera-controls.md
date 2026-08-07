# 03 — Camera Controls

## What this covers
The exploration-mode compass widget (N/S/E/W orientation indicator), the
click-and-drag camera panning system that replaced edge-panning, the
orientation-aware zoom system (landscape gets more zoom than portrait), and
the spell-targeting zoom-out (camera pulls back when the player selects a
spell to cast).

---

## Compass widget

### Purpose
Shows the player which direction is "forward" after rotating the camera with
Q/E. Visible only during exploration mode.

### Location
Top-right corner of the screen, anchored via `anchors_preset=1` (top-right).
Node tree in `assets/scene/main.tscn` under `UI/Compass`.

### How it works
`data/modules/ui/compass/compass.gd`:
```gdscript
func _process(_delta: float) -> void:
    if t_pivot:
        dial.rotation_degrees = t_pivot.rotation_degrees.y
```
`t_pivot` is `TacticsCamera.t_pivot` (the horizontal-rotation pivot Node3D),
wired by `main.gd::_ready()`. The inner `Dial` Control rotates to match the
camera's live yaw — so whichever direction is "into the screen" drifts toward
the top of the widget.

**World axis convention** (from `tile_raycasting.gd`): North = −Z, East = +X.

### Wiring in `main.gd`
- Shown: `compass.visible = true` in `load_exploration_map()`
- Hidden: `compass.visible = false` in `unload_exploration()`
- `t_pivot` connected: `compass.t_pivot = tactics_camera.t_pivot` in `_ready()`

### Visual design
- Dark semi-transparent circle (`StyleBoxFlat`, `corner_radius=45`)
- `N` label: red (`Color(0.9, 0.18, 0.18)`)
- `E/S/W` labels: light grey
- Fixed `▲` pointer above the dial (doesn't rotate) — marks "this is forward"

---

## Click-and-drag camera panning

### Replaces
The old **edge-panning** system (mouse near screen edge → camera moves), which
was unintuitive and accidentally triggered constantly. Fully removed:
- `panning.gd`: `edge_pan()`, `is_cursor_near_edge()`, `get_mouse_panning_values()` all deleted
- `camera.tres`: `border_pan_px_threshold` and `mouse_pan_speed` removed

### New behavior
Hold **left mouse button** and drag to pan the camera. Dragging left moves the
camera right (scroll-gesture / "dragging a map" feel — direction is inverted).

### Key design constraint: click-vs-drag disambiguation
Left-click is also used for all gameplay actions (selecting pawns, clicking
move tiles, casting spells). The system must not pan when the player means to
click.

**Solution**: a pixel-distance threshold (`DRAG_THRESHOLD = 6.0` pixels).
- On LMB press: start tracking, `is_dragging = false`, `drag_travel = 0`
- Each `InputEventMouseMotion` while LMB held: accumulate `drag_travel`
- When `drag_travel >= 6.0`: set `is_dragging = true`, start accumulating `drag_delta`
- On LMB release:
  - If a real drag occurred: set `drag_just_ended = true`, clear `is_dragging`
  - If no drag (plain click): `drag_just_ended` stays false

### `drag_just_ended` — suppressing gameplay clicks after drag

`TacticsCameraResource.accept_pressed()` is a **static helper** that replaces
`Input.is_action_just_pressed("ui_accept")` everywhere in gameplay code:

```gdscript
static func accept_pressed() -> bool:
    if drag_just_ended:
        drag_just_ended = false  # consume — one frame only
        return false
    return Input.is_action_just_pressed("ui_accept")
```

This ensures that releasing LMB after a camera drag never accidentally selects
a pawn or confirms a move. All four `ui_accept` call sites in
`selection.gd` and `exploration_level.gd` use `accept_pressed()`.

### Static vars on `TacticsCameraResource`
All drag state lives as `static var` on the resource (accessible anywhere):

| Var | Type | Purpose |
|---|---|---|
| `is_dragging` | bool | true while actively dragging past threshold |
| `lmb_held` | bool | true from press to release, even before threshold |
| `drag_delta` | Vector2 | accumulated mouse-motion pixels each frame (consumed by `drag_pan()`) |
| `drag_travel` | float | total pixel distance since last press |
| `drag_just_ended` | bool | set on release after a real drag; consumed by `accept_pressed()` |
| `DRAG_THRESHOLD` | const float = 6.0 | minimum pixel travel to activate drag mode |
| `drag_pan_speed` | @export float = 0.015 | scales pixel delta into camera movement |

### Camera movement during drag
`panning.gd::drag_pan()` runs when `is_dragging == true` (in `t_cam_serv.gd`
process loop, replacing the old `elif is_cursor_near_edge()` branch):

```gdscript
func drag_pan(delta: float, camera: TacticsCamera) -> void:
    var raw: Vector2 = TacticsCameraResource.drag_delta
    TacticsCameraResource.drag_delta = Vector2.ZERO  # consume
    if raw == Vector2.ZERO: return
    # Inverted: drag left → camera moves right
    var h_val: float = -raw.x * res.drag_pan_speed
    var v_val: float =  raw.y * res.drag_pan_speed
    do_pan(h_val, v_val, delta, camera)
```

### Interaction with camera follow-target
`TacticsCameraResource.target` is normally set to the current pawn, making
the camera follow them. During a drag:
- `focus_on_target()` skips execution while `is_dragging == true`
- `move_camera()` bypasses the `res.target` guard while `is_dragging == true`

Once the drag ends, `focus_on_target()` resumes naturally (it's called every
frame unconditionally) — the camera smoothly returns to following the pawn.
No explicit "resume" logic needed.

### Tuning drag speed
Set `drag_pan_speed` in the Godot Inspector on the `TacticsCamera` resource
(`data/models/view/camera/tactics/camera.tres`). Higher = faster pan per
pixel of mouse movement. Default: `0.015`.

---

## Orientation-aware zoom

### Problem
The camera uses `keep_aspect = KEEP_WIDTH` (`camera.tscn`), which locks
**horizontal** FOV regardless of aspect ratio. In landscape (wide), the same
horizontal FOV produces a large vertical slice — the map looks more "zoomed out"
than in portrait. Portrait mode felt fine; landscape needed more zoom.

### Implementation

**`t_cam_res.gd`** — new fields added to the `#region Zoom` block:

| Field | Type | Value | Purpose |
|---|---|---|---|
| `base_fov` | `float` | captured at startup from `Camera3D.fov` (= `51.0`) | Immutable design-time reference |
| `LANDSCAPE_ZOOM_FACTOR` | `const float` | `0.5` | Multiplied with `base_fov` in landscape → FOV `25.5` |
| `is_portrait` | `static bool` | `true` (default) | Tracks last known orientation; static so any script can read it |

**`t_cam_serv.gd`** — `setup()` extended:
1. Captures `res.base_fov = cam_node.fov` (before any zoom state is written).
2. Calls `_apply_orientation_zoom(cam_node)` immediately at startup.
3. Connects `camera.get_tree().root.size_changed` → `_apply_orientation_zoom(cam_node)` so Ctrl+O orientation toggle (and eventual real device rotation) also fires it.

**`_apply_orientation_zoom(cam_node)` — private method in `t_cam_serv.gd`:**
```gdscript
func _apply_orientation_zoom(cam_node: Camera3D) -> void:
    var win_size: Vector2i = DisplayServer.window_get_size()
    var portrait: bool = win_size.y > win_size.x
    if portrait == TacticsCameraResource.is_portrait:
        return   # no orientation flip → don't disturb manual scroll-zoom
    TacticsCameraResource.is_portrait = portrait
    var fov: float = res.base_fov if portrait else res.base_fov * TacticsCameraResource.LANDSCAPE_ZOOM_FACTOR
    res.target_fov = fov
    res.current_fov = fov
    cam_node.fov = fov   # instant, no lerp — this is a baseline correction
```

**Key guard:** only fires when orientation actually flips. This prevents the
player's manual scroll-zoom from being reset on incidental window resizes that
don't change portrait↔landscape.

### Result
- Portrait: FOV `51.0` — unchanged from before.
- Landscape: FOV `25.5` (50% of `51.0`) — visibly more zoomed in.
- Scroll-zoom range (`min_zoom=18`, `max_zoom=97`) unchanged in both orientations.

### Tuning
Change `LANDSCAPE_ZOOM_FACTOR` in `t_cam_res.gd`. Values < 1.0 = more zoom.
`0.8` = subtle (20% more), `0.5` = strong (50% more, current default).

---

## Spell-targeting zoom-out

### Purpose
When the player selects a spell from the hotbar, the camera automatically
zooms out so they can see potential targets across the arena. When they cancel
or the spell resolves, the camera smoothly returns to the orientation baseline.

### Implementation

**`zoom.gd`** — two new methods on `TacticsCameraZoomService`:

```gdscript
## Zoom out by delta_fov FOV units (positive = wider), clamped to max_zoom.
func zoom_out_for_targeting(delta_fov: float) -> void:
    res.target_fov = clamp(res.target_fov + delta_fov, res.min_zoom, res.max_zoom)

## Restore target_fov to the orientation-correct baseline.
## Smooth lerp is handled by apply_zoom_smoothing() each frame.
func restore_baseline_zoom() -> void:
    var fov: float = res.base_fov if TacticsCameraResource.is_portrait \
        else res.base_fov * TacticsCameraResource.LANDSCAPE_ZOOM_FACTOR
    res.target_fov = fov
```

**Call sites:**

| File | Function | What it does |
|---|---|---|
| `selection.gd::player_wants_to_cast()` | `zoom_out_for_targeting(20.0)` | Zooms out when spell selected (stage → 5) |
| `selection.gd::player_wants_to_cancel()` | `restore_baseline_zoom()` | Restores zoom on cancel (only if was in stages 5+) |
| `combat.gd::_finish_cast()` | `restore_baseline_zoom()` | Restores zoom after spell resolves (both player and AI) |

The `was_targeting` guard in `player_wants_to_cancel()` checks `participant.stage > 4`
**before** mutating stage — so cancelling from a move stage (1–4) does not
trigger a spurious zoom restore.

### Zoom delta
`+20.0` FOV units on top of the current `target_fov`. Tunable in
`selection.gd::player_wants_to_cast()`. The smooth lerp is free — `apply_zoom_smoothing()`
runs every frame in `t_cam_serv.gd::process()` regardless.
