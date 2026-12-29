extends SceneTree
## Hundreds of infected in the streets (rules/crowd.gd): they cost little, wake as the same ones, go back, and nobody sees any of it.
##   godot --headless --script dev/tests/crowd.gd [-- tell]

var kit
var keeping


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	keeping = kit.lib.of("rules/keeping")
	for method in get_method_list():
		if method.name.begins_with("_try_"):
			call(method.name)
	kit.done(self)


func _city(count: int, start: Array, more := {}, lost := 0.5) -> Dictionary:
	var streets := []
	for k in 6:
		streets.append({"id": "row_%d" % k, "along": [[-200, -150 + k * 60], [0, -150 + k * 60], [200, -140 + k * 60]], "wide": 7, "count": count / 6, "lost": lost})
	var s := {"size": [-220, -220, 220, 220], "start": [start], "light": {"hour": 1, "dark": 0.6, "night": true}, "lights": [{"id": "lamp", "kind": "lamp", "at": [0, -30], "high": 4.6, "reach": 16}], "crowd": streets}
	s.merge(more, true)
	return kit.field(s)


func _open(scene: Dictionary, seed_ := 1) -> Array:
	var w = kit.world(scene, ["driver"], seed_)
	return [w, kit.lib.of("rules/guests").add(w, seed_)]


func _close(all: Array) -> void:
	kit.lib.of("rules/guests").close(all[1])


func _names(w) -> Array:
	var out: Array = w.s.crowd.on.keys() + w.s.infected.keys()
	out.sort()
	return out


func _say(what: String) -> void:
	if "tell" in OS.get_cmdline_user_args():
		print(what)


# A player walks through the middle of it. All the while the same six hundred are there, each once, and nobody jumps.
func _try_a_walk_through() -> void:
	var all := _open(_city(600, [0, -60, PI / 2]))
	var w = all[0]
	w.s.level = "easy"
	var names := _names(w)
	kit.ok("as many as the scene says", names.size() == 600)
	w.wish("p1", {"do": "go", "at": [0, 60]})
	var was := {}
	var jumps := []
	var lost := []
	var most := [0]
	kit.run(w, 90.0, func():
		w.s.heroes.p1.health = 100.0
		var now := {}
		for id in w.s.heroes.p1.seen:
			var i = w.s.infected.get(id, w.s.crowd.on.get(id))
			if i == null:
				lost.append(id)
				continue
			now[id] = i.at
			if was.has(id) and was[id].distance_to(i.at) > 0.45:
				jumps.append([id, was[id].distance_to(i.at)])
		was = now
		most[0] = maxi(most[0], w.s.infected.size()))
	var after := _names(w)
	kit.ok("each of them still there, once", after == names)
	kit.ok("nobody in sight jumps (%d: %s)" % [jumps.size(), jumps.slice(0, 4)], jumps.is_empty())
	kit.ok("nobody in sight vanishes", lost.is_empty())
	kit.ok("only those near have a body (at most %d of 600)" % most[0], most[0] > 5 and most[0] < 160)
	_close(all)


func _try_going_back() -> void:
	var all := _open(_city(300, [0, 0, 0]))
	var w = all[0]
	kit.run(w, 6.0)
	var had: Array = w.s.infected.keys()
	kit.ok("some have a body where the player stands (%d)" % had.size(), had.size() > 2)
	var one: String = had[0]
	w.s.infected[one].health = 41.0
	w.s.heroes.p1.at = Vector2(0, 210)
	w.body.take("p1")
	w.body.put("p1", "hero", Vector2(0, 210), 0.0, {"role": "driver"})
	kit.run(w, 150.0)
	kit.ok("once nobody is near they go back (%d of %d still have one)" % [had.filter(func(id): return w.s.infected.has(id)).size(), had.size()], had.filter(func(id): return w.s.infected.has(id)).size() <= had.size() / 4)
	kit.ok("with the wounds they had", w.s.crowd.on.has(one) and w.s.crowd.on[one].health == 41.0 or w.s.infected.has(one) and w.s.infected[one].health == 41.0)
	_close(all)


