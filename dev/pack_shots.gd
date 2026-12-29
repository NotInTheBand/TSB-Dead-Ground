extends SceneTree
## Pictures of the backpack from finding it to dropping it, with the real rules and nobody at the keyboard:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 --script dev/pack_shots.gd -- <folder> [role]

const STEPS := [	# [seconds until a picture, its name, looks there from now on, wish or a call on the screen]
	[1.0, "0_lies_there", [6.4, 6.3], {}],
	[3.5, "1_worn", null, "take"],
	[0.3, "2_open", null, "fill"],
	[0.7, "3_moving", null, {"do": "pack", "n": 6}],
	[2.0, "4_full", null, "full"],
	[2.5, "5_away", [4, 12], {"do": "go", "at": [4, 11], "run": true}],
	[3.0, "6_dropped", null, "drop"]]

var folder := "/tmp/pack"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred(args[1] if args.size() > 1 else "driver")


func _go(role: String) -> void:
	var yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	yard.set_script(load("res://dev/yard_with_all.gd"))
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.level = "normal"
	yard.menu.set.role = role
	yard._settings()
	yard.which = "cooper_street"
	yard.begin()
	var w = yard.world
	var h: Dictionary = w.s.heroes.p1
	w.things.give(w, h, "torch", 1)
	h.torch = true
	yard.ground.take("p1")
	yard.ground.put("p1", "hero", Vector2(4.5, 4), 0.8, {"role": role})
	w.body.tick(0.05)
	w.tick(0.05)
	w.s.talks = []
	w.news("p1")
	yard.voices.wipe()
	yard.picture._first = true
	yard.picture.zoom = 24.0
	var look: Array = [6.4, 6.3]
	for step in STEPS:
		if step[2] != null:
			look = step[2]
		var no := ""
		match step[3]:
			"take": no = w.wish("p1", {"do": "use", "target": w.s.things.keys()[0]})
			"fill":
				for t in ["tin", "dressing", "bottle", "parts"]:
					w.things.give(w, h, t, 2)
				w.things.put(w, h.pack.holds, "tin", 2)
				w.things.put(w, h.pack.holds, "parts", 1)
				yard.screen.pack.press()
			"full":
				for t in ["bottle", "tin", "pistol_rounds", "dressing", "parts", "stim", "overshoes"]:
					w.things.give(w, h, t, 3)
			"drop":
				yard.screen.pack.shut()
				no = w.wish("p1", {"do": "pack", "how": "drop"})
				w.wish("p1", {"do": "go", "at": [1, 9]})
			_:
				if not step[3].is_empty():
					no = w.wish("p1", step[3])
		if no != "":
			print(step[1], ": ", no)
		for i in int(step[0] / 0.05):
			if i % 4 == 0:
				w.wish("p1", {"do": "look", "at": look})
			yard._step()
			yard.picture.bottom = yard._card_top()
			yard.picture.frame(0.025, 0.5)
			yard.picture.frame(0.025, 1.0)
			if i % 5 == 0:
				await process_frame
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [folder, role, step[1]])
	quit()
