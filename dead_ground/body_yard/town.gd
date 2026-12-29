extends Node3D
## Builds a scene's data into something to look at. It adds nothing that is in the way: whoever walks, sees or shoots
## asks ground.gd, and that one only knows the data.

const THICK := 0.28			# of a house's wall
const SILL := 0.9
const LINTEL := 2.1
const LOW_CUT := 1.22			# how much of a house stays when it is opened
const PLASTERS := [Color("#ab9156"), Color("#6f8f8c"), Color("#9d9781"), Color("#a07c60"), Color("#7f8c69"), Color("#a8895f"), Color("#7b8a9a")]
const WOODS := [Color("#6e5a44"), Color("#5f7a72"), Color("#7b6a4a"), Color("#5a6f82"), Color("#7a5546")]
const BARE := ["tree", "wire", "sheet_body", "field_kitchen", "copper_boiler", "post_boxes", "tent", "roof_net", "mess_table", "hook_rail", "cot", "fire_drum", "road_stake", "barrier", "barrier_up", "power_line", "snow_bank", "store_rack", "log_seat", "cup_board", "notice_board", "clothes_line", "tea_table", "car_place", "aid_box", "gate_book", "tin_rail", "tin_target", "shutter", "dug_out", "snow_ridge", "bush", "dry_grass", "snow_fence", "felled_trunk", "km_post"]		# no more snow than their models have
const WAYSIDE := ["dry_grass", "bush", "snow_ridge", "road_stake", "km_post"]		# see _wayside
const WAYSIDE_SQUARE := 90.0
const CAMP := [Color("#66705a"), Color("#6f6b58"), Color("#5c675f")]		# barracks
const TRIMS := [Color("#b9b4a3"), Color("#a8b3b0"), Color("#c2b48f"), Color("#8fa3a0")]
const BRICKS := [Color("#6d4b3f"), Color("#735846"), Color("#614a43")]
# what lies under the snow, and its colour
const ROOFS := [[10, Color("#8a4430")], [10, Color("#74402f")], [12, Color("#6f6d66")], [11, Color("#55625d")], [10, Color("#7d4a33")], [11, Color("#6d4a3c")]]

var lib
var K
var _pile := {}				# the prop whose boxes are counted
var _boxes := []
var _post_now := {}
var _scene_sides := {}		# side of a post -> where its box is put
var houses := {}		# id: {rect, top, parts: [MeshInstance3D], cut, open, enter, roof}
var doors := {}			# id: {node, open, at, wide, swing, kind, now}
var lamps := {}			# house -> its lights
var _houses := []
var _lights := []
var fires := []			# [light, strength, seed] that flicker
var panes := {}			# light -> the window that shines while it burns
var smoke := []			# [node, house] over chimneys where somebody heats
var goes := {}			# spot -> what stands there until somebody takes it
var _open_at := Vector2.INF
var _boots := {}		# id of a car that stands: {p, dice, node, shut, open}
var props := {}			# id: node
var big := []			# what hides itself: {node, at, points, most, reach}

var night := false		# then night.gd has all the light, and nothing shines on what is only remembered
var in_land := false	# one of many places of a land: what is around it is drawn by somebody else
var in_game := false		# it stands on Defilade's ground: nothing is drawn around it, and `shift` says where on the map it is
var shift := Vector2.ZERO
var mould := false			# one house alone, from which streets.gd takes copies
var beyond				# body_yard/beyond.gd: the land behind the last wall

var _dice := RandomNumberGenerator.new()
var _stuff
var _shapes := {}			# house -> what `_shape` made of it, until it stands
var _wall_shape
var _kinds := []			# of trees
var _paths := []			# files of models that nobody has read yet: [who reads them, name, path]
var _unpacked := []


func setup(new_lib, scene: Dictionary, good: bool) -> void:
	for step in steps(new_lib, scene, good):
		step.call()


## The same as single pieces of work, one after the other, for whoever builds while somebody watches (body_yard/towns.gd).
func steps(new_lib, scene: Dictionary, good: bool) -> Array[Callable]:
	var out: Array[Callable] = [_begin.bind(new_lib, scene), _ground.bind(scene)]
	for b in scene.get("buildings", []):
		out.append_array([_house.bind(b, scene), _put_roof.bind(b)])
	out.append(_walls.bind(scene))
	for d in scene.get("doors", []):
		out.append(_door.bind(d))
	var many := {}				# square of the land -> what lies beside its roads
	for p in scene.get("props", []):
		if p.kind in WAYSIDE and not mould:
			var square := Vector2i((_v(p.at) / WAYSIDE_SQUARE).floor())
			many[square] = many.get(square, []) + [p]
		else:
			out.append(_prop.bind(p, good))
	for square in many:
		out.append(_wayside.bind(many[square]))
	out.append(_rest.bind(scene))
	if mould:
		return out			# trees belong to the land, or every copy of a house would bring its own
	for i in 4:
		out.append(_grow.bind(i))
	out.append(_trees.bind(scene))
	return out


## The long work on houses and walls ahead of its steps, on another core: it only fills lists of points and touches no node.
## After `_begin`, and nothing else may be done with this town until it is through.
func prepare(scene: Dictionary) -> void:
	for f in _paths:
		_unpacked.append(f[0].unpack(f[2], f[0]._small))
	for b in scene.get("buildings", []):
		_shapes[b.id] = _shape(b, scene)
	_wall_shape = _shape_of_walls(scene)


## What `prepare` has to read, and afterwards a step for each file, for whoever goes through `steps`.
func models(scene: Dictionary) -> Array[Callable]:
	var cars := []
	for p in scene.get("props", []):
		cars.append_array(_stuff.vehicles.files_for(p.kind, "", p.get("state", "whole")))
	var seen := {}
	for all in [[_stuff.vehicles, cars], [_stuff.things._files, _stuff.things.files_for(scene)]]:
		for f in all[1]:
			var path: String = all[0].still_to_read(f)
			if path != "" and not seen.has(path):
				seen[path] = true
				_paths.append([all[0], f, path])
	var out: Array[Callable] = []
	for i in _paths.size():
		out.append(_model.bind(i))
	return out


func _model(i: int) -> void:
	var f: Array = _paths[i]
	if f[0].still_to_read(f[1]) != "":
		f[0].ahead[f[1]] = _unpacked[i]
		f[0]._read(f[1])
	_unpacked[i] = {}


func _begin(new_lib, scene: Dictionary) -> void:
	lib = new_lib
	K = lib.of("body_yard/kit")
	_stuff = lib.of("body_yard/props").new()
	_stuff.K = K
	_stuff.camp = lib.of("body_yard/camp").new()
	_stuff.camp.K = K
	_stuff.yonder = lib.of("body_yard/yonder").new()
	_stuff.yonder.K = K
	_stuff.vehicles = lib.of("body_yard/vehicles").of(lib)
	_stuff.vehicles.ready_for(scene)
	_stuff.things = lib.of("body_yard/things").of(lib)
	_lights = scene.get("lights", [])
	_dice.seed = hash(scene.id)
	night = scene.get("light", {}).get("night", false)
	_noise()
	if not in_game and not mould and not in_land:
		beyond = lib.of("body_yard/beyond").new()
		beyond.make(self, scene, K, _stuff)
	_houses = scene.get("buildings", [])


func _rest(scene: Dictionary) -> void:
	for x in scene.get("spots", []):
		if x.kind == "tin":
			var p := {"id": x.id, "kind": "tin_target", "at": x.at, "size": [0.13, 0.13], "height": 0.15, "turn": 0.0}
			var tin = _stuff.thing(p, _dice, _front(p), _lamp_at(p), {})
			if tin != null:
				add_child(tin)
				tin.position = Vector3(x.at[0], float(x.get("high", 0.98)), x.at[1])
				K.put(tin, "reach", 0.5)
				K.put(tin, "glow", 0.2)
				goes[x.id] = tin
			continue
		if x.get("looks", "") in ["spade", "pistol"]:
			var k = K.new()
			var m
			# larger than it is, so that it's found
			if x.looks == "spade":		# blade down, leaning against the wall
				k.tool("spade", Transform3D(Basis(Vector3.BACK, 0.3) * Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * 1.8), Vector3(0, 0.8, 0)))
				m = k.build(self, {"reach": 0.4, "snow": 0.7})
				m.position = Vector3(x.at[0], 0.03, x.at[1])
			else:		# on its side, on something light
				k.box(K.PLAIN, Vector3.ZERO, Vector3(0.5, 0.02, 0.75), Color("#b9b09a"))
				k.tool(x.looks, Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, PI / 2).scaled(Vector3.ONE * 2.2), Vector3(0, 0.05, 0)))
				m = k.build(self, {"reach": 0.4, "glow": 0.2})
				m.position = Vector3(x.lies[0], x.lies[2], x.lies[1])
			goes[x.id] = m
	for side in scene.get("defence", {}).get("sides", {}):
		if scene.defence.sides[side].has("box"):
			_scene_sides[side] = scene.defence.sides[side].box


# ------------------------------------------------------------------ the ground

func _noise() -> void:
	rubble = lib.of("body_yard/shaders").rubble()
	if not in_game:		# there every paint gets it by itself, see shaders.gd
		RenderingServer.global_shader_parameter_set("rubble", rubble)
	if snow == null:
		snow = _drifts()

var rubble: ImageTexture
static var snow: ImageTexture		# the same everywhere, so it's made once


