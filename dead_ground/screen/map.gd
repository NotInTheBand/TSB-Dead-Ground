extends RefCounted
## The folded paper map in the corner. Light paper is what this person has seen, the rest shows faint outlines only.
##
## The land is drawn once, as three pictures that lie on each other (faint, seen, looked into), and then only moved.
## What was seen is a small picture with one point for each half metre, which decides where the upper two show.
## Rays from the eyes of everybody who sees for this player fill it, a few in each view, so that no single view costs much.

const WIDE := 96.0          # metres from edge to edge
const TURN := -2.5          # degrees
const ROUND := 1.5          # metres around a house while one is inside: then the paper is its plan
const DIM := 0.68           # of the paper: white it would be the brightest thing on a dark street
const AHEAD := 60.0         # metres around the paper that are drawn along on a large land, so that it isn't drawn anew at each step
const RAYS := 5             # in each view
const NEVER := 0
const CODE := "shader_type canvas_item;
uniform sampler2D seen : filter_linear, repeat_disable;
uniform vec2 land = vec2(1.0);
uniform int layer = 0;
uniform float grey = 0.0;
uniform float dim = 1.0;
uniform vec2 off = vec2(0.0);
uniform float side = 256.0;
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec2 s = texture(seen, at / land).rg;
	if (layer == 1) { COLOR.a *= smoothstep(0.35, 0.65, s.r); }
	if (layer == 2) { COLOR.a *= smoothstep(0.35, 0.65, s.g); }
	vec2 on = at + off;
	if (on.x < 0.0 || on.y < 0.0 || on.x > side || on.y > side) { COLOR.a = 0.0; }
	COLOR.rgb *= dim;
	if (grey > 0.0) { COLOR.rgb = mix(vec3(dot(COLOR.rgb, vec3(0.3, 0.59, 0.11))), COLOR.rgb, 0.35) * 0.62; }
}"

var s
var p                       # the sheet with the edge
var k
var box: Control            # the paper, turned a little. The shader cuts off what lies outside, because the engine only can straight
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
var _shown := Rect2()                # on a large land only what lies in here is drawn: a whole city is thousands of orders in every picture
var _inside_of := -1                 # the house whose plan the paper is now, -1 for the street
var _camera := PackedVector2Array()  # the corners of what the picture shows, on the ground


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(_pressed)
	k = s._lib.of("screen/kit").new(s)
	box = Control.new()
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

## A large land has its houses and streets in its cities' files. For paper their outlines are enough.
func _of_land(given: Dictionary) -> Dictionary:
	var look = s.look
	var lib = s._lib
	var out := given.duplicate()
	out.buildings = []
	out.ground = []
	out.ways = []
	for g in look.list(given, "ground"):            # country roads are pieces that run from north to south, turned about the middle of the whole
		if look.text(g, "kind") == "road" and g.has("slant"):
			var r := _rect(look.list(g, "rect"))
			var mid := _rect(look.list(g, "of")).get_center()
			var ends := [Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y)].map(func(v: Vector2) -> Vector2: return mid + (v - mid).rotated(g.slant))
			out.ways.append({"kind": "main" if r.size.x > 5.0 else "country", "width": r.size.x, "from": [ends[0].x, ends[0].y], "to": [ends[1].x, ends[1].y]})
	var land: Dictionary = look.dict(given, "land")
	var plans: Dictionary = lib.json_kept("data/plans")
	var plots = lib.of("rules/plots")
	for c in look.list(land, "cities"):
		var city: Dictionary = lib.json_kept("data/land/" + look.text(c, "id"))
		for q in look.list(city, "plots"):
			var r: Rect2 = plots.rect_of(plans[q.plan], q)
			out.buildings.append({"rect": [r.position.x, r.position.y, r.size.x, r.size.y]})
		out.ways.append_array(look.list(city, "streets"))
		out.ground.append_array(look.list(city, "ground"))
	for e in look.list(land, "places"):
		if not e.has("scene") and not e.has("origin") or e.has("city"):
			continue
		var there: Dictionary = lib.json_kept("data/scenes/" + look.text(e, "scene", look.text(e, "id")))
		var by: Vector2 = look.place(e.get("origin"), Vector2.ZERO)
		for b in look.list(there, "buildings"):
			var r := _rect(look.list(b, "rect"))
			out.buildings.append({"rect": [r.position.x + by.x, r.position.y + by.y, r.size.x, r.size.y]})
		for g in look.list(there, "ground"):
			if look.text(g, "kind") == "road":
				var r := _rect(look.list(g, "rect"))
				out.ground.append({"kind": "road", "rect": [r.position.x + by.x, r.position.y + by.y, r.size.x, r.size.y]})
	return out


