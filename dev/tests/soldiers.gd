extends SceneTree
## Soldiers who live by themselves (rules/soldiers.gd), with our own simple shooting: the four scenes that the user named, counted
## over several plays, and what may never happen.
##   godot --headless --script dev/tests/soldiers.gd [-- tell]

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	for method in get_method_list():
		if method.name.begins_with("_try_"):
			call(method.name)
	kit.done(self)


func _field(men: Array, infected: Array, more := {}) -> Dictionary:
	var s := {"size": [-90, -90, 90, 90], "start": [[0, 80, 0]], "light": {"hour": 1, "dark": 0.6, "night": true},
		"lights": [{"id": "lamp", "kind": "lamp", "at": [0, 0], "high": 4.6, "reach": 16}, {"id": "post_lamp", "kind": "lamp", "at": [-60, 0], "high": 4.6, "reach": 14}],
		"soldiers": {"posts": [{"id": "gate", "side": "west", "at": [-60, 0], "radius": 6}], "men": men}, "infected": infected}
	s.merge(more, true)
	return kit.field(s)


func _open(scene: Dictionary, seed_: int) -> Array:
	var w = kit.world(scene, ["driver"], seed_)
	return [w, kit.lib.of("rules/guests").add(w, seed_)]


func _close(all: Array) -> void:
	kit.lib.of("rules/guests").close(all[1])


func _say(what: String) -> void:
	if "tell" in OS.get_cmdline_user_args():
		print(what)


func _some(n: int, at: Vector2, apart := 1.5) -> Array:
	var out := []
	for k in n:
		var to := at + Vector2.from_angle(k * 2.4) * apart * sqrt(k)
		out.append({"id": "i%d" % k, "kind": "stander", "at": [to.x, to.y]})
	return out


# One townsperson bites another under the lamp. The soldier 40 metres away goes there and kills the right one.
func _try_a_bite() -> void:
	var good := 0
	var saved := 0
	var hurt := 0
	for n in 12:
		var all := _open(_field([{"id": "s1", "side": "west", "at": [-38, 0], "facing": 0.0}], [{"id": "i0", "at": [1.5, 0], "facing": PI}],
			{"town": {"tension": 0, "keep": 0, "places": {}, "homes": [], "queues": [], "away": [[80, 0]], "days": {}, "people": [{"id": "a", "at": [0, 0], "day": []}, {"id": "b", "at": [2, 3], "day": []}]}}), n + 1)
		var w = all[0]
		var s = all[1].soldiers
		w.infected.wake(w, w.s.infected.i0)
		var t: float = kit.until(w, 40.0, func(): return w.s.infected.i0.state == "dead")
		good += int(t < INF)
		kit.run(w, 25.0)
		saved += int(not all[1].town.people.fates.get("b", "") in ["dead", "infected"] and (not all[1].town.people.by_id.has("b") or not all[1].town.people.by_id.b.state in ["down", "held"]))
		hurt += int(not w.s.soldiers.men.s1.up)
		if n == 0:
			_say("bite: dead after %.1f s, %s" % [t, s.log])
			kit.ok("he goes back to where he was", kit.until(w, 60.0, func(): return w.s.soldiers.men.s1.is == "idle" and w.s.soldiers.men.s1.at.distance_to(Vector2(-38, 0)) < 2.0) < INF)
		_close(all)
	_say("bite: killed %d of 12, the other one lives in %d, soldier lost in %d" % [good, saved, hurt])
	kit.ok("a bite is seen and ended (%d of 12)" % good, good >= 11)
	kit.ok("the one who only runs is left alone (%d of 12)" % saved, saved >= 11)
	kit.ok("he rarely falls for it (%d of 12)" % hurt, hurt <= 2)


# A camp turns against the players: they still look after themselves, nobody runs to them any more, and a save has it.
func _try_turning() -> void:
	var men := [{"id": "s1", "side": "east", "at": [-20, 0], "facing": 0.0}, {"id": "s2", "side": "east", "at": [-20, 3], "facing": 0.0}]
	var all := _open(_field(men, [{"id": "i0", "at": [0, 0], "facing": PI}], {"course": [{"id": "turn", "when": {"after": 1}, "do": [{"against": ["s1", "s2", "nobody"]}]}]}), 3)
	var w = all[0]
	var s = all[1].soldiers
	kit.ok("before that people run to them", s.havens().size() == 2)
	kit.run(w, 6.0)
	kit.ok("both turned", w.s.soldiers.men.values().all(func(m): return s.is_against(m) and m.turns < 0.0 and m.side == "east"))
	kit.ok("nobody runs to them now", s.havens().is_empty())
	kit.ok("a save has it", s.unfit({}, w.s) == "")
	var bad: Dictionary = w.s.duplicate(true)
	bad.soldiers.men.s1.look.side = "nobody's"
	kit.ok("but not a side that isn't there", s.unfit({}, bad) != "")
	w.infected.wake(w, w.s.infected.i0)
	kit.ok("they still end an infected", kit.until(w, 40.0, func(): return w.s.infected.i0.state == "dead") < INF)
	_close(all)


