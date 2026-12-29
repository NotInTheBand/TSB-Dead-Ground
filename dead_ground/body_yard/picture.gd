extends Node3D
## The 3D picture of one player's view. Everything here comes from the view and the news, never from the rules or the
## ground directly, so it can't show what this person may not know.
##   setup(lib, scene, settings)   show_view(view, sees)   news(list)   frame(dt, share)

const PITCH := deg_to_rad(52.0)
const ME := Color("#6fb0ff")
const APART := 1.14			# metres between whoever holds and whoever is held. The rules have them nearer
const MARKS := [Color("#e8955a"), Color("#6cc5b0"), Color("#b79be8")]		# friends, as on the card

var lib
var scene := {}
var settings := {}
var town
var sight
var streets				# body_yard/streets.gd: the houses of a city that come and go. Only in a scene with a "land"
var night				# body_yard/night.gd, or null in scenes by day
var effects
var voices			# set by yard.gd, lies over the picture
var sounds
var signs			# body_yard/signs.gd: what is worth a click
var way				# body_yard/way.gd: where the open goal is
var over := {}		# what the pointer is at, as pick() gave it. Whoever steers sets it in every picture
var reach := Callable()	# (Vector2) -> Vector2: the nearest place one can get to. Without it nothing is "not possible"
var shots			# set by yard.gd: who shoots, from where and at whom (shots.gd)
var marks			# set by yard.gd: where noises came from, around one's own person
var camera: Camera3D
var rings				# body_yard/rings.gd: who is one's own, and who of them is chosen
var view := {}
var me_id := ""

var focus := Vector2.ZERO
var yaw := 0.0			# how far the camera is turned to the left. 0: north is up. Set by yard.gd, as the next three
var follows := "me"		# whom the camera follows: "me", an id, or "" while it is free
var spot := Vector2.ZERO	# where a free camera wants to be
var pan := Vector2.ZERO	# beside that, only for tools that take pictures
var zoom := 34.0
var lead := Vector2.ZERO
var bottom := 0.0		# where the card begins, in the window

var _memory
var _warms := true			# people are still read from the disk, one kind in each picture
var _figures := {}		# id -> {fig, a, b, fa, fb, live}
var _leaving := []
var _grips				# body_yard/grips.gd: who holds whom
var _tracks				# body_yard/tracks.gd
var _held := {}			# id of whoever is held: [ids of those who hold them]
var _things := {}		# id -> node
var _me := {"a": Vector2.ZERO, "b": Vector2.ZERO, "fa": 0.0, "fb": 0.0}
var _sight := {"wide": 1.75, "far": 32.0, "near": 3.0}
var _eyes := {}			# who else sees for this player: id -> {a, b, fa, fb, wide, far, near}
var _time := 0.0
var _shake := 0.0
var _first := true
var _env: Environment
var _haze := 0.55


func setup(new_lib, new_scene: Dictionary, new_settings: Dictionary) -> void:
	lib = new_lib
	scene = new_scene
	settings = new_settings
	var good: bool = settings.get("quality", 1) > 0
	_light(good)
	town = lib.of("body_yard/towns" if scene.has("land") else "body_yard/town").new()
	add_child(town)
	town.setup(lib, scene, good)
	sight = lib.of("body_yard/sight").new()
	sight.setup(scene, self, _haze)
	if scene.has("land") and town.streets != null:
		streets = town.streets
		streets.sight = sight
	if scene.get("light", {}).get("night", false):
		night = lib.of("body_yard/night").new()
		night.setup(self, scene, sight, lib.of("body_yard/kit"), lib.json("data/numbers").night)
		night.panes = town.panes
		sight.night = night
	effects = lib.of("body_yard/effects").new()
	add_child(effects)
	effects.setup(lib)
	# in the window, below everything that yard.gd lays over it
	var flat := CanvasLayer.new()
	flat.layer = 0
	add_child(flat)
	signs = lib.of("body_yard/signs").new()
	flat.add_child(signs)
	signs.setup(lib, self, scene)
	way = lib.of("body_yard/way").new()
	flat.add_child(way)
	way.setup(lib)
	effects.on_click = signs.blink
	_grips = lib.of("body_yard/grips").new()
	add_child(_grips)
	_grips.setup(lib)
	_tracks = lib.of("body_yard/tracks").new()
	add_child(_tracks)
	_tracks.setup(0.12 if scene.has("land") else 0.006 + 0.004 * scene.get("ground", []).size())		# above all plates of the ground
	if scene.has("land"):
		town.changed = _land
		town.all_at_once(_v(scene.start[0]))
	_memory = lib.of("rules/memory").new()
	camera = Camera3D.new()
	camera.fov = 35.0
	camera.near = 1.0
	camera.far = 220.0
	add_child(camera)
	camera.current = true
	if good:
		var over := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		over.mesh = q
		over.extra_cull_margin = 16000.0
		over.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := ShaderMaterial.new()
		paint.shader = load("res://dead_ground/body_yard/shaders/unsharp.gdshader")
		paint.render_priority = -20		# before everything that is see-through: rings, breath
		over.material_override = paint
		camera.add_child(over)
		over.position.z = -2.0
	rings = lib.of("body_yard/rings").new()
	rings.lib = lib
	add_child(rings)


