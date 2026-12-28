extends SceneTree
## Nothing that a person can't know may stand in their view or news: neither the name nor the exact place of whoever is
## out of sight. Tried by moving four people through the street at random, for three minutes of the scene.


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var names := {}
	var exact := 0
	var places := 0
	var looks := 0
	for seed_ in 2:
		var w = kit.world(kit.street(), ["signaller", "medic", "driver", "scout"], seed_)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_
		w.doors.swing(w, "yard_gate", true, "p1")
		w.s.doors.no_7_front_door.locked = false
		for k in 900:
			for p in w.players:
				if rng.randf() < 0.05:
					w.wish(p.id, {"do": "go", "at": [rng.randf_range(-20, 20), rng.randf_range(0, 190)], "run": rng.randf() < 0.3})
				if rng.randf() < 0.3:
					w.wish(p.id, {"do": "look", "at": [rng.randf_range(-40, 40), rng.randf_range(-10, 200)]})
				if rng.randf() < 0.02:
					w.wish(p.id, {"do": "call"})
			var before := {}
			for id in w.body.bodies:
				before[id] = w.body.where(id)
			kit.run(w, 0.1)
			for h in w.s.heroes.values():
				if h.health < 50.0 and h.state != "down":
					h.health = 100.0
			for p in w.players:
				var me: Dictionary = w.s.heroes[p.id]
				var v: Dictionary = w.view(p.id)
				var told: Array = w.news(p.id)
				# a noise that is seen while it is made comes with its place, rightly
				told = told.filter(func(e): return not (e.kind == "noise" and e.off == 0.0))
				var text := JSON.stringify([v, told])
				looks += 1
				var back = JSON.parse_string(text)
				if not back is Array:
					kit.ok("plain JSON", false)
				for i in w.s.infected.values():
					if v.seen.has(i.id):
						continue
					if text.contains("\"%s\"" % i.id):
						# who holds or hits you is known, seen or not
						if not told.any(func(e): return e.kind == "hit"):
							names[i.id] = true
					places += 1
					if text.contains(JSON.stringify(w.plain(i.at))):
						exact += 1
				for o in w.s.heroes.values():
					if o.id != p.id and not v.seen.has(o.id) and me.at.distance_to(o.at) > 1.0 and text.contains(JSON.stringify(w.plain(o.at))):
						if not told.any(func(e): return e.kind in ["shot", "throw", "hit"]):
							exact += 1
				# everything seen has to be in the cone and without a wall between. Eyes look every 0.1 s, so somebody who
				# runs round a corner may be one step behind it by now: where both were 0.1 s ago counts as well
				if k % 5 == 0:
					for id in v.seen:
						if not [me.at, me.at + Vector2(0.3, 0.3), me.at - Vector2(0.3, 0.3), before.get(p.id, me.at)].any(func(from): return w.body.sees(from, w.body.where(id)) or w.body.sees(from, before.get(id, w.body.where(id)))):
							kit.ok("%s sees %s through a wall" % [p.id, id], false)
	print("%d looks, %d places of unseen ones" % [looks, places])
	kit.ok("no names of unseen infected: %s" % [names.keys()], names.is_empty())
	kit.ok("no exact places of unseen ones (%d)" % exact, exact == 0)
	kit.done(self)
