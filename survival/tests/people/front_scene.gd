extends SceneTree
## The whole front line, walked by made-up players: one who sneaks round everything, one with a white cloth, one who brings
## Russians, one who simply walks on. Nobody here fights well, so what they come through with is a careful guess.
##   godot --headless --path . --script survival/tests/people/front_scene.gd [-- part of a test's name]

const DIR := "res://survival/"
const STEP := 0.1
var bad := 0
var count := 0
var now := ""
var w
var posts
var beats
var ice
var people
var hired
var hiring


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
		w.hears.clear()
		w.listens.clear()


func ok(yes: bool, what: String) -> void:
	count += 1
	if not yes:
		bad += 1
		print("WRONG  %s: %s" % [now, what])


func read(name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "data/%s.json" % name))


func start(heroes := 1, men := [], seed_ := 1) -> void:
	_clear()
	var scene: Dictionary = read("front")
	var words: Dictionary = read("front_words")
	w = load(DIR + "tests/people/world.gd").new(seed_)
	w.keen = false
	w.build(scene, Rect2(scene.area[0], scene.area[1], scene.area[2], scene.area[3]))
	for i in scene.standers.size():
		w.put("s%d" % i, w.nearest_free(Vector2(scene.standers[i][0], scene.standers[i][1])), "foe")
	for i in heroes:
		w.put("p%d" % (i + 1), Vector2(2.0 * i, 4), "hero")
		w.who["p%d" % (i + 1)].bag = []
	w.the_host = "p1"
	posts = load(DIR + "rules/posts.gd").new()
	posts.setup(w, read("posts"), scene.posts)
	beats = load(DIR + "rules/beats.gd").new()
	beats.setup(w, scene.beats, words.talks)
	ice = load(DIR + "rules/ice.gd").new()
	ice.setup(w, scene.ice, scene.deck)
	people = load(DIR + "rules/people.gd").new()
	people.setup(w, read("people"), read("town_words"), ["road_on"])
	for id in scene.folk:
		if scene.folk[id].side == "town":
			people.add(id, {"day": [["van", 9999]], "hides": "van", "knows": true})
	w.hears.append(people.hear)
	w.listens.append(beats.happened)
	w.listens.append(_told)
	var data: Dictionary = read("hired")
	var barks = load(DIR + "rules/barks.gd").new()
	barks.setup(w, read("echo_words").barks)
	hiring = load(DIR + "rules/hiring.gd").new()
	hiring.setup(w, null, data.men)
	hired = load(DIR + "rules/hired.gd").new()
	hired.setup(w, barks, hiring, data.kinds, data.men)
	for man in men:
		w.put(man, Vector2(-2, 2), "ru")
		w.men.append(man)
		hiring.m.hired[man] = "p1"
		hired.join(man)


func _told(what: String, more: Dictionary) -> void:
	match what:
		"talk":
			beats.say(more.talk)
		"give":
			if more.to != "":
				w.who[more.to].bag.append(more.what)
		"leave":
			for id in more.who:
				people.send(id, more.to)
		"send_foe":
			var id := "wave_%d" % w.who.size()
			w.put(id, w.place(more.from) + Vector2(w.roll() * 3.0, w.roll() * 3.0), "foe")
			w.who[id].goes_to = w.place(more.to)
		"harm":
			if hired.m.has(more.who):
				hired.hurt(more.who, more.damage)


func _bite(id: String, damage: float) -> void:
	if people.m.has(id):
		people.bite(id, damage)
	elif hired.m.has(id):
		hired.hurt(id, damage)
		w.who[id].up = hired.m[id].is == "up"
	else:
		w.hit(id, damage, "")


func run(seconds: float) -> void:
	for i in int(seconds / STEP):
		w.tick(STEP, _bite)
		posts.tick(STEP)
		beats.tick(STEP)
		ice.tick(STEP)
		people.tick(STEP)
		if not hired.m.is_empty():
			hired.tick(STEP)


## Everybody goes there. True if the first player arrived on their feet.
func go(to: Vector2, pace := 1.8, near := 1.0) -> bool:
	var left := 400.0
	while w.is_up("p1") and w.at("p1").distance_to(to) > near and left > 0.0:
		for hero in w.heroes():
			if w.is_up(hero):
				w.walk(hero, to + Vector2(1.5 * w.heroes().find(hero), 0), pace)
		run(1.0)
		left -= 1.0
	if left <= 0.0:
		print("  stuck at %s on the way to %s" % [w.at("p1"), to])
	return w.is_up("p1") and left > 0.0


func do(what: String) -> bool:
	for o in posts.offers("p1"):
		if o.do == what:
			return posts.wish("p1", o)
	return false


func told(what: String) -> Array:
	return w.news.filter(func(n): return n.what == what)


func health(id := "p1") -> float:
	return w.who[id].health


func shot_at_us() -> int:
	return told("post_shoots").filter(func(n): return n.at in w.party()).size()


func report(who: String) -> void:
	print("  %s: %.0f s, health %.0f, shot at %d times, infected left %d, posts fell %s, people %s, peace %s" % [who, w.time, health(),
		shot_at_us(), w.who.keys().filter(func(id): return w.is_foe(id)).size(), told("post_fell").map(func(n): return n.post),
		people.m.keys().map(func(id): return "safe" if told("safe").any(func(n): return n.who == id) else people.m[id].does), not told("peace").is_empty()])


