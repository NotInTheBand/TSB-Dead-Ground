extends Node3D
## Joins everything for one battle: the rules, the body in the game, one player's screen and what they do with keys and
## mouse. The same as body_yard/yard.gd is for the Yard. `let_go` gives everything back and may be called at any time.

const TICK := 0.05
const MOST_TICKS := 8        # in one picture. After a long halt the rest is left out

var lib
var box
var names
var body
var world
var match_                   # match.gd: what made both, and takes them down
var screen
var view_part                # view.gd
var sight
var ghosts
var lights                   # lights.gd: lamps, torches and headlights of the night
var beside                   # body_yard/beside.gd: the window with the verbs, or with what takes time, at its place in the world
var plates                   # body_yard/crew_screen.gd: what one carries, and signs at a post
var crowd                    # crowd.gd: people, infected and cars of our own, if the scene has them
var voices
var sounds                   # sounds.gd: what is heard, from where the own person stands
var memory
var scene := {}
var data := {}
var player := "p1"
var took := {"step": 0, "picture": 0}      # microseconds: what everybody in sight cost in the last step, and our whole part of the last picture. For whoever measures
var names_now := Callable()  # () -> {seat: name}: what this screen shows for "‹p2›"
var far := false             # a friend's computer. The host decides
var running := false
var paused := false
var leads := false           # we are far, but the battle is ours: it runs beside us, in a program of its own
var is_told := false         # whether the story knows how it ended
var view := {}

var _late := 0.0
var _over: CanvasLayer
var _shown := false
var _steps_shown := 0
var hand                     # screen/hand.gd: who is chosen, whom the camera follows, who gets an order
var steer                    # screen/steer.gd: mouse and keys on the picture
var less := false            # another one: one low line in place of the bar
var lessons := true          # a switch under F9 (main.gd)
var first                    # body_yard/first_minute.gd: one line at a time for whoever is new to it
var cursor                   # body_yard/pointer.gd
var stands := false          # Space: the battle stands still, and orders can be given
var _was_dead := false


## The old way, for a Box without companions: "" or why it can't be played, in a sentence for the player.
func begin(lib_, box_, about: Dictionary) -> String:
	var made = lib_.of("body_defilade/match").new()
	made.setup(lib_, box_)
	match_ = made
	lib = lib_
	var land: Dictionary = lib.json("data/scenes/" + str(about.data.get("scene", "")).validate_filename())
	if land.is_empty():
		return "The scene %s isn't there." % about.data.get("scene", "")
	land = made.land(land, about.data)
	if land.has("no"):
		return land.no
	made.first(about.seat)       # alone for now: only the one who plays
	var got = made.make(land, [{"id": player, "name": str(about.seats.get(about.seat, "Tolley")), "role": str(about.data.get("role", "driver"))}], int(about.data.get("seed", 1)), lib.of("together/box_link").level_of(lib.of("together/box_link").data_of(about)))
	if got is String:
		return got
	show_match(lib_, box_, made, about.data)
	return ""


