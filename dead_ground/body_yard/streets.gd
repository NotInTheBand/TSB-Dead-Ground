extends RefCounted
## The picture of cities, whose houses come and go around a person. Each plan is built once in each of its looks (a mould, made by
## town.gd), and every house is a copy that shares its shapes. So a city costs the graphics card no more memory than a street.
##   setup(lib, town, sight, scene)    frame(at) in every picture    door(id, open)
## What is inside of a house (things, floor, inner doors) is only there while somebody could see it. The engine has room for 4,096
## things with paints of their own (kit.gd, put) in the whole program, and most of that belongs to Defilade.
## It asks only data/land and where one's own person is, so a guest needs nothing from the host for it.

const NEAR := 95.0			# metres from the person to a block that has to be there. One looks about 60 m far on the screen
const AWAY := 35.0			# metres more, and it goes again
const AHEAD := 20.0			# metres beyond what the window shows. A car goes 15 m in a second, in which its blocks have to be built
const MOST := 170.0
const INSIDE := 32.0		# metres to a house whose things are there, and
const OUTSIDE := 48.0		# those at which they go again
const BUDGET := 2500		# microseconds in one picture. Whatever is longer than that alone comes alone
const LOOKS := 3			# different looks of one plan

static var library
var _flame: QuadMesh
static var _values := {}	# shader -> the names of what each thing has for itself
var _moulds := {}			# plan, look, mirrored -> {"town", "walls", "roof", "doors", "props", "floor"}

var lib
var K
var town					# town.gd, which has all houses, doors and things that are there
var sight
var looks := Vector2.INF	# the middle of the picture, if that isn't where the person is
var reach := 0.0			# metres from there to the farthest corner of the window, with the camera as high as it goes. See view.gd
var all = null				# towns.gd: it has the same lists for everything in a land
var awake := {}				# block -> {"nodes", "houses", "doors", "props"}
var times := {}				# what -> [how often, longest in microseconds], for tests

var _plots
var _cities := []			# [land, by block]
var _todo := []				# [block, Callable]
var _open := {}				# door -> open or not, as last heard
var _known := {}			# houses that were seen
var _insides := {}			# house -> {"plot", "root", "rect", "block", "big", "nodes": null while nothing is there}
var _at := Vector2.INF
var _tells := {}			# block -> [task, what it gives, whether it was told]: for whoever goes by the picture, see `lead`


func setup(new_lib, new_town, new_sight, scene: Dictionary) -> void:
	lib = new_lib
	town = new_town
	sight = new_sight
	K = lib.of("body_yard/kit")
	_plots = lib.of("rules/plots")
	for c in scene.land.get("cities", []):
		var land: Dictionary = lib.json_kept("data/land/" + c.id)
		_cities.append([land, _plots.by_block(land, _plots.told(lib, land)), c.id])


func door(id: String, open: bool) -> void:
	_open[id] = open


## Every plan in every look that a city has. While the scene is loading, because one of them can take longer than a picture.
func all_moulds() -> void:
	var insides := {}
	var stuff = lib.of("body_yard/things").of(lib)
	for c in _cities:
		for p in c[0].plots:
			if not _moulds.has(_key(p)):
				var from := Time.get_ticks_usec()
				_mould(p)
				_note("mould", from)
			var in_it := "%s_%s" % [p.plan, stuff.age_near(p.plan, _plots.age(p))]
			if not insides.has(in_it):
				insides[in_it] = true
				stuff.room(in_it)
		# one of each kind of thing in the street, so that its model has been read before somebody drives past the first
		var seen := {}
		for p in c[0].props:
			var what := "%s %s %s" % [p.kind, p.get("state", ""), p.get("look", "")]
			if not seen.has(what):
				seen[what] = true
				var before: int = town.get_child_count()
				town._prop(p, false)
				town.props.erase(p.id)
				if p.get("blocks", "") == "both":
					town.big.pop_back()
				for i in range(town.get_child_count() - 1, before - 1, -1):
					town.get_child(i).free()


## Everything around `at` at once, for the first picture and for tools.
func all_at_once(at: Vector2) -> void:
	_look(at)
	while not _todo.is_empty():
		_next()
	_tell(true)


func frame(at: Vector2) -> void:
	_look(at)
	_tell()
	var from := Time.get_ticks_usec()
	while not _todo.is_empty() and Time.get_ticks_usec() - from < BUDGET:
		_next()


func _next() -> void:
	var job: Array = _todo.pop_front()
	var from := Time.get_ticks_usec()
	job[1].call()
	_note(job[2], from)


