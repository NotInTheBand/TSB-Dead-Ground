extends SceneTree
## The three moments of Bondarnaya Street that turn one round (docs/BODY.md, "Three moments"): alone and with four, heard
## before they are seen, with time to go another way, and the same after a save in their middle.
##   godot --headless --path . --script dev/tests/moments.gd [-- tell]

var kit
var keeping
var course
var tell := false


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	keeping = kit.lib.of("rules/keeping")
	course = kit.lib.of("rules/course")
	tell = OS.get_cmdline_user_args().has("tell")
	for level in ["easy", "normal"]:
		for players in [1, 4]:
			_alley(level, players)
			_truck(level, players)
			_chemist(level, players)
	_steps()
	_pistol_goal()
	kit.done(self)


func _street(level: String, players: int, at: Vector2, look: Vector2):
	var w = kit.scene_with_all("cooper_street", players, 3)[0]
	w.wish("p1", {"do": "level", "to": level})
	var n := 0
	for h in w.s.heroes.values():
		var to: Vector2 = w.body.nearest(at, at + Vector2(n * 1.3, -0.4 * n))
		w.body.take(h.id)
		w.body.put(h.id, "hero", to, (look - at).angle(), {"role": h.role})
		h.at = to
		w.things.give(w, h, "torch", 1)
		w.wish(h.id, {"do": "look", "at": [look.x, look.y]})
		n += 1
	return w


## Plays on for so long and notes when p1 first heard what, first saw whom awake, and how near they came. In the middle
## it is saved and goes on in a world set up anew.
func _watch(w, seconds: float, ids: Array) -> Dictionary:
	var out := {"heard": {}, "seen": INF, "seen_at": INF, "said": [], "near": INF}
	var from: float = w.time
	while w.time < from + seconds:
		w.body.tick(0.05)
		w.tick(0.05)
		if w.turn % 2 == 0:
			for e in w.news("p1"):
				if e.kind == "noise" and not out.heard.has(e.what):
					out.heard[e.what] = w.time - from
				elif e.kind == "say":
					out.said.append(e.text)
			var v: Dictionary = w.view("p1")
			for id in ids:
				if w.s.infected.has(id):
					var far: float = w.s.infected[id].at.distance_to(w.s.heroes.p1.at)
					out.near = minf(out.near, far)
					if v.seen.has(id) and v.seen[id].state in ["awake", "rising"] and out.seen == INF:
						out.seen = w.time - from
						out.seen_at = far
		if absf(w.time - from - seconds * 0.25) < 0.02:
			var text: String = keeping.to_text(keeping.save(w))
			var fresh = kit.scene_with_all("cooper_street", w.players.size(), 77)[0]
			kit.ok("a save in the middle is taken", keeping.load_state(fresh, keeping.from_text(text)) == "")
			w = fresh
	out.w = w
	return out


## The goal about the pistol goes from the list at the crossroads. Whoever had met it keeps it for the closing screen, also
## after a save.
func _pistol_goal() -> void:
	# what the closing screen asks, word by word as it stands in the mission
	var counts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://dead_ground_missions/scenarios/cooper_street.json")).with_mods.dead_ground.counts
	for took in [true, false]:
		var w = _street("easy", 1, Vector2(0, 5), Vector2(0, 20))
		var h: Dictionary = w.s.heroes.p1
		w.things.arm(w, h, "spade")
		kit.run(w, 1.0)
		if took:
			w.things.arm(w, h, "pistol")
			kit.run(w, 1.0)
			kit.ok("the goal about the pistol is met", w.s.goals.any(func(g): return g.id == "gun" and g.done))
		w.body.take("p1")
		w.body.put("p1", "hero", w.body.nearest(Vector2(0, 150), Vector2(0, 150)), 0.0, {"role": h.role})
		kit.run(w, 1.0)
		var fresh = kit.scene_with_all("cooper_street", 1, 77)[0]
		kit.ok("saved at the crossroads", keeping.load_state(fresh, keeping.from_text(keeping.to_text(keeping.save(w)))) == "")
		kit.ok("the goal is off the list", not fresh.s.goals.any(func(g): return g.id == "gun"))
		kit.ok("the end knows about the pistol, taken: %s" % took, fresh.s.flags.has("goal gun") == took)
		kit.ok("and the closing screen, too: %s" % took, course.told(fresh, counts.took_pistol) == took)
		for n in counts:
			kit.ok("the closing screen gets an answer for " + n, course.told(fresh, counts[n]) != null)
		if not took:		# found only after the crossroads, when the goal is off the list
			fresh.things.arm(fresh, fresh.s.heroes.p1, "pistol")
			kit.run(fresh, 1.0)
			kit.ok("found late, it counts all the same", course.told(fresh, counts.took_pistol) == true)