## A place of the land came or went: other walls, lights and things. Only for a scene with a "land" (docs/FAR.md).
func _land(now: Dictionary) -> void:
	sight.land(now)
	if night != null:
		night.land(self, now, lib.of("body_yard/kit"))
	signs.land(now)


func _light(good: bool) -> void:
	var dark: float = scene.get("light", {}).get("dark", 0.4)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.03, 0.038, 0.047)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#c3ccd8")
	_env.ambient_light_energy = lerpf(1.0, 0.44, dark)
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.1
	_env.tonemap_white = 2.2
	_env.glow_enabled = good
	_env.glow_intensity = 0.45
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.25
	_env.ssao_enabled = good
	_env.ssao_radius = 1.1
	_env.ssao_intensity = 1.7
	_env.ssao_power = 1.3
	# OpenGL works contrast out before the picture is made lighter for the screen, and shade would turn black
	_env.adjustment_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_env.adjustment_contrast = 1.05
	_env.adjustment_saturation = 1.06
	var w := WorldEnvironment.new()
	w.environment = _env
	add_child(w)
	# A covered sky: light from everywhere, a little more from the upper left, and nothing throws a shadow. So whatever is
	# dark in the picture is out of sight.
	for how in [[Vector3(-6, 8.5, -3.0), Color("#d5dbe4"), lerpf(0.95, 0.5, dark)], [Vector3(5, 7.0, 6.0), Color("#b9c4d3"), lerpf(0.4, 0.2, dark)]]:
		var sky := DirectionalLight3D.new()
		sky.look_at_from_position(how[0], Vector3.ZERO)
		sky.light_color = how[1]
		sky.light_energy = how[2]
		sky.light_specular = 0.2
		sky.shadow_enabled = false
		add_child(sky)


# ------------------------------------------------------------------ twenty times a second

func show_view(v: Dictionary, sees := Callable()) -> void:
	view = v
	var me: Dictionary = v.me
	me_id = me.id
	var at := _v(me.at)
	var jump: bool = _first or at.distance_to(_me.b) > 3.0
	_me.a = at if jump else _me.b
	_me.b = at
	_me.fa = float(me.facing) if jump else _me.fb
	_me.fb = float(me.facing)
	if jump:
		if _first or follows in ["me", me_id]:
			focus = at
		if _first:
			spot = at
		_sight = {"wide": me.sight.wide, "far": me.sight.far, "near": me.sight.near}
	_take_eyes(v.get("eyes", []))
	for id in v.get("doors", {}):
		var d: Dictionary = v.doors[id]
		town.door(id, d.get("open", false) or d.get("broken", false), _first)
		sight.door(id, d.get("open", false) or d.get("broken", false))
	if me.has("post"):
		town.post(me.post)
	_memory.keep(v, sees)
	var now: Dictionary = v.seen.duplicate()
	now[me.id] = {"kind": "hero", "look": {"role": me.role, "weapon": me.weapon.id if me.get("hands", "") == "" else "hands", "holds": me.get("hands", ""), "pack": me.pack.thing if me.get("pack") != null else "", "vest": me.vest.thing if me.get("vest") != null else ""}, "at": me.at, "facing": me.facing, "act": me.act, "state": me.state, "snow": me.get("snow", 0.0), "mine": true}
	var old: Dictionary = _memory.stale()
	for id in now:
		_show(id, now[id])
	for id in _figures.keys():
		if now.has(id):
			continue
		var f: Dictionary = _figures[id]
		if old.has(id):
			f.live = false
			f.a = f.b
			f.fa = f.fb
			f.fig.shade(true)
		else:
			f.fig.fade_out()
			_leaving.append(f.fig)
			_figures.erase(id)
	_lay_things(v.get("things", {}))
	var open: Dictionary = v.get("spots", {}).get(me.boot.id, {}) if me.get("boot") != null else {}
	town.boot(Vector2(open.at[0], open.at[1]) if not open.is_empty() else Vector2.INF)
	for id in v.get("spots", {}):
		if v.spots[id].get("searched", false) and town.goes.has(id):
			town.goes[id].visible = false		# it was the thing itself that stood there
	signs.take(v)
	way.take(v)
	_open_houses(now)
	_find_grips()
	_first = false


