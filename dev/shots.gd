extends SceneTree
## Takes pictures of set moments, without anybody at the keyboard:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1280x720 --script dev/shots.gd -- <folder> [moment ...]
## With "real" before a moment's name nothing changes; the moments come from stand_in.gd, so that they always look the same.

var lib
var yard
var world
var folder := "/tmp/shots"
var only := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
		only = args.slice(1)
	DirAccess.make_dir_recursive_absolute(folder)
	lib = load("res://dead_ground/lib.gd").new()
	_go.call_deferred()


func _go() -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.set_process(false)
	await _wait(4)
	if _wants("menu"):
		await _wait(10)
		_keep("menu")
	yard.menu.set.name = "Hartley"
	yard.menu.set.quality = 0 if only.has("low") else 1
	yard.menu.set.role = "driver"
	yard._settings()
	yard.menu.shut()
	yard._stop()
	yard.ground = lib.of("body_yard/ground").new()
	yard.ground.setup(yard.scene())
	world = load("res://dev/stand_in.gd").new()
	yard.players = [{"id": "p1", "name": "Hartley", "role": "driver"}]
	world.setup(lib, yard.ground, yard.scene(), yard.players, 1)
	yard.world = world
	yard._picture()
	if only.has("screen") or only.is_empty():
		if ResourceLoader.exists("res://dead_ground/screen/screen.gd"):
			yard.screen = lib.of("screen/screen").new()
			yard._over.add_child(yard.screen)
			yard.screen.setup(lib)
			yard.screen.set_scene(yard.scene())
	for m in ["town", "yard", "street", "stale", "night_window", "house", "kitchen", "chemist", "workshop", "post", "voices", "shot", "crowd", "roles", "behind", "gait", "cars", "sounds", "weapons"]:
		if _wants(m):
			await call("_" + m)
			_keep(m)
	quit()


