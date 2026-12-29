extends SceneTree
## How camps receive a group: always the same answer for the same people, always a warning before a shot, and always a way to
## make it better. godot --headless --path . --script dev/tests/camps.gd

var kit = load("res://dev/tests/kit.gd").new()
var w
var crew
var camps
var _all := []
var told := []


func _init() -> void:
	_try_table()
	_try_unseen()
	_try_warned()
	_try_soldiers()
	_try_left_behind()
	_try_speaker()
	_try_town()
	_try_trade()
	_try_two_groups()
	_try_memory()
	_try_infected()
	_try_saved()
	_try_time()
	_end()
	kit.done(self)


func _end() -> void:
	for i in range(_all.size() - 1, 0, -1):
		if _all[i] != null and _all[i].has_method("close"):
			_all[i].close()
	_all = []


## `with`: {player: [who goes with them]}. Everybody stands beside their player.
## `guards`: the halt is held by soldiers who live by themselves (rules/soldiers.gd).
func _start(with := {}, players := 1, seed_ := 1, guards := false) -> void:
	_end()
	told = []
	var scene: Dictionary = kit.lib.json("data/scenes/try_camps").duplicate(true)
	var changes := {"course": []}
	if guards:
		changes.soldiers = {"men": []}
		changes.crew = scene.crew
		for id in scene.crew.camps.halt.men:
			var one: Dictionary = scene.crew.folk[id]
			changes.soldiers.men.append({"id": id, "side": "west", "at": one.at, "facing": one.facing, "name": one.name, "task": "defend"})
			changes.crew.folk.erase(id)
	_all = kit.scene_with_all("try_camps", players, seed_, {}, changes)
	w = _all[0]
	crew = _all[2]
	camps = crew.camps
	crew.listener = func(what, more): told.append([what, more, w.time])
	for p in with:
		for man in with[p]:
			crew.join(man, p)


func _put(id: String, at: Vector2) -> void:
	w.body.bodies[id].at = at
	w.body.stop(id)
	if w.s.heroes.has(id):
		w.s.heroes[id].at = at
	else:
		crew.world.men[id].at = at


## The player and all of theirs there, in a row across the way to the camp.
func _bring(player: String, at: Vector2, those: Array = [player] + crew.led_by(player)) -> void:
	for i in those.size():
		_put(those[i], at + Vector2((i % 4 - 1.5) * 1.5, 1.5 * (i / 4)))


func _run(seconds: float) -> void:
	kit.run(w, seconds, func(): for h in w.s.heroes.values(): h.health = maxf(h.health, 50.0))


func _is(camp: String, player := "p1") -> String:
	var g: Dictionary = camps.m.camps[camp].groups.get(player, {})
	return "" if g.is_empty() or g.is == "" else camps.WORDS[g.step]


func _n(what: String) -> int:
	return told.filter(func(t): return t[0] == what).size()


func _shots_at_us() -> Array:
	return told.filter(func(t): return t[0] == "camp_shoots" and not t[1].at.begins_with("i"))