## The view doesn't say who holds whom, only who holds and who is held. The nearest two belong together.
func _find_grips() -> void:
	_held = {}
	for id in _figures:
		var f: Dictionary = _figures[id]
		var whom := ""
		if f.live and f.kind == "infected" and f.fig.movement == "grab":
			var least := 1.7
			for o in _figures:
				var g: Dictionary = _figures[o]
				if g.live and g.state in ["grabbed", "held"] and g.b.distance_to(f.b) < least:
					least = g.b.distance_to(f.b)
					whom = o
		f.whom = whom
		if whom != "":
			_held[whom] = _held.get(whom, []) + [id]
	for id in _figures:
		var f: Dictionary = _figures[id]
		if f.live and f.kind != "car":
			f.fig.edge(_grips.HOLDS if f.whom != "" else (_edge_of(id, f) if _held.has(id) else _pointed(id, f)))
	for id in _held:
		# several who hold the same one stand around them and not in each other
		var at: Vector2 = _figures[id].b
		var all: Array = _held[id]
		for i in all.size():
			var f: Dictionary = _figures[all[i]]
			f.way = (f.b - at).angle() if f.b.distance_to(at) > 0.05 else f.fb + PI
			for j in i:
				var off := angle_difference(_figures[all[j]].way, f.way)
				if absf(off) < 1.25:
					f.way = _figures[all[j]].way + (1.25 if off >= 0.0 else -1.25)


## Whoever the pointer is at gets an edge, too: warm for an infected, pale for everybody else.
func _pointed(id: String, f: Dictionary) -> Color:
	if over.get("id", "") != id:
		return Color.TRANSPARENT
	return Color("#FF7A5C") if f.kind == "infected" else Color("#8CC4FF")


## The edge of whoever is held: one's own blue, a friend's colour as on the card, pale for everybody else.
func _edge_of(id: String, f: Dictionary) -> Color:
	if id == me_id:
		return ME
	for i in view.get("friends", []).size():
		if view.friends[i].id == id:
			return MARKS[i % MARKS.size()]
	return Color("#f2ead0")


## Everybody else who sees for this player. The first entry is one's own person, who is drawn from `me`.
func _take_eyes(list: Array) -> void:
	var now := {}
	for e in list.slice(1):
		var at := Vector2(e.x, e.z)
		var was: Dictionary = _eyes.get(e.who, {})
		var jump: bool = was.is_empty() or at.distance_to(was.b) > 3.0
		now[e.who] = {"a": at if jump else was.b, "b": at, "fa": float(e.look) if jump else was.fb, "fb": float(e.look),
			"wide": e.width if jump else was.wide, "far": e.far if jump else was.far, "near": e.ear, "to": [e.width, e.far]}
	_eyes = now


func _show(id: String, e: Dictionary) -> void:
	var at := _v(e.at)
	if _figures.has(id):
		var f: Dictionary = _figures[id]
		if at.distance_to(f.b) > (0.7 if not f.live else 2.5):
			# seen again somewhere else: the copy goes, and they are where they are
			f.fig.fade_out()
			_leaving.append(f.fig)
			_figures.erase(id)
		elif e.kind in ["hero", "person"] and lib.of("body_yard/figure").wears(f.fig.look) != lib.of("body_yard/figure").wears(e.get("look", {})):
			# a backpack or a vest went on or off: the same person in another body, at the same place
			var old: Dictionary = f.duplicate()
			f.fig.queue_free()
			_figures.erase(id)
			_make_figure(id, e, at)
			_figures[id].merge({"a": old.a, "b": old.b, "fa": old.fa, "fb": old.fb, "live": old.live, "state": old.state}, true)
			if old.has("snow"):
				_figures[id].snow = old.snow
	if not _figures.has(id):
		_make_figure(id, e, at)
	_show_on(id, e, at)


func _make_figure(id: String, e: Dictionary, at: Vector2) -> void:
	var fig = lib.of("body_yard/car" if e.kind == "car" else "body_yard/figure").new()
	var look: Dictionary = e.get("look", {}).duplicate()
	if e.kind == "car":
		fig.night = night != null
		for c in scene.get("cars", []):		# one that is still where the scene put it has stood there for days
			if c.id == id and _v(c.at).distance_to(at) < 0.3 and not e.get("engine", false):
				look.stood = true
				look.bonnet = c.get("needs", "") != ""
	fig.setup(lib, id, e.get("type", e.kind), look)
	add_child(fig)
	_figures[id] = {"fig": fig, "a": at, "b": at, "fa": float(e.facing), "fb": float(e.facing), "live": true, "fresh": true, "whom": "", "kind": e.kind, "state": ""}
	fig.stand_at(at, e.facing)


