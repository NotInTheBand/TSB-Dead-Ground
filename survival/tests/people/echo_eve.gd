extends SceneTree
## Refugees at Echo before the first wave: with the gap open, shut, and with the infected behind them.
##   godot --headless --path . --script survival/tests/people/echo_eve.gd [-- part of a test's name]

const DIR := "res://survival/"
const STEP := 0.1
var bad := 0
var count := 0
var now := ""
var w
var people
var traffic
var refugees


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


func start(seed_ := 1) -> void:
	_clear()
	var scene: Dictionary = read("echo_eve")
	w = load(DIR + "tests/people/world.gd").new(seed_)
	w.build(scene, Rect2(scene.area[0], scene.area[1], scene.area[2], scene.area[3]))
	w.put("p1", Vector2(-30, -4), "hero")
	people = load(DIR + "rules/people.gd").new()
	traffic = load(DIR + "rules/traffic.gd").new()
	people.setup(w, read("people"), read("refugee_words"), scene.exits)
	people.floor_ = 45.0
	people.known = true
	traffic.setup(w, people, read("traffic"), scene.roads)
	people.traffic = traffic
	for p in scene.stalled:
		traffic.stall(p[0], p[1], p[2], p[3], p[4])
	for one in scene.streams:
		traffic.stream(one)
	refugees = load(DIR + "rules/refugees.gd").new()
	refugees.setup(w, people, scene.refugees)
	w.hears.append(people.hear)


func run(seconds: float) -> void:
	for i in int(seconds / STEP):
		w.tick(STEP, func(id, damage):
			if people.m.has(id):
				people.bite(id, damage))
		people.tick(STEP)
		traffic.tick(STEP)
		for id in people.m.keys():
			if id.begins_with("driver_") and people.m[id].in == "" and people.m[id].does not in ["dead", "gone"]:
				refugees.adopt(id)
		refugees.tick(STEP)


func told(what: String) -> Array:
	return w.news.filter(func(n): return n.what == what)


func report(who: String) -> void:
	print("  %s: %.0f s, came %d, in %d, went round %d, lost %d, cars left %d, crashes %d, run over %d" % [who, w.time, refugees.m.who.size(), refugees.m["in"], refugees.m["round"], refugees.m.lost, told("car_left").size(), told("crash").size(), told("run_over").size()])


func test_open() -> void:
	start()
	run(60.0)
	var first: int = refugees.m["in"]
	run(60.0)
	var second: int = refugees.m["in"] - first
	run(100.0)
	report("open")
	ok(refugees.m["in"] >= 26, "they come in (%d)" % refugees.m["in"])
	ok(second > first, "first a few, then more (%d, %d)" % [first, second])
	ok(refugees.m.lost == 0, "nobody is lost")
	ok(told("car_left").size() >= 3, "cars are left on the road (%d)" % told("car_left").size())
	ok(told("stands_up_inside").size() == 1, "one of them stands up inside")
	var hid: Array = w.words.filter(func(x): return x.words in ["Ничего. Поцарапался.", "Просто холодно."])
	ok(not hid.is_empty() and hid[0].t < told("stands_up_inside")[0].t - 10.0, "and one could hear it before")


func test_shut() -> void:
	start()
	ok(refugees.wish("p1", {"do": "shut"}), "shuts the gap")
	ok(not refugees.wish("p1", {"do": "shut"}), "only once")
	run(110.0)
	ok(refugees.m["in"] == 0, "nobody gets in")
	ok(told("pleads").size() >= 4, "they plead (%d)" % told("pleads").size())
	ok(refugees.wish("p1", {"do": "open"}), "opens it after all")
	run(100.0)
	ok(refugees.m["in"] > 5 and refugees.m["round"] >= 1, "some had gone round")
	report("shut, then open")


func test_shut_for_good() -> void:
	start(2)
	refugees.wish("p1", {"do": "shut"})
	run(300.0)
	report("shut")
	ok(refugees.m["round"] > 15 and refugees.m["in"] == 0, "they find another way")


func test_infected_behind_them() -> void:
	for open in [true, false]:
		start(3)
		if not open:
			refugees.wish("p1", {"do": "shut"})
		run(70.0)
		for i in 8:
			w.put("foe_%d" % i, w.nearest_free(Vector2(-130 - 2 * i, -60 + (i % 3) * 3)), "foe")
			w.who["foe_%d" % i].goes_to = w.place("gap")
		run(110.0)
		report("infected behind them, %s" % ("open" if open else "shut"))
		ok(refugees.m.lost < 20, "not all are lost (%d)" % refugees.m.lost)


func test_saved_in_the_middle() -> void:
	var saving = load(DIR + "tests/people/saving.gd").new()
	start()
	for i in 3:
		run(50.0)
		if i == 1:
			refugees.wish("p1", {"do": "shut"})
			for k in 6:
				w.put("late_%d" % k, w.at("p1") + Vector2(-40, 3 * k), "foe")
		var wrong: String = saving.twice(func(): return {"world": w, "people": people, "traffic": traffic, "refugees": refugees}, start, func(_i): run(STEP * 1.01), 300)
		ok(wrong == "", "goes on the same, time %d: %s" % [i, wrong])
