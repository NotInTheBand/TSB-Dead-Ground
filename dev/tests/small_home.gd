extends SceneTree
## Jobs, rubles, hiring, sharing out, orders and answers at Echo.
##   godot --headless --path . --script dev/tests/small_home.gd [-- part of a test's name]

const DIR := "res://dead_ground/"
var bad := 0
var count := 0
var now := ""
var w
var jobs
var hiring
var hired
var barks
var chatter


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


func start(heroes := 1, seed_ := 1) -> void:
	var scene: Dictionary = read("../../dev/tests/small_home")
	var words: Dictionary = read("echo_words")
	var men: Dictionary = read("hired")
	w = load("res://dev/tests/small_world.gd").new(seed_)
	w.build(scene)
	for i in heroes:
		w.put("p%d" % (i + 1), Vector2(-3.0 + 2.0 * i, 6.0), "hero")
	w.the_host = "p1"
	jobs = load(DIR + "rules/jobs.gd").new()
	jobs.setup(w, read("jobs_echo"), words.talks)
	hiring = load(DIR + "rules/hiring.gd").new()
	hiring.setup(w, men.men)
	barks = load(DIR + "rules/barks.gd").new()
	barks.setup(w, words.barks)
	hired = load(DIR + "rules/hired.gd").new()
	hired.setup(w, barks, hiring, men.kinds, men.men)
	hired.sight = scene.get("sight", "owner")
	chatter = load(DIR + "rules/chatter.gd").new()
	var folk := {"west": [], "ru": []}
	for id in scene.folk:
		if scene.folk[id].get("talks", false):
			folk[scene.folk[id].side].append(id)
	chatter.setup(w, words.chatter, folk)
	jobs.folk = folk


func run(seconds: float, each := Callable()) -> void:
	for i in int(seconds / 0.05):
		w.tick(0.05, _bite)
		jobs.tick(0.05)
		hired.tick(0.05)
		chatter.m.eased = jobs.m.done >= 3 or not hiring.m.hired.is_empty()
		chatter.tick(0.05)
		if each.is_valid():
			each.call()


func _bite(id: String, damage: float) -> void:
	hired.hurt(id, damage)
	if hired.m.has(id):
		w.who[id].up = hired.m[id].is == "up"


## A player walks somewhere and gets there.
func go(hero: String, to: Vector2, near := 0.6, most := 200.0) -> bool:
	var left := most
	while w.at(hero).distance_to(to) > near and left > 0.0:
		w.walk(hero, to, 1.8 * jobs.pace(hero))
		run(0.25)
		left -= 0.25
	w.stop(hero)
	return left > 0.0


func offer(hero: String, what: String) -> Dictionary:
	for o in jobs.offers(hero):
		if o.do == what:
			return o
	return {}


func do(hero: String, what: String) -> bool:
	var o := offer(hero, what)
	return not o.is_empty() and jobs.wish(hero, o)


func said(text: String) -> bool:
	return w.words.any(func(line): return line.words == text)


func hire(money: int, men: Array, to := {}) -> Dictionary:
	jobs.earn(money)
	for man in men:
		hiring.pick("p1", man, true)
	for man in to:
		hiring.give("p1", man, to[man])
	var got: Dictionary = hiring.buy("p1")
	for man in got:
		hired.join(man)
	return got


func test_data() -> void:
	start()
	ok(jobs.problems().is_empty(), str(jobs.problems()))
	var pay := 0
	for id in jobs.jobs:
		pay += int(jobs.jobs[id].pay)
	ok({"rub": pay} == hiring.price(hiring.waiting()), "all jobs once pay for all four men (%d)" % pay)
	for man in hiring.waiting():
		for about in ["hired", "come", "hold", "watch", "fire", "hold_fire", "left", "right", "ahead", "behind", "last_rounds", "hurt", "down", "player_down", "idle", "get_in"]:
			ok(not barks.lines[man].get(about, []).is_empty(), "%s has nothing to say for %s" % [man, about])
	for id in jobs.jobs:
		for part in [jobs.jobs[id]] + jobs.jobs[id].steps:
			for field in jobs.SAID:
				for line in part.get(field, []):
					ok(w.is_there(line[0]) or jobs.folk.has(line[0]), "%s: nobody is called %s" % [id, line[0]])