## How snow lies: its slope to the east and to the south (0.5 is flat), its height, and the grain of its surface.
func _drifts() -> ImageTexture:
	const N := 256
	var high := FastNoiseLite.new()
	high.seed = 31
	high.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	high.frequency = 0.022
	high.fractal_octaves = 3
	high.fractal_gain = 0.42
	var h := high.get_seamless_image(N, N).get_data()
	high.seed = 32
	high.frequency = 0.3
	var g := high.get_seamless_image(N, N).get_data()
	var all := PackedByteArray()
	all.resize(N * N * 4)
	for y in N:
		for x in N:
			var i := y * N + x
			# over a few points, because a picture has only 256 heights
			var east := h[y * N + (x + 3) % N] - h[y * N + (x + N - 3) % N]
			var south := h[((y + 3) % N) * N + x] - h[((y + N - 3) % N) * N + x]
			all[i * 4] = clampi(128 + east * 2, 0, 255)
			all[i * 4 + 1] = clampi(128 + south * 2, 0, 255)
			all[i * 4 + 2] = h[i]
			all[i * 4 + 3] = g[i]
	var im := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, all)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


const KINDS := {
	"road": [0, Color("#4d4f4e")], "pavement": [1, Color("#686760")], "grass": [2, Color("#5c5c40")],
	"yard": [3, Color("#6a5f50")], "floor": [4, Color("#7a5f45")], "tiles": [5, Color("#6f6d63")], "waste": [6, Color("#4c4c3a")],
	"ice": [7, Color("#5f6a72")],
}
var _roads: Array[Rect2] = []
var _has_grass := false		# then a plate of ours lies under everything, and only that one ends raggedly
var _worn: Array[Vector4] = []		# where the snow is trodden down: x, z, how wide, how much


func _ground(scene: Dictionary, lay := true) -> void:
	var s: Array = scene.size
	if lay and not in_game and not mould and not in_land:
		_plate("waste", [s[0] - 60.0, s[1] - 60.0, s[2] - s[0] + 120.0, s[3] - s[1] + 120.0], -0.02)
	_roads.clear()
	_worn.clear()
	_has_grass = scene.get("ground", []).any(func(g): return g.kind == "grass")
	for g in scene.get("ground", []):
		if g.kind == "road" and not g.has("slant"):
			var whole: Array = g.get("of", g.rect)
			_roads.append(Rect2(whole[0], whole[1], whole[2], whole[3]))
	for d in scene.get("doors", []):
		_worn.append(Vector4((d.from[0] + d.to[0]) * 0.5, (d.from[1] + d.to[1]) * 0.5, 4.2 if d.get("kind", "") == "gate" else 3.2, 0.9))
	for p in scene.get("props", []):
		if p.get("kind", "") in ["stove", "field_kitchen"]:		# where people stand and wait
			_worn.append(Vector4(p.at[0], p.at[1], 4.4, 0.8))
		elif p.get("kind", "") == "tent":
			_worn.append(Vector4(p.at[0], p.at[1] + p.size[1] * 0.5, 3.4, 0.7))
	for w in scene.get("worn", []):		# paths and places where many have walked: x, z, how wide, how much
		_worn.append(Vector4(w[0], w[1], w[2], w[3]))
	for b in scene.get("buildings", []):
		if not b.get("enter", false) and b.get("look", "") != "shed":
			# in front of the painted doors, see _blind_sides
			var box := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
			var out := _front_of(b, box)
			var on := box.get_center() + out * (box.size * 0.5 + Vector2(0.8, 0.8))
			_worn.append(Vector4(on.x, on.y, 2.6, 0.8))
	if not lay:
		return
	var up := 0.0
	for g in scene.get("ground", []):
		_plate(g.kind, g.rect, g.get("up", up), false, g)
		up += 0.004
	for b in scene.get("buildings", []):
		if b.get("enter", false):
			_plate(_floor_of(b), b.rect, 0.09, true)


func _floor_of(b: Dictionary) -> String:
	var halls := {"market_hall": "tiles", "factory": "pavement"}		# nobody lays boards where barrows roll all day
	var plan: String = b.get("style", "").rsplit("_", true, 1)[0]
	if halls.has(plan):
		return halls[plan]
	if b.get("look", "") == "official" or b.id == "chemist":
		return "tiles"
	return "yard" if b.get("look", "") == "shed" else "floor"


## `more`: a piece of a road has the whole road as `of`, and its angle as `slant` (rules/plots.gd).
func _plate(kind: String, r: Array, y: float, inside := false, more := {}) -> void:
	var m := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(r[2], r[3])
	m.mesh = p
	m.position = Vector3(r[0] + r[2] * 0.5, y, r[1] + r[3] * 0.5)
	var paint: ShaderMaterial = lib.of("body_yard/shaders").paint("ground")
	var how: Array = KINDS.get(kind, KINDS.yard)
	paint.set_shader_parameter("kind", how[0])
	paint.set_shader_parameter("tint", how[1])
	paint.set_shader_parameter("inside", inside)
	paint.set_shader_parameter("shift", shift)
	if beyond != null:
		paint.set_shader_parameter("beyond", beyond.picture)
		paint.set_shader_parameter("beyond_area", Vector4(beyond.area.position.x, beyond.area.position.y, beyond.area.size.x, beyond.area.size.y))
	var of: Array = more.get("of", r)
	paint.set_shader_parameter("box", Vector4(of[0], of[1], of[2], of[3]))
	if more.has("slant"):
		var mid := Vector2(of[0] + of[2] * 0.5, of[1] + of[3] * 0.5)
		var on := mid + (Vector2(m.position.x, m.position.z) - mid).rotated(more.slant)
		m.position = Vector3(on.x, y, on.y)
		m.rotation.y = -float(more.slant)
		paint.set_shader_parameter("slant", Vector4(mid.x, mid.y, cos(more.slant), sin(more.slant)))
	if not inside:
		paint.set_shader_parameter("snow", snow)
		_near(paint, kind, Rect2(r[0], r[1], r[2], r[3]), Rect2(of[0], of[1], of[2], of[3]))
		if in_game and (more.get("land") == true or kind in ["yard", "pavement"] and minf(r[2], r[3]) > 12.0 and not _has_grass):
			paint.set_shader_parameter("frays", true)
	m.material_override = paint
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


## What lies beside a piece of ground and leaves its marks on it.
func _near(paint: ShaderMaterial, kind: String, r: Rect2, whole: Rect2) -> void:
	if kind in ["grass", "waste", "ice"]:
		return
	var roads := PackedVector4Array()
	for o in _roads:
		if roads.size() < 6 and not (kind == "road" and o == whole) and o.grow(0.3).intersects(r):
			roads.append(Vector4(o.position.x, o.position.y, o.size.x, o.size.y))
	var worn := PackedVector4Array()
	for w in _worn:
		if worn.size() < 12 and r.grow(w.z).has_point(Vector2(w.x, w.y)):
			worn.append(w)
	paint.set_shader_parameter("roads_n", roads.size())
	paint.set_shader_parameter("worn_n", worn.size())
	roads.resize(6)
	worn.resize(12)
	paint.set_shader_parameter("roads", roads)
	paint.set_shader_parameter("worn", worn)


# ------------------------------------------------------------------ houses

## What a house is made of, always the same for the same one. The data may say it; most of it comes from its name.
func _style(b: Dictionary, scene: Dictionary) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(str(b.get("style", b.id)) + "looks")
	for i in 3:
		dice.randf()
	var look: String = b.get("look", "")
	var camp: bool = look == "" and str(scene.id).begins_with("echo")
	var out := {"dice": dice, "look": look, "pattern": K.PLASTER, "colour": PLASTERS[dice.randi() % PLASTERS.size()], "trim": TRIMS[dice.randi() % TRIMS.size()],
		"under": ROOFS[dice.randi() % ROOFS.size()], "shape": ["gable", "half", "hip", "gable", "half"][dice.randi() % 5], "steep": 0.27, "lamps": [], "panes": [], "camp": camp, "flat": false, "wood": false, "bare": dice.randf_range(0.2, 0.46)}
	if look == "":
		look = "barracks" if camp else ["plaster", "wood", "plaster", "brick", "flat", "plaster", "wood"][dice.randi() % 7]
	match look:
		"brick":
			out.pattern = K.BRICK
			out.colour = BRICKS[dice.randi() % BRICKS.size()]
		"wood":
			out.pattern = K.LOGS
			out.colour = WOODS[dice.randi() % WOODS.size()]
			out.wood = true
		"flat":
			out.pattern = K.PANEL
			out.colour = [Color("#8f897a"), Color("#86897f"), Color("#978a70")][dice.randi() % 3]
			out.flat = true
			out.bare = 0.12
		"barracks":
			out.pattern = K.BOARDS
			out.colour = CAMP[dice.randi() % CAMP.size()]
			out.trim = Color("#8d8a76")
			out.under = [K.SNOWY_SHEET, Color("#565c55")] if dice.randf() < 0.6 else [K.SNOWY_SLATE, Color("#66665f")]
			out.shape = "gable"
			out.steep = 0.17
		"shed":
			out.pattern = K.BOARDS
			out.colour = Color("#7c7466")
			out.trim = Color("#5b5145")
			out.under = [K.SNOWY_SHEET, Color("#6d6a62")]
			out.shape = "gable"
			out.steep = 0.16
		"official":
			out.colour = Color("#a08d56")
			out.trim = Color("#bdb6a2")
			out.under = [K.SNOWY_SHEET, Color("#59655f")]
			out.shape = "hip"
	return out


## The walls of a house with what is in them. The roof comes after, in `_put_roof`.
func _house(b: Dictionary, scene: Dictionary) -> void:
	if not _shapes.has(b.id):
		_shapes[b.id] = _shape(b, scene)
	var s: Dictionary = _shapes[b.id]
	if s.enter:
		var inside = _stuff.things.room(b.id)
		if inside != null:
			add_child(inside)
			inside.position = Vector3(s.rect.get_center().x, 0.1, s.rect.get_center().y)
			K.put(inside, "reach", 0.5)
			K.put(inside, "snow", 0.0)
	for at in s.how.lamps:
		var l := OmniLight3D.new()
		l.position = at
		l.light_color = Color("#ffbd6e")
		l.omni_range = 9.0
		l.light_energy = 2.6
		l.omni_attenuation = 1.2
		add_child(l)
	for p in s.how.panes:
		panes[p[0]] = p[1].build(self, {"reach": 0.42, "one_sided": 1.0, "snow": 0.95, "snow_from": 0.05, "glow": 0.6})
		panes[p[0]].position = p[2]
	s.walls = s.walls.build(self, {"reach": 0.42, "one_sided": 1.0, "snow": 0.95, "snow_from": 0.6 if s.enter else 0.05})


