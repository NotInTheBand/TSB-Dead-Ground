extends RefCounted
## The large paper map of the whole land, as a picture that fills up. It knows no key, no window and no rules: whoever opens it
## gives it a place to lie in (`box`), says what to show (`show`) and what was seen (`saw`).
##
## On the bottom lies what any road map has: the great road, water, woods, the towns as patches and the names of towns and
## villages. On top, only where one has been, the same land clear and in colour, with every house, lane and smaller name.
## Both are drawn once for each size and then only moved. The houses and trees are one mesh each.
##
##   var sheet = lib.of("screen/land_sheet").new()
##   sheet.setup(look, lib.json("data/land/sheet"))
##   parent.add_child(sheet.box)
##   sheet.saw(at, facing, 1.75, 50.0)                  # a few times a second for whoever sees for this player, also while it is shut
##   sheet.show(Rect2(40, 40, 1200, 900), centre, 0.25, marks)      # pixels for a metre: 0.2 whole land to 2.5 one yard

const POINT := 4.0          # metres for one point of what was seen
const LEAST := 0.12
const MOST := 3.0
const PRINT := {"paper": Color("89836f"), "town": Color("7a745f"), "wood": Color("7c7f66"), "water": Color("6f7d80"), "line": Color("5d5746"), "road": Color("a39c84"), "grid": Color("4e4a3c", 0.22)}
const SEEN := {"paper": Color("cfc6a9"), "town": Color("c3b795"), "wood": Color("abb088"), "tree": Color("7d8b5b"), "water": Color("93aeb4"), "bank": Color("4d666c"), "line": Color("5e5643"), "road": Color("f0e9d0"), "main": Color("dcae6c"),
	"hill": Color("a58a5e", 0.75), "house": Color("5a4f3c"), "small": Color("84785c"), "large": Color("3c332a"), "grid": Color("4e4636", 0.2)}
const DARK := Color("14181a")
const PALE := Color("f7f3e2")
const CODE := "shader_type canvas_item;
uniform sampler2D seen : filter_linear, repeat_disable;
uniform vec2 land = vec2(1.0);
uniform vec2 zero = vec2(0.0);
varying vec2 at;
float spot(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float rough(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(spot(i), spot(i + vec2(1.0, 0.0)), f.x), mix(spot(i + vec2(0.0, 1.0)), spot(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - zero; }
void fragment() {
	vec2 m = at / land;
	float s = texture(seen, m).r;
	s += (rough(m * vec2(150.0, 237.0)) - 0.5) * 0.34 * step(0.02, s) + (rough(m * vec2(600.0, 950.0)) - 0.5) * 0.16 * step(0.02, s);
	COLOR.a *= smoothstep(0.34, 0.6, s);
}"

var box := Control.new()                # cuts off what lies outside
var land := {}
var marks: Array = []
var _look
var _area := Rect2(-1200, 0, 2400, 3800)
var _print := Control.new()
var _clear := Control.new()
var _signs := Control.new()
var _mat := ShaderMaterial.new()
var _houses := []                       # three meshes: sheds, houses, what is large
var _trees: ArrayMesh
var _woods := []                        # with round corners, in metres from the north west corner
var _towns := []                        # each town as one patch
var _times := 0.0                       # pixels for one metre, as it is drawn now
var _off := Vector2.ZERO
var _size := Vector2i.ZERO
var _points := PackedByteArray()
var _image: Image
var _picture: ImageTexture
var _dirty := true


func setup(look, given: Dictionary) -> void:
	_look = look
	land = given
	var z: Array = land.get("size", [])          # as in a scene: west, north, east, south
	if z.size() == 4:
		_area = Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1])
	box.clip_contents = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in [_print, _clear, _signs]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(c)
	var shader := Shader.new()
	shader.code = CODE
	_mat.shader = shader
	_clear.material = _mat
	_print.draw.connect(_draw_print)
	_clear.draw.connect(_draw_clear)
	_signs.draw.connect(_draw_signs)
	_build()
	forget()


## Takes the picture away. Whoever showed it calls this before they go.
func close() -> void:
	if is_instance_valid(box):
		box.free()


# ---------- what was seen

func forget() -> void:
	_size = Vector2i((_area.size / POINT).ceil())
	_points = PackedByteArray()
	_points.resize(_size.x * _size.y)
	_image = Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_R8, _points)
	_picture = ImageTexture.create_from_image(_image)
	_mat.set_shader_parameter("seen", _picture)