func _alley(level: String, players: int) -> void:
	var what := "alley, %s, %d: " % [level, players]
	var ids := range(1, 7).map(func(n): return "alley_%d" % n)
	var w = _street(level, players, Vector2(0, 19), Vector2(0, 60))
	kit.run(w, 2.0)
	kit.ok(what + "nobody goes before", w.s.infected.alley_1.state == "idle")
	w.wish("p1", {"do": "go", "at": [0, 24]})
	var got := _watch(w, 45.0, ids)
	if tell:
		print(what, got.heard, " seen after %.1f s from %.0f m, nearest %.1f m" % [got.seen, got.seen_at, got.near])
	w = got.w
	kit.ok(what + "one more for each player", ids.filter(func(i): return w.s.infected.has(i)).size() == 2 + players)
	kit.ok(what + "the door and the feet are heard before anybody is seen", got.heard.get("door", INF) < 3.0 and got.heard.get("shuffle", INF) < got.seen - 12.0)
	kit.ok(what + "seen from afar", got.seen < 40.0 and got.seen_at > 20.0)
	kit.ok(what + "whoever stays where they are is left alone", got.near > 15.0 and w.s.heroes.values().all(func(h): return h.health == 100.0))
	kit.ok(what + "they cross the street", ids.filter(func(i): return w.s.infected.has(i) and w.s.infected[i].at.x < 0.0).size() >= 2)


func _truck(level: String, players: int) -> void:
	var what := "truck, %s, %d: " % [level, players]
	var w = _street(level, players, Vector2(3, 98), Vector2(3, 92))
	kit.run(w, 0.5)
	kit.ok(what + "lies there", w.s.infected.truck_1.state == "lying" and w.s.infected.has("truck_2") == (players >= 3))
	w.wish("p1", {"do": "use", "target": "truck", "how": "search"})
	kit.until(w, 8.0, func(): return w.s.did.has("truck"))
	w.wish("p1", {"do": "stance", "to": "creep"})		# or the spade ends it at once
	var got := _watch(w, 16.0, ["truck_1"])
	if tell:
		print(what, got.heard, " seen after %.1f s from %.0f m, nearest %.1f m, %s" % [got.seen, got.seen_at, got.near, got.w.s.infected.truck_1.state])
	kit.ok(what + "cloth is heard, and said", got.heard.get("cloth", INF) < 1.0 and got.said.any(func(t): return "Cloth" in t))
	kit.ok(what + "stands up", not got.w.s.infected.truck_1.state in ["lying", "rising"])


func _chemist(level: String, players: int) -> void:
	var what := "chemist, %s, %d: " % [level, players]
	var w = _street(level, players, Vector2(1, 106), Vector2(0, 130))
	kit.run(w, 1.0)
	var got := _watch(w, 0.5, [])
	w = got.w
	w.wish("p1", {"do": "go", "at": [1, 114]})
	got = _watch(w, 24.0, ["chemist_1"])
	w = got.w
	if tell:
		print(what, got.heard, " seen after %.1f s from %.0f m, harm to the door %.1f, %s" % [got.seen, got.seen_at, w.s.doors.chemist_door.harm, w.s.infected.chemist_1.state])
	kit.ok(what + "blows from inside", got.heard.get("beat", INF) < 14.0 and got.said.any(func(t): return "chemist" in t))
	kit.ok(what + "and the door holds", not w.s.doors.chemist_door.open and w.s.doors.chemist_door.harm > 1.0 and w.s.infected.chemist_1.at.x < -8.0)


## The step itself: whom it sends and whom not.
func _steps() -> void:
	var one := func(id: String, x: float, z: float, more := {}) -> Dictionary:
		var e := {"id": id, "kind": "stander", "at": [x, z], "facing": 0.0}
		e.merge(more)
		return e
	var w = kit.world(kit.field({"start": [[-28, -28, 0]], "infected": [one.call("a", 5, 5), one.call("lies", 6, 6, {"lying": true}), one.call("other", 8, 5)],
		"course": [{"id": "go", "when": {"after": 1}, "do": [{"walk_to": ["a", "lies", "nobody"], "to": [20, 5], "heard": 60}]}]}))
	kit.run(w, 25.0)
	kit.ok("goes where it is sent (%s)" % w.s.infected.a.at, w.s.infected.a.at.distance_to(Vector2(20, 5)) < 3.0)
	kit.ok("whoever lies there stays, and nobody else comes along", w.s.infected.lies.state == "lying" and w.s.infected.other.state == "idle")
	kit.ok("and is heard no farther than others once it is there", w.s.infected.a.heard == 0.0)
