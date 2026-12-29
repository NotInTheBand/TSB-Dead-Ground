extends SceneTree
## The paper map of the large land: opens, moves, takes marks, and what it costs.
##   godot --headless --path . --script dev/tests/large_map.gd [-- <folder for pictures>, then with a window and not headless]

const Views = preload("res://dev/screen_views.gd")
const START := Vector2(0, 780)

var kit
var screen
var asked := []
var wishes := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_run.call_deferred()


func _view(at: Vector2, facing: float) -> Dictionary:
	var v: Dictionary = Views.of("normal")
	v.me.at = [at.x, at.y]
	v.me.facing = facing
	v.friends = [v.friends[2]]
	v.seen = {"p4": {"kind": "hero", "at": [at.x + 12, at.y - 6]}}
	v.goals = [{"id": "a", "text": "Get to the river", "done": false, "at": [0, 2190]}]
	return v


func _press(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k as Key
		e.keycode = k as Key
		e.pressed = down
		root.push_input(e)


func _mouse(at: Vector2, button: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = button as MouseButton
	e.pressed = down
	root.push_input(e)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_mouse(at, button, true)
	_mouse(at, button, false)


func _shot(folder: String, called: String) -> void:
	if folder == "":
		return
	RenderingServer.render_loop_enabled = true
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(folder.path_join(called + ".png"))
	RenderingServer.render_loop_enabled = false


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if not args.is_empty() else ""
	root.size = Vector2i(1280, 720)
	screen = kit.lib.of("screen/screen").new()
	root.add_child(screen)
	screen.setup(kit.lib)
	screen.wished.connect(func(w) -> void: wishes.append(w))
	screen.map_pressed.connect(func(at) -> void: asked.append(at))
	await process_frame
	var big = screen.large_map
	screen.set_scene(Views.scene())
	screen.show_view(Views.of("normal"))
	_press(KEY_M)
	kit.ok("a small place has no large map", not big.is_open())

	var t := Time.get_ticks_usec()
	screen.set_scene(kit.lib.json("data/scenes/map_2"))
	kit.ok("the paper is ready in %.0f ms: %d houses, %d roads" % [(Time.get_ticks_usec() - t) / 1000.0, screen.map._houses.size(), screen.map.scene.ways.size()],
		screen.map._houses.size() > 1800 and screen.map.scene.ways.size() > 100)
	# down Ostrel's street, looking about
	var slowest := 0.0
	var all := 0.0
	for i in 300:
		t = Time.get_ticks_usec()
		screen.show_view(_view(START + Vector2(0, i * 2.0), PI / 2 + sin(i / 25.0) * 1.3))
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		slowest = maxf(slowest, ms)
		all += ms
	kit.ok("a view costs %.2f ms, %.1f at most" % [all / 300, slowest], all / 300 < 1.5)
	await _shot(folder, "corner")

	_press(KEY_M)
	kit.ok("the key opens it", big.is_open())
	await process_frame
	kit.ok("it begins at oneself", big.mid.distance_to(Vector2(0, 1378.0)) < 1.0)
	kit.ok("the street was seen, the next quarter wasn't", big.sheet.knows(Vector2(0, 1000)) and not big.sheet.knows(Vector2(-300, 1000)))
	await _shot(folder, "near")
	var there := Vector2(700, 300)
	var place: Vector2 = big.place_of(there)
	_mouse(there, MOUSE_BUTTON_WHEEL_UP, true)
	kit.ok("the wheel keeps the place under the pointer", place.distance_to(big.place_of(there)) < 0.5)
	_click(there)
	kit.ok("a click makes a mark", big.marks.size() == 1 and big.marks[0].distance_to(place) < 0.5 and asked.is_empty())
	_click(there + Vector2(3, 0))
	kit.ok("a click on it takes it away", big.marks.is_empty())
	_click(there)
	wishes.clear()
	_click(there, MOUSE_BUTTON_RIGHT)
	kit.ok("a right click sends the person", wishes.size() == 1 and wishes[0].do == "go")
	var mid: Vector2 = big.mid
	_mouse(there, MOUSE_BUTTON_LEFT, true)
	var e := InputEventMouseMotion.new()
	e.position = there + Vector2(-100, 0)
	e.global_position = e.position
	root.push_input(e)
	_mouse(e.position, MOUSE_BUTTON_LEFT, false)
	kit.ok("dragging moves it and marks nothing", absf(big.mid.x - mid.x - 100.0 / big.zoom) < 0.5 and big.marks.size() == 1)
	for i in 20:
		_mouse(there, MOUSE_BUTTON_WHEEL_DOWN, true)
	kit.ok("the whole land fits", big.zoom <= big.sheet.whole(big.where.size) + 0.001 and big.where.size.y >= 3799 * big.zoom)
	await _shot(folder, "far")
	_press(KEY_ESCAPE)
	kit.ok("Esc closes it", not big.is_open())
	_click(screen.map.p.global_position + screen.map.p.solid[0].get_center())
	kit.ok("a click on the map in the corner opens it", big.is_open())
	_click(Vector2(5, 300))
	kit.ok("a click beside it closes it", not big.is_open())

	_press(KEY_M)
	_press(KEY_M)
	kit.ok("the same key closes it", not big.is_open())
	t = Time.get_ticks_usec()
	var part = kit.lib.of("together/window_part")
	var bytes: PackedByteArray = part.to_bytes(screen.kept())
	var took := (Time.get_ticks_usec() - t) / 1000.0
	var marks: Array = big.marks.duplicate()
	var corner: PackedByteArray = screen.map._points.duplicate()
	screen.set_scene(kit.lib.json("data/scenes/map_2"))
	kit.ok("what was seen takes %d bytes to keep, and %.1f ms" % [bytes.size(), took], not big.sheet.knows(Vector2(0, 1000)) and big.marks.is_empty() and bytes.size() < 20000 and took < 15.0)
	screen.take_kept(part.from_bytes(bytes))
	var gone := range(corner.size()).filter(func(i): return corner[i] > screen.map._points[i]).size()
	kit.ok("and comes back, on both maps, with the mark", big.sheet.knows(Vector2(0, 1000)) and gone == 0 and corner.count(255) > 1000 and big.marks.size() == 1 and big.marks[0].distance_to(marks[0]) < 0.01)
	kit.done(self)
