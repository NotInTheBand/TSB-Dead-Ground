extends RefCounted
## The folded paper map in the corner. Light paper is what this person has seen, the rest shows faint outlines only.
##
## The land is drawn once, as three pictures that lie on each other (faint, seen, looked into), and then only moved.
## What was seen is a small picture with one point for each half metre, which decides where the upper two show.
## Rays from the eyes of everybody who sees for this player fill it, a few in each view, so that no single view costs much.

const WIDE := 96.0          # metres from edge to edge
const RAYS := 5             # in each view
const NEVER := 0
const CODE := "shader_type canvas_item;
uniform sampler2D seen : filter_linear, repeat_disable;
uniform vec2 land = vec2(1.0);
uniform int layer = 0;
uniform float grey = 0.0;
uniform vec4 corner = vec4(0.0);
varying vec2 at;
varying vec2 where;
void vertex() { at = VERTEX; where = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() {
	vec2 s = texture(seen, at / land).rg;
	if (layer == 1) { COLOR.a *= smoothstep(0.35, 0.65, s.r); }
	if (layer == 2) { COLOR.a *= smoothstep(0.35, 0.65, s.g); }
	if (where.x - where.y > corner.x) { COLOR.a = 0.0; }
	if (grey > 0.0) { COLOR.rgb = mix(vec3(dot(COLOR.rgb, vec3(0.3, 0.59, 0.11))), COLOR.rgb, 0.35) * 0.62; }
}"

var s
var p                       # the sheet with the edge
var box: Control            # cuts off what lies outside
var layers: Array[Control] = []
var signs: Control          # people, the wedge, the folds
var scene := {}
var _mats: Array[ShaderMaterial] = []
var _area := Rect2(0, 0, 100, 100)
var _cell := 0.5
var _size := Vector2i.ZERO
var _wall := PackedInt32Array()      # 0 nothing, 1 hides, 2 + n a wall of building n, -1 - n door n
var _inside := PackedInt32Array()    # 0 outside, 1 + n in building n
var _points := PackedByteArray()     # two for each point: seen, looked into
var _image: Image
var _picture: ImageTexture
var _dirty := false
var _looks := {}                     # who: {ray, still, from, turned}, how far each has looked around
var _turn := 0                       # which of the others looks around now
var _last := []
var _doors := []
var _times := 1.0
var _houses := {}
var _camera := PackedVector2Array()  # the corners of what the picture shows, on the ground


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(_pressed)
	box = Control.new()
	box.clip_contents = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(box)
	var shader := Shader.new()
	shader.code = CODE
	for i in 4:
		var c := Control.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("layer", i)
		c.material = mat
		_mats.append(mat)
		box.add_child(c)
		if i < 3:
			layers.append(c)
			c.draw.connect(_draw_land.bind(c, i))
		else:
			signs = c
			c.draw.connect(_draw_signs)
	_blank(Vector2i(2, 2))


# ---------- the land

func set_scene(given: Dictionary) -> void:
	scene = given
	var look = s.look
	var z: Array = look.list(scene, "size")
	_area = Rect2(0, 0, 100, 100)
	if z.size() == 4 and z.all(func(v) -> bool: return v is float or v is int) and z[2] > z[0] and z[3] > z[1]:
		_area = Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1])
	_cell = maxf(0.5, sqrt(_area.size.x * _area.size.y / 250000.0))
	_blank(Vector2i(ceili(_area.size.x / _cell), ceili(_area.size.y / _cell)))
	_wall.clear()
	_wall.resize(_size.x * _size.y)
	_inside.clear()
	_inside.resize(_size.x * _size.y)
	_houses.clear()
	var houses: Array = look.list(scene, "buildings")
	for i in houses.size():
		var r := _rect(look.list(houses[i], "rect"))
		_houses[i] = r
		var a := _spot(r.position).clamp(Vector2i.ZERO, _size - Vector2i.ONE)
		var b := _spot(r.end - Vector2(0.01, 0.01)).clamp(Vector2i.ZERO, _size - Vector2i.ONE)
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				_inside[y * _size.x + x] = i + 1
	for w in look.list(scene, "walls"):
		if w is Dictionary and w.get("hides", true):
			_line(look.place(w.get("from")), look.place(w.get("to")), 1)
	for b in look.list(scene, "props"):
		if look.text(b, "blocks") == "both":
			var at: Vector2 = look.place(b.get("at"))
			var half: Vector2 = look.place(b.get("size"), Vector2.ONE) / 2.0
			if at.is_finite():
				_line(at - half, at + half, 1)
				_line(at + Vector2(half.x, -half.y), at + Vector2(-half.x, half.y), 1)
	for w in look.list(scene, "windows"):
		if w is Dictionary and int(look.num(w, "floor")) == 0:
			_line(look.place(w.get("from")), look.place(w.get("to")), 0)
	_doors.clear()
	for d in look.list(scene, "doors"):
		if d is Dictionary:
			_doors.append(d)
			_line(look.place(d.get("from")), look.place(d.get("to")), -_doors.size())
	for c in layers:
		c.queue_redraw()
	_last = []
	_looks.clear()


