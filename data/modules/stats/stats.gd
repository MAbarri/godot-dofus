class_name Stats
extends Node

var modifiers: Dictionary = {}
var override_name: String
var expertise: String
var level: int = 1

var movement: int
var base_max_health: int
var max_health: int
var curr_health: int
var sprite: String
var idle_sprite: String
var walk_sprite: String
var back_idle_sprite: String
var back_walk_sprite: String
var idle_frames: int
var idle_fps: float
var walk_frames: int
var walk_fps: float
var mp_max: int
var ap_max: int
var spells: Array[SpellResource] = []

var vitality: int
var strength: int
var agility: int
var intelligence: int
var wisdom: int

var resist_physical: float
var resist_earth: float
var resist_water: float
var resist_fire: float
var resist_air: float
var crit_rate: float
var crit_damage: float
var cast_range: int = 0
var power: int = 0


func import_stats(stats: StatsResource) -> void:
	override_name = stats.override_name
	expertise = stats.expertise
	level = stats.level
	movement = stats.movement
	base_max_health = stats.max_health
	sprite = stats.sprite
	idle_sprite = stats.idle_sprite
	walk_sprite = stats.walk_sprite
	back_idle_sprite = stats.back_idle_sprite
	back_walk_sprite = stats.back_walk_sprite
	idle_frames = stats.idle_frames
	idle_fps = stats.idle_fps
	walk_frames = stats.walk_frames
	walk_fps = stats.walk_fps
	mp_max = stats.mp_max
	ap_max = stats.ap_max
	spells = stats.spells.duplicate()
	vitality = stats.vitality
	strength = stats.strength
	agility = stats.agility
	intelligence = stats.intelligence
	wisdom = stats.wisdom
	resist_physical = stats.resist_physical
	resist_earth = stats.resist_earth
	resist_water = stats.resist_water
	resist_fire = stats.resist_fire
	resist_air = stats.resist_air
	crit_rate = stats.crit_rate
	crit_damage = stats.crit_damage
	cast_range = stats.cast_range
	power = stats.power
	_recalculate_derived()
	curr_health = max_health


func apply_equipment(inv_service: InventoryService) -> void:
	inv_service.apply_equipment_to_stats(expertise.to_lower(), self)
	_recalculate_derived()


func apply_progress(progress_service: ProgressService) -> void:
	var hero_id: String = expertise.strip_edges().to_lower()
	if hero_id == "":
		return
	progress_service.apply_to_stats(hero_id, self)
	_trim_locked_class_spells()
	_recalculate_derived()


func recompute(base_stats: StatsResource, inv_service: InventoryService) -> void:
	var old_max: int = max_health
	var old_curr: int = curr_health
	var health_fraction: float = 1.0
	if old_max > 0:
		health_fraction = float(mini(old_curr, old_max)) / float(old_max)
	var overheal: int = maxi(0, old_curr - old_max)
	import_stats(base_stats)
	var main: Node = get_tree().get_root().get_child(0) if get_tree() else null
	if main and main.get("progress_service") is ProgressService:
		apply_progress(main.progress_service)
	apply_equipment(inv_service)
	if overheal > 0:
		curr_health = max_health + overheal
	else:
		curr_health = clamp(roundi(max_health * health_fraction), 0, max_health)


func apply_to_curr_health(new: int) -> void:
	print("Target initial health: ", curr_health, " - Applying: ", new)
	if new >= 0:
		curr_health += new
	else:
		curr_health = maxi(0, curr_health + new)
	print("Target final health: ", curr_health)


func apply_damage(amount: int, pawn_res: TacticsPawnResource) -> void:
	var remaining: int = amount
	if pawn_res.shield_current > 0:
		var absorbed: int = mini(pawn_res.shield_current, remaining)
		pawn_res.shield_current -= absorbed
		remaining -= absorbed
		print("Shield absorbed ", absorbed, " damage. Shield remaining: ", pawn_res.shield_current)
	if remaining > 0:
		apply_to_curr_health(-remaining)


func get_display_name() -> String:
	var n: String = override_name.strip_edges()
	if n != "":
		return n
	n = expertise.strip_edges()
	if n != "":
		return n
	return "Unknown"


func _recalculate_derived() -> void:
	max_health = CombatFormula.max_health_from(base_max_health, vitality, level)


func _trim_locked_class_spells() -> void:
	var hero_id: String = expertise.strip_edges().to_lower()
	if hero_id == "":
		return
	var path: String = "res://data/models/world/stats/hero/%s.tres" % hero_id
	if not ResourceLoader.exists(path):
		return
	var base_stats: StatsResource = load(path) as StatsResource
	if base_stats == null:
		return
	var class_spells: Dictionary = {}
	for spell: SpellResource in base_stats.spells:
		if spell:
			class_spells[spell] = true
	var kept: Array[SpellResource] = []
	var class_index: int = 0
	for spell: SpellResource in spells:
		if spell == null:
			continue
		if class_spells.has(spell):
			if ProgressService.is_class_spell_unlocked(class_index, level):
				kept.append(spell)
			class_index += 1
		else:
			kept.append(spell)
	spells = kept
