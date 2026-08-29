extends Node
## A placeholder script that is meant to be replaced by your own level loader system

#region: --- Props ---
## The current instance of the TacticsLevel
var level_instance: TacticsLevel

## Shared party inventory service — loaded once at startup, held here so all
## subsystems can access it via [code]Main.inventory_service[/code] (or via the
## autoload alias once a save system exists).
var inventory_service: InventoryService = InventoryService.new()
var progress_service: ProgressService = ProgressService.new()
var hotbar_service: HotbarService = HotbarService.new()
var game_save: GameSaveService = GameSaveService.new()
var mob_encounter_service: MobEncounterService = MobEncounterService.new()

## The current instance of the ExplorationLevel
var exploration_instance: ExplorationLevel
## The (x, y) coordinates of the currently loaded exploration map
var exploration_coords: Vector2i = Vector2i.ZERO
var _story_cutscene_kind: String = ""
var _playthrough_active: bool = false
var _map_loading: bool = false
var _world_unlocked: bool = false
var _pending_mob_id: String = ""
var _pending_mob_cell: Vector2i = Vector2i(-1, -1)

const PALACE_COORDS: Vector2i = Vector2i(2, 0)
const GRAVEYARD_COORDS: Vector2i = Vector2i(-2, 0)
const GRAVEYARD_WAKE_PATH: String = "res://data/models/world/story/graveyard_wake.json"
const PALACE_REVERSI_PATH: String = "res://data/models/world/story/palace_reversi.json"
const WAR_BAND_LEVEL: int = 40
const DEBUG_PORTRAIT_PX: Vector2i = Vector2i(1290, 2796)
const DEBUG_LANDSCAPE_PX: Vector2i = Vector2i(2796, 1290)

## Reference to the World node
@onready var world: Node3D = $World
@onready var continue_btn: Button = $UI/MapSelector/Lower/Buttons/Continue
@onready var new_game_btn: Button = $UI/MapSelector/Lower/Buttons/NewGame
@onready var new_game_confirm: ColorRect = $UI/NewGameConfirm
@onready var skip_time_btn: Button = $UI/SkipTimeBtn
@onready var debug_orientation_btn: Button = $UI/DebugOrientationBtn
@onready var debug_lighting_btn: Button = $UI/DebugLightingBtn
@onready var debug_midgame_btn: Button = $UI/DebugMidgameBtn
@onready var day_night_cycle: DayNightCycle = $DayNightCycle
## Reference to the top-left map-coordinate label (exploration mode only)
@onready var map_coords_label: Label = $UI/MapCoordsLabel
## Reference to the center-screen victory/defeat feedback label
@onready var outcome_label: Label = $UI/OutcomeLabel
## Reference to the top-right compass widget (exploration mode only)
@onready var compass = $UI/Compass
@onready var minimap: ExplorationMinimap = $UI/Minimap
## Reference to the TacticsCamera node, used to wire the compass pivot
@onready var tactics_camera: TacticsCamera = $Camera/TacticsCamera
## Reference to the persistent TacticsControls HUD node
@onready var tactics_controls: TacticsControls = $TacticsControls
@onready var prelude: PreludePanel = $UI/PreludePanel
@onready var exploration_music: ExplorationMusic = $ExplorationMusic
@onready var map_loading: MapLoadingOverlay = $MapLoadingOverlay
#endregion

#region: --- Processing ---
## Called when the node enters the scene tree for the first time
func _ready() -> void:
	_apply_debug_device_resolution(true)
	call_deferred("_apply_debug_device_resolution", true)
	inventory_service.load_or_default()
	progress_service.load_or_default()
	inventory_service.progress_service = progress_service
	hotbar_service.load_or_default()
	_refresh_continue_button()
	if continue_btn.disabled:
		new_game_btn.grab_focus()
	else:
		continue_btn.grab_focus()
	new_game_confirm.visible = false
	compass.t_pivot = tactics_camera.t_pivot
	minimap.t_pivot = tactics_camera.t_pivot
	var hud: Control = tactics_controls.get_node_or_null("HUDBar") as Control
	if hud:
		hud.resized.connect(_reposition_debug_buttons)
	get_tree().root.size_changed.connect(_reposition_debug_buttons)
	get_tree().root.size_changed.connect(_scale_menu_ui)
	tactics_controls.visibility_changed.connect(_reposition_debug_buttons)
	debug_lighting_btn.pressed.connect(_on_debug_lighting_pressed)
	debug_midgame_btn.pressed.connect(_on_debug_midgame_pressed)
	tactics_controls.surrender_requested.connect(_on_surrender_requested)
	tactics_controls.visible = false
	_set_debug_chrome_visible(not _is_handheld())
	call_deferred("_reposition_debug_buttons")
	call_deferred("_scale_menu_ui")

