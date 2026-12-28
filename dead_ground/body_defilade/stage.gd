extends Node3D
## Joins everything for one battle: the rules, the body in the game, one player's screen and what they do with keys and
## mouse. The same as body_yard/yard.gd is for the Yard. `let_go` gives everything back and may be called at any time.

const TICK := 0.05
const LOOK_EVERY := 0.1
const WALK_EVERY := 0.15     # the same for walking after the pointer while the right button is held
const TURNS := 1.7           # how fast Q and E turn the camera, in radians a second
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
var voices
var memory
var scene := {}
var data := {}
var player := "p1"
var running := false
var paused := false
var is_told := false         # whether the story knows how it ended
var view := {}

var _late := 0.0
var _over: CanvasLayer
var _shown := false
var _looks := false
var _looked := Vector2.INF
var _look_in := 0.0
var hand                     # screen/hand.gd: who is chosen, whom the camera follows, who gets an order
var cursor                   # body_yard/pointer.gd
var _was_dead := false
var _still := 0.0            # seconds since the mouse moved
var _still_on := Vector2.INF
var _drag := Vector2.INF     # where the left button went down on the ground
var _drag_more := false
var _drag_when := 0.0
var _box: Panel              # the frame that chooses several
var _click_id := ""          # the last left click, for a double one
var _click_when := -10.0
var _click_on := Vector2.ZERO
var _walk_held := false      # the right button went down on bare ground and is still held
var _walk_run := false
var _walk_in := 0.0
var _walk_to := Vector2.INF
var _turning := 0.0
var _kept_look = null
var _last_click := -10.0
var _last_at := Vector2.ZERO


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
	var got = made.make(land, [{"id": player, "name": str(about.seats.get(about.seat, "Tolley")), "role": str(about.data.get("role", "driver"))}], int(about.data.get("seed", 1)), lib.of("together/box_link").level_of(about.data))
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
	scene = world.scene
	name = "Stage"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rest_fog(true)
	if names.can("blows"):
		var melee = names.script("ai/melee.gd")
		_melee_was = melee.enabled
		melee.enabled = false        # who grabs whom, our rules say
	_guards_was = names.script("modes/sandbox_test.gd").on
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
	ghosts = lib.of("body_defilade/ghosts").new()
	ghosts.night = sight.night
	ghosts.setup(self, lib, names, body)
	screen = lib.of("screen/screen").new()
	_over.add_child(screen)
	screen.setup(lib)
	screen.set_scene(scene)
	screen.wished.connect(wish)
	voices.faces = screen.face_of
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
	hand = lib.of("screen/hand").new()
	hand.begin(player)
	view_part.sight = sight
	_make_pointer()
	_look()
	running = true


func _make_pointer() -> void:
	_box = Panel.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#7cc0ff", 0.12)
	frame.border_color = Color("#a8d6ff")
	frame.set_border_width_all(2)
	_box.add_theme_stylebox_override("panel", frame)
	_box.visible = false
	_over.add_child(_box)
	var shapes = lib.of("body_yard/pointer")
	shapes.drawings = lib.json("art/pointer")       # nothing of ours is at res:// in the game
	cursor = shapes.new()
	_over.add_child(cursor)


var _melee_was = null
var _guards_was = null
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
	if not running:
		return
	if not _shown:
		_show(true)
	_look()
	if not world.over.is_empty() and not is_told:
		is_told = true
		running = false
		body.up_with_the_living()
		box.set_value(str(data.get("tells", "dead_ground_done")), true)


func _look() -> void:
	view = world.view(player)
	var list: Array = world.news(player)
	for n in list:
		if n.kind == "back":
			memory.forget()
			ghosts.forget()
			hand.begin(player)
	if _was_dead and view.me.state == "up":
		hand.begin(player)
	_was_dead = view.me.state == "dead"
	hand.own([player] + view.me.get("men", []).map(func(m): return m.id))
	memory.keep(view, body.sees)
	ghosts.show_view(view, memory.stale())
	body.show_doors(view.get("doors", {}))
	if body.men.has(player):
		body.men[player].part.hand(body.men[player], str(view.me.weapon.id))
	view_part.show_view(view)
	_show_chosen()
	view_part.news(_with_names(list))
	screen.show_view(view)
	screen.news(list)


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
		sight.cast(_eyes(body.where(player)))


func _process(dt: float) -> void:
	if body == null or not is_instance_valid(names.game()):
		return
	if paused and not _menu_is_open():
		_pause(false)
	if not _shown or paused:
		return
	box.keep_aside(dt)
	_choose()
	body.frame(0.0 if get_tree().paused else dt)
	_steer(dt)
	view_part.bottom = float(screen.top)
	view_part.frame(dt)
	screen.edge.frame(body.game.camera, view_part.way.low, body.offset, view_part.way)
	screen.map.show_camera(view_part.in_picture())
	sight.frame(dt, _eyes(view_part.me), _torches())
	ghosts.frame(dt, sight)
	body.keep_doors()