func _try_table() -> void:
	var data: Dictionary = kit.lib.json("data/camps")
	var judge := func(is_of: String, west: int, ru: int, town: int, more := {}, better := 0, help := 0, lost := false) -> int:
		var all := []
		for one in [["west", west], ["ru", ru], ["town", town]]:
			for i in one[1]:
				all.append({"side": one[0], "armed": one[0] != "town"})
		return load("res://dead_ground/rules/camps.gd").judge({"army": is_of}.merged(more), data.rules, all, better, help, lost).step
	for t in [["west", 1, 0, 0, 0], ["west", 4, 0, 6, 0], ["west", 3, 1, 0, 1], ["west", 2, 2, 0, 2], ["west", 1, 3, 0, 2], ["ru", 1, 0, 0, 2], ["ru", 1, 2, 0, 1], ["ru", 0, 3, 0, 0], ["ru", 1, 1, 1, 1],
			["town", 4, 0, 9, 0], ["town", 3, 2, 0, 1], ["town", 5, 5, 0, 2], ["town", 9, 0, 0, 1]]:
		kit.ok("%s for %d west, %d ru, %d town: %d" % t, judge.call(t[0], t[1], t[2], t[3]) == t[4])
	kit.ok("a step harder", judge.call("west", 1, 0, 0, {"shift": 1}) == 1 and judge.call("west", 1, 3, 0, {"shift": 1}) == 2)
	kit.ok("open to all", judge.call("both", 1, 9, 0, {"first": "open"}) == 0)
	kit.ok("deserters", judge.call("none", 2, 0, 0, {"first": "reversed"}) == 0 and judge.call("none", 4, 0, 0, {"first": "reversed"}) == 1 and judge.call("none", 4, 1, 0, {"first": "reversed"}) == 0)
	kit.ok("speaking and a cloth", judge.call("ru", 1, 1, 0, {}, 1) == 1 and judge.call("ru", 1, 1, 0, {}, 2) == 0)
	kit.ok("help counts, a loss never goes back to open", judge.call("ru", 1, 2, 0, {}, 0, 5) == 0 and judge.call("ru", 0, 3, 0, {}, 2, 99, true) == 1)
	# more of the other army never makes it better
	for west in range(1, 5):
		var last := 0
		for ru in 17:
			var now: int = judge.call("west", west, ru, 0)
			kit.ok("%d and %d" % [west, ru], now >= last)
			last = now


func _try_unseen() -> void:
	_start({"p1": ["timur", "lyosha", "kostya"]})
	_bring("p1", Vector2(0, -15))
	_run(1.0)
	var see: Array = w.view("p1").me.get("camps", [])
	var halt: Array = see.filter(func(c): return c.id == "halt")
	kit.ok("known beforehand, and not seen by them: %s" % [see], halt.size() == 1 and halt[0].is == "" and halt[0].would == "on_edge" and halt[0].speaker == "p1")
	_bring("p1", Vector2(0, 12))
	_start({"p1": []})
	_bring("p1", Vector2(0, 13))
	_run(1.0)
	kit.ok("behind the farm nobody knows of the halt", not w.view("p1").me.get("camps", []).any(func(c): return c.id == "halt"))


## What each of a camp shows.
func _signs(id: String) -> Array:
	return camps.alive(id).map(func(man): return w.acting(man))


func _try_warned() -> void:
	_start({"p1": ["timur", "lyosha", "kostya"]})
	var those: Array = ["p1", "timur", "lyosha", "kostya"]
	_bring("p1", Vector2(0, -36))
	_run(1.0)
	kit.ok("on edge: %s" % _is("halt"), _is("halt") == "on_edge")
	kit.ok("one of them holds up a hand, no weapon is up: %s" % [_signs("halt")], _signs("halt").count("halt") == 1 and _signs("halt").count("warn") == 0)
	_run(8.0)
	for i in 6:		# closer and closer, never standing still long enough to be heard
		_bring("p1", Vector2(0, -42 - i * 3))
		_run(1.4)
	kit.ok("warned", _n("camp_warns") == 1 and told.any(func(t): return t[0] == "camp_warns" and t[1].shot))
	_bring("p1", Vector2(0, -62))
	_run(1.0)
	kit.ok("after it every weapon is up: %s" % [_signs("halt")], _signs("halt").all(func(a): return a == "warn"))
	camps._of("halt", "p1").spoke = false
	var warned: float = told.filter(func(t): return t[0] == "camp_warns")[0][2]
	for i in 14:
		_bring("p1", Vector2(0, -62 - i * 0.2))
		camps._of("halt", "p1").listens = 0.0
		_run(1.0)
	kit.ok("then they fire (%d)" % _shots_at_us().size(), not _shots_at_us().is_empty())
	kit.ok("never before the warning", _shots_at_us().all(func(t): return t[2] >= warned + 3.9))
	var were := _shots_at_us().size()
	_bring("p1", Vector2(0, -15))
	_run(20.0)
	kit.ok("not at whoever left", _shots_at_us().size() == were)
	_run(40.0)
	kit.ok("and they stand there as before", _signs("halt").all(func(a): return a == "stand"))
	kit.ok("forgotten after a while", _is("halt") == "" and camps._of("halt", "p1").known)
	# the same, only that they keep their distance
	_start({"p1": ["timur", "lyosha", "kostya"]})
	_bring("p1", Vector2(0, -36))
	_run(60.0)
	kit.ok("nobody shoots at those who stay where they are", _shots_at_us().is_empty() and _n("camp_warns") == 0)