## Handles global debug shortcuts (F9 = toggle orientation)
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle_orientation"):
		_toggle_orientation()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_snapshot_save()
#endregion

#region: --- Signals ---
func _on_continue_pressed() -> void:
	if not game_save.exists():
		return
	_playthrough_active = true
	_hide_menu()
	_apply_save(game_save.read_dict())
	_set_debug_chrome_visible(not _is_handheld())


func _on_new_game_pressed() -> void:
	new_game_confirm.visible = true
	var confirm_btn: Button = new_game_confirm.get_node("Center/Panel/Margin/Body/Actions/Confirm") as Button
	if confirm_btn:
		confirm_btn.grab_focus()


func _on_new_game_cancelled() -> void:
	new_game_confirm.visible = false
	_refresh_continue_button()
	if continue_btn.disabled:
		new_game_btn.grab_focus()
	else:
		continue_btn.grab_focus()


func _on_new_game_confirmed() -> void:
	new_game_confirm.visible = false
	_start_new_game()


func _on_settings_pressed() -> void:
	pass


func _on_credits_pressed() -> void:
	pass


func _on_start_story_pressed() -> void:
	_hide_menu()
	_story_cutscene_kind = "intro"
	prelude.play()
	_set_debug_chrome_visible(false)


func _on_prelude_finished() -> void:
	var kind: String = _story_cutscene_kind
	_story_cutscene_kind = ""
	match kind:
		"intro":
			load_exploration_map(Vector2i.ZERO)
			_playthrough_active = true
			_set_debug_chrome_visible(not _is_handheld())
		"palace":
			tactics_controls.visible = true
			if level_instance is CombatLevel:
				(level_instance as CombatLevel).finish_scripted_reversi()
		"wake":
			if exploration_instance:
				exploration_instance.input_locked = false
			tactics_controls.visible = true
			tactics_controls.set_hud_mode(true)
			_set_debug_chrome_visible(not _is_handheld())
			exploration_music.start()
		"debug_reversi":
			_restore_title_menu()


## Called when the current exploration map's leader walks onto a mob's tile.[br]
## The player roster is the saved party, except the palace fight which uses the Act 1 war-band.
##
## @param roster: The mob's enemy-type ids (e.g. ["skeleton", "skeleton_mage"])
## @param mob_id: Encounter id for defeat / respawn tracking (empty for NPC fights)
func _on_exploration_mob_encountered(roster: Array, mob_id: String = "") -> void:
	_pending_mob_id = mob_id
	_pending_mob_cell = mob_encounter_service.get_slot_cell(exploration_coords, mob_id)
	if _pending_mob_cell.x < 0 and exploration_instance:
		_pending_mob_cell = exploration_instance.get_leader_cell()
	_snapshot_save()
	var level_range: Vector2i = ExplorationMapLayouts.get_level_range(exploration_coords)
	var enemy_roster: Array[StatsResource] = []
	for entry: Variant in roster:
		var enemy_id: String = _roster_enemy_id(entry)
		if enemy_id == "":
			continue
		var path: String = "res://data/models/world/stats/mob/%s.tres" % enemy_id
		if ResourceLoader.exists(path):
			var base: StatsResource = load(path) as StatsResource
			var level: int = 0
			if entry is Dictionary:
				level = int(entry.get("level", 0))
			if level < 1:
				level = MobLevel.roll_level(level_range.x, level_range.y)
			enemy_roster.append(MobLevel.scaled_copy(base, level))
		else:
			push_error("main: unknown enemy type id '%s' in mob roster" % enemy_id)
	
	var is_palace: bool = exploration_coords == PALACE_COORDS
	var player_roster: Array[StatsResource] = _act1_palace_player_roster() if is_palace else _default_test_player_roster()
	load_combat_map(exploration_coords, player_roster, enemy_roster, is_palace)

