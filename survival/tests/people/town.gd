extends SceneTree
## Civilians and traffic, calm and hit by the infected.
##   godot --headless --path . --script survival/tests/people/town.gd [-- part of a test's name]

const DIR := "res://survival/"
var bad := 0
var count := 0
var now := ""
var w
var people
var traffic


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	for method in get_method_list():
		if method.name.begins_with("test_") and (only.is_empty() or only[0] in method.name):
			now = method.name
			call(method.name)
			people.let_go()
			traffic.let_go()
	print("%d checks, %d wrong" % [count, bad])
	quit(1 if bad else 0)


func ok(yes: bool, what: String) -> void:
	count += 1
	if not yes:
		bad += 1
		print("WRONG  %s: %s" % [now, what])


func read(name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "data/%s.json" % name))


func start(walkers := 20, seed_ := 1, streams := true) -> void:
	if people != null:
		people.let_go()
		traffic.let_go()
	var scene: Dictionary = read("town_test")
	w = load(DIR + "tests/people/world.gd").new(seed_)
	w.build(scene, Rect2(-115, -115, 270, 250))
	people = load(DIR + "rules/people.gd").new()
	traffic = load(DIR + "rules/traffic.gd").new()
	people.setup(w, read("people"), read("town_words"), scene.exits)
	traffic.setup(w, people, read("traffic"), scene.roads)
	people.traffic = traffic
	w.hears.append(people.hear)
	var spots := ["shop", "bus_stop", "bench", "church", "yard", "corner", "kiosk"]
	for i in walkers:
		var id: String = ["vera", "ivan"][i] if i < 2 else "town_%d" % i
		var first := i % spots.size()
		w.put(id, w.nearest_free(w.place(spots[first]) + Vector2.from_angle(i * 2.4) * 2.5), "town")
		people.add(id, {"day": [[spots[first], 12], [spots[(first + 1 + i % 3) % spots.size()], 20], [spots[(first + 4) % spots.size()], 9]]})
	for i in range(2, walkers - 1, 4):  # some belong together
		people.m["town_%d" % i].family = "town_%d" % (i + 1)
		people.m["town_%d" % (i + 1)].family = "town_%d" % i
	for p in scene.parked:
		traffic.park(p[0], p[1], Vector2(p[2][0], p[2][1]), p[3], p[4])
	if streams:
		traffic.stream({"from": "north", "to": ["south", "east"], "every": [4, 9], "kinds": ["small_car", "small_car", "post_van", "bus"], "most": 12})
		traffic.stream({"from": "west", "to": ["south", "east"], "every": [6, 12], "kinds": ["small_car", "post_van"], "most": 12})
		traffic.stream({"from": "south", "to": ["north", "west"], "every": [8, 16], "kinds": ["small_car"], "most": 12})


func run(seconds: float, each := Callable()) -> void:
	for i in int(seconds / 0.05):
		w.tick(0.05, _bite)
		people.tick(0.05)
		traffic.tick(0.05)
		if each.is_valid():
			each.call()


func _bite(id: String, damage: float) -> void:
	people.bite(id, damage)


func told(what: String) -> Array:
	return w.news.filter(func(n): return n.what == what)


func foes(n: int, at: Vector2) -> void:
	for i in n:
		w.put("foe_%d" % i, w.nearest_free(at + Vector2.from_angle(i * 2.4) * (1.0 + 0.6 * i)), "foe")


## No two cars in one another, seen as circles along their length.
func overlaps() -> Array:
	var found := []
	var ids: Array = traffic.m.cars.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: String = ids[i]
			var b: String = ids[j]
			if traffic.at(a).distance_to(traffic.at(b)) > 14.0:
				continue
			var la: float = maxf(traffic.kind(a).long / 2 - 0.9, 0.0)
			var lb: float = maxf(traffic.kind(b).long / 2 - 0.9, 0.0)
			var ua := Vector2.from_angle(traffic.look(a)) * la
			var ub := Vector2.from_angle(traffic.look(b)) * lb
			var close := Geometry2D.get_closest_points_between_segments(traffic.at(a) - ua, traffic.at(a) + ua, traffic.at(b) - ub, traffic.at(b) + ub)
			if close[0].distance_to(close[1]) < 1.2:
				found.append([a, b])
	return found


func test_calm_day() -> void:
	start()
	var through := {}
	var touching := {}
	run(300.0, func():
		for pair in overlaps():
			touching[str(pair)] = snappedf(w.time, 0.1))
	ok(told("car_out").size() > 25, "cars get through the town (%d in five minutes)" % told("car_out").size())
	ok(told("crash").is_empty(), "nobody crashes on a calm day (%d)" % told("crash").size())
	ok(told("run_over").is_empty(), "nobody is run over (%d)" % told("run_over").size())
	ok(told("car_left").is_empty(), "nobody leaves their car (%d)" % told("car_left").size())
	ok(touching.is_empty(), "no car drives through another: %s" % str(touching).left(300))
	ok(people.m.keys().all(func(id): return people.mood(id) == "calm"), "everybody stays calm")
	ok(w.noises.filter(func(n): return n.kind == "scream").is_empty(), "nobody screams")


