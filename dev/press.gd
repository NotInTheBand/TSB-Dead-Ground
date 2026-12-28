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
	yard.menu.set.merge({"steer": "pointer", "text": 100, "full": false, "quality": 0, "lean": true, "edge": false}, true)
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
	_key(KEY_D, true)
	await _frames(4)
	_key(KEY_D, false, true)
	_ok("D moves the camera", yard.picture.pan.x > 0.5)
	_key(KEY_SPACE)
	await _frames(2)
	_ok("Space comes back", yard.picture.pan == Vector2.ZERO)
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
	_move(Vector2(640, 40))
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
	_move(at)
	for down in [true, false]:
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