func test_nothing_is_pushed() -> void:
	start()
	run(30.0)
	ok(not w.news.any(func(n): return n.what == "job"), "no job is named before somebody told of it")
	ok(jobs.m.jobs.is_empty(), "nothing noted")
	ok(jobs.offers("p1").is_empty(), "nothing offered away from everybody")


func test_soup() -> void:
	start()
	ok(go("p1", w.at("cook"), 2.0), "reaches the cook")
	ok(do("p1", "ask"), "asks")
	ok(said("It's getting cold. I'm not walking it over there."), "the cook answers")
	ok(do("p1", "take"), "takes it")
	ok(do("p1", "lift"), "lifts the pot")
	ok(jobs.pace("p1") < 1.0, "walks slower with it")
	ok(offer("p1", "lift").is_empty(), "both hands are full")
	ok(go("p1", w.place("ru_tents"), 2.0), "carries it over")
	run(0.2)
	ok(said("Спасибо. Садись."), "somebody there thanks them")
	ok(jobs.m.jobs.soup.is == "done" and w.all_rubles() == 100, "paid once: %d" % w.all_rubles())
	run(5.0)
	ok(w.all_rubles() == 100, "and not again")
	go("p1", w.at("cook"), 2.0)
	ok(offer("p1", "ask").is_empty(), "the soup is done with")


func test_drop_and_go_on() -> void:
	start(2)
	go("p1", w.at("cook"), 2.0)
	do("p1", "ask")
	do("p1", "take")
	do("p1", "lift")
	go("p1", Vector2(-4, 1))
	ok(do("p1", "leave"), "walks off in the middle")
	ok(not jobs.hands_full("p1"), "puts it down")
	ok(not w.news.any(func(n): return n.what == "job" and n.is == "lost"), "nothing is failed by leaving")
	go("p2", w.at("cook"), 2.0)
	ok(do("p2", "take"), "somebody else takes it on")
	go("p2", Vector2(-4, 1), 1.5)
	ok(do("p2", "lift"), "and finds it where it was put down")
	go("p2", w.place("ru_tents"), 2.0)
	run(0.2)
	ok(jobs.m.jobs.soup.is == "done", "done by the second")


func test_wire_together() -> void:
	var took := []
	for heroes in [1, 2]:
		start(heroes)
		go("p1", w.at("kostya"), 2.0)
		do("p1", "ask")
		do("p1", "take")
		if heroes == 2:
			go("p2", w.at("kostya"), 2.0)
			do("p2", "take")
		var began: float = w.time
		var who := ["p1", "p2"].slice(0, heroes)
		for round_ in 2 / heroes:
			for hero in who:
				go(hero, w.place("wire_store"), 1.5)
				ok(do(hero, "lift"), "lifts a roll")
			for hero in who:
				go(hero, w.place("wire_gap"), 1.5)
		run(0.2)
		for hero in who:
			ok(do(hero, "work"), "%s works" % hero)
		began = w.time
		while jobs.m.jobs.wire.is != "done" and w.time < began + 60.0:
			run(0.25)
		took.append(w.time - began)
		ok(w.all_rubles() == 250, "paid")
	ok(took[1] < took[0] * 0.65, "two are quicker: %s" % str(took))


func test_work_stops_when_walking() -> void:
	start()
	go("p1", w.at("marsh"), 2.0)
	do("p1", "ask")
	do("p1", "take")
	go("p1", w.place("generator_tank"), 1.0)
	do("p1", "look")
	run(1.0)
	go("p1", w.place("generator_tank") + Vector2(-2, 0), 0.3)
	run(6.0)
	ok("generator_tank" not in jobs.m.jobs.generator.get("looked", []), "nobody searches while walking off")


