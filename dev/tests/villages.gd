extends SceneTree
## Houses of the large land that tell something, and people in the villages (dev/make_tales.py, rules/dwellers.gd).
##   godot --headless --path . --script dev/tests/villages.gd

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_all.call_deferred()


func _all() -> void:
	var made: Array = kit.scene_with_all("map_2", 1, 1)
	var w = made[0]
	var town = made[1]
	var tales: Dictionary = w.lib.json("data/tales")
	var plots := {}
	for c in ["country", "ostrel", "studyonsk"]:
		for p in w.lib.json_kept("data/land/" + c).plots:
			plots[p.id] = p
	var go := func(at: Vector2, seconds: float):
		for k in 60:
			var a: Vector2 = at + Vector2.from_angle(k * 0.9) * k * 0.15
			if w.body.is_free(a):
				at = a
				break
		w.body.take("p1")
		w.body.put("p1", "hero", at, 0.0, {"role": "medic"})
		w.s.heroes.p1.at = at
		w.s.heroes.p1.from = at
		w.s.heroes.p1.health = 100.0
		kit.run(w, seconds, func():
			w.s.heroes.p1.health = 100.0)
	var bad := []
	var least := []
	var part := OS.get_cmdline_user_args()          # "-- houses" or "-- people" for one half
	for id in tales.houses if not part.has("people") else {}:
		var t: Dictionary = tales.houses[id]
		if t.tale == "ledvino" and id != "vled_1":
			continue
		var p: Dictionary = plots[id]
		go.call(Vector2(p.at[0], p.at[1]) + Vector2(0, 12), 5.0)
		kit.until(w, 15.0, func(): return w.s.spots.has(id + "_tale_0") or t.looks.is_empty())
		kit.run(w, 2.0)
		var h = town.dwellers.homes.get(id, town.dwellers.homes.get(id + "_flat_1"))
		var lives: int = 0 if h == null else h.who.size()
		if t.has("lamp") and not w.scene.lights.any(func(l): return l.id == id + "_lamp"):
			bad.append([t.tale, "no lamp"])
		if t.get("nailed", false) and not w.s.doors[id + "_front"].locked:
			bad.append([t.tale, "the door isn't shut"])
		if lives != int(t.who):
			bad.append([t.tale, id, "lives", lives, "instead of", t.who, town.people.all.size()])
		for i in t.looks.size():
			var s = w.s.spots.get("%s_tale_%d" % [id, i])
			if s == null:
				bad.append([t.tale, "nothing to look at"])
				continue
			if not w.words.get("looked_at", {}).has(s.reads):
				bad.append([t.tale, "no text"])
			var reach: float = w.body.nearest(s.at + Vector2(0.01, 0), s.at).distance_to(s.at)
			var near := INF
			for k in 24:
				var a: Vector2 = s.at + Vector2.from_angle(k * TAU / 24) * (0.3 + 0.1 * (k % 6))
				if w.body.is_free(a) and w.body.sees(a, s.at):
					near = minf(near, a.distance_to(s.at))
			if near > 1.2:
				bad.append([t.tale, id, "can't be reached", s.at, near, reach])
			for o in w.s.spots:
				if o != s.id and w.s.spots[o].at.distance_to(s.at) < 0.3:
					bad.append([t.tale, "two at one place", o])
	if part.has("houses"):
		kit.ok("every house that tells something is as it should be: %s" % [bad], bad.is_empty())
		kit.done(self)
		return
	kit.ok("every house that tells something is as it should be: %s" % [bad], bad.is_empty())
	for o in tales.outside:
		go.call(Vector2(o.at[0], o.at[1]) + (Vector2(4, 3) if o.count > 1 else Vector2(2, -3)), 6.0)
		var h = town.dwellers.homes.get(o.id)
		kit.ok("%s: %s of %d stand there and have spoken" % [o.id, "nobody" if h == null else h.who.size(), o.count], h != null and h.who.size() == int(o.count) and h.said > 0.0)
	for o in tales.signs:
		go.call(Vector2(o.at[0], o.at[1]) + Vector2(1.5, 0), 3.0)
		kit.ok("%s can be read" % o.id, w.s.spots.has("tale_" + o.id) and w.words.looked_at.has(o.reads))
	var shy: String = tales.houses.keys().filter(func(id): return tales.houses[id].tale == "nobody_home")[0]
	go.call(Vector2(plots[shy].at[0], plots[shy].at[1]) + Vector2(0, 14), 3.0)
	kit.ok("a lamp burns where somebody is home", not w.s.dark.has(shy + "_lamp"))
	go.call(Vector2(plots[shy].at[0], plots[shy].at[1]), 4.0)
	kit.ok("it goes out as somebody comes near", w.s.dark.has(shy + "_lamp"))
	var keeping = w.lib.of("rules/keeping")
	var fresh = kit.scene_with_all("map_2", 1, 1)[0]
	var no = keeping.load_state(fresh, keeping.from_text(keeping.to_text(keeping.save(w))))
	kit.ok("a save is known by the scene's file: %s" % keeping.why_not(keeping.save(w), w.lib.json("data/scenes/map_2")), keeping.why_not(keeping.save(w), w.lib.json("data/scenes/map_2")) == "")
	kit.ok("and stays out after a save: %s" % no, no == "" and fresh.s.dark.has(shy + "_lamp"))
	go.call(Vector2(885, 1795), 6.0)
	var lipki: Array = town.dwellers.homes.keys().filter(func(x): return x.begins_with("vlip_"))
	kit.ok("in Lipki somebody lives in every house: %d" % lipki.size(), lipki.size() == 10)
	go.call(Vector2(935, 1822), 3.0)
	w.news("p1")
	kit.run(w, 12.5)
	var heard: Array = w.news("p1").filter(func(x): return x.get("what") == "bell")
	kit.ok("the bell of Lipki is heard, always the same beat: %d times in 12 s" % heard.size(), heard.size() == 3)
	var ring: Array = w.s.infected.values().filter(func(i): return i.at.distance_to(Vector2(957, 1816)) < 20.0)
	kit.ok("and its ring walks around the chapel: %d" % ring.size(), ring.size() >= 8)
	kit.ok("their save is whole: %s" % [town.unfit(town.save(), w.s)], town.unfit(town.save(), w.s) == "")
	kit.done(self)
