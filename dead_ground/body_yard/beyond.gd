extends RefCounted
## The land behind the last wall that one can get to. A town doesn't end in a black edge: there are yards, roofs, fences
## and trees that fade away. All of it is only to look at, dim, and never where somebody can walk.
##   make(host, scene, K, stuff)     then `picture` and `area` for ground.gdshader

const FADES := 34.0			# metres until nothing is left
const OUT := 44.0			# metres around the scene
const COARSE := 2.0
const KEEP := 1.6			# metres from anywhere one can walk

var picture: ImageTexture
var area := Rect2()

var _fine := 0.5
var _wide := Vector2i.ZERO
var _spots := PackedByteArray()		# 0 not reached, 1 something in the way, 2 somebody can get there
var _size := Rect2()
var _cols := 0
var _rows := 0
var _off := PackedFloat32Array()	# metres from where one can walk, on the coarse net


func make(host: Node3D, scene: Dictionary, K, stuff) -> void:
	var s: Array = scene.size
	_size = Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1])
	area = _size.grow(OUT)
	_reach(scene)
	_measure()
	_paint()
	_build(host, scene, K, stuff)


# ------------------------------------------------------------------ where can one get to

func _reach(scene: Dictionary) -> void:
	_fine = maxf(0.5, sqrt(_size.get_area() / 90000.0))
	_wide = Vector2i(ceili(_size.size.x / _fine), ceili(_size.size.y / _fine))
	_spots.resize(_wide.x * _wide.y)
	_spots.fill(0)
	for b in scene.get("buildings", []):
		if not b.get("enter", false):
			var a := _spot(Vector2(b.rect[0], b.rect[1])).clamp(Vector2i.ZERO, _wide - Vector2i.ONE)
			var e := _spot(Vector2(b.rect[0] + b.rect[2], b.rect[1] + b.rect[3])).clamp(Vector2i.ZERO, _wide - Vector2i.ONE)
			for y in range(a.y, e.y + 1):
				for x in range(a.x, e.x + 1):
					_spots[y * _wide.x + x] = 1
	for p in scene.get("props", []):
		if p.get("blocks", "none") != "none":
			var half := Vector2(p.get("size", [1, 1])[0], p.get("size", [1, 1])[1]) * 0.5
			var turn: float = p.get("turn", 0.0)
			for i in ceili(half.y * 2.0 / _fine) + 1:
				var across := minf(-half.y + i * _fine, half.y)
				_line({"from": _plain(p.at, Vector2(-half.x, across).rotated(turn)), "to": _plain(p.at, Vector2(half.x, across).rotated(turn))}, 1)
	for w in scene.get("walls", []):
		_line(w, 1)
	for w in scene.get("windows", []):
		if int(w.get("floor", 0)) == 0:
			_line(w, 1)
	for d in scene.get("doors", []):
		_line(d, 1 if d.get("stays", "") != "" else 0)		# some never open
	var next := PackedInt32Array()
	for p in scene.get("start", []):
		var c := _spot(Vector2(p[0], p[1])).clamp(Vector2i.ZERO, _wide - Vector2i.ONE)
		next.append(c.y * _wide.x + c.x)
	for i in next:
		_spots[i] = 2
	while not next.is_empty():
		var i := next[next.size() - 1]
		next.resize(next.size() - 1)
		var x := i % _wide.x
		if x > 0 and _spots[i - 1] == 0:
			_spots[i - 1] = 2
			next.append(i - 1)
		if x < _wide.x - 1 and _spots[i + 1] == 0:
			_spots[i + 1] = 2
			next.append(i + 1)
		if i >= _wide.x and _spots[i - _wide.x] == 0:
			_spots[i - _wide.x] = 2
			next.append(i - _wide.x)
		if i + _wide.x < _spots.size() and _spots[i + _wide.x] == 0:
			_spots[i + _wide.x] = 2
			next.append(i + _wide.x)


func _plain(at: Array, by: Vector2) -> Array:
	return [at[0] + by.x, at[1] + by.y]


func _spot(at: Vector2) -> Vector2i:
	return Vector2i(((at - _size.position) / _fine).floor())