func _note(what: String, from: int) -> void:
	var t: Array = times.get(what, [0, 0, 0])
	var took := Time.get_ticks_usec() - from
	times[what] = [t[0] + 1, maxi(t[1], took), t[2] + took]


func _look(at: Vector2) -> void:
	_at = at
	var fresh := []
	var wide := clampf(reach + AHEAD, NEAR, MOST)
	for c in _cities:
		for id in c[1]:
			var r: Rect2 = c[1][id].rect
			var far := at.distance_to(at.clamp(r.position, r.end)) - NEAR
			if looks != Vector2.INF:
				far = minf(far, looks.distance_to(looks.clamp(r.position, r.end)) - wide)
			if far < 0.0 and not awake.has(id):
				fresh.append([far, id, c])
			elif far > AWAY and awake.has(id):
				_sleep(id)
	fresh.sort_custom(func(a, b): return a[0] < b[0])
	for f in fresh:
		_wake(f[1], f[2][0], f[2][1][f[1]])
		if all != null and all.came.is_valid():
			_learn(f[1], f[2])
	for h in _insides:
		var i: Dictionary = _insides[h]
		if i.nodes == null:
			if _is_wanted(h, i, INSIDE):
				i.nodes = []
				_todo.push_front([i.block, _furnish.bind(h), "inside"])
		elif not i.nodes.is_empty() and not _is_wanted(h, i, OUTSIDE):
			_empty(i)


func _is_wanted(h: String, i: Dictionary, far: float) -> bool:
	return town.houses[h].get("want", 0.0) > 0.0 or town.houses[h].open > 0.0 or _at.distance_to(_at.clamp(i.rect.position, i.rect.end)) < far


func _wake(id: String, land: Dictionary, block: Dictionary) -> void:
	var up: float = all.high.call(block.rect.get_center()) if all != null and all.high.is_valid() else 0.0
	awake[id] = {"up": up, "nodes": [], "houses": [], "doors": [], "props": []}
	var part := {"walls": block.fences.map(func(f): return _plots.fence(f)), "doors": [], "buildings": [], "props": block.props.duplicate(), "windows": []}
	_todo.append([id, _plan.bind(id, part, block), "plan"])
	_todo.append([id, _lay.bind(id, part, land, block), "worn"])
	for p in block.plots:
		_todo.append([id, _house.bind(id, p), "house"])
	for p in block.props:
		_todo.append([id, _things.bind(id, [p]), "things"])


func _sleep(id: String) -> void:
	var from := Time.get_ticks_usec()
	_todo = _todo.filter(func(j): return j[0] != id)
	var a: Dictionary = awake[id]
	_forget(id)
	if all != null:
		for list in [[all.houses, a.houses], [all.doors, a.doors], [all.props, a.props]]:
			for one in list[1]:
				list[0].erase(one)
	for h in a.houses:
		_insides.erase(h)
		if town.houses[h].known > 0.0:
			_known[h] = true
		town.houses.erase(h)
	for d in a.doors:
		town.doors.erase(d)
	for p in a.props:
		town.props.erase(p)
	var gone := {}
	for n in a.nodes:
		gone[n] = true
	town.big = town.big.filter(func(b): return not gone.has(b.node) and not gone.has(b.node.get_parent()))
	for n in a.nodes:
		n.queue_free()
	if a.has("seen"):
		sight.sleep(id)
	awake.erase(id)
	_note("sleep", from)


## Goes away with its block, and stands as high as the land is there.
func _own(id: String, n: Node3D) -> void:
	n.position.y += awake[id].up
	awake[id].nodes.append(n)


# ---------------------------------------------------------------- for a friend's own ground, which goes by the picture

func lead(ground) -> void:
	for c in _cities:
		for id in c[1]:
			if awake.has(id):
				ground.wake(id, ground.make_ready(lib.of("rules/places")._scene_of(lib, _entry(id, c))))
				_tells[id] = [-1, {}, true]


func _entry(id: String, c: Array) -> Dictionary:
	var r: Rect2 = c[1][id].rect
	return {"id": id, "city": c[2], "origin": [0, 0], "size": [r.position.x, r.position.y, r.end.x, r.end.y]}


## On another core, because the ways through a block take a while.
func _learn(id: String, c: Array) -> void:
	lib.json_kept("data/finds")		# read here once: other cores will ask at the same time
	lib.json_kept("data/things")
	lib.json_kept("data/weapons")
	var out := {}
	_tells[id] = [WorkerThreadPool.add_task(_work_out.bind(lib, lib.of("rules/places"), _entry(id, c), all.also, out)), out, false]


