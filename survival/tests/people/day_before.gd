extends SceneTree
## The day before: people and traffic at OP North, the jam in the town, the man in the square. Walked and driven by made-up players.
##   godot --headless --path . --script survival/tests/people/day_before.gd [-- part of a test's name]

const DIR := "res://survival/"
const STEP := 0.1
const WAY_IN := [[-220, -238], [-140, -204], [-64, -199], [-54, -194], [-38, -190], [0, -118], [60, -78]]
var bad := 0
var count := 0
var now := ""
var w
var people
var traffic
var beats


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	for method in get_method_list():
		if method.name.begins_with("test_") and (only.is_empty() or only[0] in method.name):
			now = method.name
			call(method.name)
			_clear()
	print("%d checks, %d wrong" % [count, bad])
	quit(1 if bad else 0)


func _clear() -> void:
	if people != null:
		people.let_go()
		traffic.let_go()
		w.hears.clear()
		w.listens.clear()


func ok(yes: bool, what: String) -> void:
	count += 1
	if not yes:
		bad += 1
		print("WRONG  %s: %s" % [now, what])


func read(name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "data/%s.json" % name))


func start(heroes := 1, seed_ := 1) -> void:
	_clear()
	var scene: Dictionary = read("day_before")
	var words: Dictionary = read("day_before_words")
	w = load(DIR + "tests/people/world.gd").new(seed_)
	w.cell = 1.0
	w.build(scene, Rect2(scene.area[0], scene.area[1], scene.area[2], scene.area[3]))
	for i in heroes:
		w.put("p%d" % (i + 1), Vector2(-284 + 2 * i, -262), "hero")
		w.who["p%d" % (i + 1)].name = ["Ferret", "Old Nan", "Bricks", "Q"][i]
	people = load(DIR + "rules/people.gd").new()
	traffic = load(DIR + "rules/traffic.gd").new()
	people.setup(w, read("people"), words.people.merged({"asks": read("town_words").asks, "afraid": read("town_words").afraid, "panic": read("town_words").panic}), scene.exits)
	people.zones = scene.zones
	traffic.setup(w, people, read("traffic"), scene.roads)
	people.traffic = traffic
	beats = load(DIR + "rules/beats.gd").new()
	beats.setup(w, scene.beats, words.talks)
	beats.folk.crowd = []
	for id in scene.people:
		var one: Dictionary = scene.people[id]
		var at: Vector2 = Vector2(one.at[0], one.at[1]) if one.at != null else w.place(one.day[0][0])
		w.put(id, w.nearest_free(at), "town")
		people.add(id, {"day": one.day, "home": one.get("home", ""), "faces": one.get("faces", "")})
		if id.begins_with("crowd_"):
			beats.folk.crowd.append(id)
	for p in scene.parked:
		traffic.park(p[0], p[1], Vector2(p[2][0], p[2][1]), p[3], p[4])
	for id in scene.goes_to:
		traffic.m.cars[id].goes_to = scene.goes_to[id]
	for p in scene.stalled:
		traffic.stall(p[0], p[1], p[2], p[3], p[4])
	for one in scene.streams:
		traffic.stream(one)
	w.hears.append(people.hear)
	w.listens.append(beats.happened)
	w.listens.append(_told)


func _told(what: String, more: Dictionary) -> void:
	match what:
		"ride":
			for id in more.who:
				people.ride(id, more["in"])
		"silence":
			people.silent[more.zone] = true
		"crowd_goes":
			for id in people.m:
				if people.m[id].get("home", "") != "":
					people.stay(id, people.m[id].home)


func run(seconds: float, each := Callable()) -> void:
	for i in int(seconds / STEP):
		w.tick(STEP)
		people.tick(STEP)
		traffic.tick(STEP)
		beats.tick(STEP)
		if each.is_valid():
			each.call()


func told(what: String) -> Array:
	return w.news.filter(func(n): return n.what == what)


func said(who: String) -> Array:
	return w.words.filter(func(x): return x.who == who)


