# 04 — Combat Resource & Spell System

## What this covers
The AP/MP resource system, the full spell system (SpellResource, 21 spells,
spell casting flow, AI heuristic), the shield mechanic, the dynamic spell
hotbar UI, and several pathfinding/movement bugfixes discovered during
implementation.

---

## AP/MP system (replaces binary can_move/can_attack)

### Core concept
Each pawn has two resource pools per turn:
- **MP** (Movement Points) — 1 MP spent per tile stepped. Pool size is per-class.
- **AP** (Action Points) — each spell costs `SpellResource.ap_cost` AP. Pool size is per-class.

A pawn's turn **never ends automatically** when resources run out. The player
must explicitly click **End Turn** (or the AI equivalent). This is enforced by:

```gdscript
# pawn.gd
func can_act() -> bool:
    return not res.turn_ended and is_alive()
```

`can_act()` is resource-agnostic — it only cares about `turn_ended` and
`is_alive()`. A depleted pawn (0 MP, AP too low for any spell) still shows
its hotbar until End Turn is clicked.

### Per-class values

| Class | MP | AP |
|---|---|---|
| Archer | 6 | 15 |
| Chemist | 5 | 12 |
| Cleric | 5 | 12 |
| Knight | 4 | 18 |
| Skeleton | 6 | 15 |
| Skeleton Captain | 4 | 14 |
| Skeleton Mage | 5 | 12 |

### State on `TacticsPawnResource`
```gdscript
var mp_current: int = 0
var ap_current: int = 0
var turn_ended: bool = false
var shield_current: int = 0        # see Shield mechanic below
var spell_casts: Dictionary = {}   # SpellResource → cast count this turn
```

`reset_turn(stats: Stats)` restores `mp_current`, `ap_current`, clears
`turn_ended`, zeroes `shield_current`, clears `spell_casts`.

### MP consumption
One MP is deducted per tile popped from `pathfinding_tilestack` in
`movement.gd::move_along_path()`. If `mp_current` hits 0 mid-path, the
remaining queued tiles are discarded (`pathfinding_tilestack.clear()`).

### Reachable-tile highlighting
`plyr_serv.gd::show_available_pawn_actions()` passes `p.res.mp_current`
(not `stats.movement`) to `process_surrounding_tiles()` and
`mark_reachable_tiles()`. This means the highlight shrinks dynamically as
the pawn moves across a turn.

---

## Pathfinding bugfixes

Two bugs were found and fixed during implementation:

### 1. Origin tile incorrectly highlighted as a move destination
**Root cause**: `mark_reachable_tiles()` had `or _is_root` in its condition,
forcibly marking the pawn's own tile as reachable regardless of `pf_distance`.
This caused the tile to visually glow and also silently consume 1 MP if clicked
(a "move" to where the pawn already stood).
**Fix** (`service.gd`): removed `or _is_root`. Condition is now simply:
```gdscript
_t.reachable = _has_dist and _reachable and _not_taken
```
`mark_attackable_tiles()` deliberately retains `or _is_root` for future
self-targeting abilities (e.g. self-healing).

### 2. Pathfinding tilestack included origin — pawn stopped one tile short
**Root cause**: `get_pathfinding_tilestack()` looped `while to:`, which also
processed the origin tile (not null, but `pf_root == null`), pushing the
pawn's own world position as the first stack entry. Movement then spent 1 MP
"stepping" from (0,0) to (0,0), leaving the pawn one tile short.
**Fix** (`service.gd`): changed `while to:` to `while to and to.pf_root:`,
stopping before the origin tile is processed.

---

## SpellResource

`data/models/world/spells/spell_res.gd`

```gdscript
enum TargetType { ENEMIES_ONLY, SELF_ONLY, SELF_AND_TEAM, EVERYONE }
enum EffectType { DAMAGE, HEAL, SHIELD }

@export var spell_name: String
@export_file("*.png") var icon: String
@export var ap_cost: int = 7
@export var min_range: int = 1
@export var max_range: int = 1
@export var requires_line_of_sight: bool = false  # stubbed
@export var target_type: TargetType
@export var effect_type: EffectType
@export var damage: int = 0
@export var life_steal_amount: int = 0  # caster heals by this much per hit
@export var heal_amount: int = 0
@export var shield_amount: int = 0
@export var max_casts_per_turn: int = 1
```

