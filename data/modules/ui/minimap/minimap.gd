class_name ExplorationMinimap
extends Control

const CELL: float = 24.0
const GAP: float = 3.0
const WIDGET: float = 120.0
const COLOR_EMPTY := Color(0.12, 0.11, 0.09, 0.7)
const COLOR_HERE := Color(0.85, 0.68, 0.18, 1)
const COLOR_PROP := Color(0.22, 0.18, 0.12, 1)
const COLOR_MOB := Color(0.9, 0.18, 0.18, 1)
const COLOR_NPC := Color(0.35, 0.55, 0.9, 1)
const COLOR_FLOOR_TINT := Color(0.45, 0.36, 0.22, 1)

static var _thumbs: Dictionary = {}

var t_pivot: Node3D = null

@onready var dial: Control = $Dial

var _coords: Vector2i = Vector2i.ZERO
var _world_unlocked: bool = true
var _previews: Array[TextureRect] = []
var _cell: float = CELL
var _gap: float = GAP
var _widget: float = WIDGET


func _ready() -> void:
	_build_cells()
	_paint()


func apply_size(size_px: float) -> void:
	if not is_node_ready():
		return
	if is_equal_approx(_widget, size_px):
		return
	_widget = size_px
	_cell = CELL * size_px / WIDGET
	_gap = GAP * size_px / WIDGET
	for child: Node in dial.get_children():
		dial.remove_child(child)
		child.free()
	_previews.clear()
	dial.pivot_offset = Vector2(_widget * 0.5, _widget * 0.5)
	_build_cells()
	_paint()


func _process(_delta: float) -> void:
	if t_pivot:
		dial.rotation_degrees = t_pivot.rotation_degrees.y


func refresh(coords: Vector2i, world_unlocked: bool = true) -> void:
	_coords = coords
	_world_unlocked = world_unlocked
	if not _previews.is_empty():
		_paint()


static func bake_thumb(coords: Vector2i) -> ImageTexture:
	if _thumbs.has(coords):
		return _thumbs[coords]
	var tex: ImageTexture = _bake(coords)
	if tex:
		_thumbs[coords] = tex
	return tex


static func _bake(coords: Vector2i) -> ImageTexture:
	var data: Variant = ExplorationMapLayouts.get_map_data(coords)
	if data == null or not data is Dictionary:
		return null
	var grid: Variant = data.get("terrain")
	if grid == null or not grid is Array or grid.is_empty():
		return null
	var rows: int = grid.size()
	var cols: int = (grid[0] as Array).size()
	if cols <= 0:
		return null
	var img: Image = Image.create(cols, rows, false, Image.FORMAT_RGBA8)
	img.fill(COLOR_EMPTY)
	for row: int in rows:
		var line: Array = grid[row]
		for col: int in mini(cols, line.size()):
			var level: int = int(line[col])
			if level == ExplorationMapLayouts.EMPTY:
				img.set_pixel(col, row, COLOR_EMPTY)
			else:
				img.set_pixel(col, row, _height_color(level))
	_stamp_ramps(img, data.get("ramps"))
	_stamp_gaps(img, data.get("gaps"))
	_stamp_walkways(img, data.get("walkways"))
	_stamp_decorations(img, data.get("decorations"), grid)
	_stamp_points(img, data.get("mobs"), COLOR_MOB)
	_stamp_points(img, data.get("npcs"), COLOR_NPC)
	return ImageTexture.create_from_image(img)


static func _height_color(level: int) -> Color:
	var colors: Array[Color] = ProceduralTacticsArena.FLOOR_COLORS
	return colors[clampi(level, 0, colors.size() - 1)]


static func _stamp_ramps(img: Image, raw: Variant) -> void:
	if raw == null or not raw is Array:
		return
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var row: int = int(entry.get("row", -1))
		var col: int = int(entry.get("col", -1))
		if not _in_image(img, row, col):
			continue
		var avg: int = int(round((int(entry.get("from", 0)) + int(entry.get("to", 0))) / 2.0))
		img.set_pixel(col, row, _height_color(avg))


