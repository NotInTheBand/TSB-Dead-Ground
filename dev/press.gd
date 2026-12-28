extends SceneTree
## Plays with a real mouse and keyboard, or what the engine takes for them, and says what came of it.
##   godot --path . --script dev/press.gd -- <folder>

var yard
var folder := "/tmp/press"
var bad := 0
var mouse := Vector2(640, 300)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred()


func _go() -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.menu.set.merge({"steer": "pointer", "text": 100, "full": false, "quality": 0, "leans": false, "edge": false, "orders": false, "scene": "cooper_street"}, true)
	yard._settings()
	await _frames(5)
	_keep("start")
	_key(KEY_ENTER)
	await _frames(3)
	_ok("Enter begins", yard.running)
	await _secs(4.0)
	print("     ", yard.world.view("p1").me.act, " ", yard.world.view("p1").me.state, " at ", _at())
	_move(Vector2(640, 200))
	await _secs(1.0)
	_ok("looks to the pointer", absf(angle_difference(yard.world.view("p1").me.facing, -PI / 2)) < 0.8)
	_move(Vector2(200, 330))
	await _secs(1.0)
	_ok("and follows it", absf(angle_difference(yard.world.view("p1").me.facing, PI)) < 0.8)
	var from := _at()
	_press(Vector2(760, 330), MOUSE_BUTTON_RIGHT)
	await _secs(1.5)
	var me: Dictionary = yard.world.view("p1").me
	_ok("right click walks (%s)" % me.act, _at().distance_to(from) > 0.3 and me.act != "run")
	_press(Vector2(520, 330), MOUSE_BUTTON_RIGHT)
	_press(Vector2(520, 330), MOUSE_BUTTON_RIGHT)
	await _secs(0.5)
	_ok("twice runs (%s)" % yard.world.view("p1").me.act, yard.world.view("p1").me.act == "run")
	_press(Vector2(760, 330), MOUSE_BUTTON_RIGHT, true)
	await _secs(0.5)
	_ok("Shift runs (%s)" % yard.world.view("p1").me.act, yard.world.view("p1").me.act == "run")
	var z: float = yard.picture.zoom
	_press(mouse, MOUSE_BUTTON_WHEEL_UP)
	await _frames(2)
	_ok("wheel comes nearer", yard.picture.zoom < z)
	var was: Vector2 = yard.picture.spot
	_key(KEY_D, true)
	await _secs(0.2)
	_key(KEY_D, false, true)
	await _secs(0.5)
	var free: Vector2 = yard.picture.spot
	_ok("D moves the camera", free.x - was.x > 2.0 and yard.hand.follows == "")
	from = _at()
	_press(_on(from + Vector2(0, 1.5)), MOUSE_BUTTON_RIGHT)
	await _secs(1.2)
	_ok("an order walks, and the camera stays where it was left", _at().distance_to(from) > 0.4 and yard.picture.spot == free and yard.picture.focus.distance_to(free) < 0.3)
	_key(KEY_Q, true)
	await _secs(0.7)
	_key(KEY_Q, false, true)
	await _secs(0.5)
	_ok("Q turns to the left (%d degrees)" % rad_to_deg(yard.picture.yaw), yard.picture.yaw > 0.4)
	_keep("turned")
	_press(_on(_at(), 0.9), MOUSE_BUTTON_LEFT)
	await _frames(3)
	_ok("the person is in the picture", yard.picture.own_at(_on(_at(), 0.9), ["p1"]) == "p1" and Rect2(0, 0, 1280, 560).has_point(_on(_at(), 0.9)))
	_ok("a left click chooses and doesn't move the camera", yard.hand.chosen == ["p1"] and yard.hand.follows == "")
	_press(_on(_at(), 0.9), MOUSE_BUTTON_LEFT)
	_press(_on(_at(), 0.9), MOUSE_BUTTON_LEFT)
	await _frames(3)
	_ok("twice follows", yard.hand.follows == "p1")
	await _secs(1.0)
	_key(KEY_E, true)
	await _secs(0.7)
	_key(KEY_E, false, true)
	await _secs(0.5)
	_ok("E turns back, still following", absf(yard.picture.yaw) < 0.35 and yard.hand.follows == "p1")
	_press(Vector2(300, 120), MOUSE_BUTTON_LEFT)
	await _frames(3)
	_ok("a click on the ground lets go", yard.hand.chosen.is_empty())
	from = _at()
	_press(_on(from + Vector2(1.5, 0)), MOUSE_BUTTON_RIGHT)
	await _secs(0.15)
	_keep("nobody")
	await _secs(0.8)
	_ok("nobody chosen, nobody goes", _at().distance_to(from) < 0.2)
	# a throw shows where it lands, and the pistol fills itself up while nobody is about
	_press(_on(_at(), 0.9), MOUSE_BUTTON_LEFT)
	var own: Dictionary = yard.world.s.heroes.p1
	own.bag[0] = {"thing": "bottle", "count": 1}
	own.bag[1] = {"thing": "pistol_rounds", "count": 8}
	own.weapon = {"id": "pistol", "rounds": 3}
	await _secs(0.3)
	yard.screen.ask("throw", 0)
	var to := _at() + Vector2(4.5, 1.0)
	_move(_on(to))
	await _secs(0.4)
	_keep("throw")
	var aim = yard.picture.effects._aim
	_ok("a throw shows where it lands", aim != null and aim.visible)
	var lands := Vector2(aim.get_child(aim.get_child_count() - 1).position.x, aim.get_child(aim.get_child_count() - 1).position.z)
	_press(_on(to), MOUSE_BUTTON_LEFT)
	await _secs(0.15)
	_ok("and it lands there", not yard.world.s.flying.is_empty() and yard.world.s.flying[0].at.distance_to(lands) < 0.5)
	await _secs(0.3)
	_ok("then the ring is gone", not aim.visible)
	await _secs(6.0)
	_ok("the pistol is full again (%d)" % own.weapon.rounds, own.weapon.rounds > 3)
	_press(Vector2(300, 120), MOUSE_BUTTON_LEFT)
	await _frames(3)
	# a box around them
	var mid := _on(_at(), 0.9)
	_button(mid - Vector2(60, 70), MOUSE_BUTTON_LEFT, true)
	await _frames(2)
	_move(mid + Vector2(60, 70))
	await _frames(2)
	_keep("box")
	_button(mid + Vector2(60, 70), MOUSE_BUTTON_LEFT, false)
	await _frames(3)
	_ok("a box chooses", yard.hand.chosen == ["p1"])
	# the right button held
	from = _at()
	_button(_on(from + Vector2(1.0, 0.5)), MOUSE_BUTTON_RIGHT, true)
	await _secs(0.5)
	for i in 6:
		_move(mouse + Vector2(4, 24))
		await _secs(0.3)
	_ok("held, the right button leads (%.1f m)" % _at().distance_to(from), _at().distance_to(from) > 1.8)
	_button(mouse, MOUSE_BUTTON_RIGHT, false)
	await _secs(0.3)
	var near = _nearest_spot()
	if near != null:
		_press(_on(near[1], 0.8), MOUSE_BUTTON_RIGHT)
		await _until(func(): return yard.world.view("p1").me.doing != null or yard.world.s.heroes.p1.want.is_empty(), 14.0)
		var d = yard.world.view("p1").me.doing
		_ok("a click on %s from %.1f m walks there and uses it" % [near[0], near[2]], d != null and d.target == near[0])
		await _secs(3.0)
	_key(KEY_SPACE)
	await _frames(2)
	_ok("Space comes back", yard.hand.follows == "p1")
	_key(KEY_ESCAPE)
	await _frames(3)
	_ok("Esc takes a break", yard.paused and yard.menu.visible)
	_keep("break")
	var t: float = yard.world.time
	await _frames(4)
	_ok("and time stands still", yard.world.time == t)
	_key(KEY_ESCAPE)
	await _frames(3)
	_ok("Esc goes on", not yard.paused and not yard.menu.visible)
	_key(KEY_F1)
	await _frames(3)
	_ok("F1 shows the keys", yard.paused and yard.menu.visible)
	_keep("keys")
	_key(KEY_F1)
	await _frames(3)
	_ok("F1 again goes on", not yard.paused and not yard.menu.visible)
	yard.marks.heard("groan", Vector2(_at().x - 9, _at().y), 2.0, 0.6)
	await _frames(3)
	_keep("mark")
	yard.menu.set.ears = false
	yard._settings()
	_ok("the switch turns marks off", not yard.marks.on)
	await _frames(2)
	_keep("no_mark")
	yard.menu.set.ears = true
	yard._settings()
	yard.menu.set.steer = "walk"
	_move(Vector2(640, 100))
	await _frames(3)
	_press(Vector2(1000, 330), MOUSE_BUTTON_RIGHT)
	await _secs(1.0)
	_ok("looks where it walks", absf(angle_difference(yard.world.view("p1").me.facing, -PI / 2)) > 0.6)
	_move(Vector2(640, 200))		# not on the goals: over a plate nobody looks
	_key(KEY_CTRL, true)
	await _secs(1.5)
	_ok("Ctrl looks to the pointer", absf(angle_difference(yard.world.view("p1").me.facing, -PI / 2)) < 0.9)
	_key(KEY_CTRL, false, true)
	yard.menu.set.steer = "pointer"
	yard.menu.set.text = 150
	yard._settings()
	await _frames(4)
	_keep("large_text")
	_key(KEY_ESCAPE)
	await _frames(3)
	_keep("break_large")
	_key(KEY_ESCAPE)
	await _frames(2)
	yard.running = false
	yard._rest_screen(true)
	yard.menu.end_page({"how": "through", "count": {"seconds": 1291, "woken": 17, "killed": 9, "shots": 6, "found": 21, "down": {"p1": 1}, "back": 1}}, "p1")
	yard.menu.set.text = 100
	yard.menu._again.call()
	await _frames(3)
	_keep("end")
	_key(KEY_ENTER)
	await _frames(4)
	_ok("Again begins anew", yard.running and yard.world.time < 3.0)
	yard.picture.news([{"kind": "throw", "thing": "bottle", "from": Vector2(0, 0), "to": Vector2(5, 5)}, {"kind": "back", "text": "x"}])
	await _frames(3)
	_ok("all is there after a fall", yard.picture._figures.size() > 0)
	print("%d wrong" % bad)
	quit(1 if bad > 0 else 0)


