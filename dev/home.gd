extends SceneTree
## The safehouse in the real window: to the counter, hire by the buttons, choose on the plates, order, and out through the gate.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/home.gd -- <folder>

var yard
var folder := "/tmp/home"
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
	yard.menu.set.merge({"scene": "echo_home", "name": "Hartley", "role": "driver", "text": 100, "quality": 1, "full": false}, true)
	yard._settings()
	yard.menu.start_page()
	await process_frame
	yard.set_process(false)
	yard.begin()
	var w = yard.world
	var crew = yard.scenes.guests.crew
	await _pass(1.0)
	await _keep("begin")
	await _walk(Vector2(-1, 2))
	await _keep("signs")
	crew.jobs.found(1100)
	await _walk(crew.world.place("counter"))
	yard.wish({"do": "use", "target": "crew", "how": "counter"})
	await _pass(0.4)
	_ok("the counter is there", yard.plates.counter.visible)
	await _press("pick_timur")
	await _press("pick_kostya")
	await _keep("counter")
	_ok("a click on it is no order to walk", yard._over_plate(yard.plates.counter.get_global_rect().get_center()))
	await _press("buy")
	await _pass(0.5)
	_ok("two men, and it has closed", w.view("p1").me.get("men", []).size() == 2 and not yard.plates.counter.visible)
	await _walk(Vector2(16, 6))
	await _pass(4.0)
	yard.screen.press_own("timur")
	yard.screen.press_own("kostya", true)
	await _pass(0.3)
	await _keep("men")
	yard.wish({"do": "go", "at": Vector2(8, 6), "who": ",".join(["p1"] + yard.hand.chosen)})
	await _pass(5.0)
	await _keep("three_sent")
	_ok("each at a place of his own", crew.world.at("timur").distance_to(crew.world.at("kostya")) > 0.8 and crew.world.at("timur").distance_to(w.s.heroes.p1.at) > 0.8 and crew.world.at("timur").distance_to(Vector2(8, 6)) < 4.0)
	yard.screen.press("order.hold")
	yard.screen.press("men.fire")
	_ok("two clicks: hold, and don't shoot", not crew.hired.m.timur.fire and crew.hired.m.timur.order == "hold")
	yard.wish({"do": "follow", "who": "timur,kostya"})
	yard.hand.click("p1")
	yard.wish({"do": "go", "at": Vector2(36, 12), "run": true})
	for i in 900:
		if not yard.running:
			break
		if not yard.screen.offers().is_empty():
			yard.screen.take_offer(yard.screen.offers()[0].id)
		await _pass(0.05)
	await _keep("out")
	_ok("out through the gate", not yard.running)
	print("%d wrong" % wrong)
	quit(1 if wrong > 0 else 0)


func _walk(to: Vector2) -> void:
	yard.wish({"do": "go", "at": to, "run": true})
	for i in 1200:
		if yard.world.s.heroes.p1.at.distance_to(to) < 0.8:
			return
		await _pass(0.05)
	_ok("got to %s" % to, false)


func _press(what: String) -> void:
	var b = yard.plates.counter.find_child(what, true, false)
	_ok("button " + what, b != null and not b.disabled)
	if b != null:
		b.pressed.emit()
	await _pass(0.2)


func _pass(seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		yard._process(0.05)
		if i % 60 == 59:
			await process_frame


func _keep(what: String) -> void:
	for i in 4:
		yard._process(0.02) if yard.running else null
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, what])
