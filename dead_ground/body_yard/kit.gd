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

static var _paints := {}
static var _plain := 0
static var _shaders := {}
static var _tools := {}
static var _hulls := {}		# mesh -> its smooth copy

var _parts := {}		# pattern: [points, normals, colours]


static func paint(pattern: int) -> ShaderMaterial:
	if not _paints.has(pattern):
		var m := ShaderMaterial.new()
		m.shader = load("res://dead_ground/body_yard/shaders/solid.gdshader")
		m.set_shader_parameter("pattern", pattern)
		_paints[pattern] = m
	return _paints[pattern]


## A value of one thing's own, for the shaders. OpenGL has room for only 256 things with such values, so there each
## thing gets a paint of its own instead.
static func put(node: MeshInstance3D, what: String, value) -> void:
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
	return _parts.is_empty()


func face(pattern: int, points: Array, colour: Color) -> void:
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
		var path := "res://dead_ground/art/tools/%s.json" % id
		var got = JSON.parse_string(FileAccess.get_file_as_string(path)) if id.is_valid_identifier() and FileAccess.file_exists(path) else null
		_tools[id] = got if got is Dictionary else {}
	var t: Dictionary = _tools[id]
	if t.is_empty():
		return false
	var at := func(n: float) -> Vector3:
		return turn * (Vector3(t.points[n * 3], t.points[n * 3 + 1], t.points[n * 3 + 2]) * 0.0001)
	for i in range(0, t.faces.size(), 4):
		face(PLAIN, [at.call(t.faces[i]), at.call(t.faces[i + 1]), at.call(t.faces[i + 2])], Color(t.colours[t.faces[i + 3]]))
	return true


## A roof with two slopes over a box, and its two gables.
func gable(pattern: int, r: Rect2, low: float, rise: float, out: float, colour: Color, gable_pattern: int, gable_colour: Color) -> void:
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