## The screen over a match that stands. `shade`: what this player has seen so far, from a save.
func show_match(lib_, box_, made, data_: Dictionary, shade := {}) -> void:
	lib = lib_
	box = box_
	match_ = made
	data = data_
	names = made.names
	body = made.body
	world = made.world
	scene = made.scene
	far = body.far
	name = "Stage"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rest_fog(true)
	made.hush(true)
	memory = lib.of("rules/memory").new()
	if not shade.is_empty():
		memory.load_state(shade)
	_over = CanvasLayer.new()
	_over.layer = 20
	_over.visible = false
	add_child(_over)
	voices = lib.of("body_yard/voices").new()
	view_part = lib.of("body_defilade/view").new()
	_over.add_child(view_part)
	_over.add_child(voices)
	view_part.setup(lib, names, body, scene, voices, self)
	sight = lib.of("body_defilade/sight").new()
	sight.night = scene.get("light", {}).get("night", false) == true
	_dim(sight.night)
	sight.setup(self, lib, names, body, scene.size)
	sight.on = false
	if sight.night:
		lights = lib.of("body_defilade/lights").new()
		lights.setup(self, lib, body, sight, scene)
	if scene.has("land"):
		body.places_changed.connect(_places_changed)
		_places_changed(body._stands)
	ghosts = lib.of("body_defilade/ghosts").new()
	ghosts.night = sight.night
	ghosts.setup(self, lib, names, body)
	sounds = lib.of("body_defilade/sounds").new()
	add_child(sounds)
	sounds.setup(names)
	if body.own_people:
		crowd = lib.of("body_defilade/crowd").new()
		crowd.setup(self, lib, body)
		crowd.ready_for(scene)
		view_part.crowd = crowd
	beside = lib.of("body_yard/beside").new()
	_over.add_child(beside)
	screen = lib.of("screen/screen").new()
	_over.add_child(screen)
	screen.setup(lib)
	screen.set_scene(scene)
	screen.take_kept(shade.get("window"))
	screen.wished.connect(wish)
	voices.faces = screen.face_of
	voices.look = screen.look
	view_part.way.look = screen.look
	screen.map_pressed.connect(func(at: Vector2) -> void:
		hand.freed()
		view_part.go_to(at)
		_show_chosen())
	screen.own_pressed.connect(func(id: String, twice: bool, more: bool) -> void:
		if twice:
			hand.double(id)
		else:
			hand.click(id, more)
		_show_chosen())
	if scene.has("crew") or scene.has("defence"):
		plates = lib.of("body_yard/crew_screen").new()
		_over.add_child(plates)
		plates.look = screen.look
		plates.setup(lib, scene, lib.json("data/scenes/%s.words" % scene.get("id", "")))
		plates.on_ground = func(at: Vector2, high: float) -> Vector3: return body.ground(at, high)
	hand = lib.of("screen/hand").new()
	hand.begin(player)
	view_part.sight = sight
	first = lib.of("body_yard/first_minute").new()
	first.keys = screen.key_name
	first.look = screen.look
	voices.line = first
	_over.add_child(first)
	first.on = lessons
	screen.show_less(less)
	first.begin("", 0.0, scene)
	if first.begins_unchosen() and world.time < 5.0:
		hand.chosen = []
	_make_pointer()
	_look()
	running = true


func _make_pointer() -> void:
	var shapes = lib.of("body_yard/pointer")
	shapes.drawings = lib.json("art/pointer")       # nothing of ours is at res:// in the game
	cursor = shapes.new()
	steer = lib.of("screen/steer").new()
	steer.cam = view_part
	steer.hand = hand
	steer.screen = screen
	steer.cursor = cursor
	steer.voices = voices
	steer.plates = plates
	steer.wish = wish
	steer.raw = func(w: Dictionary) -> void:
		if running and not w.is_empty():
			world.wish(player, w)
	steer.mark = view_part.clicked
	steer.covered = _over_plate
	steer.shown = _show_chosen
	steer.goal = func() -> Vector2: return view_part.way.goal.at - body.offset
	steer.to_window = func(at: Vector2) -> Vector2: return view_part.on(at)
	steer.shot = body.shot
	var n: Dictionary = lib.json("data/numbers")
	steer.throws = {"far": n["throw"].far, "loud": n.loud.glass}
	steer.setup(_over)
	steer.begin(player)
	_over.add_child(cursor)


var _fog_was := []
var _lights_were := []       # [light, how strong its shadows were]


## The game's own fog knows nothing of our rules, so it sleeps meanwhile.
func _rest_fog(yes: bool) -> void:
	if not yes:
		for f in _fog_was:
			if is_instance_valid(f[0]):
				f[0].process_mode = f[1]
				f[0].visible = f[2]
		_fog_was = []
	elif names.can("fog"):
		for n in [names.game().fog, names.game().shroud]:
			if is_instance_valid(n) and n is Node and "visible" in n:
				_fog_was.append([n, n.process_mode, n.visible])
				n.process_mode = Node.PROCESS_MODE_DISABLED
				n.visible = false


# --- Time --------------------------------------------------------------------------------------

## What this window had kept for a save, when it comes after the screen.
func take_kept(shade: Dictionary) -> void:
	if memory.load_state(shade) == "":
		screen.take_kept(shade.get("window"))


## The battle went on by so many seconds.
func step(_time: float, passed: float) -> void:
	if not running or not is_instance_valid(body.game):
		return
	_late = minf(_late + passed, TICK * MOST_TICKS)
	while _late >= TICK and running:
		_late -= TICK
		_tick()


func _tick() -> void:
	body.tick(TICK)
	world.tick(TICK)
	went_on()


## After every step of the rules, whoever makes them.
func went_on() -> void:
	if not running or world.view(player).is_empty():
		return
	if not _shown:
		_show(true)
	_look()
	if not world.over.is_empty() and not is_told:
		is_told = true
		running = false
		if far:                  # the host tells the story
			rest()
			return
		match_.tell_how_it_went(data)