## The roof is a thing of its own, because it is known as soon as the house was seen.
func _put_roof(b: Dictionary) -> void:
	var s: Dictionary = _shapes[b.id]
	_shapes.erase(b.id)
	var roof = s.roof.build(self, {"reach": 0.5, "snow": 1.0})
	houses[b.id] = {"rect": s.rect, "top": s.top, "parts": [s.walls, roof], "roof": roof, "cut": 1000.0, "open": 0.0, "enter": s.enter, "known": 0.0, "high": s.high}
	for l in _lights:
		if l.kind in ["window", "fire", "lantern"] and s.rect.grow(1.2).has_point(_v(l.at)) and not s.chimneys.is_empty():
			_smoke(s.chimneys[0], b.id)
			break


## All of a house as points, without a node.
func _shape(b: Dictionary, scene: Dictionary) -> Dictionary:
	var r := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
	var enter: bool = b.get("enter", false)
	var high: float = b.get("height", 6.0)
	var how := _style(b, scene)
	var pattern: int = how.pattern
	var c: Color = how.colour
	var trim: Color = how.trim
	# the snow makes a roof thicker, so what carries it begins lower: the house hides no more of the street than it did
	var top := high - 0.2
	var wall_top := top if how.flat else top - 0.09		# under the slope, which begins lower outside
	var plain: bool = how.look == "shed" or how.camp
	var k = K.new()
	var ground_floor := 0.0
	if enter:
		ground_floor = 2.8
		_ground_floor(k, b, r, scene, pattern, c)
	else:
		# nobody ever gets in. Opened for the view, it shows the boards of a ceiling with its beams, not a black hole
		var inner := r.grow(-THICK * 0.5)
		k.box(K.PLAIN, Vector3(inner.get_center().x, LOW_CUT - 0.14, inner.get_center().y), Vector3(inner.size.x, 0.05, inner.size.y), Color("#4b443b"))
		var along: bool = inner.size.x >= inner.size.y		# beams lie across the shorter way
		var length: float = inner.size.x if along else inner.size.y
		var beams := maxi(2, roundi(length / 1.5))
		for n in beams:
			var on: float = (n + 0.5) / beams * length
			var at := Vector2(inner.position.x + on, inner.get_center().y) if along else Vector2(inner.get_center().x, inner.position.y + on)
			var size := Vector3(0.16, 0.08, inner.size.y) if along else Vector3(inner.size.x, 0.08, 0.16)
			k.box(K.PLAIN, Vector3(at.x, LOW_CUT - 0.08, at.y), size, Color("#6a5f50"))
	k.wall(pattern, r.position, Vector2(r.end.x, r.position.y), ground_floor, wall_top, THICK, c, THICK * 0.5)
	k.wall(pattern, Vector2(r.position.x, r.end.y), r.end, ground_floor, wall_top, THICK, c, THICK * 0.5)
	k.wall(pattern, r.position, Vector2(r.position.x, r.end.y), ground_floor, wall_top, THICK, c, -THICK * 0.5)
	k.wall(pattern, Vector2(r.end.x, r.position.y), r.end, ground_floor, wall_top, THICK, c, -THICK * 0.5)
	# a base of stone, a band between the floors, one under the roof
	var bands := [[0.0, 0.5, 0.12, Color("#4a4843")]]
	if how.wood:
		bands.append([top - 0.42, top - 0.14, 0.1, trim.darkened(0.2)])
	elif how.flat:
		bands.append([top - 0.12, top + 0.06, 0.12, c.darkened(0.25)])
	elif not plain:
		bands.append_array([[2.95, 3.1, 0.08, trim.darkened(0.12)], [top - 0.45, top - 0.19, 0.18, trim.darkened(0.05)]])
	for band in bands:
		if enter and band[0] < 0.1:
			continue
		var o: float = band[2]
		var e := r.grow(o * 0.5)
		for w in [[e.position, Vector2(e.end.x, e.position.y)], [Vector2(e.position.x, e.end.y), e.end], [e.position, Vector2(e.position.x, e.end.y)], [Vector2(e.end.x, e.position.y), e.end]]:
			k.wall(K.PLASTER if band[0] < 0.1 and not (how.wood or plain) else K.PLAIN, w[0], w[1], band[0], band[1], THICK + o, band[3], (THICK + o) * 0.5)
	if how.wood or how.camp:		# boards at the corners
		for p in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
			if not enter:
				k.box(K.PLAIN, Vector3(p.x, top * 0.5 + 0.12, p.y), Vector3(0.44, top - 0.56, 0.44), trim.darkened(0.15))
	for w in scene.get("windows", []):
		if w.get("building", "") == b.id:
			_window(k, w, r, how, enter)
	var gaps := _blind_sides(k, b, r, scene, how, top)
	_entrances(k, r, scene, how, gaps)
	_foot(k, b, r, gaps)
	if not plain and not enter:
		for x in [r.position.x + 0.35, r.end.x - 0.35]:
			k.pole(K.PLAIN, Vector3(x, 0.25, r.end.y + 0.26), Vector3(x, top - 0.1, r.end.y + 0.26), 0.055, 0.055, Color("#5b5f5e"), 5)
			k.pole(K.PLAIN, Vector3(x, 0.25, r.position.y - 0.26), Vector3(x, top - 0.1, r.position.y - 0.26), 0.055, 0.055, Color("#5b5f5e"), 5)
	var t = K.new()
	var rise: float = minf(r.size.x, r.size.y) * how.steep
	var chimneys: Array = _flat_roof(t, r, top, how) if how.flat else _roof(t, r, top, rise, how)
	return {"rect": r, "top": high + rise + 1.5, "enter": enter, "high": high, "how": how, "walls": k, "roof": t, "chimneys": chimneys}