## Somebody stands there and looks that way. Houses don't hide anything here: whoever walks down a street knows both of its sides.
func saw(at: Vector2, facing := 0.0, wide := TAU, far := 50.0, near := 24.0) -> void:
	if not at.is_finite() or not is_finite(facing):
		return
	far = clampf(far, near, 160.0)
	var c := (at - _area.position) / POINT
	var r := far / POINT + 2.0
	var ahead := Vector2.from_angle(facing)
	var least := cos(clampf(wide, 0.0, TAU) / 2.0)
	for y in range(maxi(0, int(c.y - r)), mini(_size.y - 1, int(c.y + r)) + 1):
		for x in range(maxi(0, int(c.x - r)), mini(_size.x - 1, int(c.x + r)) + 1):
			var to := Vector2(x + 0.5, y + 0.5) - c
			var d := to.length()
			var reach := far if d < 0.01 or to.dot(ahead) >= least * d else near
			var v := int(clampf((reach / POINT + 1.5 - d) / 3.0, 0.0, 1.0) * 255.0)
			var i := y * _size.x + x
			if v > _points[i]:
				_points[i] = v
				_dirty = true


## Somebody tells about a place, or a camp shows its own map: a round piece at once.
func told(at: Vector2, radius: float) -> void:
	saw(at, 0.0, TAU, radius, minf(radius, 24.0))


func knows(at: Vector2) -> bool:
	var c := Vector2i(((at - _area.position) / POINT).floor())
	return c.x >= 0 and c.y >= 0 and c.x < _size.x and c.y < _size.y and _points[c.y * _size.x + c.x] > 120


## For a save: some kilobytes, however much was seen.
func seen() -> PackedByteArray:
	return _points.compress(FileAccess.COMPRESSION_ZSTD)


func take_seen(what: PackedByteArray) -> void:
	if what.size() < 8:
		return
	var got := what.decompress(_size.x * _size.y, FileAccess.COMPRESSION_ZSTD)
	if got.size() == _points.size():
		_points = got
		_dirty = true


# ---------- showing it

## `where` it lies in its parent, the place of the land in its middle, pixels for one metre, and `list` of marks:
## {kind, at, name, facing, number}. Kinds: me, friend, man, home, camp, job, goal, car, danger, pin.
## Gives back the middle as it is now, because the sheet stops at its edges.
func show(where: Rect2, centre: Vector2, times: float, list := []) -> Vector2:
	box.position = where.position
	box.size = where.size
	_signs.size = where.size
	times = clampf(times, LEAST, MOST)
	if not is_equal_approx(times, _times):
		_times = times
		_mat.set_shader_parameter("land", _area.size * _times)
		_print.queue_redraw()
		_clear.queue_redraw()
	var all := _area.size * _times
	var room := 60.0
	_off = where.size / 2.0 - (centre - _area.position) * _times
	for k in 2:
		_off[k] = roundf(clampf(_off[k], where.size[k] - all[k] - room, room) if all[k] + room * 2.0 > where.size[k] else (where.size[k] - all[k]) / 2.0)
	_print.size = all                       # without a size of its own a layer isn't drawn once its corner lies outside of the window
	_clear.size = all
	_print.position = _off
	_clear.position = _off
	if _clear.is_inside_tree():
		_mat.set_shader_parameter("zero", _clear.global_position)
	marks = list
	if _dirty:
		_dirty = false
		_image.set_data(_size.x, _size.y, false, Image.FORMAT_R8, _points)
		_picture.update(_image)
	_signs.queue_redraw()
	return place_of(where.size / 2.0)


