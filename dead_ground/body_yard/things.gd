extends RefCounted
## Our models of what stands about: beds, crates, sandbags, trees (art/things_3d, made small by dev/things.py; things.json
## says which kind shows what). A thing gets the size that the data says, by scaling a model a little or by putting several
## in a row. What stands the same way shares one mesh. What there is no model for gives null, and props.gd draws it.

const PLACE := "art/things_3d/"
const SNOWED := 0.55		# as on cars that have stood for days. The rest of the snow is in the models

static var _all := {}

var K
var about := {}
var _files		# another vehicles.gd, which reads the same kind of files and only gets another folder
var _paints := {}
var _standing := {}			# how one stands -> mesh


static func of(lib):
	if not _all.has(lib.folder):
		var one = lib.of("body_yard/things").new()
		one._setup(lib)
		_all[lib.folder] = one
	return _all[lib.folder]


func _setup(lib) -> void:
	K = lib.of("body_yard/kit")
	about = lib.json(PLACE + "things")
	_files = lib.of("body_yard/vehicles").new()
	_files.K = K
	_files._small = lib.of("body_yard/small")
	_files._folder = lib.folder.path_join(PLACE)
	_files._shaders = lib.of("body_yard/shaders")


## How a thing from the data is shown, {} if it has to be drawn.
func how(p: Dictionary) -> Dictionary:
	var h: Dictionary = about.get("kinds", {}).get(p.get("kind", ""), {})
	return h if h.has("model") and p.get("hangs", true) and p.get("state", "whole") == "whole" else {}


## The files that a scene needs, for whoever reads them ahead.
func files_for(scene: Dictionary) -> Array:
	var out := {}
	for p in scene.get("props", []) + [{"kind": "tree"}, {"kind": "chair"}]:
		var h := how(p)
		for one in [h, h.get("post", {})]:
			if one.has("model") and one.get("put", "") != "given":
				for m in (one.model if one.model is Array else [one.model]):
					out[m] = true
			for o in one.get("places", []):
				out[o[0]] = true
	for b in scene.get("buildings", []):
		if about.get("rooms", {}).get(b.id, "") != "":
			out[about.rooms[b.id]] = true
	if scene.get("doors", []).any(func(d): return not d.get("hides", true)):
		out["wire_wing"] = true
	return out.keys()


## The thing as a node, around (0, 0, 0). `front`: where its front looks. `lamp`: where its light hangs, seen from it, INF without one.
func standing(p: Dictionary, front: Vector2, lamp := Vector3.INF) -> MeshInstance3D:
	var h := how(p)
	if h.is_empty():
		return null
	if h.has("post") and lamp != Vector3.INF and Vector2(lamp.x, lamp.z).length() < 0.3:
		h = h.post
	var size := Vector3(p.get("size", [1, 1])[0], p.get("height", 0.9), p.get("size", [1, 1])[1])
	if h.has("height"):
		size.y = h.height
	if h.has("arm") and lamp != Vector3.INF:
		size.y = lamp.y * h.high / h.arm[1]
		front = Vector2(lamp.x, lamp.z) if h.arm[0] > 0.0 else front
	elif h.get("faces", "") == "light" and lamp != Vector3.INF and Vector2(lamp.x, lamp.z).length() > 0.3:
		front = Vector2(lamp.x, lamp.z)
	elif h.get("faces", "") == "west":
		front = Vector2(-1, 0)
	elif h.get("faces", "") == "south":
		front = Vector2(0, 1)
	elif h.get("faces", "") == "long":		# head or drawbar at one of the narrow ends
		front = Vector2(-1, 0) if size.x > size.z else Vector2(0, -1)
	var number := absi(hash(p.get("id", "")))
	var own: int = number % int(h.get("kinds", 1))		# a few that look different, and the rest share them
	var key := "%s %s %s %s %d" % [h.model, size, front.snappedf(0.01), h.get("put", ""), own]
	if not _standing.has(key):
		_standing[key] = _whole(_places(h, size, front, own))
	if _standing[key] == null:
		return null
	var n := MeshInstance3D.new()
	n.mesh = _standing[key]
	if h.has("shines") or h.has("paper"):
		var s: Array = h.get("shines", h.get("paper"))
		var at: Transform3D = _places(h, size, front, own)[0][1]
		var k = K.new()
		k.box(K.GLOW if h.has("shines") else K.PLAIN, at * Vector3(s[0], s[1], s[2]), Vector3(s[3], s[4], s[5]) * at.basis.get_scale(), Color(s[6]), at.basis.orthonormalized())
		k.build(n, {"reach": 0.5}).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if h.has("lit") and p.get("light", false):
		_lit(n, h.lit, _places(h, size, front, own)[0][1], number)
	return n


