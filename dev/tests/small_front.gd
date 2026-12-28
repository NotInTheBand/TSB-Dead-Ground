extends SceneTree
## Posts of both sides: whom they let through, whom they shoot at, and how a fight between two of them ends.
##   godot --headless --path . --script dev/tests/small_front.gd [-- part of a test's name]

const DIR := "res://dead_ground/"
var bad := 0
var count := 0
var now := ""
var w
var posts


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	for method in get_method_list():
		if method.name.begins_with("test_") and (only.is_empty() or only[0] in method.name):
			now = method.name
			call(method.name)
	print("%d checks, %d wrong" % [count, bad])
	quit(1 if bad else 0)


func ok(yes: bool, what: String) -> void:
	count += 1
	if not yes:
		bad += 1
		print("WRONG  %s: %s" % [now, what])


func read(name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "data/%s.json" % name))


func start(heroes := 1, russians := 0, change := {}, seed_ := 1) -> void:
	w = load("res://dev/tests/small_world.gd").new(seed_)
	w.build({"places": {}}, Rect2(-150, -120, 400, 240))
	var scene: Dictionary = read("../../dev/tests/small_front")
	for id in change:
		scene[id].merge(change[id], true)
	for i in 3:
		w.put("w%d" % (i + 1), Vector2(0, -4 + 4 * i), "west")
		w.put("e%d" % (i + 1), Vector2(120, -4 + 4 * i), "ru")
	for i in heroes:
		w.put("p%d" % (i + 1), Vector2(-60, 2 * i), "hero")
	for i in russians:
		w.put("r%d" % (i + 1), Vector2(-62, 2 * i), "ru")
		w.men.append("r%d" % (i + 1))
	for i in heroes:
		w.who["p%d" % (i + 1)].bag = ["white_cloth"]
	posts = load(DIR + "rules/posts.gd").new()
	posts.setup(w, read("posts"), scene)
	for id in w.who:
		w.who[id].look = PI if id[0] == "w" else 0.0
	for i in 3:
		w.who["e%d" % (i + 1)].look = PI


func run(seconds: float) -> void:
	for i in int(seconds / 0.05):
		w.tick(0.05)
		posts.tick(0.05)


## The whole party goes there.
func go(to: Vector2, seconds: float, who := []) -> void:
	for id in (w.party() if who.is_empty() else who):
		w.walk(id, to + (w.at(id) - w.at("p1")).limit_length(4.0), 1.8)
	run(seconds)


func halt() -> void:
	for id in w.party():
		w.stop(id)


func told(what: String) -> Array:
	return w.news.filter(func(n): return n.what == what)


func shot_at() -> Array:
	return told("post_shoots").filter(func(n): return n.at in w.party())


func do(what: String) -> bool:
	for o in posts.offers("p1"):
		if o.do == what:
			return posts.wish("p1", o)
	return false


func test_own_side() -> void:
	start()
	go(Vector2(-6, 0), 40.0)
	ok(told("may_pass").size() == 1, "one's own let one in")
	ok(shot_at().is_empty(), "and don't shoot")


func test_russians_make_west_wary() -> void:
	start(1, 2)
	go(Vector2(-6, 0), 13.0)
	ok(told("called_out").size() == 1 and posts.stance("west_post") == "wary", "called, and wary: " + posts.stance("west_post"))
	halt()
	run(5.0)
	ok(do("speak"), "answers")
	run(1.0)
	ok(do("raise"), "holds up a white cloth")
	run(1.0)
	ok(told("may_pass").size() == 1, "that gets them in")
	ok(told("warning_shot").is_empty() and shot_at().is_empty(), "without a shot")


func test_walking_on_is_answered() -> void:
	start(1, 2)
	go(Vector2(-6, 0), 40.0)
	ok(told("warning_shot").size() == 1, "one warning")
	ok(not shot_at().is_empty(), "then they shoot")
	var first: float = shot_at()[0].t if not shot_at().is_empty() else 0.0
	ok(first - told("warning_shot")[0].t >= 4.0, "with time to turn round (%.1f s)" % (first - told("warning_shot")[0].t))


