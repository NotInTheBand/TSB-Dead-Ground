extends RefCounted
## Collects simple shapes into one mesh, so that a house is one thing to draw and not three hundred.
## A shape gets one of the patterns of shaders/solid.gdshader and a colour.

const PLAIN := 0
const PLASTER := 1
const BRICK := 2
const TILES := 3
const SHEET := 4
const BOARDS := 5
const CLOTH := 6
const GLASS := 7
const GLOW := 8
const PAPER := 9
# what lies on these is in the shape itself (`sheet`): the snow of days, and the roof where it has slid off
const SNOWY_TILES := 10
const SNOWY_SHEET := 11
const SNOWY_SLATE := 12
const SNOW := 13
const PANEL := 14			# large slabs of concrete with joints
const LOGS := 15
const SNOWY_CLOTH := 16

const LEAST := -0.15		# metres of snow that the colour's fourth number can say: this much too little ...
const SPAN := 0.5			# ... to so much more

static var library			# lib.gd, which puts itself here
static var _paints := {}
static var _plain := 0
static var _shaders := {}
static var _tools := {}
static var _hulls := {}		# mesh -> its smooth copy

var mute := false		# takes shapes and makes nothing of them, for whoever only wants the dice thrown as always
var _parts := {}		# pattern: [points, normals, colours]
var _sheets := {}		# pattern: [points, normals, colours, along and down, which three belong together]

static var _soft: FastNoiseLite


static func paint(pattern: int) -> ShaderMaterial:
	if not _paints.has(pattern):
		var m: ShaderMaterial = library.of("body_yard/shaders").paint("solid")
		m.set_shader_parameter("pattern", pattern)
		_paints[pattern] = m
	return _paints[pattern]


## A value of one thing's own, for the shaders. OpenGL has room for only 256 things with such values, so there each
## thing gets a paint of its own instead.
static func put(node: GeometryInstance3D, what: String, value) -> void:
	if _plain == 0:
		_plain = 2 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1
	if _plain == 1:
		node.set_instance_shader_parameter(what, value)
		return
	if not node.has_meta("paints"):
		var own := []
		if node.material_override != null:
			node.material_override = _own_paint(node.material_override)
			own.append(node.material_override)
		elif node is MultiMeshInstance3D:
			node.material_override = _own_paint(node.multimesh.mesh.surface_get_material(0))
			own.append(node.material_override)
		else:
			for i in node.mesh.get_surface_count():
				var m := _own_paint(node.mesh.surface_get_material(i))
				node.set_surface_override_material(i, m)
				own.append(m)
		node.set_meta("paints", own)
	for m in node.get_meta("paints"):
		m.set_shader_parameter(what, value)


static func _own_paint(of: ShaderMaterial) -> ShaderMaterial:
	var from: Shader = of.shader
	if not _shaders.has(from):
		var s := Shader.new()
		s.code = from.code.replace("instance uniform", "uniform").replace("#include \"", "#include \"res://dead_ground/body_yard/shaders/")
		_shaders[from] = s
	var m: ShaderMaterial = of.duplicate()
	m.shader = _shaders[from]
	return m


func is_empty() -> bool:
	return _parts.is_empty() and _sheets.is_empty()