func _show_on(id: String, e: Dictionary, at: Vector2) -> void:
	var f: Dictionary = _figures[id]
	var comes: bool = f.fresh or not f.live
	f.fresh = false
	if not f.live:
		f.live = true
		f.fig.shade(false)
		f.fig.jump()
		f.a = at
		f.fa = float(e.facing)
	else:
		f.a = f.b
		f.fa = f.fb
	f.b = at
	f.fb = float(e.facing)
	f.kind = e.kind
	f.torch = e.get("look", {}).get("torch", false) == true and f.state != "dead"
	f.fig.act("grabbed" if e.get("state", "") in ["grabbed", "held"] else e.get("act", "stand"))
	if comes and e.kind != "car":
		f.fig.settle()
	f.state = e.get("state", "")
	if e.kind != "car":
		# until the rules say how much lies on somebody: all of it on whoever has not moved, and it falls off with the first steps
		var still: bool = e.kind == "infected" and f.state in ["stand", "lying", ""]
		var most: float = e.get("snow", 0.9 if still and not _is_in(at) else 0.0)
		f.snow = most if e.has("snow") or not f.has("snow") else move_toward(f.snow, most, 0.02)
		f.fig.snowed(f.snow)
	f.doubt = e.get("doubt", false)
	if e.kind == "car":
		f.fig.show_state(e)
		f.car = {"players": e.get("players", false), "name": e.get("name", "Car"), "lacks": e.get("lacks", false)}
	if e.kind in ["hero", "person"]:
		# a soldier has a rifle, unless the look says something else, such as "hands" for a cook
		var worn: Dictionary = e.get("look", {})
		var arms: bool = e.kind == "person" and str(worn.get("clothes", "")).begins_with("soldier")
		f.fig.hold(_in_hand(worn.get("weapon", "rifle" if arms else "")))
		f.fig.sling(str(worn.get("slung", "")))
		f.fig.carry(str(worn.get("holds", "")))
	if e.kind in ["hero", "person"]:
		f.fig.carry_torch(f.torch)


func _in_hand(id) -> String:
	return "" if id == null or id == "hands" else str(id)


func _open_houses(seen: Dictionary) -> void:
	var people := [_me.b]
	for id in seen:
		if seen[id].get("state", "") != "dead":
			people.append(_v(seen[id].at))
	town.open_for(people, tan(PITCH), Vector2(0, 1).rotated(-yaw), lib.of("body_yard/town").ahead(_me.b, _me.fb))
	town.put_out(view.me.get("lamps_out", []))


func _lay_things(list: Dictionary) -> void:
	for id in _things.keys():
		if not list.has(id):
			_things[id].queue_free()
			_things.erase(id)
	for id in list:
		if not _things.has(id):
			_things[id] = lib.of("body_yard/lying").make(lib, self, id, list[id])


# ------------------------------------------------------------------ news