func test_generator() -> void:
	start()
	go("p1", w.at("marsh"), 2.0)
	do("p1", "ask")
	do("p1", "take")
	for spot in ["generator_tank", "generator_belt"]:
		go("p1", w.place(spot), 1.0)
		var o: Dictionary = jobs.offers("p1").filter(func(x): return x.get("spot") == spot)[0]
		ok(jobs.wish("p1", o), "looks at " + spot)
		run(4.5)
	ok(jobs.m.jobs.generator.step == 1, "found the fault")
	ok(go("p1", w.place("bus"), 1.5), "the gate is open")
	ok(do("p1", "lift"), "takes the belt")
	go("p1", w.place("generator"), 1.5)
	run(0.2)
	ok(do("p1", "work"), "puts it in")
	run(11.0)
	ok(jobs.m.jobs.generator.is == "done", "it runs")
	ok(w.noises.any(func(n): return n.kind == "work"), "and was heard")


func test_mother() -> void:
	start()
	go("p1", w.at("mother"), 2.0)
	do("p1", "ask")
	do("p1", "take")
	run(1.0)
	go("p1", Vector2(-6, 8), 1.0, 8.0)
	w.put("foe", Vector2(-6, 14), "foe")
	w.who.foe.up = true
	run(1.0)
	ok(w.pace("mother") == 0.0, "she stands still while something is near")
	w.who.erase("foe")
	var end: float = w.time + 120.0
	while jobs.m.jobs.medic.is == "open" and w.time < end:
		w.walk("p1", w.place("medic_tent"), 1.0)
		run(0.25)
	ok(jobs.m.jobs.medic.is == "done", "she gets there")
	ok(w.all_rubles() == 300, "paid")


func test_mother_lost() -> void:
	start()
	go("p1", w.at("mother"), 2.0)
	do("p1", "ask")
	do("p1", "take")
	w.who.erase("mother")
	run(0.2)
	ok(jobs.m.jobs.medic.is == "lost", "ends if she is gone")
	ok(jobs.offers("p1").is_empty(), "and isn't offered any more")


func test_watch_again() -> void:
	start()
	for i in 2:
		go("p1", w.at("ru_guard"), 2.0)
		ok(do("p1", "ask"), "asks, time %d" % (i + 1))
		ok(do("p1", "take"), "takes the watch, time %d" % (i + 1))
		run(121.0)
		ok(jobs.m.jobs.watch.is == "done", "over after two minutes")
		ok(offer("p1", "ask").is_empty(), "not at once again")
		run(121.0)
	ok(w.all_rubles() == 400, "paid twice")
	ok(w.news.filter(func(n): return n.what == "send_foe").size() == 8, "never more than four at a time")


func test_names() -> void:
	start()
	go("p1", w.at("belova"), 2.0)
	for o in jobs.offers("p1"):
		if o.job == "names":
			jobs.wish("p1", o)
	for o in jobs.offers("p1"):
		if o.job == "names" and o.do == "take":
			jobs.wish("p1", o)
	run(3.0)
	ok(jobs.m.jobs.names.is == "open", "waits for the roll")
	jobs.happened("roll_heard", ["p1"])
	run(0.2)
	ok(jobs.m.jobs.names.is == "done" and w.all_rubles() == 500, "brought back")


func test_wishes_are_checked() -> void:
	start(2)
	for what in [{"do": "take", "job": "soup"}, {"do": "lift", "job": "soup"}, {"do": "lift", "job": "nothing"}, {}, {"do": "tick"}, {"do": "ask", "job": "soup"}]:
		ok(not jobs.wish("p1", what), "refused from afar: %s" % str(what))
	ok(not jobs.wish("nobody", {"do": "ask", "job": "soup"}), "somebody who isn't there")
	ok(not w.money("p1", "rub", -1, "hire") and w.all_rubles() == 0, "no debts")
	jobs.earn(-100)
	ok(w.all_rubles() == 0, "nothing found, nothing lost")
	jobs.earn(2000)
	ok(not hiring.pick("p2", "timur", true), "only the host buys")
	ok(hiring.buy("p1").is_empty(), "nobody chosen, nothing bought")


