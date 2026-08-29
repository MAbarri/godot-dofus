class_name TacticsControls
extends Control
## Handles UI elements and player controls for the Tactics systems
## 
## Resource Interface: [TacticsControlsResource] -- Service: [TacticsControlsService]

signal battle_results_closed
signal npc_dialogue_finished(data: Dictionary)
signal surrender_requested

#region: --- Props ---
## Resource containing control-related data and settings
@export var controls: TacticsControlsResource = load("res://data/models/view/control/tactics/control.tres")
## Resource containing camera-related data and settings
@export var t_cam: TacticsCameraResource = load("res://data/models/view/camera/tactics/camera.tres")
## Resource containing participant-related data and settings
@export var participant: TacticsParticipantResource = load("res://data/models/world/combat/participant/participant.tres")
## Resource containing arena-related data and settings
@export var arena: TacticsArenaResource = load("res://data/models/world/combat/arena/arena.tres")

## Currently selected pawn
var curr_pawn: TacticsPawn = null
## Service handling control logic
var serv: TacticsControlsService
## Last pawn whose spells were built into the spell grid (avoids per-frame rebuilds)
var _hotbar_pawn: TacticsPawn = null
## True while in exploration mode (HUD shows empty placeholder layout)
var _exploration_mode: bool = false
## Reference to the session-wide InventoryService (fetched from root Main at _ready)
var _inv_service: InventoryService = null
var _hotbar_service: HotbarService = null
var _progress_service: ProgressService = null
var _recipe_service: RecipeService = RecipeService.new()
var _exploration_hero_id: String = ""
var _open_npc_data: Dictionary = {}
var _hold_gen: int = 0
var _hold_fired: bool = false
var _inspect_gen: int = 0
var _inspect_fired: bool = false
var _inspect_pawn: TacticsPawn = null

## Total spell grid slots — 8×2 landscape or 4×4 portrait, always 16
const SPELL_GRID_COLS_LANDSCAPE: int = 8
const SPELL_GRID_COLS_PORTRAIT: int  = 4
const SPELL_GRID_SLOTS: int = 16
## Square size of each hotbar slot (button). Raise this to make icons bigger;
## landscape 8×2 must still fit inside [constant HUD_HEIGHT_LANDSCAPE].
const HOTBAR_SLOT_SIZE: Vector2 = Vector2(72, 72)
## Max drawn width of the spell/item icon inside a slot. 0 = fill the slot
## (minus the button stylebox padding). Theme default is 40 and looks tiny.
const HOTBAR_ICON_MAX_WIDTH: int = 0
const PORTRAIT_UI_SCALE: float = 2.0
const HOTBAR_HOLD_SEC: float = 0.45
const ROSTER_PATH: String = "res://data/models/world/stats/player_roster.json"
const HERO_STATS_DIR: String = "res://data/models/world/stats/hero/"

## HUDBar height in landscape at the original 720p design size; scaled by ui_scale()
const HUD_HEIGHT_LANDSCAPE: float = 148.0
const LANDSCAPE_DESIGN_HEIGHT: float = 720.0
## HUDBar height as a fraction of viewport height in portrait
const HUD_HEIGHT_PORTRAIT_RATIO: float = 0.209
const HUD_BOTTOM_PAD_PORTRAIT: float = 20.0
const HUD_SIDE_PAD_PORTRAIT_RATIO: float = 0.03

## Texture for Xbox controller layout
@onready var layout_xbox: Texture2D = load("res://assets/textures/ui/labels/controls-ui-xbox.png")
## Texture for PC controls layout
@onready var layout_pc: Texture2D = load("res://assets/textures/ui/labels/controls-ui.png")
## Node for capturing mouse clicks
@onready var input_capture: InputCapture = $InputCapture
## The 6×2 spell grid container
@onready var spell_hotbar: GridContainer = %GridContainer
## The CharacterInfo PanelContainer (drives stats_panel.gd)
@onready var stats_panel: Control = %CharacterInfo
#endregion

#region: --- Processing ---
func _ready() -> void:
	serv = TacticsControlsService.new(controls, t_cam, participant, arena, input_capture)
	serv.setup(self)

	# Connect static action buttons
	%Cancel.pressed.connect(_player_wants_to_cancel)
	%EndTurn.pressed.connect(_player_wants_to_end_turn)
	%Surrender.pressed.connect(_player_wants_to_open_stats)
	%Inventory.pressed.connect(_player_wants_to_open_inventory)

	# Connect inventory panel signals
	%InventoryPanel.item_use_requested.connect(_player_wants_to_use_item)
	%InventoryPanel.equipment_changed.connect(_on_inventory_equipment_changed)
	%InventoryPanel.hero_selected.connect(_on_hotbar_hero_selected)
	%InventoryPanel.hotbar_changed.connect(_on_hotbar_changed)
	%SpellsPanel.hero_selected.connect(_on_hotbar_hero_selected)
	%SpellsPanel.hotbar_changed.connect(_on_hotbar_changed)
	%SpellsPanel.closed.connect(_on_spells_panel_closed)
	%StatsPanel.stats_changed.connect(_on_inventory_equipment_changed)
	%DialoguePanel.dialogue_finished.connect(_on_dialogue_finished)
	_recipe_service.load_recipes()
	%BattleResultsPanel.closed.connect(_on_battle_results_closed)
	%ActionConfirm.confirmed.connect(_on_action_confirmed)
	%ActionConfirm.cancelled.connect(hide_action_confirm)
	%CombatSurrender.pressed.connect(_player_wants_to_surrender)

	# Resolve the session-wide InventoryService from the root scene node
	var main: Node = get_tree().get_root().get_child(0)
	if main and main.get("inventory_service") is InventoryService:
		_inv_service = main.inventory_service
	if main and main.get("hotbar_service") is HotbarService:
		_hotbar_service = main.hotbar_service
	if main and main.get("progress_service") is ProgressService:
		_progress_service = main.progress_service
	_exploration_hero_id = _first_roster_hero()

	# Connect the legacy Debug_next_turn action via controls.actions if it still exists
	# (kept for backward-compatibility with any hotkey that may call it)
	if controls.actions.has("Debug_next_turn"):
		# No scene node for it anymore — skip gracefully
		pass

	# Initialise to exploration mode (nothing loaded yet)
	set_hud_mode(true)
	call_deferred("_rebuild_exploration_hotbar")
	# Apply correct bar height for current window size
	_update_hud_height()
	# Also listen for viewport resize via signal (more reliable than NOTIFICATION on Control)
	get_tree().root.size_changed.connect(_update_hud_height)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED or what == NOTIFICATION_RESIZED:
		_update_hud_height()