A spell does **exactly one thing** (Damage OR Heal OR Shield — mutually
exclusive via `effect_type`). Normal attacks use `max_casts_per_turn = 2`.

### Assigning to classes
`StatsResource.spells: Array[SpellResource]` — listed in hotbar order.
`Stats.spells` copies this array via `import_stats()`. All 7 classes have 3
spells wired in their `.tres` files.

### Cast tracking
```gdscript
# TacticsPawnResource
func can_cast_spell(spell: SpellResource) -> bool:
    return ap_current >= spell.ap_cost and get_spell_cast_count(spell) < spell.max_casts_per_turn

func spend_spell(spell: SpellResource) -> void:
    spell_casts[spell] = get_spell_cast_count(spell) + 1
    ap_current = max(0, ap_current - spell.ap_cost)
    pawn_attacked.emit()
```

---

## Shield mechanic

`TacticsPawnResource.shield_current` — absorbs incoming damage before health:

```gdscript
# Stats.gd
func apply_damage(amount: int, pawn_res: TacticsPawnResource) -> void:
    var remaining: int = amount
    if pawn_res.shield_current > 0:
        var absorbed: int = mini(pawn_res.shield_current, remaining)
        pawn_res.shield_current -= absorbed
        remaining -= absorbed
    if remaining > 0:
        apply_to_curr_health(-remaining)
```

Always use `stats.apply_damage(amount, pawn_res)` for incoming damage, never
`apply_to_curr_health(-amount)` directly (that bypasses shield).

Properties:
- Stacks additively (casting Shield again adds to existing pool)
- Does not decay over time
- Resets to 0 at turn start (`reset_turn()`)

---

## Spell casting flow (player)

Stage machine driven by `turn.gd`:

```
Pawn selected → STAGE_SHOW_ACTIONS (1)
  └─ plyr_serv.show_available_pawn_actions()
       shows hotbar + highlights reachable tiles (if MP > 0)
       → STAGE_SELECT_LOCATION (3)

Player clicks spell button in hotbar:
  └─ selection.player_wants_to_cast(spell)
       sets participant.selected_spell = spell
       → STAGE_DISPLAY_TARGETS (5)
  └─ plyr_serv.display_attackable_targets()
       BFS flood-fill up to spell.max_range
       mark_spell_targets() — highlights ALL in-range tiles
       → STAGE_SELECT_ATTACK_TARGET (6)

Player clicks a highlighted tile:
  └─ selection.select_pawn_to_attack()
       _is_valid_spell_target() — faction check at click time
       → STAGE_ATTACK (7)
  └─ participant_combat.attack_pawn(delta, true)
       calls pawn.cast_spell_on_pawn(target, spell, delta) each frame
       → STAGE_SHOW_ACTIONS (1) once animation resolves
```

Key design: `mark_spell_targets()` highlights **all tiles in range** (empty or
occupied) for visual display. The faction filter runs only at click-confirmation
time in `_is_valid_spell_target()`. This means the player can see the full
potential range even when no valid targets are currently in range.

### Self-only spells
`SELF_ONLY` spells skip the BFS entirely — only the caster's own tile is
marked attackable. The caster is always the target regardless of what tile is
clicked.

---

## AI spell selection heuristic

`oppnt_serv.gd::choose_pawn_to_attack()` — runs every opponent turn:

1. **Try every Damage spell** the pawn can afford. For each: BFS + mark,
   call `get_best_spell_target()` (lowest-HP alive enemy). Track the highest-
   damage affordable spell with a valid target.
2. **If a damage option exists**: select it, go to `STAGE_MOVE_PAWN`.
3. **Otherwise (no attackable enemy in range or no AP for Damage spells)**:
   try every Heal/Shield spell. For each: BFS + mark, call
   `get_best_spell_target()` (lowest HP% alive ally). Take the first hit.