## The halt with real soldiers: words, weapons up, a shot before the feet, time to leave, and only then enemies, for good.
func _try_soldiers() -> void:
	var men: Array = kit.lib.json("data/scenes/try_camps").crew.camps.halt.men
	var with := {"p1": ["timur", "lyosha", "kostya"]}
	_start(with, 2, 1, true)
	var turned := func() -> Array: return men.filter(func(id): return crew.world.is_against(id))
	var up := func() -> int: return men.filter(func(id): return w.acting(id) == "aim").size()
	kit.ok("they are the camp", camps.alive("halt").size() == 5 and crew.world.faction("halt_1") == "west")
	_bring("p1", Vector2(0, -36))
	_run(2.0)
	kit.ok("words and weapons (%d)" % up.call(), _is("halt") == "on_edge" and up.call() >= 4)
	_run(60.0)
	kit.ok("whoever stays there has nothing to fear", turned.call().is_empty() and _n("camp_warns") == 0 and _n("camp_shoots") == 0)
	_bring("p1", Vector2(0, -5))
	_run(6.0)
	kit.ok("weapons down once they are gone", up.call() == 0)
	_start(with, 2, 1, true)
	_bring("p1", Vector2(0, -36))
	_run(8.0)
	for i in 6:
		if _n("camp_warns") == 0:
			_bring("p1", Vector2(0, -42 - i * 3))
			_run(1.4)
	_run(2.0)
	kit.ok("a shot before their feet, and nobody an enemy yet", _n("camp_warns") == 1 and turned.call().is_empty())
	var warned: float = told.filter(func(t): return t[0] == "camp_warns")[0][2]
	for i in 12:
		if _n("camp_turns") == 0:
			_bring("p1", Vector2(0, -62 - i * 0.2))
			camps._of("halt", "p1").listens = 0.0
			camps._of("halt", "p1").spoke = false
			_run(1.0)
	kit.ok("then enemies, said once", _n("camp_turns") == 1 and _n("camp_shoots") == 1 and told.filter(func(t): return t[0] == "camp_turns")[0][2] >= warned + 3.9)
	_run(6.0)
	kit.ok("all of them", turned.call().size() == 5 and up.call() == 0)
	kit.ok("and none of a player's own people", with.p1.all(func(id): return crew.world.is_up(id) and not crew.world.is_against(id)))
	_bring("p1", Vector2(0, -10))
	_run(60.0)
	kit.ok("they stay it, for the other player too", camps._judged("halt", "p2", ["p2"], {}).step == 2 and turned.call().size() == 5)
	var keeping = kit.lib.of("rules/keeping")
	var text: String = keeping.to_text(keeping.save(w))
	_start({}, 2, 9, true)
	var no: String = keeping.load_state(w, keeping.from_text(text))
	kit.ok("after a save too: %s" % no, no == "" and turned.call().size() == 5)
	# an infected one matters more than whoever stands there
	_start(with, 1, 1, true)
	_bring("p1", Vector2(0, -36))
	_run(3.0)
	var i: Dictionary = w.infected.add(w, {"id": "one", "kind": "stander", "at": [14, -80], "facing": PI})
	w.infected.wake(w, i)
	kit.ok("an infected one comes first", kit.until(w, 40.0, func(): return i.state == "dead") < INF and turned.call().is_empty())


func _try_left_behind() -> void:
	_start({"p1": ["timur", "lyosha", "kostya", "amory"]})
	for man in ["timur", "lyosha", "kostya"]:
		_put(man, Vector2(1, 14))
		crew.hired.wait(man)
	_put("p1", Vector2(0, -62))
	_put("amory", Vector2(1.5, -61))
	_run(3.0)
	kit.ok("those behind the farm don't exist for them: %s" % _is("halt"), _is("halt") == "open")
	_run(8.0)
	kit.ok("and nobody was warned", _n("camp_warns") == 0)
	_start({"p1": ["timur", "amory", "dacre"]})
	_bring("p1", Vector2(0, -40))
	_run(1.0)
	kit.ok("some of the others: wary", _is("halt") == "wary")