func _is_near(r: Rect2) -> bool:
	return not scene.has("land") or _shown.intersects(r)


## Woods, water and roads of a large land, as they are printed on any map: everybody who has the paper knows them.
func draw_country(c: Control, layer: int) -> void:
	var look = s.look
	if not scene.has("land") or layer > 1:
		return
	var on: Dictionary = s._lib.json_kept("data/land/sheet")
	var faint := layer == 0
	for w in look.list(on, "woods"):
		var points := PackedVector2Array()
		for v in w:
			points.append(_to(look.place(v, Vector2.ZERO)))
		if points.size() > 2 and not Geometry2D.triangulate_polygon(points).is_empty():
			c.draw_colored_polygon(points, Color("6f7259") if faint else Color("a3a87c"))
	var water := Color("5f6d70") if faint else Color("93a9ae")
	var lake: Dictionary = look.dict(on, "lake")
	if lake.has("radii"):
		var shore := PackedVector2Array()
		for i in 48:
			shore.append(_to(look.place(lake.at, Vector2.ZERO)) + Vector2.from_angle(TAU * i / 48.0) * look.place(lake.radii, Vector2.ONE) * _times)
		c.draw_colored_polygon(shore, water)
	var river := PackedVector2Array()
	for v in look.list(look.dict(on, "river"), "points"):
		river.append(_to(look.place(v, Vector2.ZERO)))
	if river.size() > 1:
		c.draw_polyline(river, water, look.num(look.dict(on, "river"), "width", 20.0) * _times)
	for edge in [true, false]:
		for w in look.list(scene, "ways"):
			if faint and (edge or not look.text(w, "kind") in ["main", "country"]):
				continue
			if c in layers and not _is_near(Rect2(look.place(w.get("from"), Vector2.ZERO), Vector2.ZERO).expand(look.place(w.get("to"), Vector2.ZERO)).grow(10.0)):
				continue
			var wide: float = look.num(w, "width", 5.0) * _times
			if edge:
				wide += 2.0 * maxf(1.0, look.m.one) if _times > 0.5 else 1.5 * _times
			c.draw_line(_to(look.place(w.get("from"), Vector2.ZERO)), _to(look.place(w.get("to"), Vector2.ZERO)),
				Color("958e76") if faint else Color("7c745e") if edge else Color("ddd6be"), wide)


func set_scene(given: Dictionary) -> void:
	scene = given if not given.has("land") else _of_land(given)
	var look = s.look
	var z: Array = look.list(scene, "size")
	_area = Rect2(0, 0, 100, 100)
	if z.size() == 4 and z.all(func(v) -> bool: return v is float or v is int) and z[2] > z[0] and z[3] > z[1]:
		_area = Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1])
	# On a large land three metres: coarser and nobody could tell the streets, finer and each step would send megabytes to the card.
	_cell = maxf(0.5, sqrt(_area.size.x * _area.size.y / (1000000.0 if scene.has("land") else 250000.0)))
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
				if scene.has("land"):           # their walls are in the blocks, which the paper doesn't know
					_wall[y * _size.x + x] = 1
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
	_inside_of = -1
	_doors.clear()
	for d in look.list(scene, "doors"):
		if d is Dictionary:
			_doors.append(d)
			_line(look.place(d.get("from")), look.place(d.get("to")), -_doors.size())
	for c in layers:
		c.queue_redraw()
	_shown = Rect2()
	_last = []
	_looks.clear()


