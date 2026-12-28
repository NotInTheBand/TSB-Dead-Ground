extends Node3D
## Joins everything for one battle: the rules, the body in the game, one player's screen and what they do with keys and
## mouse. The same as body_yard/yard.gd is for the Yard. `let_go` gives everything back and may be called at any time.

const TICK := 0.05
const LOOK_EVERY := 0.1
const MOST_TICKS := 8        # in one picture. After a long halt the rest is left out

var lib
var box
var names
var body
var world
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
var _kept_look = null
var _last_click := -10.0
var _last_at := Vector2.ZERO


## "" or why it can't be played, in a sentence for the player.
func begin(lib_, box_, about: Dictionary) -> String:
	lib = lib_
	box = box_
	data = about.data
	name = "Stage"
	process_mode = Node.PROCESS_MODE_ALWAYS
	names = lib.of("body_defilade/names").new()
	names.get_game = box.game
	var missing: Array = names.missing()
	if not missing.is_empty():
		return "This version of Defilade has changed what we need: " + ", ".join(missing)
	for off in names.off():
		box.problem.emit("left out: " + off)
	scene = lib.json("data/scenes/" + str(data.get("scene", "")).validate_filename())
	if scene.is_empty():
		return "The scene %s isn't there." % data.get("scene", "")
	var offset: Vector2 = box.place(str(data.get("at", "")))
	if offset == Vector2.INF:
		return "The scenario has no place for it."
	var heroes := {}
	var players := []
	var groups: Dictionary = data.get("heroes", {}) if data.get("heroes") is Dictionary else {}
	for seat in groups:
		if about.seat != "" and seat != about.seat:
			continue                 # alone for now: only the one who plays
		var men: Array = _living(box.men(str(groups[seat])))
		if men.is_empty() or not players.is_empty():
			continue
		players.append({"id": player, "name": str(about.seats.get(seat, "You")), "role": str(data.get("role", "driver"))})
		heroes[player] = men[0]
	if heroes.is_empty():
		return "Nobody is there to play."
	var infected := _living(box.men(str(data.get("infected", ""))))
	scene = lib.of("body_defilade/scene_from_map").fill(names, scene, offset)
	body = lib.of("body_defilade/body").new()
	body.setup(lib, names, names.game(), offset, heroes, infected, scene)
	var of_game: Dictionary = lib.of("body_defilade/scene_from_map").doors_of(names)
	for id in body.doors:
		body.doors[id].game = of_game.get(id)
	_rest_fog(true)
	if names.can("blows"):
		var melee = names.script("ai/melee.gd")
		_melee_was = melee.enabled
		melee.enabled = false        # who grabs whom, our rules say
	_guards_was = names.script("modes/sandbox_test.gd").on
	world = lib.of("rules/world").new()
	world.setup(lib, body, scene, players, int(data.get("seed", 1)))
	if not body.short.is_empty():
		return "The scenario has too few soldiers for this scene: %d are missing." % body.short.size()
	body.hide_spare()
	memory = lib.of("rules/memory").new()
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
	sight.setup(self, lib, names, body)
	sight.on = false
	ghosts = lib.of("body_defilade/ghosts").new()
	ghosts.setup(self, names, body)
	screen = lib.of("screen/screen").new()
	_over.add_child(screen)
	screen.setup(lib)
	screen.set_scene(scene)
	screen.wished.connect(wish)
	voices.faces = screen.face_of
	screen.map_pressed.connect(func(at: Vector2) -> void: view_part.pan = at - view_part.me)
	_look()
	running = true
	return ""


var _melee_was = null
var _guards_was = null
var _fog_was := []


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


func _living(men: Array) -> Array:
	return men.filter(func(s) -> bool: return is_instance_valid(s) and not s.dead)


# --- Time --------------------------------------------------------------------------------------

## The battle went on by so many seconds.
func step(_time: float, passed: float) -> void:
	if not running or not is_instance_valid(body.game):
		return
	if not _shown:
		_show(true)
	_late = minf(_late + passed, TICK * MOST_TICKS)
	while _late >= TICK and running:
		_late -= TICK
		_tick()