4. **If a support option exists**: cast it.
5. **Otherwise**: `end_pawn_turn()` → `STAGE_SELECT_PAWN`.

After a cast resolves (participant `combat.gd`): always `end_pawn_turn()` →
`STAGE_SELECT_PAWN` (opponents always end after one cast).

---

## Dynamic spell hotbar UI

`controls.gd::_rebuild_spell_hotbar(pawn)` — builds one `Button` per spell:
- Icon (if `spell.icon` path exists and loads)
- Spell name as text
- Disabled if `not pawn.can_cast_spell(spell)`
- `btn.pressed.connect(_player_wants_to_cast.bind(spell))` — spell reference
  is bound into the Callable so each button knows its own spell

**Rebuild guard**: hotbar only rebuilds when `participant.curr_pawn` changes
(identity check: `caster != _hotbar_pawn`). On every other frame it calls
`_refresh_spell_hotbar_states(pawn)` to update disabled state only, without
destroying/recreating buttons. This prevents the `pressed` signal from being
dropped between the button being clicked and the signal firing.

**Hotbar never shows enemy spells**: `set_actions_menu_visibility(v, p)` in
`controls.gd` only rebuilds/refreshes the hotbar for `participant.curr_pawn`,
ignoring calls where `p == attackable_pawn` (hovered spell target).

`HotbarService.fill_unlocked_spells()` (after `remove_unavailable_spells`)
pours newly unlocked class spells into empty slots and keeps existing
assignments. `ensure_default()` still only fills a blank hero.

---

## Combat UX changes

### Auto-highlight on pawn selection
Selecting a pawn immediately highlights reachable tiles (no "Move" button
click needed). This was done by merging stage 1 (SHOW_ACTIONS) with stage 2
(SHOW_MOVEMENTS) in `plyr_serv.gd::show_available_pawn_actions()`.

### Removed: Move button
The "Move" button was removed from the `Actions` container in `controls.tscn`.
The `"Move"` entry was removed from `t_ctrl_res.gd`'s `actions` dict.
`player_wants_to_move()` was removed from `selection.gd`, `t_ctrl_serv.gd`,
and `controls.gd`.

### Renamed: Wait → End Turn
Node: `Wait` → `EndTurn`. Text: "Wait" → "End Turn". Method chain:
`player_wants_to_wait()` → `player_wants_to_end_turn()` throughout.

### Cancel behavior
- Cancel from move-mode (stage ≤ 4) → stage 0 (full deselect)
- Cancel from attack-mode (stage > 4) → stage 1 (back to action menu +
  re-highlight movement tiles if MP > 0)

---

## Bug fix: cast_spell_on_pawn() fires effect every frame (session 2)

**Bug:** Spell effects (damage, heal, shield) and AP spend were applied every
physics frame during the cast animation window (~45× per cast at 60 FPS).
A 2-AP spell on an 18-AP character drained all 18 AP in one cast.

**Root cause:** `TacticsPawnCombatService::cast_spell_on_pawn()` is called
every frame during `STAGE_ATTACK`. The condition to fire the effect only
checked `wait_delay > MIN_TIME_FOR_ATTACK / 4.0` — true for ~45 consecutive
frames until the animation completes.

**Fix:** Added `TacticsPawnResource.has_applied_spell_effect: bool` (default
`false`). Effect fires only when `not has_applied_spell_effect`, is immediately
set `true`, and reset to `false` when the animation finishes (return `true`).

**Files:** `pawn_res.gd` (new field), `pawn/service/combat.gd` (guard added).

**This guard is a hard constraint** — do not remove when refactoring
`cast_spell_on_pawn()`. See the `AGENTS.md` "Hard constraints" section.

---

## Spell icon import note (session 2)

**No `.gdignore` exists** in `assets/textures/ui/icons/spells/`. A `.gdignore`
was mistakenly added early in development and has since been removed. Godot
imports spell icon PNGs normally. If you add a new icon while the editor is
open, use **Project → Reload Current Project** or run headless:
`Godot --headless --path . --editor --quit`.