static func _stamp_gaps(img: Image, raw: Variant) -> void:
	if raw == null or not raw is Array:
		return
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var row: int = int(entry.get("row", -1))
		var col: int = int(entry.get("col", -1))
		if _in_image(img, row, col):
			img.set_pixel(col, row, COLOR_EMPTY)


static func _stamp_walkways(img: Image, raw: Variant) -> void:
	if raw == null or not raw is Array:
		return
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var row: int = int(entry.get("row", -1))
		var col: int = int(entry.get("col", -1))
		if not _in_image(img, row, col):
			continue
		img.set_pixel(col, row, _height_color(int(round(float(entry.get("height", 0))))))


static func _stamp_decorations(img: Image, raw: Variant, grid: Array) -> void:
	if raw == null or not raw is Array:
		return
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var row: int = int(entry.get("row", -1))
		var col: int = int(entry.get("col", -1))
		if not _in_image(img, row, col):
			continue
		var layer: String = str(entry.get("layer", "prop"))
		if layer == "floor":
			var level: int = 0
			if row < grid.size() and col < (grid[row] as Array).size():
				level = int(grid[row][col])
			var base: Color = COLOR_EMPTY if level == ExplorationMapLayouts.EMPTY else _height_color(level)
			img.set_pixel(col, row, base.lerp(COLOR_FLOOR_TINT, 0.55))
		else:
			img.set_pixel(col, row, COLOR_PROP)


static func _stamp_points(img: Image, raw: Variant, color: Color) -> void:
	if raw == null or not raw is Array:
		return
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var row: int = int(entry.get("row", -1))
		var col: int = int(entry.get("col", -1))
		if _in_image(img, row, col):
			img.set_pixel(col, row, color)


static func _in_image(img: Image, row: int, col: int) -> bool:
	return row >= 0 and col >= 0 and col < img.get_width() and row < img.get_height()


func _build_cells() -> void:
	var grid_size: float = _cell * 3.0 + _gap * 2.0
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.position = Vector2((_widget - grid_size) * 0.5, (_widget - grid_size) * 0.5)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", int(_gap))
	grid.add_theme_constant_override("v_separation", int(_gap))
	dial.add_child(grid)
	var mark_size: float = maxf(6.0, _cell * 0.25)
	for i: int in 9:
		var wrap: Control = Control.new()
		wrap.custom_minimum_size = Vector2(_cell, _cell)
		wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(wrap)
		var bg: ColorRect = ColorRect.new()
		bg.color = COLOR_EMPTY
		bg.size = Vector2(_cell, _cell)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(bg)
		var preview: TextureRect = TextureRect.new()
		preview.size = Vector2(_cell, _cell)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(preview)
		_previews.append(preview)
		if i == 4:
			var border: Panel = Panel.new()
			border.size = Vector2(_cell, _cell)
			border.mouse_filter = Control.MOUSE_FILTER_IGNORE
			border.add_theme_stylebox_override("panel", _here_border())
			wrap.add_child(border)
			var mark: ColorRect = ColorRect.new()
			mark.color = COLOR_MOB
			mark.size = Vector2(mark_size, mark_size)
			mark.position = Vector2((_cell - mark_size) * 0.5, (_cell - mark_size) * 0.5)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wrap.add_child(mark)


func _here_border() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.draw_center = false
	style.set_border_width_all(2)
	style.border_color = COLOR_HERE
	style.set_corner_radius_all(1)
	return style


func _paint() -> void:
	for i: int in 9:
		var dx: int = (i % 3) - 1
		var dy: int = int(i / 3) - 1
		var at: Vector2i = Vector2i(_coords.x + dx, _coords.y + dy)
		if ExplorationMapLayouts.map_reachable(at, _world_unlocked):
			_previews[i].texture = bake_thumb(at)
		else:
			_previews[i].texture = null
