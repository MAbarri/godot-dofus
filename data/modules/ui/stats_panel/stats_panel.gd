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
func update_for_pawn(pawn: Variant = null) -> void:
	var valid: TacticsPawn = null
	if pawn != null and is_instance_valid(pawn) and pawn is TacticsPawn:
		valid = pawn
	if not valid or not valid.is_alive():
		clear_pawn()
		return

	var pawn_name: String = valid.stats.override_name if valid.stats.override_name != "" else valid.stats.expertise
	name_label.text = "%s  ·  Lv %d" % [pawn_name if pawn_name != "" else "Unknown", valid.stats.level]

	health_bar.max_value = valid.stats.max_health
	health_bar.value     = valid.stats.curr_health
	health_text.text     = "%d / %d" % [valid.stats.curr_health, valid.stats.max_health]

	if valid.res.shield_current > 0:
		shield_label.text    = "+ %d Shield" % valid.res.shield_current
		shield_label.visible = true
	else:
		shield_label.visible = false

	resource_label.text = "AP  %d / %d     MP  %d / %d" % [
		valid.res.ap_current,  valid.stats.ap_max,
		valid.res.mp_current,  valid.stats.mp_max,
	]


## Resets the section to its empty placeholder state (no pawn selected).
func clear_pawn() -> void:
	name_label.text      = "—"
	health_bar.max_value = 1
	health_bar.value     = 0
	health_text.text     = "—"
	shield_label.visible = false
	resource_label.text  = "—"
