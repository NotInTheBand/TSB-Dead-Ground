extends SceneTree
## Pictures of a city from above and with a person's sight, and what building it costs.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1280x720 --script dev/city.gd -- <folder> [x z zoom ...]
var lib
var streets
var town
var sight


func _initialize() -> void:
	lib = load("res://dead_ground/lib.gd").new()
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "drive":
		await _drive()
		return
	if args[0] == "night":
		await _night(args)
		return
	var places := []
	for i in range(1, args.size() - 2, 3):
		places.append([Vector2(float(args[i]), float(args[i + 1])), float(args[i + 2])])
	var at: Vector2 = places[0][0]
	var town: String = "country" if at.y < 750 or at.y > 1730 and at.y < 2620 or absf(at.x) > 600 or at.y > 3130 or at.x < -400 else "ostrel" if at.y < 2000 else "studyonsk"
	var scene: Dictionary = load("res://dev/tests/city.gd").scene([at.x, at.y], {"land": {"places": [], "cities": [{"id": town}]}, "size": [at.x - 150, at.y - 150, at.x + 150, at.y + 150]})
	var t := Time.get_ticks_msec()
	var p = load("res://dead_ground/body_yard/picture.gd").new()
	root.add_child(p)
	p.setup(lib, scene, {"quality": 1})
	print("the picture without houses: %d ms" % (Time.get_ticks_msec() - t))
	t = Time.get_ticks_msec()
	p.streets.all_at_once(at)
	print("everything around at once: %d ms, %d blocks, %d houses, %d moulds, %d nodes" % [Time.get_ticks_msec() - t, p.streets.awake.size(), p.town.houses.size(), p.streets._moulds.size(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	for k in p.streets.times:
		var x: Array = p.streets.times[k]
		print("  %-8s %5d times, %.2f ms each, %.1f at most" % [k, x[0], x[2] / 1000.0 / x[0], x[1] / 1000.0])
	p.set_process(false)
	for i in places.size():
		var c: Camera3D = p.camera
		var to := Vector3(places[i][0].x, 0, places[i][0].y)
		c.position = to + Vector3(0, sin(p.PITCH), cos(p.PITCH)) * places[i][1]
		c.look_at(to)
		c.far = 600
		p.sight.show_all(true)
		RenderingServer.global_shader_parameter_set("night_on", 0.0)
		for k in 4:
			await process_frame
		root.get_texture().get_image().save_png("%s/city_%d.png" % [args[0], i])
		print("%s: %d calls, %d points, %.0f MB for the graphics card" % [places[i], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	quit()


## By car along the great street, 60 pictures a second: what each one costs besides drawing it. "drive" instead of a folder.
func _drive() -> void:
	var at := Vector2(0, 760)
	var scene: Dictionary = load("res://dev/tests/city.gd").scene([at.x, at.y], {"size": [-200, 700, 200, 1100]})
	var p = load("res://dead_ground/body_yard/picture.gd").new()
	root.add_child(p)
	var t := Time.get_ticks_msec()
	p.setup(lib, scene, {"quality": 1})
	print("loading: %d ms" % (Time.get_ticks_msec() - t))
	p.streets.all_at_once(at)
	p.streets.times = {}
	await process_frame
	var took := {"houses that come and go": [], "looking": [], "town": []}
	for i in 60 * 20:
		at.y += 0.25
		t = Time.get_ticks_usec()
		p.streets.frame(at)
		took["houses that come and go"].append(Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
		p.sight.look(at, 1.57, {"wide": 1.75, "far": 32.0, "near": 3.0, "most": 60.0}, 0.5)
		took.looking.append(Time.get_ticks_usec() - t)
		t = Time.get_ticks_usec()
		p.town.open_for([at], tan(p.PITCH))
		p.town.frame(0.016, i * 0.016, p.sight)
		took.town.append(Time.get_ticks_usec() - t)
		if i % 4 == 0:
			await process_frame
	for k in took:
		took[k].sort()
		print("%-24s %.2f ms in the middle, %.2f for one in a hundred, %.1f at most" % [k, took[k][600] / 1000.0, took[k][1188] / 1000.0, took[k][-1] / 1000.0])
	for k in p.streets.times:
		var x: Array = p.streets.times[k]
		print("  %-8s %5d times, %.2f ms each, %.1f at most" % [k, x[0], x[2] / 1000.0 / x[0], x[1] / 1000.0])
	print("%d houses there, %d nodes, %.0f MB" % [p.town.houses.size(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), OS.get_static_memory_usage() / 1048576.0])
	quit()


## A person with a torch at night, who walks away and comes back: is the place still as they left it? "night <folder> x z"
func _night(args: Array) -> void:
	var at := Vector2(float(args[2]), float(args[3]))
	var scene: Dictionary = load("res://dev/tests/city.gd").scene([at.x, at.y], {"size": [-1200, 0, 1200, 3800], "light": {"night": true}})
	var p = load("res://dead_ground/body_yard/picture.gd").new()
	root.add_child(p)
	p.setup(lib, scene, {"quality": 2})
	p.streets.all_at_once(at)
	p.set_process(false)
	var n := 0
	for leg in [[at, -1.57, 1], [at, 1.2, 1], [at + Vector2(0, 30), 1.57, 0], [at + Vector2(0, 190), 1.57, 0], [at + Vector2(0, 400), 1.57, 1], [at + Vector2(0, 190), -1.57, 0], [at + Vector2(0, 8), 1.57, 1]]:
		at = leg[0]
		p.streets.all_at_once(at)
		for k in 12:
			p.sight.look(at, leg[1], {"wide": 1.75, "far": 32.0, "near": 3.0, "most": 60.0}, 0.0)
			p.town.open_for([at], tan(p.PITCH))
			p.town.frame(0.1, k * 0.1, p.sight)
			await process_frame
		var to := Vector3(at.x, 0, at.y)
		p.camera.position = to + Vector3(0, sin(p.PITCH), cos(p.PITCH)) * 60.0
		p.camera.look_at(to)
		p.camera.far = 400
		await process_frame
		await process_frame
		if leg[2]:
			root.get_texture().get_image().save_png("%s/night_%d.png" % [args[1], n])
			n += 1
	p.sight._all_view.get_texture().get_image().get_region(Rect2i(1000, 700, 400, 700)).save_png("%s/known.png" % args[1])
	quit()
