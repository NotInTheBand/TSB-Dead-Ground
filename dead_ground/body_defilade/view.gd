extends Control
## The picture of one player's view in the battle: the game's own camera over the person, signs on the ground, what lies
## under the pointer, and words above heads. Everything here comes from the view and the news.

const NEAREST := 16.0        # metres the window shows from top to bottom
const FARTHEST := 64.0
const NEAR := 12.0           # metres from which a sign is seen, as in body_yard/signs.gd
const ASKS := 0.15           # seconds between two questions whether one gets somewhere
const EDGES := {"infected": Color("#FF7A5C"), "hero": Color("#8CC4FF")}

var lib
var names
var body
var game
var scene := {}
var voices
var view := {}
var me := Vector2.ZERO
var yaw := 0.0               # how far the camera is turned to the left. 0: north is up. Set by stage.gd, as the next three
var follows := "me"          # whom it follows: an id, or "" while it is free
var spot := Vector2.ZERO     # where a free one wants to be
var lead := Vector2.ZERO
var over := {}               # what the pointer is at, as pick() gave it
var rings                    # body_yard/rings.gd
var way                      # body_yard/way.gd: where the open goal is
var marks                    # body_yard/marks.gd: where noises came from
var sight                    # sight.gd
var zoom := 30.0
var bottom := 0.0            # where the card begins

var _focus := Vector2.INF
var _shake := 0.0
var _time := 0.0
var _marks := []             # [kind, at, age, seconds, size, colour]
var _things := {}            # id -> node
var _was := {}               # how the camera stood before
var _doors := {}
var _signs := []             # [foot in the window, name of the drawing, how strong]
var _pointer
var _kinds := {}
var _edge: ShaderMaterial
var _edged := []             # [mesh, what lay over it before]
var _edged_who := ""
var _asked := Vector2.INF
var _asked_in := 0.0
var _no_way := false
var _host: Node3D


func setup(lib_, names_, body_, scene_: Dictionary, voices_, host: Node3D) -> void:
	lib = lib_
	names = names_
	body = body_
	game = body.game
	scene = scene_
	voices = voices_
	voices.height = func(at: Vector2) -> float: return body.ground(at - body.offset).y
	_host = host
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)      # already in the window, where the anchors alone keep a size of nothing
	_pointer = lib.of("body_yard/pointer")
	_kinds = lib.of("body_yard/signs").KINDS
	rings = lib.of("body_yard/rings").new()
	host.add_child(rings)
	way = lib.of("body_yard/way").new()
	add_child(way)
	way.setup(lib)
	marks = lib.of("body_yard/marks").new()
	marks.folder = lib.folder
	add_child(marks)
	_edge = _outline(0.05, Color.WHITE)
	_edge.next_pass = _outline(0.1, Color("#0a0e12"))
	for d in scene.doors:
		_doors[d.id] = {"at": (_v(d.from) + _v(d.to)) / 2.0, "label": d.get("label", "Door"), "stays": d.has("stays")}
	_was = {"at": game._cam_pivot.position, "yaw": game._cam_yaw, "zoom": game._cam_zoom, "to": game._zoom_to}
	if names.can("follows"):
		game.stop_follow_camera()


func _outline(wide: float, c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = FileAccess.get_file_as_string(lib.folder.path_join("body_yard/shaders/outline.gdshader"))
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("wide", wide)
	return m


func let_go() -> void:
	_edge_off()
	if is_instance_valid(rings):
		rings.queue_free()
	for n in _things.values():
		if is_instance_valid(n):
			n.queue_free()
	_things = {}
	if is_instance_valid(game) and not _was.is_empty() and is_instance_valid(game._cam_pivot):
		game._cam_pivot.position = _was.at
		game._cam_yaw = _was.yaw
		game._cam_zoom = _was.zoom
		game._zoom_to = _was.to
		game._apply_camera()
	_was = {}


# --- What comes in -----------------------------------------------------------------------------

func show_view(v: Dictionary) -> void:
	view = v
	way.take(v)
	if not way.goal.is_empty():
		way.goal.at += body.offset
	var lying: Dictionary = v.get("things", {})
	for id in _things.keys():
		if not lying.has(id):
			_things[id].queue_free()
			_things.erase(id)
	for id in lying:
		if not _things.has(id):
			_things[id] = _box(id, _v(lying[id].at))


func _box(id: String, at: Vector2) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.32, 0.16, 0.26)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#c9b98a")
	mesh.material = paint
	m.mesh = mesh
	_host.add_child(m)
	m.global_position = body.ground(at, 0.1)
	m.rotation.y = float(id.hash() % 60) / 10.0
	return m