func _wants(m: String) -> bool:
	var named := only.filter(func(n): return n not in ["low", "screen"])
	return named.is_empty() or named.has(m)


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _keep(m: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, m])
	print("%s: %d calls, %d points" % [m, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


## Lets time pass in steps of a tick, whatever the real one is.
func _run(seconds: float) -> void:
	for i in int(seconds / 0.05):
		yard.ground.tick(0.05)
		world.tick(0.05)
		var v: Dictionary = world.view("p1")
		yard.picture.show_view(v, yard.ground.sees)
		yard.picture.news(world.news("p1"))
		if yard.screen != null:
			yard.screen.show_view(v)
		if yard.screen != null:
			yard.picture.bottom = yard.screen.top
		yard.picture.lead = Vector2.from_angle(world.facing) * 5.0
		yard.picture.frame(0.025, 0.5)
		yard.picture.frame(0.025, 1.0)
		if i % 4 == 0:
			await process_frame
	await _wait(2)


func _stand(at: Vector2, look: Vector2, seconds := 1.5) -> void:
	world.place(at, (look - at).angle())
	yard.picture._first = true
	await _run(seconds)


## Every mark for something heard, and the line of one's own noise.
func _sounds() -> void:
	await _street()
	var me := Vector2(yard.picture.view.me.at[0], yard.picture.view.me.at[1])
	for h in [["shot", -2.2, 40.0, 14.0, 1.0], ["groan", 3.0, 9.0, 2.0, 0.6], ["engine", 1.9, 60.0, 40.0, 0.5], ["step", 1.0, 6.0, 1.0, 0.2], ["voice", 0.1, 12.0, 4.0, 0.6], ["knock", -0.9, 14.0, 5.0, 0.7]]:
		yard.marks.heard(h[0], me + Vector2.from_angle(h[1]) * h[2], h[3], h[4])
	yard.marks.own("shot", me, 9.0)
	yard.picture.frame(0.3, 1.0)
	await _wait(2)


## The five weapons in the hand, low and aimed, and on the ground, from near and from as far as in play.
func _weapons() -> void:
	var i := 0
	for id in ["pistol", "pistol_quiet", "pistol_long", "spade", "crowbar"]:
		for n in 2:
			world.others["%s%d" % [id, n]] = {"kind": "hero", "at": Vector2(-1.4 + i * 1.2, 23.6 + n * 1.7), "facing": PI if n == 1 else 1.1, "act": ["stand", "shoot" if id.begins_with("pistol") else "blow"][n], "look": {"role": "medic", "weapon": id}, "state": "up"}
		world.lying[id] = {"thing": id, "count": 1, "at": [-1.4 + i * 1.2, 26.2]}
		i += 1
	await _stand(Vector2(0, 21.0), Vector2(0, 30), 1.2)
	for zoom in [34.0, 9.0]:
		yard.picture.zoom = zoom
		yard.picture.pan = Vector2(1, -0.2) if zoom < 20.0 else Vector2.ZERO
		await _run(0.9)
		if zoom > 20.0:
			_keep("weapons_play")
	# the one that leans in the yard of the first scene
	await _stand(Vector2(-13, 4.2), Vector2(-14.2, 2), 1.2)
	yard.picture.zoom = 9.0
	yard.picture.pan = Vector2.ZERO
	await _run(0.9)
	_keep("weapons_wall")
	await _stand(Vector2(0, 21.0), Vector2(0, 30), 1.2)
	yard.picture.pan = Vector2(1, -0.2)
	await _run(0.9)
	yard.picture.zoom = 34.0
	yard.picture.pan = Vector2.ZERO
	await _wait(1)


func _town() -> void:
	yard.picture.sight.show_all(true)
	yard.picture.view = {}
	yard.picture.focus = Vector2(2, 84)
	yard.picture.zoom = 78.0
	yard.picture._move_camera(0.0, Vector2(2, 84))
	await _wait(6)
	yard.picture.zoom = 34.0


func _yard() -> void:
	await _stand(Vector2(0, -9.4), Vector2(-8, -3), 0.4)
	world.wish("p1", {"do": "look", "at": [-12, -6]})
	await _run(1.6)


func _street() -> void:
	await _stand(Vector2(1, 17), Vector2(1, 40), 0.3)
	world.wish("p1", {"do": "go", "at": [1, 27.5], "run": false})
	await _run(5.4)


func _stale() -> void:
	await _street()
	world.others.street_1.at = Vector2(2.6, 33.5)
	await _run(0.6)
	world.wish("p1", {"do": "look", "at": [14, 24]})
	await _run(1.4)


func _night_window() -> void:
	await _stand(Vector2(-2, 39), Vector2(9, 47))


func _house() -> void:
	world.door("no_7_inner", true)
	await _stand(Vector2(-10, 84.5), Vector2(-14, 74), 0.6)
	world.wish("p1", {"do": "go", "at": [-13.4, 80], "run": false})
	world.wish("p1", {"do": "look", "at": [-20, 79]})
	await _run(3.2)


func _kitchen() -> void:
	await _stand(Vector2(1, 134), Vector2(0, 150))


func _chemist() -> void:
	world.door("chemist_door", true)
	await _stand(Vector2(-10, 117), Vector2(-17, 121))


func _workshop() -> void:
	await _stand(Vector2(10.5, 111), Vector2(17, 107))


func _post() -> void:
	await _stand(Vector2(0, 188), Vector2(0, 199))


func _voices() -> void:
	world.friends = [{"id": "p2", "name": "Okafor", "role": "signaller", "health": 80, "state": "up", "left": 0, "seen": true, "heard": null}, {"id": "p3", "name": "Lindqvist", "role": "medic", "health": 55, "state": "down", "left": 40, "seen": false, "heard": {"at": [-9, 53], "off": 4.0, "age": 1.0}}]
	world.others.p2 = {"kind": "hero", "at": Vector2(3, 62), "facing": 2.0, "act": "stand", "look": {"role": "signaller", "weapon": "crowbar"}, "state": "up"}
	await _stand(Vector2(0, 56), Vector2(1, 70), 1.0)
	world.told = [{"kind": "say", "who": "p2", "name": "Okafor", "how": "near", "text": "He is just standing there. Why is he just standing there?", "seconds": 5, "at": [3, 62], "off": 0.0},
		{"kind": "say", "who": "p3", "name": "Lindqvist", "how": "typed", "text": "I'm behind the red one, come here", "seconds": 5, "at": [-6, 50], "off": 4.0},
		{"kind": "noise", "what": "glass", "at": [6, 49], "off": 4.0, "loud": 0.8}]
	await _run(0.6)


func _shot() -> void:
	world.others.near = {"kind": "infected", "type": "stander", "at": Vector2(0.6, 30.6), "facing": -1.6, "act": "come", "look": {"clothes": "work_blue"}, "state": "awake"}
	world.others.near_2 = {"kind": "infected", "type": "stander", "at": Vector2(-2.6, 33), "facing": -1.2, "act": "hurry", "look": {"clothes": "coat_white"}, "state": "awake"}
	await _stand(Vector2(0, 25), Vector2(0.6, 31), 1.0)
	yard.picture.effects.stain(Vector2(1.3, 29), 0.9)
	yard.picture.effects.stain(Vector2(-1.3, 28), 0.5)
	world.told = [{"kind": "shot", "from": [0, 25], "to": [0.6, 30.6]}, {"kind": "hit", "who": "near", "at": [0.6, 30.6], "by": "p1"}]
	world.act = "shoot"
	yard.ground.tick(0.05)
	yard.picture.show_view(world.view("p1"), yard.ground.sees)
	yard.picture.news(world.news("p1"))
	yard.picture.frame(0.02, 1.0)
	await _wait(2)
	world.act = ""


func _crowd() -> void:
	var clothes := ["soldier", "coat_grey", "coat_brown", "coat_white", "sheepskin", "work_yellow", "work_blue", "coat_red", "coat_green"]
	var acts := ["stand", "wander", "come", "hurry", "grab", "hit", "lie", "sit", "crawl", "rise"]
	for i in 30:
		world.others["c%d" % i] = {"kind": "infected" if i < 20 else "person", "type": ("stander_helmet" if i == 4 else "stander") if i < 20 else "person", "at": Vector2(-5 + (i % 10) * 1.25, 24 + (i / 10) * 2.4), "facing": 1.57 if i % 3 else 2.4,
			"act": acts[i % 10] if i < 20 else ["stand", "walk", "run", "creep", "search", "kneel", "down", "blow", "sit", "stand"][i % 10], "look": {"clothes": clothes[i % 9]}, "state": ""}
	await _stand(Vector2(0, 20.5), Vector2(0, 30), 1.2)
	yard.picture.zoom = 24.0
	yard.picture.pan = Vector2(0, 5)
	await _run(1.0)
	yard.picture.zoom = 34.0
	yard.picture.pan = Vector2.ZERO
	for i in 30:
		world.others.erase("c%d" % i)


func _roles() -> void:
	var i := 0
	for r in ["signaller", "medic", "driver", "scout"]:
		world.others["r" + r] = {"kind": "hero", "at": Vector2(-3 + i * 2, 24), "facing": -0.9, "act": "stand", "look": {"role": r, "weapon": ["pistol", "spade", "crowbar", "pistol_long"][i]}, "state": "up"}
		world.others["s" + r] = {"kind": "hero", "at": Vector2(-3 + i * 2, 26.5), "facing": 1.57, "act": ["run", "walk", "creep", "search"][i], "look": {"role": r, "weapon": "pistol"}, "state": "up"}
		i += 1
	world.others.dead = {"kind": "infected", "type": "stander", "at": Vector2(5, 25), "facing": 1.57, "act": "stand", "look": {"clothes": "soldier"}, "state": ""}
	await _stand(Vector2(0, 20.5), Vector2(0, 30), 1.2)
	yard.picture.zoom = 16.0
	yard.picture.pan = Vector2(1, 4.5)
	await _run(1.0)
	yard.picture.zoom = 34.0
	yard.picture.pan = Vector2.ZERO
	for r in ["signaller", "medic", "driver", "scout"]:
		world.others.erase("r" + r)
		world.others.erase("s" + r)
	world.others.erase("dead")


## Eight moments of each gait side by side, to see whether legs and arms go where they should.
func _gait() -> void:
	var strip := Image.create_empty(1280, 960, false, Image.FORMAT_RGB8)
	var row := 0
	for how in [["infected", "wander", 0.7], ["infected", "come", 2.2], ["hero", "walk", 1.8], ["hero", "run", 4.5]]:
		for i in 8:
			var id := "g%d%d" % [row, i]
			world.others[id] = {"kind": how[0], "type": "stander" if how[0] == "infected" else "hero", "at": Vector2(-2.0, 24), "facing": 0.5, "act": how[1], "look": {"clothes": "coat_brown", "role": "medic", "weapon": "spade"}, "state": ""}
			if i > 0:
				world.others.erase("g%d%d" % [row, i - 1])
			await _stand(Vector2(0, 20.5), Vector2(0, 30), 0.05)
			for t in 20 + i * 2:
				world.others[id].at += Vector2.from_angle(0.5) * how[2] * 0.05
				yard.ground.tick(0.05)
				world.tick(0.05)
				yard.picture.show_view(world.view("p1"), yard.ground.sees)
				yard.picture.frame(0.025, 0.5)
				yard.picture.frame(0.025, 1.0)
			var at: Vector2 = world.others[id].at
			yard.picture.camera.position = Vector3(at.x, 0.9, at.y) + Vector3(0, sin(0.6), cos(0.6)) * 9.0
			yard.picture.camera.rotation = Vector3(-0.6, 0, 0)
			await _wait(2)
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			strip.blit_rect(im, Rect2i(im.get_width() / 2 - 80, im.get_height() / 2 - 130, 160, 240), Vector2i(i * 160, row * 240))
		world.others.erase("g%d7" % row)
		row += 1
	strip.save_png(folder + "/gait_strip.png")


func _cars() -> void:
	var i := 0
	for m in ["small_car", "estate", "van", "ambulance", "truck", "bus"]:
		world.others["car" + m] = {"kind": "car", "type": "car", "at": Vector2(-5.5 + i * 2.6, 31), "facing": -1.571, "act": "", "look": {"model": m, "paint": "#8c3f36" if i % 2 else "#c8b88f"}, "state": ["whole", "damaged", "whole", "whole", "burnt", "whole"][i]}
		i += 1
	i = 0
	for m in ["woman_a", "woman_b", "man_a", "man_b"]:
		world.others["per" + m] = {"kind": "person", "type": "person", "at": Vector2(-3 + i * 1.6, 24.5), "facing": 1.8, "act": ["talk", "cower", "knock", "look"][i], "look": {"model": m, "coat": ["#6b5a4a", "#6f5550", "#3b4148", "#6a6152"][i], "legs": "#2f3036", "hat": ["", "#5a5f66", "#54493c", ""][i]}, "state": ""}
		world.others["dea" + m] = {"kind": "infected", "type": "stander", "at": Vector2(-3 + i * 1.6, 26.5), "facing": 1.8, "act": "wander", "look": {"model": m, "coat": ["#6b5a4a", "#6f5550", "#3b4148", "#6a6152"][i], "legs": "#2f3036", "hat": ["", "#5a5f66", "#54493c", ""][i]}, "state": ""}
		i += 1
	yard.picture.zoom = 24.0
	await _stand(Vector2(0, 20.5), Vector2(0, 30), 1.5)
	yard.picture.zoom = 34.0


func _behind() -> void:
	await _stand(Vector2(16, 54), Vector2(24, 55))