## Slopes, snow, eaves, dormers and chimneys. Gives the tops of the chimneys.
func _roof(t, r: Rect2, low: float, rise: float, how: Dictionary) -> Array:
	const OUT := 0.36			# with the snow over it still less than half a metre
	var dice: RandomNumberGenerator = how.dice
	var along_x := r.size.x >= r.size.y
	var c := r.get_center()
	var hu := (r.size.x if along_x else r.size.y) * 0.5		# half along the ridge
	var hv := (r.size.y if along_x else r.size.x) * 0.5		# half across
	var u := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var v := Vector3(0, 0, 1) if along_x else Vector3(-1, 0, 0)
	var at := func(a: float, b: float, y: float) -> Vector3:
		return Vector3(c.x, y, c.y) + u * a + v * b
	var slope := rise / hv
	var hip: bool = how.shape == "hip"
	var half: bool = how.shape == "half"
	var run := hv + OUT
	var end := hu + (OUT if hip else OUT * 0.7)
	var lowest := low - slope * OUT
	var full := slope * run
	var from := 0.0 if hip else 0.55
	var less := run if hip else (run * (1.0 - from) if half else 0.0)
	var under: int = how.under[0]
	var colour: Color = how.under[1]
	var dark: Color = Color("#4b4a44") if not how.wood else how.trim.darkened(0.2)
	var seed_ := float(absi(hash(r.position)) % 500)
	for s in [-1.0, 1.0]:
		var slid := []
		for i in dice.randi_range(1, 2 if hv < 5.0 else 3):
			slid.append([dice.randf_range(-0.8, 0.8) * end, dice.randf_range(0.3, 1.0), dice.randf_range(0.25, 0.75)])
		t.sheet(under, at.call(0, run * s, lowest), u * s, -v * s, run, full, end, colour, {"from": from, "less": less, "bare": how.bare, "slid": slid, "seed": seed_, "thick": 0.19})
		# below it, dark, and the board and the gutter along the eaves
		var h0 := lowest - 0.13
		var below := [at.call(-end, run * s, h0), at.call(end, run * s, h0)]
		if half:
			below.append_array([at.call(end, run * (1.0 - from) * s, lowest + full * from - 0.2), at.call(end - less, 0, lowest + full - 0.2), at.call(less - end, 0, lowest + full - 0.2), at.call(-end, run * (1.0 - from) * s, lowest + full * from - 0.2)])
		else:
			below.append_array([at.call(end - less, 0, lowest + full - 0.2), at.call(less - end, 0, lowest + full - 0.2)])
		if s < 0:
			below.reverse()
		t.face(K.PLAIN, below, Color("#23211e"))
		var e0: Vector3 = at.call(-end, (run - 0.02) * s, lowest - 0.08)
		var e1: Vector3 = at.call(end, (run - 0.02) * s, lowest - 0.08)
		t.wall(K.PLAIN, Vector2(e0.x, e0.z), Vector2(e1.x, e1.z), lowest - 0.17, lowest - 0.01, 0.05, dark)
		if not (how.camp or how.look == "shed" or how.wood):
			t.pole(K.PLAIN, at.call(-end + 0.05, (run + 0.05) * s, lowest - 0.1), at.call(end - 0.05, (run + 0.05) * s, lowest - 0.1), 0.065, 0.065, Color("#6c706e"), 5)
		_icicles(t, at.call(-end, (run + 0.06) * s, lowest - 0.06), at.call(end, (run + 0.06) * s, lowest - 0.06), slid, s, dice)
		# the ends: a slope of their own, or a gable with its boards
		if hip:
			t.sheet(under, at.call(end * s, 0, lowest), -v * s, -u * s, run, full, run, colour, {"less": run, "bare": how.bare, "slid": [[dice.randf_range(-0.4, 0.4) * run, dice.randf_range(0.3, 0.7), dice.randf_range(0.2, 0.45)]], "seed": seed_})
			var g0: Vector3 = at.call((end - 0.02) * s, -run, 0)
			var g1: Vector3 = at.call((end - 0.02) * s, run, 0)
			t.wall(K.PLAIN, Vector2(g0.x, g0.z), Vector2(g1.x, g1.z), lowest - 0.17, lowest - 0.01, 0.05, dark)
			for q in [-1.0, 1.0]:
				t.pole(K.PLAIN, at.call(end * s, run * q, lowest + 0.02), at.call((end - run) * s, 0, lowest + full + 0.02), 0.07, 0.07, colour.darkened(0.35), 4)
		else:
			var cutoff := from if half else 1.0
			var gable := [at.call(hu * s, -hv, low - 0.15), at.call(hu * s, hv, low - 0.15)]
			var up := full * cutoff + lowest - 0.06
			if half:
				gable.append_array([at.call(hu * s, run * (1.0 - from), up), at.call(hu * s, -run * (1.0 - from), up)])
				t.sheet(under, at.call(end * s, 0, lowest + full * from), -v * s, -u * s, run * (1.0 - from), full * (1.0 - from), run * (1.0 - from), colour, {"less": run * (1.0 - from), "bare": how.bare * 0.6, "seed": seed_})
			else:
				gable.append(at.call(hu * s, 0, up))
			if s > 0:
				gable.reverse()
			t.face(how.pattern, gable, how.colour)
			for q in [-1.0, 1.0]:
				_board(t, at.call(end * s, run * q, lowest - 0.06), at.call(end * s, run * (1.0 - cutoff) * q, lowest + full * cutoff - 0.06), dark if not how.wood else how.trim)
			if not how.look == "shed" and rise > 2.2:
				var spot: Vector3 = at.call(hu * s, 0, 0)
				_frame(t, Vector2(spot.x, spot.z), Vector2(u.x, u.z) * s, 0.9, low + 0.45, 1.05, how, false, false, 0.0)
	# the ridge itself, seen where the wind has cleared it
	var ridge := end - less
	if ridge > 0.4:
		t.pole(K.PLAIN, at.call(-ridge, 0, lowest + full + 0.03), at.call(ridge, 0, lowest + full + 0.03), 0.11, 0.11, colour.darkened(0.3), 5)
	var tall := func(a: float, b: float) -> float:		# how high the roof is there
		var in_ := hv - absf(b)
		if hip:
			in_ = minf(in_, hu - absf(a))
		return low + slope * in_
	var taken := []
	if not (how.camp or how.look == "shed") and hv > 5.0:
		for s in [-1.0, 1.0]:
			var n: int = [0, 1, 2, 1][dice.randi() % 4]
			for i in n:
				var a := (0.0 if n == 1 else (i - 0.5) * hu * 0.9) + dice.randf_range(-0.8, 0.8)
				if hip:
					a *= 0.6
				_dormer(t, at, a, s, hv - 1.9, tall.call(0.0, hv - 1.9), slope, u, v, how, seed_)
				taken.append(Vector2(a, s))
	var out := []
	for i in 1 + dice.randi() % 2:
		var a := hu * ([-0.36, 0.3][i] as float) * (0.5 if hip else 1.0) + dice.randf_range(-0.6, 0.6)
		var b := hv * dice.randf_range(0.12, 0.24) * (1.0 if dice.randf() < 0.5 else -1.0)
		var y: float = tall.call(a, b)
		var m: Vector3 = at.call(a, b, y)
		if how.camp or how.look == "shed":
			t.pole(K.PLAIN, m - Vector3(0, 0.2, 0), m + Vector3(0, 1.15, 0), 0.11, 0.11, Color("#3b3a38"), 7)
			t.pole(K.PLAIN, m + Vector3(0, 1.2, 0), m + Vector3(0, 1.36, 0), 0.24, 0.03, Color("#4d4c49"), 7)
			out.append(m + Vector3(0, 1.3, 0))
			break
		var up := rise * 0.95 + low + 0.45 - y
		t.box(K.BRICK, m + Vector3(0, up * 0.5 - 0.3, 0), Vector3(0.78, up + 0.6, 0.62), Color("#77503f"), Basis(u, Vector3.UP, u.cross(Vector3.UP)))
		t.box(K.PLAIN, m + Vector3(0, up - 0.12, 0), Vector3(0.94, 0.14, 0.78), Color("#5a5049"), Basis(u, Vector3.UP, u.cross(Vector3.UP)))
		t.box(K.PLASTER, m + Vector3(0, up + 0.1, 0), Vector3(0.42, 0.2, 0.3), Color("#2a2725"), Basis(u, Vector3.UP, u.cross(Vector3.UP)))
		# lead around it, dark: here the snow melts first
		t.box(K.GLASS, m + Vector3(0, 0.12, 0), Vector3(1.05, 0.5, 0.95), Color("#39393a"), Basis(u, Vector3.UP, u.cross(Vector3.UP)))
		out.append(m + Vector3(0, up + 0.2, 0))
	return out


## A board along the edge of a gable.
func _board(t, a: Vector3, b: Vector3, colour: Color) -> void:
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	t.box(K.PLAIN, (a + b) * 0.5, Vector3(a.distance_to(b), 0.2, 0.07), colour, Basis(way, side.cross(way), side))


func _icicles(t, a: Vector3, b: Vector3, slid: Array, s: float, dice: RandomNumberGenerator) -> void:
	var l := a.distance_to(b)
	var x := dice.randf_range(0.5, 3.0)
	while x < l - 0.4:
		if K.soft(a.x + a.z + x, 3.0 * s, 2.2) > 0.25:
			var tall := dice.randf_range(0.14, 0.42)
			var p := a.lerp(b, x / l)
			t.pole(K.SNOW, p - Vector3(0, tall, 0), p, 0.005, 0.03, Color.WHITE, 3)
		x += dice.randf_range(0.14, 0.4)


## A window that looks out of the roof. `b` is how far from the ridge it stands, on the side `s`.
func _dormer(t, at: Callable, a: float, s: float, b: float, y: float, slope: float, u: Vector3, v: Vector3, how: Dictionary, seed_: float) -> void:
	const WIDE := 0.85			# half of it
	const HIGH := 1.05
	var ridge := y + HIGH + 0.42
	var deep := (ridge - y) / slope
	var m: Vector3 = at.call(a, (b - deep * 0.5) * s, y + HIGH * 0.5 - 0.3)
	t.box(how.pattern, m, Vector3(WIDE * 2.0, HIGH + 0.6, deep), how.colour, Basis(u, Vector3.UP, u.cross(Vector3.UP)))
	var front := [at.call(a - WIDE, b * s, y + HIGH - 0.02), at.call(a + WIDE, b * s, y + HIGH - 0.02), at.call(a, b * s, ridge)]
	if s > 0:
		front.reverse()
	t.face(how.pattern, front, how.colour)
	for q in [-1.0, 1.0]:
		var half := deep * 0.5 + 0.15
		var edge: Vector3 = at.call(a + (WIDE + 0.22) * q, (b + 0.3 - half) * s, y + HIGH - 0.1)
		t.sheet(how.under[0], edge, -v * q, -u * q, WIDE + 0.22, 0.54, half, how.under[1], {"thick": 0.15, "step": 0.5, "bare": 0.15, "seed": seed_})
		_board(t, at.call(a + (WIDE + 0.22) * q, (b + 0.3) * s, y + HIGH - 0.14), at.call(a, (b + 0.3) * s, ridge - 0.02), how.trim.darkened(0.1))
	var p: Vector3 = at.call(a, b * s, 0)
	_frame(t, Vector2(p.x, p.z), Vector2(v.x, v.z) * s, 0.85, y + 0.16, 0.8, how, false, false, 0.0)


## Flat, with a low wall around it, a hatch and pipes.
func _flat_roof(t, r: Rect2, top: float, how: Dictionary) -> Array:
	var dice: RandomNumberGenerator = how.dice
	var c := r.get_center()
	var y := top - 0.42
	t.sheet(K.SNOWY_SLATE, Vector3(c.x, y, r.end.y), Vector3(1, 0, 0), Vector3(0, 0, -1), r.size.y, 0.01, r.size.x * 0.5, Color("#3f4040"), {"bare": 0.3, "thick": 0.24, "step": 0.6, "seed": r.position.x})
	for w in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.position.x, r.end.y), r.end], [r.position, Vector2(r.position.x, r.end.y)], [Vector2(r.end.x, r.position.y), r.end]]:
		t.cap(w[0], w[1], top + 0.05, THICK + 0.12, 0.1, 0.8)
		# blown against the low wall
		t.bank(w[0], w[1], (c - (w[0] + w[1]) * 0.5).normalized(), 1.1, 0.3, y + 0.15)
	var hatch := c + Vector2(dice.randf_range(-0.25, 0.25) * r.size.x, dice.randf_range(-0.2, 0.2) * r.size.y)
	t.box(K.PLASTER, Vector3(hatch.x, y + 0.7, hatch.y), Vector3(2.2, 1.4, 1.8), how.colour.darkened(0.1))
	t.cap(hatch - Vector2(1.2, 0), hatch + Vector2(1.2, 0), y + 1.4, 2.0, 0.24)
	var out := []
	for i in 3:
		var p := r.position + r.size * Vector2(0.2 + 0.3 * i + dice.randf_range(-0.06, 0.06), dice.randf_range(0.3, 0.7))
		if p.distance_to(hatch) > 2.0:
			t.pole(K.PLAIN, Vector3(p.x, y, p.y), Vector3(p.x, y + 1.0, p.y), 0.13, 0.13, Color("#4b4c4b"), 7)
			t.pole(K.PLAIN, Vector3(p.x, y + 1.05, p.y), Vector3(p.x, y + 1.2, p.y), 0.26, 0.05, Color("#5a5b59"), 7)
			out.append(Vector3(p.x, y + 1.2, p.y))
	return out