func _try_speaker() -> void:
	# somebody of their own goes ahead alone
	_start({"p1": ["timur"]})
	_put("timur", Vector2(78, 20))
	crew.hired.wait("timur")
	_run(6.0)
	kit.ok("alone he is one of theirs: %s" % _is("lookout"), _is("lookout") == "open")
	# together: half, so on edge; he speaks once they stand still
	_start({"p1": ["timur"]})
	_put("p1", Vector2(74, 21))
	_put("timur", Vector2(75, 19))
	_run(1.0)
	kit.ok("on edge first", _is("lookout") == "on_edge")
	_run(9.0)
	kit.ok("somebody spoke, a step better: %s" % _is("lookout"), _n("camp_heard") == 1 and _is("lookout") == "wary")
	w.things.give(w, w.s.heroes.p1, "white_cloth", 1)
	kit.run(w, 0.2)
	var hand = w.view("p1").at_hand
	kit.ok("the cloth is offered", hand != null and hand.verbs.any(func(v): return v.how == "post raise"))
	w.wish("p1", {"do": "use", "target": "crew", "how": "post raise"})
	_run(1.0)
	kit.ok("with a cloth open: %s" % _is("lookout"), _is("lookout") == "open" and w.view("p1").me.cloth)
	# nobody who speaks Russian: only the cloth
	_start()
	_put("p1", Vector2(70, 21))
	_run(9.0)
	kit.ok("alone among Russians, and nobody to speak: %s" % _is("lookout"), _is("lookout") == "on_edge" and _n("camp_heard") == 0)


func _try_town() -> void:
	_start({"p1": ["amory", "dacre", "timur", "lyosha", "kostya"]})
	_bring("p1", Vector2(-60, 20))
	_run(1.0)
	kit.ok("six armed ones: %s" % _is("new_blocks"), _is("new_blocks") == "wary")
	_start({"p1": ["amory", "dacre", "mayhew", "lund", "kemp", "timur", "lyosha", "kostya", "remizov"]})
	_bring("p1", Vector2(-60, 20))
	_run(1.0)
	kit.ok("ten: shut", _is("new_blocks") == "on_edge")
	kit.ok("one waves them away: %s" % [_signs("new_blocks")], _signs("new_blocks").count("wave_off") == 1)
	for i in 10:
		_bring("p1", Vector2(-62 - i * 2.5, 20))
		camps._of("new_blocks", "p1").listens = 0.0
		_run(2.0)
	kit.ok("townspeople never shoot", _n("camp_shoots") == 0 and _n("camp_warns") >= 1)


func _try_trade() -> void:
	_start({"p1": ["timur", "lyosha"]})
	_bring("p1", Vector2(3, -80.4))
	w.money(w.s.heroes.p1, "usd", 40, "found")
	_run(0.6)
	kit.ok("on edge nobody sells anything", _is("halt") == "on_edge" and w.wish("p1", {"do": "trade", "how": "open", "target": "cook"}) != "")
	_start({"p1": ["amory"]})
	_bring("p1", Vector2(3, -80.4))
	_run(0.6)
	kit.ok("open: %s" % _is("halt"), w.wish("p1", {"do": "trade", "how": "open", "target": "cook"}) == "")


func _try_two_groups() -> void:
	_start({"p1": ["amory"], "p2": ["timur", "lyosha"], "p3": [], "p4": ["kostya"]}, 4)
	_bring("p1", Vector2(-6, -40))
	_bring("p2", Vector2(8, -40))
	_put("p3", Vector2(0, 60))
	_put("p4", Vector2(1, 14))
	_put("kostya", Vector2(2, 14))
	_run(1.0)
	kit.ok("each group by itself: %s, %s" % [_is("halt", "p1"), _is("halt", "p2")], _is("halt", "p1") == "open" and _is("halt", "p2") == "on_edge" and _is("halt", "p3") == "" and _is("halt", "p4") == "")
	kit.ok("and each sees only their own", w.view("p1").me.camps[0].is == "open" and w.view("p2").me.camps[0].is == "on_edge")
	w.lib.of("rules/coming").now(w, w.players.filter(func(p): return p.id != "p2"))
	_run(1.0)
	kit.ok("whoever left the match is forgotten", not camps.m.camps.halt.groups.has("p2"))