## Called when the current exploration map requests a transition to a neighboring map
##
## @param map_delta: The (x, y) offset of the neighboring map to load
## @param entry_direction: The edge of the new map the leader should appear on
## @param edge_fraction: Normalised 0..1 fraction of where along the shared edge the
##   crossing happened; passed straight through to the new map for tile matching
func _on_exploration_transition_requested(map_delta: Vector2i, entry_direction: String, edge_fraction: float) -> void:
	var dest: Vector2i = exploration_coords + map_delta
	if not ExplorationMapLayouts.map_reachable(dest, _world_unlocked):
		return
	_snapshot_save()
	load_exploration_map(dest, entry_direction, edge_fraction)

## Called once a [CombatLevel] detects one side has no living pawns left.[br]
## Win -> marks the triggering mob defeated (half-day respawn), then returns near that tile.[br]
## Lose -> shows a brief "Defeat..." message, then reloads the exploration map at (0, 0).[br]
##
## @param player_won: Whether the player's team was the one left standing
func _on_combat_ended(player_won: bool) -> void:
	var palace_loss: bool = (not player_won) and level_instance is CombatLevel and (level_instance as CombatLevel).scripted_reversi
	var summary: Dictionary = {}
	if level_instance is CombatLevel:
		summary = (level_instance as CombatLevel).collect_battle_results(player_won, inventory_service, progress_service)
	tactics_controls.open_battle_results(summary)
	await tactics_controls.battle_results_closed
	var return_cell: Vector2i = _pending_mob_cell
	var defeated_id: String = _pending_mob_id
	_pending_mob_id = ""
	_pending_mob_cell = Vector2i(-1, -1)
	if player_won:
		if defeated_id != "":
			mob_encounter_service.mark_defeated(exploration_coords, defeated_id, day_night_cycle.world_time)
		await load_exploration_map(exploration_coords, "", 0.5, return_cell)
	elif palace_loss:
		_begin_graveyard_wake()
	else:
		await load_exploration_map(Vector2i.ZERO)
	_snapshot_save()


func _on_surrender_requested() -> void:
	if level_instance is CombatLevel:
		(level_instance as CombatLevel).surrender()
#endregion

#region: --- Methods ---
## Unloads the current level instance
func unload_level() -> void:
	if is_instance_valid(level_instance):
		level_instance.queue_free()
	level_instance = null
	day_night_cycle.frozen = false

## Loads a procedurally-generated combat map at the given coordinates, using the same
## terrain JSON as exploration (see [ExplorationMapLayouts]) and the map's
## [code]combat_spawns[/code] tile assignments (see [CombatSpawnService]).[br]
## Does nothing (and logs a debug message) if no map file exists at those coordinates.
##
## @param coords: The (x, y) coordinates of the map to fight on
## @param player_roster: The player team's units for this fight
## @param enemy_roster: The enemy team's units for this fight
func load_combat_map(coords: Vector2i, player_roster: Array[StatsResource], enemy_roster: Array[StatsResource], scripted_reversi: bool = false) -> void:
	var map_path: String = "%s%d_%d.json" % [ExplorationMapLayouts.MAPS_DIR, coords.x, coords.y]
	if not FileAccess.file_exists(map_path):
		DebugLog.debug_nospam("combat_missing_map", map_path) # No map at these coordinates -- ignore
		return
	
	unload_exploration() # Levels & exploration maps are mutually exclusive
	unload_level() # Unload the current level
	var template_path: String = "res://assets/maps/level/combat_level_template.tscn"
	var instance: CombatLevel = load(template_path).instantiate() # Load and instantiate the combat template
	instance.get_node("TacticsArena").map_coords = coords # Which map's terrain/spawns to use (set before entering the tree)
	instance.player_roster = player_roster
	instance.enemy_roster = enemy_roster
	instance.scripted_reversi = scripted_reversi
	instance.combat_ended.connect(_on_combat_ended) # Listen for the fight's outcome
	instance.story_cutscene_requested.connect(_on_combat_story_cutscene)
	level_instance = instance
	world.add_child(level_instance) # Add the new level to the World node
	$UI/MapSelector.visible = false # Hide the map selector UI
	tactics_controls.curr_pawn = null
	tactics_controls.set_hud_mode(false)
	tactics_controls.visible = true
	compass.visible = true
	_layout_header_ui()
	day_night_cycle.frozen = true
	day_night_cycle.refresh()
	exploration_music.stop()

