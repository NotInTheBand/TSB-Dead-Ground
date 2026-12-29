extends Node
## The Yard: the program. It drives the ground and the rules twenty times a second, shows one player's view and turns
## clicks into wishes. What is true, the rules decide; what the card says, screen/screen.gd.

const TICK := 0.05

var lib
var menu
var picture
var ground
var world
var screen
var voices
var sounds
var marks
var shots
var cursor						# body_yard/pointer.gd
var beside
var first				# body_yard/first_minute.gd
var players := []
var me := "p1"				# our person. A friend who joined is another one
var scenes					# body_yard/scenes.gd: which one is played, and who is in it
var plates					# body_yard/crew_screen.gd
var battle					# together/own_window.gd, if our own window sits behind a line like a friend's. Otherwise null
var own_window := OS.get_cmdline_user_args().has("--own-window")
var party					# body_yard/party.gd: who plays with us
var lobby					# body_yard/lobby_page.gd
var running := false
var paused := false
var steer					# screen/steer.gd: mouse and keys on the picture
var stands := false			# Space: the scene stands still, and orders can be given
var hand					# screen/hand.gd: who is chosen, whom the camera follows, who gets an order
var last_news := []			# for tries that watch
var fast := 1.0				# only for tries

var _late := 0.0
var _after := {}			# what everybody takes along from the scene that is over (rules/onward.gd)
var _kept := {}				# the same from the scene before this one, also for "Again"
var _over: CanvasLayer
var _was_dead := false
var _fps: Label


func _ready() -> void:
	lib = load("res://dead_ground/lib.gd").new()
	sounds = lib.of("body_yard/sounds").new()
	hand = lib.of("screen/hand").new()
	_over = CanvasLayer.new()
	add_child(_over)
	marks = lib.of("body_yard/marks").new()
	_over.add_child(marks)
	shots = lib.of("body_yard/shots").new()
	_over.add_child(shots)
	beside = lib.of("body_yard/beside").new()
	_over.add_child(beside)
	voices = lib.of("body_yard/voices").new()
	_over.add_child(voices)
	first = lib.of("body_yard/first_minute").new()
	_over.add_child(first)
	plates = lib.of("body_yard/crew_screen").new()
	_over.add_child(plates)
	var top := CanvasLayer.new()
	top.layer = 5
	add_child(top)
	cursor = lib.of("body_yard/pointer").new()
	top.add_child(cursor)
	cursor.show_shape("arrow")
	steer = lib.of("screen/steer").new()
	steer.hand = hand
	steer.cursor = cursor
	steer.voices = voices
	steer.plates = plates
	steer.wish = wish
	steer.raw = func(w: Dictionary):
		if running and not w.is_empty():
			world.wish(me, w)
	steer.covered = _over_plate
	steer.shown = _show_chosen
	steer.mark = func(at: Vector2, colour: Color): picture.effects.clicked(at, colour)
	steer.goal = func() -> Vector2: return picture.way.goal.at
	steer.to_window = func(at: Vector2) -> Vector2: return picture.camera.unproject_position(Vector3(at.x, 0.05, at.y))
	steer.shot = func(from: Vector2, to: Vector2) -> bool: return ground == null or ground.shot(from, to)
	var n: Dictionary = lib.json("data/numbers")
	steer.throws = {"far": n["throw"].far, "loud": n.loud.glass}
	steer.setup(_over)
	menu = lib.of("body_yard/menu").new()
	top.add_child(menu)
	scenes = lib.of("body_yard/scenes").new()
	scenes.setup(menu)
	_fps = Label.new()
	_fps.position = Vector2(8, 4)
	_fps.visible = false
	top.add_child(_fps)
	menu.started.connect(begin)
	menu.onward.connect(func():
		_kept = _after
		menu.set.scene = _after.next
		menu.save()
		begin())
	menu.left.connect(func():
		_kept = {}
		party.stop()
		_stop()
		_behind()
		menu.start_page())
	party = lib.of("body_yard/party").new()
	add_child(party)
	party.setup(lib)
	party.begins.connect(join)
	party.changed.connect(_party_changed)
	lobby = lib.of("body_yard/lobby_page").new()
	lobby.setup(menu, party)
	lobby.begin.connect(begin)
	lobby.back.connect(menu.start_page)
	menu.together.connect(lobby.ask)
	menu.changed.connect(_settings)
	menu.level_wanted.connect(func(to: String): if running: world.wish(me, {"do": "level", "to": to}))
	_settings()
	if OS.get_cmdline_user_args().has("--begin"):
		begin()
	else:
		_behind()
		menu.start_page()