func news(list: Array) -> void:
	for n in list:
		match n.kind:
			"say":
				if n.get("how", "near") in ["near", "typed"] and n.has("at"):
					voices.say(str(n.get("who", "")), str(n.get("name", "")), str(n.text), _v(n.at) + body.offset, float(n.get("off", 0.0)), float(n.get("seconds", 4.0)))
			"noise":
				marks.heard(str(n.what), _v(n.at) + body.offset, float(n.get("off", 0.0)), float(n.get("loud", 0.5)))
			"own":
				marks.own(str(n.get("what", "")), _v(n.at) + body.offset, float(n.get("far", 0.0)))
			"shot":
				_marks.append(["shot", _v(n.from), 0.0, 0.12, 0.0, Color("#ffe6ad"), _v(n.to)])
			"blood":
				_marks.append(["blood", _v(n.at), 0.0, 0.5, 0.5, Color("#7a2f22")])
			"break":
				_marks.append(["noise", _v(n.at), 0.0, 1.2, 1.2, Color("#8ea39f")])
			"hit", "down":
				if n.get("who", "") == view.get("me", {}).get("id", "?"):
					_shake = 1.0
			"back":
				_marks.clear()
				voices.wipe()
				marks.wipe()
				_focus = Vector2.INF


func clicked(at: Vector2, colour: Color) -> void:
	_marks.append(["click", at, 0.0, 0.5, 0.7, colour])


# --- Every picture -----------------------------------------------------------------------------

func frame(dt: float) -> void:
	if view.is_empty() or not is_instance_valid(game.camera):
		return
	_time += dt
	var s = body.men[view.me.id].body_of() if body.men.has(view.me.id) else null
	me = body.flat(_place(s)) if s != null else _v(view.me.at)
	if follows in ["me", view.me.id]:
		spot = me
	elif follows != "" and view.seen.has(follows) and body.men.has(follows):
		spot = _where(follows)
	var to := spot + lead
	_focus = to if _focus == Vector2.INF or _focus.distance_to(to) > 90.0 else _focus.lerp(to, 1.0 - exp(-dt * (6.0 if follows != "" else 14.0)))
	_move_camera(dt)
	var places := {}
	var called := {}
	for id in view.seen:
		if body.men.has(id):
			var m = body.men[id]
			var who = m.body_of()
			places[id] = (_place(who) if who != null else body.ground(m.at)) + Vector3(0, 1.0 if m.is_lying() else 1.95, 0)
	places[view.me.id] = body.ground(me, 1.95)
	for f in view.get("friends", []):
		if places.has(f.id):
			called[f.id] = {"text": f.name, "at": places[f.id] + Vector3(0, 0.25, 0), "strong": 1.0}
	voices.frame(dt, game.camera, places, called, bottom if bottom > 0.0 else size.y)
	var low: float = body.ground(me).y
	var on_map: Vector2 = me + body.offset
	way.low = low
	marks.low = low
	way.frame(dt, game.camera, on_map, Rect2(0, 0, size.x, bottom if bottom > 0.0 else size.y), voices.keep_off if "keep_off" in voices else Rect2())
	marks.frame(dt, game.camera, on_map, 0.4 if view.me.state == "down" else 1.0)
	_rings_and_edge(dt)
	_find_signs()
	for m in _marks.duplicate():
		m[2] += dt
		if m[2] >= m[3]:
			_marks.erase(m)
	queue_redraw()


