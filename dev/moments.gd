extends SceneTree
## Pictures of the three moments of Bondarnaya Street, on Easy, with the real rules and nobody at the keyboard:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/moments.gd -- <folder> [alley truck chemist]

const MOMENTS := {	# name: [where, looks there, [[seconds until a picture, its name, looks there from now on, wish]], zoom]
	"alley": [[1, 26], [1, 60], [[5.0, "1_heard", null, {"do": "go", "at": [1, 46]}], [18.0, "2_seen", null, {}], [8.0, "3_cross", null, {}]], 44],
	"truck": [[3, 98], [3, 90], [[0.6, "0_before", null, {}], [2.6, "1_cloth", null, {"do": "use", "target": "truck", "how": "search"}], [5.0, "2_turned", [-0.4, 98.4], {"do": "go", "at": [4.5, 98.5]}], [4.5, "3_up", null, {"do": "stance", "to": "creep"}]], 24],
	"chemist": [[0, 106], [-8, 114], [[3.0, "1_steps", null, {"do": "go", "at": [-1, 118]}], [4.5, "2_door", [-8, 117], {}], [11.5, "3_window", [-9, 121.5], {"do": "go", "at": [-3, 122]}]], 34]}

var folder := "/tmp/moments"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred(args.slice(1))


func _go(only: Array) -> void:
	var yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	yard.set_script(load("res://dev/yard_with_all.gd"))
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.level = "easy"
	yard._settings()
	for name in MOMENTS:
		if not only.is_empty() and name not in only:
			continue
		var m: Array = MOMENTS[name]
		yard.which = "cooper_street"
		yard.begin()
		yard.voices.wipe()
		var w = yard.world
		w.wish("p1", {"do": "level", "to": "easy"})
		for thing in ["spade", "torch"]:
			w.things.give(w, w.s.heroes.p1, thing, 1)
		var at := Vector2(m[0][0], m[0][1])
		yard.ground.take("p1")
		yard.ground.put("p1", "hero", at, (Vector2(m[1][0], m[1][1]) - at).angle(), {"role": "driver"})
		w.body.tick(0.05)
		w.tick(0.05)
		w.s.talks = []		# the first lines of the scene, which are over long before
		w.news("p1")
		yard.voices.wipe()
		if name == "truck":
			w.infected.die(w, w.s.infected.street_3, "p1")		# they come past him before
		yard.picture._first = true
		yard.picture.zoom = m[3]
		var look: Array = m[1]
		for step in m[2]:
			if step[2] != null:
				look = step[2]
			if not step[3].is_empty():
				var no: String = w.wish("p1", step[3])
				if no != "":
					print(name, ": ", no)
			for i in int(step[0] / 0.05):
				if i % 4 == 0:
					w.wish("p1", {"do": "look", "at": look})
				yard._step()
				yard.picture.bottom = yard._card_top()
				yard.picture.frame(0.025, 0.5)
				yard.picture.frame(0.025, 1.0)
				if i % 5 == 0:
					await process_frame
			yard.first.visible = false
			for i in 2:
				await process_frame
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [folder, name, step[1]])
			print(name, " ", step[1], " ", w.s.infected.values().filter(func(i): return w.infected.is_awake(i)).map(func(i): return [i.id, i.state, i.at.round()]))
	quit()
