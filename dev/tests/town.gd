extends SceneTree
## The town in the real world of the rules: the infected, noises, views, cars for players, and safe places.

const MOST := 1.5       # milliseconds a tick, on average, for people and cars


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	_outbreak(kit)
	_cars(kit)
	_remembered(kit)
	_safe(kit)
	_course(kit)
	kit.done(self)


func _town(kit, scene: Dictionary, roles := ["driver"], seed_ := 1) -> Array:
	var body = kit.lib.of("body_yard/ground").new()
	body.wheels = kit.lib.of("body_yard/wheels")
	body.setup(scene)
	var players := []
	for i in roles.size():
		players.append({"id": "p%d" % (i + 1), "name": "Player %d" % (i + 1), "role": roles[i]})
	var w = kit.lib.of("rules/world").new()
	w.setup(kit.lib, body, scene, players, seed_)
	var town = kit.lib.of("rules/town").new()
	town.setup(w, seed_)
	return [w, town]


func _outbreak(kit) -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/square_try")
	var made := _town(kit, scene)
	var w = made[0]
	var town = made[1]
	town.people.hurt("wife", 200.0, true)  # so that at least one of them gets up again
	var says := 0
	var shown := {}
	var took := 0
	var ticks := 0
	var most_infected := 0
	var was := 0
	var gone := 0
	for k in 20 * 300:
		w.body.tick(0.05)
		w.tick(0.05)
		if k == 200:
			w.infected.add(w, {"id": "first", "kind": "stander", "at": [20, -22], "facing": 0.0})
			w.infected.wake(w, w.s.infected.first)
			# a second one further south, because the first may go for the player only
			w.infected.add(w, {"id": "second", "kind": "stander", "at": [-6, 20], "facing": 0.0})
			w.infected.wake(w, w.s.infected.second)
		if k % 10 == 0:
			for e in w.news("p1"):
				if e.kind == "say":
					says += 1
			var v: Dictionary = w.view("p1")
			for id in v.seen:
				shown[v.seen[id].kind] = true
			if k == 100:
				kit.ok("a view is plain data", JSON.parse_string(JSON.stringify(v)) is Dictionary)
		# the player may fall and begin again, and then those who came meanwhile aren't there any more
		gone += maxi(0, was - w.s.infected.size())
		was = w.s.infected.size()
		most_infected = maxi(most_infected, was + gone)
	kit.ok("the view shows people and cars (%s)" % [shown.keys()], shown.has("person") and shown.has("car"))
	kit.ok("somebody says something (%d)" % says, says > 5)
	kit.ok("townspeople are bitten (%d) and get up (%d)" % [town.people.count.bitten, town.people.count.risen], town.people.count.bitten > 0 and town.people.count.risen > 0)
	kit.ok("they are infected of the world then (%d)" % most_infected, most_infected >= 2 + town.people.count.risen - w.count.killed)
	kit.ok("the town leaves", town.traffic.broken and town.traffic.gone.fled > 0)
	var one = w.s.infected.values().filter(func(i): return not i.id in ["first", "second"])
	kit.ok("they keep their clothes", one.size() > 0 and one[0].look.has("coat"))
	print("outbreak in the world: ", town.people.count, " ", town.traffic.gone)


func _cars(kit) -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/square_try")
	scene.people = []
	scene.infected = []
	scene.town.keep = 0
	scene.roads.moving = 0
	scene.roads.lines = []
	scene.start = [[8, -18, 3.14], [8, -20, 3.14], [8, -22, 3.14], [8, -24, 3.14]]
	var made := _town(kit, scene, ["driver", "medic"])
	var w = made[0]
	var town = made[1]
	kit.run(w, 1.0)
	var hand = w.view("p1").at_hand
	kit.run(w, 0.5)
	kit.ok("Drive by wish", w.wish("p1", {"do": "use", "target": "beige_car", "how": "drive"}) == "")
	kit.ok("Get in by wish", w.wish("p2", {"do": "use", "target": "beige_car", "how": "in"}) == "")
	var t: float = kit.until(w, 15.0, func(): return w.view("p1").me.has("car") and w.view("p2").me.has("car"))
	kit.ok("both sit in it (%.1f s)" % t, t < 15.0)
	kit.ok("the first one drives", town.traffic.cars.beige_car.driver == "p1")
	t = kit.until(w, 6.0, func(): return town.traffic.cars.beige_car.mode == "ready")
	kit.ok("it starts (%.1f s)" % t, t < 6.0 and t > 1.0)
	kit.ok("the passenger can't steer", w.wish("p2", {"do": "go", "at": [0, 0]}) != "")
	kit.ok("the driver can", w.wish("p1", {"do": "go", "at": [1.6, -50]}) == "")
	t = kit.until(w, 25.0, func(): return w.s.heroes.p2.at.distance_to(Vector2(1.6, -50)) < 3.0)
	kit.ok("both come along (%.1f s)" % t, t < 25.0)
	kit.run(w, 2.0)
	hand = w.view("p1").at_hand
	kit.ok("at hand: the way out", hand != null and hand.verbs.any(func(v): return v.how == "out"))
	kit.ok("gets out", w.wish("p1", {"do": "use", "target": "beige_car", "how": "out"}) == "")
	kit.ok("stands beside it", not w.view("p1").me.has("car") and w.s.heroes.p1.at.distance_to(town.traffic.cars.beige_car.at) < 3.5)
	w.wish("p1", {"do": "go", "at": [6, -45]})
	kit.run(w, 6.0)
	kit.ok("and walks", w.s.heroes.p1.at.distance_to(Vector2(6, -45)) < 1.5)
	# Infected around a standing car with somebody in it
	var at: Vector2 = town.traffic.cars.beige_car.at
	for i in 3:
		w.infected.add(w, {"id": "x%d" % i, "kind": "stander", "at": [at.x + 6, at.y + i], "facing": 3.14})
	t = kit.until(w, 40.0, func(): return w.s.heroes.p2.state == "grabbed")
	kit.ok("they drag the one out who sits there (%.1f s)" % t, t < 40.0 and t > 2.0)