## Snow along the foot of a house, blown there. Not before a door, not where the next house stands.
func _foot(k, b: Dictionary, r: Rect2, gaps: Array) -> void:
	var o := THICK * 0.5 + 0.05
	var g := r.grow(o)
	for w in [[g.position, Vector2(g.end.x, g.position.y), Vector2(0, -1)], [Vector2(g.position.x, g.end.y), g.end, Vector2(0, 1)], [g.position, Vector2(g.position.x, g.end.y), Vector2(-1, 0)], [Vector2(g.end.x, g.position.y), g.end, Vector2(1, 0)]]:
		var l: float = w[0].distance_to(w[1])
		var from := -1.0
		var x := 0.0
		while x <= l + 0.01:
			var p: Vector2 = w[0].lerp(w[1], x / l)
			var free := _is_free(b, p + w[2] * 0.5) and x < l - 0.2
			for q in gaps:
				free = free and p.distance_to(q) > 1.15
			if free and from < 0.0:
				from = x
			elif not free and from >= 0.0:
				k.bank(w[0].lerp(w[1], from / l), p, w[2], 0.62, 0.34)
				from = -1.0
			x += 0.25


## Does no other house stand there?
func _is_free(b: Dictionary, p: Vector2) -> bool:
	for other in _houses:
		if other.id != b.id and Rect2(other.rect[0], other.rect[1], other.rect[2], other.rect[3]).grow(0.2).has_point(p):
			return false
	return true


## A little roof and a step at every door that can be opened. It hangs over the door's upper edge and ends before the door
## itself would be hidden.
func _entrances(k, r: Rect2, scene: Dictionary, how: Dictionary, gaps: Array) -> void:
	for d in scene.get("doors", []):
		var a := _v(d.from)
		var b := _v(d.to)
		var m := (a + b) * 0.5
		var out := _side_of(m, r)
		if out == Vector2.ZERO:
			continue
		gaps.append(m)
		if d.get("kind", "") == "gate":
			gaps.append_array([a, b])
			continue
		_hood(k, m, out, a.distance_to(b) + 0.2, how)
		var s: Vector2 = m + out * (THICK * 0.5 + 0.24)
		var turn := Basis(Vector3.UP, atan2(out.x, out.y))
		k.box(K.PLAIN, Vector3(s.x, 0.03, s.y), Vector3(a.distance_to(b) + 0.5, 0.08, 0.5), Color("#83817a"), turn)


func _hood(k, m: Vector2, out: Vector2, wide: float, how: Dictionary) -> void:
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var at := Vector3(m.x, 0, m.y)
	var along := turn * Vector3(1, 0, 0)
	k.sheet(K.SNOWY_SHEET, at + turn * Vector3(0, 2.88, THICK * 0.5 + 0.4), along, turn * Vector3(0, 0, -1), 0.4, 0.2, wide * 0.5, Color("#5d625c"), {"thick": 0.1, "step": 0.4})
	k.box(K.PLAIN, at + turn * Vector3(0, 2.83, THICK * 0.5 + 0.39), Vector3(wide, 0.09, 0.04), how.trim.darkened(0.25), turn)
	for s in [-1, 1]:
		k.pole(K.PLAIN, at + turn * Vector3(s * wide * 0.44, 2.5, THICK * 0.5), at + turn * Vector3(s * wide * 0.44, 2.82, THICK * 0.5 + 0.36), 0.03, 0.03, Color("#4b463d"), 4)


## Which way it is out of the house from a place in its walls. Nothing for one inside.
func _side_of(m: Vector2, r: Rect2) -> Vector2:
	if not r.grow(0.1).has_point(m):
		return Vector2.ZERO
	for q in [[m.x - r.position.x, Vector2(-1, 0)], [r.end.x - m.x, Vector2(1, 0)], [m.y - r.position.y, Vector2(0, -1)], [r.end.y - m.y, Vector2(0, 1)]]:
		if absf(q[0]) < 0.1:
			return q[1]
	return Vector2.ZERO


## Somebody heats here.
func _smoke(from: Vector3, id: String) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 5.0)
	m.mesh = q
	var paint: ShaderMaterial = lib.of("body_yard/shaders").paint("smoke")
	paint.set_shader_parameter("own", fposmod(from.x * 0.37 + from.z * 0.11, 1.0))
	m.material_override = paint
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = from + Vector3(0.9, 2.3, 0)
	m.visible = false
	add_child(m)
	smoke.append([m, id])


func _ground_floor(k, b: Dictionary, r: Rect2, scene: Dictionary, pattern: int, c: Color) -> void:
	var grown := r.grow(0.1)
	for w in scene.walls:
		var a := _v(w.from)
		var e := _v(w.to)
		if not (w.kind in ["house", "inner"] and grown.has_point(a) and grown.has_point(e)) or w.height > 5.0:
			continue
		if w.kind == "inner":
			k.wall(K.PAPER, a, e, 0, w.height, 0.16, Color("#8a8468"))
		else:
			k.wall(pattern, a, e, 0, w.height, THICK, c, THICK * 0.5 if _is_corner(a, r) or _is_corner(e, r) else 0.0)
			# papered on the inside
			var into := (r.get_center() - (a + e) * 0.5)
			into = Vector2(signf(into.x), 0) if absf(a.x - e.x) < 0.01 else Vector2(0, signf(into.y))
			var off := into * (THICK * 0.5 + 0.02)
			k.wall(K.PAPER if b.get("look", "") != "shed" else K.BOARDS, a + off, e + off, 0.1, w.height, 0.03, Color("#8f8a70") if b.get("look", "") != "shed" else Color("#5e5345"))
	for w in scene.get("windows", []):
		if w.get("building", "") == b.id and int(w.get("floor", 0)) == 0 and not w.get("shut", false):
			k.wall(pattern, _v(w.from), _v(w.to), 0, 0.55 if _v(w.from).distance_to(_v(w.to)) > 3.0 else SILL, THICK, c)
			k.wall(pattern, _v(w.from), _v(w.to), LINTEL + 0.15, 2.8, THICK, c)
	for d in scene.get("doors", []):
		if grown.has_point(_v(d.from)) and grown.has_point(_v(d.to)):
			k.wall(pattern, _v(d.from), _v(d.to), 2.12 if d.kind != "gate" else 2.6, 2.8, THICK, c)
	if pattern != K.BOARDS and not _stuff.things.has_room(b.id) and _stuff.things.age_near(b.get("style", "").rsplit("_", true, 1)[0], "lived") == "":
		for i in 3:		# worn rugs, so that rooms aren't all the same
			var rooms: Array = b.get("rooms", [])
			if i < rooms.size():
				var q: Array = rooms[i].rect
				k.box(K.CLOTH, Vector3(q[0] + q[2] * 0.5, 0.1, q[1] + q[3] * 0.5), Vector3(minf(q[2] * 0.5, 3.2), 0.02, minf(q[3] * 0.4, 2.6)), [Color("#5c3f38"), Color("#4b5348"), Color("#5d5340")][i])


func _is_corner(p: Vector2, r: Rect2) -> bool:
	return (absf(p.x - r.position.x) < 0.05 or absf(p.x - r.end.x) < 0.05) and (absf(p.y - r.position.y) < 0.05 or absf(p.y - r.end.y) < 0.05)


func _window(k, w: Dictionary, r: Rect2, how: Dictionary, enter: bool) -> void:
	var a := _v(w.from)
	var b := _v(w.to)
	var m := (a + b) * 0.5
	var wide := a.distance_to(b)
	var upright := absf(a.x - b.x) < 0.01
	var out := Vector2(-1.0 if m.x < r.get_center().x else 1.0, 0) if upright else Vector2(0, -1.0 if m.y < r.get_center().y else 1.0)
	var up: bool = int(w.get("floor", 0)) == 1
	var through: bool = not w.get("shut", false)
	var low := (SILL if not up else 4.0)
	if through and wide > 3.0:
		low = 0.55
	var tall := (LINTEL + 0.15 - low) if through else 1.35
	_frame(k, m, out, wide, low, tall, how, w.get("lamp", false), through)
	if w.get("lamp", false) and not night:
		how.lamps.append(Vector3(m.x + out.x * 0.9, low + 0.7, m.y + out.y * 0.9))


## `most_snow`: how high it lies on the sill. `plain`: no boards and no curtains.
func _frame(k, m: Vector2, out: Vector2, wide: float, low: float, tall: float, how: Dictionary, lamp: bool, through: bool, most_snow := 0.1, plain := false) -> void:
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var at := Vector3(m.x, low + tall * 0.5, m.y)
	var o := THICK * 0.5
	var trim: Color = how.trim
	var n := absi(hash("window %.1f %.1f" % [m.x, m.y])) >> 3
	if not through:
		k.box(K.GLOW if lamp else K.GLASS, at + turn * Vector3(0, 0, o + 0.01), Vector3(wide, tall, 0.04), Color("#e9a955") if lamp else Color("#1f282c"), turn)
		if (n % 7) == 0 and not lamp and not plain:		# somebody nailed boards over it
			for i in 3:
				k.box(K.BOARDS, at + turn * Vector3(0, (i - 1) * tall * 0.31, o + 0.12), Vector3(wide * 1.2, 0.2, 0.04), Color("#7d6a50"), turn * Basis(Vector3.BACK, 0.09 * (((n >> (3 + i)) % 3) - 1)))
		elif (n % 3) == 0 and not lamp and not plain:		# curtains drawn
			k.box(K.CLOTH, at + turn * Vector3(-wide * 0.27, 0, o + 0.032), Vector3(wide * 0.42, tall * 0.96, 0.02), Color("#7b776a"), turn)
		elif (n % 3) == 1 and not lamp and not plain:
			for s in [-1, 1]:
				k.box(K.CLOTH, at + turn * Vector3(s * wide * 0.37, 0, o + 0.032), Vector3(wide * 0.24, tall * 0.96, 0.02), Color("#68655e"), turn)
	# the casing stands out from the wall, the panes lie behind it
	var deep := THICK * 0.7 + 0.12
	for s in [-1, 1]:
		k.box(K.PLAIN, at + turn * Vector3(s * (wide * 0.5 + 0.05), 0, o * 0.6 + 0.02), Vector3(0.15, tall + 0.1, deep), trim, turn)
		if how.wood and not through and wide < 1.5:		# shutters, open
			k.box(K.BOARDS, at + turn * Vector3(s * (wide * 0.5 + 0.37), 0, o + 0.04), Vector3(0.46, tall, 0.05), how.colour.lerp(Color("#3f5d63"), 0.6), turn)
	k.box(K.PLAIN, at + turn * Vector3(0, tall * 0.5 + 0.05, o * 0.6 + 0.03), Vector3(wide + 0.32, 0.17, deep + 0.03), trim, turn)
	k.box(K.PLAIN, at + turn * Vector3(0, -tall * 0.5 - 0.03, o + 0.02), Vector3(wide + 0.34, 0.08, 0.3), trim.darkened(0.12), turn)
	if most_snow > 0.0 and not through:
		var side := turn * Vector3(wide * 0.5 + 0.12, 0, 0)
		var on := at + turn * Vector3(0, 0, o + 0.09)
		k.cap(Vector2(on.x - side.x, on.z - side.z), Vector2(on.x + side.x, on.z + side.z), low + 0.005, 0.17, most_snow, 0.6)
	if not through or wide < 3.0:
		k.box(K.PLAIN, at + turn * Vector3(0, 0, o + 0.045), Vector3(0.06, tall, 0.05), trim, turn)
		k.box(K.PLAIN, at + turn * Vector3(0, tall * 0.18, o + 0.045), Vector3(wide, 0.06, 0.05), trim, turn)


