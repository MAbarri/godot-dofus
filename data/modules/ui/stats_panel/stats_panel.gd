extends Control
## Character info section of the HUDBar: shows name, health bar, shield, AP and MP
## for the currently selected or hovered pawn.
##
## Driven every frame by [method update_for_pawn]. Pass [code]null[/code] or call
## [method clear_pawn] to reset to the empty placeholder state.

@onready var name_label: Label       = %NameLabel
@onready var health_bar: ProgressBar = %HealthBar
@onready var health_text: Label      = %HealthText
@onready var shield_label: Label     = %ShieldLabel
@onready var resource_label: Label   = %ResourceLabel


## Shows the section populated with [param pawn]'s live data.
## Calling with [code]null[/code] or a dead pawn clears the section.
func update_for_pawn(pawn: TacticsPawn) -> void:
	if not pawn or not pawn.is_alive():
		clear_pawn()
		return

	# Name
	var pawn_name: String = pawn.stats.override_name if pawn.stats.override_name != "" else pawn.stats.expertise
	name_label.text = pawn_name if pawn_name != "" else "Unknown"

	# Health bar
	health_bar.max_value = pawn.stats.max_health
	health_bar.value     = pawn.stats.curr_health
	health_text.text     = "%d / %d" % [pawn.stats.curr_health, pawn.stats.max_health]

	# Shield (hidden when 0)
	if pawn.res.shield_current > 0:
		shield_label.text    = "+ %d Shield" % pawn.res.shield_current
		shield_label.visible = true
	else:
		shield_label.visible = false

	# AP / MP
	resource_label.text = "AP  %d / %d     MP  %d / %d" % [
		pawn.res.ap_current,  pawn.stats.ap_max,
		pawn.res.mp_current,  pawn.stats.mp_max,
	]


## Resets the section to its empty placeholder state (no pawn selected).
func clear_pawn() -> void:
	name_label.text      = "—"
	health_bar.max_value = 1
	health_bar.value     = 0
	health_text.text     = "—"
	shield_label.visible = false
	resource_label.text  = "—"