func _where(id: String) -> Vector2:
	var s = body.men[id].body_of()
	return body.flat(_place(s)) if s != null else body.men[id].at


## Rings under one's own people and the infected in sight, and an edge around whoever the pointer is at.
func _rings_and_edge(dt: float) -> void:
	var figures := {}
	for id in [view.me.id] + view.seen.keys():
		if not body.men.has(id):
			continue
		var e: Dictionary = view.seen.get(id, view.me)
		var at := _where(id)
		figures[id] = {"live": true, "kind": e.get("kind", "hero"), "state": e.get("state", ""), "doubt": e.get("doubt", false),
			"fb": body.facing(id), "fig": {"position": body.ground(at)}}
	rings.frame(dt, figures, view.me.id, body.facing(view.me.id))
	rings.foes(figures, view)
	var who: String = over.get("id", "") if over.get("type", "") in EDGES and figures.has(over.get("id", "")) else ""
	if who == _edged_who:
		return
	_edge_off()
	_edged_who = who
	var s = body.men[who].body_of() if who != "" and names.can("copies") else null
	if s == null or not is_instance_valid(s.skeleton()):
		return
	_edge.set_shader_parameter("tint", EDGES[over.type])
	for m in s.skeleton().find_children("*", "MeshInstance3D", true, false):
		if m.is_visible_in_tree() and m.mesh != null:
			_edged.append([m, m.material_overlay])
			m.material_overlay = _edge


func _edge_off() -> void:
	for e in _edged:
		if is_instance_valid(e[0]) and e[0].material_overlay == _edge:
			e[0].material_overlay = e[1]
	_edged = []
	_edged_who = ""


func _place(s) -> Vector3:
	return s.get_global_transform_interpolated().origin if s.is_inside_tree() else s.global_position


func _move_camera(dt: float) -> void:
	var at := _focus
	# the card covers the lower edge, so the middle of what is left is the middle
	var high := maxf(size.y, 1.0)
	var steep: float = maxf(0.3, sin(absf(game.camera.global_rotation.x)))
	if bottom > 0.0:
		at += from_screen(Vector2(0, clampf(high - bottom, 0.0, high * 0.4) * 0.5 * zoom / high / steep))
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt * 3.0)
		at += Vector2(sin(_time * 71.0), cos(_time * 83.0)) * _shake * _shake * 0.25
	game._cam_yaw = rad_to_deg(yaw)
	game._cam_zoom = zoom
	game._zoom_to = zoom
	game.look_at_ground(body.ground(at))
	game._apply_camera()


func wheel(closer: bool) -> void:
	zoom = clampf(zoom * 0.9 if closer else zoom / 0.9, NEAREST, FARTHEST)


## A way in the window (right, down) as one on the ground, however the camera is turned.
func from_screen(there: Vector2) -> Vector2:
	return there.rotated(-yaw)


## The camera is free and wants to be there.
func go_to(at: Vector2) -> void:
	follows = ""
	var s: Array = scene.size
	spot = at.clamp(Vector2(s[0], s[1]), Vector2(s[2], s[3]))


## The part of the ground that is in the picture above the card, for the small map.
func in_picture() -> PackedVector2Array:
	var low := bottom if bottom > 0.0 else size.y
	return PackedVector2Array([ground_at(Vector2.ZERO), ground_at(Vector2(size.x, 0)), ground_at(Vector2(size.x, low)), ground_at(Vector2(0, low))])


## Which of these is under the pointer, "" for none.
func own_at(where: Vector2, ids: Array) -> String:
	var best := ""
	var least := 1.0
	for id in ids:
		if body.men.has(id):
			var at := _where(id)
			var d := where.distance_to(Geometry2D.get_closest_point_to_segment(where, on(at, 0.0), on(at, 1.8))) / maxf(size.y / zoom * 0.7, 22.0)
			if d < least:
				least = d
				best = id
	return best