## What was seen so far, to keep between two evenings, and back.
func seen() -> PackedByteArray:
	return _points.compress(FileAccess.COMPRESSION_DEFLATE)


func take_seen(what: PackedByteArray) -> void:
	var got := what.decompress(_size.x * _size.y * 2, FileAccess.COMPRESSION_DEFLATE)
	if got.size() == _points.size():
		_points = got
		_dirty = true


func _blank(size: Vector2i) -> void:
	_size = size
	_points = PackedByteArray()
	_points.resize(size.x * size.y * 2)
	_image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RG8, _points)
	_picture = ImageTexture.create_from_image(_image)
	for mat in _mats:
		mat.set_shader_parameter("seen", _picture)


func _rect(r: Array) -> Rect2:
	return Rect2(r[0], r[1], r[2], r[3]).abs() if r.size() == 4 and r.all(func(v) -> bool: return v is float or v is int) else Rect2()


func _spot(at: Vector2) -> Vector2i:
	return Vector2i(((at - _area.position) / _cell).floor())


func _line(a: Vector2, b: Vector2, what: int) -> void:
	if not a.is_finite() or not b.is_finite():
		return
	var steps := mini(4000, ceili(a.distance_to(b) / (_cell * 0.5)) + 1)
	for i in steps + 1:
		var c := _spot(a.lerp(b, float(i) / steps))
		if c.x >= 0 and c.y >= 0 and c.x < _size.x and c.y < _size.y:
			_wall[c.y * _size.x + c.x] = what


## The land in its own pixels: `_times` pixels for one metre.
func _to(at: Vector2) -> Vector2:
	return (at - _area.position) * _times


