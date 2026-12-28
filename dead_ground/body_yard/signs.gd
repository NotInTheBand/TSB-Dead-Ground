extends Control
## What is worth a click: things on the ground, spots and doors. In sight each has a bright edge around itself, and
## from near a small sign above it that says what can be done there. Under the pointer all of it lights up. What is only
## remembered keeps the sign, paler. All of it comes from the view, so it shows nothing that this person doesn't know.
##   setup(lib, picture, scene)   take(view)   frame(dt, camera, me, over)   find(on, camera) -> {} or a hit   blink(at)

const NEAR := 12.0			# metres from which a sign is seen
const GRIP := 40.0			# points around a thing in which a click is meant for it, at 1080 lines
const SMALL := 14.0			# the same for what is hardly wanted any more: an open door, a page that was read
const SIGN := 30.0
const EDGE := Color("#fff0b8")
const DARK := Color("#0a0e12")
const KINDS := {"search": ["search", "Search", "sign_search"], "read": ["search", "Look at", "sign_read"], "bench": ["search", "Use", "sign_bench"],
	"stove": ["search", "Use", "sign_stove"], "radio": ["search", "Use", "sign_radio"], "window": ["search", "Look out of", "sign_read"]}
const LESS := ["rug", "swept", "lamp", "lamp_post", "puddle", "wire", "tree"]		# not what somebody means who points at a spot

var lib
var K
var pointer					# pointer.gd, for its pictures
var picture
var scene := {}
var _all := {}				# id -> {type, at, verb, label, say, sign, nodes, corners, calm, wide, why, seen, hulls, strong}
var _things := {}
var _doors := {}			# as the scene has them
var _hulls := {}			# mesh -> its smooth copy
var _calm: ShaderMaterial
var _bright: ShaderMaterial
var _lit: ShaderMaterial
var _over := ""
var _blinks := {}			# id -> seconds left
var _show := []				# signs to draw: {at, sign, tall, strong}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func setup(new_lib, new_picture, new_scene: Dictionary) -> void:
	lib = new_lib
	picture = new_picture
	scene = new_scene
	K = lib.of("body_yard/kit")
	pointer = lib.of("body_yard/pointer")
	_things = lib.json("data/things")
	for d in scene.get("doors", []):
		_doors[d.id] = d
	_calm = _paint(EDGE)
	_bright = _paint(Color.WHITE)
	_lit = ShaderMaterial.new()
	_lit.shader = load("res://dead_ground/body_yard/shaders/lit.gdshader")


