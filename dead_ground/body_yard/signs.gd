extends Control
## What is worth a click: things on the ground, spots and doors. In sight each has a soft light around itself, and
## from near a small sign above it that says what can be done there. Under the pointer all of it lights up. What is only
## remembered keeps the sign, paler. All of it comes from the view, so it shows nothing that this person doesn't know.
##   setup(lib, picture, scene)   take(view)   frame(dt, camera, me, over)   find(on, camera) -> {} or a hit   blink(at)

const NEAR := 12.0			# metres from which a sign is seen
const GRIP := 24.0			# points around a thing in which a click is meant for it, at 1080 lines
const SMALL := 14.0			# the same for what is hardly wanted any more: an open door, a page that was read
const SIGN := 40.0			# how high a sign is, its foot included
const EDGE := Color("#FFF7E0")
const OVER := Color("#8CC4FF")
const KINDS := {"search": ["search", "Search", "search"], "read": ["search", "Look at", "read"], "bench": ["search", "Use", "bench"],
	"stove": ["search", "Use", "stove"], "radio": ["search", "Use", "radio"], "window": ["search", "Look out of", "read"], "boot": ["search", "Open", "search"]}
const LESS := ["rug", "swept", "lamp", "lamp_post", "puddle", "wire", "tree"]		# not what somebody means who points at a spot

var lib
var K
var pointer					# pointer.gd, for its pictures
var picture
var scene := {}
var _all := {}				# id -> {type, at, verb, label, say, sign, nodes, corners, calm, wide, why, seen, hulls, strong}
var _things := {}
var _doors := {}			# as the scene has them
var _calm: ShaderMaterial
var _bright: ShaderMaterial
var _lit: ShaderMaterial
var _over := ""
var _blinks := {}			# id -> seconds left
var _rings := []			# round places without a thing: [points, how thick, colour]
var _tall := 40
var _watched = null			# the place that the own person keeps an eye on, null for none
var _eye := Vector2.INF		# and where that is in the window
var _show := []				# signs to draw: {at: its foot, sign, strong, over}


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
	var shaders = lib.of("body_yard/shaders")
	_calm = shaders.glow(4)
	shaders.light(_calm, EDGE, 0.5)
	_bright = shaders.glow()
	shaders.light(_bright, OVER, 1.0)
	_lit = ShaderMaterial.new()
	_lit.shader = lib.of("body_yard/shaders").of("lit")
	_lit.set_shader_parameter("tint", Color(0.8, 0.9, 1.0, 0.13))


## Whether the screen already writes a name over this place: then our own sign would lie on top of it.
static func is_named(at: Vector2, signs: Array) -> bool:
	return signs.any(func(s): return at.distance_to(Vector2(s[0][0], s[0][1])) < 0.6)


## Something to shoot at. Without a gun that has rounds in it there is nothing to do with it.
static func tin(id: String, at: Vector2, label: String, view: Dictionary) -> Dictionary:
	var me: Dictionary = view.me
	var marked := ""			# one sign for all that stand on the rail
	for x in view.spots:
		if view.spots[x].kind == "tin" and not view.spots[x].get("searched", false) and (marked == "" or x < marked):
			marked = x
	var gun: bool = me.get("weapon", {}).has("clip") and int(me.weapon.get("rounds", 0)) + int(me.weapon.get("spare", 0)) > 0
	return {"type": "spot", "id": id, "at": at, "label": label, "say": ("Shoot: " + label) if gun else label, "verb": "shoot" if gun else "no",
		"why": "" if gun else "With a gun", "high": 1.0, "sign": "shoot", "calm": not gun or id != marked, "near": 22.0}


## Other things are there now (body_yard/towns.gd).
func land(now: Dictionary) -> void:
	scene = now
	_doors = {}
	for d in scene.get("doors", []):
		_doors[d.id] = d


# ------------------------------------------------------------------ twenty times a second