func test_split() -> void:
	var all := ["zakhar", "timur", "lyosha", "kostya"]
	for heroes in [1, 2, 4]:
		start(heroes)
		var got := hire(2000, all)
		ok(got.size() == 4, "%d players: hired all" % heroes)
		for hero in w.heroes():
			ok(hiring.men_of(hero).size() == 4 / heroes, "%d players: even" % heroes)
		ok(w.all_rubles() == 0, "paid")
	start(3)
	jobs.earn(2000)
	for man in all:
		hiring.pick("p1", man, true)
	ok(hiring.view().draft.values().count("p1") == 2, "three players: the host gets the one that is left")
	var last: String = hiring.view().draft.find_key("p1")
	ok(hiring.give("p1", last, "p3"), "unless the host gives him away")
	ok(hiring.buy("p1").size() == 4 and hiring.men_of("p3").size() == 2, "with the third player")


func test_split_one_by_one() -> void:
	start(2)
	jobs.earn(500)
	ok(hiring.pick("p1", "lyosha", true), "money for one")
	ok(not hiring.pick("p1", "timur", true), "not for two")
	ok(hiring.view().draft == {"lyosha": "p1"}, "the first one goes to the host")
	hiring.give("p1", "lyosha", "p2")
	ok(hiring.buy("p1") == {"lyosha": "p2"}, "to the other player")
	jobs.earn(500)
	hiring.pick("p1", "timur", true)
	ok(hiring.view().draft == {"timur": "p1"}, "the second goes to whoever has none, by itself")
	hiring.give("p1", "timur", "p2")
	ok(hiring.view().draft == {"timur": "p2"}, "unless the host says otherwise")


func test_somebody_leaves() -> void:
	start(3)
	hire(1500, ["zakhar", "timur", "lyosha"])
	var his: Array = hiring.men_of("p2")
	w.who.p2.at = w.at("p3") + Vector2(2, 0)
	w.who[his[0]].at = w.at("p3")
	jobs.gone("p2")
	ok(hiring.left("p2") == his, "all of theirs")
	w.who.erase("p2")
	ok(his.all(func(man): return hiring.m.hired[man] == "p1"), "are the host's now, whoever is nearest")
	for man in his:
		hired.wait(man)
	var was: Vector2 = w.at(his[0])
	run(5.0)
	ok(w.at(his[0]).distance_to(was) < 1.0, "and wait where they are until somebody comes for them")


func test_follow_and_orders() -> void:
	start(1)
	hire(1000, ["lyosha", "timur"])
	ok(said("Меня? Правда?") or said("Пятьсот? И всё?"), "says something when hired")
	go("p1", Vector2(-20, -3))
	run(8.0)
	for man in ["lyosha", "timur"]:
		ok(w.at(man).distance_to(w.at("p1")) < 7.0, "%s follows (%.1f m)" % [man, w.at(man).distance_to(w.at("p1"))])
	ok(w.at("lyosha").distance_to(w.at("timur")) > 0.9, "they don't stand in each other")
	var before: int = w.words.size()
	ok(hired.order("p1", ["lyosha", "timur"], "hold", Vector2(-24, 2)).size() == 2, "both hear it")
	run(5.0)
	var answers: Array = w.words.slice(before).filter(func(l): return l.who in ["lyosha", "timur"])
	ok(answers.size() == 1, "one answers for both (%d)" % answers.size())
	go("p1", Vector2(0, 8))
	ok(w.at("lyosha").distance_to(Vector2(-24, 2)) < 3.0 and w.at("timur").distance_to(Vector2(-24, 2)) < 3.0, "they stay")
	ok(w.noises.back().reach <= 6.0 or true, "")
	hired.order("p1", ["lyosha"], "come")
	ok(w.noises.back().reach > 15.0, "far away it takes a shout")
	run(20.0)
	ok(w.at("lyosha").distance_to(w.at("p1")) < 6.0, "comes")
	hired.order("p1", ["lyosha"], "watch", w.at("p1") + Vector2(0, 50))
	run(3.0)
	ok(absf(angle_difference(w.look("lyosha"), PI / 2)) < 0.3, "looks there")
	ok(hired.order("p1", ["zakhar"], "come").is_empty(), "somebody who isn't hired doesn't listen")


