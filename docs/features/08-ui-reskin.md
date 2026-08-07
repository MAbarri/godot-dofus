# Feature 08 — UI Reskin (Kenney Fantasy UI Borders)

## Overview

All in-game UI elements (buttons, panels, compass) have been reskinned using
**Kenney Fantasy UI Borders** (CC0 license — credit optional, commercial use allowed).

The reskin is driven by a single **global `Theme.tres`** assigned via
`project.godot`'s `[gui]` section, so every `Button` (including dynamically
created spell hotbar buttons) picks up the new style automatically with no
per-widget code changes.

---

## Asset source

```
downloaded-ressources/kenney_fantasy-ui-borders/
  PNG/Default/Transparent center/panel-transparent-center-000.png  → panel.png
  PNG/Default/Border/panel-border-000.png                          → border.png
  PNG/Default/Divider/divider-000.png                              → divider.png
  PNG/Default/Divider Fade/divider-fade-000.png                    → divider_fade.png
```

Copied to (and imported by Godot):
```
assets/textures/ui/kenney_fantasy_borders/
  panel.png           — transparent-center fill, white bracket-corner border
  border.png          — border-only (transparent fill), same corner motif
  divider.png         — horizontal section divider with bracket tab
  divider_fade.png    — horizontal divider with fading ends
```

**License:** Creative Commons Zero (CC0) — public domain.
Source: `downloaded-ressources/kenney_fantasy-ui-borders/License.txt`

---

## 9-slice margins

All textures use **10 px margins on all four sides**, confirmed by pixel
analysis of the alpha channel (corner motif occupies px 0–9 from each edge;
the repeating straight edge begins at px 10).

```gdscript
texture_margin_left   = 10.0
texture_margin_top    = 10.0
texture_margin_right  = 10.0
texture_margin_bottom = 10.0
```

---

## Files created / modified

| File | Change |
|---|---|
| `assets/textures/ui/kenney_fantasy_borders/*.png` | New — 4 imported textures |
| `assets/textures/ui/kenney_fantasy_borders/style_panel.tres` | New — StyleBoxTexture for panels |
| `assets/textures/ui/kenney_fantasy_borders/style_btn_normal.tres` | New — Button normal state |
| `assets/textures/ui/kenney_fantasy_borders/style_btn_hover.tres` | New — Button hover state |
| `assets/textures/ui/kenney_fantasy_borders/style_btn_pressed.tres` | New — Button pressed state (gold tint) |
| `assets/textures/ui/kenney_fantasy_borders/style_btn_disabled.tres` | New — Button disabled state (dimmed) |
| `data/models/view/ui/theme.tres` | New — global Theme resource |
| `project.godot` | Added `[gui] theme/custom` pointing to theme.tres |
| `data/modules/tactics/controls/controls.tscn` | StatsPanel background → StyleBoxTexture |
| `assets/scene/main.tscn` | Compass background → StyleBoxTexture |

---

## Global Theme

`data/models/view/ui/theme.tres` defines:

| Type | State | Style | Color modulate |
|---|---|---|---|
| `Button` | normal | `border.png` 9-slice | Blue-white `(0.63, 0.77, 1)` |
| `Button` | hover | `border.png` 9-slice | Pure white |
| `Button` | pressed | `border.png` 9-slice (slightly inset) | Gold `(0.88, 0.69, 0.17)` |
| `Button` | disabled | `border.png` 9-slice | Muted blue-gray @ 55% opacity |
| `Button` | focus | same as hover | — |
| `Panel` | panel | `panel.png` 9-slice | White @ 92% opacity |
| `PanelContainer` | panel | `panel.png` 9-slice | White @ 92% opacity |

Font colors are also set in the theme (not per-widget):
- Normal: `Color(0.88, 0.95, 1, 1)` — cool near-white
- Hover: `Color(1, 1, 1, 1)` — pure white
- Pressed: `Color(1, 0.93, 0.6, 1)` — warm gold
- Disabled: `Color(0.5, 0.55, 0.65, 0.7)` — muted gray

---

## Scope of this pass

This pass is a **pure visual reskin** of existing widgets — no new bar/pip
widgets were added. Known items deferred to a future pass:

- Shield and AP/MP are still text-only labels (no `ProgressBar`).
- No new font has been introduced — Godot's built-in default font is used.
- Divider assets were imported but not yet placed in any scene.

---

## Adding new themed widgets

Any new `Button`, `Panel`, or `PanelContainer` added to the scene tree will
automatically inherit the fantasy border style from the global theme — no
per-node setup needed.

To add the divider as a scene separator:
1. Add a `TextureRect` node.
2. Set `texture = res://assets/textures/ui/kenney_fantasy_borders/divider.png`
   (or `divider_fade.png`).
3. Set `stretch_mode = STRETCH_TILE` and size to the desired width × height.