## The smallest that shows the whole land in a window of this size.
func whole(size: Vector2) -> float:
	return clampf(minf(size.x / (_area.size.x + 60.0), size.y / (_area.size.y + 60.0)), LEAST, MOST)


## The place of the land under a point of the box, and back.
func place_of(point: Vector2) -> Vector2:
	return (point - _off) / _times + _area.position


func point_of(at: Vector2) -> Vector2:
	return (at - _area.position) * _times + _off


## "C 7": letters from west to east, numbers from north to south, 400 m each. For talking to each other.
func square(at: Vector2) -> String:
	var c := Vector2i(((at - _area.position) / 400.0).floor())
	return "%s %d" % [char(65 + clampi(c.x, 0, 25)), c.y + 1]


# ---------- drawing

func _points_of(list) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in list:
		out.append((Vector2(q[0], q[1]) - _area.position) * _times)
	return out


func _build() -> void:
	var h: Array = land.get("houses", [])
	var parts := [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	for i in range(0, h.size() - 4, 5):
		var at := Vector2(h[i], h[i + 1]) / 10.0 - _area.position
		var half := Vector2(h[i + 2], h[i + 3]) / 20.0
		var a := at - half
		var b := at + half
		parts[clampi(int(h[i + 4]), 0, 2)].append_array([a, Vector2(b.x, a.y), b, a, b, Vector2(a.x, b.y)])
	_houses = parts.map(_mesh)
	for w in land.get("woods", []):
		if w.size() > 2:
			_woods.append_array(_soft(PackedVector2Array(w.map(func(q) -> Vector2: return Vector2(q[0], q[1]) - _area.position)), -45.0, 45.0))
	for t in land.get("towns", []):                  # quarters grow until they touch, then the whole shrinks back
		var all: Array[PackedVector2Array] = []
		for q in t.quarters:
			var r := Rect2(Vector2(q[0], q[1]) - _area.position, Vector2(q[2], q[3])).grow(6.0)
			var one := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
			var rest: Array[PackedVector2Array] = []
			for o in all:
				var both := Geometry2D.merge_polygons(one, o).filter(func(p) -> bool: return not Geometry2D.is_polygon_clockwise(p))
				if both.size() == 1:
					one = both[0]
				else:
					rest.append(o)
			rest.append(one)
			all = rest
		for o in all:
			_towns.append_array(_soft(o, -30.0, 24.0))
	# single trees, wherever the woods are, always the same ones
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var trees := PackedVector2Array()
	for w in land.get("woods", []):
		var line := PackedVector2Array()
		for q in w:
			line.append(Vector2(q[0], q[1]))
		if line.size() < 3:
			continue
		var r := Rect2(line[0], Vector2.ZERO)
		for q in line:
			r = r.expand(q)
		var y := r.position.y
		while y < r.end.y:
			var x := r.position.x
			while x < r.end.x:
				var at := Vector2(x + dice.randf_range(-9, 9), y + dice.randf_range(-9, 9))
				var big := dice.randf_range(3.6, 6.4)
				if Geometry2D.is_point_in_polygon(at, line):
					at -= _area.position
					trees.append_array([at + Vector2(0, -big * 1.5), at + Vector2(big * 0.8, big * 0.7), at + Vector2(-big * 0.8, big * 0.7)])
				x += 25.0
			y += 25.0
	_trees = _mesh(trees)


## Round corners: smaller first, then larger again.
func _soft(shape: PackedVector2Array, less: float, more: float) -> Array:
	if Geometry2D.is_polygon_clockwise(shape):
		shape.reverse()
	var out := []
	for p in Geometry2D.offset_polygon(shape, less, Geometry2D.JOIN_ROUND):
		for q in Geometry2D.offset_polygon(p, more, Geometry2D.JOIN_ROUND):
			if q.size() > 2 and not Geometry2D.triangulate_polygon(q).is_empty():
				out.append(q)
	return out if not out.is_empty() else [shape]


func _mesh(corners: PackedVector2Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	if corners.is_empty():
		return out
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = corners
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


func _draw_print() -> void:
	var c := _print
	c.draw_rect(Rect2(Vector2.ZERO, _area.size * _times).grow(4000), PRINT.paper.darkened(0.42))
	_draw_land(c, PRINT, true)


func _draw_clear() -> void:
	_draw_land(_clear, SEEN, false)


func _draw_land(c: Control, tone: Dictionary, printed: bool) -> void:
	var u := float(_look.m.one)
	c.draw_rect(Rect2(Vector2.ZERO, _area.size * _times), tone.paper)
	var large := Transform2D(0.0, Vector2(_times, _times), 0.0, Vector2.ZERO)
	for t in _towns:
		c.draw_colored_polygon(large * t, tone.town)
	for w in _woods:
		c.draw_colored_polygon(large * w, tone.wood)
	if not printed:
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(_times, _times))
		if _trees.get_surface_count():
			c.draw_mesh(_trees, null, Transform2D.IDENTITY, tone.tree)
		c.draw_set_transform(Vector2.ZERO)
		for k in land.get("hills", []):
			var steps := maxi(2, int(k.height / 5.0))
			for i in steps:
				var ring := PackedVector2Array()
				for n in 49:
					var a := TAU * n / 48.0
					var r: float = k.radius * sqrt(1.0 - float(i) / steps) * (1.0 + 0.07 * sin(a * 3.0 + k.radius) + 0.05 * sin(a * 5.0 + i * 0.6))
					ring.append((Vector2(k.at[0], k.at[1]) + Vector2.from_angle(a) * r - _area.position) * _times)
				c.draw_polyline(ring, tone.hill, 1.2 * u, true)
	var bank: Color = tone.get("bank", tone.line)
	var river: Dictionary = land.get("river", {})
	if river.has("points"):
		var line := _points_of(river.points)
		var wide := maxf(river.width * _times, 4.0 * u)
		_way(c, line, wide + 2.4 * u, bank)
		_way(c, line, wide, tone.water)
	var lake: Dictionary = land.get("lake", {})
	if lake.has("radii"):
		var round_ := PackedVector2Array()
		for n in 41:
			var a := TAU * n / 40.0
			round_.append((Vector2(lake.at[0], lake.at[1]) + Vector2(cos(a) * lake.radii[0], sin(a) * lake.radii[1]) * (1.0 + 0.06 * sin(a * 4.0 + 1.0)) - _area.position) * _times)
		c.draw_colored_polygon(round_.slice(0, 40), tone.water)
		c.draw_polyline(round_, bank, 1.3 * u, true)
	var all: Array = land.get("roads", []).filter(func(r) -> bool: return not printed or r.get("print", false))
	var lines := {}
	for r in all:
		if not lines.has(r.kind):
			lines[r.kind] = []
		lines[r.kind].append([_points_of(r.points), r.width])
	for kind in ["track", "street", "main"]:        # all edges first, or each road would cut across the others
		for l in lines.get(kind, []):
			_way(c, l[0], _wide(kind, l[1], u) + 2.0 * u, tone.line)
	for kind in ["track", "street", "main"]:
		for l in lines.get(kind, []):
			_way(c, l[0], _wide(kind, l[1], u), tone.get("main", tone.road) if kind == "main" else tone.road)
	for l in lines.get("rail", []):
		c.draw_polyline(l[0], tone.line, 1.6 * u, true)
		_sleepers(c, l[0], tone.line, u)
	if not printed:
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(_times, _times))
		for i in 3:
			if _houses[i].get_surface_count():
				c.draw_mesh(_houses[i], null, Transform2D.IDENTITY, tone[["small", "house", "large"][i]])
		c.draw_set_transform(Vector2.ZERO)
	var x := 400.0
	while x < _area.size.x:
		c.draw_line(Vector2(x, 0) * _times, Vector2(x, _area.size.y) * _times, tone.grid, u)
		x += 400.0
	var y := 400.0
	while y < _area.size.y:
		c.draw_line(Vector2(0, y) * _times, Vector2(_area.size.x, y) * _times, tone.grid, u)
		y += 400.0
	c.draw_rect(Rect2(Vector2.ZERO, _area.size * _times), tone.line, false, 2.0 * u)