func _line(w: Dictionary, what: int) -> void:
	var a := Vector2(w.from[0], w.from[1])
	var b := Vector2(w.to[0], w.to[1])
	var steps := ceili(a.distance_to(b) / (_fine * 0.4)) + 1
	var before := Vector2i(-1, -1)
	for i in steps + 1:
		var c := _spot(a.lerp(b, float(i) / steps))
		for q in [c, Vector2i(before.x, c.y)] if before.x >= 0 else [c]:		# no gap at a corner of the net
			if q.x >= 0 and q.y >= 0 and q.x < _wide.x and q.y < _wide.y:
				_spots[q.y * _wide.x + q.x] = what
		before = c


## Metres from where one can walk, in two passes over a coarse net. House and wall count as the place itself.
func _measure() -> void:
	_cols = ceili(area.size.x / COARSE) + 1
	_rows = ceili(area.size.y / COARSE) + 1
	_off.resize(_cols * _rows)
	_off.fill(999.0)
	for y in _wide.y:
		for x in _wide.x:
			if _spots[y * _wide.x + x] == 2:
				var c := (_size.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * _fine - area.position) / COARSE
				_off[roundi(c.y) * _cols + roundi(c.x)] = 0.0
	for way in [1, -1]:
		for n in _rows * _cols:
			var i: int = n if way == 1 else _rows * _cols - 1 - n
			var x: int = i % _cols
			var y: int = i / _cols
			var least := _off[i]
			for q in [[-way, 0, 1.0], [0, -way, 1.0], [-way, -way, 1.414], [way, -way, 1.414]]:
				var u: int = x + q[0]
				var v: int = y + q[1]
				if u >= 0 and v >= 0 and u < _cols and v < _rows:
					least = minf(least, _off[v * _cols + u] + q[2] * COARSE)
			_off[i] = least


func off(at: Vector2) -> float:
	var c := ((at - area.position) / COARSE).round()
	return _off[clampi(int(c.y), 0, _rows - 1) * _cols + clampi(int(c.x), 0, _cols - 1)]


func _paint() -> void:
	var im := Image.create_empty(_cols, _rows, false, Image.FORMAT_R8)
	for i in _cols * _rows:
		var d := _off[i]
		im.set_pixel(i % _cols, i / _cols, Color(0.0 if d < COARSE else 1.0 - smoothstep(3.0, FADES, d), 0, 0))
	picture = ImageTexture.create_from_image(im)
	# the points lie on the corners of the net, the picture has them in the middle of its own
	area = Rect2(area.position - Vector2.ONE * COARSE * 0.5, Vector2(_cols, _rows) * COARSE)


# ------------------------------------------------------------------ what stands there