func _try_a_shot() -> void:
	var all := _open(_city(600, [0, 0, 0]))
	var w = all[0]
	w.s.level = "hard"
	kit.run(w, 1.0)
	var before: int = w.s.infected.size()
	w.noise.make(w, "shot", Vector2(0, 0), 60.0, "p1")
	kit.run(w, 4.0)
	var come: int = w.s.infected.values().filter(func(i): return w.infected.is_awake(i)).size()
	kit.ok("a shot brings those who hear it (%d with a body before, %d awake after)" % [before, come], come > 8)
	kit.ok("but no more than may be awake", come <= int(w.lv("awake")) + 2)
	_close(all)


func _try_a_herd() -> void:
	var all := _open(_city(120, [0, 210, 0], {}, 1.0))
	var w = all[0]
	var herds := {}
	for c in w.s.crowd.on.values():
		herds[c.herd] = herds.get(c.herd, 0) + 1
	kit.ok("the oldest go in herds (%s)" % [herds.values()], herds.size() < 20 and not herds.has(""))
	var id: String = w.s.crowd.on.keys()[0]
	var herd: String = w.s.crowd.on[id].herd
	all[1].crowd.wake(id)
	w.infected.hurt(w, w.s.infected[id], 5.0, w.s.infected[id].at + Vector2(5, 0), "", 0.0, 0.0)
	if not w.infected.is_awake(w.s.infected[id]):
		w.infected.send(w, id, Vector2.ZERO)
	kit.run(w, 3.0)
	var up: int = w.s.crowd.back.keys().filter(func(o): return w.s.crowd.back[o].herd == herd and w.s.infected.has(o) and w.infected.is_awake(w.s.infected[o])).size()
	kit.ok("one of them wakes and so do all (%d of %d)" % [up, herds[herd]], up == herds[herd])
	_close(all)


# A place falls asleep around somebody who still hunts: back into the crowd, not lost for it.
func _try_settling() -> void:
	var all := _open(_city(20, [0, -30, 0]))
	var w = all[0]
	var c = all[1].crowd
	var id: String = w.s.crowd.on.keys()[0]
	c.wake(id)
	w.infected.wake(w, w.s.infected[id])
	w.s.infected[id].health = 12.0
	kit.ok("whoever hunts can be settled", c.settle(id) and w.s.crowd.on.has(id) and not w.s.infected.has(id) and not w.s.crowd.back.has(id) and w.s.crowd.on[id].health == 12.0)
	c.wake(id)
	w.s.infected[id].state = "dead"
	kit.ok("the dead can't", not c.settle(id) and w.s.infected.has(id))
	kit.ok("and nobody else", not c.settle("p1"))
	kit.ok("the state still fits", c.unfit({}, w.s) == "")
	_close(all)


func _try_saving() -> void:
	for seed_ in 3:
		var all := _open(_city(240, [0, -30, 0]), seed_ + 1)
		var w = all[0]
		kit.run(w, 7.0 + seed_ * 0.35)
		w.noise.make(w, "shot", Vector2(0, 0), 50.0, "p1")
		kit.run(w, 0.15)
		var text: String = keeping.to_text(keeping.save(w))
		var other := _open(_city(240, [0, -30, 0]), 77)
		var no: String = keeping.load_state(other[0], keeping.from_text(text))
		kit.ok("a save in the middle is taken: %s" % no, no == "")
		kit.run(w, 20.0)
		kit.run(other[0], 20.0)
		var same: bool = var_to_str(w.s.crowd) == var_to_str(other[0].s.crowd) and var_to_str(w.s.infected) == var_to_str(other[0].s.infected)
		kit.ok("and goes on the same", same)
		_close(all)
		_close(other)


func _try_what_it_costs() -> void:
	var all := _open(_city(3000, [0, 0, 0]))
	var w = all[0]
	kit.run(w, 5.0)
	var times := []
	for k in 200:
		w.turn += 1
		w.body.tick(0.05)
		var a := Time.get_ticks_usec()
		all[1].crowd.tick(w, 0.05)
		times.append(Time.get_ticks_usec() - a)
	var sum := 0
	for t in times:
		sum += t
	times.sort()
	print("   3,000 in the crowd: %.2f ms a step on average, %.2f at worst" % [sum / 200000.0, times[-1] / 1000.0])
	kit.ok("three thousand cost less than 2 ms a step", sum / 200000.0 < 1.0)
	_close(all)


# ---- Those who roam (rules/roam.gd) -------------------------------------------------------------------