## Unloads the current exploration map instance
func unload_exploration() -> void:
	if is_instance_valid(exploration_instance): # Check if the exploration instance is valid
		exploration_instance.queue_free() # Free the current exploration instance
	exploration_instance = null # Reset the exploration instance variable
	map_coords_label.visible = false
	compass.visible = false
	minimap.visible = false

## Loads the exploration map at the given coordinates -- clears existing level/exploration map in the process.[br]
## Does nothing (and logs a debug message) if no map file exists at those coordinates.[br][br]
## Called two ways:[br]
## - Directly (e.g. from a menu button), with no [param entry_direction] -- the leader appears on
##   the map's "spawn_default" tile.[br]
## - From a border transition, with an [param entry_direction] and [param edge_fraction] -- the
##   leader appears on the best-matching tile along that edge (fraction-based, map-size independent).
##
## @param coords: The (x, y) coordinates of the map to load
## @param entry_direction: Which edge of the new map the leader is entering from (empty = use spawn_default)
## @param edge_fraction: Normalised 0..1 fraction of where along the shared edge the crossing happened
func load_exploration_map(coords: Vector2i, entry_direction: String = "", edge_fraction: float = 0.5, spawn_cell: Vector2i = Vector2i(-1, -1), with_loading: bool = true) -> void:
	var map_path: String = "%s%d_%d.json" % [ExplorationMapLayouts.MAPS_DIR, coords.x, coords.y]
	if not FileAccess.file_exists(map_path):
		DebugLog.debug_nospam("exploration_missing_map", map_path) # No map at these coordinates -- ignore the transition
		return
	if _map_loading:
		return
	var show_loading: bool = with_loading and map_loading != null
	if show_loading:
		_map_loading = true
		if exploration_instance:
			exploration_instance.input_locked = true
		await map_loading.present()
		map_loading.set_progress(0.35, 0.15)
		await get_tree().create_timer(0.2).timeout
	unload_level() # Levels & exploration maps are mutually exclusive
	if show_loading:
		map_loading.set_progress(0.55, 0.08)
	unload_exploration() # Unload the current exploration map
	exploration_coords = coords
	var template_path: String = "res://assets/maps/exploration/exploration_level_template.tscn"
	exploration_instance = load(template_path).instantiate()
	if show_loading:
		map_loading.set_progress(0.75, 0.08)
	var arena_node: ProceduralTacticsArena = exploration_instance.get_node("TacticsArena") as ProceduralTacticsArena
	arena_node.map_coords = coords
	arena_node.mob_encounter_service = mob_encounter_service
	arena_node.encounter_world_time = day_night_cycle.world_time
	exploration_instance.initial_entry_direction = entry_direction # Tell it which edge to enter from (if any)
	exploration_instance.initial_edge_fraction = edge_fraction
	exploration_instance.initial_spawn_cell = spawn_cell
	exploration_instance.hud = tactics_controls # Wire HUD so UI clicks don't reach the 3D map
	exploration_instance.transition_requested.connect(_on_exploration_transition_requested) # Listen for further transitions
	exploration_instance.mob_encountered.connect(_on_exploration_mob_encountered) # Listen for mob encounters
	exploration_instance.leader_ready.connect(_on_exploration_leader_ready)
	world.add_child(exploration_instance) # Add the new map to the World node
	if show_loading:
		map_loading.set_progress(0.92, 0.08)
	$UI/MapSelector.visible = false # Hide the map selector UI
	map_coords_label.text = "Map  (%d, %d)" % [coords.x, coords.y]
	map_coords_label.visible = true
	compass.visible = true
	minimap.visible = true
	minimap.refresh(coords, _world_unlocked)
	tactics_controls.set_hud_mode(true)
	tactics_controls.visible = true
	day_night_cycle.frozen = false
	day_night_cycle.refresh()
	exploration_music.start()
	if show_loading:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		await map_loading.dismiss()
		_map_loading = false