func _tick() -> void:
	body.tick(TICK)
	_from_outside()
	world.tick(TICK)
	_look()
	if not world.over.is_empty() and not is_told:
		is_told = true
		running = false
		box.set_value(str(data.get("tells", "dead_ground_done")), true)


## What the battle around does to the infected counts, too.
func _from_outside() -> void:
	var harm: Dictionary = body.struck()
	for id in harm:
		var i = world.s.infected.get(id)
		if i != null and i.state != "dead":
			world.infected.hurt(world, i, harm[id], world.s.heroes[player].at, player)


func _look() -> void:
	view = world.view(player)
	var list: Array = world.news(player)
	for n in list:
		if n.kind == "back":
			memory.forget()
			ghosts.forget()
	memory.keep(view, body.sees)
	ghosts.show_view(view, memory.stale())
	if body.men.has(player):
		body.men[player].part.hand(body.men[player], str(view.me.weapon.id))
	view_part.show_view(view)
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
		sight.cast(body.where(player))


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
	sight.frame(dt, view_part.me, body.facing(player), view.me.sight)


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
	sight.frame(0.0, body.where(player), body.facing(player), view.me.sight)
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
	if body != null:
		if is_instance_valid(names.game()):
			body.let_go()
		else:
			lib.of("body_defilade/infected").forget()
	if view_part != null:
		view_part.let_go()
	if sight != null:
		sight.let_go()
	if _melee_was != null:
		names.script("ai/melee.gd").enabled = _melee_was
		_melee_was = null
	if _guards_was != null:
		names.script("modes/sandbox_test.gd").on = _guards_was
		_guards_was = null
	_rest_fog(false)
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
	if w.get("do", "") == "look" and w.get("keep", false):
		_kept_look = w.at
	elif w.get("do", "") in ["go", "attack", "use", "help"]:
		_kept_look = null
	var no: String = world.wish(player, w)
	if no != "":
		screen.news([{"kind": "no", "text": no}])


func _steer(dt: float) -> void:
	var win := get_viewport().get_visible_rect().size
	var on := get_viewport().get_mouse_position()
	var way := Vector2.ZERO
	if get_viewport().gui_get_focus_owner() == null:
		way.x = float(_is(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(_is(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		way.y = float(_is(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(_is(KEY_W) or Input.is_key_pressed(KEY_UP))
	if way != Vector2.ZERO:
		view_part.move(way, dt)
	var inside: bool = Rect2(Vector2.ZERO, win).has_point(on) and not screen.under_pointer(on)
	_look_in -= dt
	if _look_in <= 0.0 and _kept_look == null:
		if Input.is_key_pressed(KEY_CTRL):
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
	var hit: Dictionary = view_part.pick(on) if inside else {}
	voices.hint(str(hit.get("label", "")), on)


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
				if screen.asking != "" and not screen.under_pointer(event.position):
					screen.place_given(view_part.ground_at(event.position), str(view_part.pick(event.position).get("id", "")))
			MOUSE_BUTTON_RIGHT:
				if not screen.under_pointer(event.position):
					_right(event.position, event.shift_pressed)
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			view_part.pan = Vector2.ZERO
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
	match hit.get("type", ""):
		"infected":
			view_part.clicked(hit.at, Color("#e08a5a"))
			wish({"do": "attack", "target": hit.id})
			return
		"spot", "thing", "door":
			view_part.clicked(hit.at, Color("#e6dfb8"))
			wish({"do": "use", "target": hit.id, "how": ""})
			return
		"hero":
			if view.friends.any(func(f: Dictionary) -> bool: return f.id == hit.id and f.state == "down"):
				wish({"do": "help", "target": hit.id})
				return
	view_part.clicked(at, Color("#6fb0ff"))
	wish({"do": "go", "at": _flat(at), "run": shift or twice})
	view_part.pan = Vector2.ZERO


func _flat(at: Vector2) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]
