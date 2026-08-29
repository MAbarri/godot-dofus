class_name Expertise
extends Node
## The expertise of a game actor.
##
## Assigns a set of stats to a pawn, 

## Resource containing initial stats for the actor
@export var starting_stats: StatsResource
## Array of initial skills for the actor
@export var starting_skills: Array[String]

## Node containing the actor's stats
@onready var stats: Stats = $Stats


func _ready() -> void:
	if not starting_stats:
		push_error("Expertise needs a StatsResource (Starting Stats) from /data/models/stats/") # Error if starting stats are not set
	stats.import_stats(starting_stats)
	var main: Node = get_tree().get_root().get_child(0)
	if main and main.get("progress_service") is ProgressService:
		stats.apply_progress(main.progress_service)
	if main and main.get("inventory_service") is InventoryService:
		stats.apply_equipment(main.inventory_service)
	stats.curr_health = stats.max_health