## Returns the player team used everywhere combat can be triggered.[br]
## Reads from [code]data/models/world/stats/player_roster.json[/code] if it exists
## (editable in the browser Characters Editor).  Falls back to Rhovan
## ([code]knight[/code]) if the file is absent or unreadable.[br]
## [returns] Ordered list of StatsResource for the player team
func _default_test_player_roster() -> Array[StatsResource]:
	const ROSTER_PATH: String = "res://data/models/world/stats/player_roster.json"
	const FALLBACK: Array[String] = ["knight"]

	var ids: Array[String] = []

	if FileAccess.file_exists(ROSTER_PATH):
		var file: FileAccess = FileAccess.open(ROSTER_PATH, FileAccess.READ)
		if file:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if parsed is Dictionary and parsed.has("heroes") and parsed["heroes"] is Array:
				for id: Variant in parsed["heroes"]:
					if id is String:
						ids.append(id)

	if ids.is_empty():
		ids.assign(FALLBACK)

	var roster: Array[StatsResource] = []
	for id: String in ids:
		var path: String = "res://data/models/world/stats/hero/%s.tres" % id
		if ResourceLoader.exists(path):
			roster.append(load(path))
		else:
			push_warning("main: player_roster.json references unknown hero '%s' — skipping" % id)

	if roster.is_empty():
		push_error("main: player roster is empty after loading — check player_roster.json")

	return roster


func _act1_palace_player_roster() -> Array[StatsResource]:
	var roster: Array[StatsResource] = []
	var knight: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	var soldier: StatsResource = load("res://data/models/world/stats/mob/kingsoldier.tres")
	var guard: StatsResource = load("res://data/models/world/stats/mob/skeleton_cpn.tres")
	var archer: StatsResource = load("res://data/models/world/stats/mob/skeleton.tres")
	if knight:
		roster.append(knight)
	if soldier:
		roster.append(MobLevel.scaled_copy(soldier, WAR_BAND_LEVEL))
		roster.append(MobLevel.scaled_copy(soldier, WAR_BAND_LEVEL))
		roster.append(MobLevel.scaled_copy(soldier, WAR_BAND_LEVEL))
	if guard:
		roster.append(MobLevel.scaled_copy(guard, WAR_BAND_LEVEL))
		roster.append(MobLevel.scaled_copy(guard, WAR_BAND_LEVEL))
	if archer:
		roster.append(MobLevel.scaled_copy(archer, WAR_BAND_LEVEL))
		roster.append(MobLevel.scaled_copy(archer, WAR_BAND_LEVEL))
	return roster


func _roster_enemy_id(entry: Variant) -> String:
	if entry is Dictionary:
		return str(entry.get("id", "")).strip_edges()
	return str(entry).strip_edges()


func _on_combat_story_cutscene(beats_path: String) -> void:
	_story_cutscene_kind = "palace"
	tactics_controls.visible = false
	prelude.play(beats_path)


func _begin_graveyard_wake() -> void:
	_world_unlocked = true
	progress_service.set_hero_progress("knight", 1, 0)
	var spawn: Vector2i = _graveyard_spawn_cell()
	_story_cutscene_kind = "wake"
	load_exploration_map(GRAVEYARD_COORDS, "", 0.5, spawn, false)
	if exploration_instance:
		exploration_instance.input_locked = true
	tactics_controls.visible = false
	_set_debug_chrome_visible(false)
	exploration_music.stop()
	prelude.play(GRAVEYARD_WAKE_PATH)