func face(pattern: int, points: Array, colour: Color) -> void:
	if mute:
		return
	if not _parts.has(pattern):
		_parts[pattern] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var into: Array = _parts[pattern]
	var n: Vector3 = (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	var c := colour.srgb_to_linear()
	for i in range(1, points.size() - 1):
		for p in [points[0], points[i], points[i + 1]]:
			into[0].append(p)
			into[1].append(n)
			into[2].append(c)


## A box around `middle`. `top` below 1 makes it narrower above.
func box(pattern: int, middle: Vector3, size: Vector3, colour: Color, turn := Basis(), top := 1.0) -> void:
	if mute:
		return
	var h := size * 0.5
	var p := []
	for y in [-1.0, 1.0]:
		var s := top if y > 0 else 1.0
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(middle + turn * Vector3(c.x * h.x * s, y * h.y, c.y * h.z * s))
	for i in 4:
		var j := (i + 1) % 4
		face(pattern, [p[i], p[j], p[j + 4], p[i + 4]], colour)
	face(pattern, [p[4], p[5], p[6], p[7]], colour)
	face(pattern, [p[3], p[2], p[1], p[0]], colour)


## A wall between two places, from one height to another.
func wall(pattern: int, a: Vector2, b: Vector2, low: float, high: float, thick: float, colour: Color, longer := 0.0) -> void:
	var l := a.distance_to(b) + longer * 2.0
	if l < 0.02 or high - low < 0.02:
		return
	var m := (a + b) * 0.5
	box(pattern, Vector3(m.x, (low + high) * 0.5, m.y), Vector3(l, high - low, thick), colour, Basis(Vector3.UP, -(b - a).angle()))


## Round and upright, or along any direction.
func pole(pattern: int, a: Vector3, b: Vector3, r0: float, r1: float, colour: Color, sides := 6) -> void:
	if mute:
		return
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var other := up.cross(side)
	var low := []
	var high := []
	for i in sides:
		var d := side * cos(TAU * i / sides) + other * sin(TAU * i / sides)
		low.append(a + d * r0)
		high.append(b + d * r1)
	for i in sides:
		var j := (i + 1) % sides
		face(pattern, [low[j], low[i], high[i], high[j]], colour)
	high.reverse()
	face(pattern, high, colour)


## Round and soft: a squashed ball. `low` cuts it off below, for what lies on the ground.
func blob(pattern: int, middle: Vector3, half: Vector3, colour: Color, turn := Basis(), low := -1.0, sides := 8, rows := 4) -> void:
	if mute:
		return
	if not _parts.has(pattern):
		_parts[pattern] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var into: Array = _parts[pattern]
	var c := colour.srgb_to_linear()
	var from := asin(low)
	var spot := func(i: int, j: int) -> Array:
		var up := lerpf(from, PI / 2, float(j) / rows)
		var a := TAU * i / sides
		var d := Vector3(cos(a) * cos(up), sin(up), sin(a) * cos(up))
		return [middle + turn * (d * half), (turn * (d / half)).normalized()]
	for j in rows:
		for i in sides:
			var q := [spot.call(i, j), spot.call(i + 1, j), spot.call(i + 1, j + 1), spot.call(i, j + 1)]
			for t in [0, 1, 2, 0, 2, 3]:
				into[0].append(q[t][0])
				into[1].append(q[t][1])
				into[2].append(c)


## A weapon or tool out of art/tools (see dev/take_tool.py). The hand is at (0, 0, 0), barrel or blade along -Z, up is +Y.
## False if there is none of that name.
func tool(id: String, turn := Transform3D()) -> bool:
	if not _tools.has(id):
		var path: String = library.folder.path_join("art/tools/%s.json" % id)
		var got = JSON.parse_string(FileAccess.get_file_as_string(path)) if id.is_valid_identifier() and FileAccess.file_exists(path) else null
		_tools[id] = got if got is Dictionary else {}
	var t: Dictionary = _tools[id]
	if t.is_empty():
		return false
	if mute:
		return true
	var at := func(n: float) -> Vector3:
		return turn * (Vector3(t.points[n * 3], t.points[n * 3 + 1], t.points[n * 3 + 2]) * 0.0001)
	for i in range(0, t.faces.size(), 4):
		face(PLAIN, [at.call(t.faces[i]), at.call(t.faces[i + 1]), at.call(t.faces[i + 2])], Color(t.colours[t.faces[i + 3]]))
	return true


## A roof with two slopes over a box, and its two gables.
func gable(pattern: int, r: Rect2, low: float, rise: float, out: float, colour: Color, gable_pattern: int, gable_colour: Color) -> void:
	if mute:
		return
	var along_x := r.size.x >= r.size.y
	var c := r.get_center()
	var hx := r.size.x * 0.5
	var hz := r.size.y * 0.5
	var half := hz if along_x else hx
	var drop := rise / half * out
	var f := func(u: float, v: float, y: float) -> Vector3:		# u along the ridge, v across
		return Vector3(c.x + (u if along_x else v), y, c.y + (v if along_x else -u))
	var l := (hx if along_x else hz)
	var o := l + out * 0.6
	var w := half + out
	for s in [-1.0, 1.0]:
		var p := [f.call(-o * s, w * s, low - drop), f.call(o * s, w * s, low - drop), f.call(o * s, 0.0, low + rise), f.call(-o * s, 0.0, low + rise)]
		var under := []
		for q in p:
			under.append(q - Vector3(0, 0.14, 0))
		face(PLAIN, under, colour.darkened(0.6))
		face(PLAIN, [p[0], p[1], under[1], under[0]], colour.darkened(0.45))
		p.reverse()
		face(pattern, p, colour)
		p.reverse()
		# the ends of the slopes
		face(PLAIN, [p[2], p[1], p[1] - Vector3(0, 0.14, 0), p[2] - Vector3(0, 0.14, 0)], colour.darkened(0.45))
		face(PLAIN, [p[0], p[3], p[3] - Vector3(0, 0.14, 0), p[0] - Vector3(0, 0.14, 0)], colour.darkened(0.45))
		face(gable_pattern, [f.call(l * s, 0.0, low + rise - 0.1), f.call(l * s, -half * s, low), f.call(l * s, half * s, low)], gable_colour)


## Soft chance that is the same at the same place, about -1 to 1. `size`: metres from one hill to the next.
static func soft(x: float, y: float, size: float) -> float:
	if _soft == null:
		_soft = FastNoiseLite.new()
		_soft.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_soft.fractal_type = FastNoiseLite.FRACTAL_NONE
		_soft.frequency = 1.0
		_soft.seed = 11
	return _soft.get_noise_2d(x / size, y / size) * 1.15


func _sheet_of(pattern: int) -> Array:
	if not _sheets.has(pattern):
		_sheets[pattern] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array()]
	return _sheets[pattern]