func _ok(what: String, yes: bool) -> void:
	print("ok   " if yes else "BAD  ", what)
	bad += 0 if yes else 1


func _at() -> Vector2:
	var at = yard.world.view("p1").me.at
	return at if at is Vector2 else Vector2(at[0], at[1])


func _nearest_spot():
	var best = null
	var v: Dictionary = yard.picture.view
	for id in v.spots:
		var at := Vector2(v.spots[id].at[0], v.spots[id].at[1])
		var d := at.distance_to(_at())
		if d > 2.0 and d < 14.0 and not v.spots[id].get("searched", false) and (best == null or d < best[2]):
			best = [id, at, d]
	return best


func _until(what: Callable, s: float) -> void:
	var till: float = yard.world.time + s
	while yard.running and yard.world.time < till and not what.call():
		await process_frame


## Where a place on the ground is in the window.
func _on(at: Vector2, high := 0.0) -> Vector2:
	return yard.picture.camera.unproject_position(Vector3(at.x, high, at.y))


## Seconds of the rules, because a slow computer shows few pictures in one.
func _secs(s: float) -> void:
	var till: float = yard.world.time + s
	while yard.running and yard.world.time < till:
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _move(at: Vector2) -> void:
	mouse = at
	DisplayServer.warp_mouse(Vector2i(at))		# where the pointer is, the engine asks the system
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)


func _press(at: Vector2, button: int, shift := false) -> void:
	for down in [true, false]:
		_button(at, button, down, shift)


func _button(at: Vector2, button: int, down: bool, shift := false) -> void:
	_move(at)
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = button
	e.pressed = down
	e.shift_pressed = shift
	Input.parse_input_event(e)


func _key(code: int, only_down := false, only_up := false) -> void:
	for down in [true, false]:
		if only_down and not down or only_up and down:
			continue
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)


func _keep(name_of: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, name_of])