# Living people are nobody to aim at, but whoever turned against the players is.
func _try_to_aim_at_whoever_turned() -> void:
	var men := [{"id": "s1", "side": "east", "at": [0, 60], "facing": 0.0}, {"id": "s2", "side": "west", "at": [3, 60], "facing": 0.0}]
	var all := _open(_field(men, [], {"start": [[0, 70, 0]], "light": {"hour": 12, "dark": 0.0}}), 3)
	var w = all[0]
	var h: Dictionary = w.s.heroes.p1
	w.s.heroes.p1.weapon = {"id": "pistol", "rounds": 8}
	w.wish("p1", {"do": "look", "at": Vector2(0, 60)})
	kit.run(w, 3.0)
	kit.ok("both are in sight", h.seen.has("s1") and h.seen.has("s2"))
	kit.ok("nobody aims at them", w.wish("p1", {"do": "attack", "target": "s1"}) != "" and h.want.is_empty())
	kit.run(w, 6.0)
	kit.ok("nor by themselves", h.weapon.rounds == 8)
	all[1].soldiers.turn_against(["s1"])
	kit.ok("he turns", kit.until(w, 30.0, func(): return w.s.soldiers.men.s1.look.side == "against") < INF)
	kit.ok("now a click on him counts", w.wish("p1", {"do": "attack", "target": "s1"}) == "")
	kit.ok("and he falls", kit.until(w, 40.0, func(): return not w.s.soldiers.men.s1.up) < INF)
	kit.run(w, 4.0)
	kit.ok("the other one lives", w.s.soldiers.men.s2.up and w.s.soldiers.men.s2.health == 100.0 and h.want.is_empty())
	_close(all)


# A warning: weapons up at whoever comes, no shot, and down again. An infected one comes first.
func _try_a_warning() -> void:
	var men := [{"id": "s1", "side": "east", "at": [-20, 0], "facing": PI}, {"id": "s2", "side": "east", "task": "defend", "at": [-20, 3], "facing": PI}]
	var all := _open(_field(men, [{"id": "i0", "at": [40, 0], "facing": PI}]), 3)
	var w = all[0]
	var s = all[1].soldiers
	var both: Array = w.s.soldiers.men.values()
	s.raise(["s1", "s2", "nobody"], Vector2(-20, 30))
	kit.run(w, 3.0)
	kit.ok("weapons are up", both.all(func(m): return w.acting(m.id) == "aim" and absf(angle_difference(m.facing, (Vector2(-20, 30) - m.at).angle())) < 0.1))
	s.raise(["s1", "s2"], Vector2(-50, 0))
	kit.run(w, 3.0)
	kit.ok("they follow whoever is meant", both.all(func(m): return absf(angle_difference(m.facing, (Vector2(-50, 0) - m.at).angle())) < 0.1))
	kit.ok("nobody fired", both.all(func(m): return m.shot == 0))
	kit.ok("a save has it", s.unfit({}, w.s) == "")
	w.body.bodies.i0.at = Vector2(-6, 0)
	w.s.infected.i0.at = Vector2(-6, 0)
	w.infected.wake(w, w.s.infected.i0)
	for m in both:
		m.knows.i0 = w.time
	kit.ok("an infected comes first", kit.until(w, 30.0, func(): return w.s.infected.i0.state == "dead") < INF)
	kit.ok("then they go on with the warning", kit.until(w, 30.0, func(): return both.any(func(m): return w.acting(m.id) == "aim")) < INF)
	s.lower(["s1", "s2"])
	kit.run(w, 8.0)
	kit.ok("and down again", both.all(func(m): return m.points == Vector2.INF and w.acting(m.id) != "aim"))
	s.raise(["s1"], Vector2(-50, 0))
	kit.run(w, 1.0)
	s.turn_against(["s1"])
	kit.run(w, 6.0)
	kit.ok("whoever turned no longer only warns", s.is_against(w.s.soldiers.men.s1) and w.s.soldiers.men.s1.points == Vector2.INF and w.acting("s1") != "aim")
	_close(all)