func test_they_walk_about() -> void:
	start(20, 2, false)
	var was := {}
	for id in w.who:
		was[id] = w.at(id)
	run(60.0)
	ok(w.who.keys().filter(func(id): return was[id].distance_to(w.at(id)) > 5.0).size() > 12, "most go somewhere in a minute")


func test_stops_for_people() -> void:
	start(0, 3, false)
	w.put("p1", Vector2(-21.7, 0), "hero")
	ok(traffic.drive("car", "small_car", "north", "south", "driver"), "drives off")
	run(25.0)
	ok(traffic.m.cars.car.v < 0.1 and traffic.at("car").distance_to(w.at("p1")) < 7.0, "stops before somebody in the road (%.1f m)" % traffic.at("car").distance_to(w.at("p1")))
	ok(told("run_over").is_empty(), "without touching them")
	ok(not told("honk").is_empty(), "honks")
	w.who.p1.at = Vector2(-10, 0)
	run(60.0)
	ok(told("car_out").size() == 1, "and goes on")


func test_wreck_blocks_and_is_passed() -> void:
	start(0, 3, false)
	traffic.drive("wreck", "small_car", "north", "south", "driver_a")
	run(12.0)
	traffic._leave("wreck", traffic.m.cars.wreck, false)
	people.m.driver_a.fear = 0.0
	traffic.drive("next", "small_car", "north", "south", "driver_b")
	run(90.0)
	ok(told("car_out").size() == 1, "gets past a car that was left")
	ok(traffic.m.cars.has("wreck"), "which is still there")


func test_infected_in_a_busy_street() -> void:
	var sums := {"turned": 0, "safe": 0, "crash": 0, "car_left": 0}
	for seed_ in 4:
		start(24, seed_ + 10)
		run(60.0)
		foes(4, Vector2(-8, -12))
		run(180.0)
		for what in sums:
			sums[what] += told(what).size()
		var screams: int = w.noises.filter(func(n): return n.kind == "scream").size()
		ok(screams > 0, "people scream (%d)" % screams)
		ok(told("bitten").size() > 0, "somebody is bitten")
		ok(told("safe").size() + told("car_out").size() > 8, "many get away")
		for id in people.m:
			if people.m[id].does != "gone" and people.m[id].in == "":
				ok(w.is_there(id), "%s is nowhere: %s" % [id, people.m[id].does])
			if people.m[id].in != "":
				ok(traffic.m.cars.has(people.m[id].in) or people.m[id].does == "gone", "%s sits in a car that is gone" % id)
	print("  four times three minutes: ", sums)
	ok(sums.turned > 0, "bitten people come back as infected")
	ok(sums.crash + sums.car_left > 0, "cars crash or are left standing")
	ok(sums.safe > 20, "and people reach the edge of the town (%d)" % sums.safe)


func test_nobody_knows_at_first() -> void:
	start(0, 3, false)
	w.put("nina", Vector2(0, 0), "town")
	people.add("nina")
	people.d = people.d.duplicate()
	people.d.asks = 1.0
	w.put("stranger", Vector2(14, 0), "foe")
	w.who.stranger.deaf = true
	run(20.0)
	ok(w.at("nina").distance_to(Vector2(14, 0)) < 3.0, "goes and asks")
	ok(w.words.any(func(l): return l.who == "nina") , "in words")
	w.who.stranger.deaf = false
	run(20.0)
	ok(people.m.nina.bitten and people.m.nina.knows, "and learns what it is")


func test_noise_draws() -> void:
	start(0, 5, false)
	w.put("foe", Vector2(-20, 5), "foe")
	traffic.park("loud", "small_car", Vector2(-15, -30), 0.0)
	traffic.d = traffic.d.duplicate()
	traffic.d.alarm_chance = 1.0
	traffic.touch("loud")
	run(40.0)
	ok(w.at("foe").distance_to(Vector2(-15, -30)) < 6.0, "an alarm draws them (%.1f m)" % w.at("foe").distance_to(Vector2(-15, -30)))


func test_family() -> void:
	start(0, 6, false)
	w.put("one", Vector2(0, 0), "town")
	w.put("two", Vector2(20, 0), "town")
	people.add("one", {"family": "two"})
	people.add("two", {"family": "one"})
	people.frighten("one", 60.0)
	run(8.0)
	ok(w.at("one").distance_to(w.at("two")) < 6.0, "goes to the one who belongs to them")
	run(150.0)
	ok(told("safe").size() == 2 or told("safe").is_empty(), "both or nobody leaves")