## A grid of points as one soft surface. `rows`: rows of [place, metres of snow, along and down], from below to above, all of
## the same length. Seen from above their second one lies to the right of the first.
func _weave(pattern: int, rows: Array, colour: Color) -> void:
	var into := _sheet_of(pattern)
	var c := colour.srgb_to_linear()
	var first: int = into[0].size()
	var wide: int = rows[0].size()
	for j in rows.size():
		var under: Array = rows[maxi(j - 1, 0)]
		var over: Array = rows[mini(j + 1, rows.size() - 1)]
		for i in wide:
			var q: Array = rows[j][i]
			var n: Vector3 = (rows[j][mini(i + 1, wide - 1)][0] - rows[j][maxi(i - 1, 0)][0]).cross(over[i][0] - under[i][0])
			n = n.normalized() if n.length_squared() > 0.0000001 else Vector3.UP
			into[0].append(q[0])
			into[1].append(n)
			into[2].append(Color(c.r, c.g, c.b, clampf((q[1] - LEAST) / SPAN, 0.0, 1.0)))
			into[3].append(q[2])
	for j in rows.size() - 1:
		for i in wide - 1:
			var k := first + j * wide + i
			into[4].append_array([k, k + wide, k + wide + 1, k, k + wide + 1, k + 1])


