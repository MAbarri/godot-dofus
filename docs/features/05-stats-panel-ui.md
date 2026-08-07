# 05 — Stats Panel UI

## What this covers
The bottom-left screen-anchored stats panel that shows the selected or
hovered pawn's name, health bar, shield points, AP, and MP — and the removal
of the old floating 3D label system it replaced.

---

## What was removed

The pawn `.tscn` previously had a `CharacterUI` Node3D subtree mounted above
the pawn's head in world space:
```
Character/CharacterUI/
  NameLabel   (Label3D)
  HealthLabel (Label3D)  — "35/35"
  ResourceLabel (Label3D) — "AP 8/15  MP 3/6"
```

This was entirely removed because:
- It cluttered the 3D view with text floating above every selected pawn
- It couldn't show shield (and adding more floating labels would make it worse)
- It required `show_pawn_stats(bool)` to be called from scattered locations
  to toggle visibility — fragile, and the visible/hidden state was hard to
  reason about

Also removed as part of this cleanup:
- `TacticsPawnHudService.update_character_health()` and `update_character_resources()`
- `TacticsPlayerService.toggle_enemy_stats()` and the `display_opponent_stats`
  flag on `TacticsParticipantResource`
- The `character_ui_name_label` `@onready` reference in `sprite.gd`
- The `pawn.show_pawn_stats(bool)` method from `pawn.gd`

---

## New stats panel

### Location and appearance
`%StatsPanel` in `data/modules/tactics/controls/controls.tscn` (unique name),
anchored to **bottom-left** (`anchors_preset = 3`), 252×160px.

Visual design:
- Dark semi-transparent rounded background (`StyleBoxFlat`, `corner_radius=8`,
  `bg_color = Color(0, 0, 0, 0.55)`)
- `NameLabel` — white, 16px
- `HealthRow` — green `ProgressBar` (fill + background `StyleBoxFlat`) + "35/35" text
- `ShieldLabel` — purple (`Color(0.72, 0.3, 1.0)`), hidden when `shield_current == 0`
- `ResourceLabel` — green tint (`Color(0.8, 0.95, 0.6)`), "AP 8/15  MP 3/6"

### Script: `data/modules/ui/stats_panel/stats_panel.gd`
```gdscript
func update_for_pawn(pawn: TacticsPawn) -> void:
    if not pawn or not pawn.is_alive():
        visible = false
        return
    visible = true
    name_label.text = pawn.stats.override_name if pawn.stats.override_name != "" else pawn.stats.expertise
    health_bar.max_value = pawn.stats.max_health
    health_bar.value     = pawn.stats.curr_health
    health_text.text     = "%d / %d" % [pawn.stats.curr_health, pawn.stats.max_health]
    shield_label.visible = pawn.res.shield_current > 0
    shield_label.text    = "+ %d Shield" % pawn.res.shield_current
    resource_label.text  = "AP  %d / %d     MP  %d / %d" % [
        pawn.res.ap_current, pawn.stats.ap_max,
        pawn.res.mp_current, pawn.stats.mp_max,
    ]
```

Pass `null` to hide the panel.

---

## Wiring: how the panel updates

### Signal path
`TacticsControlsResource` has a new signal `called_update_stats_preview`
connected to `TacticsControls.update_stats_preview(pawn)` in
`t_ctrl_serv.gd::setup()`.

`TacticsControlsResource.update_stats_preview(pawn)` emits this signal.
Any service that holds a `TacticsControlsResource` reference can call it.

### Baseline: selected pawn, live every frame
`turn.gd::handle_player_turn()` calls `controls.update_stats_preview(res.curr_pawn)`
every frame during the player's turn. This keeps AP/MP/health live-updating
as the pawn acts (moves, casts spells, takes damage).

### Hover overrides: show hovered pawn's stats
Two places in `selection.gd` call `controls.update_stats_preview(hovered)`,
firing after the baseline call in the same frame and thus overriding it:

1. `select_pawn()` — when hovering a pawn before selecting (stage 0)
2. `select_pawn_to_attack()` — when hovering a spell target (stage 6)

When hovering stops (mouse moves off pawn), the baseline call from `turn.gd`
takes over again automatically on the very next frame, reverting to the
caster's stats.

### Hidden during opponent's turn
`turn.gd::handle_opponent_turn()` calls `controls.update_stats_preview(null)`
at the start of each opponent turn, hiding the panel until the player's turn
resumes.

### Hidden during exploration/menus
`TacticsControls` (and thus `%StatsPanel`) is only instantiated during combat
(it's part of `controls.tscn` which is always in the scene, but the panel
is `visible = false` by default and only set visible when a pawn is provided).
Exploration mode never calls `update_stats_preview`, so the panel stays hidden.

---

## Orientation responsiveness
The panel's bottom-left anchor (`anchors_preset = 3`) means it stays in the
bottom-left corner regardless of orientation. In portrait mode the panel is
slightly closer to center-bottom (since the screen is narrower) but never
overlaps the bottom-center spell hotbar because the hotbar is centered and the
panel is pinned left. No special portrait/landscape handling needed.