func _draw_land(c: Control, layer: int) -> void:
	var look = s.look
	var all := Rect2(Vector2.ZERO, _area.size * _times)
	var faint := layer == 0
	if faint:
		c.draw_rect(all.grow(2000), Color("7e7864"))
	elif layer == 1:
		c.draw_rect(all, Color("c0b698"))
	var unit := maxf(1.0, s.look.m.one)
	var colours := {"road": Color("ddd6be"), "pavement": Color("cdc4a8"), "grass": Color("aeac83"), "yard": Color("b8ab88")}
	if layer < 2:
		for order in [["grass", "yard", "pavement"], ["road"]]:
			for g in look.list(scene, "ground"):
				var kind: String = look.text(g, "kind")
				if not kind in order:
					continue
				var r := _rect(look.list(g, "rect"))
				r = Rect2(_to(r.position), r.size * _times)
				if faint:
					if kind == "road":
						c.draw_rect(r, Color("8b856f"))
				else:
					if kind == "road":
						c.draw_rect(r.grow(unit), Color("7c745e"))
					c.draw_rect(r, colours.get(kind, Color("c0b698")))
			if not faint and order[0] == "road":       # crossings: no line across them
				for g in look.list(scene, "ground"):
					if look.text(g, "kind") == "road":
						var r := _rect(look.list(g, "rect"))
						c.draw_rect(Rect2(_to(r.position), r.size * _times), colours.road)
		if not faint:
			for b in look.list(scene, "props"):
				var at: Vector2 = look.place(b.get("at") if b is Dictionary else null)
				if not at.is_finite():
					continue
				var kind: String = look.text(b, "kind")
				if kind.contains("tree") or kind.contains("bush"):
					c.draw_circle(_to(at), maxf(2.0, 1.4 * _times), Color("7f8a5c"))
				elif look.text(b, "blocks") != "none":
					var half: Vector2 = look.place(b.get("size"), Vector2.ONE) / 2.0 * _times
					if half.x * half.y > 3.0:
						c.draw_set_transform(_to(at), look.num(b, "turn"))
						c.draw_rect(Rect2(-half, half * 2.0), Color("8f866b"))
						c.draw_rect(Rect2(-half, half * 2.0), Color("5e5643"), false, 1.0)
						c.draw_set_transform(Vector2.ZERO)
			for w in look.list(scene, "walls"):
				if look.text(w, "kind") in ["yard", "fence"]:
					c.draw_line(_to(look.place(w.get("from"), Vector2.ZERO)), _to(look.place(w.get("to"), Vector2.ZERO)), Color("4e4636"), 1.2 * unit)
	for i in _houses:
		var r: Rect2 = Rect2(_to(_houses[i].position), _houses[i].size * _times)
		if faint:
			c.draw_rect(r, Color("625c4b"), false, 1.2 * unit)
		elif layer == 1:
			c.draw_rect(r, Color("7e7257"))
			c.draw_rect(r, Color("4e4636"), false, 1.4 * unit)
		else:
			c.draw_rect(r, Color("b3a684"))
			c.draw_rect(r, Color("4e4636"), false, 1.4 * unit)
	if layer == 2:
		for w in look.list(scene, "walls"):
			if look.text(w, "kind") in ["inner", "house"]:
				c.draw_line(_to(look.place(w.get("from"), Vector2.ZERO)), _to(look.place(w.get("to"), Vector2.ZERO)), Color("4e4636"), 1.2 * unit)
	if layer > 0:
		for d in _doors:
			c.draw_line(_to(look.place(d.get("from"), Vector2.ZERO)), _to(look.place(d.get("to"), Vector2.ZERO)), Color("ddd6be"), 2.0 * unit)


# ---------- looking around

## Those who see for this player, their own person first: [who, at, facing, wide, far, near].
func _eyes(at: Vector2, facing: float) -> Array:
	var look = s.look
	var sight: Dictionary = look.dict(s.me, "sight")
	var out := [["", at, facing, clampf(look.num(sight, "wide", 1.75), 0.05, TAU), clampf(look.num(sight, "far", 32.0), 1.0, 120.0), clampf(look.num(sight, "near", 3.0), 0.0, 10.0)]]
	var list: Array = look.list(s.view, "eyes")
	for i in range(1, mini(list.size(), 5)):
		var e = list[i]
		if e is Dictionary:
			var there := Vector2(look.num(e, "x"), look.num(e, "z"))
			if there.is_finite():
				out.append([look.text(e, "who"), there, look.num(e, "look"), clampf(look.num(e, "width", 1.75), 0.05, TAU), clampf(look.num(e, "far", 32.0), 1.0, 120.0), clampf(look.num(e, "ear", 3.0), 0.0, 10.0)])
	return out


func _look_around(e: Array) -> void:
	var at: Vector2 = e[1]
	var facing: float = e[2]
	if not _area.has_point(at):
		return
	if not _looks.has(e[0]):
		_looks[e[0]] = {"ray": 0, "still": 0, "from": at, "turned": facing}
	var l: Dictionary = _looks[e[0]]
	if at.distance_squared_to(l.from) > 0.25 or absf(angle_difference(facing, l.turned)) > 0.05:
		l.still = 0
		l.from = at
		l.turned = facing
	var wide: float = e[3]
	var far: float = e[4]
	var near: float = e[5]
	var count := clampi(ceili(wide * far / (_cell * 2.2)), 8, 160)
	var round_ := 12
	if l.still > count + round_:
		return                          # everything from here has been looked at
	for i in RAYS:
		var n: int = (l.ray + i) % (count + round_)
		if n < count:
			# every seventh, so that the first ones already show the whole width
			var k := (n * 7) % count if count % 7 != 0 else n
			_cast(at, facing + (float(k) / (count - 1) - 0.5) * wide, far)
		else:
			_cast(at, TAU * (n - count) / round_, near)
	l.ray = (l.ray + RAYS) % (count + round_)
	l.still += RAYS