## Windows with light behind them, on both sides. One or two stay dark, and no two are as bright.
func _lit(n: Node3D, w: Dictionary, at: Transform3D, number: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	var k = K.new()
	for x in w.at:
		var warm := Color("#d8a65a").darkened(dice.randf_range(0.0, 0.4))
		if dice.randf() < 0.15:
			continue
		for side in [-1.0, 1.0]:
			k.box(K.GLOW, at * Vector3(x, w.y, w.z * side), Vector3(w.size[0], w.size[1], w.size[2]) * at.basis.get_scale(), warm, at.basis.orthonormalized())
	k.build(n, {"reach": 0.5}).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Which model stands where: [[name, place], ...].
func _places(h: Dictionary, size: Vector3, front: Vector2, own: int) -> Array:
	var turn := Transform3D(Basis(Vector3.UP, atan2(-front.x, -front.y)), Vector3.ZERO)
	var wide := size.x
	var deep := size.z
	if absf(front.x) > absf(front.y):
		wide = size.z
		deep = size.x
	var names: Array = h.model if h.model is Array else [h.model]
	var of: Array = h.size
	var least: float = h.get("least", 0.6)
	var most: float = h.get("most", 1.8)
	var up := clampf(size.y / float(of[2]), least, most)
	var back := clampf(deep / float(of[1]), h.get("least_deep", least), most)
	var out := []
	match h.get("put", "one"):
		"one":
			var s := Vector3(clampf(wide / float(of[0]), least, most), up, back)
			if h.has("scale"):
				s = Vector3(h.scale[0], h.scale[1], h.scale[2])
			elif h.get("even", false):		# a tree or mast grows in all directions
				s = Vector3.ONE * size.y / float(of[2])
				turn = turn.rotated(Vector3.UP, own * 1.1)
			if h.has("arm"):
				s.x = h.get("slim", s.y)
				s.z = s.x if h.arm[0] == 0.0 else (front.length() / float(h.arm[0]) if front.length() > 1.01 else s.y)
			out.append([names[own % names.size()], turn * Transform3D(Basis.from_scale(s), Vector3.ZERO)])
		"row":
			var n := maxi(roundi(wide / float(of[0])), 1)
			var each := wide / n
			var along := minf(each / float(of[0]), most)
			for i in n:
				# the other way round where nobody sees it, so that two neighbours don't look the same
				var round_it: bool = h.get("turns", false) and (i + own) % 2 == 1
				var b := Basis(Vector3.UP, PI if round_it else 0.0) * Basis.from_scale(Vector3(along, up, back))
				if h.has("crooked"):
					b = Basis(Vector3.UP, float(h.crooked) * sin(i * 2.4 + own * 1.7)) * b
				out.append([names[(i + own) % names.size()], turn * Transform3D(b, Vector3((i + 0.5) * each - wide * 0.5, 0, 0))])
			if h.get("ends", false):		# a post at the far end, too
				var last: Transform3D = out[-1][1]
				out[-1][1] = last * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
				if n == 1:
					out.append([out[0][0], last])
		"pile":
			var dice := RandomNumberGenerator.new()
			dice.seed = own + 5
			var nx := maxi(roundi(wide / float(of[0])), 1)
			var nz := maxi(roundi(deep / float(of[1])), 1)
			var ny := maxi(roundi(size.y / float(of[2])), 1)
			var each := Vector3(wide / nx, size.y / ny, deep / nz)
			var s := each * Vector3(0.94, 1.0, 0.92) / Vector3(of[0], of[2], of[1])
			for y in ny:
				for x in nx:
					for z in nz:
						if y > 0 and (dice.randf() < 0.22 * y or not out.any(func(o): return o[2] == Vector3i(x, y - 1, z))):
							continue
						var b := Basis(Vector3.UP, dice.randf_range(-0.09, 0.09) + (PI if dice.randf() < 0.5 else 0.0)) * Basis.from_scale(s)
						out.append([names[0], turn * Transform3D(b, Vector3((x + 0.5) * each.x - wide * 0.5, y * each.y, (z + 0.5) * each.z - deep * 0.5)), Vector3i(x, y, z)])
		"given":
			for o in h.places:
				out.append([o[0], Transform3D(Basis(Vector3.UP, deg_to_rad(o[4])), Vector3(o[1], o[2], o[3]))])
	return out


func has_room(house: String) -> bool:
	return about.get("rooms", {}).has(house)


## In which age a plan has its picture: the one asked for if there is one, or else another. Rare houses have only one. "" for none.
func age_near(plan: String, age: String) -> String:
	for a in [age, "looted", "snowed", "lived"]:
		if has_room(plan + "_" + a):
			return a
	return ""


## What lies and stands at the walls of a house, as one mesh around its middle. null if there is nothing for it.
func room(house: String) -> MeshInstance3D:
	var m: String = about.get("rooms", {}).get(house, "")
	if m == "":
		return null
	if not _standing.has(m):
		_standing[m] = _whole([[m, Transform3D.IDENTITY]])
	if _standing[m] == null:
		return null
	var n := MeshInstance3D.new()
	n.mesh = _standing[m]
	return n


func _whole(places: Array) -> ArrayMesh:
	var by := {}		# one surface for each model
	var edge := SurfaceTool.new()
	var has_edge := false
	for o in places:
		var m: String = o[0]
		var got: Dictionary = _files._read(m)
		if got.is_empty():
			return null
		if not by.has(m):
			by[m] = SurfaceTool.new()
		for part in got.parts:
			by[m].append_from(got.parts[part][0], 0, o[1] * got.parts[part][2])
			if got.parts[part][1] != null:
				edge.append_from(got.parts[part][1], 0, o[1] * got.parts[part][2])
				has_edge = true
	var out: ArrayMesh = null
	for m in by:
		out = by[m].commit(out)
		out.surface_set_material(out.get_surface_count() - 1, material(m))
	if out != null and has_edge:
		K._hulls[out] = edge.commit()
	return out


## A tree as a mesh, `high` metres.
func tree(number: int, high: float) -> ArrayMesh:
	var h := how({"kind": "tree"})
	if h.is_empty():
		return null
	var m: String = h.model[number % h.model.size()]
	var key := "%s as a tree %.1f" % [m, high]
	if not _standing.has(key):
		_standing[key] = _whole([[m, Transform3D(Basis.from_scale(Vector3.ONE * high / float(h.size[2])), Vector3.ZERO)]])
	return _standing[key]


## One wing of a wire door, from its hinge on along +X.
func wing(wide: float) -> MeshInstance3D:
	var got: Dictionary = _files._read("wire_wing")
	if got.is_empty():
		return null
	var n := maxi(roundi(wide / 1.32), 1)
	var key := "wing %.2f" % wide
	if not _standing.has(key):
		var all := []
		for i in n:
			all.append(["wire_wing", Transform3D(Basis.from_scale(Vector3(wide / n / 1.32, 0.66, 1.0)), Vector3(wide / n * i, 0, 0))])
		_standing[key] = _whole(all)
	var out := MeshInstance3D.new()
	out.mesh = _standing[key]
	return out


func material(m: String) -> ShaderMaterial:
	if not _paints.has(m):
		var p: ShaderMaterial = _files._shaders.paint("vehicle")
		p.set_shader_parameter("colour", _files._read(m).get("picture"))
		_paints[m] = p
	return _paints[m]