## Adjusts HUDBar height, spell grid columns, font sizes and button heights
## based on whether the window is portrait or landscape.
func _update_hud_height() -> void:
	if not is_node_ready():
		return
	var win_size: Vector2 = Vector2(layout_size())
	var hud: Control = %HUDBar
	var is_portrait: bool = win_size.y > win_size.x

	if is_portrait:
		var bar_h: float = floor(win_size.y * HUD_HEIGHT_PORTRAIT_RATIO)
		var side: float = _hud_side_pad(win_size.x)
		hud.offset_left = side
		hud.offset_right = -side
		hud.offset_bottom = -HUD_BOTTOM_PAD_PORTRAIT
		hud.offset_top = -(bar_h + HUD_BOTTOM_PAD_PORTRAIT)
		spell_hotbar.columns = SPELL_GRID_COLS_PORTRAIT
		_set_hud_scale(bar_h, true)
		_center_hotbar_grid(true, bar_h)
		_layout_combat_surrender()
	else:
		var bar_h: float = HUD_HEIGHT_LANDSCAPE * ui_scale()
		hud.offset_left = 0.0
		hud.offset_right = 0.0
		hud.offset_bottom = 0.0
		hud.offset_top = -bar_h
		spell_hotbar.columns = SPELL_GRID_COLS_LANDSCAPE
		_set_hud_scale(bar_h, false)
		_center_hotbar_grid(false, bar_h)
		_layout_combat_surrender()


static func layout_size() -> Vector2i:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree and is_instance_valid(tree.root):
		var root: Window = tree.root
		if root.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
			var scaled: Vector2i = root.content_scale_size
			if scaled.x > 0 and scaled.y > 0:
				return scaled
		var vis: Vector2 = root.get_visible_rect().size
		if vis.x > 1.0 and vis.y > 1.0:
			return Vector2i(int(round(vis.x)), int(round(vis.y)))
		var win: Vector2i = root.size
		if win.x > 0 and win.y > 0:
			return win
	return DisplayServer.window_get_size()


static func is_portrait_layout() -> bool:
	var win: Vector2i = layout_size()
	return win.y > win.x


static func ui_scale() -> float:
	if is_portrait_layout():
		return PORTRAIT_UI_SCALE
	var h: float = float(layout_size().y)
	if h <= LANDSCAPE_DESIGN_HEIGHT:
		return 1.0
	return h / LANDSCAPE_DESIGN_HEIGHT


static func ui_font(size_px: int) -> int:
	return int(round(float(size_px) * ui_scale()))


static func is_handheld() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("ios") or OS.has_feature("android")


static func ui_size(size: Vector2) -> Vector2:
	return size * ui_scale()


static func hud_clearance(win_h: float) -> float:
	if is_portrait_layout():
		return floor(win_h * HUD_HEIGHT_PORTRAIT_RATIO) + HUD_BOTTOM_PAD_PORTRAIT
	return HUD_HEIGHT_LANDSCAPE * ui_scale()


static func header_edge_pad() -> float:
	return 56.0 if is_portrait_layout() else 28.0 * ui_scale()


static func header_compass_size() -> float:
	return 126.0 if is_portrait_layout() else 90.0 * ui_scale()


static func _hud_side_pad(win_w: float) -> float:
	return maxf(12.0, floor(win_w * HUD_SIDE_PAD_PORTRAIT_RATIO))


static func _hud_left_width(win_w: float, is_portrait: bool) -> float:
	if is_portrait:
		return clampf((win_w - _hud_side_pad(win_w) * 2.0) * 0.30, 200.0, 380.0)
	return 440.0 * ui_scale()


func _hotbar_slot_size(bar_h: float, is_portrait: bool) -> Vector2:
	if not is_portrait:
		return HOTBAR_SLOT_SIZE * ui_scale()
	var cols: float = float(SPELL_GRID_COLS_PORTRAIT)
	var rows: float = float(SPELL_GRID_SLOTS / SPELL_GRID_COLS_PORTRAIT)
	var seps_h: float = 3.0 * (cols - 1.0)
	var seps_v: float = 3.0 * (rows - 1.0)
	var win_w: float = float(layout_size().x)
	var inner_w: float = win_w - _hud_side_pad(win_w) * 2.0
	var table_w: float = (inner_w - _hud_left_width(win_w, true)) * (2.0 / 3.0)
	var by_w: float = (table_w - 8.0 - seps_h) / cols
	var by_h: float = (bar_h - 8.0 - seps_v) / rows
	var fitted: float = minf(by_w, by_h)
	return Vector2(fitted, fitted)


