# 02 — Mobile Responsive Layout

## What this covers
Portrait and landscape orientation support for the game window, a
debug orientation toggle, and the camera aspect-ratio fix that ensures the
full board width is always visible regardless of orientation.

---

## Project display settings (`project.godot`)

```ini
[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
```

- **`canvas_items` stretch**: UI Control nodes scale with the viewport. Anchors
  work correctly across all screen sizes and densities.
- **`expand` aspect**: the canvas grows to fill any aspect ratio without
  letterboxing or stretching. Portrait mode simply reveals more/less vertical
  space; nothing distorts.
- Base viewport `1280×720` is a design reference only — not a hard constraint.

---

## Camera framing fix (`camera.tscn`)

**Problem**: Godot's default `Camera3D.keep_aspect = KEEP_HEIGHT` means the
vertical FOV is fixed. In portrait orientation, the same FOV shows a *narrower*
horizontal slice of the board — the player sees less of the battlefield.

**Fix**: `Camera3D.keep_aspect = 1` (`KEEP_WIDTH`). Horizontal FOV is now fixed:
- Landscape: same board width as before, same visible area
- Portrait: same board width, more vertical ground visible above/below (bonus)

**FOV recalibration** after switching to `KEEP_WIDTH`:
- Old default FOV `30°` was vertical → equivalent horizontal at 16:9 = `~51°`
- `camera.tscn` now sets `fov = 51.0` to match the pre-change landscape view
- Zoom bounds in `camera.tres` updated: `min_zoom = 18.0`, `max_zoom = 97.0`
  (converted from the old vertical-FOV bounds 10°/65°)

---

## Orientation toggle (debug tool)

**Purpose**: simulate device rotation during development without needing a
physical mobile device or export build.

**Keyboard shortcut**: `Ctrl+O`
**Button**: "⟳ Orientation [Ctrl+O]" — persistent button anchored to
bottom-left corner of the screen, always visible (during menu, exploration,
and combat).

**Implementation** (`data/main.gd::_toggle_orientation()`):
```gdscript
func _toggle_orientation() -> void:
    var win: Window = get_window()
    var sz: Vector2i = win.size
    win.size = Vector2i(sz.y, sz.x)
```
Swaps width↔height. With `canvas_items` + `expand`, all anchored UI reflows
immediately on the next frame — no scene reload needed.

Input action: `debug_toggle_orientation` in `project.godot` (keycode 79 = O,
ctrl_pressed = true).

---

## UI anchoring conventions

All combat/exploration UI elements use anchor-based positioning so they stay
in the correct corner at any aspect ratio:

| Element | Anchor | Notes |
|---|---|---|
| `MapCoordsLabel` | Top-left (default 0) | Fixed pixel offset from corner — stable |
| `Compass` | Top-right (`anchors_preset=1`) | Fixed 90×90px box, stays in corner |
| `OutcomeLabel` | Proportional (`anchor_left=0.1`, `anchor_right=0.9`) | 80% of screen width, never overflows |
| `BottomBar` (spell hotbar + actions) | Full-width bottom (`anchors_preset=7`) | Reflows in portrait |
| `StatsPanel` | Bottom-left (`anchors_preset=3`) | Fixed 252×160px box, stays in corner |
| `DebugOrientationBtn` | Bottom-left | Always visible |

**Rule**: never use fixed pixel offsets without a corner anchor. Fixed size
boxes on corner anchors are fine (they stay in their corner); fixed pixel
positions relative to the screen center will break.

---

## Known limitations
- Actual device-rotation detection (OS `orientation_changed` signal or
  `DisplayServer.screen_get_orientation`) is not implemented — the game does
  not auto-rotate on a physical device. The `_toggle_orientation()` function
  is a manual simulation only.
- No Android/iOS export presets exist yet — no `screen/orientation = "sensor"`
  export setting. This needs to be created when setting up a real mobile build.
- Font sizes and widget sizes are fixed pixels and will not scale with
  high-DPI/retina displays. This is acceptable for the current development phase.