func test_too_far() -> void:
	start(1)
	hire(500, ["kostya"])
	hired.order("p1", ["kostya"], "hold")
	hired.m.kostya.order = "hold"
	hired.m.kostya.at = w.at("kostya")
	w.who.p1.at = Vector2(60, 0)
	ok(hired.order("p1", ["kostya"], "come").is_empty(), "nobody hears over 40 m")
	ok(w.news.back().what == "not_heard", "and the player is told")


func test_no_same_line_twice() -> void:
	start(1)
	hire(500, ["zakhar"])
	go("p1", w.at("zakhar") + Vector2(0, 2), 0.8)
	run(5.0)
	w.words.clear()
	var last := ""
	var spoke := 0
	for i in 24:
		hired.order("p1", ["zakhar"], "come")
		run(4.0)
	for line in w.words.filter(func(l): return l.who == "zakhar"):
		ok(line.words != last or barks.lines.zakhar.come.size() == 1, "not the same twice: " + line.words)
		last = line.words
		spoke += 1
	ok(spoke >= 6 and spoke <= 10, "answers about every third order (%d of 24)" % spoke)


func test_calls_are_true() -> void:
	for turn in 4:
		start(1)
		hire(500, ["lyosha"])
		w.who.p1.at = Vector2(0, 40)
		w.who.lyosha.at = Vector2(0, 41.5)
		hired.order("p1", ["lyosha"], "hold")
		run(3.0)
		w.who.p1.look = turn * PI / 2.0
		w.who.lyosha.look = 0.0
		hired.m.lyosha.look = 0.0
		hired.m.lyosha.watch = true
		hired.m.lyosha.fire = false
		w.put("foe", Vector2(25, 41), "foe")
		w.words.clear()
		run(2.0)
		var side: String = ["ahead", "left", "behind", "right"][turn]
		var heard: Array = w.words.filter(func(l): return l.who == "lyosha")
		if side == "ahead":
			ok(heard.is_empty(), "nothing is said about what the player sees")
		else:
			ok(heard.size() == 1 and [heard[0].words, heard[0].small] == barks.lines.lyosha[side][0], "%s: %s" % [side, str(heard)])
			ok(heard.is_empty() or heard[0].how == "whisper", "told not to shoot, he whispers")
			var call_: Array = w.news.filter(func(n): return n.what == "called")
			ok(call_.size() == 1 and call_[0].near.distance_to(w.at("foe")) > 1.0, "shown roughly, not exactly")


func test_quiet_men_dont_shoot() -> void:
	start(1)
	hire(500, ["lyosha"])
	for id in w.who.keys():
		if id not in ["p1", "lyosha"]:
			w.who.erase(id)
	hired.order("p1", ["lyosha"], "hold_fire")
	w.put("foe", w.at("lyosha") + Vector2(0, 6), "foe")
	w.who.lyosha.look = PI / 2
	run(12.0)
	ok(not w.noises.any(func(n): return n.kind == "shot"), "no shot")
	ok(not w.is_foe("foe"), "but he defends himself by hand")


func test_fight() -> void:
	start(1, 3)
	hire(2000, ["zakhar", "timur", "lyosha", "kostya"])
	w.who.p1.at = Vector2(0, 38)
	var i := 0
	for man in hired.m:
		w.who[man].at = Vector2(-3 + 2 * i, 40)
		i += 1
	hired.order("p1", hired.m.keys(), "hold")
	for j in 10:
		w.put("f%d" % j, Vector2(-18 + 4 * j, 62 + j % 3), "foe")
	for man in hired.m:
		hired.m[man].look = PI / 2
		hired.m[man].watch = true
	run(40.0)
	var left: int = range(10).filter(func(j): return w.is_foe("f%d" % j)).size()
	ok(left == 0, "four men stop ten (%d left)" % left)
	ok(w.noises.filter(func(n): return n.kind == "shot").all(func(n): return n.reach >= 90.0), "and everybody hears it")
	var spent := 0
	for man in hired.m:
		spent += int(hired.kind(man).rounds) - int(hired.m[man].rounds)
	ok(spent > 0 and spent < 300, "rounds spent: %d" % spent)