func news(list: Array) -> void:
	for n in list:
		match n.kind:
			"say":
				if n.get("how", "near") in ["near", "typed", "shout"] and n.has("at") and voices != null:
					voices.say(str(n.get("who", "")), str(n.get("name", "")), str(n.text), _v(n.at), float(n.get("off", 0.0)), float(n.get("seconds", 4.0)), str(n.get("under", "")), n.get("answers", false) == true)
				if marks != null and n.has("at") and float(n.get("off", 0.0)) > 0.0:
					marks.heard("say", _v(n.at), n.off, 0.6)
			"noise":
				if marks != null:
					marks.heard(n.what, _v(n.at), n.get("off", 0.0), n.get("loud", 0.5))
				sounds.moment(n.what, _v(n.at), n.get("loud", 0.5))
			"own":
				if marks != null and marks.on:
					marks.own(n.what, _v(n.at), n.far)
			"shot":
				var a := _v(n.from)
				var b := _v(n.to)
				var to := Vector3(b.x, 1.2, b.y)
				var from := Vector3(a.x, 1.35, a.y)
				var who: String = n.get("who", "")
				if not _figures.has(who):
					who = _near(a)
				if who != "" and _figures[who].live and _figures[who].kind != "car":
					_figures[who].fig.fires()
					from = _figures[who].fig.muzzle(to)
					if who == me_id:
						_shake = maxf(_shake, 0.3)
				if shots != null:
					shots.shot(n, from, to, Vector3(a.x, 0.0, a.y), n.get("who", who) == me_id)
				sounds.moment("shot", a)
			"flash":
				if shots != null:
					shots.flash(Vector3(n.at[0], 1.35, n.at[1]))
			"hit":
				var at := _v(n.get("at", [_me.b.x, _me.b.y]))
				effects.burst(Vector3(at.x, 1.2, at.y), Color("#4a231b"), 6, 1.4)
				if n.get("who", "") == me_id:
					_shake = 1.0
				if _figures.has(n.get("who", "")):
					var f: Dictionary = _figures[n.who]
					f.fig.act("hit", 0.0)
					f.fig.flash(_figures[n.by].b if _figures.has(n.get("by", "")) else Vector2.INF)
					# pushed back for a moment, in the picture only
					var from: Vector2 = _figures[n.by].b if _figures.has(n.get("by", "")) else at - Vector2.from_angle(f.fb)
					f.push = (f.b - from).normalized() * (0.42 if f.kind == "infected" else 0.15)
				if n.get("by", "") == me_id:
					_shake = maxf(_shake, 0.45)
				sounds.moment("hit", at)
			"tracks":
				_tracks.told(n, _time)
			"blood":
				effects.stain(_v(n.at))
			"break":
				var at := _v(n.at)
				effects.burst(Vector3(at.x, 0.8, at.y), Color("#8ea39f") if n.get("what", "") in ["glass", "bottle", "jar", "window"] else Color("#6a553f"), 14, 2.2)
				sounds.moment("glass", at)
			"throw":
				effects.thrown(_v(n.from), _v(n.to), lib.of("body_yard/lying").colour(n.get("thing", "")))
			"back":
				_back_at_the_stove()
			"down":
				if n.get("who", "") == me_id:
					_shake = 1.0
				sounds.moment("down")
			"up", "found":
				sounds.moment(n.kind)


## Everybody fell, and all is as it was at the last stove: nothing that was seen since counts any more.
func _back_at_the_stove() -> void:
	_memory.forget()
	for id in _figures:
		_figures[id].fig.queue_free()
	_figures.clear()
	_held.clear()
	effects.wipe()
	if voices != null:
		voices.wipe()
	if marks != null:
		marks.wipe()
	_first = true


func _near(at: Vector2) -> String:
	var best := ""
	var least := 1.6
	for id in _figures:
		if _figures[id].live and _figures[id].kind == "hero" and _figures[id].b.distance_to(at) < least:
			least = _figures[id].b.distance_to(at)
			best = id
	return best


# ------------------------------------------------------------------ every picture