func _look() -> void:
	var from := Time.get_ticks_usec()
	_look_now()
	took.step = Time.get_ticks_usec() - from


func _look_now() -> void:
	view = world.view(player)
	var list: Array = world.news(player)
	if names_now.is_valid():
		_called = names_now.call()
		view = view.duplicate()
		for k in ["me", "friends", "goals", "choice", "at_hand", "offers", "orders", "over"]:
			view[k] = _named(view.get(k))
		list = _named(list)
	if far:
		body.hear(view)
	for n in list:
		if n.kind == "back":
			memory.forget()
			ghosts.forget()
			sounds.wipe()
			if crowd != null:
				crowd.forget()
			hand.begin(player)
	if _was_dead and view.me.state == "up":
		hand.begin(player)
	_was_dead = view.me.state == "dead"
	hand.own([player] + view.me.get("men", []).map(func(m): return m.id))
	memory.keep(view, body.sees)
	var stale: Dictionary = memory.stale()
	ghosts.show_view(view, stale)
	if crowd != null:
		crowd.show_view(view, stale)
		crowd.news(list)
	sounds.news(list, view)
	body.show_doors(view.get("doors", {}))
	if body.homes != null:
		body.homes.look(view)
	if body.men.has(player):
		body.men[player].part.hand(body.men[player], str(view.me.weapon.id))
	for id in view.seen:
		if view.seen[id].kind == "hero" and body.men.has(id):
			body.men[id].part.hand(body.men[id], str(view.seen[id].look.get("weapon", "")))
	view_part.show_view(view)
	_show_chosen()
	view_part.news(_with_names(list))
	screen.show_view(view)
	screen.news(list)
	if far:
		world.window(screen)
	first.on = lessons
	screen.show_less(less)
	steer.did.chosen = not hand.chosen.is_empty()
	first.f_near = not screen.near_thing().is_empty()
	first.hear(view, list, TICK, steer.did)
	if plates != null:
		plates.show_view(view)
		plates.place(float(screen.top), 1.0)


var _called := {}


## The same with the names of players in it, the original as it was.
func _named(v: Variant) -> Variant:
	if v is String:
		if v.contains("‹p"):
			for id in _called:
				v = v.replace("‹%s›" % id, _called[id])
	elif v is Array:
		return v.map(_named)
	elif v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _named(v[k])
		return out
	return v


func _with_names(list: Array) -> Array:
	var out := []
	for n in list:
		if n.get("text") is String and n.text.contains("{"):
			n = n.duplicate()
			n.text = n.text.replace("{me}", str(view.me.name)).replace("{p1}", str(view.me.name))
		out.append(n)
	return out


func _physics_process(_dt: float) -> void:
	if body == null or not running or get_tree().paused or not is_instance_valid(body.game):
		return
	body.hold()
	if _shown:
		# the first pictures are lit at once: otherwise one begins in the dark, and the first line asks for a click on oneself
		var at_once := _steps_shown < 12
		_steps_shown += 1
		for k in 20 if at_once else 1:
			sight.cast(_eyes(body.where(player)))
			if sight.has_eyes():
				break
		if lights != null:
			for k in 20 if at_once else 1:
				lights.step()


func _process(dt: float) -> void:
	var from := Time.get_ticks_usec()
	_picture(dt)
	took.picture = Time.get_ticks_usec() - from


func _picture(dt: float) -> void:
	if body == null or not is_instance_valid(names.game()):
		return
	if paused and not _menu_is_open():
		_pause(false)
		if stands:
			get_tree().paused = true         # the game's own menu let go of it
	if not _shown or paused:
		return
	box.keep_aside(dt)
	_choose()
	body.frame(0.0 if get_tree().paused else dt)
	_steer(dt)
	first.place(screen.talk.under_goal(), float(screen.top), 1.0)
	screen.talk.below = first.position.y + first.size.y + 8.0 if first.visible else 0.0
	view_part.bottom = float(screen.top)
	var goals = screen.talk.g if screen.talk.g.visible else screen.talk.what
	voices.keep_off = goals.solid[0] if goals.visible and not goals.solid.is_empty() else Rect2()
	var win = screen.window.p
	voices.window = win.solid[0] if win.visible and not win.solid.is_empty() else Rect2()
	view_part.frame(dt)
	screen.edge.frame(body.game.camera, view_part.way.low, body.offset, view_part.way)
	screen.map.show_camera(view_part.in_picture())
	if view.has("me"):
		beside.follow(dt, screen, view, body.game.camera, view_part.on_screen, view_part.busy_places() if screen.window.kind in beside.ASKS else [], float(screen.top), body.ground(view_part.me))
	if plates != null:
		plates.off = voices.plates_off()
		plates.mark(body.game.camera, view, float(screen.top))
	sight.frame(dt, _eyes(view_part.me))
	sounds.frame(dt, view_part.me, view_part.middle(), body.game.camera, body.game.get("_listener"), view_part.marks.on)
	if body.homes != null:
		_open_houses(dt)
	ghosts.frame(dt, sight)
	if crowd != null:
		crowd.seen_from(view_part.zoom)
		crowd.frame(0.0 if stands else dt)
	if lights != null:
		lights.frame(dt, view_part._focus if view_part._focus != Vector2.INF else view_part.me, view, _torches())
	body.keep_doors()