func test_own_car() -> void:
	start(1, 7, false)
	people.frighten("vera", 70.0)
	run(60.0)
	ok(told("car_out").size() == 1, "somebody afraid takes their own car out of town: %s %s" % [str(people.m.vera), str(traffic.m.cars.beige if traffic.m.cars.has("beige") else {})])


func test_bitten_turns() -> void:
	start(0, 8, false)
	w.put("man", Vector2(0, 0), "town")
	people.add("man")
	people.bite("man", 10.0)
	ok(people.mood("man") == "panic", "is beside himself")
	people.exits = []
	run(200.0)
	ok(told("fell").size() == 1 and told("turned").size() == 1 and w.is_foe("man"), "falls, and stands up as one of them")


func test_run_over_stays_down() -> void:
	start(0, 9, false)
	w.put("man", Vector2(0, 0), "town")
	people.add("man")
	people.hurt("man", 100.0)
	run(120.0)
	ok(told("turned").is_empty(), "who wasn't bitten doesn't stand up again")


func test_calming() -> void:
	start(0, 9, false)
	w.put("man", Vector2(0, 0), "town")
	people.add("man", {"day": [["bench", 10]]})
	people.frighten("man", 60.0)
	ok(people.calm("man", "church"), "listens")
	run(60.0)
	ok(w.at("man").distance_to(w.place("church")) < 6.0, "and goes where he was sent")


func test_cost() -> void:
	start(30, 4)
	foes(20, Vector2(-8, -12))
	run(20.0)
	var spent := {"people": 0, "traffic": 0}
	for i in 600:
		w.tick(0.05, _bite)
		var t := Time.get_ticks_usec()
		people.tick(0.05)
		var u := Time.get_ticks_usec()
		traffic.tick(0.05)
		spent.people += u - t
		spent.traffic += Time.get_ticks_usec() - u
	print("  a tick with %d people, %d cars, 20 infected: people %.2f ms, traffic %.2f ms" % [w.who.size() - 20, traffic.m.cars.size(), spent.people / 600000.0, spent.traffic / 600000.0])
	ok(spent.people + spent.traffic < 600 * 4000, "not over 4 ms a tick")


## A whole land: 400 people and 120 cars on roads of 4 km, one player. Only what is near him may cost much.
func test_cost_large() -> void:
	start(0, 5, false)
	var nodes := {}
	var roads := []
	for i in 9:
		nodes["n%d" % i] = [0, i * 500]
		nodes["e%d" % i] = [400, i * 500]
		roads.append(["n%d" % i, "e%d" % i])
		if i > 0:
			roads.append(["n%d" % (i - 1), "n%d" % i])
			roads.append(["e%d" % (i - 1), "e%d" % i])
	traffic.nodes.clear()
	traffic.next.clear()
	traffic.setup(w, people, read("traffic"), {"nodes": nodes, "roads": roads, "exits": ["n0", "e8"]})
	w.put("p1", Vector2(10, 2000), "hero")
	for i in 400:
		w.put("t%d" % i, Vector2((i % 20) * 20, (i / 20) * 200), "town")
		w.places["home_%d" % i] = w.at("t%d" % i)
		people.add("t%d" % i, {"day": [["home_%d" % i, 9999]]})
	var made := 0
	for i in 9:
		for j in 9:
			if i != j and made < 120:
				made += int(traffic.drive("a%d_%d" % [i, j], "small_car", "n%d" % i, "e%d" % j, "da%d_%d" % [i, j]))
				for k in 30:
					traffic.tick(0.05)
	var spent := {"people": 0, "traffic": 0}
	for i in 400:
		w.time += 0.05
		var t := Time.get_ticks_usec()
		people.tick(0.05)
		var u := Time.get_ticks_usec()
		traffic.tick(0.05)
		spent.people += u - t
		spent.traffic += Time.get_ticks_usec() - u
	print("  a large land, a tick with %d people, %d cars: people %.2f ms, traffic %.2f ms" % [people.m.size(), traffic.m.cars.size(), spent.people / 400000.0, spent.traffic / 400000.0])
	ok(spent.people + spent.traffic < 400 * 5000, "not over 5 ms a tick")


func test_saved_in_the_middle() -> void:
	var saving = load(DIR + "tests/people/saving.gd").new()
	start()
	w.put("p1", Vector2(5, 5), "hero")
	for i in 3:
		run(40.0)
		w.put("late_%d" % i, Vector2(12, 8 * i), "foe")
		people.bite("vera", 5.0)
		var wrong: String = saving.twice(func(): return {"world": w, "people": people, "traffic": traffic}, start, func(_i): run(0.051), 600)
		ok(wrong == "", "goes on the same, time %d: %s" % [i, wrong])
