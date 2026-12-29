extends SceneTree
## The large land with its city: from Echo's gate by car into the Old Town, with the picture's houses coming and going.
##   godot --headless --path . --script dev/tests/map.gd [-- town | south | road]
## "town" is the way into the Old Town, "south" the one over the bridge and through the southern city to the end of the land.
## There the car is mended all the time, because only the land is tried. "road" is the main road out of Ostrel with its infected, where
## a car has to get through by itself.

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_drive.call_deferred()


func _drive() -> void:
	var t := Time.get_ticks_msec()
	var made: Array = kit.scene_with_all("map_2", 2, 1)
	var w = made[0]
	print("  loading the rules: %d ms, %d places" % [Time.get_ticks_msec() - t, w.s.places.size()])
	kit.ok("nothing in the land is wrong: %s" % [w.places.problems.slice(0, 5)], w.places.problems.is_empty())
	t = Time.get_ticks_msec()
	var p = load("res://dead_ground/body_yard/picture.gd").new()
	root.add_child(p)
	p.setup(kit.lib, kit.lib.json("data/scenes/map_2"), {"quality": 1})
	p.set_process(false)
	print("  loading the picture: %d ms" % (Time.get_ticks_msec() - t))
	var traffic = made[1].traffic
	var car = traffic.cars.patrol
	for id in ["p1", "p2"]:
		var h: Dictionary = w.s.heroes[id]
		var at: Vector2 = car.at + Vector2(2.4 if id == "p1" else -2.4, 0)
		w.body.take(id)
		w.body.put(id, "hero", at, 0.0, {"role": h.role})
		h.at = at
		h.from = at
	_wait(w, 3.0)
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	kit.run(w, 4.0)
	w.wish("p2", {"do": "use", "target": "patrol", "how": "in"})
	kit.run(w, 4.0)
	kit.ok("both sit in the car: %s %s" % [w.s.heroes.p1.get("car"), w.s.heroes.p2.get("car")], w.s.heroes.p1.get("car", "") == "patrol")
	car.top = 15.0
	p.streets.all_at_once(car.at)
	p.streets.times = {}
	w.places.times = {}
	var goal := Vector2(1.6, 880) if not OS.get_cmdline_user_args().has("south") else Vector2(58, 3520)
	var by := [goal]
	var road := OS.get_cmdline_user_args().has("road")
	if road:
		goal = Vector2(160, 1766)		# in one order: the car keeps to the main road by itself
		by = [goal]
	w.wish("p1", {"do": "go", "at": by[0]})
	var began: Vector2 = car.at
	var took := {"a tick": [], "the picture's houses": [], "both in one": []}
	var fast := 0.0
	var way := 0.0
	var was: Vector2 = car.at
	var k := 0
	while k < 20 * 500 and not (car.at.distance_to(goal) < 9.0 and car.speed < 0.5):
		if not w.places._jobs.is_empty():
			OS.delay_msec(25)		# as in a game: the other core has as long as the ticks take there
		var from := Time.get_ticks_usec()
		w.body.tick(0.05)
		w.tick(0.05)
		var a := Time.get_ticks_usec() - from
		var most := 0
		for f in 3:		# three pictures for each tick
			from = Time.get_ticks_usec()
			p.streets.frame(was.lerp(car.at, (f + 1) / 3.0))
			var b := Time.get_ticks_usec() - from
			took["the picture's houses"].append(b)
			most = maxi(most, b)
		took["a tick"].append(a)
		took["both in one"].append(a + most)
		way += was.distance_to(car.at)
		was = car.at
		fast = maxf(fast, car.speed)
		if by.size() > 1 and car.at.distance_to(by[0]) < 14.0:
			by.pop_front()
			w.wish("p1", {"do": "go", "at": by[0]})
		if car.speed < 0.2 and k % 100 == 99:
			w.wish("p1", {"do": "go", "at": by[0]})
		if not road:
			car.health = 100.0
			car.pull = 0.0		# and nobody is dragged out of it: with a crowd in the way that happens in one drive of five
		elif car.state == "burnt":
			break
		k += 1
		if k % 10 == 0:
			await process_frame
	kit.ok("arrived %s after %.0f m in %d s, up to %.1f m/s %s %s" % [car.at, way, k / 20, fast, car.state, car.why], car.at.distance_to(goal) < 12.0)
	print("  the car has %d of 100 left" % car.health)
	for n in took:
		took[n].sort()
		print("  %-22s %.2f ms in the middle, %.2f one in a hundred, %.1f at worst" % [n, took[n][took[n].size() / 2] / 1000.0, took[n][took[n].size() * 99 / 100] / 1000.0, took[n][-1] / 1000.0])
	kit.ok("no halt over 33 ms", took["both in one"][-1] < 33000)
	for n in w.places.times:
		print("  %-16s %4d times, %.1f ms at most" % [n, w.places.times[n][0], w.places.times[n][1] / 1000.0])
	kit.ok("nobody waited for a block", w.places.times.get("waited", [0, 0])[1] < 1000)
	print("  %d MB, %d houses in the picture" % [OS.get_static_memory_usage() / 1048576, p.town.houses.size()])
	t = Time.get_ticks_msec()
	var saved: String = load("res://dead_ground/rules/keep.gd").new().to_text(kit.lib.of("rules/keeping").save(w))
	print("  saving: %d ms, %d KB" % [Time.get_ticks_msec() - t, saved.length() / 1024])
	print("  waking: ", w.s.places.values().filter(func(x): return x.is == "awake").size())
	kit.done(self)


func _wait(w, s: float) -> void:
	for i in int(s * 20):
		w.body.tick(0.05)
		w.tick(0.05)
		if not w.places._jobs.is_empty():
			OS.delay_msec(20)