func _cast(from: Vector2, angle: float, far: float) -> void:
	var step := Vector2.from_angle(angle)
	var at := (from - _area.position) / _cell
	var w := _size.x
	var home := _inside[_at(at)]
	for i in int(far / _cell):
		var x := int(at.x)
		var y := int(at.y)
		if x < 1 or y < 1 or x >= w - 1 or y >= _size.y - 1:
			return
		var c := y * w + x
		var house := _inside[c]
		var wall := _wall[c]
		if house > 0 and house != home and _points[c * 2] == 0:
			_know(house - 1)            # whoever sees a wall knows the house, as on any map
		for q in [c, c + 1, c + w]:
			if _points[q * 2] == 0 or (_inside[q] > 0 and _points[q * 2 + 1] == 0):
				_points[q * 2] = 255
				if _inside[q] > 0 and (_inside[q] == home or wall <= 0):
					_points[q * 2 + 1] = 255
				_dirty = true
		if i > 1 and wall != 0 and (wall > 0 or not _is_open(-wall - 1)):
			return
		at += step


func _at(at: Vector2) -> int:
	return clampi(int(at.y), 0, _size.y - 1) * _size.x + clampi(int(at.x), 0, _size.x - 1)


func _know(house: int) -> void:
	var r: Rect2 = _houses[house]
	var a := _spot(r.position).clamp(Vector2i.ZERO, _size - Vector2i.ONE)
	var b := _spot(r.end - Vector2(0.01, 0.01)).clamp(Vector2i.ZERO, _size - Vector2i.ONE)
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			_points[(y * _size.x + x) * 2] = 255
	_dirty = true


func _is_open(n: int) -> bool:
	if n >= _doors.size():
		return true
	var d: Dictionary = _doors[n]
	var now: Dictionary = s.look.dict(s.look.dict(s.view, "doors"), s.look.text(d, "id"))
	return bool(now.get("open", d.get("open", false))) or bool(now.get("broken", false))


# ---------- showing it

func show(fresh: bool) -> void:
	var look = s.look
	var m: Dictionary = look.m
	if fresh:
		_lay()
	var at: Vector2 = look.place(s.me.get("at"))
	if not at.is_finite():
		at = _area.get_center()
	var facing: float = look.num(s.me, "facing")
	var down: bool = look.text(s.me, "state") in ["down", "dead"]
	var eyes := _eyes(at, facing)
	_look_around(eyes[0])
	if eyes.size() > 1:                     # the others take turns
		_turn = (_turn + 1) % (eyes.size() - 1)
		_look_around(eyes[1 + _turn])
	if _dirty and s.turn % 4 == 0:
		_dirty = false
		_image.set_data(_size.x, _size.y, false, Image.FORMAT_RG8, _points)
		_picture.update(_image)
	var inner: float = m.map - 4
	var off := Vector2(inner, inner) / 2.0 - _to(at)
	var all := _area.size * _times
	for k in 2:
		off[k] = roundf(clampf(off[k], inner - all[k], 0.0) if all[k] > inner else (inner - all[k]) / 2.0)
	var people := []
	for f in look.list(s.view, "friends"):
		var id: String = look.text(f, "id")
		var state: String = look.text(f, "state")
		if state == "dead":
			people.append(null)
			continue
		var there: Vector2 = look.place(look.dict(look.dict(s.view, "seen"), id).get("at"))
		var heard: Dictionary = look.dict(f, "heard")
		if there.is_finite():
			people.append([there.snappedf(0.2), 0.0, 1.0, state])
		elif look.place(heard.get("at")).is_finite():
			people.append([look.place(heard.get("at")), clampf(look.num(heard, "off", 5.0), 1.0, 60.0), snappedf(clampf(1.0 - look.num(heard, "age") / 20.0, 0.25, 1.0), 0.05), state])
		else:
			people.append(null)
	var own: Array = s.men().map(func(o) -> Array: return [look.place(o.get("at")).snappedf(0.2), look.text(o, "is") == "down"]).filter(func(o) -> bool: return o[0].is_finite())
	var now := [at.snappedf(0.1), snappedf(facing, 0.02), off, people, down, look.dict(s.me, "sight"), look.dict(s.me, "car").is_empty(),
		eyes.map(func(e): return [e[1].snappedf(0.2), snappedf(e[2], 0.04), e[3], e[4]]), own, look.place(s.goal().get("at"))]
	if not fresh and now == _last:
		return
	if _last.is_empty() or _last[4] != down or fresh:
		for mat in _mats:
			mat.set_shader_parameter("grey", 1.0 if down else 0.0)
	_last = now.duplicate(true)
	for c in layers:
		c.position = off
	signs.queue_redraw()