## `share`: how far we are between the last two ticks, 0 to 1.
func frame(dt: float, share: float) -> void:
	if view.is_empty():
		return
	_time += dt
	RenderingServer.global_shader_parameter_set("clock", _time)
	var at: Vector2 = _me.a.lerp(_me.b, share)
	var facing: float = lerp_angle(_me.fa, _me.fb, share)
	var s: Dictionary = view.me.sight
	for k in ["wide", "far", "near"]:
		_sight[k] = lerpf(_sight[k], s[k], 1.0 - exp(-dt * 7.0))
	if view.me.state == "dead":
		_sight.far = 1.5
	_sight.most = _in_light(_sight.far, s.far)
	var others := []
	for e in _eyes.values():
		e.wide = lerpf(e.wide, e.to[0], 1.0 - exp(-dt * 7.0))
		e.far = lerpf(e.far, e.to[1], 1.0 - exp(-dt * 7.0))
		others.append({"at": e.a.lerp(e.b, share), "facing": lerp_angle(e.fa, e.fb, share), "wide": e.wide, "far": e.far, "near": e.near, "most": _in_light(e.far, e.to[1])})
	sight.look(at, facing, _sight, _haze, others)
	var places := {}
	var names := {}
	for id in _figures:
		var f: Dictionary = _figures[id]
		if f.live:
			var looks := lerp_angle(f.fa, f.fb, share)
			# whoever is held is turned to whoever holds them, however they looked before. Their sight stays as it is
			var pull := move_toward(f.get("pull", 0.0), 1.0 if f.whom != "" or _held.has(id) else 0.0, dt * 5.0)
			f.pull = pull
			if f.whom != "":
				f.turned = f.way + PI
			elif _held.has(id):
				f.turned = _figures[_held[id][0]].way
			if pull > 0.0 and f.has("turned"):
				looks = lerp_angle(looks, f.turned, pull)
			if f.has("push"):
				f.push *= exp(-dt * 7.0)
				if f.push.length() < 0.01:
					f.erase("push")
			f.fig.stand_at(_beside(f, share), looks)
			f.fig.position.y = 0.09 if _is_in(f.b) else 0.0
			places[id] = f.fig.top()
		f.fig.frame(dt)
		if f.live and f.kind in ["hero", "person"] and f.fig.breathes(dt) and not _is_in(f.b):
			effects.breath(f.fig.mouth(), Vector2.from_angle(f.fb))
		if f.kind == "hero" and id != me_id:
			for i in view.get("friends", []).size():
				if view.friends[i].id == id:
					names[id] = {"text": view.friends[i].name, "at": f.fig.top() + Vector3(0, 0.25, 0), "strong": 1.0 if f.live else 0.45}
	for f in _leaving.duplicate():
		f.frame(dt)
		if f.is_gone():
			f.queue_free()
			_leaving.erase(f)
	var led: Dictionary = rings.frame(dt, _figures, me_id, facing)
	for id in _figures:
		if _figures[id].kind != "car" and _figures[id].kind != "infected":
			_figures[id].fig.behind(led.get(id, Color.TRANSPARENT))
	var faint: Dictionary = rings.foes(dt, _figures, view)
	for id in _figures:
		if _figures[id].kind == "infected":
			_figures[id].fig.aura(faint.get(id, 0.0), Color("#FF7A5C"))
	var grips := []
	for id in _held:
		var f: Dictionary = _figures[id]
		grips.append({"held": id, "at": Vector2(f.fig.position.x, f.fig.position.z), "y": f.fig.position.y, "top": f.fig.top(), "name": names.has(id),
			"by": _held[id].map(func(n): return Vector2(_figures[n].fig.position.x, _figures[n].fig.position.z))})
	_grips.frame(dt, grips)
	if night != null:
		night.frame(dt, focus, view, _carried(at, facing))
	if scene.has("land"):
		town.focus = at if follows != "" else focus
	town.frame(dt, _time, sight)
	effects.frame(dt)
	_move_camera(dt, at)
	signs.frame(dt, camera, at, over)
	var win := get_viewport().get_visible_rect().size
	way.frame(dt, camera, at, Rect2(0, 0, win.x, bottom if bottom > 0.0 else win.y), voices.keep_off if voices != null else Rect2(), voices.window if voices != null else Rect2())
	if shots != null:
		shots.frame(dt, camera, bottom)
	if marks != null:
		marks.frame(dt, camera, at, 0.4 if view.me.state == "down" else 1.0)
	if voices != null:
		voices.frame(dt, camera, places, names, bottom if bottom > 0.0 else voices.size.y)


## Whoever holds on to somebody stands in them, as the rules have it. In the picture they need an arm's length.
func _beside(f: Dictionary, share: float) -> Vector2:
	var p: Vector2 = f.a.lerp(f.b, share) + f.get("push", Vector2.ZERO)
	if f.whom != "":
		var g: Dictionary = _figures[f.whom]
		f.beside = g.a.lerp(g.b, share) + Vector2.from_angle(f.way) * APART - p
	if f.pull > 0.0 and f.has("beside"):
		return p + f.beside * f.pull
	return p


## How far what lies in light is seen, by eyes that see so far without. As in rules/sight.gd.
func _in_light(far: float, without: float) -> float:
	return maxf(far, night.numbers.lit) if night != null and without >= night.numbers.far else far


## Torches and headlights, where the picture shows them.
func _carried(at: Vector2, facing: float) -> Array:
	var out: Array = shots.lights() if shots != null else []
	if view.me.conditions.has("torch") and view.me.state != "dead":
		out.append({"id": me_id, "kind": "torch", "at": at, "look": facing})
	for id in _figures:
		var f: Dictionary = _figures[id]
		if id == me_id or not f.live:
			continue
		var on := Vector2(f.fig.position.x, f.fig.position.z)
		if f.kind == "car" and f.fig.shines():
			out.append({"id": id, "kind": "beam", "at": on + Vector2.from_angle(f.fig.facing) * 2.4, "look": f.fig.facing})
		elif f.torch:
			out.append({"id": id, "kind": "torch", "at": on, "look": f.fig.facing})
	return out


func _is_in(p: Vector2) -> bool:
	for h in town.houses.values():
		if h.enter and h.rect.has_point(p):
			return true
	return false