## Whoever sees for this player, the own person first, where the picture shows them.
func _eyes(me: Vector2) -> Array:
	var how: Dictionary = view.me.sight
	var out := [{"at": me, "facing": body.facing(player), "wide": how.wide, "far": how.far if view.me.state != "dead" else 1.5, "near": how.near,
		"most": how.get("most", 0.0) if view.me.state != "dead" else 0.0}]
	for e in view.get("eyes", []).slice(1):
		out.append({"at": body.where(e.who) if body.men.has(e.who) else Vector2(e.x, e.z), "facing": e.look, "wide": e.width, "far": e.far, "near": e.ear})
	return out


## The torches that burn in sight, the own one first.
func _torches() -> Array:
	if not sight.night:
		return []
	var far := float(world.numbers.night.torch) if "numbers" in world else 40.0
	var out := []
	if "torch" in view.me.conditions and view.me.state != "dead":
		out.append({"at": view_part.me, "look": body.facing(player), "far": far})
	for id in view.seen:
		if view.seen[id].get("look", {}).get("torch", false) and body.men.has(id):
			out.append({"at": body.where(id), "look": body.facing(id), "far": far})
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
	_over.visible = yes
	sight.on = yes
	sight.frame(0.0, _eyes(body.where(player)))
	_drag = Vector2.INF
	_walk_held = false
	if not yes:
		_box.visible = false
		cursor.let_go()
	screen.process_mode = Node.PROCESS_MODE_INHERIT if yes else Node.PROCESS_MODE_DISABLED
	box.step_aside(yes)


## It is decided: the closing screen of the Box comes, and the game is to be seen again.
func rest() -> void:
	running = false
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
	set_process(false)
	set_physics_process(false)
	if ghosts != null:
		ghosts.forget()
	if match_ != null:
		match_.close()
	match_ = null
	if view_part != null:
		view_part.let_go()
	if is_instance_valid(cursor):
		cursor.let_go()
	if sight != null:
		sight.let_go()
	if _melee_was != null:
		names.script("ai/melee.gd").enabled = _melee_was
		_melee_was = null
	if _guards_was != null:
		names.script("modes/sandbox_test.gd").on = _guards_was
		_guards_was = null
	_rest_fog(false)
	_dim(false)
	if box != null:
		box.step_aside(false)
	if is_instance_valid(_over):
		_over.queue_free()
	body = null
	world = null
	screen = null
	view_part = null
	ghosts = null
	sight = null


# --- What the player does ----------------------------------------------------------------------

func wish(w: Dictionary) -> void:
	if not running or world == null:
		return
	w = hand.order(w)
	if w.is_empty():
		view_part.rings.blink()
		screen.own.blink()
		screen.news([{"kind": "no", "text": "Nobody chosen. Click your person, or press Space."}])
		return
	if not hand.is_me_chosen() and w.get("do", "") in ["go", "attack", "use", "help", "look"]:
		pass                 # our own person goes on with what they do
	elif w.get("do", "") == "look" and w.get("keep", false):
		_kept_look = w.at
	elif w.get("do", "") in ["go", "attack", "use", "help"]:
		_kept_look = null
	var no: String = world.wish(player, w)
	if no != "":
		screen.news([{"kind": "no", "text": no}])


## Rings and card say who is chosen, and the camera whom it follows.
func _show_chosen() -> void:
	view_part.follows = hand.follows
	view_part.rings.show_own(hand.mine, hand.chosen)
	screen.show_chosen(hand.chosen, hand.follows)