func _graveyard_spawn_cell() -> Vector2i:
	var border: Vector2i = ExplorationMapLayouts.first_decoration_cell(GRAVEYARD_COORDS, "grave-border")
	if border.x < 0:
		return Vector2i(-1, -1)
	return ExplorationMapLayouts.first_walkable_neighbor(GRAVEYARD_COORDS, border)


func _on_debug_reversi_pressed() -> void:
	_hide_menu()
	_story_cutscene_kind = "debug_reversi"
	_set_debug_chrome_visible(false)
	prelude.play(PALACE_REVERSI_PATH)


func _on_debug_midgame_pressed() -> void:
	var from_menu: bool = $UI/MapSelector.visible
	_apply_debug_midgame_kit()
	if from_menu:
		_world_unlocked = true
		_playthrough_active = true
		_hide_menu()
		await load_exploration_map(Vector2i.ZERO)
	_set_debug_chrome_visible(not _is_handheld())
	if tactics_controls:
		var inv_panel: InventoryPanel = tactics_controls.get_node_or_null("InventoryPanel") as InventoryPanel
		if inv_panel and inv_panel.visible:
			inv_panel.refresh()
	_snapshot_save()


func _apply_debug_midgame_kit() -> void:
	progress_service.set_hero_progress("knight", 28, 0, {
		"vitality": 28,
		"strength": 32,
		"agility": 18,
		"intelligence": 10,
		"wisdom": 12,
	})
	inventory_service.apply_debug_midgame()
	hotbar_service.clear_all()
	var knight: StatsResource = load("res://data/models/world/stats/hero/knight.tres") as StatsResource
	if knight:
		var spells: Array[SpellResource] = ProgressService.unlocked_class_spells(knight.spells, 28)
		hotbar_service.ensure_default("knight", spells, inventory_service.get_available_consumables())


func _restore_title_menu() -> void:
	$UI/MapSelector.visible = true
	_set_debug_chrome_visible(not _is_handheld())
	_refresh_continue_button()
	if continue_btn.disabled:
		new_game_btn.grab_focus()
	else:
		continue_btn.grab_focus()


func _hide_menu() -> void:
	$UI/MapSelector.visible = false
	new_game_confirm.visible = false
	tactics_controls.visible = false
	map_coords_label.visible = false
	compass.visible = false
	minimap.visible = false


func _refresh_continue_button() -> void:
	continue_btn.disabled = not game_save.exists()


func _start_new_game() -> void:
	game_save.delete()
	_playthrough_active = false
	_world_unlocked = false
	_pending_mob_id = ""
	_pending_mob_cell = Vector2i(-1, -1)
	mob_encounter_service.clear()
	day_night_cycle.set_world_time(0.38)
	progress_service.apply_new_game()
	inventory_service.apply_new_game()
	hotbar_service.clear_all()
	var knight: StatsResource = load("res://data/models/world/stats/hero/knight.tres") as StatsResource
	if knight:
		var spells: Array[SpellResource] = ProgressService.unlocked_class_spells(knight.spells, 45)
		hotbar_service.ensure_default("knight", spells, inventory_service.get_available_consumables())
	_refresh_continue_button()
	_on_start_story_pressed()


func _apply_save(data: Dictionary) -> void:
	if data.is_empty():
		return
	var progress_data: Variant = data.get("progress", {})
	if progress_data is Dictionary:
		progress_service.apply_dict(progress_data)
		progress_service.save()
	var inventory_data: Variant = data.get("inventory", {})
	if inventory_data is Dictionary:
		inventory_service.apply_dict(inventory_data)
		inventory_service.save()
	var hotbar_data: Variant = data.get("hotbar", {})
	if hotbar_data is Dictionary:
		hotbar_service.apply_dict(hotbar_data)
		hotbar_service.save()
	var encounters: Variant = data.get("mob_encounters", {})
	if encounters is Dictionary:
		mob_encounter_service.apply_dict(encounters)
	else:
		mob_encounter_service.clear()
	if data.has("world_time"):
		day_night_cycle.set_world_time(float(data.get("world_time", 0.38)))
	elif data.has("time_of_day"):
		day_night_cycle.set_time(float(data.get("time_of_day", 0.38)))
	var coords: Vector2i = Vector2i(int(data.get("map_x", 0)), int(data.get("map_y", 0)))
	var spawn: Vector2i = Vector2i(int(data.get("spawn_row", -1)), int(data.get("spawn_col", -1)))
	if not ExplorationMapLayouts.map_exists(coords):
		coords = Vector2i.ZERO
		spawn = Vector2i(-1, -1)
	if data.has("world_unlocked"):
		_world_unlocked = bool(data.get("world_unlocked", false))
	else:
		_world_unlocked = not ExplorationMapLayouts.map_reachable(coords, false)
	load_exploration_map(coords, "", 0.5, spawn)


