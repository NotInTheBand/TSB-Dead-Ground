extends SceneTree
## The day before, in the real world of the rules: from the radio to the man in the square, on foot and by car.

var kit
var w
var town
var crew


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var only := OS.get_cmdline_user_args()
	for method in get_method_list():
		if method.name.begins_with("_try_") and (only.is_empty() or only[0] in method.name):
			call(method.name)
			crew.close()
			town.close()
	kit.done(self)


func _start(players := 1, seed_ := 1) -> void:
	var made: Array = kit.scene_with_all("day_before", players, seed_)
	w = made[0]
	town = made[1]
	crew = made[2]


func _go(player: String, to: Vector2, near := 3.0, most := 200.0) -> bool:
	var h: Dictionary = w.s.heroes[player]
	w.wish(player, {"do": "go", "at": to, "run": true})
	return kit.until(w, most, func():
		if w.turn % 60 == 0:
			w.wish(player, {"do": "go", "at": to, "run": true})
		return h.at.distance_to(to) < near or not w.over.is_empty()) < INF


func _heard(player: String) -> Array:
	return w.news(player).filter(func(n): return n.kind == "say").map(func(n): return n.text)


func _try_the_whole_day() -> void:
	_start(2)
	kit.run(w, 6.0)
	kit.ok("the radio talks", _heard("p1").any(func(t): return "all stations" in t))
	kit.ok("it can be turned off", w.view("p1").offers.any(func(o): return o.id == "radio_off") and w.wish("p1", {"do": "choose", "id": "radio_off"}) == "")
	kit.run(w, 9.0)
	kit.ok("then somebody of us speaks", _heard("p1").any(func(t): return "Base will know" in t))
	kit.ok("both get in", w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"}) == "" and w.wish("p2", {"do": "use", "target": "patrol", "how": "in"}) == "")
	kit.ok("and sit", kit.until(w, 20.0, func(): return w.s.heroes.p1.get("car", "") == "patrol" and w.s.heroes.p2.get("car", "") == "patrol") < INF)
	var t: float = w.time
	kit.ok("drive to the north post", _go("p1", Vector2(-60, -198.4), 9.0, 90.0))
	print("  %.0f s by car, %s" % [w.time - t, w.s.heroes.p1.at])
	w.wish("p1", {"do": "hold"})
	kit.run(w, 4.0)
	w.wish("p1", {"do": "use", "target": "patrol", "how": "out"})
	w.wish("p2", {"do": "use", "target": "patrol", "how": "out"})
	kit.run(w, 1.0)
	kit.ok("out", w.s.heroes.p1.get("car", "") == "")
	kit.ok("at the gate", _go("p1", Vector2(-31, -205.5), 2.0))
	kit.run(w, 14.0)
	var said := _heard("p1")
	kit.ok("the names go into the book %s" % [said], "Player 1." in said and "Player 2." in said and "." not in said)
	kit.ok("to the sergeant", _go("p1", Vector2(-46, -217), 2.0))
	kit.run(w, 25.0)
	kit.ok("he sends us on", _heard("p1").any(func(x): return "big mast" in x) and w.view("p1").goals.any(func(g): return g.id == "echo"))
	kit.ok("the bus has come and gone (%s)" % [town.people.fates], town.people.fates.get("polina", "") == "away" or town.people.by_id.has("polina") and town.people.by_id.polina.state == "car" or w.time < 200.0)
	t = w.time
	kit.ok("on foot to the square", _go("p1", Vector2(245, -8), 4.0, 400.0))
	print("  %.0f s on foot, %s" % [w.time - t, w.s.heroes.p1.at])
	var jam: Array = town.traffic.all.filter(func(c): return c.driver != "" and absf(c.speed) < 0.2)
	print("  in the jam: ", jam.map(func(c): return "%d,%d" % [c.at.x, c.at.y]))
	print("  mood on the way: ", town.people._mood_n, " cars standing: ", town.traffic.all.filter(func(c): return c.speed < 0.2).size(), " of ", town.traffic.all.size())
	kit.ok("nobody panics yet", town.people._mood_n[3] == 0)
	w.news("p1")
	kit.ok("he comes", kit.until(w, 40.0, func(): return town.people.by_id.man.at.distance_to(Vector2(245, 8)) < 2.0) < INF)
	kit.ok("he speaks", kit.until(w, 60.0, func(): return w.s.talked.has("man")) < INF)
	kit.ok("and all hear it", _heard("p1").any(func(x): return "let go of her hand" in x))
	kit.ok("she kneels beside him", kit.until(w, 60.0, func(): return w.s.talked.has("nina")) < INF and town.people.by_id.nina.at.distance_to(town.people.by_id.man.at) < 3.5)
	kit.run(w, 40.0)
	kit.ok("the crowd goes home (%d left)" % _crowd(), _crowd() <= 3)
	kit.ok("the road to Echo", _go("p1", Vector2(380, 66), 6.0, 200.0) and _go("p2", Vector2(380, 66), 8.0, 600.0))
	kit.run(w, 1.0)
	kit.ok("through (%d s)" % w.time, not w.over.is_empty())


func _crowd() -> int:
	return town.people.all.filter(func(p): return p.id.begins_with("crowd_") and p.state == "up" and p.at.distance_to(Vector2(245, 8)) < 20.0).size()


## Drives as far as it goes, asks nobody.
## A crash isn't the end of the drive: the car backs out by itself and goes round.
func _try_after_a_crash() -> void:
	_start(1)
	kit.run(w, 6.0)
	w.wish("p1", {"do": "choose", "id": "radio_off"})
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	kit.until(w, 20.0, func(): return w.s.heroes.p1.get("car", "") == "patrol")
	kit.run(w, 6.0)
	var mine = town.traffic.cars.patrol
	town.traffic._make("wreck", "van", mine.at + mine.nose * 40.0, mine.facing + PI)
	town.traffic.stands("wreck")
	town.traffic.cars.wreck.crashed = 1.0
	var from: Vector2 = mine.at
	w.wish("p1", {"do": "go", "at": from + mine.nose * 39.0})
	kit.until(w, 20.0, func(): return mine.at.distance_to(town.traffic.cars.wreck.at) < 6.0)
	kit.run(w, 3.0)
	mine.at = town.traffic.cars.wreck.at - mine.nose * (mine.half + town.traffic.cars.wreck.half + 0.2)		# nose to nose
	w.body.put("patrol", "car", mine.at, mine.facing, mine.look)
	print("  stands %.1f m before it" % mine.at.distance_to(town.traffic.cars.wreck.at))
	var to: Vector2 = from + mine.nose * 75.0
	w.wish("p1", {"do": "go", "at": to})
	kit.ok("round what stands there (%s, to %s)" % [mine.at, to], kit.until(w, 40.0, func(): return mine.at.distance_to(to) < 5.0) < INF)
	print("  ends at %s, %s %s" % [mine.at, mine.mode, mine.why])


func _try_straight_through() -> void:
	_start()
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	kit.until(w, 20.0, func(): return w.s.heroes.p1.get("car", "") == "patrol")
	_go("p1", Vector2(90, -40), 9.0, 120.0)
	print("  by car as far as ", w.s.heroes.p1.at, " after %.0f s" % w.time)
	w.wish("p1", {"do": "hold"})
	kit.until(w, 10.0, func(): return w.wish("p1", {"do": "use", "target": "patrol", "how": "out"}) == "")
	kit.ok("the jam ends the drive", w.s.heroes.p1.at.x < 112.0 and w.s.heroes.p1.at.x > -45.0)
	kit.ok("through on foot", _go("p1", Vector2(380, 66), 6.0, 400.0))
	kit.run(w, 1.0)
	kit.ok("straight through (%d s)" % w.time, not w.over.is_empty())