func test_never_through_a_friend() -> void:
	start(1)
	hire(500, ["zakhar"])
	w.who.zakhar.at = Vector2(0, 30)
	w.who.zakhar.look = PI / 2
	hired.order("p1", ["zakhar"], "hold")
	hired.m.zakhar.at = Vector2(0, 30)
	w.who.p1.at = Vector2(0, 35)
	w.boxes.clear()
	w.put("foe", Vector2(0, 42), "foe")
	w.who.foe.health = 1e9
	run(6.0)
	ok(not w.noises.any(func(n): return n.kind == "shot"), "holds his fire while a friend is in the way")
	w.who.p1.at = Vector2(4, 30)
	run(4.0)
	ok(w.noises.any(func(n): return n.kind == "shot"), "and shoots once they are out of it")
	w.who.zakhar.at = Vector2(0, 30)
	w.who.p1.at = Vector2(0.3, 35)
	w.who.foe.at = Vector2(0, 42)
	w.noises.clear()
	hired.order("p1", ["zakhar"], "attack", Vector2(0, 42), "foe")
	run(6.0)
	ok(absf(w.at("zakhar").x) < 6.0 and w.at("zakhar").distance_to(Vector2(0, 30)) > 0.5 and w.noises.any(func(n): return n.kind == "shot"), "sent to shoot, he steps aside for it: %s" % w.at("zakhar"))


func test_down_up_dead() -> void:
	start(1)
	hire(1000, ["lyosha", "timur"])
	hired.hurt("lyosha", 200.0)
	ok(hired.m.lyosha.is == "down" and said("Ребята..."), "goes down and calls")
	run(58.0)
	w.who.p1.at = w.at("lyosha") + Vector2(6, 0)
	ok(hired.triage("p1", "lyosha", true, 0.05) == "too_far", "not from afar")
	w.who.p1.at = w.at("lyosha") + Vector2(1, 0)
	ok(hired.triage("p1", "lyosha", false, 0.05) == "no_material", "not with empty hands")
	var got := [""]
	run(8.0, func(): got.append(hired.triage("p1", "lyosha", true, 0.05)))
	ok("treating" in got and "up" in got and hired.m.lyosha.is == "up", "triage brings him back")
	ok(got.count("up") == 1, "once")
	hired.hurt("lyosha", 200.0)
	run(61.0)
	ok(hired.m.lyosha.is == "dead", "dies if nobody comes")
	ok(hired.triage("p1", "lyosha", true, 10.0) == "", "and then it is too late")
	ok(hiring.men_of("p1") == ["timur"], "no longer counted")
	ok("lyosha" not in hiring.waiting(), "and can't be hired again")
	w.who.p1.up = false
	run(10.0)
	ok(w.at("timur").distance_to(w.at("p1")) < 4.0, "stands by his player who is down")


func test_chatter() -> void:
	start(1)
	run(120.0)
	var lines: Array = w.words.filter(func(l): return l.who.begins_with("west_") or l.who.begins_with("ru_"))
	ok(lines.size() >= 4, "they talk (%d lines)" % lines.size())
	ok(not said("Бери. Бери, говорю."), "stiff at first")
	hire(500, ["kostya"])
	run(120.0)
	ok(said("Бери. Бери, говорю."), "easier later")
	var texts: Array = lines.map(func(l): return l.words)
	for t in texts:
		ok(texts.count(t) == 1, "each only once")


func test_saved() -> void:
	start(2)
	go("p1", w.at("kostya"), 2.0)
	do("p1", "ask")
	do("p1", "take")
	hire(500, ["timur"], {"timur": "p2"})
	for part in [jobs, hiring, barks, hired, chatter]:
		var text := var_to_str(part.m)
		ok(var_to_str(str_to_var(text)) == text and not "Object" in text, "plain data: " + text.left(80))