## What was seen so far, for a save (screen.gd, `kept`), and back. Some kilobytes in about 2 ms, however much was seen.
func seen() -> PackedByteArray:
	return _points.compress(FileAccess.COMPRESSION_ZSTD)


func take_seen(what: PackedByteArray) -> void:
	if what.size() < 8:
		return
	var got := what.decompress(_size.x * _size.y * 2, FileAccess.COMPRESSION_ZSTD)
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
	var unit := maxf(1.0, s.look.m.one) if _times > 1.0 else 1.0
	if _inside_of >= 0:                     # a plan has walls that one can see
		unit *= 2.4
	draw_country(c, layer)
	var colours := {"road": Color("ddd6be"), "pavement": Color("cdc4a8"), "grass": Color("aeac83"), "yard": Color("b8ab88"), "ice": Color("a9babd")}
	if layer < 2:
		for order in [["grass", "yard", "pavement", "ice"], ["road"]]:
			for g in look.list(scene, "ground"):
				var kind: String = look.text(g, "kind")
				if not kind in order:
					continue
				var r := _rect(look.list(g, "rect"))
				if not _is_near(r):
					continue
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
						if not _is_near(r):
							continue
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
						var round_ := _put([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)], _to(at), look.num(b, "turn"), 1.0)
						c.draw_colored_polygon(round_, Color("8f866b"))
						round_.append(round_[0])
						c.draw_polyline(round_, Color("5e5643"), 1.0)
			for w in look.list(scene, "walls"):
				if look.text(w, "kind") in ["yard", "fence"]:
					c.draw_line(_to(look.place(w.get("from"), Vector2.ZERO)), _to(look.place(w.get("to"), Vector2.ZERO)), Color("4e4636"), 1.2 * unit)
	for i in _houses:
		if not _is_near(_houses[i]):
			continue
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


## The house around this place, if one can go into it and its walls are known. Large lands have only outlines.
func _house_at(at: Vector2) -> int:
	if scene.has("land") or not s.look.dict(s.me, "car").is_empty():
		return -1
	if _inside_of >= 0 and _houses[_inside_of].grow(0.4).has_point(at):		# in the door it doesn't change to and fro
		return _inside_of
	var all: Array = s.look.list(scene, "buildings")
	for i in _houses:
		if _houses[i].has_point(at) and all[i] is Dictionary and all[i].get("enter") == true:
			return i
	return -1


func _measure() -> void:
	var side: float = s.look.m.map - 4
	var across := WIDE
	if _inside_of >= 0:
		across = maxf(_houses[_inside_of].size.x, _houses[_inside_of].size.y) + 2.0 * ROUND
	_times = side / across
	for mat in _mats:
		mat.set_shader_parameter("land", Vector2(_size) * _cell * _times)
	for c in layers:
		c.queue_redraw()


## What this person has looked through and found empty, in the house they are in.
func _ticks() -> Array:
	var out := []
	if _inside_of < 0:
		return out
	var spots: Dictionary = s.look.dict(s.view, "spots")
	for id in spots:
		var at: Vector2 = s.look.place(s.look.dict(spots, id).get("at"))
		if at.is_finite() and spots[id].get("searched") == true and _houses[_inside_of].grow(0.4).has_point(at):
			out.append(at)
	return out


# ---------- showing it

