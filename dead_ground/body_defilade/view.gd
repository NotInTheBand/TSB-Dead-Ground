extends Control
## The picture of one player's view in the battle: the game's own camera over the person, signs on the ground, what lies
## under the pointer, and words above heads. Everything here comes from the view and the news.

const GRIP := 14.0           # points around a body that still mean it, at 1080 lines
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
var crowd = null             # crowd.gd, if people of our own are there
var zoom := 30.0
var bottom := 0.0            # where the card begins

var quick := true            # false: the old way, for whoever compares
var _feet := {}              # id -> the ground below whoever crowd.gd draws, until it moves them on
var _stamp := -1
var _figures := {}           # id -> what rings.gd wants to know, kept from one picture to the next
var _figures_of := {}        # the view for which they are

var _focus := Vector2.INF
var _shake := 0.0
var _time := 0.0
var shots                    # body_yard/shots.gd: who shoots, from where and at whom
var _marks := []             # [kind, at, age, seconds, size, colour]
var _things := {}            # id -> node
var _was := {}               # how the camera stood before
var _doors := {}
var _signs := []             # [foot in the window, name of the drawing, how strong]
var _pointer
var _kinds := {}
var _kinds_of
var _edge: ShaderMaterial
var _edged := []             # [mesh, what lay over it before]
var _shining := {}			# id -> {man, paint, on: [MeshInstance3D], next}: soldiers who shine through walls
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
	lib.of("body_yard/shaders").in_game = true
	_pointer = lib.of("body_yard/pointer")
	_kinds_of = lib.of("body_yard/signs")
	_kinds = _kinds_of.KINDS
	rings = lib.of("body_yard/rings").new()
	rings.lib = lib
	host.add_child(rings)
	rings.sees = func(a: Vector2, b: Vector2) -> bool: return body.sees(a - body.offset, b - body.offset)
	way = lib.of("body_yard/way").new()
	add_child(way)
	way.setup(lib)
	marks = lib.of("body_yard/marks").new()
	marks.folder = lib.folder
	add_child(marks)
	shots = lib.of("body_yard/shots").new()
	add_child(shots)
	_edge = lib.of("body_yard/shaders").glow()
	know_doors(scene.doors)
	_was = {"at": game._cam_pivot.position, "yaw": game._cam_yaw, "zoom": game._cam_zoom, "to": game._zoom_to}
	if names.can("follows"):
		game.stop_follow_camera()


func know_doors(all: Array) -> void:
	_doors = {}
	for d in all:
		_doors[d.id] = {"at": (_v(d.from) + _v(d.to)) / 2.0, "label": d.get("label", "Door"), "stays": d.has("stays")}


func let_go() -> void:
	_edge_off()
	for id in _shining.keys():
		_shine_off(id)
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
			_things[id] = _lie(id, lying[id])


func _lie(id: String, about: Dictionary) -> MeshInstance3D:
	lib.of("body_yard/shaders").in_game = true
	var m: MeshInstance3D = lib.of("body_yard/lying").make(lib, _host, id, {"thing": about.thing, "at": [0, 0]})
	m.global_position = body.ground(_v(about.at), m.position.y)
	return m