func _two() -> Array:
	return [{"id": "s1", "at": [-14, 0], "facing": 0.0}, {"id": "s2", "at": [-14, 3], "facing": 0.0}]


# Three infected, two soldiers without a task: they go after them.
func _try_a_hunt() -> void:
	var good := 0
	var lost := 0
	for n in 12:
		var all := _open(_field(_two(), _some(3, Vector2(6, 0))), n + 1)
		var w = all[0]
		for i in w.s.infected.values():
			w.infected.wake(w, i)
		kit.until(w, 60.0, func(): return w.s.infected.values().all(func(i): return i.state == "dead"))
		good += int(w.s.infected.values().all(func(i): return i.state == "dead"))
		lost += w.s.soldiers.lost
		if n == 0:
			_say("hunt: %s" % [all[1].soldiers.log])
			kit.ok("they hunt", all[1].soldiers.log.any(func(l): return l[2] == "hunt"))
			kit.ok("and don't run", w.s.soldiers.ran == 0)
		_close(all)
	_say("hunt: all three dead in %d of 12, %d of 24 men lost" % [good, lost])
	kit.ok("three are hunted down (%d of 12)" % good, good >= 11)
	kit.ok("men lost: %d of 24" % lost, lost <= 3)


# Fifteen: they run to the post, whose men stay where they are.
func _try_too_many() -> void:
	var there := 0
	var lost := 0
	var moved := 0.0
	for n in 12:
		var men := _two() + [{"id": "g1", "task": "defend", "at": [-60, -2], "facing": 0.0}, {"id": "g2", "task": "defend", "at": [-60, 2], "facing": 0.0}, {"id": "g3", "task": "defend", "at": [-61, 0], "facing": 0.0}]
		var all := _open(_field(men, _some(15, Vector2(10, 0))), n + 1)
		var w = all[0]
		for i in w.s.infected.values():
			w.infected.wake(w, i)
		var m: Dictionary = w.s.soldiers.men
		var came := [false, false]
		kit.run(w, 60.0, func():
			for k in 2:
				came[k] = came[k] or w.s.soldiers.men["s%d" % (k + 1)].at.distance_to(Vector2(-60, 0)) < 7.0
			for g in ["g1", "g2", "g3"]:
				if m[g].up:
					moved = maxf(moved, m[g].at.distance_to(m[g].home)))
		there += int(came[0]) + int(came[1])
		lost += int(not m.s1.up) + int(not m.s2.up)
		if n == 0:
			_say("many: %s" % [all[1].soldiers.log])
			kit.ok("they run", w.s.soldiers.ran > 0)
		_close(all)
	_say("many: %d of 24 reach the post, %d fall; the post's men moved %.1f m at most" % [there, lost, moved])
	kit.ok("they reach the post (%d of 24)" % there, there >= 20)
	kit.ok("and mostly live (%d of 24 fell)" % lost, lost <= 6)
	kit.ok("whoever defends stays (%.1f m)" % moved, moved < 1.5)


# In the dark nobody is seen from afar.
func _try_the_dark() -> void:
	var all := _open(_field([{"id": "s1", "at": [40, 40], "facing": 0.0}], [{"id": "i0", "at": [70, 40]}]), 1)
	var w = all[0]
	w.s.infected.i0.state = "linger"
	w.s.infected.i0.left = 99.0
	kit.run(w, 1.0)
	kit.ok("30 m away in the dark: not seen", w.s.soldiers.men.s1.knows.is_empty())
	_close(all)


# What was kept at a stove comes back, the soldiers too.
func _try_again() -> void:
	var all := _open(_field(_two(), _some(3, Vector2(6, 0))), 1)
	var w = all[0]
	for i in w.s.infected.values():
		w.infected.wake(w, i)
	kit.run(w, 6.0)
	var keeping = kit.lib.of("rules/keeping")
	var d = JSON.parse_string(JSON.stringify(keeping.save(w))) if keeping.has_method("save") else {}
	var two := _open(_field(_two(), _some(3, Vector2(6, 0))), 1)
	var no: String = keeping.load_state(two[0], keeping.save(w)) if d is Dictionary else "no save"
	kit.ok("a save with soldiers is read (%s)" % no, no == "")
	kit.ok("they stand where they stood", two[0].s.soldiers.men.s1.at.distance_to(w.s.soldiers.men.s1.at) < 0.5)
	kit.run(two[0], 5.0)
	_close(two)
	_close(all)
