extends SceneTree
## Two of a player's people go for each other, and a right click parts them: the real window and the real rules.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/quarrel.gd -- <folder>

var yard
var folder := "/tmp/quarrel"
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
	var morale = yard.scenes.guests.crew.morale
	await _pass(4.0)
	yard.picture.zoom = 16.0
	for what in ["left_behind", "recruit_died", "hungry"]:
		morale.feels("p1", what, "zakhar")
	morale.begin("dacre", "lyosha", "p1", "recruit_died")
	await _pass(6.0)
	await _keep("1_words")
	await _until(func(): return morale.m.fights.values().any(func(f): return f.step == "fists"))
	for i in 3:
		await _pass(1.1)
		await _keep("2_fists_%d" % i)
	var at: Vector2 = morale.w.at("dacre")
	yard._right(yard.picture.camera.unproject_position(Vector3(at.x, 0.9, at.y)), false)
	await _until(func(): return morale.share("p1") > 0.4)
	await _keep("3_between")
	await _until(func(): return morale.m.fights.is_empty())
	await _pass(0.6)
	await _keep("4_parted")
	_ok("a right click parted them", morale.m.fights.is_empty() and w.news != null and morale.of("p1").why[0].what == "quarrel_ended")
	yard.screen.squad.press()
	await _pass(0.5)
	await _keep("5_list")
	print("%d wrong" % wrong)
	quit(1 if wrong > 0 else 0)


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