## Those of them who stand in a box drawn in the window.
func own_in(box: Rect2, ids: Array) -> Array:
	return ids.filter(func(id): return body.men.has(id) and box.intersects(Rect2(on(_where(id)), Vector2.ZERO).expand(on(_where(id), 1.8)).grow(4.0)))


func _draw() -> void:
	if view.is_empty() or not is_instance_valid(game) or not is_instance_valid(game.camera):
		return
	for x in _signs:
		var p: Texture2D = _pointer.picture(x[1], _tall())
		draw_texture(p, (x[0] - Vector2(p.get_width() * 0.5, _tall() * 0.95)).round(), Color(1, 1, 1, x[2]))
	for m in _marks:
		var share: float = m[2] / m[3]
		var c: Color = m[5]
		c.a *= 1.0 - share
		match m[0]:
			"noise":
				_ring(m[1], m[4] * (0.4 + 0.6 * share), c, 2.0)
			"click":
				_ring(m[1], m[4] * (1.0 - 0.5 * share), Color(0.03, 0.045, 0.06, c.a * 0.8), 5.0)
				_ring(m[1], m[4] * (1.0 - 0.5 * share), c, 2.0)
			"shot":
				draw_line(on(m[1], 1.3), on(m[6], 1.2), c, 2.0, true)
			"blood":
				_ring(m[1], m[4] * share, c, 4.0)


func _ring(at: Vector2, wide: float, c: Color, thick: float, from := 0.0, to := TAU) -> void:
	var line := PackedVector2Array()
	for i in 33:
		line.append(on(at + Vector2.from_angle(lerpf(from, to, i / 32.0)) * wide))
	draw_polyline(line, c, thick, true)


# --- The window and the ground -----------------------------------------------------------------

func on(at: Vector2, high := 0.08) -> Vector2:
	return game.camera.unproject_position(body.ground(at, high))


## Where the pointer meets the ground, also on a slope.
func ground_at(where: Vector2) -> Vector2:
	var o: Vector3 = game.camera.project_ray_origin(where)
	var d: Vector3 = game.camera.project_ray_normal(where)
	if d.y > -0.01:
		return me
	var high: float = body.ground(me).y
	var p := o
	for i in 3:
		p = o + d * ((high - o.y) / d.y)
		high = body.ground(body.flat(p)).y
	return body.flat(p)


func _tall() -> int:
	return clampi(roundi(40.0 * size.y / 1080.0), 32, 96)


## Everything that is worth a click, with what a click there would do: as pick() gives it, and "high", "sign", "calm".
func _offers() -> Array:
	var out := []
	for id in view.get("spots", {}):
		var x: Dictionary = view.spots[id]
		var done: bool = x.get("searched", false)
		if done and x.kind == "search":
			continue
		var how: Array = _kinds.get(x.kind, _kinds.search)
		out.append({"type": "spot", "id": id, "at": _v(x.at), "label": str(x.label), "say": "%s: %s" % [how[1], x.label], "verb": how[0], "why": "", "high": 1.0, "sign": how[2], "calm": done and x.kind == "read"})
	for id in view.get("things", {}):
		var t := _thing(str(view.things[id].thing))
		out.append({"type": "thing", "id": id, "at": _v(view.things[id].at), "label": t, "say": "Take: " + t, "verb": "take", "why": "", "high": 0.3, "sign": "take", "calm": false})
	for id in view.get("doors", {}):
		var d: Dictionary = view.doors[id]
		if not _doors.has(id) or d.get("broken", false):
			continue
		var open: bool = d.get("open", false)
		var e := {"type": "door", "id": id, "at": _doors[id].at, "label": str(_doors[id].label), "say": ("Shut: " if open else "Open: ") + str(_doors[id].label), "verb": "shut" if open else "open", "why": "", "high": 1.6, "sign": "open", "calm": open}
		if _doors[id].stays and not open:
			e.merge({"verb": "no", "why": "Stays shut", "say": "%s: stays shut" % e.label, "calm": true}, true)
		elif d.get("locked", false) and not open:
			e.say = "Locked: " + e.label
		out.append(e)
	return out