func show(fresh: bool) -> void:
	var look = s.look
	var m: Dictionary = look.m
	if fresh:
		_lay()
	var at: Vector2 = look.place(s.me.get("at"))
	if not at.is_finite():
		at = _area.get_center()
	var house := _house_at(at)
	if house != _inside_of:
		_inside_of = house
		_measure()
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
	if _inside_of >= 0:
		off = (Vector2(inner, inner) / 2.0 - _to(_houses[_inside_of].get_center())).round()
	else:
		for k in 2:
			off[k] = roundf(clampf(off[k], inner - all[k], 0.0) if all[k] > inner else (inner - all[k]) / 2.0)
	if scene.has("land"):
		var there := Rect2(_area.position - off / _times, Vector2(inner, inner) / _times)
		if not _shown.encloses(there):
			_shown = there.grow(AHEAD)
			for c in layers:
				c.queue_redraw()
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
		eyes.map(func(e): return [e[1].snappedf(0.2), snappedf(e[2], 0.04), e[3], e[4]]), own, look.place(s.goal().get("at")), _ticks()]
	if not fresh and now == _last:
		return
	if _last.is_empty() or _last[4] != down or fresh:
		for mat in _mats:
			mat.set_shader_parameter("grey", 1.0 if down else 0.0)
	_last = now.duplicate(true)
	if s.bar.less:
		_round()
		return
	for c in layers:
		c.size = all            # without a size the engine leaves it out once its corner is above the window
		c.position = off
	for i in 3:
		_mats[i].set_shader_parameter("off", off)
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
	k.begin(p, s.b)
	box.visible = not s.bar.less
	if s.bar.less:
		_last = []
		return
	var w: float = s.bar.map
	var y := 1068.0 - w
	k.turn(TURN, 10 + w / 2.0, y + w / 2.0)
	k.ground("paper_dark", 10, y, w, w, {"shadow": 9.0, "slack": 1.0})
	k.spot("map", 10, y, w, w)
	k.done()
	var side: float = m.map - 4
	box.size = Vector2(side, side)
	box.pivot_offset = box.size / 2.0
	box.rotation = deg_to_rad(TURN)
	box.position = k.at(10 + w / 2.0, y + w / 2.0) - box.size / 2.0
	signs.size = box.size
	for i in 4:
		_mats[i].set_shader_parameter("side", side)
		_mats[i].set_shader_parameter("dim", DIM if i < 3 else 1.0)
	_measure()


## "Show less": no paper, only which way one looks and which way the goal and the friends are. North is up, as on the paper.
func _round() -> void:
	var look = s.look
	k.begin(p, s.b)
	var mid := Vector2(55, 1046)
	k.dot(mid.x, mid.y, 26, Color("8c8b7c"))
	var facing: float = _last[1]
	var wedge := PackedVector2Array([k.at(mid.x, mid.y)])
	for i in 9:
		var to := mid + Vector2.from_angle(facing + (i / 8.0 - 0.5) * minf(eyes_wide(), 2.4)) * 25.0
		wedge.append(k.at(to.x, to.y))
	p.add(["ground", wedge, PackedColorArray(range(10).map(func(_i) -> Color: return Color("d9d3bf"))), PackedVector2Array(), null])
	k.dot(mid.x, mid.y, 4.5, Color.WHITE)
	var here: Vector2 = _last[0]
	for i in mini(3, _last[3].size()):
		if _last[3][i] != null and here.distance_to(_last[3][i][0]) > 1.0:
			var there := mid + here.direction_to(_last[3][i][0]) * 25.0
			k.sign_("patch-" + look.PATCHES[i], there.x - 6, there.y - 6, 12, Color.WHITE)
	var goal: Vector2 = _last[9]
	if goal.is_finite() and here.distance_to(goal) > 1.0:
		var there := mid + here.direction_to(goal) * 25.0
		k.dot(there.x, there.y, 7.5, look.GOAL)
		k.dot(there.x, there.y, 5.5, Color("14181a"))
	if scene.has("land"):
		k.parts("key.map", 94, 1028, 36, [[s.key_name("large_map"), true, look.CAN], [look.say("hints.map"), false, look.TEXT]], 18.0, {"most": 66, "edge": true})
	k.spot("key.map", 24, 1010, 136, 68)
	k.done()