## Of a land: other houses, doors and lamps are there now.
func _places_changed(all: Dictionary) -> void:
	var now := {"doors": scene.get("doors", []).duplicate(), "lights": scene.get("lights", []).duplicate()}
	for place in all.values():
		for list in now:
			now[list].append_array(place.get(list, []))
	view_part.know_doors(now.doors)
	sight.places_changed()
	if lights != null:
		lights.land(now)


## Whoever sees for this player, the own person first, where the picture shows them.
func _eyes(me: Vector2) -> Array:
	var how: Dictionary = view.me.sight
	var out := [{"at": me, "facing": body.facing(player), "wide": how.wide, "far": how.far if view.me.state != "dead" else 1.5, "near": how.near,
		"most": how.get("most", 0.0) if view.me.state != "dead" else 0.0}]
	for e in view.get("eyes", []).slice(1):
		out.append({"at": body.where(e.who) if body.men.has(e.who) else Vector2(e.x, e.z), "facing": e.look, "wide": e.width, "far": e.far, "near": e.ear})
	return out


## Our own houses: a roof goes when it hides somebody.
func _open_houses(dt: float) -> void:
	var people := [view_part.me]
	for id in view.seen:
		if id != player and view.seen[id].get("state", "") != "dead" and body.men.has(id):
			people.append(view_part._where(id))
	var steep := clampf(absf(body.game.camera.global_rotation.x), 0.3, 1.4)
	body.homes.looks = view_part._focus
	body.homes.reach = view_part.reach()
	body.homes.frame(dt, people, tan(steep), Vector2(0, 1).rotated(-view_part.yaw), lib.of("body_yard/town").ahead(view_part.me, body.facing(player)))


## The torches that burn in sight, the own one first.
func _torches() -> Array:
	var out: Array = crowd.carried().filter(func(t): return t.id != view.me.id) if crowd != null else []
	for f in view_part.shots.lights():
		f.at -= body.offset
		out.append(f)
	if "torch" in view.me.conditions and view.me.state != "dead":
		out.append({"id": view.me.id, "kind": "torch", "at": view_part.me, "look": body.facing(player)})
	for id in view.seen:
		if view.seen[id].get("look", {}).get("torch", false) and body.men.has(id) and crowd == null:
			out.append({"id": id, "kind": "torch", "at": view_part._where(id), "look": body.facing(id)})
	return out


## By night the shadows of the game's sun are only as strong as those of a moon.
func _dim(yes: bool) -> void:
	for l in _lights_were:
		if is_instance_valid(l[0]):
			l[0].shadow_opacity = l[1]
	_lights_were = []
	if yes and is_instance_valid(names.game()):
		for n in names.game().get_children():
			if n is DirectionalLight3D and n.shadow_enabled:
				_lights_were.append([n, n.shadow_opacity])
				n.shadow_opacity *= 0.5


## The player's own man is always chosen, so that the game shows him as such.
func _choose() -> void:
	if not names.can("chosen") or not is_instance_valid(names.game().command):
		return
	var s = body.men[player].body_of() if body.men.has(player) else null
	if s == null or not is_instance_valid(s.brain):
		return
	var command = names.game().command
	if command.selected_men.size() != 1 or not is_same(command.selected_men[0], s.brain):
		command.selected_men.clear()
		command.selected_men.append(s.brain)
		command.selected_vehicles.clear()


# --- The screen --------------------------------------------------------------------------------