func _wide(kind: String, metres: float, u: float) -> float:
	return maxf(metres * _times, {"main": 3.0, "street": 1.0, "track": 1.0}[kind] * u)


func _way(c: Control, line: PackedVector2Array, wide: float, colour: Color) -> void:
	c.draw_polyline(line, colour, wide, true)
	if wide > 3.0:
		for q in line:
			c.draw_circle(q, wide / 2.0, colour)


func _sleepers(c: Control, line: PackedVector2Array, colour: Color, u: float) -> void:
	for i in line.size() - 1:
		var along := (line[i + 1] - line[i]).normalized()
		var n := int(line[i].distance_to(line[i + 1]) / (7.0 * u))
		for k in n:
			var at := line[i] + along * 7.0 * u * (k + 0.5)
			c.draw_line(at - along.orthogonal() * 3.0 * u, at + along.orthogonal() * 3.0 * u, colour, u)


# ---------- names and marks

func _draw_signs() -> void:
	var c := _signs
	var u := float(_look.m.one)
	var window := Rect2(Vector2.ZERO, c.size)
	var fold := c.size / Vector2(4, 3)               # the folds of the paper stay where they are
	for i in range(1, 4):
		for d in [[0.0, Color("2b2820", 0.2)], [1.5 * u, Color(1, 1, 1, 0.1)]]:
			c.draw_line(Vector2(fold.x * i + d[0], 0), Vector2(fold.x * i + d[0], c.size.y), d[1], 1.5 * u)
			if i < 3:
				c.draw_line(Vector2(0, fold.y * i + d[0]), Vector2(c.size.x, fold.y * i + d[0]), d[1], 1.5 * u)
	var paper = _look.tile("paper")
	if paper != null:
		c.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		c.draw_texture_rect(paper, window, true, Color(1, 1, 1, 0.55))
	var taken: Array[Rect2] = []
	for k in marks:
		if k.get("at") is Vector2 and k.at.is_finite():
			taken.append(Rect2(point_of(k.at), Vector2.ZERO).grow(13.0 * u))
	var mine := []
	for k in marks:                                  # what the player's own marks say comes before the map's names
		if k.get("name", "") != "" and k.get("at") is Vector2 and k.at.is_finite():
			mine.append([k.name, point_of(k.at) + Vector2(0, 24.0 * u), _look.m.small, true])
	var texts := mine
	for order in ["town", "village", "place", "quarter"]:
		for n in land.get("names", []):
			if n.kind != order:
				continue
			var at := Vector2(n.at[0], n.at[1])
			if order == "town" and _times > 0.6 or order == "quarter" and _times < 0.42 or order == "place" and _times < 0.3:
				continue
			if not n.get("print", false) and not knows(at):
				continue
			texts.append([n.text, point_of(at), {"town": roundi(_look.m.body * 1.5), "village": _look.m.body, "place": _look.m.small, "quarter": _look.m.body}[order], order != "quarter", order == "town", knows(at)])
	for t in texts:
		var words: String = t[0]
		var size: int = t[2]
		var font: Font = _look.bold if t[3] else _look.normal
		var gap: float = size * 0.32 if t.size() > 4 and t[4] else 0.0
		var wide: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap * (words.length() - 1)
		var free := Rect2(-1, -1, 0, 0)
		for lift in [0.0, 1.1, -1.1, 2.0, -2.0]:
			var r := Rect2(t[1] + Vector2(-wide / 2.0, size * (lift - 0.6)), Vector2(wide, size * 1.2))
			if window.intersects(r) and not taken.any(func(o: Rect2) -> bool: return o.intersects(r)):
				free = r
				break
		if free.size.x == 0.0:
			continue
		taken.append(free.grow(2.0 * u))
		var dim: bool = t.size() > 5 and not t[5]
		var ink := Color("2a261d") if dim else Color("221e16")
		var halo := Color(PRINT.paper, 0.75) if dim else Color(SEEN.paper, 0.9)
		var pen := Vector2(free.position.x, free.position.y + size * 0.96)
		for turn in 2:
			var x := pen.x
			for part in (words.split("") if gap > 0.0 else PackedStringArray([words])):
				if turn == 0:
					c.draw_string_outline(font, Vector2(x, pen.y), part, HORIZONTAL_ALIGNMENT_LEFT, -1, size, roundi(5 * u), halo)
				else:
					c.draw_string(font, Vector2(x, pen.y), part, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
				x += font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap
	for k in marks:
		if k.get("at") is Vector2 and k.at.is_finite():
			_mark(c, k, point_of(k.at), u, window)
	_edge(c, u)


## Letters and numbers of the squares, always along the window's edge, and how long 500 m are.
func _edge(c: Control, u: float) -> void:
	var size: int = _look.m.small
	for i in ceili(_area.size.x / 400.0):
		var at := point_of(_area.position + Vector2(400.0 * i + 200.0, 0)).x
		if at > 30.0 * u and at < c.size.x - 30.0 * u:
			_small_word(c, char(65 + i), Vector2(at, 6.0 * u + size), size, u)
	for i in ceili(_area.size.y / 400.0):
		var at := point_of(_area.position + Vector2(0, 400.0 * i + 200.0)).y
		if at > 34.0 * u and at < c.size.y - 20.0 * u:
			_small_word(c, str(i + 1), Vector2(12.0 * u, at + size * 0.35), size, u)
	var metres: float = [100.0, 200.0, 500.0, 1000.0].filter(func(v) -> bool: return v * _times <= 220.0 * u or v == 100.0).back()
	var to := c.size - Vector2(18, 16) * u
	var from := to - Vector2(metres * _times, 0)
	for l in [[5.0, PALE], [2.0, DARK]]:
		c.draw_polyline(PackedVector2Array([from + Vector2(0, -6 * u), from, to, to + Vector2(0, -6 * u)]), l[1], l[0] * u)
	_small_word(c, "%d m" % metres, (from + to) / 2.0 + Vector2(0, -6 * u), size, u)


func _small_word(c: Control, words: String, at: Vector2, size: int, u: float) -> void:
	var wide: float = _look.bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string_outline(_look.bold, at - Vector2(wide / 2.0, 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, roundi(4 * u), PALE)
	c.draw_string(_look.bold, at - Vector2(wide / 2.0, 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, DARK)


## Told apart by shape first, then by colour. What lies outside of the window waits at its edge.
func _mark(c: Control, k: Dictionary, at: Vector2, u: float, window: Rect2) -> void:
	var kind: String = k.get("kind", "pin")
	if kind in ["me", "friend", "goal", "home"]:
		at = at.clamp(Vector2(16, 16) * u, window.size - Vector2(16, 16) * u)
	elif not window.grow(20.0 * u).has_point(at):
		return
	c.draw_set_transform(at, 0.0, Vector2(u, u))
	match kind:
		"me":
			c.draw_circle(Vector2.ZERO, 17, Color(PALE, 0.55))
			c.draw_set_transform(at, float(k.get("facing", 0.0)) + PI / 2.0, Vector2(u, u) * 1.15)
			_shape(c, [Vector2(0, -12), Vector2(8.5, 8.5), Vector2(0, 4.5), Vector2(-8.5, 8.5)], Color.WHITE)
		"friend":
			var n := clampi(int(k.get("number", 0)), 0, 2)
			_shape(c, [[Vector2(0, -9), Vector2(10, 8), Vector2(-10, 8)], [Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)], [Vector2(0, -10.5), Vector2(10.5, 0), Vector2(0, 10.5), Vector2(-10.5, 0)]][n],
				_look.PATCH_COLOURS[_look.PATCHES[n]])
		"man":
			c.draw_circle(Vector2.ZERO, 5.4, DARK)
			c.draw_circle(Vector2.ZERO, 3.7, Color.WHITE)
		"home":
			_shape(c, [Vector2(0, -12), Vector2(12, -1), Vector2(8.5, -1), Vector2(8.5, 10), Vector2(-8.5, 10), Vector2(-8.5, -1), Vector2(-12, -1)], PALE)
			c.draw_rect(Rect2(-2.6, 2.5, 5.2, 7.5), DARK)
		"camp":                                     # a tent, and a stripe for whose it is: `side` west or east
			_shape(c, [Vector2(0, -10), Vector2(12, 9), Vector2(-12, 9)], PALE)
			c.draw_colored_polygon(PackedVector2Array([Vector2(0, -3), Vector2(5, 9), Vector2(-5, 9)]), {"west": Color("4d6f93"), "east": Color("a8503f")}.get(k.get("side", ""), Color("5e5643")))
		"job":
			c.draw_circle(Vector2.ZERO, 10.5, DARK)
			c.draw_circle(Vector2.ZERO, 8.5, PALE)
			c.draw_rect(Rect2(-1.6, -5.5, 3.2, 6.6), DARK)
			c.draw_rect(Rect2(-1.6, 2.8, 3.2, 3.0), DARK)
		"goal":
			var flag = _look.picture("goal-mark", 28.0 * u / 32.0)
			if flag != null:
				c.draw_texture_rect(flag, Rect2(-14, -14, 28, 28), false)
			else:
				_shape(c, [Vector2(0, -11), Vector2(11, 0), Vector2(0, 11), Vector2(-11, 0)], _look.GOAL)
		"car":
			c.draw_set_transform(at, float(k.get("facing", 0.0)) + PI / 2.0, Vector2(u, u))
			_shape(c, [Vector2(-6, -11), Vector2(6, -11), Vector2(8, -6), Vector2(8, 11), Vector2(-8, 11), Vector2(-8, -6)], Color("edebe0"))
			c.draw_line(Vector2(-5, -5), Vector2(5, -5), DARK, 2.0)
		"danger":                                   # red pencil
			for l in [[Vector2(-9, -8), Vector2(8, 9)], [Vector2(9, -9), Vector2(-8, 8)]]:
				c.draw_line(l[0], l[1], Color(PALE, 0.8), 6.5, true)
			for l in [[Vector2(-9, -8), Vector2(8, 9)], [Vector2(9, -9), Vector2(-8, 8)]]:
				c.draw_line(l[0], l[1], Color("a3382b"), 3.4, true)
		_:
			c.draw_line(Vector2.ZERO, Vector2(0, -15), DARK, 2.6, true)
			c.draw_circle(Vector2(0, -17), 8.6, DARK)
			c.draw_circle(Vector2(0, -17), 6.8, Color("c9553f"))
			var n := int(k.get("number", 0))
			if n > 0:
				var wide: float = _look.bold.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				c.draw_string(_look.bold, Vector2(-wide / 2.0, -13), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	c.draw_set_transform(Vector2.ZERO)


func _shape(c: Control, points: Array, colour: Color) -> void:
	var p := PackedVector2Array(points)
	p.append(p[0])
	c.draw_polyline(p, DARK, 4.6, true)
	c.draw_colored_polygon(p.slice(0, points.size()), colour)