func _land(groups: Array, start: Array, more := {}, supply := 0) -> Dictionary:
	var points := {}
	var ways := []
	for x in 5:
		for z in 5:
			points["n%d%d" % [x, z]] = [-600 + x * 300, -600 + z * 300]
			if x > 0:
				ways.append({"from": "n%d%d" % [x - 1, z], "to": "n%d%d" % [x, z], "speed": 9, "by": [[-750 + x * 300, -600 + z * 300 + 20]]})
			if z > 0:
				ways.append({"from": "n%d%d" % [x, z - 1], "to": "n%d%d" % [x, z], "speed": 9})
	var s := {"size": [-700, -700, 700, 700], "start": [start], "light": {"hour": 1, "dark": 0.6, "night": true}, "lights": [], "crowd": [], "roads": {"points": points, "ways": ways},
		"roam": {"groups": groups, "supply": supply, "keep_from": [[0, 0, 60]]}}
	s.merge(more, true)
	return kit.field(s)


func _middle(w, id: String) -> Vector2:
	var all: Array = w.s.crowd.on.values().filter(func(i): return i.herd == id)
	return all.reduce(func(o, i): return o + i.at, Vector2.ZERO) / all.size()


func _groups(n: int, count := [9, 9]) -> Array:
	return range(n).map(func(k): return {"id": "g%d" % k, "count": count, "lost": 0.9, "in": [-700, -700, 700, 700]})


func _try_roaming() -> void:
	var all := _open(_land(_groups(6), [0, 0, 0]))
	var w = all[0]
	var roam = all[1].crowd.roam
	var from := {}
	for id in w.s.crowd.roams:
		from[id] = _middle(w, id)
	kit.ok("none begins beside a player", from.values().all(func(at): return at.length() > 80.0))
	var wide := [0.0]
	var near := [INF]
	var off := [0.0]
	kit.run(w, 600.0, func():
		if w.turn % 100 == 0:
			for i in w.s.crowd.on.values():
				wide[0] = maxf(wide[0], i.at.distance_to(roam.place({"herd": i.herd, "along": 0.0, "off": 0.0})))
				near[0] = minf(near[0], i.at.length())
				off[0] = maxf(off[0], i.at.distance_to(roam.place(i))))
	kit.ok("all are still there, without a body", w.s.crowd.on.size() == 54 and w.s.infected.is_empty())
	var gone: Array = from.keys().map(func(id): return snappedf(_middle(w, id).distance_to(from[id]), 1.0))
	kit.ok("they get about (%s)" % [gone], gone.filter(func(m): return m > 100.0).size() >= 4)
	kit.ok("and stay together (%.1f m, %.1f from their places)" % [wide[0], off[0]], wide[0] < 16.0 and off[0] < 13.0)    # at a turn everybody changes sides
	kit.ok("never where they have to keep away (%.0f m)" % near[0], near[0] > 40.0)
	kit.ok("a save fits", all[1].crowd.unfit({}, w.s) == "")
	_close(all)


func _try_being_called() -> void:
	var called := 0
	for n in 6:
		var all := _open(_land(_groups(12), [300, 0, 0]), n + 1)
		var w = all[0]
		kit.run(w, 40.0 + n * 7)
		var was := {}
		for id in w.s.crowd.roams:
			was[id] = _middle(w, id)
		w.noise.make(w, "shot", Vector2(300, 0), 60.0, "p1")
		w.noise.make(w, "shot", Vector2(300, 0), 60.0, "p1")
		var come: Array = w.s.crowd.roams.keys().filter(func(id): return w.s.crowd.roams[id].called)
		var far: Array = was.keys().map(func(id): return was[id].distance_to(Vector2(300, 0)))
		kit.ok("one group at most, and only from near enough (%s: %s)" % [come, far.map(func(x): return roundi(x))], come.size() == (1 if far.min() < 298.0 else 0) or far.min() > 285.0 and far.min() < 315.0)
		for id in come:
			called += 1
			kit.ok("they set out from where they are", _middle(w, id).distance_to(was[id]) < 0.5 and w.s.crowd.roams[id].points[0].distance_to(was[id]) < 8.0)
			kit.ok("not exactly there, but near", w.s.crowd.roams[id].points[-1].distance_to(Vector2(300, 0)) < 320.0)
		_close(all)
	kit.ok("somebody came (%d of 6)" % called, called > 0)