func eyes_wide() -> float:
	return clampf(s.look.num(s.look.dict(s.me, "sight"), "wide", 1.75), 0.2, TAU)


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
	if _camera.size() == 4 and _inside_of < 0:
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
	for id in look.dict(s.view, "things"):		# one's own backpack, where it was put down
		var t: Dictionary = look.dict(look.dict(s.view, "things"), id)
		if t.get("mine") is bool and t.mine:
			var there := (off + _to(look.place(t.get("at"), Vector2.ZERO))).clamp(Vector2(12, 12) * u, Vector2(side, side) - Vector2(12, 12) * u)
			var bag = look.picture(look.thing_art(look.text(t, "thing")), 18 * u / 48.0)
			signs.draw_circle(there, 11 * u, dark)
			signs.draw_circle(there, 9.6 * u, look.CAN)
			signs.draw_circle(there, 8.6 * u, dark)
			if bag != null:
				signs.draw_texture_rect(bag, Rect2(there - Vector2(9, 9) * u, Vector2(18, 18) * u), false)
	var goal: Vector2 = _last[9]
	if goal.is_finite():
		var there := (off + _to(goal)).clamp(Vector2(10, 10) * u, Vector2(side, side) - Vector2(10, 10) * u)
		var flag = look.picture("goal-mark", 20 * u / 32.0)
		if flag != null:
			signs.draw_texture_rect(flag, Rect2(there - Vector2(10, 10) * u, Vector2(20, 20) * u), false)
	var paper_ := Rect2(0, 0, side, side)
	for o in _last[8]:                      # one's hired men: small white dots
		if _inside_of >= 0 and not paper_.has_point(off + _to(o[0])):
			continue
		var there: Vector2 = (off + _to(o[0])).clamp(Vector2(5, 5) * u, Vector2(side, side) - Vector2(5, 5) * u)
		signs.draw_circle(there, 5.2 * u, dark)
		signs.draw_circle(there, 3.6 * u, look.DOWN if o[1] else Color.WHITE)
	for i in mini(3, _last[3].size()):
		var f = _last[3][i]
		if f == null:
			continue
		var c: Color = look.PATCH_COLOURS[look.PATCHES[i]]
		var there: Vector2 = off + _to(f[0])
		if _inside_of >= 0 and not paper_.has_point(there):		# not in this house
			continue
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
	if _last[6]:
		var arrow := _put([Vector2(0, -12), Vector2(8.5, 8.5), Vector2(0, 4.5), Vector2(-8.5, 8.5)], at, facing + PI / 2.0, u)
		signs.draw_colored_polygon(arrow, Color.WHITE)
		arrow.append(arrow[0])
		signs.draw_polyline(arrow, dark, 2.5 * u, true)
	else:
		var car := _put([Vector2(-6, -11), Vector2(6, -11), Vector2(8, -6), Vector2(8, 11), Vector2(-8, 11), Vector2(-8, -6)], at, facing + PI / 2.0, u)
		signs.draw_colored_polygon(car, Color("edebe0"))
		car.append(car[0])
		signs.draw_polyline(car, dark, 2.5 * u, true)
		var pane := _put([Vector2(-5, -5), Vector2(5, -5)], at, facing + PI / 2.0, u)
		signs.draw_line(pane[0], pane[1], dark, 2.0 * u)
	for k in [80, 160]:                     # the folds of the paper
		for d in [[0.0, Color("2b2820", 0.32)], [1.5, Color(1, 1, 1, 0.16)]]:
			signs.draw_line(Vector2(k * u + d[0], 0), Vector2(k * u + d[0], side), d[1], 1.5)
			if k == 80:
				signs.draw_line(Vector2(0, 120 * u + d[0]), Vector2(side, 120 * u + d[0]), d[1], 1.5)
	for tick in _last[10]:
		var there: Vector2 = off + _to(tick)
		signs.draw_polyline(PackedVector2Array([there + Vector2(-8, 0) * u, there + Vector2(-2, 6) * u, there + Vector2(9, -7) * u]), look.PENCIL, 3.0 * u, true)
	if _inside_of >= 0:
		var called: String = look.text(look.list(scene, "buildings")[_inside_of], "name")
		var letters: int = roundi(maxf(16.0, 18.0 * u))
		signs.draw_string_outline(look.bold, Vector2(12 * u, side - 10 * u), look.tame(called, 24), HORIZONTAL_ALIGNMENT_LEFT, side - 20 * u, letters, roundi(5 * u), dark)
		signs.draw_string(look.bold, Vector2(12 * u, side - 10 * u), look.tame(called, 24), HORIZONTAL_ALIGNMENT_LEFT, side - 20 * u, letters, Color.WHITE)
	var paper = look.tile("paper")
	if paper != null:
		signs.draw_texture_rect(paper, Rect2(Vector2.ZERO, Vector2(side, side)), true)