## A car that was seen where it stands can be got into without looking at it. One that nobody saw can't.
func _remembered(kit) -> void:
	var made: Array = kit.scene_with_all("day_before", 1, 1)
	var w = made[0]
	var h: Dictionary = w.s.heroes.p1
	kit.ok("a car nobody saw", w.wish("p1", {"do": "use", "target": "patrol", "how": ""}) == "You don't see that")
	for i in 10:
		w.body.tick(0.05)
		w.tick(0.05)
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	for i in 200:
		w.body.tick(0.05)
		w.tick(0.05)
	kit.ok("in it", h.get("car", "") == "patrol")
	w.wish("p1", {"do": "use", "target": "patrol", "how": "start"})
	for i in 100:
		w.body.tick(0.05)
		w.tick(0.05)
	var town = w.guests.filter(func(g): return g.has_method("lights_on"))[0]
	kit.ok("the engine brings the lights", town.lights_on(h))
	kit.ok("the lights can be switched", w.wish("p1", {"do": "use", "target": "patrol", "how": "lights"}) == "")
	kit.ok("off, and nobody gets out for it", not town.lights_on(h) and h.get("car", "") == "patrol" and not w.light.all(w).any(func(l): return l.id == "patrol"))
	w.wish("p1", {"do": "use", "target": "patrol", "how": "lights"})
	kit.ok("and on again", town.lights_on(h))
	w.wish("p1", {"do": "use", "target": "patrol", "how": "off"})
	w.wish("p1", {"do": "use", "target": "patrol", "how": "out"})
	for i in 40:
		w.body.tick(0.05)
		w.tick(0.05)
	w.wish("p1", {"do": "go", "at": [h.at.x, h.at.y + 14.0]})
	for i in 160:
		w.body.tick(0.05)
		w.tick(0.05)
	kit.ok("out of it, away and with their back to it", h.get("car", "") == "" and not h.seen.has("patrol"))
	w.wish("p1", {"do": "use", "target": "patrol", "how": ""})
	for i in 200:
		w.body.tick(0.05)
		w.tick(0.05)
	kit.ok("and they get in again", h.get("car", "") == "patrol")
	w.wish("p1", {"do": "use", "target": "patrol", "how": "out"})
	w.things.give(w, h, "pistol_rounds", 6)
	h.weapon = {"id": "pistol", "rounds": 1}
	for i in 160:
		w.body.tick(0.05)
		w.tick(0.05)
	kit.ok("with nobody about the pistol is loaded again without an order", int(h.weapon.get("rounds", 0)) > 1)


func _safe(kit) -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/square_try")
	scene.infected = []
	var made := _town(kit, scene)
	var w = made[0]
	var town = made[1]
	kit.run(w, 20.0)
	w.safe.keep(w, "")
	kit.run(w, 0.1)
	var people: int = town.people.all.size()
	var where: Vector2 = town.people.all[3].at
	var who: String = town.people.all[3].id
	w.infected.add(w, {"id": "first", "kind": "stander", "at": [20, -22], "facing": 0.0})
	town.people.fright("all", 80.0, Vector2(20, -22))
	kit.run(w, 30.0)
	w.safe.back(w)
	kit.run(w, 0.05)
	kit.ok("a stretch that begins again has the town as it was", town.people.all.size() == people and town.people.by_id[who].at.distance_to(where) < 1.0)
	kit.run(w, 20.0)
	kit.ok("and it goes on calmly", town.people._mood_n[3] == 0 and town.people._mood_n[0] > 20)


func _course(kit) -> void:
	var scene: Dictionary = kit.lib.json("data/scenes/square_try")
	scene.infected = []
	scene.course = [{"id": "a", "when": {"after": 2}, "do": [{"tell": "ivan", "what": {"walk": [20, -30]}}, {"bring": 5, "at": [5, 40], "day": "leave", "fear": 50}]},
		{"id": "b", "when": {"after": 4}, "do": [{"flee": true}]}, {"id": "c", "when": {"fled": true}, "do": [{"flag": "gone"}]}]
	var made := _town(kit, scene)
	var w = made[0]
	kit.run(w, 25.0)
	kit.ok("a scene sends somebody somewhere", made[1].people.by_id.ivan.at.distance_to(Vector2(20, -30)) < 2.0)
	kit.ok("and can make the town leave", w.s.flags.has("gone"))