func news(list: Array) -> void:
	for n in list:
		match n.kind:
			"say":
				if n.get("how", "near") in ["near", "typed", "shout"] and n.has("at"):
					voices.say(str(n.get("who", "")), str(n.get("name", "")), str(n.text), _v(n.at) + body.offset, float(n.get("off", 0.0)), float(n.get("seconds", 4.0)), str(n.get("under", "")), n.get("answers", false) == true)
			"noise":
				marks.heard(str(n.what), _v(n.at) + body.offset, float(n.get("off", 0.0)), float(n.get("loud", 0.5)))
			"own":
				marks.own(str(n.get("what", "")), _v(n.at) + body.offset, float(n.get("far", 0.0)))
			"shot":
				var to: Vector3 = body.ground(_v(n.to), 1.2)
				var from: Vector3 = body.ground(_v(n.from), 1.35)
				var fig = crowd.figure(str(n.get("who", ""))) if crowd != null else null
				if fig != null:
					fig.fires()
					from = fig.muzzle(to)
				shots.shot(n, from, to, body.ground(_v(n.from)), n.get("who", "") == view.get("me", {}).get("id", "?"))
			"flash":
				shots.flash(body.ground(_v(n.at), 1.35))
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
				shots.wipe()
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
	if crowd != null:
		var drawn: Vector2 = crowd.place(view.me.car.id if view.me.get("car") is Dictionary else view.me.id)
		if drawn != Vector2.INF:
			me = drawn               # as smooth as the car, or as our own person
	if follows in ["me", view.me.id]:
		spot = me
	elif follows != "" and view.seen.has(follows) and body.men.has(follows):
		spot = _where(follows)
	var to := spot + lead
	_focus = to if _focus == Vector2.INF or _focus.distance_to(to) > 90.0 else _focus.lerp(to, 1.0 - exp(-dt * (6.0 if follows != "" else 14.0)))
	_move_camera(dt)
	var places := {}
	var called := {}
	var asked: Array = view.seen.keys()
	if quick:                # hundreds may be in sight, and only the places of those with words or a name are asked for
		asked = voices.speakers() + view.get("friends", []).map(func(f): return f.id)
	for id in asked:
		if view.seen.has(id) and body.men.has(id):
			var m = body.men[id]
			var who = m.body_of()
			places[id] = (_place(who) if who != null else body.ground(_where(id))) + Vector3(0, 1.0 if m.is_lying() else 1.95, 0)
	places[view.me.id] = body.ground(me, 1.95)
	for f in view.get("friends", []):
		if places.has(f.id):
			called[f.id] = {"text": f.name, "at": places[f.id] + Vector3(0, 0.25, 0), "strong": 1.0}
	voices.frame(dt, game.camera, places, called, bottom if bottom > 0.0 else size.y)
	var low: float = body.ground(me).y
	var on_map: Vector2 = me + body.offset
	way.low = low
	marks.low = low
	way.frame(dt, game.camera, on_map, Rect2(0, 0, size.x, bottom if bottom > 0.0 else size.y), voices.keep_off, voices.window)
	shots.frame(dt, game.camera, bottom)
	marks.frame(dt, game.camera, on_map, 0.4 if view.me.state == "down" else 1.0)
	_rings_and_edge(dt)
	_find_signs()
	for m in _marks.duplicate():
		m[2] += dt
		if m[2] >= m[3]:
			_marks.erase(m)
	queue_redraw()


func _where(id: String) -> Vector2:
	if quick and crowd != null:
		var had = crowd.drawn.get(id)
		if had != null:
			return had
	var s = body.men[id].body_of()
	var drawn: Vector2 = crowd.place(id) if crowd != null else Vector2.INF
	if drawn != Vector2.INF:
		return drawn
	return body.flat(_place(s)) if s != null else body.men[id].at


## The ground below whoever crowd.gd draws, asked once for each picture: the rings and the pointer both need it.
func _look_at_feet() -> void:
	if crowd == null or crowd.stamp == _stamp:
		return
	_stamp = crowd.stamp
	_feet = {}
	var all: Dictionary = crowd.drawn
	for id in all:
		_feet[id] = body.ground(all[id])


## Rings under one's own people and the infected in sight, and a soft light around the infected, clearer around whoever the pointer is at.
func _rings_and_edge(dt: float) -> void:
	var figures := {}
	if quick:
		figures = _ringed()
	for id in [view.me.id] + view.seen.keys() if not quick else []:
		if not body.men.has(id):
			continue
		var e: Dictionary = view.seen.get(id, view.me)
		var at := _where(id)
		figures[id] = {"live": true, "kind": e.get("kind", "hero"), "state": e.get("state", ""), "doubt": e.get("doubt", false),
			"fb": body.facing(id), "fig": {"position": body.ground(at)}}
	_through_walls(rings.frame(dt, figures, view.me.id, body.facing(view.me.id)), figures)
	var all: Dictionary = rings.foes(dt, figures, view)
	if crowd != null:
		crowd.auras(all, EDGES.infected)
	var who: String = over.get("id", "") if over.get("type", "") in EDGES and figures.has(over.get("id", "")) else ""
	if who == _edged_who:
		return
	_edge_off()
	_edged_who = who
	if crowd != null and who != "":
		crowd.edge(who, EDGES[over.type])
	var s = body.men[who].body_of() if who != "" and names.can("copies") else null
	if s == null or not is_instance_valid(s.skeleton()):
		return
	lib.of("body_yard/shaders").light(_edge, EDGES[over.type], 1.0)
	for m in s.skeleton().find_children("*", "MeshInstance3D", true, false):
		if m.is_visible_in_tree() and m.mesh != null:
			_edged.append([m, m.material_overlay])
			m.material_overlay = _edge


