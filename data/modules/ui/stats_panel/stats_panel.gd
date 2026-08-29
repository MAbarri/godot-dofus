extends Control

@onready var name_label: Label = %NameLabel
@onready var health_bar: ProgressBar = %HealthBar
@onready var health_text: Label = %HealthText
@onready var shield_label: Label = %ShieldLabel
@onready var resource_label: Label = %ResourceLabel
@onready var journal_log: RichTextLabel = %JournalLog
@onready var journal_scroll: ScrollContainer = %JournalScroll


func _ready() -> void:
	BattleJournal.listen(_refresh_journal)
	_refresh_journal()


func update_for_pawn(pawn: Variant = null) -> void:
	var valid: TacticsPawn = null
	if pawn != null and is_instance_valid(pawn) and pawn is TacticsPawn:
		valid = pawn
	if not valid or not valid.is_alive():
		clear_pawn()
		return
	name_label.text = "%s - lvl %d" % [valid.stats.get_display_name(), valid.stats.level]
	health_bar.max_value = valid.stats.max_health
	health_bar.value = valid.stats.curr_health
	health_text.text = "%d / %d" % [valid.stats.curr_health, valid.stats.max_health]
	if valid.res.shield_current > 0:
		shield_label.text = "+ %d Shield" % valid.res.shield_current
		shield_label.visible = true
	else:
		shield_label.visible = false
	resource_label.text = "AP  %d / %d     MP  %d / %d     VIT %d" % [
		valid.res.ap_current, valid.stats.ap_max,
		valid.res.mp_current, valid.stats.mp_max,
		valid.stats.vitality,
	]


func clear_pawn() -> void:
	name_label.text = "—"
	health_bar.max_value = 1
	health_bar.value = 0
	health_text.text = "—"
	shield_label.visible = false
	resource_label.text = "—"


func _refresh_journal() -> void:
	if journal_log == null:
		return
	journal_log.text = BattleJournal.text()
	call_deferred("_scroll_journal_top")


func _scroll_journal_top() -> void:
	if journal_scroll:
		journal_scroll.scroll_vertical = 0
	if journal_log:
		journal_log.scroll_to_line(0)