static func _work_out(from, places, e: Dictionary, also: Callable, out: Dictionary) -> void:
	out.scene = places._scene_of(from, e)
	out.also = also.call(out.scene) if also.is_valid() else null


func _tell(wait := false) -> void:
	for id in _tells:
		var t: Array = _tells[id]
		if t[2] or not wait and not WorkerThreadPool.is_task_completed(t[0]):
			continue
		WorkerThreadPool.wait_for_task_completion(t[0])
		t[2] = true
		all.came.call(id, t[1].scene, t[1].also)
		if not wait:
			return


func _forget(id: String) -> void:
	if not _tells.has(id):
		return
	if not _tells[id][2]:
		WorkerThreadPool.wait_for_task_completion(_tells[id][0])
	elif all.went.is_valid():
		all.went.call(id)
	_tells.erase(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for t in _tells.values():
			if not t[2]:
				WorkerThreadPool.wait_for_task_completion(t[0])
		for m in _moulds.values():		# they are in no scene. Left behind, they can crash a released Godot as it closes
			if is_instance_valid(m.town):
				m.town.free()


## What is in the way of a look: that has to be there before the houses are.
func _plan(id: String, part: Dictionary, block: Dictionary) -> void:
	for p in block.plots:
		var h: Dictionary = _plots.house(lib, p)
		for l in ["walls", "doors", "buildings", "props"]:
			part[l].append_array(h[l])
		for d in h.doors:
			if _open.has(d.id):
				d.open = _open[d.id]
	if sight != null:
		sight.wake(id, part)
		awake[id].seen = true


func _lay(id: String, part: Dictionary, land: Dictionary, block: Dictionary) -> void:
	var plates: Array = _plots.ground(land, block.rect)
	town._ground({"size": [0, 0, 0, 0], "doors": part.doors, "buildings": part.buildings.filter(func(b): return not b.enter), "ground": plates}, false)
	var near := [town._roads.duplicate(), town._worn.duplicate()]
	for i in plates.size():
		_todo.insert(i, [id, _plate.bind(id, plates[i], near), "ground"])
	for i in block.fences.size():
		_todo.append([id, _fence.bind(id, part.walls[i]), "fence"])


func _fence(id: String, wall: Dictionary) -> void:
	town._walls({"walls": [wall]})
	_own(id, town.get_child(-1))


func _plate(id: String, g: Dictionary, near: Array) -> void:
	town._roads = near[0]
	town._worn = near[1]
	town._plate(g.kind, g.rect, g.up, false, g)
	_own(id, town.get_child(-1))


func _things(id: String, list: Array) -> void:
	var before: int = town.get_child_count()
	for p in list:
		town._prop(p, false)
		awake[id].props.append(p.id)
		if all != null and town.props.has(p.id):
			all.props[p.id] = town.props[p.id]
	for i in range(before, town.get_child_count()):
		_own(id, town.get_child(i))


static func _key(plot: Dictionary) -> String:
	return "%s %d %s" % [plot.plan, int(plot.get("style", 0)) % LOOKS, plot.get("mirror", false)]


## A plan in one look, its front to the east, around 0, 0.
func _mould(plot: Dictionary) -> void:
	var key := _key(plot)
	if _moulds.has(key):
		return
	var h: Dictionary = _plots.house(lib, {"id": "m", "plan": plot.plan, "at": [0, 0], "turn": 0, "mirror": plot.get("mirror", false), "style": int(plot.get("style", 0)) % LOOKS})
	h.id = "mould"
	h.size = [-20, -20, 20, 20]
	h.light = {"night": true}
	var t = lib.of("body_yard/town").new()
	t.mould = true
	t.in_game = town.in_game
	t.shift = town.shift
	t.setup(lib, h, true)
	var m := {"town": t, "house": t.houses.m, "doors": {}, "rest": [], "inside": [], "big": t.big}
	var taken := {t.houses.m.parts[0]: true, t.houses.m.parts[1]: true}
	for d in t.doors:
		m.doors[d.trim_prefix("m_")] = t.doors[d]
		taken[t.doors[d].leaves[0].get_parent()] = true
	for p in t.props:
		m.rest.append(t.props[p])
		taken[t.props[p]] = true
	for n in t.get_children():
		if not taken.has(n):
			m.rest.append(n)
	m.inside = m.rest.filter(func(n): return _is_inside(n, t.houses.m))
	m.rest = m.rest.filter(func(n): return not n in m.inside)
	_strip(t)
	_moulds[key] = m


## Nobody sees it as long as the roof is on, except through a door that is near.
static func _is_inside(n: Node3D, house: Dictionary) -> bool:
	var room: Rect2 = house.rect.grow(0.1)
	var list: Array[Node] = [n]
	list.append_array(n.find_children("*", "VisualInstance3D", true, false))
	for v in list:
		if not v is VisualInstance3D:
			continue
		var turned := Transform3D.IDENTITY
		var up: Node = v
		while up != n.get_parent():
			turned = up.transform * turned
			up = up.get_parent()
		var box: AABB = turned * v.get_aabb()
		if box.end.y > house.top or not room.encloses(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
			return false
	return true


## The moulds themselves are never drawn. So their shapes lie beside them, or each would take one of the engine's places.
static func _strip(n: Node) -> void:
	if n is MeshInstance3D and n.mesh != null:
		var own := {}
		for what in _own_values(n):		# by name: asking for the list of properties would take the place already
			if n.get_instance_shader_parameter(what) != null:
				own[what] = n.get_instance_shader_parameter(what)
		var paints := range(n.mesh.get_surface_count()).map(func(i): return n.get_surface_override_material(i))
		n.set_meta("mould", [n.mesh, paints, own])
		n.mesh = null
	for k in n.get_children():
		_strip(k)


static func _own_values(n: MeshInstance3D) -> Dictionary:
	var out := {}
	for i in maxi(n.mesh.get_surface_count(), 1):
		var paint = n.get_active_material(i)
		if paint is ShaderMaterial and paint.shader != null:
			if not _values.has(paint.shader):
				var names := {}
				for line in paint.shader.code.split("\n"):
					if line.begins_with("instance uniform "):
						names[line.get_slice(" ", 3).trim_suffix(";")] = true
				_values[paint.shader] = names
			out.merge(_values[paint.shader])
	return out


static func _fill(n: Node) -> void:
	if n.has_meta("mould"):
		var m: Array = n.get_meta("mould")
		n.remove_meta("mould")
		n.mesh = m[0]
		for i in m[1].size():
			if m[1][i] != null:
				n.set_surface_override_material(i, m[1][i])
		for what in m[2]:
			n.set_instance_shader_parameter(what, m[2][what])
	for k in n.get_children():
		_fill(k)


## A copy that shares all shapes. Under OpenGL each thing has paints of its own (kit.gd, put), so a copy gets new ones.
func _copy(n: Node, under: Node) -> Node:
	var c := n.duplicate(0)
	_fill(c)
	_unshare(c)
	under.add_child(c)
	return c


func _unshare(n: Node) -> void:
	if n is MeshInstance3D and n.has_meta("paints"):
		var own := []
		if n.material_override != null:
			n.material_override = n.material_override.duplicate()
			own.append(n.material_override)
		else:
			for i in n.mesh.get_surface_count():
				n.set_surface_override_material(i, n.get_surface_override_material(i).duplicate())
				own.append(n.get_surface_override_material(i))
		n.set_meta("paints", own)
	for k in n.get_children():
		_unshare(k)


## What stands up to somebody's shoulders and higher is seen as soon as a part of it is (`big` in town.gd).
func _tall(m: Dictionary, copies: Dictionary, plot: Dictionary) -> void:
	var at := Vector2(plot.at[0], plot.at[1])
	var turned := int(plot.turn) * PI / 2.0
	for b in m.big:
		if copies.has(b.node):
			town.big.append({"node": copies[b.node], "at": at + b.at.rotated(turned), "points": b.points.map(func(p): return at + p.rotated(turned)), "most": b.most, "reach": b.reach})


func _furnish(house: String) -> void:
	if not _insides.has(house):
		return
	var i: Dictionary = _insides[house]
	var m: Dictionary = _moulds[_key(i.plot)]
	var before: int = i.root.get_child_count()
	var copies := {}
	for n in m.inside:
		copies[n] = _copy(n, i.root)
	_inside(i.plot, i.root)
	_tall(m, copies, i.plot)
	for d in m.doors:
		var one: Dictionary = town.doors["%s_%s" % [house, d]]
		if one.leaves.is_empty():
			one.leaves = _copy(m.doors[d].leaves[0].get_parent(), i.root).get_children()
			town._swing(one)
	i.nodes = i.root.get_children().slice(before)


func _empty(i: Dictionary) -> void:
	var gone := {}
	for n in i.nodes:
		gone[n] = true
	town.big = town.big.filter(func(b): return not gone.has(b.node))
	for d in _moulds[_key(i.plot)].doors:
		var one: Dictionary = town.doors["%s_%s" % [i.plot.id, d]]
		if not one.leaves.is_empty() and gone.has(one.leaves[0].get_parent()):
			one.leaves = []
	for n in i.nodes:
		n.queue_free()
	i.nodes = null


## What people left in it, how it looks by now (`age` in rules/plots.gd). One mesh for each plan and age, shared by all houses.
func _inside(plot: Dictionary, root: Node3D) -> void:
	var stuff = lib.of("body_yard/things").of(lib)
	var n: MeshInstance3D = stuff.room("%s_%s" % [plot.plan, stuff.age_near(plot.plan, _plots.age(plot))])
	if n == null:
		return
	root.add_child(n)
	n.position.y = 0.1
	if plot.get("mirror", false):
		n.scale.z = -1.0
	K.put(n, "reach", 0.5)
	K.put(n, "snow", 0.0)


## Through a window it is seen from far away, so it's there without the rest.
func _left_burning(plot: Dictionary, root: Node3D) -> void:
	var burns: Dictionary = lib.of("body_yard/things").of(lib).about.get("left_burning", {})
	if town.night and burns.has(plot.plan) and _plots.age(plot) == "lived" and int(plot.get("number", 0)) % 5 < 2:
		root.add_child(_lamp(Vector3(burns[plot.plan][0], burns[plot.plan][1] + 0.1, burns[plot.plan][2] * (-1.0 if plot.get("mirror", false) else 1.0))))


## A lamp that nobody put out. It only shines itself: what lights up the ground, and is seen by the infected, is in the rules.
func _lamp(at: Vector3) -> MeshInstance3D:
	if _flame == null:
		var soft := Gradient.new()
		soft.offsets = [0.0, 0.07, 0.2, 1.0]
		soft.colors = [Color(1.0, 0.86, 0.6, 1.0), Color(1.0, 0.75, 0.42, 0.6), Color(1.0, 0.68, 0.34, 0.2), Color(1.0, 0.6, 0.3, 0.0)]
		var round_it := GradientTexture2D.new()
		round_it.gradient = soft
		round_it.fill = GradientTexture2D.FILL_RADIAL
		round_it.fill_from = Vector2(0.5, 0.5)
		round_it.fill_to = Vector2(1.0, 0.5)
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		paint.albedo_texture = round_it
		_flame = QuadMesh.new()
		_flame.size = Vector2(2.4, 2.4)
		_flame.material = paint
	var m := MeshInstance3D.new()
	m.mesh = _flame
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _house(id: String, plot: Dictionary) -> void:
	if not _moulds.has(_key(plot)):
		_mould(plot)
	var m: Dictionary = _moulds[_key(plot)]
	var q := int(plot.turn)
	var at := Vector2(plot.at[0], plot.at[1])
	var root := Node3D.new()
	root.position = Vector3(at.x, 0, at.y)
	root.rotation.y = -q * PI / 2.0
	var a: Dictionary = awake[id]
	var of: Dictionary = m.house
	var walls = _copy(of.parts[0], root)
	var roof = _copy(of.parts[1], root)
	var r: Rect2 = _plots.rect_of(lib.json_kept("data/plans")[plot.plan], plot)
	var known := 1.0 if _known.has(plot.id) else 0.0
	town.houses[plot.id] = {"rect": r, "top": of.top, "parts": [walls, roof], "roof": roof, "cut": 1000.0, "open": 0.0, "enter": of.enter, "known": known, "high": of.high}
	if known > 0.0:
		K.put(roof, "known_all", 1.0)
	a.houses.append(plot.id)
	var copies := {}
	for n in m.rest:
		copies[n] = _copy(n, root)
	_tall(m, copies, plot)
	for d in m.doors:
		var o: Dictionary = m.doors[d]
		var inner: bool = r.grow(-1.0).has_point(at + o.at.rotated(q * PI / 2.0))
		var one := {"leaves": [] if inner else _copy(o.leaves[0].get_parent(), root).get_children(), "open": false, "now": 0.0, "at": at + o.at.rotated(q * PI / 2.0), "gate": o.gate, "a": at + o.a.rotated(q * PI / 2.0), "b": at + o.b.rotated(q * PI / 2.0)}
		var name_: String = "%s_%s" % [plot.id, d]
		town.doors[name_] = one
		a.doors.append(name_)
		if _open.get(name_, false):
			town.door(name_, true, true)
	_left_burning(plot, root)
	town.add_child(root)
	_own(id, root)
	_insides[plot.id] = {"plot": plot, "root": root, "rect": r, "block": id, "nodes": null}
	if _is_wanted(plot.id, _insides[plot.id], INSIDE):
		_furnish(plot.id)
	if all != null:
		all.houses[plot.id] = town.houses[plot.id]
		for d in m.doors:
			all.doors["%s_%s" % [plot.id, d]] = town.doors["%s_%s" % [plot.id, d]]