func _move_camera(dt: float, at: Vector2) -> void:
	if _warms:
		_warms = lib.of("body_yard/figure").warm(lib)
	if follows in ["me", me_id]:
		spot = at
	elif follows != "" and _figures.has(follows) and _figures[follows].live:
		var p: Vector3 = _figures[follows].fig.position
		spot = Vector2(p.x, p.z)
	focus = focus.lerp(spot + pan + lead, 1.0 - exp(-dt * (6.0 if follows != "" else 14.0)))
	if night != null and view.is_empty():		# behind the first page
		night.frame(dt, focus, {"me": {"id": ""}}, [])
	var up := Vector3(0, sin(PITCH), cos(PITCH)).rotated(Vector3.UP, yaw) * zoom
	# the card covers the lower edge, so the middle of what is left is the middle
	var high := get_viewport().get_visible_rect().size.y
	var covered := clampf(high - bottom, 0.0, high * 0.4) if bottom > 0.0 else 0.0
	var low := focus + from_screen(Vector2(0, covered * 0.42 * zoom * 2.0 * tan(deg_to_rad(17.5)) / high / sin(PITCH)))
	camera.position = Vector3(low.x, 0.0, low.y) + up
	camera.rotation = Vector3(-PITCH, yaw, 0)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt * 3.2)
		if settings.get("shake", true):
			var q := _shake * _shake * 0.35
			camera.position += Vector3(sin(_time * 71.0), 0, cos(_time * 83.0)).rotated(Vector3.UP, yaw) * q
			camera.rotation.z = sin(_time * 61.0) * q * 0.03


## A way in the window (right, down) as one on the ground, however the camera is turned.
func from_screen(way: Vector2) -> Vector2:
	return way.rotated(-yaw)


## The camera is free and wants to be there.
func go_to(at: Vector2) -> void:
	follows = ""
	var s: Array = scene.size
	spot = at.clamp(Vector2(s[0], s[1]), Vector2(s[2], s[3]))


## The part of the ground that is in the picture above the card, for the small map.
func in_picture() -> PackedVector2Array:
	var win := get_viewport().get_visible_rect().size
	var low := bottom if bottom > 0.0 else win.y
	return PackedVector2Array([ground_at(Vector2.ZERO), ground_at(Vector2(win.x, 0)), ground_at(Vector2(win.x, low)), ground_at(Vector2(0, low))])


## Which of these is under the pointer, "" for none.
func own_at(on: Vector2, ids: Array) -> String:
	var best := ""
	var least := 1.0
	var px := get_viewport().get_visible_rect().size.y / (2.0 * tan(deg_to_rad(17.5)) * zoom)
	for id in ids:
		if _figures.has(id):
			var f = _figures[id].fig
			var d := on.distance_to(Geometry2D.get_closest_point_to_segment(on, camera.unproject_position(f.position), camera.unproject_position(f.top()))) / maxf(px * 0.7, 22.0)
			if d < least:
				least = d
				best = id
	return best


## Those of them who stand in a box drawn in the window.
func own_in(box: Rect2, ids: Array) -> Array:
	return ids.filter(func(id): return _figures.has(id) and box.intersects(Rect2(camera.unproject_position(_figures[id].fig.position), Vector2.ZERO).expand(camera.unproject_position(_figures[id].fig.top())).grow(4.0)))


## Where a thing, door, spot, person or car is in the window. INF: it isn't known or outside of the picture.
func on_screen(id: String) -> Vector2:
	var p := Vector3.INF
	if signs.grip_of(id) != Vector3.INF:
		p = signs.grip_of(id)
	elif _figures.has(id):
		p = _figures[id].fig.position + Vector3(0, 0.6, 0)
	elif view.get("spots", {}).has(id):
		p = Vector3(view.spots[id].at[0], 1.0, view.spots[id].at[1])
	elif view.get("things", {}).has(id):
		p = Vector3(view.things[id].at[0], 0.2, view.things[id].at[1])
	elif town.doors.has(id):
		p = Vector3(town.doors[id].at.x, 1.1, town.doors[id].at.y)
	if p == Vector3.INF or camera.is_position_behind(p):
		return Vector2.INF
	var on := camera.unproject_position(p)
	return on if get_viewport().get_visible_rect().has_point(on) else Vector2.INF


## Where words may not lie: on whoever one is, and on the infected in sight, dangers first of all.
func keep_clear() -> Dictionary:
	var out := {}
	for id in _figures:
		var f: Dictionary = _figures[id]
		if id == me_id or f.live and f.kind == "infected" and f.state != "dead":
			var low := camera.unproject_position(f.fig.position)
			out[id] = Rect2(low, Vector2.ZERO).expand(camera.unproject_position(f.fig.top())).grow(6.0)
	return out