## One slope of a roof with the snow on it, uneven, hanging over its lower edge, and gone where it slid off.
## `edge`: the middle of the lower edge, `along` it, `up` the way to the ridge on the ground, `run` how far that is,
## `half`: half as long as the lower edge. From `from` on (0 to 1 of the way up) both ends come in, by `less` in all:
## that makes the slopes of a hipped roof. `slid`: strips without snow, [where, half as wide, how far up].
func sheet(pattern: int, edge: Vector3, along: Vector3, up: Vector3, run: float, rise: float, half: float, colour: Color, how := {}) -> void:
	if mute:
		return
	var from: float = how.get("from", 0.0)
	var less: float = how.get("less", 0.0)
	var thick: float = how.get("thick", 0.2)
	var bare: float = how.get("bare", 0.0)
	var slid: Array = how.get("slid", [])
	var step: float = how.get("step", 0.52)
	var own: float = how.get("seed", 0.0)
	var tapers: bool = less == 0.0 or from > 0.0
	var long := Vector2(run, rise).length()
	var thin := minf(0.75, long * 0.2)
	if less == 0.0:
		from = 1.0
	var ups := [0.0, 0.0, 0.0, 0.13 / long]
	var n := maxi(int(long / step), 2)
	for j in range(1, n + 1):
		ups.append(float(j) / n)
	if from > 0.0 and from < 1.0:
		ups.append(from)
		ups.sort()
	var sides := [-1.0, -1.0 + 0.12 / half]
	n = maxi(int(half * 2.0 / step), 2)
	for i in range(1, n):
		sides.append(i * 2.0 / n - 1.0)
	sides.append_array([1.0 - 0.12 / half, 1.0])
	soft(0, 0, 1)
	var n2 := _soft		# asked itself, because this is the longest work of a new scene
	var rows := []
	for j in ups.size():
		var v: float = ups[j]
		var wide := half - less * (clampf((v - from) / (1.0 - from), 0.0, 1.0) if less > 0.0 else 0.0)
		var row := []
		for i in sides.size():
			var u: float = sides[i] * wide
			var p := edge + along * u + up * run * v + Vector3(0, rise * v, 0)
			var a := p.x + own
			var b := p.z - own * 0.7
			var big := n2.get_noise_2d(a * 0.294, b * 0.294) * 1.15
			var small := n2.get_noise_2d(a * 1.111, b * 1.111) * 1.15
			var h := thick * (1.0 + 0.5 * big + 0.28 * small + 0.5 * maxf(0.0, 1.0 - v * 3.2))
			if bare > 0.0:
				var gone := 1.55 * n2.get_noise_2d(a * 0.2 + 8.0, b * 0.2) + 0.45 * small - (1.0 - bare) + 0.4 * maxf(0.0, (v - 0.84) / 0.16)
				if gone > -0.12:
					h = minf(h, lerpf(h, -0.02, clampf((gone + 0.12) / 0.12, 0.0, 1.0)) - maxf(gone, 0.0) * 0.9)
			for s in slid:		# a strip that slid down, its upper edge broken
				var g := clampf((s[1] + 0.22 * small - absf(u - s[0])) / 0.22, 0.0, 1.0) * clampf((s[2] + 0.06 * big - v) * long / 0.3, 0.0, 1.0)
				h = lerpf(h, minf(h, -0.1), g)
			# the wind keeps ridges thin, so that the shape of the roof shows
			var near := (1.0 - v) * long
			if less > 0.0 and v >= from:
				near = minf(near, wide - absf(u))
			if rise > 0.1 and h > 0.0:
				h *= lerpf(0.25, 1.0, smoothstep(0.0, thin, near))
			var lies := h
			if tapers and v <= from and (i == 0 or i == sides.size() - 1):
				lies = minf(h, 0.0)
			elif tapers and v <= from and (i == 1 or i == sides.size() - 2):
				lies = h * 0.7
			var out := 0.0
			if j < 3:		# round over the lower edge
				lies = lies * [0.0, 0.5, 0.9][j]
				out = [0.03, 0.1, 0.07][j] if h > 0.03 else 0.0
				if j == 0 and h > 0.03:
					lies = -0.03
			row.append([p + Vector3(0, maxf(lies, 0.0) if j > 0 else lies, 0) - up * out, h, Vector2(u, v * long)])
		rows.append(row)
	_weave(pattern, rows, colour)