func _snapshot_save() -> void:
	if not _playthrough_active:
		return
	var spawn: Vector2i = Vector2i(-1, -1)
	if exploration_instance:
		spawn = exploration_instance.get_leader_cell()
	game_save.write_dict({
		"map_x": exploration_coords.x,
		"map_y": exploration_coords.y,
		"spawn_row": spawn.x,
		"spawn_col": spawn.y,
		"time_of_day": day_night_cycle.time_of_day,
		"world_time": day_night_cycle.world_time,
		"world_unlocked": _world_unlocked,
		"mob_encounters": mob_encounter_service.to_dict(),
		"progress": progress_service.to_dict(),
		"inventory": inventory_service.to_dict(),
		"hotbar": hotbar_service.to_dict(),
	})
	_refresh_continue_button()


func _on_exploration_leader_ready() -> void:
	_playthrough_active = true
	_snapshot_save()


func _on_toggle_orientation_pressed() -> void:
	_toggle_orientation()


func _on_skip_time_pressed() -> void:
	day_night_cycle.skip_forward()


func _on_debug_lighting_pressed() -> void:
	tactics_controls.toggle_lighting_tuner()


func _is_handheld() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("ios") or OS.has_feature("android")


func _set_debug_chrome_visible(show: bool) -> void:
	debug_orientation_btn.visible = show
	skip_time_btn.visible = show
	debug_lighting_btn.visible = show
	debug_midgame_btn.visible = show
	var menu_mid: Button = $UI/MapSelector/Lower/Buttons/DebugMidgame as Button
	if menu_mid:
		menu_mid.visible = not _is_handheld()


func _reposition_debug_buttons() -> void:
	var hud_h: float = 0.0
	if tactics_controls.visible:
		var hud: Control = tactics_controls.get_node_or_null("HUDBar") as Control
		if hud:
			hud_h = hud.size.y
	var layout_h: float = float(TacticsControls.layout_size().y)
	var screen_h: float = float(DisplayServer.window_get_size().y)
	var px: float = layout_h / maxf(screen_h, 1.0)
	const GAP := 8.0
	const BTN_H := 32.0
	const STACK := 4.0
	var gap: float = GAP * px
	var btn_h: float = BTN_H * px
	var stack: float = STACK * px
	debug_orientation_btn.offset_bottom = -(hud_h + gap)
	debug_orientation_btn.offset_top = debug_orientation_btn.offset_bottom - btn_h
	skip_time_btn.offset_bottom = debug_orientation_btn.offset_top - stack
	skip_time_btn.offset_top = skip_time_btn.offset_bottom - btn_h
	debug_lighting_btn.offset_bottom = skip_time_btn.offset_top - stack
	debug_lighting_btn.offset_top = debug_lighting_btn.offset_bottom - btn_h
	debug_midgame_btn.offset_bottom = debug_lighting_btn.offset_top - stack
	debug_midgame_btn.offset_top = debug_midgame_btn.offset_bottom - btn_h