func _steer(dt: float) -> void:
	var win := get_viewport().get_visible_rect().size
	var on := get_viewport().get_mouse_position()
	# the camera. Only the player moves it: by these, and by choosing whom it follows
	var way := Vector2.ZERO
	var turn := 0.0
	if get_viewport().gui_get_focus_owner() == null:
		way.x = float(_is(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(_is(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		way.y = float(_is(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(_is(KEY_W) or Input.is_key_pressed(KEY_UP))
		turn = float(_is(KEY_Q)) - float(_is(KEY_E))
	_turning = lerpf(_turning, turn, 1.0 - exp(-dt * 14.0))
	if absf(_turning) > 0.01:
		view_part.yaw = wrapf(view_part.yaw + _turning * TURNS * dt, -PI, PI)
	if way != Vector2.ZERO:
		hand.freed()
		view_part.go_to(view_part.spot + view_part.from_screen(way.normalized() * dt * view_part.zoom * 0.85))
	var inside: bool = Rect2(Vector2.ZERO, win).has_point(on) and not screen.under_pointer(on)
	_still = 0.0 if on.distance_to(_still_on) > 3.0 or _walk_held else _still + dt
	if _still == 0.0:
		_still_on = on
	_hold_buttons(dt, on, inside)
	_look_in -= dt
	if _look_in <= 0.0 and _kept_look == null:
		if hand.looks() and not (_still > 1.2 and body.is_going(player)):      # a hand that rests isn't looking: the eyes go where the feet go
			var at: Vector2 = view_part.ground_at(on)
			if inside and at.distance_to(_looked) > 0.15 and at.distance_to(view_part.me) > 0.4:
				_looked = at
				_looks = true
				_look_in = LOOK_EVERY
				world.wish(player, {"do": "look", "at": _flat(at)})
		elif _looks:
			_looks = false
			_looked = Vector2.INF
			_look_in = LOOK_EVERY
			world.wish(player, {"do": "look"})
	var hit: Dictionary = view_part.pick(on) if inside and not hand.chosen.is_empty() else {}
	if hit.get("verb", "") == "no" and _still > 0.4:       # the ground moved under a hand at rest. Nobody was refused anything
		hit = hit.merged({"verb": "go", "say": "", "why": ""}, true)
	view_part.over = hit
	cursor.at = on
	cursor.show_shape(cursor.for_verb(hit.verb) if inside and not hit.is_empty() else "arrow")
	voices.hint(str(hit.get("say", "")), on)


## The left button chooses, one by a click or several by a box. The right one held: walk on after the pointer.
func _hold_buttons(dt: float, on: Vector2, inside: bool) -> void:
	if _drag != Vector2.INF:
		var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var large := on.distance_to(_drag) > 10.0
		var box_ := Rect2(_drag, Vector2.ZERO).expand(on)
		_box.visible = held and large
		_box.position = box_.position
		_box.size = box_.size
		if not held:
			if large:
				hand.box(view_part.own_in(box_, hand.mine), _drag_more)
				_show_chosen()
			else:
				_left(_drag, _drag_more, _drag_when)
			_drag = Vector2.INF
	if _walk_held:
		_walk_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		_walk_in -= dt
		if _walk_held and _walk_in <= 0.0 and inside:
			var to: Vector2 = view_part.ground_at(on)
			if to.distance_to(_walk_to) > 0.4 and not hand.chosen.is_empty():
				_walk_to = to
				_walk_in = WALK_EVERY
				wish({"do": "go", "at": _flat(to), "run": _walk_run})


func _left(on: Vector2, more: bool, now: float) -> void:
	var id: String = view_part.own_at(on, hand.mine)
	if id != "" and id == _click_id and now - _click_when < 0.4 and on.distance_to(_click_on) < 40.0:
		hand.double(id)
	else:
		hand.click(id, more)
	_click_id = id
	_click_when = now
	_click_on = on
	_show_chosen()


func _is(key: Key) -> bool:
	return Input.is_physical_key_pressed(key)


func _unhandled_input(event: InputEvent) -> void:
	if not running or not _shown or paused:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				view_part.wheel(true)
			MOUSE_BUTTON_WHEEL_DOWN:
				view_part.wheel(false)
			MOUSE_BUTTON_LEFT:
				if screen.under_pointer(event.position):
					return
				if screen.asking != "":
					screen.place_given(view_part.ground_at(event.position), str(view_part.pick(event.position).get("id", "")))
				else:
					if _drag != Vector2.INF:       # a slow PC: two clicks in one picture
						_left(_drag, _drag_more, _drag_when)
					_drag = event.position
					_drag_when = Time.get_ticks_msec() / 1000.0
					_drag_more = event.shift_pressed
			MOUSE_BUTTON_RIGHT:
				if not screen.under_pointer(event.position):
					_right(event.position, event.shift_pressed)
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			hand.back()
			_show_chosen()
		elif event.keycode == KEY_ESCAPE:
			_pause(true)
		else:
			return
		get_viewport().set_input_as_handled()


func _right(on: Vector2, shift: bool) -> void:
	var at: Vector2 = view_part.ground_at(on)
	var hit: Dictionary = view_part.pick(on)
	var now := Time.get_ticks_msec() / 1000.0
	var twice := now - _last_click < 0.35 and on.distance_to(_last_at) < 14.0
	_last_click = now
	_last_at = on
	if hand.chosen.is_empty():
		wish({"do": "go", "at": _flat(at)})        # says that nobody is chosen
		return
	# a right click on one's own person: the chosen men come along again
	if not hand.is_me_chosen() and view_part.own_at(on, [player]) == player:
		wish({"do": "follow"})
		return
	# the goal's mark is a place, too
	if hit.get("type", "") == "" and view_part.way.covers(on):
		at = view_part.way.goal.at - body.offset
		view_part.clicked(at, Color("#ffd257"))
		wish({"do": "go", "at": _flat(at), "run": shift or twice})
		return
	match hit.get("type", ""):
		"infected":
			view_part.clicked(hit.at, Color("#e08a5a"))
			wish({"do": "attack", "target": hit.id})
			return
		"spot", "thing", "door":
			view_part.clicked(hit.at, Color("#e6dfb8"))
			if hand.is_me_chosen():
				wish({"do": "use", "target": hit.id, "how": "", "run": shift or twice})
			else:                # hired men open and search nothing. They go there
				wish({"do": "go", "at": _flat(hit.at), "run": shift or twice})
			return
		"hero":
			if view.friends.any(func(f: Dictionary) -> bool: return f.id == hit.id and f.state == "down"):
				wish({"do": "help", "target": hit.id})
				return
	view_part.clicked(at, Color("#6fb0ff"))
	wish({"do": "go", "at": _flat(at), "run": shift or twice})
	_walk_held = true
	_walk_run = shift or twice
	_walk_in = 0.25              # a click is a click, only a held button leads
	_walk_to = at


func _flat(at: Vector2) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]