func test_going_away_is_safe() -> void:
	start(1, 2, {"west_post": {"begins": -80}})
	go(Vector2(-6, 0), 23.0)
	ok(told("warning_shot").size() == 1, "a hostile post warns, too")
	go(Vector2(-90, 0), 30.0)
	ok(shot_at().size() <= 1, "whoever goes away isn't shot at (%d)" % shot_at().size())


func test_men_left_behind() -> void:
	start(1, 2)
	go(Vector2(-6, 0), 40.0, ["p1"])
	ok(told("may_pass").size() == 1, "alone it is easy")
	ok(posts.stance("west_post") == "open", "open")


func test_a_russian_speaks_for_them() -> void:
	start(1, 1)
	for id in w.party():
		w.who[id].at.x = 178.0 + (2.0 if id == "p1" else 0.0)
	for i in 3:
		w.who["e%d" % (i + 1)].look = 0.0
	go(Vector2(126, 0), 13.0)
	ok(told("called_out").size() == 1, "called in Russian")
	halt()
	run(1.0)
	ok(do("man_speaks"), "his own answers")
	run(4.0)
	ok(told("may_pass").size() == 1, "and it opens")
	start(1, 0)
	w.who.p1.at.x = 180.0
	for i in 3:
		w.who["e%d" % (i + 1)].look = 0.0
	go(Vector2(126, 0), 13.0)
	halt()
	run(5.0)
	ok(not do("man_speaks"), "nobody there who could")
	ok(told("may_pass").is_empty(), "alone it takes more")
	do("speak")
	do("raise")
	run(1.0)
	ok(told("may_pass").size() == 1, "but it can be done")


func test_deserters() -> void:
	start(1, 1, {"east_post": {"minds": {"ru": -40}}})
	for id in w.party():
		w.who[id].at.x = 178.0
	for i in 3:
		w.who["e%d" % (i + 1)].look = 0.0
	go(Vector2(126, 0), 13.0)
	ok(posts.stance("east_post") == "hostile", "a post that takes them for deserters is hostile with them: " + posts.stance("east_post"))


func test_a_shot_at_them() -> void:
	start()
	go(Vector2(-6, 0), 40.0)
	posts.struck("w1", "p1")
	ok(posts.stance("west_post") == "hostile", "hit one and it is over")


func test_two_posts_fight_and_stop() -> void:
	start(1, 1, {"west_post": {"fights": "east_post"}, "east_post": {"fights": "west_post", "at": [70, 0]}})
	for i in 3:
		w.who["e%d" % (i + 1)].at.x = 70.0
	w.put("foe", Vector2(30, 80), "foe")
	run(20.0)
	var shots: int = told("post_shoots").size()
	ok(shots > 20, "they shoot at each other (%d)" % shots)
	ok(w.at("foe").distance_to(Vector2(30, 80)) > 5.0 or not w.is_foe("foe"), "and it draws the infected")
	posts.m.west_post.trust = 60.0
	posts.m.east_post.trust = 60.0
	w.who.p1.at = Vector2(-5, 0)
	run(1.0)
	ok(do("truth"), "one hears it")
	w.who.p1.at = Vector2(75, 0)
	run(1.0)
	ok(do("truth"), "the other, too")
	ok(told("peace").size() == 1, "peace")
	var before: int = told("post_shoots").size()
	w.who.erase("foe")
	run(10.0)
	ok(told("post_shoots").size() == before, "nobody shoots any more")


func test_fight_lasts() -> void:
	var fell := 0
	for seed_ in 5:
		start(0, 0, {"west_post": {"fights": "east_post"}, "east_post": {"fights": "west_post", "at": [70, 0]}}, seed_)
		for i in 3:
			w.who["e%d" % (i + 1)].at.x = 70.0
		run(180.0)
		fell += told("post_fell").size()
	ok(fell <= 1, "a fight between posts lasts longer than three minutes (%d of 5 were over)" % fell)


func test_infected_come_first() -> void:
	start(1, 2, {"west_post": {"begins": -80}})
	w.put("foe", Vector2(-20, 6), "foe")
	run(12.0)
	ok(not w.is_foe("foe"), "a post shoots at the infected")