## The empty street behind the first page.
func _behind() -> void:
	scenes.playing = scenes.FIRST
	_picture()
	picture.sight.show_all(true)
	picture.go_to(Vector2(4, 62))
	picture.focus = picture.spot
	picture.zoom = 44.0
	picture._move_camera(0.0, Vector2(4, 62))


func _settings() -> void:
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_FULLSCREEN if menu.set.full else Window.MODE_WINDOWED
	get_viewport().scaling_3d_scale = 1.0 if menu.set.quality > 0 else 0.67
	# smoothed over the finished picture: with several samples a point, the depth that unsharp.gdshader reads can come back empty
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if menu.set.quality > 0 else Viewport.SCREEN_SPACE_AA_FXAA
	marks.on = menu.set.ears
	marks.text_size = menu.set.text / 100.0
	marks.queue_redraw()
	voices.text_size = menu.set.text / 100.0
	if screen != null:
		screen.set_text(menu.set.text)
		screen.fold_orders(not menu.set.orders)
		screen.show_less(menu.set.less)


func _picture() -> void:
	if picture != null:
		picture.let_go()
		picture.queue_free()
	picture = lib.of("body_yard/picture").new()
	add_child(picture)
	picture.sounds = sounds
	picture.voices = voices
	picture.marks = marks
	picture.shots = shots
	picture.setup(lib, scene(), menu.set)
	picture.rings.sees = func(a: Vector2, b: Vector2) -> bool: return ground == null or ground.sees(a, b)
	if party.kind == "guest" and ground != null and ground.far:
		picture.town.lead(ground)
	picture.reach = func(to: Vector2): return ground.nearest(picture._me.b, to) if ground != null else to


func scene() -> Dictionary:
	return scenes.data(lib)


## Alone, or as the host.
func begin() -> void:
	if party.kind == "guest":
		return
	var name_of: String = menu.set.name if menu.set.name != "" else str(menu.NAMELESS.p1)
	players = party.side.players() if party.kind == "host" else [{"id": "p1", "name": name_of, "role": menu.set.role}]
	me = "p1"
	_stop()
	scenes.choose(menu.set.scene)
	var s := scene()
	ground = lib.of("body_yard/ground").new()
	ground.wheels = lib.of("body_yard/wheels")
	ground.setup(s)
	world = lib.of("rules/world").new()
	if _takes(world, "setup", 6):
		world.setup(lib, ground, s, players, randi(), menu.set.level)
	else:
		world.setup(lib, ground, s, players, randi())
	if _kept.get("next", "") != s.id:
		_kept = {}
	scenes.fill(lib, world, randi(), _kept)
	if own_window:
		battle = lib.of("together/own_window").new()
		battle.begin(lib, world, ground, s.id, func(): _behind_line(battle.window, s), party.side if party.kind == "host" else null)
		return
	if party.kind == "host":
		party.side.begin(world, s.id)
	_show(s)


## Only for tries: the rules' own world, wherever it is.
func truth():
	return world if battle == null else battle.world


## The rules are elsewhere. We have a ground for the own steps and for what hides what.
func _behind_line(side, s: Dictionary) -> void:
	world = side
	me = world.me
	ground = lib.of("body_yard/ground").new()
	ground.setup(s)
	world.ground = ground
	world.loaded(s)
	_show(s)


static func _takes(what: Object, name_of: String, n: int) -> bool:
	return what.get_method_list().any(func(m): return m.name == name_of and m.args.size() >= n)


## The host has begun: their rules, our ground for the own steps and for what hides what.
func join(which: String) -> void:
	_stop()
	scenes.choose(which)
	var s := scene()
	_behind_line(party.side, s)


func _show(s: Dictionary) -> void:
	menu.shut()
	menu.others = party.is_shared()
	menu.guest = party.kind == "guest"
	hand.begin(me)
	_was_dead = false
	lobby.shut()
	party.driven = true
	_picture()
	if FileAccess.file_exists("res://dead_ground/screen/screen.gd") or ResourceLoader.exists("res://dead_ground/screen/screen.gd"):
		screen = lib.of("screen/screen").new()
		_over.add_child(screen)
		screen.setup(lib)
		screen.set_text(menu.set.text)
		screen.set_scene(s)
		screen.wished.connect(wish)
		screen.fold_orders(not menu.set.orders)
		screen.show_less(menu.set.less)
		screen.folded.connect(func(yes: bool):
			menu.set.orders = not yes
			menu.save())
		screen.own_pressed.connect(_choose)
		voices.faces = screen.face_of
		voices.line = first
		for part in [voices, first, plates, picture.way]:
			part.look = screen.look
		if screen.has_signal("map_pressed"):
			screen.map_pressed.connect(func(at: Vector2):
				hand.freed()
				picture.go_to(at))
	picture.yaw = float(s.get("yaw", 0.0))		# the way on lies up
	steer._to_goal = ""
	first.on = menu.set.lessons
	first.begin(scenes.third()[0], scenes.third()[1], s)
	if first.begins_unchosen() and world.time < 5.0:
		hand.chosen = []
	plates.setup(lib, s, lib.json("data/scenes/%s.words" % s.id))
	steer.cam = picture
	steer.screen = screen
	first.keys = screen.key_name
	steer.begin(me)
	running = true
	paused = false
	stands = false
	steer.stands = false
	first.stand(false)
	_late = 0.0
	_step()


