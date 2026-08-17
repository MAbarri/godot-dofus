class_name SpellFxSprite
extends Sprite3D

const FPS: float = 8.0
const SINGLE_HOLD: float = 0.35

var _t: float = 0.0
var _loop: bool = false
var _finished: bool = false
var _cols: int = 1


func configure(path: String, looping: bool) -> bool:
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return false
	texture = tex
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	transparent = true
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	shaded = false
	double_sided = true
	render_priority = 2
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	pixel_size = 0.01
	centered = true
	var cell: int = maxi(tex.get_height(), 1)
	vframes = 1
	hframes = maxi(int(tex.get_width() / cell), 1)
	_cols = hframes
	_loop = looping
	frame = 0
	_t = 0.0
	_finished = false
	return true


func advance(delta: float) -> void:
	if _finished or texture == null:
		return
	_t += delta
	if _loop:
		if _cols > 1:
			frame = int(_t * FPS) % _cols
		return
	if _cols <= 1:
		if _t >= SINGLE_HOLD:
			_finished = true
		return
	var idx: int = int(_t * FPS)
	if idx >= _cols:
		frame = _cols - 1
		_finished = true
	else:
		frame = idx


func is_finished() -> bool:
	return _finished