func _try_memory() -> void:
	_start({"p1": ["amory"]})
	_bring("p1", Vector2(0, -40))
	_run(1.0)
	camps.struck("halt_1", "p1")
	_run(1.0)
	kit.ok("shot at them", _is("halt") == "on_edge")
	kit.ok("another of theirs hears of it", camps.judge({"army": "west"}, camps.d, [{"side": "west", "armed": true}], 0, 0, camps.m.armies.west.lost.has("p1")).step == 1)
	_start({"p1": ["timur", "amory", "dacre"]})
	crew.do(w, {"camp_helped": "west"}, "")
	_bring("p1", Vector2(0, -40))
	_run(1.0)
	kit.ok("helped before", _is("halt") == "open" and w.view("p1").me.camps[0].why == "helped")
	kit.ok("the course hears of it", crew.when(w, "camp", ["halt", "open"]) and not crew.when(w, "camp", ["halt", "wary"]))


func _try_infected() -> void:
	_start({"p1": []})
	_bring("p1", Vector2(0, -55))
	_run(1.0)
	for i in 3:
		w.infected.add(w, {"id": "i_%d" % i, "kind": "stander", "at": Vector2(-12 + i, -62), "facing": 0.0})
	_run(25.0)
	kit.ok("the infected first", _n("camp_shoots") > 0 and _shots_at_us().is_empty() and w.s.infected.values().any(func(i): return i.state == "dead"))
	w.infected.add(w, {"id": "i_9", "kind": "stander", "at": Vector2(3, -60), "facing": 0.0})
	var was: int = camps.m.armies.west.help
	w.infected.die(w, w.s.infected.i_9, "p1")
	kit.ok("they remember who helped", camps.m.armies.west.help == was + 1)


func _try_saved() -> void:
	_start({"p1": ["timur", "lyosha"], "p2": ["amory"]}, 2)
	_bring("p1", Vector2(0, -40))
	_bring("p2", Vector2(-8, -44))
	_run(3.0)
	camps.struck("tower_1", "p2")
	var keeping = kit.lib.of("rules/keeping")
	var text: String = keeping.to_text(keeping.save(w))
	var was: Dictionary = camps.m.duplicate(true)
	_start({}, 2, 9)
	var no: String = keeping.load_state(w, keeping.from_text(text))
	kit.ok("goes on: %s" % no, no == "" and str(camps.m) == str(was))
	_run(3.0)
	kit.ok("as before", _is("halt", "p1") != "" and camps.m.armies.ru.lost.has("p2"))
	for bad in [7, {}, {"camps": {}, "armies": {}}, {"camps": {"halt": 3}, "armies": {}}]:
		var broken: Dictionary = keeping.from_text(text)
		broken.now.crew.camps = bad
		_start({}, 2, 9)
		kit.ok("damaged %s" % [bad], keeping.load_state(w, broken) != "")
	var older: Dictionary = keeping.from_text(text)
	older.now.crew.erase("camps")
	older.saved.crew.erase("camps") if older.has("saved") and older.saved.has("crew") else null
	_start({}, 2, 9)
	no = keeping.load_state(w, older)
	kit.ok("from before there were camps: %s" % no, no == "")


## Twenty people of four players before all three camps.
func _try_time() -> void:
	var all: Array = crew.men_data().keys()
	_start({"p1": all.slice(0, 5), "p2": all.slice(5, 10), "p3": all.slice(10, 15), "p4": all.slice(15)}, 4)
	for i in 4:
		_bring("p%d" % (i + 1), [Vector2(0, -36), Vector2(-52, 20), Vector2(50, 20), Vector2(5, -40)][i])
	var began := Time.get_ticks_usec()
	for k in 100:
		w.time += 0.05
		camps.tick(0.05)
	var ms := (Time.get_ticks_usec() - began) / 100000.0
	kit.ok("%.3f ms a tick for twenty people before three camps" % ms, ms < 0.8)
