class_name Stats
extends Node
## Placeholder script that essentially replicates the Pawn Expertise Model into its own self-contained Stats class. 
## 
## This class can be made into a Resource Save utility for instantiated characters, for instance. Alternatively, it could pull the appropriate data from a character save and write back to it as needed.

## Dictionary to store modifiers
var modifiers: Dictionary = {}
## Override name for the character
var override_name: String
## Expertise of the character
var expertise: String
## Current level of the character
var level: int = 1

#region Base Stats
## Movement Points (The radius the pawn can move)
var movement: int
## Jump height
var jump: int
## Maximum health
var max_health: int
## Current health
var curr_health: int
## Sprite path
var sprite: String
## Maximum Movement Points per turn
var mp_max: int
## Maximum Action Points per turn
var ap_max: int
## Spells available to this pawn (ordered as shown on the hotbar)
var spells: Array[SpellResource] = []
#endregion

#region Offensive Stats
## Attack power
var attack_power: int
## Attack range
var attack_range: int
#endregion

## Initialize stats from a StatsResource
func import_stats(stats: StatsResource) -> void:
	override_name = stats.override_name
	expertise = stats.expertise
	level = stats.level
	movement = stats.movement
	stats.set_jump()
	max_health = stats.max_health
	curr_health = max_health
	sprite = stats.sprite
	attack_power = stats.attack_power
	attack_range = stats.attack_range
	mp_max = stats.mp_max
	ap_max = stats.ap_max
	# Copy spell array so appended granted-spells don't mutate the shared StatsResource
	spells = stats.spells.duplicate()


## Layers equipped-item stat modifiers and granted spells on top of the base stats
## already loaded by [method import_stats].  Called by [Expertise._ready] immediately
## after [method import_stats] so the pawn enters combat with full equipment bonuses.
## [param inv_service] The session-wide [InventoryService] held on [code]main.gd[/code].
func apply_equipment(inv_service: InventoryService) -> void:
	inv_service.apply_equipment_to_stats(expertise.to_lower(), self)


func apply_progress(progress_service: ProgressService) -> void:
	var hero_id: String = expertise.strip_edges().to_lower()
	if hero_id == "":
		return
	progress_service.apply_to_stats(hero_id, self)


## Re-derives every stat from scratch: re-imports [param base_stats] then re-applies
## current equipment via [param inv_service].  Use this to reflect an equip/unequip
## change made mid-session on an already-spawned pawn (equipment changes are otherwise
## only applied once, at spawn time).
## Preserves [member curr_health] as a fraction of the (possibly changed) max_health
## rather than fully healing, so an equip change mid-combat doesn't act as a free heal.
func recompute(base_stats: StatsResource, inv_service: InventoryService) -> void:
	var health_fraction: float = 1.0
	if max_health > 0:
		health_fraction = float(curr_health) / float(max_health)
	import_stats(base_stats)
	apply_equipment(inv_service)
	var main: Node = get_tree().get_root().get_child(0) if get_tree() else null
	if main and main.get("progress_service") is ProgressService:
		apply_progress(main.progress_service)
	curr_health = clamp(roundi(max_health * health_fraction), 0, max_health)

## Applies a raw health delta (positive = heal, negative = damage).
## Does NOT route through shield -- use [method apply_damage] for
## incoming hits so shield is consumed first.
func apply_to_curr_health(new: int) -> void:
	print("Target initial health: ", curr_health, " - Applying: ", new)
	curr_health = clamp(curr_health + new, 0, max_health)
	print("Target final health: ", curr_health)


## Applies [param amount] points of incoming damage to the pawn, consuming
## the pawn's [member TacticsPawnResource.shield_current] before reducing
## health.  Always pass a positive value; the sign flip is handled internally.
## [param pawn_res] The target pawn's [TacticsPawnResource] (for shield access).
func apply_damage(amount: int, pawn_res: TacticsPawnResource) -> void:
	var remaining: int = amount
	if pawn_res.shield_current > 0:
		var absorbed: int = mini(pawn_res.shield_current, remaining)
		pawn_res.shield_current -= absorbed
		remaining -= absorbed
		print("Shield absorbed ", absorbed, " damage. Shield remaining: ", pawn_res.shield_current)
	if remaining > 0:
		apply_to_curr_health(-remaining)