func _try_meeting_them() -> void:
	var all := _open(_land(_groups(1, [12, 12]), [300, 0, 0]))
	var w = all[0]
	var id: String = w.s.crowd.roams.keys()[0]
	var heard := [0]
	var at := _middle(w, id)
	w.body.take("p1")
	w.s.heroes.p1.at = at + Vector2(70, 0)
	w.body.put("p1", "hero", at + Vector2(70, 0), 0.0, {"role": "driver"})
	kit.run(w, 32.0, func(): heard[0] += w.news.get("p1", []).size() if w.get("news") is Dictionary else 0)
	w.s.heroes.p1.at = _middle(w, id) + Vector2(14, 0)
	w.body.take("p1")
	w.body.put("p1", "hero", w.s.heroes.p1.at, 0.0, {"role": "driver"})
	kit.run(w, 8.0, func(): w.s.heroes.p1.health = 100.0)
	kit.ok("near a player they have bodies (%d of 12)" % w.s.infected.size(), w.s.infected.size() == 12)
	kit.ok("a save fits then too: %s" % all[1].crowd.unfit({}, w.s), all[1].crowd.unfit({}, w.s) == "")
	w.body.take("p1")
	w.s.heroes.p1.at = Vector2(-650, 650)
	w.body.put("p1", "hero", Vector2(-650, 650), 0.0, {"role": "driver"})
	kit.run(w, 200.0)
	kit.ok("and go on once nobody is near (%d without)" % w.s.crowd.on.size(), w.s.crowd.on.size() >= 10 and w.s.crowd.on.size() + w.s.infected.size() == 12)
	_close(all)


func _try_filling_up() -> void:
	var street := {"id": "row", "along": [[-600, -600], [600, -600]], "wide": 7, "count": 40, "lost": 0.5}
	var all := _open(_land(_groups(8, [10, 10]), [600, 600, 0], {"crowd": [street]}, 30))
	var w = all[0]
	for id in w.s.crowd.on.keys():
		if w.s.crowd.on[id].line == 0:
			w.s.crowd.on.erase(id)
	all[1].crowd._net_of = null
	kit.run(w, 1500.0)
	var now: int = w.s.crowd.on.values().filter(func(i): return i.line == 0).size()
	kit.ok("an emptied street fills up again, to a half at most (%d of 40)" % now, now > 0 and now <= 20)
	kit.ok("and what is left to come is counted (%d)" % w.s.crowd.supply, w.s.crowd.supply < 30 and w.s.crowd.supply >= 0)
	_close(all)


func _try_roaming_saved() -> void:
	var scene := _land(_groups(4), [300, 0, 0])
	var all := _open(scene, 3)
	var w = all[0]
	kit.run(w, 70.0)
	var text: String = keeping.to_text(keeping.save(w))
	kit.run(w, 60.0)
	var then := str(w.s.crowd.on.values().map(func(i): return i.at.snapped(Vector2(0.01, 0.01))))
	var other := _open(_land(_groups(4), [300, 0, 0]), 9)
	var no: String = keeping.load_state(other[0], keeping.from_text(text))
	kit.ok("goes on: %s" % no, no == "")
	kit.run(other[0], 60.0)
	kit.ok("the same way", str(other[0].s.crowd.on.values().map(func(i): return i.at.snapped(Vector2(0.01, 0.01)))) == then)
	for bad in [["roams", 3], ["roams", {"g0": {}}], ["supply", -4], ["roams", {"nobody": w.s.crowd.roams.g0}]]:
		var broken: Dictionary = keeping.from_text(text)
		broken.now.crowd[bad[0]] = bad[1]
		kit.ok("damaged %s" % [bad[0]], keeping.load_state(other[0], broken) != "")
	_close(all)
	_close(other)


# Back at the stove the groups are where they were then, and go on from there.
func _try_roaming_after_a_return() -> void:
	var all := _open(_land(_groups(4), [300, 0, 0]), 3)
	var w = all[0]
	kit.run(w, 60.0)
	w.s.crowd = w.saved.crowd.duplicate(true)
	kit.run(w, 30.0)
	var right: bool = w.s.crowd.roams.values().all(func(g): return g.points.size() > 1 and g.s < 40.0)
	kit.ok("they set out anew", right and w.s.crowd.on.values().all(func(i): return i.at.distance_to(all[1].crowd.roam.place(i)) < 10.0))
	_close(all)