func _stop() -> void:
	running = false
	voices.wipe()
	marks.wipe()
	shots.wipe()
	first.visible = false
	plates.wipe()
	if screen != null:
		screen.queue_free()
		screen = null
	scenes.empty(lib)
	if battle != null:
		battle.stop()
		battle = null
	world = null
	ground = null
	party.driven = false


## The line to the host is gone, or the host has gone back to the room.
func _party_changed() -> void:
	menu.others = party.is_shared()		# a friend may come in the middle of it
	if party.kind != "guest" or world != party.side:
		return
	if party.stage() != "match":
		_stop()
		_behind()
		if party.stage() == "over":
			lobby.lost()
		else:
			lobby.room()


## One tick of the rules and what the player gets to know of it.
func _step() -> void:
	if battle != null:
		battle.tick(TICK)
	ground.tick(TICK)
	world.tick(TICK)
	if party.kind == "host" and battle == null:
		party.side.tick(TICK)
	var view: Dictionary = world.view(me)
	if view.is_empty():
		return					# joined, and the first view is still on its way
	var list: Array = world.news(me)
	last_news = list
	picture.show_view(view, ground.sees)
	picture.news(_with_names(list, view))
	var state: String = view.me.state
	if _was_dead and state == "up" or list.any(func(n): return n.get("kind", "") == "back"):
		hand.begin(me)		# back at a stove
	_was_dead = state == "dead"
	var on: Dictionary = steer.on_to_goal(picture.way.goal, picture.view.me.state == "up")
	if not on.is_empty():
		world.wish(me, on)
	hand.own([me] + view.me.get("men", []).map(func(m): return m.id))
	if screen != null:
		_show_chosen()
		screen.show_view(view)
		screen.news(list)
		if party.kind == "guest":
			world.window(screen)
		first.on = menu.set.lessons
		steer.did.chosen = not hand.chosen.is_empty()
		first.f_near = not screen.near_thing().is_empty()
		first.hear(view, list, TICK, steer.did)
		first.place(screen.talk.under_goal(), _card_top(), menu.set.text / 100.0)
		screen.talk.below = first.position.y + first.size.y + 8.0 if first.visible else 0.0
		plates.show_view(view)
		plates.place(_card_top(), menu.set.text / 100.0)
	if not world.over.is_empty():
		running = false
		party.driven = false
		voices.wipe()
		marks.wipe()
		shots.wipe()
		first.visible = false
		plates.wipe()
		_rest_screen(true)
		var next: String = str(world.over.get("next", "")) if world.over.get("how", "") == "through" and party.kind != "guest" else ""
		if next != "":
			_after = lib.of("rules/onward").keep(world) if battle == null else battle.keep()
		menu.end_page(world.over, me, "" if party.kind == "guest" else "Again", scenes.after(next))


func _with_names(list: Array, view: Dictionary) -> Array:
	var out := []
	for n in list:
		if n.get("text") is String and n.text.contains("{"):
			n = n.duplicate()
			n.text = n.text.replace("{me}", str(view.me.name))
			for i in players.size():
				n.text = n.text.replace("{p%d}" % (i + 1), str(players[i].name))
		out.append(n)
	return out


func wish(w: Dictionary) -> void:
	if not running:
		return
	w = hand.order(w)
	steer.note_order(w, picture.way.goal, hand.is_me_chosen())
	if w.is_empty():
		first.nobody = true
		picture.rings.blink()
		if screen != null:
			screen.own.blink()
		_tell("Nobody is chosen")
		return
	var no: String = world.wish(me, w)
	if no != "":
		_tell(no)
	elif w.get("do", "") == "go" and not steer._walk_held:
		sounds.moment("press")


func _tell(text: String) -> void:
	if screen != null:
		screen.news([{"kind": "no", "text": text}])


## Rings and card say who is chosen, and the camera whom it follows.
func _show_chosen() -> void:
	picture.follows = hand.follows
	if not hand.chosen.is_empty():
		first.nobody = false
	picture.rings.show_own(hand.mine, hand.chosen)
	if screen != null:
		screen.show_chosen(hand.chosen, hand.follows)


