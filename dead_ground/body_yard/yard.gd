extends Node
## The Yard: the program. It drives the ground and the rules twenty times a second, shows one player's view and turns
## clicks into wishes. What is true, the rules decide; what the card says, screen/screen.gd.

const TICK := 0.05
const LOOK_EVERY := 0.1		# seconds between two looks at the most
const WALK_EVERY := 0.15	# the same for walking after the pointer while the right button is held
const TURNS := 1.7			# how fast Q and E turn the camera, in radians a second

var lib
var menu
var picture
var ground
var world
var screen
var voices
var sounds
var marks
var cursor						# body_yard/pointer.gd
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
var _to_goal := ""			# the goal whose mark was clicked, so that one goes on when it moves
var _goal_at := Vector2.INF
var _goal_run := false
var hand					# screen/hand.gd: who is chosen, whom the camera follows, who gets an order
var last_news := []			# for tries that watch
var fast := 1.0				# only for tries

var _late := 0.0
var _look_in := 0.0
var _looked := Vector2.INF
var _looks := false			# whether the rules were told a place to look at
var _after := {}			# what everybody takes along from the scene that is over (rules/onward.gd)
var _kept := {}				# the same from the scene before this one, also for "Again"
var _kept_look = null
var _still := 0.0			# seconds since the mouse moved
var _still_on := Vector2.INF
var _last_click := -10.0
var _last_at := Vector2.ZERO
var _over: CanvasLayer
var _drag := Vector2.INF	# where the left button went down on the ground
var _drag_more := false
var _drag_when := 0.0
var _box: Panel				# the frame that chooses several
var _click_had := []			# who was chosen before that click
var _click_id := ""			# the last left click, for a double one
var _click_when := -10.0
var _click_on := Vector2.ZERO
var _walk_held := false		# the right button went down on bare ground and is still held
var _walk_run := false
var _walk_in := 0.0
var _walk_to := Vector2.INF
var _turning := 0.0
var _was_dead := false
var _fps: Label


func _ready() -> void:
	lib = load("res://dead_ground/lib.gd").new()
	sounds = lib.of("body_yard/sounds").new()
	hand = lib.of("screen/hand").new()
	_over = CanvasLayer.new()
	add_child(_over)
	_box = Panel.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#7cc0ff", 0.12)
	frame.border_color = Color("#a8d6ff")
	frame.set_border_width_all(2)
	frame.shadow_color = Color(0, 0, 0, 0.6)
	frame.shadow_size = 2
	_box.add_theme_stylebox_override("panel", frame)
	_box.visible = false
	_over.add_child(_box)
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
	cursor = lib.of("body_yard/pointer").new()
	top.add_child(cursor)
	cursor.show_shape("arrow")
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
	if party.kind == "host":
		party.side.begin(world, s.id)
	_show(s)


