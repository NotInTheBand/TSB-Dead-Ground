extends SceneTree
## The front line in the real world of the rules: round everything, with a white cloth, with Russians along, over the ice.

var kit
var w
var town
var crew
var told := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var only := OS.get_cmdline_user_args()
	for method in get_method_list():
		if method.name.begins_with("_try_") and (only.is_empty() or only[0] in method.name):
			call(method.name)
			crew.close()
			town.close()
	kit.done(self)


func _start(players := 1, men := [], seed_ := 1) -> void:
	var kept := {"rubles": 0, "men": {}}
	for man in men:
		kept.men[man] = {"player": "p1", "health": 100}
	var made: Array = kit.scene_with_all("front", players, seed_, kept)
	w = made[0]
	town = made[1]
	crew = made[2]
	told = []
	crew.listener = func(what, more): told.append([what, more])


func _go(to: Vector2, near := 1.5, creep := false) -> bool:
	for h in w.s.heroes.values():
		w.wish(h.id, {"do": "stance", "how": "creep" if creep else "walk"})
	var h: Dictionary = w.s.heroes.p1
	return kit.until(w, 400.0, func():
		if w.turn % 20 == 0:
			var i := 0
			for one in w.s.heroes.values():
				w.wish(one.id, {"do": "go", "at": to + Vector2(1.5 * i, 0)})
				i += 1
		return h.state != "up" or h.at.distance_to(to) < near or not w.over.is_empty()) < INF and h.state == "up"


func _n(what: String, who := "") -> int:
	return told.filter(func(t): return t[0] == what and (who == "" or t[1].get("post", "") == who)).size()


func _at_us() -> int:
	return told.filter(func(t): return t[0] == "post_shoots" and t[1].at in crew.world.party()).size()


func _do(what: String) -> bool:
	var hand = w.view("p1").at_hand
	if hand != null:
		for v in hand.verbs:
			if v.how.begins_with("post " + what):
				return w.wish("p1", {"do": "use", "target": "crew", "how": v.how}) == ""
	return false


func _report(what: String) -> void:
	print("  %s: %.0f s, health %.0f, shot at %d times, infected left %d, posts fell %d, peace %s, people %s" % [what, w.time, w.s.heroes.p1.health, _at_us(),
		w.s.infected.values().filter(func(i): return i.state != "dead").size(), _n("post_fell"), _n("peace") > 0, town.people.keep()])


func _try_round_everything() -> void:
	_start()
	var way := [Vector2(-60, 60), Vector2(-82, 210), Vector2(-82, 385), Vector2(-60, 508), Vector2(-60, 574), Vector2(0, 606)]
	var fine := true
	for i in way.size():
		fine = fine and _go(way[i], 2.0, i in [1, 2])
	_report("round everything")
	kit.ok("gets through", fine and not w.over.is_empty())
	kit.ok("nobody shoots at them", _at_us() == 0)
	kit.ok("the ice holds one", _n("ice_cracks") == 0)


func _cloth(players: int, seed_: int) -> void:
	_start(players, [], seed_)
	w.s.infected.erase("stander_1")        # stands beside the road at 220 m and catches one in four who walk past alone, without looking. This is about the posts
	kit.ok("to the crossroads", _go(Vector2(1.5, 113)))
	kit.run(w, 4.0)
	kit.ok("they let us in", _n("may_pass", "mixed") == 1)
	_go(Vector2(3, 121))
	kit.run(w, 25.0)
	kit.ok("a white cloth", crew.world.party().any(func(p): return crew.world.carries(p, "white_cloth")))
	kit.ok("to the farmhouse", _go(Vector2(3, 265)))
	for h in w.s.heroes.values():
		w.wish(h.id, {"do": "hold"})
	kit.run(w, 1.0)
	kit.ok("says something", _do("answer"))
	kit.run(w, 8.0)
	kit.ok("the door opens", _n("may_pass", "lone") == 1)
	_go(Vector2(1, 298))
	kit.run(w, 1.0)
	kit.ok("a triage kit", crew.world.party().any(func(p): return crew.world.carries(p, "triage_kit")))
	_go(Vector2(10, 330))
	kit.ok("to the river", _go(Vector2(20, 480)))
	kit.ok("up with the cloth", _do("raise"))
	kit.ok("onto the bridge", _go(Vector2(1.5, 516)) and _go(Vector2(-2.2, 536)))
	kit.run(w, 22.0)
	kit.ok("they stop", _n("peace") == 1)
	_do("lower")
	kit.run(w, 100.0)
	_report("white cloth, %d players" % players)
	kit.ok("nobody shot at us", _at_us() == 0)
	if players < 4:
		kit.ok("both banks together hold", _n("post_fell") == 0)
	kit.ok("the four from the van are safe", ["polina", "anatoly", "vera", "ivan"].all(func(x): return town.people.keep().get(x, "") in ["well", "away"]))
	kit.ok("and on", _go(Vector2(0, 622), 6.0) and not w.over.is_empty())


func _try_white_cloth() -> void:
	_cloth(1, 1)


func _try_four_with_cloth() -> void:
	_cloth(4, 3)


func _try_russians() -> void:
	_start(1, ["kostya", "timur"])
	kit.run(w, 1.0)
	kit.ok("they came along from the last scene", w.view("p1").me.men.size() == 2)
	_go(Vector2(1.5, 113))
	kit.run(w, 4.0)
	kit.ok("nobody minds them here", _n("may_pass", "mixed") == 1)
	_go(Vector2(3, 285))
	w.wish("p1", {"do": "hold"})
	kit.run(w, 6.0)
	kit.ok("one shot into the air", _n("warning_shot") == 1)
	var first := told.filter(func(t): return t[0] == "post_shoots" and t[1].at in crew.world.party())
	kit.ok("then at them, first at a Russian", not first.is_empty() and first[0][1].at in ["kostya", "timur"])
	_report("walks on with Russians")


func _try_only_watches() -> void:
	_start()
	w.s.heroes.p1.at = Vector2(-30, 480)
	w.body.take("p1")
	w.body.put("p1", "hero", Vector2(-30, 480), 0.0, {})
	kit.run(w, 220.0)
	_report("only watches")
	kit.ok("the same wave comes", w.s.crew.sent == 18)
	kit.ok("the four stay behind their van", ["polina", "anatoly", "vera", "ivan"].filter(func(x): return town.people.by_id.has(x) and town.people.by_id[x].at.distance_to(Vector2(0, 541)) < 4.0).size() >= 3)
