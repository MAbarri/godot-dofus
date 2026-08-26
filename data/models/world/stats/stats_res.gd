class_name StatsResource
extends Resource
## The attributes of a game actor.

#region Properties
@export var override_name: String = ""
@export var expertise: String = ""

@export_category("Init")
@export_enum("Tank", "Flank", "Physical", "Distance", "Support") var strategy: int
@export var level: int = 1
@export var xp_reward: int = 0
@export_file("*.png") var sprite: String = "res://assets/textures/actor/"
@export_file("*.png") var idle_sprite: String = ""
@export_file("*.png") var walk_sprite: String = ""
@export_file("*.png") var back_idle_sprite: String = ""
@export_file("*.png") var back_walk_sprite: String = ""
@export_range(0, 60) var idle_frames: int = 0
@export_range(1.0, 30.0) var idle_fps: float = 8.0
@export_range(0, 60) var walk_frames: int = 0
@export_range(1.0, 30.0) var walk_fps: float = 10.0

#region Base Stats
@export_category("Base")
@export var movement: int = 3
@export var max_health: int = 5
@export var mp_max: int = 6
@export var ap_max: int = 15
@export var spells: Array[SpellResource] = []
#endregion

#region Attributes
@export_category("Attributes")
@export var vitality: int = 0
@export var strength: int = 0
@export var agility: int = 0
@export var intelligence: int = 0
@export var wisdom: int = 0
#endregion

#region Substats
@export_category("Substats")
@export_range(0.0, 100.0) var resist_physical: float = 0.0
@export_range(0.0, 100.0) var resist_earth: float = 0.0
@export_range(0.0, 100.0) var resist_water: float = 0.0
@export_range(0.0, 100.0) var resist_fire: float = 0.0
@export_range(0.0, 100.0) var resist_air: float = 0.0
@export_range(0.0, 100.0) var crit_rate: float = 10.0
@export_range(0.0, 500.0) var crit_damage: float = 50.0
@export var cast_range: int = 0
@export var power: int = 0
#endregion

#region Loot (mobs)
@export_category("Loot")
@export var loot_items: Array[ItemResource] = []
@export var loot_chances: Array[float] = []
#endregion


#region Methods
func get_display_name() -> String:
	var n: String = override_name.strip_edges()
	if n != "":
		return n
	n = expertise.strip_edges()
	if n != "":
		return n
	return "Unknown"


func roll_loot(rng: RandomNumberGenerator = null, chance_multiplier: float = 1.0) -> Array[ItemResource]:
	var gen: RandomNumberGenerator = rng
	if gen == null:
		gen = RandomNumberGenerator.new()
		gen.randomize()
	var result: Array[ItemResource] = []
	var n: int = mini(loot_items.size(), loot_chances.size())
	for i: int in n:
		var item: ItemResource = loot_items[i]
		if item == null:
			continue
		var chance: float = clampf(loot_chances[i] * chance_multiplier, 0.0, 100.0)
		if gen.randf() * 100.0 < chance:
			result.append(item)
	return result
#endregion