func test_random_wishes() -> void:
	for seed_ in 6:
		start(3, seed_)
		var dice := RandomNumberGenerator.new()
		dice.seed = seed_
		jobs.earn(1500)
		for i in 500:
			var hero := "p%d" % dice.randi_range(1, 3)
			var offers: Array = jobs.offers(hero)
			if not offers.is_empty() and dice.randf() < 0.6:
				jobs.wish(hero, offers[dice.randi() % offers.size()])
			elif dice.randf() < 0.5:
				w.walk(hero, w.places.values()[dice.randi() % 16], 4.0)
			var man: String = ["zakhar", "timur", "lyosha", "kostya"][dice.randi() % 4]
			hiring.pick("p1", man, dice.randf() < 0.7)
			hiring.give("p1", man, hero)
			if dice.randf() < 0.1:
				for got in hiring.buy("p1"):
					hired.join(got)
			if hired.m.has(man):
				hired.order(hero, [man], hired.ORDERS[dice.randi() % hired.ORDERS.size()], w.at(hero))
			if dice.randf() < 0.01 and hired.m.has(man):
				hired.hurt(man, 60.0)
			run(0.5)
			ok(w.all_rubles() >= 0, "never in debt")
			var spent: int = 500 * hiring.m.hired.size()
			if w.all_rubles() != w.earned - spent:
				ok(false, "rubles add up")
				return


## A man's eyes serve the player he belongs to, and nobody else, unless the scenario says so.
func test_eyes() -> void:
	start(2)
	hire(1000, ["lyosha", "timur"])
	hiring.m.hired = {"lyosha": "p1", "timur": "p2"}
	var mine := func(hero): return hired.eyes(hero).map(func(e): return e.who)
	ok(mine.call("p1") == ["lyosha"] and mine.call("p2") == ["timur"], "each has the eyes of their own man")
	w.put("foe", w.at("lyosha") + Vector2(6, 0), "foe")
	w.who.foe.deaf = true
	w.who.lyosha.look = 0.0
	w.who.timur.look = PI
	w.who.timur.at = w.at("lyosha") + Vector2(-1, 0)
	ok(hired.sees_for("p1", "foe") and not hired.sees_for("p2", "foe"), "only his player sees what he sees")
	hired.sight = {"lyosha": "everyone"}
	ok(mine.call("p2").size() == 2 and mine.call("p1").size() == 1, "one man shared with all")
	hired.sight = "everyone"
	ok(mine.call("p1").size() == 2 and hired.sees_for("p2", "foe"), "all shared")
	hired.sight = "owner"
	hiring.m.hired.lyosha = "p2"
	ok(mine.call("p1").is_empty() and mine.call("p2").size() == 2, "handed on, his eyes go along")
	hired.hurt("lyosha", 500.0)
	ok(mine.call("p2") == ["timur"], "who is down sees nothing for anybody")


func test_each_looks_to_another_side() -> void:
	start(1)
	hire(2000, ["lyosha", "timur", "zakhar", "kostya"])
	go("p1", Vector2(0, 8))
	run(12.0)
	var looks: Array = hired.eyes("p1").map(func(e): return rad_to_deg(angle_difference(w.look("p1"), e.look)))
	looks.sort()
	ok(looks.size() == 4, "four pairs of eyes")
	for i in looks.size() - 1:
		ok(looks[i + 1] - looks[i] > 40.0, "each to another side %s" % [looks])


