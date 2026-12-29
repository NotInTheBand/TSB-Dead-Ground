extends SceneTree
## The drive between two places of one land in the Yard (docs/FAR.md): how long the picture stands still while places are built
## before the car and taken away behind it, and pictures on the way.
##   HOME=<empty> xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --fixed-fps 60 --script dev/far_look.gd -- <folder>

var folder := "/tmp/far"
var yard
var w
var all := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred()


func _keep(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, name])
	RenderingServer.render_loop_enabled = false
	print("  picture ", name)


## One tick of the rules and three pictures. Gives milliseconds: [the tick, the longest of the pictures].
func _tick() -> Array:
	var from := Time.get_ticks_usec()
	yard._step()
	var a := Time.get_ticks_usec()
	var worst := 0
	for i in 3:
		var b := Time.get_ticks_usec()
		yard.picture.bottom = yard._card_top()
		yard.picture.frame(0.05 / 3.0, (i + 1) / 3.0)
		worst = maxi(worst, Time.get_ticks_usec() - b)
	if w.places._jobs.size() > 0 or yard.picture.town._all.values().any(func(p): return p.job >= 0):
		OS.delay_msec(40)			# the other core has as long as in a game
	return [(a - from) / 1000.0, worst / 1000.0]


func _bring(at: Vector2) -> void:
	yard.ground.take("p1")
	yard.ground.put("p1", "hero", at, 0.0, {"role": "driver"})


func _go() -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	yard.set_script(load("res://dev/yard_with_all.gd"))
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.level = "easy"
	yard._settings()
	RenderingServer.render_loop_enabled = false
	yard.which = "far_try"
	var from := Time.get_ticks_msec()
	yard.begin()
	print("  begun in %d ms, %.0f MB, %d nodes" % [Time.get_ticks_msec() - from, _mb(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	w = yard.world
	w.s.infected.values()
	for i in 20:
		_tick()
	await process_frame
	await _keep("1_echo")
	_bring(Vector2(303, -623.6))
	for i in 20:
		_tick()
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	for i in 100:
		_tick()
	var car = w.guests.filter(func(g): return g.KIND == "town")[0].traffic.cars.patrol
	car.top = 15.0
	for there in ([true, false, true, false] if not "short" in OS.get_cmdline_user_args() else [true]):
		var goal := Vector2(1292, 851.6) if there else Vector2(320, -629.6)
		w.wish("p1", {"do": "go", "at": goal})
		var ticks := []
		var pictures := []
		yard.picture.town.longest = {}
		var least := INF
		for k in 20 * 300:
			var t := _tick()
			ticks.append(t[0])
			pictures.append(t[1])
			if k % 40 == 0:			# draws now and then, or what waits for the graphics card piles up and stops a picture at the end
				RenderingServer.render_loop_enabled = true
				await process_frame
				await process_frame
				RenderingServer.render_loop_enabled = false
			if k == 1600:
				await _keep("2_road_%s_%d" % [there, all.size()])
			if yard.picture.town.nearest != INF and k > 20:
				least = minf(least, yard.picture.town.nearest)
			if k == 20:
				yard.picture.town.nearest = INF
			if car.at.distance_to(goal) < 8.0 and car.speed < 0.5:
				break
		all.append(there)
		ticks.sort()
		pictures.sort()
		var n := pictures.size()
		print("  %s: %d s; ticks up to %.1f ms; a picture %.2f ms in the middle, 99 of 100 below %.1f, longest %s; stood there whole at %.0f m" % ["there" if there else "back", n / 20, ticks[-1], pictures[n / 2], pictures[int(n * 0.99)], pictures.slice(-6).map(func(x): return snappedf(x, 0.1)), least])
		var steps: Dictionary = yard.picture.town.longest
		print("    longest pieces in ms: ", ", ".join(steps.keys().map(func(k): return "%s %.1f" % [k, steps[k] / 1000.0])))
		print("    %.0f MB, %d nodes, %.0f MB of pictures and models" % [_mb(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
		await _keep("3_%s_%d" % ["street" if there else "echo", all.size()])
		if there and all.size() == 1:
			w.wish("p1", {"do": "use", "target": "patrol", "how": "out"})
			for i in 60:
				_tick()
			_bring(Vector2(1350, 760))
			for i in 60:
				_tick()
			await _keep("4_in_the_street")
			_bring(Vector2(1292, 848))
			for i in 20:
				_tick()
			w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
			for i in 100:
				_tick()
	quit()


func _mb() -> float:
	return OS.get_static_memory_usage() / 1048576.0