func _center_hotbar_grid(is_portrait: bool, bar_h: float) -> void:
	if is_portrait:
		var cols: int = SPELL_GRID_COLS_PORTRAIT
		var rows: int = SPELL_GRID_SLOTS / SPELL_GRID_COLS_PORTRAIT
		var slot: Vector2 = _hotbar_slot_size(bar_h, true)
		var grid_w: float = slot.x * float(cols) + 3.0 * float(cols - 1)
		var grid_h: float = slot.y * float(rows) + 3.0 * float(rows - 1)
		spell_hotbar.set_anchors_preset(Control.PRESET_CENTER)
		spell_hotbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
		spell_hotbar.grow_vertical = Control.GROW_DIRECTION_BOTH
		spell_hotbar.offset_left = -grid_w * 0.5
		spell_hotbar.offset_right = grid_w * 0.5
		spell_hotbar.offset_top = -grid_h * 0.5
		spell_hotbar.offset_bottom = grid_h * 0.5
	else:
		spell_hotbar.set_anchors_preset(Control.PRESET_FULL_RECT)
		spell_hotbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
		spell_hotbar.grow_vertical = Control.GROW_DIRECTION_BOTH
		spell_hotbar.offset_left = 0.0
		spell_hotbar.offset_right = 0.0
		spell_hotbar.offset_top = 0.0
		spell_hotbar.offset_bottom = 0.0


func _set_hud_scale(bar_h: float, is_portrait: bool) -> void:
	var btn_h: int
	var btn_font: int
	var name_font: int
	var small_font: int
	var bar_thick: int
	var hotbar_font: int
	if is_portrait:
		btn_h = int((bar_h - 16.0) / 4.0)
		btn_font = clampi(int(float(btn_h) * 0.30), 22, 28)
		name_font = clampi(int(bar_h * 0.07), 22, 32)
		small_font = clampi(int(bar_h * 0.05), 16, 24)
		bar_thick = clampi(int(bar_h * 0.06), 16, 28)
		hotbar_font = 11
	elif is_handheld():
		btn_h = int((bar_h - 10.0) / 2.0)
		btn_font = ui_font(18)
		name_font = ui_font(18)
		small_font = ui_font(18)
		bar_thick = clamp(int(bar_h * 0.06), 8, 16)
		hotbar_font = ui_font(16)
	else:
		btn_h = int((bar_h - 10.0) / 2.0)
		btn_font = clampi(int(bar_h * 0.14), 16, 22)
		name_font = clamp(int(bar_h * 0.12), 14, 22)
		small_font = clamp(int(bar_h * 0.10), 12, 18)
		bar_thick = clamp(int(bar_h * 0.06), 8, 16)
		hotbar_font = small_font
	if has_node("%ActionsGrid"):
		%ActionsGrid.columns = 1 if is_portrait else 2
	for btn: Button in [%Cancel, %EndTurn, %Surrender, %Inventory]:
		btn.custom_minimum_size = Vector2(0, btn_h)
		btn.add_theme_font_size_override("font_size", btn_font)

	%NameLabel.add_theme_font_size_override("font_size", name_font)
	%HealthText.add_theme_font_size_override("font_size", small_font)
	%ShieldLabel.add_theme_font_size_override("font_size", small_font)
	%ResourceLabel.add_theme_font_size_override("font_size", small_font)
	%HealthBar.custom_minimum_size = Vector2(80.0 * ui_scale(), bar_thick)
	var win_w: float = float(layout_size().x)
	var left_w: float = _hud_left_width(win_w, is_portrait)
	%CharacterInfo.size_flags_horizontal = Control.SIZE_FILL
	%CharacterInfo.custom_minimum_size = Vector2(left_w, 0.0)
	if has_node("%JournalLog"):
		var journal_font: int = 18 if is_portrait else (ui_font(16) if is_handheld() else 13)
		%JournalLog.add_theme_font_size_override("normal_font_size", journal_font)
		%JournalLog.add_theme_font_size_override("bold_font_size", journal_font)
	if has_node("%JournalHeader"):
		%JournalHeader.add_theme_font_size_override("font_size", small_font)
	var slot: Vector2 = _hotbar_slot_size(bar_h, is_portrait)
	for child: Node in spell_hotbar.get_children():
		if child is Button:
			(child as Button).custom_minimum_size = slot
			(child as Button).add_theme_font_size_override("font_size", hotbar_font)

func _physics_process(delta: float) -> void:
	serv.physics_process(delta, self)
	_poll_enemy_inspect()

func _input(event: InputEvent) -> void:
	serv.handle_input(event)
#endregion

#region: --- Public API ---
## Switches the HUD between combat mode and exploration mode.[br]
## In exploration mode all sections are empty/disabled (placeholder layout).[br]
## In combat mode the normal turn-driven visibility logic resumes.
func set_hud_mode(is_exploration: bool) -> void:
	_exploration_mode = is_exploration
	t_cam.is_exploration = is_exploration
	hide_action_confirm()
	hide_spell_info()
	if has_node("%CombatSurrender"):
		%CombatSurrender.visible = not is_exploration
	_layout_combat_surrender()
	if TacticsCamera.serv:
		TacticsCamera.serv.zoom.restore_baseline_zoom()
	if is_exploration:
		_hotbar_pawn = null
		_rebuild_exploration_hotbar()
		_set_action_buttons_combat(false)
		_set_action_button_labels_exploration()
		call_deferred("_refresh_exploration_stats")
	else:
		if %SpellsPanel.visible:
			%SpellsPanel.close()
		_populate_empty_spell_grid()
		_set_action_buttons_combat(false)
		_set_action_button_labels_combat()


## Sets the cursor shape to 'move'
func set_cursor_shape_to_move() -> void:
	CursorService.set_cursor_shape_to_move()


## Sets the cursor shape to 'arrow'
func set_cursor_shape_to_arrow() -> void:
	CursorService.set_cursor_shape_to_arrow()


## Moves the camera based on input
func move_camera(delta: float) -> void:
	serv.move_camera(delta)


## Retrieves an action button node by name from the Actions panel.
## Kept for backward-compatibility with any call sites that use get_act().
func get_act(action: String = "") -> Button:
	match action:
		"EndTurn":         return %EndTurn
		"Cancel":          return %Cancel
		"Surrender":       return %Surrender
		_:                 return %Cancel


## Checks if the mouse is hovering over a UI element
func is_mouse_hovering_ui_elem() -> bool:
	return serv.is_mouse_hovering_ui_elem(self)