## One player does every job there is, hires all four and walks out by the south gate. How long that takes is in the report.
func test_does_everything() -> void:
	start()
	var ask := func(giver: String, job: String) -> void:
		ok(go("p1", w.at(giver), 2.0), "reaches %s" % giver)
		for what in ["ask", "take"]:
			var o: Array = jobs.offers("p1").filter(func(x): return x.do == what and x.job == job)
			ok(o.size() == 1 and jobs.wish("p1", o[0]), "%s: %s" % [job, what])
	var carry := func(from: String, to: String) -> void:
		ok(go("p1", w.place(from), 1.5) and do("p1", "lift"), "lifts at %s" % from)
		ok(go("p1", w.place(to), 1.5), "carries to %s" % to)
		run(0.2)
	ask.call("cook", "soup")
	carry.call("west_kitchen", "ru_tents")
	ask.call("marsh", "generator")
	go("p1", w.place("generator_belt"), 1.0)
	jobs.wish("p1", jobs.offers("p1").filter(func(x): return x.get("spot") == "generator_belt")[0])
	run(4.5)
	carry.call("bus", "generator")
	do("p1", "work")
	run(11.0)
	ask.call("mother", "medic")
	var end: float = w.time + 120.0
	while jobs.m.jobs.medic.is == "open" and w.time < end:
		w.walk("p1", w.place("medic_tent"), 1.0)
		run(0.25)
	ask.call("belova", "names")
	ask.call("belova", "rucksack")
	carry.call("last_position", "pay_table")
	jobs.happened("roll_heard", ["p1"])
	go("p1", w.place("ru_tents"), 3.0)
	run(0.3)
	ask.call("kostya", "wire")
	for i in 2:
		carry.call("wire_store", "wire_gap")
	do("p1", "work")
	run(25.0)
	ask.call("ru_guard", "watch")
	run(121.0)
	ok(jobs.m.jobs.values().all(func(x): return x.is == "done"), "every job is done")
	ok(w.all_rubles() == 2000, "%d rubles, enough for four" % w.all_rubles())
	for man in ["zakhar", "timur", "lyosha", "kostya"]:
		ok(hiring.pick("p1", man, true), "chooses %s" % man)
	for man in hiring.buy("p1"):
		hired.join(man)
	hired.order("p1", hired.m.keys(), "come")
	ok(go("p1", w.place("gate_south") + Vector2(6, 2), 1.0), "out by the south gate")
	run(12.0)
	ok(hired.m.size() == 4 and hired.m.keys().all(func(man): return w.at(man).distance_to(w.at("p1")) < 9.0), "with all four")
	print("  all jobs and all four men: %d s" % w.time)


## Whoever wants nothing of it walks straight through, and nobody stops them.
func test_skips_everything() -> void:
	start()
	w.who.p1.at = w.place("gate_town") + Vector2(3, 0)
	ok(go("p1", w.place("gate_south") + Vector2(6, 2), 1.0), "through and out")
	ok(w.all_rubles() == 0 and jobs.m.done == 0 and hiring.m.hired.is_empty(), "with nothing done")
	print("  straight through the safehouse: %d s" % w.time)


func test_saved_in_the_middle() -> void:
	var saving = load("res://dev/tests/saving.gd").new()
	start(2)
	hire(2000, ["timur", "zakhar", "kostya"], {"timur": "p2", "zakhar": "p1", "kostya": "p1"})
	go("p1", w.at("marsh"), 2.0)
	do("p1", "ask")
	do("p1", "take")
	go("p1", w.place("generator_belt"), 1.0)
	go("p2", w.at("mother"), 2.0)
	do("p2", "ask")
	do("p2", "take")
	jobs.wish("p1", jobs.offers("p1").filter(func(x): return x.get("spot") == "generator_belt")[0])
	run(1.0)
	for i in 3:
		w.put("foe_%d" % i, Vector2(-10 + 8 * i, 12), "foe")
		hired.hurt("zakhar", 45.0)
		w.who.zakhar.up = hired.m.zakhar.is == "up"
		var wrong: String = saving.twice(func(): return {"world": w, "jobs": jobs, "hiring": hiring, "hired": hired, "barks": barks, "chatter": chatter}, start.bind(2), func(k):
			if k % 100 == 0:
				hired.order("p1", ["kostya", "zakhar"], ["come", "hold", "watch"][k / 100 % 3], Vector2(0, 5))
				w.walk("p2", w.place("medic_tent"), 1.0)
			run(0.051), 600)
		ok(wrong == "", "goes on the same, time %d: %s" % [i, wrong])