## The same as is made anew above, but only what moves is asked for in every picture. How an infected is turned nobody wants to know.
func _ringed() -> Dictionary:
	if not is_same(view, _figures_of):
		_figures_of = view
		var old := _figures
		_figures = {}
		for id in [view.me.id] + view.seen.keys():
			var e: Dictionary = view.seen.get(id, view.me)
			var f = old.get(id)
			if f == null:
				f = {"live": true, "kind": "", "state": "", "doubt": false, "fb": 0.0, "fig": {"position": Vector3.ZERO}}
			f.kind = e.get("kind", "hero")
			f.state = e.get("state", "")
			f.doubt = e.get("doubt", false)
			_figures[id] = f
	_look_at_feet()
	var gone := []
	for id in _figures:
		if not body.men.has(id):
			gone.append(id)
			continue
		var f: Dictionary = _figures[id]
		if f.kind != "infected":
			f.fb = body.facing(id)
		var foot = _feet.get(id)
		f.fig.position = foot if foot != null else body.ground(_where(id))
	if gone.is_empty():
		return _figures
	var out := _figures.duplicate()
	for id in gone:
		out.erase(id)
	return out


## Whoever the player leads shines through walls: figures of ours by themselves, soldiers of the game with the same paint.
func _through_walls(led: Dictionary, figures: Dictionary) -> void:
	if crowd != null:
		crowd.behind(led)
	for id in _shining.keys():
		if not led.has(id) or not body.men.has(id) or body.men[id].body_of() != _shining[id].man:
			_shine_off(id)
	if not names.can("copies"):
		return
	for id in led:
		var s = body.men[id].body_of()
		if s == null or not is_instance_valid(s.skeleton()):
			continue
		if not _shining.has(id):
			_shining[id] = {"man": s, "paint": lib.of("body_yard/shaders").behind(), "on": [], "next": 0.0}
		var o: Dictionary = _shining[id]
		o.next -= get_process_delta_time()
		if o.next <= 0.0:				# he may have picked something up
			o.next = 1.0
			for m in s.skeleton().find_children("*", "MeshInstance3D", true, false):
				if m.mesh != null and m.material_overlay == null:
					m.material_overlay = o.paint
					o.on.append(m)
		lib.of("body_yard/shaders").shine(o.paint, led[id], led[id].a, figures[id].fig.position, body.men[id].is_lying())


func _shine_off(id: String) -> void:
	for m in _shining[id].on:
		if is_instance_valid(m) and m.material_overlay == _shining[id].paint:
			m.material_overlay = null
	_shining.erase(id)


func _edge_off() -> void:
	for e in _edged:
		if is_instance_valid(e[0]) and e[0].material_overlay == _edge:
			e[0].material_overlay = e[1]
	if crowd != null and _edged_who != "":
		crowd.edge(_edged_who, Color.TRANSPARENT)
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


## Metres from the middle of the picture to the farthest corner on the ground, with the camera as high as it goes.
func reach() -> float:
	var camera: Camera3D = game.camera
	var win := camera.get_viewport().get_visible_rect().size
	var far := 0.0
	for c in [Vector2.ZERO, Vector2(win.x, 0.0), Vector2(0.0, win.y), win]:
		var hit = Plane(Vector3.UP, body.ground(_focus).y).intersects_ray(camera.project_ray_origin(c), camera.project_ray_normal(c))
		far = maxf(far, _focus.distance_to(body.flat(hit)) if hit != null else INF)
	return minf(far * lib.of("screen/steer").FARTHEST / zoom, 400.0)


## A way in the window (right, down) as one on the ground, however the camera is turned.
func from_screen(there: Vector2) -> Vector2:
	return there.rotated(-yaw)


## The camera is free and wants to be there.
func go_to(at: Vector2) -> void:
	follows = ""
	var s: Array = scene.size
	spot = at.clamp(Vector2(s[0], s[1]), Vector2(s[2], s[3]))


