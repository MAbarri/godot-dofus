# Feature 09 — HUD Bar Restructure

## Overview

The bottom-bar HUD has been fully restructured into a single, always-visible
full-width bar with three clearly delineated sections. The old floating
`StatsPanel` (bottom-left) and separate `BottomBar` (SpellHotbar + Actions)
have been replaced by a unified `HUDBar`.

The bar is **always visible** — during combat, exploration, and even the initial
main-menu state. Content populates and empties based on mode/pawn selection,
but the frame itself never disappears.

---

## Layout

```
┌──────────────────────────────────────────────────────────────────┐
│  CharacterInfo (1/4)  │     SpellTable (2/4)      │ Actions (1/4) │
│  Name                 │  [S1][S2][S3][S4][S5][S6] │  [ Cancel  ]  │
│  HP ████░░ 35/35      │  [S7][S8][  ][  ][  ][  ] │  [ End Turn]  │
│  + 15 Shield          │                            │  [Surrender]  │
│  AP 15/15  MP 6/6     │                            │               │
└──────────────────────────────────────────────────────────────────┘
```

- **CharacterInfo** (`size_flags_stretch_ratio = 1`): name, HP bar, shield text,
  AP/MP text. Driven by `stats_panel.gd` (now extends this PanelContainer directly).
- **SpellTable** (`stretch_ratio = 2`): always-rendered `GridContainer` with
  `columns = 6`, always exactly 12 buttons (6×2). Spells fill from slot 0;
  remaining slots are empty disabled placeholders.
- **Actions** (`stretch_ratio = 1`): three vertically stacked `Button`s — **Cancel**,
  **End Turn**, **Surrender** (visual only, no logic). Height ~40 px each.

Total bar height: **148 px** (from `offset_top = -148` anchor).

---

## Mode switching — `set_hud_mode(is_exploration: bool)`

`main.gd` calls `tactics_controls.set_hud_mode()` at every mode transition:

| Event | Call |
|---|---|
| `load_combat_map()` | `set_hud_mode(false)` — combat mode |
| `load_exploration_map()` | `set_hud_mode(true)` — exploration mode |

**Combat mode**: normal turn-driven population (spell grid populated when a pawn
is selected and can act; character info shows live pawn data; Cancel/End Turn
enabled; Surrender visible but always disabled).

**Exploration mode**: all 12 spell slots are empty placeholders; CharacterInfo
shows `"—"` for all fields; action buttons show **"Btn1" / "Btn2" / "Btn3"**
(all disabled, content TBD).

---

## Always-visible behavior

Previously the entire bar was hidden during the opponent's turn and shown only
during the player's actionable stages. Now:

- `ui.gd::set_actions_menu_visibility()` is a **no-op** (bar visibility never toggled).
- `controls.gd::set_actions_menu_visibility()` drives **content state** only:
  - Actionable pawn → rebuild/refresh spell grid, enable Cancel + End Turn.
  - No actionable pawn → empty spell grid, disable buttons, clear character info.

---

## Surrender button

`%Surrender` exists in the scene and is wired to `_player_wants_to_surrender()`
in `controls.gd`, which is a stub (`pass`). It is always `disabled = true` until
logic is implemented. In exploration mode it shows as **"Btn3"**.

---

## Files changed

| File | Change |
|---|---|
| `data/modules/tactics/controls/controls.tscn` | Full rewrite — new HUDBar node tree |
| `data/modules/tactics/controls/controls.gd` | New `set_hud_mode()`, 12-slot grid, `clear_pawn()` call, Surrender stub |
| `data/models/view/control/tactics/service/ui.gd` | `set_actions_menu_visibility()` now a no-op |
| `data/modules/ui/stats_panel/stats_panel.gd` | Updated node paths (`%NameLabel` etc.), added `clear_pawn()` |
| `data/models/view/control/tactics/t_ctrl_res.gd` | Removed `Debug_next_turn` from `actions` dict |
| `data/main.gd` | Added `tactics_controls` `@onready`, calls `set_hud_mode()` on map transitions |