func _paint(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://dead_ground/body_yard/shaders/outline.gdshader")
	m.set_shader_parameter("tint", c)
	var under := ShaderMaterial.new()
	under.shader = m.shader
	under.set_shader_parameter("tint", DARK)
	m.next_pass = under
	return m


# ------------------------------------------------------------------ twenty times a second

func take(view: Dictionary) -> void:
	var now := {}
	for id in view.get("spots", {}):
		var s: Dictionary = view.spots[id]
		var done: bool = s.get("searched", false)
		if done and (s.kind == "search" or picture.town.goes.has(id)):
			continue		# nothing left
		var how: Array = KINDS.get(s.kind, KINDS.search)
		var e := _entry(id, "spot", _v(s.at))
		e.verb = "take" if picture.town.goes.has(id) else how[0]
		e.label = str(s.label)
		e.say = "%s: %s" % ["Take" if e.verb == "take" else how[1], e.label]
		e.sign = "sign_take" if e.verb == "take" else how[2]
		e.calm = done and s.kind == "read"
		if e.nodes.is_empty():
			var n = picture.town.goes[id] if picture.town.goes.has(id) else _at_place(e.at)
			if n != null:
				e.nodes = [n]
		now[id] = e
	for id in view.get("things", {}):
		var t: Dictionary = view.things[id]
		var e := _entry(id, "thing", _v(t.at))
		var known = _things.get(t.thing, {})
		e.verb = "take"
		e.label = str(known.get("name", t.thing)) if known is Dictionary else str(t.thing)
		e.say = "Take: " + e.label
		e.sign = "sign_take"
		e.nodes = [picture._things[id]] if picture._things.has(id) else []
		now[id] = e
	for id in view.get("doors", {}):
		if not picture.town.doors.has(id) or picture.town.doors[id].get("flat", false):
			continue
		var d: Dictionary = view.doors[id]
		if d.get("broken", false):
			continue
		var e := _entry(id, "door", picture.town.doors[id].at)
		var of: Dictionary = _doors.get(id, {})
		var open: bool = d.get("open", false)
		e.label = str(of.get("label", "Door"))
		e.verb = "shut" if open else "open"
		e.say = ("Shut: " if open else "Open: ") + e.label
		e.why = ""
		if of.has("stays") and not open:
			e.verb = "no"
			e.why = "Stays shut"
			e.say = "%s: stays shut" % e.label
		elif d.get("locked", false) and not open:
			e.say = "Locked: " + e.label
		e.sign = "sign_open"
		e.calm = open or e.verb == "no"
		if e.nodes.is_empty():
			for leaf in picture.town.doors[id].leaves:
				for m in leaf.get_children():
					if m is MeshInstance3D:
						e.nodes.append(m)
		now[id] = e
	for id in _all:
		if not now.has(id):
			_bare(_all[id])
	_all = now


func _entry(id: String, type: String, at: Vector2) -> Dictionary:
	if _all.has(id) and _all[id].type == type:
		_all[id].at = at
		return _all[id]
	return {"id": id, "type": type, "at": at, "verb": "", "label": "", "say": "", "sign": "", "why": "", "nodes": [], "calm": false, "hulls": [], "look": 0, "strong": 0.0}


## What stands where a spot is: the nearest thing of the scene, or null.
func _at_place(at: Vector2):
	var best = null
	var least := 1.25
	for p in scene.get("props", []):
		if not picture.town.props.has(p.id) or p.kind in LESS:
			continue
		var size: Array = p.get("size", [1, 1])
		var off := (at - _v(p.at)).rotated(-float(p.get("turn", 0.0)))
		var out := Vector2(maxf(absf(off.x) - size[0] * 0.5, 0.0), maxf(absf(off.y) - size[1] * 0.5, 0.0)).length()
		out += 0.02 * float(size[0]) * float(size[1])		# of two at the same place the smaller one
		if out < least:
			least = out
			best = picture.town.props[p.id]
	return best


# ------------------------------------------------------------------ every picture

func frame(dt: float, camera: Camera3D, me: Vector2, over: Dictionary) -> void:
	_over = str(over.get("id", ""))
	var high := size.y if size.y > 0.0 else get_viewport().get_visible_rect().size.y
	var s := maxf(high / 1080.0, 0.6)
	# the edge is as thin in the window however far away the camera is
	var metre: float = 2.0 * tan(deg_to_rad(camera.fov * 0.5)) * picture.zoom / high
	for m in [_calm, _bright]:
		var thin: float = metre * s * (2.4 if m == _calm else 3.4)
		m.set_shader_parameter("wide", thin)
		m.next_pass.set_shader_parameter("wide", thin + metre * s * 2.2)
	_show = []
	var room := 1			# hulls made in one picture
	for id in _all:
		var e: Dictionary = _all[id]
		var far := me.distance_to(e.at)
		var seen: bool = far < 40.0 and picture.sight.has(e.at, 0.9)
		var is_over: bool = id == _over
		var blink: float = _blinks.get(id, 0.0)
		if blink > 0.0:
			_blinks[id] = blink - dt
			if blink - dt <= 0.0:
				_blinks.erase(id)
		var look := 0
		if is_over or blink > 0.0:
			look = 2 if blink <= 0.0 or fmod(blink, 0.16) > 0.07 else 0
		elif seen and not e.calm and (e.type != "door" or far < NEAR):
			look = 1
		if look > 0 and e.hulls.is_empty() and not e.nodes.is_empty():
			if room > 0:
				room -= 1
				_dress(e)
		if look != e.look:
			e.look = look
			for h in e.hulls:
				if is_instance_valid(h):
					h.visible = look > 0
					h.material_override = _bright if look == 2 else _calm
			for n in e.nodes:
				if is_instance_valid(n):
					n.material_overlay = _lit if look == 2 else null
		var strong := 0.0
		if (far < NEAR and not e.calm) or (is_over and e.verb != "no" and not e.calm):
			strong = 1.0 if seen or is_over else 0.5
		e.strong = move_toward(e.strong, strong, dt * 5.0)
		if e.strong > 0.01:
			var p := Vector3(e.at.x, _top(e) + 0.55, e.at.y)
			if not camera.is_position_behind(p):
				_show.append({"at": camera.unproject_position(p), "foot": camera.unproject_position(p - Vector3(0, 0.45, 0)), "sign": e.sign, "tall": SIGN * s * (1.3 if is_over else 1.0), "strong": e.strong})
	_apart()
	queue_redraw()


## Two signs never lie on each other: the further one moves up.
func _apart() -> void:
	_show.sort_custom(func(a, b): return a.at.y > b.at.y)
	for i in _show.size():
		for j in i:
			var need: float = (_show[i].tall + _show[j].tall) * 0.5 + 3.0
			if _show[i].at.distance_to(_show[j].at) < need:
				var side: float = absf(_show[i].at.x - _show[j].at.x)
				_show[i].at.y = _show[j].at.y - sqrt(maxf(need * need - side * side, 0.0))


func _draw() -> void:
	for d in _show:
		var r: float = d.tall * 0.5
		var c := Color(DARK, 0.88 * d.strong)
		var at: Vector2 = d.at.round()
		var foot: Vector2 = at + Vector2(0, r + r * 0.55)
		draw_circle(at + Vector2(1, 2), r + 3.0, Color(0, 0, 0, 0.25 * d.strong), true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-r * 0.5, r * 0.8), at + Vector2(r * 0.5, r * 0.8), foot]), Color(EDGE, d.strong))
		draw_circle(at, r + 1.5, Color(DARK, d.strong), true, -1.0, true)
		draw_circle(at, r, Color(EDGE, d.strong), true, -1.0, true)
		draw_circle(at, r - maxf(1.6, r * 0.13), Color(DARK.lightened(0.06), c.a if d.strong < 1.0 else 1.0), true, -1.0, true)
		var tall := int(d.tall * 0.68)
		draw_texture(pointer.picture(d.sign, tall), (at - Vector2(tall, tall) * 0.5).round(), Color(1, 1, 1, d.strong))