## A sign over each of them from near, paler while it is only remembered.
func _find_signs() -> void:
	_signs = []
	for e in _offers():
		var is_over: bool = over.get("id", "") == e.id
		var far: float = me.distance_to(e.at)
		var seen: bool = sight == null or sight.has(e.at, 0.9)
		if e.calm or far > NEAR and not is_over or e.type == "door" and not seen and not is_over:
			continue
		_signs.append([on(e.at, e.high + 0.3), "sign_%s_%s" % [e.sign, "pointed" if is_over else ("seen" if seen else "remembered")], 1.0])
	_signs.sort_custom(func(a, b): return a[0].y > b[0].y)
	for i in _signs.size():
		for j in i:
			if absf(_signs[i][0].x - _signs[j][0].x) < _tall() * 0.8 and absf(_signs[i][0].y - _signs[j][0].y) < _tall() * 0.95:
				_signs[i][0].y = _signs[j][0].y - _tall() * 0.95


## What the pointer is at and what a click there would do, as body_yard/picture.gd gives it:
##   {"type": infected | hero | spot | thing | door | "", "id", "at", "label", "say", "verb", "why"}
func pick(where: Vector2) -> Dictionary:
	if view.is_empty():
		return {}
	var s := maxf(size.y / 1080.0, 0.6)
	var best := {}
	var least := INF
	for e in _offers():
		var off := minf(where.distance_to(on(e.at, e.high)), where.distance_to(on(e.at)))
		if off < (14.0 if e.calm else 40.0) * s and off < least:
			least = off
			best = e
	for id in view.seen:
		var e: Dictionary = view.seen[id]
		if id == view.me.id or not e.kind in ["infected", "hero"] or not body.men.has(id) or e.kind == "infected" and e.state == "dead" and not e.get("doubt", false):
			continue
		var at := _where(id)
		var off := where.distance_to(Geometry2D.get_closest_point_to_segment(where, on(at, 0.0), on(at, 0.5 if body.men[id].is_lying() else 1.8)))
		if off < 48.0 * s and off < least:
			least = off
			best = _at_somebody(id, e, at)
	if not best.is_empty():
		return best
	var at := ground_at(where)
	best = {"type": "", "id": "", "at": at, "label": "", "say": "", "verb": "go", "why": ""}
	if _is_no_way(at):
		best.merge({"verb": "no", "why": "No way", "say": "No way"}, true)
	return best


func _at_somebody(id: String, e: Dictionary, at: Vector2) -> Dictionary:
	var hit := {"type": e.kind, "id": id, "at": at, "label": "", "say": "", "verb": "go", "why": ""}
	if e.kind == "infected":
		var w: Dictionary = view.me.get("weapon", {})
		hit.verb = "shoot" if str(w.get("id", "")).begins_with("pistol") and int(w.get("rounds", 0)) > 0 else "hit"
		return hit
	for f in view.get("friends", []):
		if f.id == id:
			hit.label = str(f.name)
			if f.state == "down":
				hit.verb = "help"
	hit.say = ("Help up: " if hit.verb == "help" else "") + hit.label
	return hit


## Only for ground in sight, or it would tell what lies in the dark. Finding a way costs the game something, so it is
## asked now and then.
func _is_no_way(at: Vector2) -> bool:
	var s: Array = scene.size
	if not Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1]).has_point(at):
		return true
	if sight == null or not sight.has(at, 0.0):
		return false
	if at.distance_to(_asked) > 0.4 and _time >= _asked_in:
		_asked = at
		_asked_in = _time + ASKS
		var to: Vector2 = body.nearest(me, at)
		_no_way = to != me and to.distance_to(at) > 2.5
	return _no_way and at.distance_to(_asked) < 1.0


func _thing(id: String) -> String:
	var t = lib.json("data/things").get(id, {})
	return str(t.get("name", id)) if t is Dictionary else id


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