static func _takes(what: Object, name_of: String, n: int) -> bool:
	return what.get_method_list().any(func(m): return m.name == name_of and m.args.size() >= n)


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
	menu.guest = party.kind == "guest"
	hand.begin(me)
	_was_dead = false
	_drag = Vector2.INF
	_walk_held = false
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
		screen.folded.connect(func(yes: bool):
			menu.set.orders = not yes
			menu.save())
		screen.own_pressed.connect(_choose)
		voices.faces = screen.face_of
		if screen.has_signal("map_pressed"):
			screen.map_pressed.connect(func(at: Vector2):
				hand.freed()
				picture.go_to(at))
	picture.yaw = float(s.get("yaw", 0.0))		# the way on lies up
	_to_goal = ""
	first.begin(scenes.third()[0], scenes.third()[1])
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
	var state: String = view.me.state
	if _was_dead and state == "up" or list.any(func(n): return n.get("kind", "") == "back"):
		hand.begin(me)		# back at a stove
	_was_dead = state == "dead"
	_on_to_goal()
	hand.own([me] + view.me.get("men", []).map(func(m): return m.id))
	if screen != null:
		_show_chosen()
		screen.show_view(view)
		screen.news(list)
		first.hear(view, list, TICK)
		first.place(screen.talk.under_goal(), _card_top(), menu.set.text / 100.0)
		screen.talk.below = first.position.y + first.size.y + 8.0 if first.visible else 0.0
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
		var next: String = str(world.over.get("next", "")) if world.over.get("how", "") == "through" and party.kind != "guest" else ""
		if next != "":
			_after = lib.of("rules/onward").keep(world)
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
	if w.get("do", "") in ["go", "attack", "use", "help", "hold"]:
		_to_goal = ""
	if w.is_empty():
		first.nobody = true
		picture.rings.blink()
		if screen != null:
			screen.own.blink()
		_tell("Nobody chosen. Click your person, or press Space.")
		return
	var mine: bool = hand.is_me_chosen()
	if not mine and w.get("do", "") in ["go", "attack", "use", "help", "look"]:
		pass				# our own person goes on with what they do
	elif w.get("do", "") == "look" and w.get("keep", false):
		# an order: go on looking there, whatever the pointer does, until something else is wanted
		_kept_look = w.at
	elif w.get("do", "") in ["go", "attack", "use", "help"]:
		_kept_look = null
	var no: String = world.wish(me, w)
	if no != "":
		_tell(no)
	elif w.get("do", "") == "go" and not _walk_held:
		sounds.moment("press")


## Whoever clicked the goal's mark goes on when it moves to the next place on the way, until something else is wanted.
func _on_to_goal() -> void:
	if _to_goal == "" or picture.view.me.state != "up":
		_to_goal = ""
		return
	var goal: Dictionary = picture.way.goal
	if goal.get("id", "") != _to_goal:
		_to_goal = ""
	elif goal.at != _goal_at:
		_goal_at = goal.at
		world.wish(me, {"do": "go", "at": [snappedf(goal.at.x, 0.01), snappedf(goal.at.y, 0.01)], "run": _goal_run})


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
		while _late >= TICK and running:
			_late -= TICK
			_step()
		if not paused and picture.view.has("me"):
			_steer(dt)
	if not running or paused:
		cursor.show_shape("arrow")
		picture.over = {}
	if world != null and picture != null:
		picture.bottom = _card_top()
		var goals = null if screen == null else screen.talk.g if screen.talk.g.visible else screen.talk.what
		voices.keep_off = goals.solid[0] if goals != null and goals.visible and not goals.solid.is_empty() else Rect2()
		var win = screen.window.p if screen != null else null
		voices.window = win.solid[0] if win != null and win.visible and not win.solid.is_empty() else Rect2()
		plates.keep_off = voices.keep_off
		voices.clear = picture.keep_clear()
		picture.frame(dt if not paused or party.is_shared() else 0.0, clampf(_late / TICK, 0.0, 1.0))
		if screen != null:
			screen.edge.frame(picture.camera, picture.way.low, Vector2.ZERO, picture.way)
		_put_beside(dt)
		_put_aim()
		plates.mark(picture.camera, picture.view, _card_top())


## Where a bottle would land, while the order waits for its click. The rules work it out the same way (things.gd, `throw`).
func _put_aim() -> void:
	var on := get_viewport().get_mouse_position()
	if screen == null or screen.asking != "throw" or not running or paused or not picture.view.has("me") or _over_plate(on):
		picture.effects.aim(Vector2.ZERO, Vector2.INF)
		return
	var from := Vector2(picture.view.me.at[0], picture.view.me.at[1])
	var wish_to: Vector2 = picture.ground_at(on)
	var hit: Dictionary = picture.pick(on)
	if hit.get("type", "") == "infected":
		wish_to = hit.at
	var way := (wish_to - from).limit_length(lib.json("data/numbers")["throw"].far)
	var to := from
	var steps := maxi(1, ceili(way.length() / 0.4))
	for k in steps:
		var next := from + way * float(k + 1) / steps
		if ground != null and not ground.shot(from, next):
			break
		to = next
	picture.effects.aim(from, to, to.distance_to(wish_to) > 0.5)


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