## The data only has windows where they matter, toward the street. The other sides get blind ones, and a house nobody can
## enter a painted door. Where a light of the data belongs to a window, that one shines. Gives where doors are.
func _blind_sides(k, b: Dictionary, r: Rect2, scene: Dictionary, how: Dictionary, high: float) -> Array:
	var gaps := []
	if how.look == "shed":
		return gaps
	var enter: bool = b.get("enter", false)
	var real := []			# [place, floor, way out]
	for w in scene.get("windows", []):
		if w.get("building", "") == b.id:
			var m := (_v(w.from) + _v(w.to)) * 0.5
			real.append([m, int(w.get("floor", 0)), _side_of(m, r)])
	var door := Vector2.INF
	if not enter:
		var out := _front_of(b, r)
		door = r.get_center() + out * r.size * 0.5
		for w in real:
			if w[1] == 0 and w[0].distance_to(door) < 1.3:
				door += Vector2(absf(out.y), absf(out.x)) * 1.7
				break
		if _is_free(b, door + out * 0.6):
			_painted_door(k, door, out, b, how)
			gaps.append(door)
	var lit := []			# windows that shine: [place, floor, way out, id of the light]
	for l in scene.get("lights", []):
		var p := _v(l.at)
		if l.kind == "window" and r.grow(1.3).has_point(p) and not r.has_point(p):
			var on := p.clamp(r.position + Vector2.ONE * 1.2, r.end - Vector2.ONE * 1.2)
			var out := Vector2(signf(p.x - on.x), 0) if (p.x < r.position.x or p.x > r.end.x) else Vector2(0, signf(p.y - on.y))
			on = Vector2(r.position.x if out.x < 0 else r.end.x, on.y) if out.x != 0.0 else Vector2(on.x, r.position.y if out.y < 0 else r.end.y)
			var up := int(float(l.get("high", 1.8)) > 3.0)
			if real.all(func(w): return w[1] != up or w[0].distance_to(on) > 1.0):
				lit.append([on, up, out, l.id])
	for l in lit:
		var pane = K.new()
		_frame(pane, l[0], l[2], 1.15, SILL + l[1] * 3.1, 1.35, how, true, false)
		how.panes.append([l[3], pane, Vector3(l[2].x, 0.0, l[2].y) * 0.025])		# before the dark one that is there when it goes out
		_frame(k, l[0], l[2], 1.15, SILL + l[1] * 3.1, 1.35, how, false, false, 0.1, true)
	var every := 2.5 if how.camp else 3.4
	var floors := [1] if enter else ([0] if high < 4.0 else [0, 1])
	for q in [[Vector2(r.position.x, r.end.y), r.end, Vector2(0, 1)], [r.position, Vector2(r.end.x, r.position.y), Vector2(0, -1)], [r.position, Vector2(r.position.x, r.end.y), Vector2(-1, 0)], [Vector2(r.end.x, r.position.y), r.end, Vector2(1, 0)]]:
		var l: float = q[0].distance_to(q[1])
		for f in floors:
			var low: float = SILL + f * 3.1
			if low + 1.7 > high or (q[2] != Vector2(0, 1) and real.any(func(w): return w[1] == f and w[2] == q[2])):
				continue
			var x := 1.6
			while x < l - 1.4:
				var p: Vector2 = q[0].lerp(q[1], x / l)
				x += every
				if f == 0 and p.distance_to(door) < 1.4 or not _is_free(b, p + q[2] * 0.5) or lit.any(func(w): return w[1] == f and w[0].distance_to(p) < 1.6):
					continue
				_frame(k, p, q[2], 1.1, low, 1.35 if not how.camp else 0.95, how, false, false)
	return gaps


## Where a house has its front. `front` in the data: quarter turns from the east. Without it, toward the scene's middle.
func _front_of(b: Dictionary, r: Rect2) -> Vector2:
	if b.has("front"):
		return [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)][int(b.front) % 4]
	return Vector2(-1, 0) if r.get_center().x > 0.0 else Vector2(1, 0)


func _painted_door(k, m: Vector2, out: Vector2, b: Dictionary, how: Dictionary) -> void:
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var at := Vector3(m.x, 0, m.y)
	var o := THICK * 0.5
	k.box(K.BOARDS, at + turn * Vector3(0, 1.15, o + 0.03), Vector3(1.05, 2.1, 0.08), [Color("#5a4636"), Color("#46544a"), Color("#4a4f5a")][absi(hash(b.id)) % 3], turn)
	for s in [-1, 1]:
		k.box(K.PLAIN, at + turn * Vector3(s * 0.59, 1.15, o + 0.04), Vector3(0.13, 2.2, 0.14), how.trim, turn)
	k.box(K.PLAIN, at + turn * Vector3(0, 2.28, o + 0.04), Vector3(1.32, 0.14, 0.16), how.trim, turn)
	k.box(K.PLAIN, at + turn * Vector3(0, 0.08, 0.5), Vector3(1.6, 0.16, 0.7), Color("#83817a"), turn)
	_hood(k, m, out, 1.5, how)


# ------------------------------------------------------------------ walls, doors, things

func _walls(scene: Dictionary) -> void:
	var k = _wall_shape if _wall_shape != null else _shape_of_walls(scene)
	_wall_shape = null
	if not k.is_empty():
		k.build(self, {"reach": 0.42, "one_sided": 1.0, "snow": 1.0})


func _shape_of_walls(scene: Dictionary):
	var k = K.new()
	for w in scene.get("walls", []):
		var a := _v(w.from)
		var b := _v(w.to)
		var l := a.distance_to(b)
		if w.kind == "yard":
			var c := Color("#86786a") if hash(str(w.from)) % 2 == 0 else Color("#8b8779")
			k.wall(K.PLASTER, a, b, 0, w.height, 0.26, c, 0.13)
			k.wall(K.PLAIN, a, b, w.height, w.height + 0.09, 0.42, Color("#5f5d57"), 0.2)
			k.cap(a, b, w.height + 0.07, 0.42, 0.13)
			var n := int(l / 4.0)
			for i in range(1, n):
				var p := a.lerp(b, float(i) / n)
				k.box(K.PLASTER, Vector3(p.x, w.height * 0.5, p.y), Vector3(0.46, w.height + 0.02, 0.46), c.darkened(0.08))
		elif w.kind == "fence":
			var n := maxi(int(l / 0.16), 1)
			var along := (b - a) / l
			for i in n:
				if _dice.randf() < 0.06:
					continue
				var p := a.lerp(b, (i + 0.5) / n)
				k.box(K.CLOTH, Vector3(p.x, w.height * 0.48, p.y), Vector3(0.11, w.height * _dice.randf_range(0.88, 1.0), 0.03), Color("#695c4a").darkened(_dice.randf() * 0.25), Basis(Vector3.UP, -along.angle()))
			for y in [0.4, w.height - 0.35]:
				k.wall(K.PLAIN, a, b, y, y + 0.08, 0.06, Color("#51473a"))
	return k


func _door(d: Dictionary) -> void:
	var a := _v(d.from)
	var b := _v(d.to)
	var wide := a.distance_to(b)
	var node := Node3D.new()
	node.position = Vector3(a.x, 0.0, a.y)
	node.rotation.y = -(b - a).angle()
	add_child(node)
	if not d.get("hides", true):
		_wire_door(d, node, a, b)
		return
	var gate: bool = d.get("kind", "door") == "gate"
	var leaves := []
	for i in (2 if gate else 1):
		var hinge := Node3D.new()
		hinge.position.x = wide * i
		hinge.rotation.y = PI * i
		node.add_child(hinge)
		var w := wide / (2.0 if gate else 1.0)
		var h := 2.5 if gate else 2.08
		var k = K.new()
		var c: Color = [Color("#5d6a5c"), Color("#6b4c38"), Color("#4e5b68")][absi(hash(d.id)) % 3] if not gate else Color("#64584a")
		k.box(K.BOARDS, Vector3(w * 0.5, h * 0.5 + 0.04, 0), Vector3(w - 0.04, h, 0.07), c)
		k.box(K.PLAIN, Vector3(w * 0.5, h * 0.8, 0), Vector3(w - 0.08, 0.1, 0.11), c.darkened(0.3))
		k.box(K.PLAIN, Vector3(w * 0.5, h * 0.2, 0), Vector3(w - 0.08, 0.1, 0.11), c.darkened(0.3))
		k.box(K.PLAIN, Vector3(w - 0.13, 1.02, 0), Vector3(0.12, 0.05, 0.2), Color("#a09a86"))
		if d.id == "no_7_front_door":		# "4 OUT, 1 IN": only that something is written there, the words are read from near
			for q in 5:
				k.box(K.PLAIN, Vector3(w * (0.25 + 0.11 * q), 1.55, 0.05), Vector3(0.05, 0.2, 0.02), Color("#cfccc0"))
		k.build(hinge, {"reach": 0.6})
		leaves.append(hinge)
	if d.get("kind", "") == "wedged":
		var c = K.new()
		_stuff.make(c, {"kind": "chair", "size": [0.45, 0.45]}, _dice)
		var chair = _stuff.things.standing({"kind": "chair", "size": [0.45, 0.45]}, Vector2(0, 1))
		if chair == null:
			chair = c.build(node, {"reach": 0.8})
		else:
			node.add_child(chair)
			K.put(chair, "reach", 0.8)
		chair.position = Vector3(wide * 0.5, 0.05, -0.4)
		chair.rotation.x = -0.25
	doors[d.id] = {"leaves": leaves, "open": d.get("open", false), "now": 1.0 if d.get("open", false) else 0.0, "at": (a + b) * 0.5, "gate": gate, "a": a, "b": b}
	_swing(doors[d.id])


