extends SceneTree
## The things of one of a player's people, with real clicks and keys: the real window and the real rules.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/their_things.gd -- <folder>

var yard
var folder := "/tmp/their_things"
var wrong := 0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		folder = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred()


func _ok(what: String, yes: bool) -> void:
	print("%s  %s" % ["ok" if yes else "NOT OK", what])
	wrong += 0 if yes else 1


func _go() -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.menu.set.merge({"name": "Hartley", "role": "driver", "text": 100, "quality": 1, "full": false}, true)
	yard._settings()
	await process_frame
	yard.set_process(false)
	yard.scenes.playing = "try_camps"
	yard.menu.set.scene = "try_camps"
	yard.begin()
	var w = yard.truth()
	var crew = yard.scenes.guests.crew
	var gear = crew.gear
	var h: Dictionary = w.s.heroes.p1
	w.pack.put_on(w, h, "rucksack", [{"thing": "tin", "count": 2}])
	w.things.give(w, h, "plate", 1)
	await _pass(4.0)
	yard.picture.zoom = 16.0
	yard.screen.press_own("dacre")
	await _pass(0.3)
	_key(KEY_B)
	await _until(func(): return h.boot == "dacre")
	await _pass(0.3)
	_ok("B with their card in front calls them over", yard.screen.boot.p.visible)
	await _keep("1_things")
	await _click(yard.screen.boot, "boot.9", MOUSE_BUTTON_RIGHT)
	_ok("a right click hands rounds to me", w.things.has(h, "rifle_rounds") == 30 and gear.spare("dacre") == 20)
	await _click(yard.screen.boot, "boot.4", MOUSE_BUTTON_LEFT)
	_ok("a click on the empty place gives them my backpack", gear.m.dacre.pack.get("thing", "") == "rucksack" and h.pack.is_empty())
	await _keep("2_with_a_pack")
	await _click(yard.screen.boot, "boot.share", MOUSE_BUTTON_LEFT)
	_ok("shared out", gear.spare("dacre") > 20 and w.things.has(h, "rifle_rounds") == 0)
	_key(KEY_B)
	await _pass(0.4)
	_ok("B shuts it", h.boot == "" and not yard.screen.boot.p.visible)
	yard.screen.squad.press()
	await _pass(0.5)
	await _keep("3_list")
	yard.screen.squad.press()
	yard.screen.press_own("p1")
	crew.hired.hurt("dacre", 300.0)
	crew.hired.m.dacre.left = 0.1
	await _pass(1.0)
	var at: Vector2 = crew.world.at("dacre")
	yard._right(yard.picture.camera.unproject_position(Vector3(at.x, 0.2, at.y)), false)
	await _pass(6.0)
	print("   at hand: ", yard.picture.view.at_hand)
	await _keep("4_dead")
	w.wish("p1", {"do": "use", "target": "dacre", "how": "boot"})
	await _pass(1.6)
	await _keep("5_what_is_left")
	print("%d wrong" % wrong)
	quit(1 if wrong > 0 else 0)


func _key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		root.push_input(e)


func _click(part, id: String, button: int) -> void:
	var at: Vector2 = (part.p.spots[id] as Rect2).get_center()
	var over := InputEventMouseMotion.new()
	over.position = at
	root.push_input(over)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = at
		e.pressed = down
		root.push_input(e)
	await _pass(0.3)


func _until(what: Callable) -> void:
	for i in 500:
		if what.call():
			return
		await _pass(0.05)
	_ok("it came", false)


func _pass(seconds: float) -> void:
	RenderingServer.render_loop_enabled = false		# only what is kept has to be drawn
	for i in roundi(seconds / 0.05):
		yard._process(0.05)
		if i % 20 == 19:
			await process_frame


func _keep(what: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		yard._process(0.02)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, what])
