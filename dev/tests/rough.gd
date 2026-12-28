extends SceneTree
## Wishes that no screen would send, thousands of them, also when down, held or dead. Nothing may break, and what is kept
## has to stay plain enough to be put back.


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var odd := [null, "", "p1", "p2", "street_1", "pockets", "spade_wall", "yard_gate", "no_7_last_door", "bench", "stove_1", "handset", "post_door", "question", "jar", -1, 0, 3, 5, 1e30, NAN, INF, [], [1], [1, "a"], [0, 60], [1e20, 5], [NAN, 1], {}, {"a": 1}, true, Vector2(3, 80), "search", "force", "help", "pick", "drag", "creep", "x".repeat(5000)]
	var dos := ["go", "look", "attack", "hold", "stance", "use", "pocket", "drop", "swap", "help", "ability", "call", "say", "choose", "", "ride", 5, null]
	var states := {}
	for seed_ in 2:
		var w = kit.world(kit.street(), ["signaller", "medic", "driver", "scout"], seed_)
		for h in w.s.heroes.values():
			for t in ["spade", "pistol", "crowbar", "bottle", "tin", "parts", "torch"]:
				w.things.give(w, h, t, 1)
		w.doors.swing(w, "yard_gate", true, "p1")
		for k in 2500:
			for p in w.players:
				if rng.randf() < 0.4:
					var what := {"do": dos[rng.randi() % dos.size()]}
					for f in ["at", "target", "n", "how", "to", "run", "id", "text"]:
						if rng.randf() < 0.5:
							what[f] = odd[rng.randi() % odd.size()]
					# mostly down the street, or nobody would meet anybody
					if rng.randf() < 0.2:
						what = {"do": "go", "at": [rng.randf_range(-20, 20), rng.randf_range(0, 195)], "run": true}
					var no = w.wish(p.id, what)
					if not no is String:
						kit.ok("an answer in words", false)
			kit.run(w, 0.1)
			if k > 1200 and not states.has("dead"):
				# friends help up in time now and then, and the dead have to be tried, too
				for h in w.s.heroes.values():
					if h.state == "down":
						h.left = minf(h.left, 0.5)
			if k % 10 == 0:
				for p in w.players:
					states[w.view(p.id).me.state] = true
					w.news(p.id)
			if not w.over.is_empty():
				break
		for h in w.s.heroes.values():
			kit.ok("still a number", is_finite(h.at.x) and is_finite(h.health))
		var keeping = kit.lib.of("rules/keeping")
		var saved: Dictionary = keeping.from_text(keeping.to_text(keeping.save(w)))
		var other = kit.world(kit.street(), keeping.seats(saved).map(func(x): return x.role))
		var no: String = keeping.load_state(other, saved)
		kit.ok("can be saved and loaded after all that: %s" % no, no == "")
		if w.over.is_empty():
			w.safe.back(w)
			kit.run(w, 1.0)
			kit.ok("can be put back", w.s.heroes.values().all(func(h): return h.state != "dead"))
	kit.ok("all states came up: %s" % [states.keys()], states.size() == 4)
	kit.done(self)