func test_data() -> void:
	start()
	for found in beats.problems():
		ok(false, found)
	var scene: Dictionary = read("front")
	var talks: Dictionary = read("front_words").talks
	for id in scene.posts:
		for man in scene.posts[id].men:
			ok(scene.folk.has(man), "%s: no man %s" % [id, man])
		for about in scene.posts[id].lines:
			ok(talks.has(scene.posts[id].lines[about]), "%s: no talk for %s" % [id, about])
	for id in scene.folk:
		ok(w.way_free(w.at(id), w.at(id) + Vector2(0.1, 0)), "%s stands in something" % id)
	ok(w.can_reach("p1", w.place("road_on")), "the road is open")


## Nothing in the bag, nobody along, talks to nobody.
func test_sneaks_round() -> void:
	for seed_ in 3:
		start(1, [], seed_)
		var fine := go(Vector2(-60, 60)) and go(Vector2(-76, 210), 1.1) and go(Vector2(-76, 385), 1.1) and go(w.place("ice_in"), 1.8) and go(w.place("ice_out"), 1.1) and go(w.place("road_on"))
		ok(fine, "gets through (%d)" % seed_)
		ok(shot_at_us() == 0, "nobody shoots at them")
		ok(told("ice_cracks").is_empty(), "the ice holds one")
		ok(told("scene_done").size() == 1, "the scene ends")
		report("sneaks round")


func with_cloth(seed_: int, heroes := 1) -> void:
	start(heroes, [], seed_)
	ok(go(Vector2(1.5, 113)), "to the crossroads")
	run(4.0)
	ok(told("may_pass").size() == 1, "they let us in")
	go(Vector2(3, 121))
	run(25.0)
	ok(w.carries("p1", "white_cloth"), "a white cloth")
	ok(go(Vector2(3, 263)), "to the farmhouse")
	for hero in w.heroes():
		w.stop(hero)
	run(1.0)
	ok(do("answer"), "says something")
	run(8.0)
	ok(told("may_pass").size() == 2, "the door opens")
	go(Vector2(1, 297))
	run(1.0)
	ok(w.carries("p1", "triage_kit"), "a triage kit")
	go(Vector2(10, 330))
	ok(go(Vector2(20, 480)), "to the river")
	do("raise")
	ok(go(Vector2(1, 516)) and go(Vector2(-1.5, 536)), "onto the bridge")
	run(22.0)
	ok(told("peace").size() == 1, "they stop")
	do("lower")
	run(100.0)
	report("white cloth, %d players" % heroes)
	if heroes < 4:  # these players don't fire a shot, and for four the wave is larger
		ok(told("post_fell").is_empty(), "with both banks firing the wave is held")
	ok(shot_at_us() == 0, "nobody shot at us")
	ok(go(w.place("road_on")), "and on")


func test_white_cloth() -> void:
	with_cloth(1)


func test_white_cloth_again() -> void:
	with_cloth(2)


func test_white_cloth_four() -> void:
	with_cloth(3, 4)


func test_brings_russians() -> void:
	start(1, ["kostya", "timur"])
	ok(go(Vector2(1.5, 113)), "to the crossroads")
	run(4.0)
	ok(told("may_pass").size() == 1, "nobody minds them here")
	go(Vector2(-45, 200))
	hired.order("p1", ["kostya", "timur"], "hold")
	run(2.0)
	ok(go(Vector2(3, 263)), "alone to the farmhouse")
	w.stop("p1")
	run(1.0)
	ok(do("answer"), "says something")
	run(8.0)
	ok(told("may_pass").size() == 2, "opens as quickly as for anybody")
	ok(shot_at_us() == 0, "no shot at the men left behind")
	report("brings Russians")


func test_walks_on_with_russians() -> void:
	start(1, ["kostya", "timur"])
	go(Vector2(1.5, 113))
	run(4.0)
	go(Vector2(3, 285))
	w.stop("p1")
	run(6.0)
	ok(told("warning_shot").size() == 1, "one shot into the air")
	ok(shot_at_us() > 0, "then at them")
	var first: Array = told("post_shoots").filter(func(n): return n.at in w.party())
	ok(not first.is_empty() and first[0].at in ["kostya", "timur"], "the first at a Russian")
	report("walks on with Russians")


func test_three_on_the_ice() -> void:
	start(3)
	for hero in w.heroes():
		w.who[hero].at = w.place("ice_in") + Vector2(2.0 * w.heroes().find(hero), 0)
	go(w.place("ice_out"), 1.1)
	ok(told("ice_cracks").size() >= 1, "three are too many")


func test_war_goes_on() -> void:
	start(1)
	w.who.p1.at = Vector2(-30, 480)
	run(260.0)
	report("only watches")
	ok(w.who.keys().filter(func(id): return id.begins_with("wave_")).size() == 18, "the same wave comes")


func test_saved_in_the_middle() -> void:
	var saving = load(DIR + "tests/people/saving.gd").new()
	var men := ["kostya", "timur"]
	start(2, men)
	w.who.p1.bag = ["white_cloth"]
	for goal in [Vector2(0, 60), Vector2(3, 95), Vector2(2, 520), Vector2(1, 545)]:
		if goal.y > 500.0:
			for id in ["p1", "p2"] + men:
				w.who[id].at = Vector2(w.who[id].at.x, 500)
				w.stop(id)
			do("raise")
		go(goal)
		hired.hurt("timur", 30.0)
		w.who.timur.up = hired.m.timur.is == "up"
		var wrong: String = saving.twice(func(): return {"world": w, "people": people, "posts": posts, "beats": beats, "ice": ice, "hired": hired, "hiring": hiring, "barks": hired.barks}, start.bind(2, men), func(i):
			if i % 50 == 0:
				w.walk("p1", w.at("p1") + Vector2(0, 5), 1.8)
			run(STEP * 1.01), 300)
		ok(wrong == "", "goes on the same at %s: %s" % [goal, wrong])