## Which part of the ground the picture shows: far left, far right, near right, near left. North stays up here, so this
## says how the camera is turned.
func show_camera(corners: PackedVector2Array) -> void:
	if corners.size() != 4:
		return
	for i in 4:
		if _camera.size() != 4 or corners[i].distance_to(_camera[i]) > 0.15:
			_camera = corners
			signs.queue_redraw()
			return


func _lay() -> void:
	var m: Dictionary = s.look.m
	var my: int = m.H - m.map
	p.begin(Rect2(0, my, m.map, m.map))
	p.plate(0, my, m.map, m.map, Color("6f6a59"), s.look.TAPE_INK, {})
	p.spot("map", 0, my, m.map, m.map)
	p.done()
	box.position = Vector2(2, 2)
	box.size = Vector2(m.map - 4, m.map - 4)
	signs.size = box.size
	_times = (m.map - 4) / WIDE
	for i in 4:
		_mats[i].set_shader_parameter("land", Vector2(_size) * _cell * _times)
		_mats[i].set_shader_parameter("corner", Vector4(p.global_position.x + m.map - m.cut - 1 - p.global_position.y, 0, 0, 0))
	for c in layers:
		c.queue_redraw()


func _draw_signs() -> void:
	if _last.is_empty():
		return
	var look = s.look
	var m: Dictionary = look.m
	var u: float = m.map / 240.0            # the art team drew it 240 wide
	var side: float = m.map - 4
	var off: Vector2 = _last[2]
	var at: Vector2 = off + _to(_last[0])
	var facing: float = _last[1]
	var dark := Color("14181a")
	var pale := Color("f7f3e2")
	if _last[4]:
		signs.draw_circle(at, 18 * u, Color(pale, 0.7))
		signs.draw_arc(at, 18 * u, 0, TAU, 32, Color(dark, 0.55), 1.0, true)
	else:
		_fan(at, facing, _last[7][0][2], _last[7][0][3], 1.0)
	if _camera.size() == 4:
		var edge := PackedVector2Array()
		for c in _camera:
			edge.append(off + _to(c))
		edge.append(edge[0])
		signs.draw_polyline(edge, Color(dark, 0.45), 3.0 * u, true)
		signs.draw_polyline(edge, Color(1, 1, 1, 0.8), 1.4 * u, true)
		signs.draw_line(edge[0], edge[1], dark, 4.6 * u, true)			# the far side is the one on top of the window
		signs.draw_line(edge[0], edge[1], Color.WHITE, 2.6 * u, true)
	for i in range(1, _last[7].size()):     # whoever sees for this player: the same light, a thinner edge, and a dot where they stand
		var e: Array = _last[7][i]
		var there: Vector2 = off + _to(e[0])
		_fan(there, e[1], e[2], e[3], 0.7)
		signs.draw_circle(there, 3.6 * u, dark)
		signs.draw_circle(there, 2.4 * u, pale)
	var goal: Vector2 = _last[9]
	if goal.is_finite():
		var there := (off + _to(goal)).clamp(Vector2(10, 10) * u, Vector2(side, side) - Vector2(10, 10) * u)
		var flag = look.picture("goal-mark", 20 * u / 32.0)
		if flag != null:
			signs.draw_texture_rect(flag, Rect2(there - Vector2(10, 10) * u, Vector2(20, 20) * u), false)
	for o in _last[8]:                      # one's hired men: small white dots
		var there: Vector2 = (off + _to(o[0])).clamp(Vector2(5, 5) * u, Vector2(side, side) - Vector2(5, 5) * u)
		signs.draw_circle(there, 5.2 * u, dark)
		signs.draw_circle(there, 3.6 * u, look.DOWN if o[1] else Color.WHITE)
	for i in mini(3, _last[3].size()):
		var f = _last[3][i]
		if f == null:
			continue
		var c: Color = look.PATCH_COLOURS[look.PATCHES[i]]
		var there: Vector2 = off + _to(f[0])
		if f[1] > 0.0:
			var r := maxf(9 * u, f[1] * _times)
			signs.draw_circle(there, r, Color(c, 0.22 * f[2]))
			var bits := maxi(8, roundi(TAU * r / (7 * u)))
			for k in bits:
				signs.draw_arc(there, r, TAU * k / bits, TAU * (k + 0.57) / bits, 4, Color(dark, 0.4 + 0.6 * f[2]), 1.5 * u, true)
		there = there.clamp(Vector2(8, 8) * u, Vector2(side, side) - Vector2(8, 8) * u)
		_patch(there, i, c, f[2], 14 * u / 24.0)
		if f[3] == "down":
			signs.draw_rect(Rect2(there + Vector2(-15, 9) * u, Vector2(30, 13) * u), dark)
			signs.draw_circle(there + Vector2(-9, 15) * u, 2.5 * u, look.DOWN)
			signs.draw_rect(Rect2(there + Vector2(-5, 14.5) * u, Vector2(15, 3) * u), look.DOWN)
	signs.draw_set_transform(at, facing + PI / 2.0, Vector2(u, u))
	if _last[6]:
		var arrow := PackedVector2Array([Vector2(0, -12), Vector2(8.5, 8.5), Vector2(0, 4.5), Vector2(-8.5, 8.5)])
		signs.draw_colored_polygon(arrow, Color.WHITE)
		arrow.append(arrow[0])
		signs.draw_polyline(arrow, dark, 2.5, true)
	else:
		var car := PackedVector2Array([Vector2(-6, -11), Vector2(6, -11), Vector2(8, -6), Vector2(8, 11), Vector2(-8, 11), Vector2(-8, -6)])
		signs.draw_colored_polygon(car, Color("edebe0"))
		car.append(car[0])
		signs.draw_polyline(car, dark, 2.5, true)
		signs.draw_line(Vector2(-5, -5), Vector2(5, -5), dark, 2.0)
	signs.draw_set_transform(Vector2.ZERO)
	for k in [80, 160]:                     # the folds of the paper
		for d in [[0.0, Color("2b2820", 0.32)], [1.5, Color(1, 1, 1, 0.16)]]:
			signs.draw_line(Vector2(k * u + d[0], 0), Vector2(k * u + d[0], side), d[1], 1.5)
			if k == 80:
				signs.draw_line(Vector2(0, 120 * u + d[0]), Vector2(side, 120 * u + d[0]), d[1], 1.5)
	var paper = look.tile("paper")
	if paper != null:
		signs.draw_texture_rect(paper, Rect2(Vector2.ZERO, Vector2(side, side)), true)