func take(view: Dictionary) -> void:
	_watched = _v(view.me.watches) if view.me.get("watches") != null else null
	var now := {}
	for id in view.get("spots", {}):
		var s: Dictionary = view.spots[id]
		var done: bool = s.get("searched", false)
		if done and (s.kind in ["search", "tin"] or picture.town.goes.has(id)):
			continue		# nothing left
		var e := _entry(id, "spot", _v(s.at))
		if s.kind == "tin":
			e.merge(tin(id, e.at, str(s.label), view), true)
			if e.nodes.is_empty() and picture.town.goes.has(id):
				e.nodes = [picture.town.goes[id]]
			now[id] = e
			continue
		var how: Array = KINDS.get(s.kind, KINDS.search)
		e.verb = "take" if picture.town.goes.has(id) else how[0]
		e.label = str(s.label)
		e.say = "%s: %s" % ["Take" if e.verb == "take" else how[1], e.label]
		e.sign = "take" if e.verb == "take" else how[2]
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
		if t.get("mine", false):
			e.say = "Put it on again: " + e.label
		elif known is Dictionary and known.has("pack") and view.me.get("pack") == null:
			e.say = "Put it on: " + e.label
		e.mine = t.get("mine", false)
		e.sign = "take"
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
		e.sign = "open"
		e.calm = open or e.verb == "no"
		if e.nodes.is_empty() and not picture.town.doors[id].get("thin", false):		# round each strand of wire it would be a black bar
			for leaf in picture.town.doors[id].leaves:
				for m in leaf.get_children():
					if m is MeshInstance3D:
						e.nodes.append(m)
		now[id] = e
	for id in _all:
		if not now.has(id):
			_bare(_all[id])
	for s in view.me.get("signs", []):
		for id in now:
			if now[id].type == "spot" and is_named(now[id].at, [s]):
				now[id].named = true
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
	_show = []
	_rings = []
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
		if e.get("named", false):
			pass
		elif e.get("mine", false) or (far < e.get("near", NEAR) and not e.calm) or (is_over and e.verb != "no" and not e.calm):
			strong = 1.0 if seen or is_over or e.type != "door" else 0.0
		e.strong = move_toward(e.strong, strong, dt * 5.0)
		if e.strong > 0.01:
			var p := Vector3(e.at.x, _top(e), e.at.y)
			if not camera.is_position_behind(p):
				_show.append({"at": camera.unproject_position(p) - Vector2(0, 12.0 * s), "sign": "sign_%s_%s" % [e.sign, "pointed" if is_over else ("seen" if seen else "remembered")], "strong": e.strong, "over": is_over})
		if look > 0 and e.nodes.is_empty():
			# nothing stands there that could light up: a ring on the ground
			var ring := PackedVector2Array()
			for i in 25:
				var c := Vector2.from_angle(TAU * i / 24.0) * 0.55
				var q := Vector3(e.at.x + c.x, 0.1, e.at.y + c.y)
				if camera.is_position_behind(q):
					break
				ring.append(camera.unproject_position(q))
			if ring.size() == 25:
				_rings.append([ring, (3.4 if look == 2 else 2.4) * s, OVER if look == 2 else EDGE])
	_apart()
	_eye = Vector2.INF
	if _watched != null:
		var p := Vector3(_watched.x, 0.1, _watched.y)
		if not camera.is_position_behind(p):
			_eye = camera.unproject_position(p)
	queue_redraw()


## Two signs never lie on each other: the further one moves up. The one under the pointer keeps its place.
func _apart() -> void:
	_show.sort_custom(func(a, b): return a.at.y > b.at.y if a.over == b.over else a.over)
	_tall = clampi(roundi(SIGN * get_viewport().get_visible_rect().size.y / 1080.0), 32, 96)
	for i in _show.size():
		for j in i:
			if absf(_show[i].at.x - _show[j].at.x) < _tall * 0.8 and absf(_show[i].at.y - _show[j].at.y) < _tall * 0.95:
				_show[i].at.y = _show[j].at.y - _tall * 0.95


func _draw() -> void:
	for r in _rings:
		K.soft_line(self, r[0], r[2], r[1])
	if _eye != Vector2.INF:
		eye(self, _eye, _tall * 0.36)
	for d in _show:
		var p: Texture2D = pointer.picture(d.sign, _tall)
		draw_texture(p, (d.at - Vector2(p.get_width() * 0.5, _tall * 0.95)).round(), Color(1, 1, 1, d.strong))


## A small eye on the ground: there they keep looking.
static func eye(sheet: CanvasItem, at: Vector2, wide: float) -> void:
	var lids := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		lids.append(at + Vector2(cos(a), sin(a) * absf(sin(a)) * 0.62) * wide)
	for c in [[Color(0.03, 0.05, 0.08, 0.75), 5.0], [EDGE, 2.0]]:
		sheet.draw_polyline(lids, c[0], c[1] * wide / 14.0, true)
		sheet.draw_circle(at, wide * 0.28 + (1.5 if c[1] > 3.0 else 0.0), c[0])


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
		h.mesh = K.hull(n.mesh)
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


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