## A line of that window that does something: there either button means the line and not the ground behind it.
func _over_line(at: Vector2) -> bool:
	return _over_beside(at) and screen.window.p.spot_at(at).begins_with("verb.")


func _steer(dt: float) -> void:
	var win := get_viewport().get_visible_rect().size
	var on := get_viewport().get_mouse_position()
	# the camera. Only the player moves it: by these, and by choosing whom it follows
	var way := Vector2.ZERO
	var turn := 0.0
	if get_viewport().gui_get_focus_owner() == null:
		way.x = float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		way.y = float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		turn = float(Input.is_physical_key_pressed(KEY_Q)) - float(Input.is_physical_key_pressed(KEY_E))
	_turning = lerpf(_turning, turn, 1.0 - exp(-dt * 14.0))
	if absf(_turning) > 0.01:
		picture.yaw = wrapf(picture.yaw + _turning * TURNS * dt, -PI, PI)
	if turn != 0.0 or way != Vector2.ZERO:
		first.moved = true
	if menu.set.edge and get_window().has_focus():
		way += Vector2(float(on.x > win.x - 4) - float(on.x < 4), float(on.y > win.y - 4) - float(on.y < 4))
	if way != Vector2.ZERO:
		hand.freed()
		picture.go_to(picture.spot + picture.from_screen(way.normalized() * dt * picture.zoom * 0.85))
	var inside := Rect2(Vector2.ZERO, win).has_point(on) and not _over_plate(on)
	_still = 0.0 if on.distance_to(_still_on) > 3.0 or _walk_held else _still + dt
	if _still == 0.0:
		_still_on = on
	var pointer: bool = hand.looks() and (menu.set.steer == "pointer" or Input.is_key_pressed(KEY_CTRL))
	var lean := Vector2.ZERO
	if menu.set.leans and hand.follows != "" and pointer:
		lean = picture.lead if not inside else picture.from_screen(((on - win * 0.5) / win.y * picture.zoom * 0.4).limit_length(picture.zoom * 0.22))
	picture.lead = picture.lead.lerp(lean, 1.0 - exp(-dt * 3.0))
	_hold_buttons(dt, on, inside)
	# the look
	_look_in -= dt
	if _look_in <= 0.0:
		if _kept_look != null:
			pass
		elif pointer and not (_still > 1.2 and view_moves()):		# a hand that rests isn't looking: the eyes go where the feet go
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
	var hit: Dictionary = picture.pick(on) if inside and not hand.chosen.is_empty() else {}
	if hit.get("verb", "") == "no" and _still > 0.4:		# the ground moved under a hand at rest. Nobody was refused anything
		hit = hit.merged({"verb": "go", "say": "", "why": ""}, true)
	picture.over = hit
	cursor.at = on
	cursor.show_shape(cursor.for_verb(hit.verb) if inside and not hit.is_empty() else "arrow")
	voices.hint(_label_of(hit), on)


func view_moves() -> bool:
	return picture._me.a.distance_to(picture._me.b) > 0.02


## The left button chooses, one by a click or several by a box. The right one held: walk on after the pointer.
func _hold_buttons(dt: float, on: Vector2, inside: bool) -> void:
	if _drag != Vector2.INF:
		var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var large := on.distance_to(_drag) > 10.0
		var box := Rect2(_drag, Vector2.ZERO).expand(on)
		_box.visible = held and large
		_box.position = box.position
		_box.size = box.size
		if not held:
			if large:
				hand.box(picture.own_in(box, hand.mine), _drag_more)
				_show_chosen()
			else:
				_left(_drag, _drag_more, _drag_when)
			_drag = Vector2.INF
	if _walk_held:
		_walk_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		_walk_in -= dt
		if _walk_held and _walk_in <= 0.0 and inside:
			var to: Vector2 = picture.ground_at(on)
			if to.distance_to(_walk_to) > 0.4 and not hand.chosen.is_empty():
				_walk_to = to
				_walk_in = WALK_EVERY
				wish({"do": "go", "at": [snappedf(to.x, 0.01), snappedf(to.y, 0.01)], "run": _walk_run})


