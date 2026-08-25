class_name SpellShape
extends RefCounted

enum Type {
	SINGLE,
	BOX,
	LINE,
	CROSS,
	CIRCLE,
	CONE,
	RING,
	CUSTOM,
}


static func cells(
		origin: Vector2i,
		facing: Vector2i,
		shape: Type,
		size: int,
		size2: int = 0,
		custom: Array[Vector2i] = []
	) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dir: Vector2i = _cardinal(facing)
	match shape:
		Type.SINGLE:
			out.append(origin)
		Type.BOX:
			var r: int = maxi(0, size)
			for x: int in range(-r, r + 1):
				for y: int in range(-r, r + 1):
					out.append(origin + Vector2i(x, y))
		Type.LINE:
			out.append(origin)
			for i: int in range(1, maxi(1, size) + 1):
				out.append(origin + dir * i)
		Type.CROSS:
			out.append(origin)
			var arm: int = maxi(1, size)
			for i: int in range(1, arm + 1):
				out.append(origin + Vector2i(i, 0))
				out.append(origin + Vector2i(-i, 0))
				out.append(origin + Vector2i(0, i))
				out.append(origin + Vector2i(0, -i))
		Type.CIRCLE:
			var rad: int = maxi(0, size)
			for x: int in range(-rad, rad + 1):
				for y: int in range(-rad, rad + 1):
					if Vector2(x, y).length() <= float(rad) + 0.001:
						out.append(origin + Vector2i(x, y))
		Type.CONE:
			var length: int = maxi(1, size)
			var half: int = maxi(0, size2)
			out.append(origin)
			for d: int in range(1, length + 1):
				var w: int = half if half > 0 else int(floor(float(d) / 2.0))
				for s: int in range(-w, w + 1):
					out.append(origin + dir * d + _perp(dir) * s)
		Type.RING:
			var outer: int = maxi(1, size)
			var inner: int = clampi(size2, 0, outer)
			for x: int in range(-outer, outer + 1):
				for y: int in range(-outer, outer + 1):
					var cheb: int = maxi(absi(x), absi(y))
					if cheb <= outer and cheb >= inner:
						out.append(origin + Vector2i(x, y))
		Type.CUSTOM:
			if custom.is_empty():
				out.append(origin)
			else:
				for local: Vector2i in custom:
					out.append(origin + _rotate(local, dir))
	return _unique(out)


static func cardinal_from(from_cell: Vector2i, to_cell: Vector2i) -> Vector2i:
	return _cardinal(to_cell - from_cell)


static func leftover_after_push(distance: int, walkable_steps: int) -> int:
	return maxi(0, distance - maxi(0, walkable_steps))


static func collision_damage(leftover: int, per_tile: int, strength: int) -> int:
	var base: int = leftover * maxi(0, per_tile)
	return maxi(0, roundi(float(base) * (1.0 + float(maxi(0, strength)) / 100.0)))


static func _cardinal(v: Vector2i) -> Vector2i:
	if v == Vector2i.ZERO:
		return Vector2i(1, 0)
	if absi(v.x) >= absi(v.y):
		return Vector2i(signi(v.x), 0)
	return Vector2i(0, signi(v.y))


static func _perp(dir: Vector2i) -> Vector2i:
	return Vector2i(-dir.y, dir.x)


static func _rotate(local: Vector2i, facing: Vector2i) -> Vector2i:
	var dir: Vector2i = _cardinal(facing)
	return Vector2i(dir.x * local.x - dir.y * local.y, dir.y * local.x + dir.x * local.y)


static func _unique(cells: Array[Vector2i]) -> Array[Vector2i]:
	var seen: Dictionary = {}
	var out: Array[Vector2i] = []
	for c: Vector2i in cells:
		var key: String = "%d,%d" % [c.x, c.y]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(c)
	return out