## A press on somebody's face or tab, twice: follow. With Shift: one more, or one less.
func _choose(id: String, twice: bool, more: bool) -> void:
	if twice:
		hand.double(id)
	else:
		hand.click(id, more)
	_show_chosen()


func _process(dt: float) -> void:
	if screen != null and running and picture != null and picture.view.has("me"):
		screen.map.show_camera(picture.in_picture())
	_fps.visible = Input.is_key_pressed(KEY_F3)
	if _fps.visible:
		_fps.text = "%d pictures a second" % Engine.get_frames_per_second()
	if picture == null:
		return
	# with others the match doesn't wait for whoever takes a break
	if running and (not paused or party.is_shared()):
		_late = minf(_late + dt * fast, 0.25)
		while _late >= TICK and running and not stands:
			_late -= TICK
			_step()
		if not paused and picture.view.has("me"):
			steer.frame(dt)
	if not running or paused:
		cursor.show_shape("arrow")
		picture.over = {}
	if world != null and picture != null:
		picture.bottom = _card_top()
		var goals = null if screen == null else screen.talk.g if screen.talk.g.visible else screen.talk.what
		voices.keep_off = goals.solid[0] if goals != null and goals.visible and not goals.solid.is_empty() else Rect2()
		var win = screen.window.p if screen != null else null
		voices.window = win.solid[0] if win != null and win.visible and not win.solid.is_empty() else Rect2()
		plates.off = voices.plates_off()
		voices.clear = picture.keep_clear()
		picture.frame(dt if not paused or party.is_shared() else 0.0, clampf(_late / TICK, 0.0, 1.0))
		if screen != null:
			screen.edge.frame(picture.camera, picture.way.low, Vector2.ZERO, picture.way)
		_put_beside(dt)
		plates.mark(picture.camera, picture.view, _card_top())


## The window with the verbs goes where the thing is that one stands at, and what takes time stays with one's person.
func _put_beside(dt: float) -> void:
	if screen == null or not running or paused:
		beside.rest()
		return
	beside.follow(dt, screen, picture.view, picture.camera, picture.on_screen, picture.busy_places() if screen.window.kind in beside.ASKS else [], _card_top(), Vector3(picture.focus.x, 0, picture.focus.y) if not picture.view.has("me") else Vector3(picture.view.me.at[0], 0, picture.view.me.at[1]))


func _card_top() -> float:
	return screen.top if screen != null and "top" in screen and screen.top > 0 else get_viewport().get_visible_rect().size.y


# ------------------------------------------------------------------ what the player does

func _over_plate(at: Vector2) -> bool:
	return screen != null and screen.under_pointer(at) and not _over_beside(at)


## The window beside a thing stands in the middle of the ground. So it only takes left clicks: a right click still sends
## the person walking there, and their eyes go on following the pointer.
func _over_beside(at: Vector2) -> bool:
	return screen != null and screen.window.beside != Vector2.INF and screen.window.kind in screen.window.IN_WORLD and screen.window.p.covers(at)


## A line of that window that does something: there either button means the line and not the ground behind it.
func _over_line(at: Vector2) -> bool:
	return _over_beside(at) and screen.window.p.spot_at(at).begins_with("verb.")


func view_moves() -> bool:
	return picture._me.a.distance_to(picture._me.b) > 0.02


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and running and not paused \
			and _over_beside(event.position) and not (event.button_index == MOUSE_BUTTON_RIGHT and (screen.asking != "" or _over_line(event.position))):
		_unhandled_input(event)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F11:
		menu.set.full = not menu.set.full
		menu.save()
		_settings()
		if menu.visible:
			menu._again.call()
	elif event.keycode == KEY_ESCAPE and menu.visible and menu.escape():
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not running or picture == null or paused:
		return
	if steer.event(event):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			if party.is_shared():
				_tell("Only when you play alone")
			else:
				stands = not stands
				first.stand(stands)
				steer.stands = stands
		elif event.keycode == KEY_ESCAPE:
			_pause(true)
			get_viewport().set_input_as_handled()


## The card takes keys, Enter among them. Under a page it has to leave them alone.
func _rest_screen(yes: bool) -> void:
	if screen != null:
		screen.process_mode = Node.PROCESS_MODE_DISABLED if yes else Node.PROCESS_MODE_INHERIT
		screen.visible = not yes


func _pause(yes: bool) -> void:
	paused = yes
	steer.rest()
	_rest_screen(yes)
	if yes:
		menu.pause_page(func(): _pause(false))
	else:
		menu.shut()
