extends SceneTree
## Echo before the first wave, in the real world of the rules: refugees with the gate open, shut, and with the infected behind them.

var kit
var w
var town
var crew
var refugees
var defence


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var only := OS.get_cmdline_user_args()
	for method in get_method_list():
		if method.name.begins_with("_try_") and (only.is_empty() or only[0] in method.name):
			call(method.name)
			for part in [defence, refugees, crew, town]:
				part.close()
	kit.done(self)


func _start(players := 1, seed_ := 1) -> void:
	var made: Array = kit.scene_with_all("echo_eve", players, seed_)
	w = made[0]
	w.scene.course = w.scene.course.slice(0, 1)      # the waves have a test of their own
	town = made[1]
	crew = made[2]
	refugees = made[3]
	defence = made[4]


func _report(what: String) -> void:
	var m: Dictionary = w.s.refugees
	print("  %s: %.0f s, came %d, in %d, went round %d, lost %d, cars left %d, infected %d" % [what, w.time, m.who.size(), m.in, m.round, m.lost, town.traffic.gone.left, w.s.infected.size()])


func _try_open() -> void:
	_start()
	var said := []
	kit.run(w, 75.0, func():
		if w.turn % 10 == 0:
			said.append_array(w.news("p1").filter(func(n): return n.kind == "say")))
	var first: int = w.s.refugees.in
	kit.run(w, 80.0, func():
		if w.turn % 10 == 0:
			said.append_array(w.news("p1").filter(func(n): return n.kind == "say")))
	_report("open")
	kit.ok("they come in (%d, later %d)" % [first, w.s.refugees.in], first >= 1 and w.s.refugees.in > first * 3 and w.s.refugees.in >= 18)
	kit.ok("drivers too", w.s.refugees.who.size() >= 21)
	kit.ok("nobody is lost", w.s.refugees.lost == 0)
	kit.ok("they plead in Russian, with English below", said.any(func(n): return n.get("under", "") == "Let us in. Please."))
	kit.run(w, 25.0, func(): said.append_array(w.news("p1").filter(func(n): return n.kind == "say")))
	kit.ok("one hides something", said.any(func(n): return n.get("under", "") in ["It's nothing. A scratch.", "I'm only cold."]))
	kit.run(w, 50.0)
	kit.ok("and gets up inside as one of them", w.s.infected.size() >= 1 and w.s.infected.values()[0].at.distance_to(Vector2(-8, 9)) < 14.0)
	_report("open, later")


func _try_shut() -> void:
	_start()
	w.wish("p1", {"do": "go", "at": Vector2(-31, -3)})
	kit.run(w, 16.0)
	kit.ok("the gate can be shut", w.view("p1").at_hand != null)
	w.doors.swing(w, "gate_town", false, "p1")
	kit.run(w, 60.0)
	kit.ok("they stand before it", w.s.refugees.who.values().any(func(x): return x.is == "waits") and w.s.refugees.in == 0)
	kit.run(w, 180.0)
	_report("shut")
	kit.ok("and go round in the end", w.s.refugees.round >= 18 and w.s.refugees.in == 0)


func _try_hunted() -> void:
	_start(1, 2)
	kit.run(w, 60.0)
	for i in 8:
		w.infected.add(w, {"id": "x%d" % i, "kind": "stander", "at": [-84, -8 + i], "facing": 0.0})
		w.infected.wake(w, w.s.infected["x%d" % i])
		w.s.infected["x%d" % i].place = Vector2(-20, 0)
	kit.run(w, 120.0)
	_report("hunted")
	kit.ok("most get in all the same", w.s.refugees.in >= 10)
	kit.ok("not everybody (%d)" % w.s.refugees.lost, w.s.refugees.lost >= 1)


func _try_dark() -> void:
	_start()
	w.scene.light = {"night": true}
	var wire := Vector2(-31, 6)
	kit.ok("the wire lies in the light", w.light.is_lit(w, wire))
	kit.ok("the street too", w.light.is_lit(w, Vector2(-106, 0)))
	w.light.switch(w, "town", false)
	kit.ok("the town goes dark, and Echo doesn't", not w.light.is_lit(w, Vector2(-106, 0)) and w.light.is_lit(w, wire))
	var h: Dictionary = w.s.heroes.p1
	w.wish("p1", {"do": "go", "at": w.scene.defence.crank.at, "run": true})
	kit.run(w, 12.0)
	var cranks := func():
		var hand = defence.at_hand(w, h)
		return hand != null and hand.verbs.any(func(v): return v.how == "crank")
	kit.ok("nobody cranks while the lamps burn", not cranks.call())
	w.light.switch(w, "echo", false)
	kit.ok("without the generator the wire is dark", not w.light.is_lit(w, wire))
	kit.ok("then there is the crank", cranks.call())
	w.wish("p1", {"do": "use", "target": defence.at_hand(w, h).target, "how": "crank"})
	kit.run(w, 11.0)
	kit.ok("ten seconds at it give light", w.light.is_lit(w, wire))
	kit.run(w, 31.0)
	kit.ok("for half a minute", not w.light.is_lit(w, wire))


func _try_arms() -> void:
	_start()
	kit.run(w, 2.0)
	var h: Dictionary = w.s.heroes.p1
	var signs := func(): return w.view("p1").me.get("signs", []).map(func(s): return s[1])
	kit.ok("one begins without a pistol, and a sign says where they are", w.things.has(h, "pistol") == 0 and "Pistols and torches" in signs.call())
	w.wish("p1", {"do": "use", "target": "arms_table"})
	kit.run(w, 8.0)
	kit.ok("the table has one of each", w.things.has(h, "pistol") == 1 and w.things.has(h, "torch") == 1 and w.things.has(h, "pistol_rounds") >= 1)
	kit.ok("and then the sign goes", not "Pistols and torches" in signs.call())
	defence.do(w, {"gives": [["pistol", 1]], "lacking": true}, "")
	kit.ok("whoever has one isn't handed another", w.things.has(h, "pistol") == 1)