## What a window in the picture should leave free: [Rect2, how bad it is to cover it].
func busy_places() -> Array:
	var out := []
	var high := get_viewport().get_visible_rect().size.y
	for id in _figures:
		var f: Dictionary = _figures[id]
		var low := camera.unproject_position(f.fig.position)
		var top := camera.unproject_position(f.fig.top())
		var r := Rect2(low, Vector2.ZERO).expand(top).grow(high * 0.016)
		if id == me_id:
			out.append([r.grow(high * 0.02), 3.0])
		elif f.live and f.state != "dead":
			out.append([r, 4.0 if f.kind != "car" else 1.0])
	return out


## Where the pointer meets the ground.
func ground_at(on: Vector2) -> Vector2:
	var o := camera.project_ray_origin(on)
	var d := camera.project_ray_normal(on)
	if d.y > -0.01:
		return focus
	var p := o + d * (-o.y / d.y)
	return Vector2(p.x, p.z)


## What the pointer is at and what a click there would do:
##   {"type": infected | hero | person | car | spot | thing | door | "", "id", "at", "label", "say", "verb", "why"}
## verb: take search open shut hit shoot help talk ride go no. `say` is the line beside the pointer, "" for none. `why`: one or
## two words, only with "no". Only what is known, the nearest in the window. {} before the first view.
func pick(on: Vector2) -> Dictionary:
	if view.is_empty():
		return {}
	var s := maxf(get_viewport().get_visible_rect().size.y / 1080.0, 0.6)
	var best: Dictionary = signs.find(on, camera)
	var least: float = best.off if not best.is_empty() else INF
	for id in _figures:
		var f: Dictionary = _figures[id]
		# a car that somebody could take stays one where it was last seen
		if id == me_id or not (f.live or f.kind == "car") or (f.kind == "infected" and f.state == "dead" and not f.doubt):
			continue
		if f.kind == "car" and not f.get("car", {}).get("players", false):
			continue
		var low: Vector3 = f.fig.position
		if camera.is_position_behind(low):
			continue
		var half := maxf(get_viewport().get_visible_rect().size.y / zoom * (0.8 if f.kind == "car" else 0.28), 16.0 - 14.0 * s)
		var off := maxf(0.0, on.distance_to(Geometry2D.get_closest_point_to_segment(on, camera.unproject_position(low), camera.unproject_position(f.fig.top()))) - half)
		if off < 14.0 * s and off < least:
			least = off
			best = _at_somebody(id, f)
	if not best.is_empty():
		return best
	var at := ground_at(on)
	best = {"type": "", "id": "", "at": at, "label": "", "say": "", "verb": "go", "why": ""}
	if reach.is_valid() and _is_plain(at) and (reach.call(at) as Vector2).distance_to(at) > 2.5:
		best.verb = "no"
		best.why = "No way"
		best.say = best.why
	return best


func _at_somebody(id: String, f: Dictionary) -> Dictionary:
	var e: Dictionary = view.get("seen", {}).get(id, {})
	var hit := {"type": f.kind, "id": id, "at": f.b, "label": "", "say": "", "verb": "go", "why": ""}
	var against: bool = e.get("look", {}).get("side", "") == "against" and f.state != "dead"		# whoever turned is one to aim at, too
	if against:
		hit.type = "infected"
	match "infected" if against else f.kind:
		"infected":
			var w: Dictionary = view.me.get("weapon", {})
			hit.verb = "shoot" if str(w.get("id", "")).begins_with("pistol") and int(w.get("rounds", 0)) > 0 else "hit"
		"hero":
			for o in view.get("friends", []):
				if o.id == id:
					hit.label = str(o.name)
			hit.verb = "help" if f.state == "down" else "go"
			hit.say = ("Help up: " if hit.verb == "help" else "") + hit.label
		"car":
			hit.label = str(f.car.name)
			hit.verb = "ride"
			hit.say = ("Something is missing: " if f.car.lacks else "Get in: ") + hit.label
		_:
			hit.label = str(e.get("name", ""))
			hit.say = hit.label		# one walks up to them. "talk" is for when the rules know a click for it
	return hit


## May the pointer say that nobody gets there? Only for what is plain to see: ground in sight, houses that nobody enters,
## and beyond the edge of the scene. Anything else would tell what lies in the dark.
func _is_plain(at: Vector2) -> bool:
	var z: Array = scene.get("size", [])
	if z.size() == 4 and not Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1]).has_point(at):
		return true
	for h in town.houses.values():
		if not h.enter and h.rect.has_point(at):
			return true
	return sight.has(at, 0.0)


func let_go() -> void:
	if night != null:
		night.let_go()
	sight.let_go()


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