func show_action_confirm(kind: int, tile: TacticsTile) -> void:
	if _exploration_mode:
		return
	%ActionConfirm.open(kind, tile, get_viewport().get_mouse_position())


func hide_action_confirm() -> void:
	if has_node("%ActionConfirm"):
		%ActionConfirm.close()


func is_action_confirm_open() -> bool:
	return has_node("%ActionConfirm") and %ActionConfirm.is_open()


func hide_spell_info() -> void:
	if has_node("%SpellInfo"):
		%SpellInfo.close()


func _poll_enemy_inspect() -> void:
	if _exploration_mode:
		_clear_enemy_inspect()
		return
	if participant.selected_spell != null or participant.selected_item != null:
		_clear_enemy_inspect()
		return
	if %InventoryPanel.visible or %SpellsPanel.visible or %StatsPanel.visible:
		_clear_enemy_inspect()
		return
	if TacticsCameraResource.is_pinching or TacticsCameraResource.is_dragging:
		_clear_enemy_inspect()
		return
	var pressing: bool = TacticsCameraResource.lmb_held or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if not pressing:
		_clear_enemy_inspect()
		return
	if is_mouse_hovering_ui_elem():
		return
	var pawn: TacticsPawn = _pawn_under_pointer()
	if pawn == null or not pawn.is_alive() or not (pawn.get_parent() is TacticsOpponent):
		return
	if _inspect_pawn != pawn:
		_inspect_pawn = pawn
		_inspect_gen += 1
		var gen: int = _inspect_gen
		get_tree().create_timer(HOTBAR_HOLD_SEC).timeout.connect(
			func() -> void:
				if gen != _inspect_gen:
					return
				if not (TacticsCameraResource.lmb_held or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
					return
				if TacticsCameraResource.is_dragging or TacticsCameraResource.is_pinching:
					return
				if participant.selected_spell != null or participant.selected_item != null:
					return
				_inspect_fired = true
				stats_panel.update_for_pawn(_inspect_pawn)
		)
	elif _inspect_fired:
		stats_panel.update_for_pawn(_inspect_pawn)


func _clear_enemy_inspect() -> void:
	if _inspect_pawn == null and not _inspect_fired:
		return
	var was_inspecting: bool = _inspect_fired
	_inspect_gen += 1
	_inspect_fired = false
	_inspect_pawn = null
	if was_inspecting:
		if _exploration_mode:
			_refresh_exploration_stats()
		else:
			stats_panel.update_for_pawn(participant.curr_pawn)


func _pawn_under_pointer() -> TacticsPawn:
	var obj: Object = get_3d_canvas_mouse_position(2)
	if obj is TacticsPawn:
		return obj as TacticsPawn
	var tile_obj: Object = get_3d_canvas_mouse_position(1)
	if tile_obj is TacticsTile:
		var occupier: Variant = (tile_obj as TacticsTile).get_tile_occupier()
		if occupier is TacticsPawn:
			return occupier as TacticsPawn
	return null


func _layout_combat_surrender() -> void:
	if not has_node("%CombatSurrender"):
		return
	var btn: Button = %CombatSurrender
	var portrait: bool = is_portrait_layout()
	var pad: float = header_edge_pad()
	var gap: float = 14.0 if portrait else 8.0 * ui_scale()
	var compass_size: float = header_compass_size()
	var btn_h: float = 40.0 if portrait else 32.0 * ui_scale()
	btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	btn.offset_right = -pad
	btn.offset_left = -pad - compass_size
	btn.offset_top = pad + compass_size + gap
	btn.offset_bottom = btn.offset_top + btn_h
	btn.add_theme_font_size_override("font_size", ui_font(13))
	btn.clip_text = true


func _on_action_confirmed(kind: int, tile: TacticsTile) -> void:
	if kind == ActionConfirmPanel.KIND_SURRENDER:
		surrender_requested.emit()
		return
	serv.confirm_pending_action(self, kind, tile)


## Drives the HUD state based on whether there is an actionable pawn.[br]
## Called every frame during the player's combat turn via [TacticsControlsResource] signal.
## Now only populates/clears content — visibility of the bar itself never changes.
func set_actions_menu_visibility(v: bool, p: Variant = null) -> void:
	var pawn: TacticsPawn = null
	if p != null and is_instance_valid(p) and p is TacticsPawn:
		pawn = p
	serv.set_actions_menu_visibility(v, pawn, self)
	var caster: TacticsPawn = participant.curr_pawn if is_instance_valid(participant.curr_pawn) else null
	var enemy_turn: bool = caster != null and caster.get_parent() is TacticsOpponent
	if v and caster and caster.can_act() and not enemy_turn:
		if caster != _hotbar_pawn:
			_hotbar_pawn = caster
			_rebuild_spell_hotbar(caster)
		else:
			_refresh_spell_hotbar_states(caster)
		_set_action_buttons_combat(true)
	else:
		if _hotbar_pawn != null:
			_hotbar_pawn = null
			_populate_empty_spell_grid()
		_set_action_buttons_combat(false)


## Gets the 3D position of the mouse in the game world
func get_3d_canvas_mouse_position(collision_mask: int) -> Object:
	return serv.get_3d_canvas_mouse_position(collision_mask, self)


## Selects a pawn for the player
func select_pawn(player: TacticsPlayer) -> void:
	serv.select_pawn(player, self)


## Initiates the process of selecting a new location for the pawn
func select_new_location() -> void:
	serv.select_new_location(self)


## Initiates the process of selecting a pawn to attack
func select_pawn_to_attack() -> void:
	serv.select_pawn_to_attack(self)


## Updates the character info panel for [param pawn].[br]
## Pass [code]null[/code] to clear.
func update_stats_preview(pawn: Variant = null) -> void:
	if _inspect_fired and is_instance_valid(_inspect_pawn):
		stats_panel.update_for_pawn(_inspect_pawn)
		return
	stats_panel.update_for_pawn(pawn)


func _refresh_exploration_stats() -> void:
	if not _exploration_mode:
		return
	var pawn: TacticsPawn = _exploration_leader()
	if pawn:
		stats_panel.update_for_pawn(pawn)


func _exploration_leader() -> TacticsPawn:
	var main: Node = get_tree().get_root().get_child(0)
	if main == null:
		return null
	var expl: Variant = main.get("exploration_instance")
	if expl is ExplorationLevel and (expl as ExplorationLevel).leader:
		return (expl as ExplorationLevel).leader
	return null
#endregion

#region: --- Spell grid ---
func _rebuild_spell_hotbar(pawn: TacticsPawn) -> void:
	if not _uses_saved_hotbar(pawn):
		_rebuild_combat_pawn_hotbar(pawn)
		return
	var hero_id: String = pawn.expertise.to_lower()
	var spells: Array = _available_spells_for_hero(hero_id)
	_prepare_hotbar(hero_id, spells)
	_rebuild_hotbar(hero_id, pawn)


func _refresh_spell_hotbar_states(pawn: TacticsPawn) -> void:
	for child: Node in spell_hotbar.get_children():
		if not child is Button:
			continue
		var btn: Button = child as Button
		var entry_type: String = str(btn.get_meta("entry_type", ""))
		var resource_path: String = str(btn.get_meta("resource_path", ""))
		if entry_type == "spell":
			var spell: SpellResource = btn.get_meta("spell", null) as SpellResource
			if spell == null and ResourceLoader.exists(resource_path):
				spell = load(resource_path) as SpellResource
			if spell:
				_apply_spell_button(btn, spell, pawn)
		elif entry_type == "item" and ResourceLoader.exists(resource_path):
			var item: ItemResource = load(resource_path) as ItemResource
			var qty: int = _inv_service.get_quantity(item) if _inv_service and item else 0
			if item:
				if bool(btn.get_meta("has_icon", false)):
					btn.text = ""
				else:
					btn.text = "%s ×%d" % [item.item_name, qty]
				btn.tooltip_text = "%s ×%d" % [item.item_name, qty]
				btn.disabled = not (%InventoryPanel.visible or (qty > 0 and pawn.res.ap_current >= item.ap_cost))


func _rebuild_exploration_hotbar() -> void:
	if not _exploration_mode or _hotbar_service == null or _inv_service == null:
		return
	if _exploration_hero_id == "":
		_exploration_hero_id = _first_roster_hero()
	var spells: Array[SpellResource] = _available_spells_for_hero(_exploration_hero_id)
	_prepare_hotbar(_exploration_hero_id, spells)
	_rebuild_hotbar(_exploration_hero_id, null)


func _prepare_hotbar(hero_id: String, spells: Array) -> void:
	if _hotbar_service == null or hero_id == "":
		return
	var consumables: Array[ItemResource] = _inv_service.get_available_consumables() if _inv_service else []
	_hotbar_service.ensure_default(hero_id, spells, consumables)
	var paths: Array[String] = []
	for spell: SpellResource in spells:
		if spell and spell.resource_path != "":
			paths.append(spell.resource_path)
	_hotbar_service.remove_unavailable_spells(hero_id, paths)
	_hotbar_service.fill_unlocked_spells(hero_id, spells)


func _rebuild_hotbar(hero_id: String, pawn: TacticsPawn) -> void:
	if _hotbar_service == null:
		_populate_empty_spell_grid()
		return
	_clear_spell_hotbar()
	var slots: Array = _hotbar_service.get_slots(hero_id)
	for slot: int in range(SPELL_GRID_SLOTS):
		var entry: Dictionary = slots[slot]
		var entry_type: String = str(entry.get("type", ""))
		var resource_path: String = str(entry.get("path", ""))
		var btn: Button = _make_hotbar_button()
		btn.set_meta("entry_type", entry_type)
		btn.set_meta("resource_path", resource_path)
		if entry_type == "" or not ResourceLoader.exists(resource_path):
			btn.disabled = true
			btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elif entry_type == "spell":
			var spell: SpellResource = load(resource_path) as SpellResource
			if spell:
				btn.set_meta("spell", spell)
				_apply_spell_button(btn, spell, pawn)
				btn.button_down.connect(_on_hotbar_slot_down.bind(btn, hero_id, slot, entry_type, spell, pawn))
				btn.button_up.connect(_on_hotbar_slot_up.bind(hero_id, slot, entry_type, spell, pawn))
		elif entry_type == "item":
			var item: ItemResource = load(resource_path) as ItemResource
			if item:
				_apply_item_button(btn, item, pawn)
				btn.button_down.connect(_on_hotbar_slot_down.bind(btn, hero_id, slot, entry_type, item, pawn))
				btn.button_up.connect(_on_hotbar_slot_up.bind(hero_id, slot, entry_type, item, pawn))
		spell_hotbar.add_child(btn)


func _make_hotbar_button() -> Button:
	var btn: Button = Button.new()
	btn.custom_minimum_size = _hotbar_slot_size(%HUDBar.size.y if %HUDBar.size.y > 1.0 else HUD_HEIGHT_LANDSCAPE, is_portrait_layout())
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.expand_icon = true
	btn.add_theme_constant_override("icon_max_width", HOTBAR_ICON_MAX_WIDTH)
	btn.clip_text = true
	btn.add_theme_font_size_override("font_size", 11 if is_portrait_layout() else 12)
	return btn


func _apply_spell_button(btn: Button, spell: SpellResource, pawn: TacticsPawn) -> void:
	if spell.icon != "" and ResourceLoader.exists(spell.icon):
		btn.icon = load(spell.icon)
	else:
		btn.icon = null
		btn.text = spell.spell_name
	var remaining: int = pawn.res.get_spell_cooldown(spell) if pawn else 0
	var tooltip: String = "%s\n%s\nAP %d" % [spell.spell_name, spell.describe_effects(), spell.ap_cost]
	if spell.cooldown_turns > 0:
		tooltip += "\nCooldown: %d turns" % spell.cooldown_turns
	if remaining > 0:
		tooltip += "\nReady in %d" % remaining
		if btn.icon:
			btn.text = str(remaining)
		else:
			btn.text = "%s\n%d" % [spell.spell_name, remaining]
	elif btn.icon:
		btn.text = ""
	btn.tooltip_text = tooltip
	var can_cast: bool = pawn == null or %SpellsPanel.visible or pawn.can_cast_spell(spell)
	btn.disabled = false
	btn.modulate = Color.WHITE if can_cast else Color(0.55, 0.55, 0.58)


func _apply_item_button(btn: Button, item: ItemResource, pawn: TacticsPawn) -> void:
	var qty: int = _inv_service.get_quantity(item) if _inv_service else 0
	if item.icon != "" and ResourceLoader.exists(item.icon):
		btn.icon = load(item.icon)
		btn.set_meta("has_icon", true)
	else:
		btn.text = "%s ×%d" % [item.item_name, qty]
		btn.set_meta("has_icon", false)
	btn.tooltip_text = "%s ×%d" % [item.item_name, qty]
	btn.disabled = false if pawn == null else (qty <= 0 or pawn.res.ap_current < item.ap_cost)


func _on_hotbar_slot_down(
		btn: Button,
		_hero_id: String,
		_slot: int,
		entry_type: String,
		resource: Resource,
		_pawn: TacticsPawn
	) -> void:
	_hold_gen += 1
	_hold_fired = false
	if %SpellsPanel.visible or %InventoryPanel.visible or _exploration_mode:
		return
	if entry_type != "spell" or not resource is SpellResource:
		return
	var gen: int = _hold_gen
	get_tree().create_timer(HOTBAR_HOLD_SEC).timeout.connect(
		func() -> void:
			if gen != _hold_gen:
				return
			_hold_fired = true
			_show_spell_info_for(resource as SpellResource, btn)
	)


func _on_hotbar_slot_up(
		hero_id: String,
		slot: int,
		entry_type: String,
		resource: Resource,
		pawn: TacticsPawn
	) -> void:
	var held: bool = _hold_fired
	_hold_gen += 1
	_hold_fired = false
	if held:
		return
	_on_hotbar_slot_pressed(hero_id, slot, entry_type, resource, pawn)


func _show_spell_info_for(spell: SpellResource, btn: Button) -> void:
	hide_action_confirm()
	var at: Vector2 = btn.get_global_rect().get_center()
	%SpellInfo.open_text(spell.spell_name, _spell_info_body(spell), at)


func _spell_info_body(spell: SpellResource) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Cost: %d AP" % spell.ap_cost)
	lines.append("Effects: %s" % spell.describe_effects())
	var range_text: String = str(spell.max_range) if spell.min_range == spell.max_range else "%d–%d" % [spell.min_range, spell.max_range]
	if spell.uses_caster_range:
		range_text += " + range"
	lines.append("Range: %s" % range_text)
	lines.append("Casts/turn: %d" % spell.max_casts_per_turn)
	if spell.cooldown_turns > 0:
		lines.append("Cooldown: %d turns" % spell.cooldown_turns)
	match spell.target_type:
		SpellResource.TargetType.ENEMIES_ONLY:
			lines.append("Targets: enemies")
		SpellResource.TargetType.SELF_ONLY:
			lines.append("Targets: self")
		SpellResource.TargetType.SELF_AND_TEAM:
			lines.append("Targets: self and allies")
		SpellResource.TargetType.EVERYONE:
			lines.append("Targets: anyone")
	return "\n".join(lines)


func _on_hotbar_slot_pressed(
		hero_id: String,
		slot: int,
		entry_type: String,
		resource: Resource,
		pawn: TacticsPawn
	) -> void:
	if %SpellsPanel.visible:
		if hero_id != "" and entry_type == "spell" and _hotbar_service.unassign_slot(hero_id, slot, "spell"):
			%SpellsPanel.refresh()
			_rebuild_current_hotbar()
		return
	if %InventoryPanel.visible:
		if hero_id != "" and entry_type == "item" and _hotbar_service.unassign_slot(hero_id, slot, "item"):
			%InventoryPanel.refresh()
			_rebuild_current_hotbar()
		return
	if _exploration_mode or pawn == null or pawn != participant.curr_pawn:
		return
	if entry_type == "spell" and resource is SpellResource:
		if not pawn.can_cast_spell(resource as SpellResource):
			return
		_player_wants_to_cast(resource as SpellResource)
	elif entry_type == "item" and resource is ItemResource:
		_player_wants_to_use_item(resource as ItemResource)


func _rebuild_current_hotbar() -> void:
	if _exploration_mode:
		_rebuild_exploration_hotbar()
	elif is_instance_valid(participant.curr_pawn) and participant.curr_pawn.get_parent() is TacticsPlayer:
		_hotbar_pawn = participant.curr_pawn
		_rebuild_spell_hotbar(participant.curr_pawn)
	else:
		_hotbar_pawn = null
		_populate_empty_spell_grid()


## Fills all SPELL_GRID_SLOTS with empty disabled placeholder buttons.
func _populate_empty_spell_grid() -> void:
	_clear_spell_hotbar()
	for i: int in range(SPELL_GRID_SLOTS):
		var btn: Button = _make_hotbar_button()
		btn.disabled = true
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spell_hotbar.add_child(btn)


## Removes all dynamically-built spell grid buttons.
func _clear_spell_hotbar() -> void:
	_hold_gen += 1
	_hold_fired = false
	for child: Node in spell_hotbar.get_children():
		child.queue_free()


func _uses_saved_hotbar(pawn: TacticsPawn) -> bool:
	if pawn == null or pawn.res.converted:
		return false
	if not pawn.get_parent() is TacticsPlayer:
		return false
	var hero_id: String = pawn.expertise.strip_edges().to_lower()
	if hero_id == "":
		hero_id = pawn.stats.expertise.strip_edges().to_lower()
	return hero_id != "" and ResourceLoader.exists(HERO_STATS_DIR + hero_id + ".tres")


func _rebuild_combat_pawn_hotbar(pawn: TacticsPawn) -> void:
	_clear_spell_hotbar()
	var slot: int = 0
	for spell: SpellResource in pawn.stats.spells:
		if spell == null or slot >= SPELL_GRID_SLOTS:
			continue
		var btn: Button = _make_hotbar_button()
		btn.set_meta("entry_type", "spell")
		btn.set_meta("resource_path", spell.resource_path)
		btn.set_meta("spell", spell)
		_apply_spell_button(btn, spell, pawn)
		btn.button_down.connect(_on_hotbar_slot_down.bind(btn, "", slot, "spell", spell, pawn))
		btn.button_up.connect(_on_hotbar_slot_up.bind("", slot, "spell", spell, pawn))
		spell_hotbar.add_child(btn)
		slot += 1
	var consumables: Array[ItemResource] = _inv_service.get_available_consumables() if _inv_service else []
	for item: ItemResource in consumables:
		if item == null or slot >= SPELL_GRID_SLOTS:
			continue
		var btn: Button = _make_hotbar_button()
		btn.set_meta("entry_type", "item")
		btn.set_meta("resource_path", item.resource_path)
		_apply_item_button(btn, item, pawn)
		btn.button_down.connect(_on_hotbar_slot_down.bind(btn, "", slot, "item", item, pawn))
		btn.button_up.connect(_on_hotbar_slot_up.bind("", slot, "item", item, pawn))
		spell_hotbar.add_child(btn)
		slot += 1
	while slot < SPELL_GRID_SLOTS:
		var btn: Button = _make_hotbar_button()
		btn.disabled = true
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spell_hotbar.add_child(btn)
		slot += 1


func _available_spells_for_hero(hero_id: String) -> Array[SpellResource]:
	var spells: Array[SpellResource] = []
	var stats_path: String = HERO_STATS_DIR + hero_id + ".tres"
	if ResourceLoader.exists(stats_path):
		var stats_res: StatsResource = load(stats_path) as StatsResource
		if stats_res:
			var level: int = _progress_service.get_level(hero_id) if _progress_service else 0
			for spell: SpellResource in ProgressService.unlocked_class_spells(stats_res.spells, level):
				if spell and not spells.has(spell):
					spells.append(spell)
	if _inv_service and _inv_service.inventory.equipment.has(hero_id):
		var equipped: Dictionary = _inv_service.inventory.equipment[hero_id]
		for item: ItemResource in equipped.values():
			if item and item.granted_spell and not spells.has(item.granted_spell):
				spells.append(item.granted_spell)
	return spells


func _first_roster_hero() -> String:
	if FileAccess.file_exists(ROSTER_PATH):
		var file: FileAccess = FileAccess.open(ROSTER_PATH, FileAccess.READ)
		if file:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if parsed is Dictionary and parsed.has("heroes") and parsed["heroes"] is Array:
				var heroes: Array = parsed["heroes"]
				if not heroes.is_empty():
					return str(heroes[0])
	return "knight"
#endregion

#region: --- Action buttons ---
## Enables/disables the combat action buttons (Cancel, EndTurn).
## Stats and Inventory stay available whenever an InventoryService is loaded.
func _set_action_buttons_combat(enabled: bool) -> void:
	if _exploration_mode:
		%Cancel.disabled = true
		%EndTurn.disabled = _inv_service == null
	else:
		%Cancel.disabled = _inv_service == null
		%EndTurn.disabled = not enabled
	%Surrender.disabled = _inv_service == null
	%Inventory.disabled = _inv_service == null


## Sets action button labels for combat mode.
func _set_action_button_labels_combat() -> void:
	%Cancel.text   = "Spells"
	%EndTurn.text  = "End Turn"
	%Surrender.text = "Stats"
	%Inventory.text = "Inventory"


## Sets action button labels for exploration mode.
func _set_action_button_labels_exploration() -> void:
	%Cancel.text    = "Quests"
	%EndTurn.text   = "Spells"
	%Surrender.text = "Stats"
	%Inventory.text = "Inventory"
#endregion

#region: --- Handlers ---
func _player_wants_to_cast(spell: SpellResource) -> void:
	hide_action_confirm()
	hide_spell_info()
	serv.player_wants_to_cast(spell)


func _player_wants_to_surrender() -> void:
	if _exploration_mode:
		return
	hide_spell_info()
	var at: Vector2 = %CombatSurrender.get_global_rect().get_center()
	%ActionConfirm.open(ActionConfirmPanel.KIND_SURRENDER, null, at)

func toggle_lighting_tuner() -> void:
	%LightingTuner.toggle()


func _player_wants_to_cancel() -> void:
	if _exploration_mode:
		return
	_player_wants_to_open_spells()

func _player_wants_to_end_turn() -> void:
	if _exploration_mode:
		_player_wants_to_open_spells()
		return
	hide_action_confirm()
	hide_spell_info()
	serv.player_wants_to_end_turn()

func _player_wants_to_skip_turn() -> void:
	serv.player_wants_to_skip_turn()

func _player_wants_to_attack() -> void:
	serv.player_wants_to_attack()

func _player_wants_to_open_stats() -> void:
	hide_spell_info()
	if %StatsPanel.visible:
		%StatsPanel.close()
		return
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	if %SpellsPanel.visible:
		%SpellsPanel.close()
	var default_hero: String = ""
	if participant.curr_pawn:
		default_hero = participant.curr_pawn.expertise.to_lower()
	%StatsPanel.open(_inv_service, default_hero)


func _player_wants_to_open_spells() -> void:
	hide_action_confirm()
	hide_spell_info()
	if %SpellsPanel.visible:
		%SpellsPanel.close()
		return
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	if %StatsPanel.visible:
		%StatsPanel.close()
	var default_hero: String = ""
	if participant.curr_pawn:
		default_hero = participant.curr_pawn.expertise.to_lower()
	elif _exploration_mode:
		default_hero = _exploration_hero_id
	%SpellsPanel.open(_inv_service, _hotbar_service, default_hero)


## Opens or closes the inventory popup panel.
func _player_wants_to_open_inventory() -> void:
	hide_action_confirm()
	hide_spell_info()
	if %InventoryPanel.visible:
		%InventoryPanel.close()
		return
	if %StatsPanel.visible:
		%StatsPanel.close()
	if %SpellsPanel.visible:
		%SpellsPanel.close()
	if %CraftPanel.visible:
		%CraftPanel.close()
	if %TradePanel.visible:
		%TradePanel.close()
	var default_hero: String = ""
	if participant.curr_pawn:
		default_hero = participant.curr_pawn.expertise.to_lower()
	elif _exploration_mode:
		default_hero = _exploration_hero_id
	%InventoryPanel.open(_inv_service, _hotbar_service, not _exploration_mode, default_hero)


func open_npc_dialogue(data: Dictionary) -> void:
	if %DialoguePanel.visible:
		return
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	if %StatsPanel.visible:
		%StatsPanel.close()
	if %SpellsPanel.visible:
		%SpellsPanel.close()
	if %CraftPanel.visible:
		%CraftPanel.close()
	if %TradePanel.visible:
		%TradePanel.close()
	_open_npc_data = data.duplicate(true)
	%DialoguePanel.open(data)


func is_dialogue_open() -> bool:
	return %DialoguePanel.visible or %CraftPanel.visible or %TradePanel.visible


func open_battle_results(summary: Dictionary) -> void:
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	if %StatsPanel.visible:
		%StatsPanel.close()
	if %SpellsPanel.visible:
		%SpellsPanel.close()
	if %DialoguePanel.visible:
		%DialoguePanel.close()
	if %CraftPanel.visible:
		%CraftPanel.close()
	if %TradePanel.visible:
		%TradePanel.close()
	%BattleResultsPanel.open(summary)


func is_battle_results_open() -> bool:
	return %BattleResultsPanel.visible


func _on_battle_results_closed() -> void:
	battle_results_closed.emit()


func _on_dialogue_finished(reward_item_path: String, action: String = "") -> void:
	var data: Dictionary = _open_npc_data
	if reward_item_path != "" and _inv_service and ResourceLoader.exists(reward_item_path):
		var item: ItemResource = load(reward_item_path) as ItemResource
		if item:
			_inv_service.add_item(item, 1)
	if action == "craft":
		_open_craft_panel(data)
		return
	if action == "trade":
		_open_trade_panel(data)
		return
	_open_npc_data = {}
	npc_dialogue_finished.emit(data)


func _open_craft_panel(data: Dictionary) -> void:
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	if %StatsPanel.visible:
		%StatsPanel.close()
	if %SpellsPanel.visible:
		%SpellsPanel.close()
	if %TradePanel.visible:
		%TradePanel.close()
	%CraftPanel.open(_inv_service, _recipe_service, data)


func _open_trade_panel(data: Dictionary) -> void:
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	if %StatsPanel.visible:
		%StatsPanel.close()
	if %SpellsPanel.visible:
		%SpellsPanel.close()
	if %CraftPanel.visible:
		%CraftPanel.close()
	%TradePanel.open(_inv_service, data)

## Handles a consumable use request from the inventory panel or hotbar.
func _player_wants_to_use_item(item: ItemResource) -> void:
	hide_action_confirm()
	hide_spell_info()
	serv.player_wants_to_use_item(item, _inv_service)


func _on_hotbar_hero_selected(hero_id: String) -> void:
	if not _exploration_mode:
		return
	_exploration_hero_id = hero_id
	_rebuild_exploration_hotbar()


func _on_hotbar_changed(hero_id: String) -> void:
	if _exploration_mode:
		_exploration_hero_id = hero_id
	_rebuild_current_hotbar()


func _on_spells_panel_closed() -> void:
	if not _exploration_mode:
		return
	_exploration_hero_id = _first_roster_hero()
	_rebuild_exploration_hotbar()


## Handles an equip/unequip change made from the inventory panel.
## Pushes the change onto a live, already-spawned pawn (if any) so combat
## stats and the spell hotbar reflect it immediately, without waiting for
## the next spawn.
func _on_inventory_equipment_changed(hero_id: String) -> void:
	if %SpellsPanel.visible:
		%SpellsPanel.refresh()
	var pawn: TacticsPawn = _find_live_pawn(hero_id)
	if pawn:
		pawn.recompute_stats(_inv_service)
		if pawn == participant.curr_pawn:
			_hotbar_pawn = null
	_prepare_hotbar(hero_id, _available_spells_for_hero(hero_id))
	if _exploration_mode:
		if hero_id == _exploration_hero_id:
			_rebuild_exploration_hotbar()
		_refresh_exploration_stats()
	elif is_instance_valid(participant.curr_pawn):
		stats_panel.update_for_pawn(participant.curr_pawn)

## Searches the whole scene tree for a live player-side [TacticsPawn] whose
## expertise matches [param hero_id] (case-insensitive). Also matches the
## exploration leader, who is not parented under [TacticsPlayer].
func _find_live_pawn(hero_id: String) -> TacticsPawn:
	for node: Node in get_tree().get_root().find_children("*", "TacticsPawn", true, false):
		var pawn: TacticsPawn = node as TacticsPawn
		if pawn and pawn.get_parent() is TacticsPlayer and pawn.expertise.to_lower() == hero_id:
			return pawn
	var leader: TacticsPawn = _exploration_leader()
	if leader and leader.expertise.to_lower() == hero_id:
		return leader
	return null
#endregion