func _fan(at: Vector2, facing: float, wide: float, far: float, strong: float) -> void:
	var pale := Color("f7f3e2")
	var fan := PackedVector2Array([at])
	var shades := PackedColorArray([Color(pale, 0.8 * strong)])
	for i in 21:
		var to := Vector2.from_angle(facing + (i / 20.0 - 0.5) * wide)
		fan.append(at + to * (maxf(far, 2.0) if _inside_of < 0 else _room(at, to, maxf(far, 2.0))) * _times)
		shades.append(Color(pale, 0.12 * strong))
	signs.draw_polygon(fan, shades)
	fan.append(at)
	signs.draw_polyline(fan, Color(Color("14181a"), 0.55 * strong), 1.0, true)


## How far it is to a wall on the plan of a house.
func _room(at: Vector2, to: Vector2, far: float) -> float:
	var from: Vector2 = (at - _last[2]) / _times          # from the corner of the land, in metres
	var way := _cell
	while way < far:
		var n := _wall[_at((from + to * way) / _cell)]
		if n > 0 or n < 0 and not _is_open(-1 - n):
			break
		way += _cell * 0.5
	return way


func _patch(at: Vector2, i: int, c: Color, strong: float, u: float) -> void:
	var shape: PackedVector2Array = [PackedVector2Array([Vector2(0, -9), Vector2(10, 8), Vector2(-10, 8)]),
		PackedVector2Array([Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)]),
		PackedVector2Array([Vector2(0, -10.5), Vector2(10.5, 0), Vector2(0, 10.5), Vector2(-10.5, 0)])][i]
	shape = _put(shape, at, 0.0, u)
	signs.draw_colored_polygon(shape, Color(c, strong))
	shape.append(shape[0])
	signs.draw_polyline(shape, Color("14181a", strong), 3.0 * u, true)


## Points of a shape where they lie on the paper. Not with the engine's own transform: the shader cuts at the paper's edge.
static func _put(points, at: Vector2, turned: float, times: float) -> PackedVector2Array:
	var t := Transform2D(turned, Vector2(times, times), 0.0, at)
	var out := PackedVector2Array()
	for v in points:
		out.append(t * v)
	return out


## The place in the scene under a point of the window.
func place_of(at: Vector2) -> Vector2:
	return (box.get_transform().affine_inverse() * (at - p.position) - layers[0].position) / _times + _area.position


func _pressed(id: String, button: int) -> void:
	if id == "key.map":             # with "Show less" there is only the round one, which has no ground to click on
		if button == MOUSE_BUTTON_LEFT:
			s.press(id)
		return
	if button == MOUSE_BUTTON_LEFT and s.asking == "" and scene.has("land"):
		s.large_map.open(true)
		return
	s.map_was_pressed(place_of(s.pointer), button)