## The thing under the pointer: the nearest one in the window, {} if none is near enough. `off`: how many points away.
func find(on: Vector2, camera: Camera3D) -> Dictionary:
	var s := maxf(get_viewport().get_visible_rect().size.y / 1080.0, 0.6)
	var best := {}
	var least := INF
	for id in _all:
		var e: Dictionary = _all[id]
		var mid := Vector3(e.at.x, minf(_top(e), 1.0) if e.type != "thing" else 0.15, e.at.y)
		if e.verb == "shut" and not e.nodes.is_empty() and is_instance_valid(e.nodes[0]):
			mid = e.nodes[0].to_global(e.nodes[0].mesh.get_aabb().get_center())		# the leaf, or nobody could walk through
		if camera.is_position_behind(mid):
			continue
		var p := camera.unproject_position(mid)
		var off := on.distance_to(p)
		if off > 700.0 * s:
			continue
		var grip := (SMALL if e.calm else GRIP) * s
		var tie := off * 0.02
		if e.type != "door" or not e.calm:
			off = minf(off, _off_shape(e, on, camera))
		if off < grip and off + tie < least:
			least = off + tie
			best = {"type": e.type, "id": id, "at": e.at, "label": e.label, "say": e.say, "verb": e.verb, "why": e.why, "off": off}
	return best


## How many points a place in the window is away from the thing as it is drawn. 0: on it.
func _off_shape(e: Dictionary, on: Vector2, camera: Camera3D) -> float:
	var least := INF
	for n in e.nodes:
		if not is_instance_valid(n):
			continue
		var box: AABB = n.mesh.get_aabb()
		var points := PackedVector2Array()
		for i in 8:
			var c: Vector3 = n.to_global(box.get_endpoint(i))
			if camera.is_position_behind(c):
				return INF
			points.append(camera.unproject_position(c))
		points = Geometry2D.convex_hull(points)
		if Geometry2D.is_point_in_polygon(on, points):
			return 0.0
		for i in points.size() - 1:
			least = minf(least, on.distance_to(Geometry2D.get_closest_point_to_segment(on, points[i], points[i + 1])))
	return least


## The thing that lies there blinks: a click was taken.
func blink(at: Vector2) -> void:
	for id in _all:
		if _all[id].at.distance_to(at) < 0.05:
			_blinks[id] = 0.42


func has(id: String) -> bool:
	return _all.has(id)


## Where to point for this one: the leaf of an open door, not its gap. INF: not one of ours.
func grip_of(id: String) -> Vector3:
	if _all.has(id) and _all[id].verb == "shut" and not _all[id].nodes.is_empty() and is_instance_valid(_all[id].nodes[0]):
		return _all[id].nodes[0].to_global(_all[id].nodes[0].mesh.get_aabb().get_center())
	return Vector3.INF


func _top(e: Dictionary) -> float:
	var top := 0.35 if e.type == "thing" else 0.9
	for n in e.nodes:
		if is_instance_valid(n):
			top = maxf(0.3, n.global_position.y + n.mesh.get_aabb().end.y * n.global_basis.y.length())
	return minf(top, 2.4)


# ------------------------------------------------------------------ the edge around a thing

func _dress(e: Dictionary) -> void:
	for n in e.nodes:
		if not is_instance_valid(n):
			continue
		var h := MeshInstance3D.new()
		h.mesh = _hull(n.mesh)
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.visible = false
		n.add_child(h)
		e.hulls.append(h)
	e.look = -1


func _bare(e: Dictionary) -> void:
	for h in e.hulls:
		if is_instance_valid(h):
			h.queue_free()
	for n in e.nodes:
		if is_instance_valid(n):
			n.material_overlay = null


## The same shape with one direction for each corner, or the edge would break open there.
func _hull(of: Mesh) -> ArrayMesh:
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


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