## The players' own car: a block for all others, that drives where there is room.
func drives(to: Array, most := 90.0) -> bool:
	w.who.p1.side = "driving"
	var v := 0.0
	for p in to:
		var goal := Vector2(p[0], p[1])
		var left := most
		while w.at("p1").distance_to(goal) > 1.0 and left > 0.0:
			var way: Vector2 = (goal - w.at("p1")).normalized()
			var free := 60.0
			for id in traffic.m.cars:
				var there: Vector2 = traffic.at(id) - w.at("p1")
				if there.dot(way) > 0.0 and absf(there.cross(way)) < 2.0:
					free = minf(free, there.dot(way) - 5.5)
			v = clampf(minf(v + 0.3, sqrt(maxf(0.0, free) * 6.0)), 0.0, 12.0)
			w.who.p1.at += (goal - w.at("p1")).limit_length(v * STEP)
			w.blocks = [{"at": w.at("p1"), "r": 1.6, "v": v}]
			run(STEP * 1.01)
			left -= STEP
			if v < 0.2 and free < 2.0:
				left -= STEP * 5
		if left <= 0.0:
			w.who.p1.side = "hero"
			return false
	w.who.p1.side = "hero"
	return true


func walks(to: Vector2, near := 1.5) -> bool:
	var left := 300.0
	while w.at("p1").distance_to(to) > near and left > 0.0:
		for hero in w.heroes():
			w.walk(hero, to + Vector2(1.5 * w.heroes().find(hero), 0), 1.8)
		run(0.5)
		left -= 0.5
	if left <= 0.0:
		print("  stuck at %s on the way to %s" % [w.at("p1"), to])
	return left > 0.0


func test_data() -> void:
	start()
	for found in beats.problems():
		ok(false, found)
	var scene: Dictionary = read("day_before")
	for id in scene.people:
		for stop in scene.people[id].day:
			ok(w.has_place(stop[0]), "%s: no place %s" % [id, stop[0]])
			ok(w.can_reach(id, w.place(stop[0])), "%s can't get to %s" % [id, stop[0]])
	ok(w.can_reach("p1", w.place("echo_road")), "the way is open")


## Nobody at the wheel of the story: what the town does while no player is near.
func test_jam_builds_up() -> void:
	start()
	run(240.0)
	var stands: Array = traffic.m.cars.keys().filter(func(id): return traffic.m.cars[id].is == "drives" and traffic.m.cars[id].v < 0.4)
	print("  after 4 minutes: %d cars, %d of them stand, %d got out, honked %d times, crashes %d, cars left %d, run over %d" % [traffic.m.cars.size(), stands.size(),
		told("car_out").size(), told("honk").size(), told("crash").size(), told("car_left").size(), told("run_over").size()])
	ok(stands.size() >= 7, "the town is jammed (%d)" % stands.size())
	ok(told("crash").is_empty(), "nobody crashes")
	ok(told("run_over").is_empty(), "nobody is run over")
	ok(told("honk").size() > 5, "they honk")
	ok(told("car_out").filter(func(n): return n.at in ["start", "east_end"]).size() >= 12, "in the north traffic flows as on any day (%d)" % told("car_out").filter(func(n): return n.at in ["start", "east_end"]).size())
	for id in ["vera", "ivan", "semyon", "polina"]:
		ok(people.mood(id) == "calm", "%s is calm" % id)
	ok(["walker_1", "walker_5"].all(func(id): return people.mood(id) == "uneasy"), "in the town they aren't")