## A slope of snow along a wall, highest at it. `out`: the way from the wall.
func bank(a: Vector2, b: Vector2, out: Vector2, wide: float, high: float, y := 0.0) -> void:
	if mute:
		return
	var l := a.distance_to(b)
	if l < 0.3:
		return
	if (b - a).cross(out) < 0.0:		# seen from the wall, to the right first
		var t := a
		a = b
		b = t
	var n := maxi(int(l / 0.55), 2)
	var rows := [[], [], []]
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var ends := smoothstep(0.0, 0.7, minf(i, n - i) * l / n + 0.12)
		var h := high * ends * maxf(0.75 + 0.6 * soft(p.x, p.y, 2.3) + 0.25 * soft(p.x, p.y, 0.8), 0.12)
		var w := wide * maxf(0.8 + 0.4 * soft(p.x + 9.0, p.y, 1.9), 0.3) * lerpf(0.5, 1.0, ends)
		for q in [[2, 0.0, h], [1, 0.42, h * 0.52], [0, 1.0, -0.02]]:
			var o: Vector2 = p + out * w * q[1]
			rows[q[0]].append([Vector3(o.x, y + q[2], o.y), 0.2, Vector2(i * l / n, q[1])])
	_weave(SNOW, rows, Color.WHITE)


## A rounded cushion of snow on something long and narrow. `y` is where it lies.
func cap(a: Vector2, b: Vector2, y: float, wide: float, high: float, step := 0.5) -> void:
	if mute:
		return
	var l := a.distance_to(b)
	if l < 0.05:
		return
	var way := (b - a) / l
	var out := Vector2(-way.y, way.x)		# below in the picture, if it goes to the right
	var n := maxi(int(l / step), 1)
	var rows := [[], [], [], []]
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var h := high * maxf(1.0 + 0.75 * soft(p.x, p.y, 1.7), 0.15) * (0.5 if i == 0 or i == n else 1.0)
		for q in [[0, 0.5, 0.0], [1, 0.36, 0.85], [2, -0.36, 0.85], [3, -0.5, 0.0]]:
			var o: Vector2 = p + out * wide * q[1]
			rows[q[0]].append([Vector3(o.x, y + h * q[2], o.y), 0.2, Vector2(i * l / n, q[1])])
	_weave(SNOW, rows, Color.WHITE)


func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	for pattern in _parts:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _parts[pattern][0]
		a[Mesh.ARRAY_NORMAL] = _parts[pattern][1]
		a[Mesh.ARRAY_COLOR] = _parts[pattern][2]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, paint(pattern))
	for pattern in _sheets:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		for i in [[Mesh.ARRAY_VERTEX, 0], [Mesh.ARRAY_NORMAL, 1], [Mesh.ARRAY_COLOR, 2], [Mesh.ARRAY_TEX_UV, 3], [Mesh.ARRAY_INDEX, 4]]:
			a[i[0]] = _sheets[pattern][i[1]]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, paint(pattern))
	return m


func build(under: Node, how := {}) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh()
	put(i, "tint", Color.WHITE)
	for k in how:
		put(i, k, how[k])
	under.add_child(i)
	return i


## The same shape with one direction for each corner, or the edge would break open there.
static func hull(of: Mesh) -> ArrayMesh:
	if _hulls.has(of):
		return _hulls[of]
	var points := PackedVector3Array()
	var ways := {}
	for i in of.get_surface_count():
		var a := of.surface_get_arrays(i)
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for j in p.size():
			var key := p[j].snappedf(0.002)
			if not ways.has(key):
				ways[key] = {}
			ways[key][n[j].snappedf(0.05)] = true
		points.append_array(p)
	var out := PackedVector3Array()
	out.resize(points.size())
	for key in ways:
		var sum := Vector3.ZERO
		for n in ways[key]:
			sum += n
		ways[key] = sum.normalized() * (1.25 if ways[key].size() > 2 else 1.0)
	for j in points.size():
		out[j] = ways[points[j].snappedf(0.002)]
	var m := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = out
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_hulls[of] = m
	return m


## A line in the window that fades to both sides.
static func soft_line(on: CanvasItem, points: PackedVector2Array, c: Color, wide: float) -> void:
	for how in [[4.6, 0.07], [3.2, 0.1], [2.0, 0.2], [0.9, 0.6]]:
		on.draw_polyline(points, Color(c, c.a * how[1]), wide * how[0], true)
