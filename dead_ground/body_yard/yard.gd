extends Node
## The Yard: the program. It drives the ground and the rules twenty times a second, shows one player's view and turns
## clicks into wishes. What is true, the rules decide; what the card says, screen/screen.gd.

const TICK := 0.05
const LOOK_EVERY := 0.1		# seconds between two looks at the most

var lib
var menu
var picture
var ground
var world
var screen
var voices
var sounds
var marks
var beside
var first				# body_yard/first_minute.gd
var players := []
var me := "p1"				# our person. A friend who joined is another one
var scenes					# body_yard/scenes.gd: which one is played, and who is in it
var plates					# body_yard/crew_screen.gd
var party					# body_yard/party.gd: who plays with us
var lobby					# body_yard/lobby_page.gd
var running := false
var paused := false
var last_news := []			# for tries that watch
var fast := 1.0				# only for tries

var _late := 0.0
var _look_in := 0.0
var _looked := Vector2.INF
var _looks := false			# whether the rules were told a place to look at
var _kept_look = null
var _last_click := -10.0
var _last_at := Vector2.ZERO
var _over: CanvasLayer
var _drag := Vector2.INF
var _fps: Label


func _ready() -> void:
	lib = load("res://dead_ground/lib.gd").new()
	sounds = lib.of("body_yard/sounds").new()
	_over = CanvasLayer.new()
	add_child(_over)
	marks = lib.of("body_yard/marks").new()
	_over.add_child(marks)
	beside = lib.of("body_yard/beside").new()
	_over.add_child(beside)
	voices = lib.of("body_yard/voices").new()
	_over.add_child(voices)
	first = lib.of("body_yard/first_minute").new()
	_over.add_child(first)
	plates = lib.of("body_yard/crew_screen").new()
	_over.add_child(plates)
	plates.wished.connect(wish)
	var top := CanvasLayer.new()
	top.layer = 5
	add_child(top)
	menu = lib.of("body_yard/menu").new()
	top.add_child(menu)
	scenes = lib.of("body_yard/scenes").new()
	scenes.setup(menu)
	_fps = Label.new()
	_fps.position = Vector2(8, 4)
	_fps.visible = false
	top.add_child(_fps)
	menu.started.connect(begin)
	menu.left.connect(func():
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
	picture.focus = Vector2(4, 62)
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


func _picture() -> void:
	if picture != null:
		picture.let_go()
		picture.queue_free()
	picture = lib.of("body_yard/picture").new()
	add_child(picture)
	picture.sounds = sounds
	picture.voices = voices
	picture.marks = marks
	picture.setup(lib, scene(), menu.set)


func scene() -> Dictionary:
	return scenes.data(lib)


## Alone, or as the host.
func begin() -> void:
	if party.kind == "guest":
		return
	var name_of: String = menu.set.name if menu.set.name != "" else "You"
	players = party.side.players() if party.kind == "host" else [{"id": "p1", "name": name_of, "role": menu.set.role}]
	me = "p1"
	_stop()
	scenes.choose(menu.set.scene)
	var s := scene()
	ground = lib.of("body_yard/ground").new()
	ground.wheels = lib.of("body_yard/wheels")
	ground.setup(s)
	world = lib.of("rules/world").new()
	world.setup(lib, ground, s, players, randi())
	scenes.fill(lib, world, randi())
	if party.kind == "host":
		party.side.begin(world, s.id)
	_show(s)


## The host has begun: their rules, our ground for the own steps and for what hides what.
func join(which: String) -> void:
	_stop()
	scenes.choose(which)
	var s := scene()
	world = party.side
	me = world.me
	ground = lib.of("body_yard/ground").new()
	ground.setup(s)
	world.ground = ground
	world.loaded(s)
	_show(s)


func _show(s: Dictionary) -> void:
	menu.shut()
	menu.others = party.is_shared()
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
		voices.faces = screen.face_of
		if screen.has_signal("map_pressed"):
			screen.map_pressed.connect(func(at: Vector2): picture.pan = at - picture._me.b)
	first.third = scenes.third()[0]
	first.third_by = scenes.third()[1]
	plates.setup(lib, s, lib.json("data/scenes/%s.words" % s.id))
	running = true
	paused = false
	_late = 0.0
	_kept_look = null
	_looks = false
	_step()


func _stop() -> void:
	running = false
	voices.wipe()
	marks.wipe()
	first.visible = false
	plates.wipe()
	if screen != null:
		screen.queue_free()
		screen = null
	scenes.empty(lib)
	world = null
	ground = null
	_doors = []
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
	ground.tick(TICK)
	world.tick(TICK)
	if party.kind == "host":
		party.side.tick(TICK)
	var view: Dictionary = world.view(me)
	if view.is_empty():
		return					# joined, and the first view is still on its way
	var list: Array = world.news(me)
	last_news = list
	picture.show_view(view, ground.sees)
	picture.news(_with_names(list, view))
	if screen != null:
		screen.show_view(view)
		screen.news(list)
		first.hear(view, list, screen.key_name("take"), TICK)
		first.place(_card_top(), menu.set.text / 100.0)
		plates.show_view(view, me, world.players[0].id if "players" in world else "p1")
		plates.place(_card_top(), menu.set.text / 100.0)
	if not world.over.is_empty():
		running = false
		party.driven = false
		voices.wipe()
		marks.wipe()
		first.visible = false
		plates.wipe()
		_rest_screen(true)
		menu.end_page(world.over, me, "" if party.kind == "guest" else "Again")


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
	if w.get("do", "") == "look" and w.get("keep", false):
		# an order: go on looking there, whatever the pointer does, until something else is wanted
		_kept_look = w.at
	elif w.get("do", "") in ["go", "attack", "use", "help"]:
		_kept_look = null
	var no: String = world.wish(me, w)
	if no != "":
		if screen != null:
			screen.news([{"kind": "no", "text": no}])
	elif w.get("do", "") == "go":
		sounds.moment("press")


func _process(dt: float) -> void:
	_fps.visible = Input.is_key_pressed(KEY_F3)
	if _fps.visible:
		_fps.text = "%d pictures a second" % Engine.get_frames_per_second()
	if picture == null:
		return
	# with others the match doesn't wait for whoever takes a break
	if running and (not paused or party.is_shared()):
		_late = minf(_late + dt * fast, 0.25)
		while _late >= TICK and running:
			_late -= TICK
			_step()
		if not paused and picture.view.has("me"):
			_steer(dt)
	if world != null and picture != null:
		picture.bottom = _card_top()
		var goals = screen.talk.g if screen != null else null
		voices.keep_off = goals.solid[0] if goals != null and goals.visible and not goals.solid.is_empty() else Rect2()
		picture.frame(dt if not paused or party.is_shared() else 0.0, clampf(_late / TICK, 0.0, 1.0))
		_put_beside(dt)
		plates.mark(picture.camera, picture.view, _card_top())


## The window with the verbs goes where the thing is that one stands at.
func _put_beside(dt: float) -> void:
	if screen == null or not running or paused:
		beside.rest()
		return
	var w = screen.window
	var id := ""
	if w.kind == "hand" and picture.view.at_hand != null:
		id = picture.view.at_hand.target
		if id in lib.of("rules/guests").ALL:		# done where one stands, not at a thing
			id = me
	elif w.kind == "doing" and picture.view.me.doing != null:
		id = str(picture.view.me.doing.target)
		if id in lib.of("rules/guests").ALL:
			id = me
	elif w.kind == "held":
		id = me
	var at: Vector2 = picture.on_screen(id) if id != "" else Vector2.INF
	if at == Vector2.INF:
		beside.rest()
		w.stand_beside(at)
		return
	if w.beside == Vector2.INF:
		w.stand_beside(at)
		w.show(true)
	var win := get_viewport().get_visible_rect().size
	var room := Rect2(Vector2(8, 8), Vector2(win.x - 16, _card_top() - 24))
	w.stand_beside(beside.place(dt, id, at, w.p.size, picture.busy_places(), room))


func _card_top() -> float:
	return screen.top if screen != null and "top" in screen and screen.top > 0 else get_viewport().get_visible_rect().size.y


# ------------------------------------------------------------------ what the player does

func _over_plate(at: Vector2) -> bool:
	return screen != null and (screen.under_pointer(at) or plates.covers(at)) and not _over_beside(at)


## The window beside a thing stands in the middle of the ground. So it only takes left clicks: a right click still sends
## the person walking there, and their eyes go on following the pointer.
func _over_beside(at: Vector2) -> bool:
	return screen != null and screen.window.beside != Vector2.INF and screen.window.kind in screen.window.IN_WORLD and screen.window.p.covers(at)


func _steer(dt: float) -> void:
	var win := get_viewport().get_visible_rect().size
	var on := get_viewport().get_mouse_position()
	# the camera
	var way := Vector2.ZERO
	if get_viewport().gui_get_focus_owner() == null:
		way.x = float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		way.y = float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		if Input.is_physical_key_pressed(KEY_SPACE):
			picture.centre()
	if menu.set.edge and get_window().has_focus():
		way += Vector2(float(on.x > win.x - 4) - float(on.x < 4), float(on.y > win.y - 4) - float(on.y < 4))
	if way != Vector2.ZERO:
		picture.pan = (picture.pan + way.normalized() * dt * picture.zoom * 0.75).limit_length(70.0)
	var inside := Rect2(Vector2.ZERO, win).has_point(on) and not _over_plate(on)
	var pointer: bool = menu.set.steer == "pointer" or Input.is_key_pressed(KEY_CTRL)
	if inside and pointer and menu.set.lean and picture.pan == Vector2.ZERO:
		var off := (on - win * 0.5) / win.y
		picture.lead = picture.lead.lerp((off * picture.zoom * 0.4).limit_length(picture.zoom * 0.22), 1.0 - exp(-dt * 3.0))
	elif not menu.set.lean or not pointer:
		picture.lead = picture.lead.lerp(Vector2.ZERO, 1.0 - exp(-dt * 3.0))
	# the look
	_look_in -= dt
	if _look_in <= 0.0:
		if _kept_look != null:
			pass
		elif pointer:
			var at: Vector2 = picture.ground_at(on)
			if inside and at.distance_to(_looked) > 0.15 and at.distance_to(picture._me.b) > 0.4:
				_looked = at
				_looks = true
				_look_in = LOOK_EVERY
				world.wish(me, {"do": "look", "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]})
		elif _looks:
			_looks = false
			_looked = Vector2.INF
			_look_in = LOOK_EVERY
			world.wish(me, {"do": "look"})		# without a place: looks where it walks
	# what is under the pointer
	if inside:
		var hit: Dictionary = picture.pick(on)
		voices.hint(_label_of(hit), on)
	else:
		voices.hint("", on)


func _label_of(hit: Dictionary) -> String:
	if hit.is_empty() or hit.type == "infected":
		return ""
	if hit.type == "door":
		for d in scene_doors():
			if d.id == hit.id:
				var known: Dictionary = picture.view.doors[hit.id]
				return d.get("label", "Door") + (" (locked)" if known.get("locked", false) and not known.get("open", false) else "")
	if hit.type == "thing":
		var names: Dictionary = lib.json("data/things") if _thing_names.is_empty() else _thing_names
		_thing_names = names
		var t = names.get(hit.label, {})
		return str(t.get("name", hit.label)) if t is Dictionary else hit.label
	if hit.type == "hero":
		for f in picture.view.friends:
			if f.id == hit.id:
				return f.name
	return hit.label

var _thing_names := {}
var _doors := []


func scene_doors() -> Array:
	if _doors.is_empty():
		_doors = scene().doors
	return _doors


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and running and not paused \
			and _over_beside(event.position) and not (screen.asking != "" and event.button_index == MOUSE_BUTTON_RIGHT):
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
	elif event.keycode == KEY_F1:
		if menu.visible:
			if menu._again.get_method() == "keys_page":
				menu.escape()
			else:
				menu.keys_page(menu._again)
		elif running:
			_pause(true)
			menu.keys_page(func(): _pause(false))
	elif event.keycode == KEY_ESCAPE and menu.visible and menu.escape():
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not running or picture == null:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				picture.zoom = maxf(picture.zoom * 0.9, 16.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				picture.zoom = minf(picture.zoom / 0.9, 64.0)
			MOUSE_BUTTON_LEFT:
				if screen != null and screen.asking != "" and not _over_plate(event.position):
					var hit: Dictionary = picture.pick(event.position)
					screen.place_given(picture.ground_at(event.position), hit.get("id", ""))
			MOUSE_BUTTON_RIGHT:
				if not paused and not _over_plate(event.position):
					_right(event.position, event.shift_pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			picture.centre()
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
	_rest_screen(yes)
	if yes:
		menu.pause_page(func(): _pause(false))
	else:
		menu.shut()


func _right(on: Vector2, shift: bool) -> void:
	var at: Vector2 = picture.ground_at(on)
	var hit: Dictionary = picture.pick(on)
	var now := Time.get_ticks_msec() / 1000.0
	var twice := now - _last_click < 0.35 and on.distance_to(_last_at) < 14.0
	_last_click = now
	_last_at = on
	match hit.get("type", ""):
		"infected":
			picture.effects.clicked(hit.at, Color("#e08a5a"))
			wish({"do": "attack", "target": hit.id})
			return
		"spot", "thing", "door":
			picture.effects.clicked(hit.at, Color("#e6dfb8"))
			wish({"do": "use", "target": hit.id, "how": ""})
			return
		"hero":
			for f in picture.view.friends:
				if f.id == hit.id and f.state == "down":
					wish({"do": "help", "target": hit.id})
					return
	picture.effects.clicked(at, Color("#6fb0ff"))
	wish({"do": "go", "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01)], "run": shift or twice})
	if picture.pan != Vector2.ZERO:
		picture.pan = Vector2.ZERO