## Wire in a frame: a gate of it swings, and wire across a gap lies flat once it is broken.
func _wire_door(d: Dictionary, node: Node3D, a: Vector2, b: Vector2) -> void:
	var wide := a.distance_to(b)
	var gate: bool = d.get("kind", "") == "gate"
	var leaves := []
	for i in (2 if gate else 1):
		var hinge := Node3D.new()
		hinge.position.x = wide * i
		hinge.rotation.y = PI * i
		node.add_child(hinge)
		var k = K.new()
		var w := wide / (2.0 if gate else 1.0)
		var m = _stuff.things.wing(w - 0.06) if gate else _stuff.things.standing({"kind": "wire", "size": [w - 0.1, 0.6], "height": 1.15}, Vector2(0, 1))
		k.mute = m != null
		_stuff.camp.wire(k, w - 0.1, 1.15, _dice)
		if m != null:
			hinge.add_child(m)
			K.put(m, "reach", 0.6)
			leaves.append(hinge)
			if not gate:
				m.position.x = w * 0.5
			continue
		m = k.build(hinge, {"reach": 0.6})
		m.position.x = w * 0.5
		leaves.append(hinge)
	doors[d.id] = {"leaves": leaves, "open": d.get("open", false), "now": 1.0 if d.get("open", false) else 0.0, "at": (a + b) * 0.5, "gate": gate, "flat": not gate, "thin": true, "a": a, "b": b}
	_swing(doors[d.id])


func _swing(d: Dictionary) -> void:
	if d.get("flat", false):
		d.leaves[0].scale.y = lerpf(1.0, 0.12, d.now)
		return
	var most := 1.75 if not d.gate else 1.6
	for i in d.leaves.size():
		var t: float = d.now
		var turned: float = -most * smoothstep(0.0, 1.0, t) * (-1.0 if i == 1 else 1.0)
		d.leaves[i].rotation.y = PI * i + turned


func door(id: String, open: bool, at_once := false) -> void:
	if doors.has(id):
		doors[id].open = open
		if at_once:
			doors[id].now = 1.0 if open else 0.0
			_swing(doors[id])


## The boxes of a post: those that are left lie where the scene has them (`counted` at the prop), the others at the sides.
func post(now: Dictionary) -> void:
	if _pile.is_empty() or now == _post_now:
		return
	_post_now = now.duplicate(true)
	for old in _boxes:
		old.queue_free()
	_boxes = []
	var at := []
	for i in int(now.get("boxes", 0)):
		at.append([_pile.at[0] - 0.75 + 0.75 * (i % 3) + (0.35 if i > 2 else 0.0), 0.35 * (i / 3), _pile.at[1]])
	for side in now.get("sides", {}):
		if now.sides[side] >= 0 and _scene_sides.has(side):
			at.append([_scene_sides[side][0], 0.0, _scene_sides[side][1]])
	for a in at:
		var k = K.new()
		k.box(K.BOARDS, Vector3(0, 0.17, 0), Vector3(0.68, 0.34, 0.46), Color("#8a6a3e"))
		k.box(K.PLAIN, Vector3(0, 0.17, 0), Vector3(0.7, 0.07, 0.48), Color("#4d4a38"))
		var m = k.build(self, {"reach": 0.5, "snow": 0.2, "snow_from": 0.25})
		m.position = Vector3(a[0], a[1], a[2])
		m.rotation.y = 0.12 * sin(a[0] * 7.0 + a[1] * 5.0)
		_boxes.append(m)


## The boot of a car that stands is open (`at` the place where one searches it), or none is (INF).
func boot(at: Vector2) -> void:
	if at == _open_at:
		return
	_open_at = at
	var near := ""
	var far := 4.5
	for id in _boots:
		if at != Vector2.INF and at.distance_to(_v(_boots[id].p.at)) < far:
			far = at.distance_to(_v(_boots[id].p.at))
			near = id
	for id in _boots:
		var b: Dictionary = _boots[id]
		if id == near and b.open == null:
			var dice := RandomNumberGenerator.new()		# as when it was built, or it would look like another car
			dice.state = b.dice
			var again = _stuff.vehicle(b.p.merged({"boot": true}, true), dice, b.out)
			b.open = again.mesh if again != null else b.shut
			if again != null:
				again.free()
		if is_instance_valid(b.node):
			b.node.mesh = b.open if id == near else b.shut


## What lies beside a road in hundreds, one node for each shape in a square: Defilade has room for 4,096 things with values of
## their own, everything of the game's included. Nobody bumps into it, chooses it or finds it in `props`.
func _wayside(all: Array) -> void:
	var of := {}				# mesh -> places
	for p in all:
		var whole: Array = _stuff.things.how(p).size
		var plain: Dictionary = {"id": p.id, "kind": p.kind, "size": [whole[0], whole[1]], "height": whole[2]}
		var one: MeshInstance3D = _stuff.things.standing(plain, Vector2(0, -1))
		if one == null:
			continue
		var s := Vector3.ONE * float(p.height) / float(whole[2])
		if p.kind == "snow_ridge":
			s.x = float(p.size[0]) / float(whole[0])
			s.z = float(p.size[1]) / float(whole[1])
		if not of.has(one.mesh):
			of[one.mesh] = []
		of[one.mesh].append(Transform3D(Basis(Vector3.UP, -float(p.get("turn", 0.0))) * Basis.from_scale(s), Vector3(p.at[0], 0, p.at[1])))
		one.free()
	for mesh in of:
		var n := MultiMeshInstance3D.new()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.mesh = mesh
		n.multimesh.instance_count = of[mesh].size()
		for i in of[mesh].size():
			n.multimesh.set_instance_transform(i, of[mesh][i])
		add_child(n)
		K.put(n, "reach", 0.5)
		K.put(n, "snow", 0.0)


func _prop(p: Dictionary, good: bool) -> void:
	if p.get("counted", false):
		_pile = p
		return
	var up := 0.0
	for b in houses.values():
		if b.enter and b.rect.has_point(_v(p.at)):
			up = 0.09
	var size: Array = p.get("size", [1, 1])
	var flat: bool = p.get("height", 1.0) < 0.1
	var how := {}
	var before := _dice.state
	var m = _stuff.vehicle(p, _dice, up == 0.0)
	if m != null:
		_boots[p.id] = {"p": p, "dice": before, "node": m, "shut": m.mesh, "open": null, "out": up == 0.0}
		add_child(m)
		K.put(m, "reach", 0.5)
		K.put(m, "snow", _stuff.vehicles.BURNT if p.get("state", "") == "burnt" else _stuff.vehicles.SNOWED)
		if p.kind == "ladder_cart":
			_ladder_on(m, size)
	else:
		m = _stuff.thing(p, _dice, _front(p), _lamp_at(p), how)
		if m != null:
			add_child(m)
			K.put(m, "reach", 0.5)
			K.put(m, "snow", 0.0 if how.get("stove", false) or p.get("light", false) or p.kind in BARE else _stuff.things.SNOWED)
	if m == null:
		var k = K.new()
		how = _stuff.make(k, p, _dice)
		if k.is_empty():
			return
		m = k.build(self, {"reach": 0.5 if not flat else 0.2, "snow": 0.0 if how.get("stove", false) or p.get("light", false) else 0.9, "snow_from": 0.25})
	if up > 0.0:
		K.put(m, "snow", 0.0)
	m.position = Vector3(p.at[0], up, p.at[1])
	m.rotation.y = -float(p.get("turn", 0.0))
	props[p.id] = m
	if p.get("blocks", "") == "both":
		# it hides itself: seen from one side, all of it counts as seen
		var h := Vector2(size[0], size[1]) * 0.5
		var round_it := []
		for c in [Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0)]:
			round_it.append(_v(p.at) + (c * (h + Vector2(0.06, 0.06))).rotated(float(p.get("turn", 0.0))))
		big.append({"node": m, "at": _v(p.at), "points": round_it, "most": h.length() * 2.0 + 0.3, "reach": 0.3})
	if (how.get("stove", false) or p.get("light", false)) and not night:
		var l := OmniLight3D.new()
		l.position = m.position + Vector3(0, 0.9, 0) + (m.basis * Vector3(0, 0, float(size[1]) * 0.5 + 0.35))
		l.light_color = Color("#ff9d4d")
		l.omni_range = 7.5
		l.light_energy = 2.4
		l.shadow_enabled = good
		add_child(l)
		fires.append([l, 2.4, _dice.randf() * 10.0])
		for b in _houses:
			if Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).has_point(_v(p.at)):
				lamps[b.id] = lamps.get(b.id, []) + [l]