func _scale_menu_ui() -> void:
	var logo: TextureRect = $UI/MapSelector/Logo as TextureRect
	if logo:
		var pad: float = 56.0 if TacticsControls.is_portrait_layout() else 28.0
		logo.offset_left = pad
		logo.offset_top = pad
		logo.offset_right = -pad
		logo.offset_bottom = -12.0
	var buttons: Node = $UI/MapSelector/Lower/Buttons
	if buttons is VBoxContainer:
		(buttons as VBoxContainer).add_theme_constant_override("separation", TacticsControls.ui_font(10))
	for child: Node in buttons.get_children():
		if child is Button:
			var btn: Button = child
			btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(18))
			btn.custom_minimum_size = TacticsControls.ui_size(Vector2(280, 52))
			btn.add_theme_constant_override("icon_max_width", TacticsControls.ui_font(40))
	outcome_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(56))
	var title: Label = new_game_confirm.get_node_or_null("Center/Panel/Margin/Body/Title") as Label
	if title:
		title.add_theme_font_size_override("font_size", TacticsControls.ui_font(22))
	var message: Label = new_game_confirm.get_node_or_null("Center/Panel/Margin/Body/Message") as Label
	if message:
		message.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	var actions: Node = new_game_confirm.get_node_or_null("Center/Panel/Margin/Body/Actions")
	if actions:
		for child: Node in actions.get_children():
			if child is Button:
				var action_btn: Button = child
				action_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
				action_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(140, 44))
	_layout_header_ui()


func _layout_header_ui() -> void:
	var portrait: bool = TacticsControls.is_portrait_layout()
	var pad: float = TacticsControls.header_edge_pad()
	var gap: float = 14.0 if portrait else 8.0 * TacticsControls.ui_scale()
	var compass_size: float = TacticsControls.header_compass_size()
	var minimap_size: float = 168.0 if portrait else 120.0 * TacticsControls.ui_scale()
	var coords_h: float = 44.0 if portrait else 28.0 * TacticsControls.ui_scale()
	var coords_w: float = 280.0 if portrait else 208.0 * TacticsControls.ui_scale()
	map_coords_label.offset_left = pad
	map_coords_label.offset_top = pad
	map_coords_label.offset_right = pad + coords_w
	map_coords_label.offset_bottom = pad + coords_h
	map_coords_label.add_theme_font_size_override("font_size", 26 if portrait else TacticsControls.ui_font(18))
	compass.offset_top = pad
	compass.offset_bottom = pad + compass_size
	compass.offset_right = -pad
	compass.offset_left = -pad - compass_size
	compass.apply_size(compass_size)
	minimap.offset_top = pad
	minimap.offset_bottom = pad + minimap_size
	minimap.offset_right = compass.offset_left - gap
	minimap.offset_left = minimap.offset_right - minimap_size
	minimap.apply_size(minimap_size)


## Swaps portrait and landscape iPhone buffers and fits the debug window to the screen.
func _toggle_orientation() -> void:
	_apply_debug_device_resolution(not TacticsControls.is_portrait_layout())


func _apply_debug_device_resolution(portrait: bool) -> void:
	if _is_handheld():
		return
	var win: Window = get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	win.content_scale_size = DEBUG_PORTRAIT_PX if portrait else DEBUG_LANDSCAPE_PX
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(win.current_screen)
	var deco: Vector2i = win.get_size_with_decorations() - win.size
	var max_w: int = maxi(1, usable.size.x - maxi(0, deco.x))
	var max_h: int = maxi(1, usable.size.y - maxi(0, deco.y))
	var target: Vector2 = Vector2(win.content_scale_size)
	var scale: float = minf(float(max_w) / target.x, float(max_h) / target.y)
	scale = minf(scale, 1.0)
	win.size = Vector2i(maxi(1, int(round(target.x * scale))), maxi(1, int(round(target.y * scale))))
	win.position = usable.position + Vector2i((max_w - win.size.x) / 2, (max_h - win.size.y) / 2)
	if tactics_controls:
		tactics_controls.call_deferred("_update_hud_height")
	call_deferred("_scale_menu_ui")
	call_deferred("_layout_header_ui")
	call_deferred("_reposition_debug_buttons")


## Briefly shows a centered message (e.g. "Victory!"/"Defeat...") over the game, then
## hides it again. Awaited by callers that want to show it before transitioning maps.
## [param text: The message to display
func _show_outcome_message(text: String) -> void:
	outcome_label.text = text
	outcome_label.visible = true
	await get_tree().create_timer(1.5).timeout
	outcome_label.visible = false
#endregion