## Where the camera looks, in the scene's own places. INF before the first picture.
func middle() -> Vector2:
	return _focus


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
	var kept = view.me.get("watches")
	if kept is Array or kept is Vector2:
		lib.of("body_yard/signs").eye(self, on(Vector2(kept[0], kept[1])), _tall() * 0.36)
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
				_ring(m[1], m[4] * (1.0 - 0.5 * share), c, 2.0)
			"blood":
				_ring(m[1], m[4] * share, c, 4.0)


func _ring(at: Vector2, wide: float, c: Color, thick: float, from := 0.0, to := TAU) -> void:
	var line := PackedVector2Array()
	for i in 33:
		line.append(on(at + Vector2.from_angle(lerpf(from, to, i / 32.0)) * wide))
	lib.of("body_yard/kit").soft_line(self, line, c, thick * 1.3)


# --- The window and the ground -----------------------------------------------------------------

func on(at: Vector2, high := 0.08) -> Vector2:
	return game.camera.unproject_position(body.ground(at, high))


## Where a thing, door, spot or person is in the window. INF: it isn't known or outside of the picture.
func on_screen(id: String) -> Vector2:
	var at := Vector2.INF
	var high := 0.6
	if view.has("me") and id == view.me.id:
		at = me
		high = 1.0
	else:
		for e in _offers():
			if e.id == id:
				at = e.at
				high = e.high
		if at == Vector2.INF and crowd != null:
			for x in crowd.to_point_at():
				if x.id == id:
					at = x.at
		if at == Vector2.INF and view.get("seen", {}).has(id):
			at = _where(id) if body.men.has(id) else _v(view.seen[id].at)
	if at == Vector2.INF or game.camera.is_position_behind(body.ground(at, high)):
		return Vector2.INF
	var there := on(at, high)
	return there if Rect2(Vector2.ZERO, size).has_point(there) else Vector2.INF


## What a window in the picture should leave free: [Rect2, how bad it is to cover it].
func busy_places() -> Array:
	var out := []
	var all := {}
	if view.has("me"):
		all[view.me.id] = [me, 3.0]
	for id in view.get("seen", {}):
		if view.seen[id].kind in ["infected", "hero", "person"] and view.seen[id].get("state", "") != "dead":
			all[id] = [_v(view.seen[id].at), 4.0]
	for id in all:
		var p: Vector3 = body.ground(all[id][0], 0.0)
		if not game.camera.is_position_behind(p):
			out.append([Rect2(on(all[id][0], 0.0) if not quick else game.camera.unproject_position(p), Vector2.ZERO).expand(on(all[id][0], 1.8)).grow(size.y * 0.018), all[id][1]])
	return out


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
		if done and x.kind in ["search", "tin"]:
			continue
		if x.kind == "tin":
			out.append(_kinds_of.tin(id, _v(x.at), str(x.label), view))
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
		if e.type == "spot" and _kinds_of.is_named(e.at, view.me.get("signs", [])):
			continue
		var is_over: bool = over.get("id", "") == e.id
		var far: float = me.distance_to(e.at)
		var seen: bool = sight == null or sight.has(e.at, 0.9)
		if e.calm or far > e.get("near", NEAR) and not is_over or e.type == "door" and not seen and not is_over:
			continue
		_signs.append([on(e.at, e.high + 0.3), "sign_%s_%s" % [e.sign, "pointed" if is_over else ("seen" if seen else "remembered")], 1.0, e.id])
	_signs.sort_custom(func(a, b): return a[0].y > b[0].y)
	for i in _signs.size():
		for j in i:
			if absf(_signs[i][0].x - _signs[j][0].x) < _tall() * 0.8 and absf(_signs[i][0].y - _signs[j][0].y) < _tall() * 0.95:
				_signs[i][0].y = _signs[j][0].y - _tall() * 0.95


## How far a point of the window is from a body as it is drawn: 0 on it. A small one far away stays as wide as a hand can hit.
func _off_body(where: Vector2, feet: Vector2, head: Vector2, wide := 0.28) -> float:
	var half := maxf(size.y / zoom * wide, 16.0 - GRIP * maxf(size.y / 1080.0, 0.6))
	return maxf(0.0, where.distance_to(Geometry2D.get_closest_point_to_segment(where, feet, head)) - half)