func _build(host: Node3D, scene: Dictionary, K, stuff) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(scene.id) + 5
	var town: bool = scene.get("buildings", []).size() >= 4		# a camp in the fields has only trees around it
	var taken: Array[Rect2] = []
	for b in scene.get("buildings", []):
		taken.append(Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).grow(1.2))
	for g in scene.get("ground", []):
		if g.kind == "road":
			taken.append(Rect2(g.rect[0], g.rect[1], g.rect[2], g.rect[3]).grow(0.5))
	var k = K.new()
	var base := area.position + Vector2(2, 2)
	var fence := Color("#2a2620")
	if town:
		# plots in rows, each with a house or a shed, a fence around it and something in the garden
		var plot := Vector2(15.0, 17.0)
		for y in int(area.size.y / plot.y):
			for x in int(area.size.x / plot.x):
				var r := Rect2(base + Vector2(x, y) * plot, plot)
				for side in [[r.position, Vector2(r.end.x, r.position.y)], [r.position, Vector2(r.position.x, r.end.y)]]:
					if dice.randf() < 0.85:
						_fence(k, K, side[0], side[1], fence, taken, dice)
				if dice.randf() < 0.8:
					var big := dice.randf() < 0.6
					var z := Vector2(dice.randf_range(7.0, 9.5), dice.randf_range(5.5, 7.5)) if big else Vector2(dice.randf_range(3.0, 4.5), dice.randf_range(2.5, 3.5))
					if dice.randf() < 0.4:
						z = Vector2(z.y, z.x)
					var high := dice.randf_range(3.0, 3.8) if big else 2.3
					_house(k, K, Rect2(r.position + (plot - z) * Vector2(dice.randf_range(0.2, 0.8), dice.randf_range(0.2, 0.8)), z), high, dice, taken)
	var tries := int(area.get_area() / (70.0 if town else 45.0))
	for i in mini(tries, 2600):
		var at := area.position + Vector2(dice.randf(), dice.randf()) * area.size
		var d := off(at)
		var h := dice.randf_range(4.5, 7.5)
		# out in the fields the wood begins a little behind the edge and gets thicker
		if d < h * 0.8 + KEEP or d > FADES or not town and dice.randf() > smoothstep(5.0, 22.0, d) + 0.12:
			continue
		if taken.any(func(t): return t.has_point(at)):
			continue
		taken.append(Rect2(at - Vector2(1.4, 1.4), Vector2(2.8, 2.8)))
		_tree(k, K, Vector3(at.x, 0, at.y), h, dice)
	if k.is_empty():
		return
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://dead_ground/body_yard/shaders/beyond.gdshader")
	paint.set_shader_parameter("beyond", picture)
	paint.set_shader_parameter("beyond_area", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
	m.material_override = paint
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(m)


## Is all of it far enough from where people walk, and does it hide none of that from above?
func _is_free(r: Rect2, high: float, taken: Array[Rect2]) -> bool:
	for t in taken:
		if t.intersects(r):
			return false
	var most := 0.0
	for u in [0.0, 0.5, 1.0]:
		for v in [0.0, 0.5, 1.0]:
			var d := off(r.position + r.size * Vector2(u, v))
			if d < high * 0.8 + KEEP:
				return false
			most = maxf(most, d)
	return most < FADES


func _house(k, K, r: Rect2, high: float, dice: RandomNumberGenerator, taken: Array[Rect2]) -> void:
	var rise := minf(r.size.x, r.size.y) * 0.32
	if not _is_free(r, high + rise, taken):
		return
	taken.append(r.grow(1.0))
	var c := Color("#4a4238").lightened(dice.randf() * 0.12)
	k.box(K.PLAIN, Vector3(r.get_center().x, high * 0.5, r.get_center().y), Vector3(r.size.x, high, r.size.y), c)
	k.gable(K.PLAIN, r, high, rise, 0.4, Color("#c9ced6"), K.PLAIN, c)
	var chimney := r.position + r.size * Vector2(0.35, 0.4)
	k.box(K.PLAIN, Vector3(chimney.x, high + rise * 0.9, chimney.y), Vector3(0.6, 1.5, 0.6), Color("#3a302b"))
	# dark windows on the side that one sees from the south
	for i in int(r.size.x / 2.6):
		k.box(K.PLAIN, Vector3(r.position.x + 1.4 + i * 2.5, high * 0.52, r.end.y + 0.02), Vector3(0.9, 1.1, 0.06), Color("#0c0f12"))


func _fence(k, K, a: Vector2, b: Vector2, c: Color, taken: Array[Rect2], dice: RandomNumberGenerator) -> void:
	var n := int(a.distance_to(b) / 2.5)
	for i in n:
		var u := a.lerp(b, float(i) / n)
		var v := a.lerp(b, float(i + 1) / n)
		var r := Rect2(u, Vector2.ZERO).expand(v).grow(0.1)
		if dice.randf() < 0.18 or not _is_free(r, 1.0, taken):		# old ones, with gaps
			continue
		k.wall(K.PLAIN, u, v, 0.2, 0.95, 0.06, c)
		k.wall(K.PLAIN, u, v, 0.95, 1.01, 0.1, Color("#c9ced6"))


## Few parts, because there are hundreds: a trunk and some branches, or a fir.
func _tree(k, K, at: Vector3, h: float, dice: RandomNumberGenerator) -> void:
	var bark := Color("#1d1a17")
	if dice.randf() < 0.35:
		var green := Color("#1b231f")
		for i in 3:
			var low := h * (0.12 + 0.27 * i)
			k.pole(K.PLAIN, at + Vector3(0, low, 0), at + Vector3(0, low + h * 0.42, 0), h * (0.24 - 0.06 * i), 0.03, green, 6)
		return
	k.pole(K.PLAIN, at, at + Vector3(0.1, h * 0.5, 0), 0.16, 0.1, bark, 4)
	for i in 6:
		var a := at + Vector3(0.1, h * dice.randf_range(0.35, 0.5), 0)
		var way := Vector3(dice.randf_range(-1, 1), dice.randf_range(0.5, 1.3), dice.randf_range(-1, 1)).normalized()
		var b := a + way * h * 0.32
		k.pole(K.PLAIN, a, b, 0.08, 0.04, bark, 3)
		k.pole(K.PLAIN, b, b + (way + Vector3(dice.randf_range(-1, 1), 0.2, dice.randf_range(-1, 1)) * 0.7) * h * 0.18, 0.04, 0.015, bark, 3)