func _fan(at: Vector2, facing: float, wide: float, far: float, strong: float) -> void:
	var pale := Color("f7f3e2")
	var fan := PackedVector2Array([at])
	var shades := PackedColorArray([Color(pale, 0.8 * strong)])
	for i in 21:
		fan.append(at + Vector2.from_angle(facing + (i / 20.0 - 0.5) * wide) * maxf(far, 2.0) * _times)
		shades.append(Color(pale, 0.12 * strong))
	signs.draw_polygon(fan, shades)
	fan.append(at)
	signs.draw_polyline(fan, Color(Color("14181a"), 0.55 * strong), 1.0, true)


func _patch(at: Vector2, i: int, c: Color, strong: float, u: float) -> void:
	var shape: PackedVector2Array = [PackedVector2Array([Vector2(0, -9), Vector2(10, 8), Vector2(-10, 8)]),
		PackedVector2Array([Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)]),
		PackedVector2Array([Vector2(0, -10.5), Vector2(10.5, 0), Vector2(0, 10.5), Vector2(-10.5, 0)])][i]
	signs.draw_set_transform(at, 0.0, Vector2(u, u))
	signs.draw_colored_polygon(shape, Color(c, strong))
	shape.append(shape[0])
	signs.draw_polyline(shape, Color("14181a", strong), 3.0, true)
	signs.draw_set_transform(Vector2.ZERO)


## The place in the scene under a point of the window.
func place_of(at: Vector2) -> Vector2:
	return (at - p.position - box.position - layers[0].position) / _times + _area.position


func _pressed(_id: String, button: int) -> void:
	s.map_was_pressed(place_of(s.pointer), button)