## What the pointer is at and what a click there would do, as body_yard/picture.gd gives it:
##   {"type": infected | hero | spot | thing | door | "", "id", "at", "label", "say", "verb", "why"}
func pick(where: Vector2) -> Dictionary:
	if view.is_empty():
		return {}
	var s := maxf(size.y / 1080.0, 0.6)
	var best := {}
	var least := INF
	# only what is lit is meant: a thing with a little room around it, or the sign that stands above it
	for e in _offers():
		var off := minf(where.distance_to(on(e.at, e.high * 0.5)), where.distance_to(on(e.at)))
		for x in _signs:
			if x[3] == e.id and Rect2(x[0] - Vector2(_tall() * 0.45, _tall() * 0.95), Vector2(_tall() * 0.9, _tall())).has_point(where):
				off = minf(off, 4.0 * s)
		if off < (14.0 if e.calm else 24.0) * s and off < least:
			least = off
			best = e
	var rough := Rough.new()
	if quick:
		_look_at_feet()
		rough.aim(game.camera, where, maxf(GRIP * s, 1.0) + maxf(size.y / zoom * 0.8, 16.0))
	for id in view.seen:
		var e: Dictionary = view.seen[id]
		if quick:
			var foot = _feet.get(id)
			if foot != null and rough.is_off(foot):
				continue
		if id == view.me.id or not (e.kind in ["infected", "hero"] or _is_against(e)) or not body.men.has(id) or e.kind == "infected" and e.state == "dead" and not e.get("doubt", false):
			continue
		var at := _where(id)
		var off := _off_body(where, on(at, 0.0), on(at, 0.5 if body.men[id].is_lying() else 1.8))
		if off < GRIP * s and off < least:
			least = off
			best = _at_somebody(id, e, at)
	if crowd != null:
		for x in crowd.to_point_at(rough if quick else null):
			var off := _off_body(where, on(x.at, 0.0), on(x.at, x.high), 0.8 if x.type == "car" else 0.28)
			if off < GRIP * s and off < least:
				least = off
				best = x if x.type != "infected" else _at_somebody(x.id, view.seen[x.id], x.at) if view.seen.has(x.id) else {}
	if not best.is_empty():
		return best
	var at := ground_at(where)
	best = {"type": "", "id": "", "at": at, "label": "", "say": "", "verb": "go", "why": ""}
	if _is_no_way(at):
		best.merge({"verb": "no", "why": "No way", "say": "No way"}, true)
	return best


## Whether somebody stands surely too far from the pointer to be meant, without asking the camera about each of hundreds: from the
## line that goes from the camera through the pointer, 2 metres and as much as `points` of the window are at their distance.
class Rough:
	var _from := Vector3.ZERO
	var _way := Vector3.FORWARD
	var _eye := Vector3.ZERO
	var _front := Vector3.FORWARD
	var _least := 0.0
	var _more := 0.0

	func aim(camera: Camera3D, where: Vector2, points: float) -> void:
		_from = camera.project_ray_origin(where)
		_way = camera.project_ray_normal(where)
		_eye = camera.global_position
		_front = -camera.global_basis.z.normalized()
		var wide := []           # metres of a point of the window, 1 and 11 metres before the camera
		for far in [1.0, 11.0]:
			var here := camera.project_position(where, far)
			wide.append(maxf(here.distance_to(camera.project_position(where + Vector2(1, 0), far)), here.distance_to(camera.project_position(where + Vector2(0, 1), far))))
		_more = (wide[1] - wide[0]) / 10.0 * points
		_least = 2.0 + wide[0] * points - _more

	func is_off(foot: Vector3) -> bool:
		var d := foot - _eye
		var far := _least + _more * (maxf(d.dot(_front), 0.0) + 2.0)
		return (foot - _from).cross(_way).length_squared() > far * far


## A soldier who turned against the players: a click on them attacks, as on an infected.
static func _is_against(e: Dictionary) -> bool:
	return e.kind == "person" and e.get("look", {}).get("side", "") == "against" and e.get("state", "") != "dead"


func _at_somebody(id: String, e: Dictionary, at: Vector2) -> Dictionary:
	var hit := {"type": e.kind, "id": id, "at": at, "label": "", "say": "", "verb": "go", "why": ""}
	if e.kind == "infected" or _is_against(e):
		hit.type = "infected"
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