func test_whole_day() -> void:
	start(2)
	run(6.0)
	ok(not said("net_1").is_empty(), "the radio talks")
	w.tell("radio_off", {})
	var heard: int = w.words.size()
	run(3.0)
	ok(w.words.filter(func(x): return x.who.begins_with("net_") and x.t > w.time - 2.8).is_empty(), "and is quiet (%d)" % heard)
	ok(drives(WAY_IN.slice(0, 4)), "drives to North")
	w.who.p2.at = w.at("p1") + Vector2(-2, -3)
	ok(walks(Vector2(-86, -184)), "looks round")
	run(12.0)
	ok(walks(w.place("gate")), "to the gate")
	run(20.0)
	ok(said("amory").any(func(x): return x.words == "Ferret.") and said("amory").any(func(x): return x.words == "Old Nan."), "both names go into the book")
	ok(said("amory").size() == 4, "and no others (%d)" % said("amory").size())
	ok(walks(w.place("op_north"), 3.0), "to Hollis")
	run(35.0)
	ok(said("hollis").size() == 5, "Hollis says it all")
	run(30.0)
	ok(["anatoly", "polina", "town_a"].all(func(id): return people.m[id]["in"] == "bus" or people.m[id].does == "gone"), "they got into the bus: %s" % [["anatoly", "polina", "town_a", "town_b"].map(func(id): return people.m[id]["in"])])
	run(25.0)
	ok(not traffic.m.cars.has("bus") or traffic.at("bus").x > -60.0, "and it drove off")
	var spoke := {}
	for x in w.words:
		if people.m.has(x.who):
			spoke[x.who] = true
	ok(spoke.size() >= 2, "townspeople talk above their heads (%s)" % [spoke.keys()])
	w.who.p1.at = Vector2(-38, -190)
	w.who.p2.at = w.at("p1")
	drives(WAY_IN.slice(5), 40.0)
	var by_car: Vector2 = w.at("p1")
	ok(by_car.x > 40.0 and by_car.x < 112.0, "the drive ends at the jam %s" % by_car)
	w.who.p2.at = w.nearest_free(w.at("p1") + Vector2(0, 6))
	w.who.p1.at = w.nearest_free(w.at("p1") + Vector2(3, 6))
	ok(walks(w.place("square") + Vector2(-20, -4), 3.0), "on foot to the square")
	run(22.0)
	ok(told("man_falls").size() == 1, "the man comes")
	ok(traffic.m.cars.keys().all(func(id): return traffic.at(id).distance_to(w.place("square")) > 18.0), "no car stands among the people")
	ok(w.at("man").distance_to(w.place("square")) < 2.0, "through the people")
	run(32.0)
	ok(said("man").size() == 5, "says it (%d)" % said("man").size())
	ok(w.words.any(func(x): return x.who.begins_with("crowd_") and x.words == "Is he drunk?"), "somebody asks")
	run(25.0)
	ok(w.at("nina").distance_to(w.at("man")) < 2.5, "Nina is with him")
	run(30.0)
	ok(people.m.keys().filter(func(id): return id.begins_with("crowd_") and w.at(id).distance_to(w.place("square")) > 18.0).size() > 12, "the square empties")
	ok(walks(w.place("echo_road"), 6.0), "and on to Echo")
	ok(told("scene_done").size() == 1, "the scene ends")
	print("  whole day: %.0f s, crashes %d, run over %d" % [w.time, told("crash").size(), told("run_over").size()])


## Stops for nothing and nobody.
func test_straight_through() -> void:
	start(1, 4)
	w.tell("radio_off", {})
	drives(WAY_IN, 40.0)
	w.who.p1.at = w.nearest_free(w.at("p1") + Vector2(3, 6))
	ok(walks(w.place("echo_road") + Vector2(0, 0), 6.0), "gets to Echo without a word to anybody")
	ok(told("scene_done").size() == 1, "the scene ends")
	ok(told("goal").any(func(n): return n.goal == "echo"), "and they knew where to go")
	print("  straight through: %.0f s" % w.time)


func test_saved_in_the_middle() -> void:
	var saving = load(DIR + "tests/people/saving.gd").new()
	start(2)
	for at in [[Vector2(-84, -184), 40.0], [Vector2(92, -62), 60.0], [Vector2(230, 6), 25.0]]:
		w.who.p1.at = at[0]
		w.who.p2.at = at[0] + Vector2(2, 3)
		run(at[1])
		var wrong: String = saving.twice(func(): return {"world": w, "people": people, "traffic": traffic, "beats": beats}, start.bind(2), func(i):
			if i % 100 == 0:
				w.walk("p1", w.at("p1") + Vector2(3, 3), 1.8)
			run(STEP * 1.01), 250)
		ok(wrong == "", "goes on the same at %s: %s" % [at[0], wrong])