func test_random_walks() -> void:
	for seed_ in 8:
		start(2, 2, {"west_post": {"fights": "east_post"}, "east_post": {"fights": "west_post"}}, seed_)
		var dice := RandomNumberGenerator.new()
		dice.seed = seed_
		for i in 60:
			for id in w.party():
				if dice.randf() < 0.3 and w.is_up(id):
					w.walk(id, Vector2(dice.randf_range(-80, 200), dice.randf_range(-60, 60)), 3.0)
			for hero in ["p1", "p2"]:
				var offers: Array = posts.offers(hero)
				if not offers.is_empty() and dice.randf() < 0.5:
					posts.wish(hero, offers[dice.randi() % offers.size()])
			run(2.0)
		var warned := told("warning_shot")
		for n in shot_at():
			ok(warned.any(func(x): return x.post == n.post and x.t <= n.t - 3.9), "nobody is shot at without a warning")


func river(heroes: int, russians: int) -> void:
	start(heroes, russians, {"west_post": {"fights": "east_post", "begins": -20}, "east_post": {"fights": "west_post", "at": [90, 0], "begins": -10}})
	for i in 3:
		w.who["e%d" % (i + 1)].at.x = 90.0


func test_white_cloth_between_two() -> void:
	river(1, 0)
	w.who.p1.at = Vector2(45, 40)
	ok(do("raise"), "up with it")
	go(Vector2(45, 4), 25.0)
	ok(told("truce").size() == 1, "both stop to look")
	var before: int = told("post_shoots").size()
	run(10.0)
	ok(told("post_shoots").size() == before, "nobody shoots meanwhile")
	ok(told("peace").is_empty(), "not over yet")
	run(15.0)
	ok(told("peace").size() == 1, "then it is over")


func test_leaving_too_early() -> void:
	river(1, 0)
	w.who.p1.at = Vector2(45, 4)
	do("raise")
	run(8.0)
	do("lower")
	var before: int = told("post_shoots").size()
	run(10.0)
	ok(told("post_shoots").size() > before, "they go on")
	ok(told("peace").is_empty(), "no peace")
	do("raise")
	run(2.0)
	posts.shot(w.at("p1"), "p1")
	ok(posts.cloths.is_empty(), "a shot takes the cloth down")


func test_a_countryman_shouts() -> void:
	river(1, 1)
	w.who.p1.at = Vector2(55, 40)
	w.who.r1.at = Vector2(56, 40)
	ok(do("man_shouts"), "he shouts to his own")
	run(3.0)
	var before: int = told("post_shoots").filter(func(n): return n.post == "east_post").size()
	run(10.0)
	ok(told("post_shoots").filter(func(n): return n.post == "east_post").size() == before, "they hold their fire")
	ok(told("peace").is_empty(), "the others don't yet")


func lone(russians: int) -> void:
	start(1, russians, {"west_post": {"begins": -200, "asks": true}})
	posts.m.west_post.trust = -100.0


func test_lone_post() -> void:
	var took := []
	for russians in [0, 1]:
		lone(russians)
		go(Vector2(-6, 0), 13.5)
		halt()
		var began: float = w.time
		ok(do("answer"), "asks for a word")
		run(20.0)
		ok(told("may_pass").size() == 1, "the door opens")
		ok(shot_at().is_empty(), "nobody is shot at while they talk")
		if told("may_pass").size() == 1:
			took.append(told("may_pass")[0].t - began)
	ok(took.size() == 2 and took[1] > took[0] * 1.8, "with a Russian it takes twice as long %s" % [took])


func test_lone_post_aims_at_the_russian() -> void:
	lone(1)
	go(Vector2(-6, 0), 40.0)
	ok(not shot_at().is_empty() and shot_at()[0].at == "r1", "the first shot is for him")


func test_saved() -> void:
	river(1, 0)
	w.who.p1.at = Vector2(45, 4)
	do("raise")
	run(10.0)
	var kept: Dictionary = posts.save()
	var again = load(DIR + "rules/posts.gd").new()
	again.setup(w, read("posts"), posts.posts)
	again.load(kept)
	posts = again
	run(12.0)
	ok(told("peace").size() == 1, "goes on after loading")
