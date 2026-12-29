extends SceneTree
## Pictures of what a person carries and does, with the real rules: boot, backpack and plate carrier open, a task on the
## person and at the window's edge, soldiers who shoot.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --fixed-fps 60 --path . --resolution 1920x1080 --script dev/wishes.gd -- <folder> [boot task shots]

var folder := "/tmp/wishes"
var yard
var w


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred(args.slice(1))


func _begin(scene: String, at: Vector2, to: Vector2, zoom: float) -> void:
	yard.which = scene
	yard.begin()
	yard.voices.wipe()
	w = yard.truth()
	w.wish("p1", {"do": "level", "to": "easy"})
	yard.ground.take("p1")
	yard.ground.put("p1", "hero", at, (to - at).angle(), {"role": "driver"})
	w.body.tick(0.05)
	w.tick(0.05)
	w.s.talks = []
	w.news("p1")
	yard.voices.wipe()
	yard.picture._first = true
	yard.picture.zoom = zoom


func _run(seconds: float, look: Vector2) -> void:
	for i in int(seconds / 0.05):
		if i % 4 == 0:
			w.wish("p1", {"do": "look", "at": [look.x, look.y]})
		yard._step()
		yard.picture.bottom = yard._card_top()
		yard.picture.frame(0.025, 0.5)
		yard.picture.frame(0.025, 1.0)
		yard._put_beside(0.05)
		if yard.screen != null:
			yard.screen.refresh(true)
		if i % 5 == 0:
			await process_frame


## Nothing is drawn between two pictures, or a computer without graphics takes minutes for each second (needs --fixed-fps 60).
func _keep(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, name])
	print(name)
	RenderingServer.render_loop_enabled = false


func _go(only: Array) -> void:
	RenderingServer.render_loop_enabled = false
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	yard.set_script(load("res://dev/yard_with_all.gd"))
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.level = "easy"
	yard._settings()
	if only.is_empty() or "boot" in only:
		await _begin("cooper_street", Vector2(4, 64), Vector2(5, 62), 30)
		var h: Dictionary = w.s.heroes.p1
		w.things.give(w, h, "pistol", 1)
		w.things.give(w, h, "spade", 1)
		w.vest.put_on(w, h, "carrier")
		w.things.give(w, h, "pistol_rounds", 44)
		w.things.give(w, h, "plate", 1)
		h.vest.plates = [1, 0]
		await _run(1.0, Vector2(5, 62))
		await _keep("card")
		print(w.wish("p1", {"do": "use", "target": "car_1", "how": ""}))
		await _run(5.0, Vector2(5, 62))
		await _keep("boot")
		w.wish("p1", {"do": "boot", "how": "shut"})
		w.wish("p1", {"do": "vest", "how": "fit"})
		await _run(1.5, Vector2(5, 62))
		await _keep("fit")
	if only.is_empty() or "store" in only:
		var kept: Array = yard.lib.json("data/scenes/echo_home").spots.filter(func(k): return k.get("store", false))
		var id: String = kept[0].id
		var at := Vector2(kept[0].at[0], kept[0].at[1])
		await _begin("echo_home", at + Vector2(-1.0, 0.8), at, 30)
		await _run(0.5, at)
		print(w.wish("p1", {"do": "use", "target": id, "how": ""}))
		await _run(4.0, at)
		await _keep("store")
	if only.is_empty() or "task" in only:
		await _begin("cooper_street", Vector2(3, 98), Vector2(3, 96), 30)
		w.wish("p1", {"do": "use", "target": "truck", "how": "search"})
		await _run(0.7, Vector2(3, 96))
		await _keep("task")
		yard.hand.follows = ""
		yard.picture.follows = ""
		yard.picture.focus += Vector2(34, 0)
		w.s.heroes.p1.doing = {"how": "bandage", "label": "Dressing", "seconds": 9.0, "done": 2.0, "target": "", "at": w.s.heroes.p1.at, "noise": 0.0}
		await _run(0.6, Vector2(3, 96))
		await _keep("task_edge")
	if only.is_empty() or "shots" in only:
		await _begin("front", Vector2(-8, 135), Vector2(0, 118), 44)
		for n in 5:
			w.infected.add(w, {"id": "x%d" % n, "at": [6 + 2 * n, 128], "kind": "stander"})
		for n in 8:
			await _run(0.9, Vector2(0, 118))
			await _keep("shots_%d" % n)
	quit()