func _show(yes: bool) -> void:
	if _shown == yes:
		return
	_shown = yes
	sounds.rest(not yes)
	_over.visible = yes
	sight.on = true                          # also behind the pause and the closing screen
	sight.frame(0.0, _eyes(body.where(player)))
	steer.rest()
	if not yes:
		cursor.let_go()
	screen.process_mode = Node.PROCESS_MODE_INHERIT if yes else Node.PROCESS_MODE_DISABLED
	box.step_aside(yes)


## It is decided: the closing screen of the Box comes. Behind it, as behind the pause, it stays night and only what is known is shown.
func rest() -> void:
	running = false
	_stand_still(false)
	if body != null and screen != null:
		_show(false)


func _menu_is_open() -> bool:
	var menu = names.game().pause_menu if names.can("menu") else null
	return is_instance_valid(menu) and menu.is_open


func _pause(yes: bool) -> void:
	if yes and (not names.can("menu") or not is_instance_valid(names.game().pause_menu)):
		return
	paused = yes
	_show(not yes)
	if yes:
		names.game().pause_menu.open()


func let_go() -> void:
	running = false
	_stand_still(false)
	set_process(false)
	set_physics_process(false)
	if is_instance_valid(crowd):
		crowd.let_go()
	crowd = null
	if is_instance_valid(sounds):
		sounds.let_go()
	sounds = null
	if is_instance_valid(lights):
		lights.let_go()
	lights = null
	if ghosts != null:
		ghosts.forget()
	if match_ != null:
		match_.hush(false)
		match_.close()
	match_ = null
	if view_part != null:
		view_part.let_go()
	if is_instance_valid(cursor):
		cursor.let_go()
	steer = null
	if sight != null:
		sight.let_go()
	_rest_fog(false)
	_dim(false)
	if box != null:
		box.step_aside(false)
	if is_instance_valid(_over):
		_over.queue_free()
	body = null
	world = null
	screen = null
	plates = null
	view_part = null
	ghosts = null
	sight = null


# --- What the player does ----------------------------------------------------------------------

func wish(w: Dictionary) -> void:
	if not running or world == null:
		return
	w = hand.order(w)
	steer.note_order(w, view_part.way.goal, hand.is_me_chosen())
	if w.is_empty():
		view_part.rings.blink()
		screen.own.blink()
		first.nobody = true
		screen.news([{"kind": "no", "text": "Nobody is chosen"}])
		return
	var no: String = world.wish(player, w)
	if no != "":
		screen.news([{"kind": "no", "text": no}])
	elif not far and body.men.has(player):
		world.at_once(player)
		body.men[player].at_once()


## Rings and card say who is chosen, and the camera whom it follows.
func _show_chosen() -> void:
	view_part.follows = hand.follows
	if not hand.chosen.is_empty():
		first.nobody = false
	view_part.rings.show_own(hand.mine, hand.chosen)
	if crowd != null:
		crowd.leads = hand.mine
	screen.show_chosen(hand.chosen, hand.follows)


func _steer(dt: float) -> void:
	steer.frame(dt)
	var on: Dictionary = steer.on_to_goal(view_part.way.goal, str(screen.look.text(screen.me, "state", "up")) == "up", body.offset)
	if not on.is_empty():
		world.wish(player, on)


func _unhandled_input(event: InputEvent) -> void:
	if not running or not _shown or paused or steer == null:
		return
	if steer.event(event):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			if _is_alone():
				_stand_still(not stands)
			else:
				screen.tell("Only when you play alone")
		elif event.keycode == KEY_ESCAPE:
			_pause(true)
		else:
			return
		get_viewport().set_input_as_handled()


func _is_alone() -> bool:
	return leads if far else world.players.size() < 2


## Time to think: nobody moves, and whoever is chosen can be told what to do.
func _stand_still(yes: bool) -> void:
	if yes == stands:
		return
	stands = yes
	if steer != null:
		steer.stands = yes
	if is_inside_tree():
		get_tree().paused = yes
	if is_instance_valid(first):
		first.stand(yes)


## Is something of our screen at this point of the window?
func _over_plate(at: Vector2) -> bool:
	return screen.under_pointer(at) and not _over_beside(at)


## The window beside a thing stands in the middle of the ground, so it takes only left clicks: a right click still sends the
## person walking there. A line of it that does something means the line with either button.
func _over_beside(at: Vector2) -> bool:
	var w = screen.window
	return w.beside != Vector2.INF and w.kind in w.IN_WORLD and w.p.covers(at)
