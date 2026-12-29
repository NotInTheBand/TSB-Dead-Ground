extends SceneTree
## The way from Echo to the far side of Ostrel: somebody gets up on Easy, a box of rounds lies at the police barrier, a weak car says so.
##   godot --headless --path . --script dev/tests/way_south.gd

const BEHIND := Vector2(348, 1434)          # behind the post office, just before the place where they get up

const LIE := ["fright_1", "fright_2", "fright_3"]

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _at(level: String, at: Vector2, seed_ := 3) -> Object:
	var w = kit.scene_with_all("map_2", 1, seed_)[0]
	w.wish("p1", {"do": "level", "to": level})
	w.s.infected.keys().filter(func(id): return not id.begins_with("fright")).map(func(id): w.body.take(id); w.s.infected.erase(id))
	var h: Dictionary = w.s.heroes.p1
	w.body.take("p1")
	w.body.put("p1", "hero", at, 0.0, {"role": h.role})
	h.at = at
	h.from = at
	for k in 200:		# the houses around it wake
		if not w.places._jobs.is_empty():
			OS.delay_msec(10)
		w.body.tick(0.05)
		w.tick(0.05)
	return w


func _go() -> void:
	_fright()
	_box()
	_car()
	kit.done(self)


func _fright() -> void:
	var least := []
	for n in 6:
		var level: String = "easy" if n < 5 else "normal"
		var w = _at(level, BEHIND, 3 + n)
		var h: Dictionary = w.s.heroes.p1
		kit.run(w, 1.0)
		kit.ok("%s: they lie there first, three of them for one player" % level, LIE.all(func(i): return w.s.infected[i].state == "lying") and not w.s.infected.has("fright_4"))
		for i in LIE:
			kit.ok("%s: %s doesn't lie in a wall" % [level, i], w.body.nearest(w.s.infected[i].at, w.s.infected[i].at).distance_to(w.s.infected[i].at) < 0.5)
		w.wish("p1", {"do": "go", "at": [338, 1474], "run": false})
		var low := [100.0]
		kit.run(w, 45.0, func(): low[0] = minf(low[0], h.health))
		var up: int = LIE.filter(func(i): return w.s.infected[i].state != "lying").size()
		kit.ok("%s: %s" % [level, "they get up, and come" if level == "easy" else "they stay down"], up == (3 if level == "easy" else 0))
		if level == "easy":
			least.append(roundi(low[0]))
	kit.ok("on Easy it costs health more often than not, and never a life (least health %s)" % [least], least.filter(func(v): return v < 100).size() >= 3 and least.min() > 10)


func _box() -> void:
	var w = _at("easy", Vector2(346, 1580))
	var h: Dictionary = w.s.heroes.p1
	kit.run(w, 1.0)
	var had: int = w.things.has(h, "pistol_rounds") + h.weapon.rounds + w.count.shots
	w.wish("p1", {"do": "use", "target": "police_box", "how": ""})
	w.news("p1")
	kit.run(w, 15.0)
	var now: int = w.things.has(h, "pistol_rounds") + h.weapon.rounds + w.count.shots
	kit.ok("24 rounds more out of the box at the barrier (%d, %d)" % [had, now], now == had + 24)
	kit.ok("the way through the barrier is open", w.body.nearest(Vector2(347.7, 1588), Vector2(347.7, 1588)).distance_to(Vector2(347.7, 1588)) < 0.5)
	kit.ok("and the goal is done", w.s.goals.any(func(g): return g.id == "way_barrier" and g.done) or w.s.course.has("way_at_barrier"))


func _car() -> void:
	var w = _at("easy", Vector2(304, 1263.4))
	var town = w.guests.filter(func(g): return "traffic" in g and g.traffic != null)[0]
	var c = town.traffic.cars.patrol
	c.health = 18.0
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	var said := []
	kit.run(w, 12.0, func(): said.append_array(w.news("p1").filter(func(e): return e.kind == "no").map(func(e): return e.text)))
	kit.ok("whoever gets into a weak car hears it %s" % [said], said.any(func(t): return t.begins_with("This car won't last long")))
	for level in ["easy", "normal", "hard"]:
		w.wish("p1", {"do": "level", "to": level})
		kit.run(w, 0.1)
		c.health = 100.0
		town.traffic._struck.clear()
		town.traffic._strike(c, "nobody", 10.0, c.at + c.nose * 3.0, true)
		var lost: float = 100.0 - c.health
		kit.ok("%s: an infected that is run into costs the car %.1f" % [level, lost], is_equal_approx(lost, 3.5 if level == "easy" else 7.0))
