extends Control
## The picture of one player's view in the battle: the game's own camera over the person, signs on the ground, what lies
## under the pointer, and words above heads. Everything here comes from the view and the news.

const TURN := 0.0            # degrees. North is up, as on the map of the card
const NEAREST := 16.0        # metres the window shows from top to bottom
const FARTHEST := 64.0
const LET_ALONE := 70.0      # metres the camera may go from the person

var lib
var names
var body
var game
var scene := {}
var voices
var view := {}
var me := Vector2.ZERO
var pan := Vector2.ZERO
var zoom := 30.0
var bottom := 0.0            # where the card begins

var _focus := Vector2.INF
var _shake := 0.0
var _time := 0.0
var _marks := []             # [kind, at, age, seconds, size, colour]
var _things := {}            # id -> node
var _was := {}               # how the camera stood before
var _doors := {}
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
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for d in scene.doors:
		_doors[d.id] = {"at": (_v(d.from) + _v(d.to)) / 2.0, "label": d.get("label", "Door")}
	_was = {"at": game._cam_pivot.position, "yaw": game._cam_yaw, "zoom": game._cam_zoom, "to": game._zoom_to}
	if names.can("follows"):
		game.stop_follow_camera()


func let_go() -> void:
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
				if n.what != "step" or float(n.get("loud", 0.5)) >= 0.12:
					_marks.append(["noise", _v(n.at), 0.0, 1.1 if n.what == "step" else 1.9, maxf(1.0, float(n.get("off", 0.0)) + 0.8), Color(0.85, 0.83, 0.74, clampf(0.25 + float(n.get("loud", 0.5)) * 0.6, 0.0, 0.9))])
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
				pan = Vector2.ZERO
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
	var to := me + pan
	_focus = to if _focus == Vector2.INF or _focus.distance_to(to) > 90.0 else _focus.lerp(to, 1.0 - exp(-dt * 6.0))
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
	for m in _marks.duplicate():
		m[2] += dt
		if m[2] >= m[3]:
			_marks.erase(m)
	queue_redraw()


func _place(s) -> Vector3:
	return s.get_global_transform_interpolated().origin if s.is_inside_tree() else s.global_position


func _move_camera(dt: float) -> void:
	var at := _focus
	# the card covers the lower edge, so the middle of what is left is the middle
	var high := maxf(size.y, 1.0)
	var steep: float = maxf(0.3, sin(absf(game.camera.global_rotation.x)))
	if bottom > 0.0:
		at.y += clampf(high - bottom, 0.0, high * 0.4) * 0.5 * zoom / high / steep
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt * 3.0)
		at += Vector2(sin(_time * 71.0), cos(_time * 83.0)) * _shake * _shake * 0.25
	game._cam_yaw = TURN
	game._cam_zoom = zoom
	game._zoom_to = zoom
	game.look_at_ground(body.ground(at))
	game._apply_camera()


func wheel(closer: bool) -> void:
	zoom = clampf(zoom * 0.9 if closer else zoom / 0.9, NEAREST, FARTHEST)


func move(way: Vector2, dt: float) -> void:
	pan = (pan + way.normalized() * dt * zoom * 0.75).limit_length(LET_ALONE)


func _draw() -> void:
	if view.is_empty() or not is_instance_valid(game) or not is_instance_valid(game.camera):
		return
	# the person: an open ring and where they look
	var facing: float = body.facing(view.me.id)
	_ring(me, 0.6, Color("#6fb0ff"), 2.0, facing + 0.5, facing + TAU - 0.5)
	draw_line(on(me + Vector2.from_angle(facing) * 0.62), on(me + Vector2.from_angle(facing) * 0.95), Color("#6fb0ff"), 2.0, true)
	for id in view.get("spots", {}):
		var x: Dictionary = view.spots[id]
		if x.get("searched", false) or _v(x.at).distance_to(me) > 9.0:
			continue
		var p := on(_v(x.at), 1.5)
		var r := 6.0 + sin(_time * 2.0)
		var c := Color("#e0a050") if x.kind == "stove" else Color("#e6dfb8")
		draw_colored_polygon([p + Vector2(0, -r - 1.5), p + Vector2(r + 1.5, 0), p + Vector2(0, r + 1.5), p + Vector2(-r - 1.5, 0)], Color(0.05, 0.06, 0.06, 0.8))
		draw_colored_polygon([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)], c)
	for m in _marks:
		var share: float = m[2] / m[3]
		var c: Color = m[5]
		c.a *= 1.0 - share
		match m[0]:
			"noise":
				_ring(m[1], m[4] * (0.4 + 0.6 * share), c, 2.0)
				_ring(m[1], m[4] * 0.6 * (0.4 + 0.6 * share), c, 1.5)
			"click":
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


## What the pointer is at: {"id", "type": infected | hero | spot | thing | door, "label", "at"} or {}. Only what is known.
func pick(where: Vector2) -> Dictionary:
	if view.is_empty():
		return {}
	var best := {}
	var least := 1.0
	var metre := size.y / zoom
	for id in view.seen:
		var e: Dictionary = view.seen[id]
		if not e.kind in ["infected", "hero"] or not body.men.has(id) or e.kind == "infected" and e.state == "dead":
			continue
		var at: Vector2 = body.men[id].at
		var high := 0.5 if body.men[id].is_lying() else 1.8
		var d: float = where.distance_to(Geometry2D.get_closest_point_to_segment(where, on(at, 0.0), on(at, high))) / maxf(metre * 0.5, 17.0) * 0.8
		if d < least:
			least = d
			best = {"id": id, "type": e.kind, "label": "", "at": at}
	if best.get("type", "") == "infected":
		return best
	var tries := []
	for id in view.get("spots", {}):
		var x: Dictionary = view.spots[id]
		tries.append([id, "spot", str(x.label) + (" (searched)" if x.get("searched", false) else ""), _v(x.at), 1.0])
	for id in view.get("things", {}):
		tries.append([id, "thing", _thing(str(view.things[id].thing)), _v(view.things[id].at), 0.1])
	for id in view.get("doors", {}):
		if _doors.has(id):
			var known: Dictionary = view.doors[id]
			tries.append([id, "door", str(_doors[id].label) + (" (locked)" if known.get("locked", false) and not known.get("open", false) else ""), _doors[id].at, 1.0])
	for t in tries:
		var d := minf(where.distance_to(on(t[3], t[4])), where.distance_to(on(t[3]))) / maxf(metre * 0.7, 18.0)
		if d < least:
			least = d
			best = {"id": t[0], "type": t[1], "label": t[2], "at": t[3]}
	return best


func _thing(id: String) -> String:
	var t = lib.json("data/things").get(id, {})
	return str(t.get("name", id)) if t is Dictionary else id


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