func _left(on: Vector2, more: bool, now := Time.get_ticks_msec() / 1000.0) -> void:
	var id: String = picture.own_at(on, hand.mine)
	if id != "" and id == _click_id and now - _click_when < 0.4 and on.distance_to(_click_on) < 40.0:
		hand.double(id)
	elif id == "" and _click_id == "" and not _click_had.is_empty() and now - _click_when < 0.4 and on.distance_to(_click_on) < 40.0:
		hand.box(_click_had)		# twice on empty ground: somebody who wants to run there, not to let go of all
	else:
		_click_had = hand.chosen.duplicate()
		hand.click(id, more)
	_click_id = id
	_click_when = now
	_click_on = on
	_show_chosen()


func _label_of(hit: Dictionary) -> String:
	return str(hit.get("say", ""))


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
				elif not paused and not _over_plate(event.position):
					if _drag != Vector2.INF:		# a slow PC: two clicks in one picture
						_left(_drag, _drag_more, _drag_when)
					_drag = event.position
					_drag_when = Time.get_ticks_msec() / 1000.0
					_drag_more = event.shift_pressed
			MOUSE_BUTTON_RIGHT:
				if not paused and not _over_plate(event.position):
					_right(event.position, event.shift_pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			hand.back()
			_show_chosen()
		elif event.keycode == KEY_ESCAPE and plates.counter != null and plates.counter.visible:
			wish({"do": "counter", "how": "close"})
			get_viewport().set_input_as_handled()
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
	var kind: String = hit.get("type", "")
	if hand.chosen.is_empty():
		wish({"do": "go", "at": [at.x, at.y]})		# says that nobody is chosen
		return
	# a right click on one's own person: the chosen men come along again
	if not hand.is_me_chosen() and picture.own_at(on, [me]) == me:
		wish({"do": "follow"})
		return
	# the goal's mark is a place, too
	_to_goal = ""
	if kind == "":		# signs at the edge of the picture lead all the way, too
		var far = plates.place_at(on)
		if far != null:
			picture.effects.clicked(at, Color("#ffd257"))
			wish({"do": "go", "at": [snappedf(far.x, 0.01), snappedf(far.y, 0.01)], "run": shift or twice})
			return
	if kind == "" and picture.way.covers(on):
		var to: Vector2 = picture.way.goal.at
		picture.effects.clicked(at, Color("#ffd257"))
		wish({"do": "go", "at": [snappedf(to.x, 0.01), snappedf(to.y, 0.01)], "run": shift or twice})
		if hand.is_me_chosen():
			_to_goal = picture.way.goal.id
			_goal_at = to
			_goal_run = shift or twice
		return
	match kind:
		"infected":
			picture.effects.clicked(hit.at, Color("#e08a5a"))
			wish({"do": "attack", "target": hit.id})
			return
		"spot", "thing", "door", "car":
			picture.effects.clicked(hit.at, Color("#e6dfb8"))
			if hand.is_me_chosen():
				wish({"do": "use", "target": hit.id, "how": "", "run": shift or twice})
			else:			# hired men open and search nothing. They go there
				wish({"do": "go", "at": [snappedf(hit.at.x, 0.01), snappedf(hit.at.y, 0.01)], "run": shift or twice})
			return
		"hero":
			for f in picture.view.friends:
				if f.id == hit.id and f.state == "down":
					wish({"do": "help", "target": hit.id})
					return
		_:
			if hit.get("verb", "") == "talk" and hand.is_me_chosen():
				wish({"do": "use", "target": hit.id, "how": "", "run": shift or twice})
				return
	picture.effects.clicked(at, Color("#6fb0ff"))
	wish({"do": "go", "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01)], "run": shift or twice})
	_walk_held = true
	_walk_run = shift or twice
	_walk_in = 0.25			# a click is a click, only a held button leads
	_walk_to = at