## Where the front of a thing looks: away from the nearest wall, or else to the south, where the camera is.
func _front(p: Dictionary) -> Vector2:
	if p.has("front"):
		return _v(p.front)
	var size: Array = p.get("size", [1, 1])
	var ways := [Vector2(0, 1), Vector2(0, -1)] if size[0] >= size[1] else [Vector2(1, 0), Vector2(-1, 0)]
	if absf(float(p.get("turn", 0.0))) > 0.3:
		return ways[0]
	var far := []
	for w in ways:
		var least := 6.0
		var from: Vector2 = _v(p.at) + w * (float(size[1]) if size[0] >= size[1] else float(size[0])) * 0.4
		for b in _houses:
			var r := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
			var way := _through(r, from, w)
			if way.x <= way.y and way.y > 0.0:
				least = minf(least, way.x if way.x > 0.0 else way.y)
		far.append(least)
	return ways[1] if far[1] > far[0] + 0.4 else ways[0]


## A ladder lies over the edge of its cart and sticks out behind.
func _ladder_on(cart: MeshInstance3D, size: Array) -> void:
	var along: bool = size[0] > size[1]
	var l = _stuff.thing({"kind": "ladder", "size": [3.3, 0.48] if along else [0.48, 3.3], "height": 0.09}, RandomNumberGenerator.new(), Vector2(0, 1), Vector3.INF, {})
	if l == null:
		return
	cart.add_child(l)
	K.put(l, "reach", 0.5)
	K.put(l, "snow", _stuff.things.SNOWED)
	# on its own scale, not on the cart's
	l.transform = cart.transform.affine_inverse() * Transform3D(Basis(Vector3.BACK if along else Vector3.RIGHT, 0.09) * Basis(Vector3.UP, 0.05), Vector3(0.25 if along else 0.1, 0.9, 0.1 if along else 0.25))


## Where the light hangs that belongs to a thing, seen from it. INF: there is none.
func _lamp_at(p: Dictionary) -> Vector3:
	for l in _lights:
		var off := (_v(l.at) - _v(p.at)).rotated(-float(p.get("turn", 0.0)))
		if l.kind != "window" and off.length() < 1.6:
			return Vector3(off.x, float(l.get("high", 1.0)), off.y)
	return Vector3.INF


## Whose lamps have gone out, as the view says it (`me.lamps_out`).
func put_out(houses: Array) -> void:
	for id in lamps:
		for l in lamps[id]:
			l.visible = not id in houses


## Bare trees behind the houses and in the gardens: only where nothing is planned, and only to look at.
func _grow(i: int) -> void:
	var k = K.new()
	_stuff._tree(k, _dice, 6.0 + i)
	var ours = _stuff.things.tree(i, 6.0 + i)
	_kinds.append(ours if ours != null else k.mesh())


func _trees(scene: Dictionary) -> void:
	var s: Array = scene.size
	var taken: Array[Rect2] = []
	for b in scene.get("buildings", []):
		taken.append(Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).grow(1.6))
	for g in scene.get("ground", []):
		if g.kind != "grass":
			taken.append(Rect2(g.rect[0], g.rect[1], g.rect[2], g.rect[3]).grow(0.8))
	for i in 90:
		var at := Vector2(_dice.randf_range(s[0] - 8.0, s[2] + 8.0), _dice.randf_range(s[1] - 8.0, s[3] + 8.0))
		var free := true
		for t in taken:
			if t.has_point(at):
				free = false
		if free:
			var m := MeshInstance3D.new()
			m.mesh = _kinds[i % 4]
			m.position = Vector3(at.x, 0, at.y)
			m.rotation.y = _dice.randf() * TAU
			m.scale = Vector3.ONE * _dice.randf_range(0.8, 1.2)
			K.put(m, "tint", Color.WHITE)
			K.put(m, "reach", 1.0)
			K.put(m, "snow", 0.8 if m.mesh.get_surface_count() != 1 else 0.0)
			add_child(m)
			taken.append(Rect2(at - Vector2(2, 2), Vector2(4, 4)))


# ------------------------------------------------------------------ while it runs

static func ahead(at: Vector2, facing: float) -> Array:
	return range(1, 6).map(func(n): return at + Vector2.from_angle(facing) * n * 4.0)


## Which houses have to be opened, so that nobody one follows is hidden: those they are in, and those that stand between
## them and the camera: `to_camera` is the way there on the ground, south as long as nobody turns it.
## `ahead`: places on the way that one's own person looks along, the nearest first (`ahead`): what stands between those and the
## camera opens, too, as far as no house stands in that way itself.
func open_for(people: Array, slope: float, to_camera := Vector2(0, 1), ahead_ := []) -> void:
	var all := people.duplicate()
	for h in houses.values():		# the whole room one stands in has to be free, not only the person
		if h.enter and not people.is_empty() and h.rect.has_point(people[0]):
			var way: Vector2 = _through(h.rect, people[0], to_camera)
			all.append(people[0] + to_camera * maxf(way.y - 0.3, 0.0))
	for p in ahead_:
		if houses.values().any(func(h): return h.rect.has_point(p)):
			break
		all.append(p)
	if quick and all.size() > 8:
		_open_for_many(all, slope, to_camera)
		return
	for id in houses:
		var h: Dictionary = houses[id]
		var want := 0.0
		for p in all:
			if h.rect.grow((h.high + 0.6) / slope + 1.0).has_point(p) and _hides(h, p, slope, to_camera):
				want = 1.0
				break
		h.want = want


static var quick := true		# false: the old way, for whoever compares
const SQUARE := 8.0


## The same for a crowd: each house asks only those who stand near it.
func _open_for_many(all: Array, slope: float, to_camera: Vector2) -> void:
	var near := {}
	var least := Vector2(INF, INF)
	var most := -least
	for p: Vector2 in all:
		least = least.min(p)
		most = most.max(p)
		var c := Vector2i((p / SQUARE).floor())
		var some = near.get(c)
		if some == null:
			near[c] = [p]
		else:
			some.append(p)
	for h: Dictionary in houses.values():
		var r: Rect2 = h.rect.grow((h.high + 0.6) / slope + 1.0)
		h.want = 0.0
		if r.end.x < least.x or r.end.y < least.y or r.position.x > most.x or r.position.y > most.y:
			continue
		var from := Vector2i((r.position.max(least) / SQUARE).floor())
		var to := Vector2i((r.end.min(most) / SQUARE).floor())
		for x in range(from.x, to.x + 1):
			for z in range(from.y, to.y + 1):
				var some = near.get(Vector2i(x, z))
				if some == null:
					continue
				for p: Vector2 in some:
					if r.has_point(p) and _hides(h, p, slope, to_camera):
						h.want = 1.0
						break
				if h.want > 0.0:
					break
			if h.want > 0.0:
				break


func _hides(h: Dictionary, p: Vector2, slope: float, to_camera: Vector2) -> bool:
	if h.rect.has_point(p):
		return h.enter
	for beside in [0.0, -0.8, 0.8]:		# people are wide, and one wants to see a little around them
		var way := _through(h.rect, p + to_camera.orthogonal() * beside, to_camera)
		if way.y > way.x and way.x > -0.2 and 0.9 + way.x * slope < h.high + 0.6:
			return true
	return false


## Where a line from `p` goes into a box and out of it, in metres. The second is less than the first: it misses.
func _through(r: Rect2, p: Vector2, way: Vector2) -> Vector2:
	var into := -INF
	var out := INF
	for k in 2:
		if absf(way[k]) < 0.0001:
			if p[k] < r.position[k] or p[k] > r.end[k]:
				return Vector2(1, 0)
			continue
		var a := (r.position[k] - p[k]) / way[k]
		var b := (r.end[k] - p[k]) / way[k]
		into = maxf(into, minf(a, b))
		out = minf(out, maxf(a, b))
	return Vector2(into, out)


func frame(dt: float, time: float, sight) -> void:
	for h in houses.values():
		var want: float = h.get("want", 0.0)
		if h.open != want:
			h.open = move_toward(h.open, want, dt * 3.0)
			var cut := 1000.0
			if h.open > 0.0:
				cut = lerpf(h.top, LOW_CUT, 1.0 - pow(1.0 - h.open, 2.0))
			for q in smoke:
				if houses[q[1]] == h:
					q[0].visible = h.known > 0.0 and h.open < 0.5
			for p in h.parts:
				K.put(p, "cut", cut)
				p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if h.open < 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if sight != null and h.known < 1.0:
			if h.known > 0.0 or _was_seen(h.rect, sight):
				h.known = minf(h.known + dt * 2.0, 1.0)
				K.put(h.roof, "known_all", h.known)
				for q in smoke:
					if houses[q[1]] == h:
						q[0].visible = true
	if sight != null:
		for b in big:
			var to := 0.3
			if sight.may_reach(Rect2(b.at, Vector2.ZERO).grow(6.0)):
				for p in b.points:
					if sight.has(p, 0.12):
						to = b.most
						break
			if b.reach != to:
				b.reach = move_toward(b.reach, to, dt * 14.0)
				K.put(b.node, "reach", b.reach)
	for d in doors.values():
		var to := 1.0 if d.open else 0.0
		if d.now != to:
			d.now = move_toward(d.now, to, dt * 3.2)
			_swing(d)
	for f in fires:
		f[0].light_energy = f[1] * (0.82 + 0.18 * sin(time * 7.0 + f[2]) * sin(time * 3.1 + f[2] * 2.0))


func _was_seen(r: Rect2, sight) -> bool:
	if sight.may_reach(r):
		for t in [0.08, 0.5, 0.92]:
			for p in [Vector2(r.position.x, lerpf(r.position.y, r.end.y, t)), Vector2(r.end.x, lerpf(r.position.y, r.end.y, t)),
					Vector2(lerpf(r.position.x, r.end.x, t), r.position.y), Vector2(lerpf(r.position.x, r.end.x, t), r.end.y)]:
				if sight.has(p, 0.4):
					return true
	return false


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
