extends SceneTree
## Map 1 as one scene, played by scripted players from the road to the won defence:
##   godot ... --script dev/tests/first_night.gd [-- alone | four | places] [level] [seed]
## They drive, talk and walk by wishes like a player's, and hold Echo as dev/tests/holder.gd. TELL=1 says what comes when.

const TRIES := 4

var kit
var w
var town
var crew
var made: Array
var level := "easy"
var seed_ := 1
var parts := {}
var said := {}             # every line that somebody heard
var slow := {}             # part of the way -> [ticks, all ms, the longest]
var part := "road"
var tells := OS.has_environment("TELL")


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var a := OS.get_cmdline_user_args()
	if a.size() > 1:
		level = a[1]
	if a.size() > 2:
		seed_ = int(a[2])
	if a.is_empty() or a[0] == "places":
		_places()
	if a.is_empty() or a[0] == "alone":
		_whole(1, true)
	if a.is_empty() or a[0] == "four":
		_whole(4, false)
	kit.done(self)


func _start(players: int) -> void:
	made = kit.scene_with_all("first_night", players, seed_)
	w = made[0]
	town = made[1]
	crew = made[2]
	w.s.level = level
	parts = w.scene.parts
	said = {}
	slow = {}
	part = "road"


func _close() -> void:
	for k in range(made.size() - 1, 0, -1):
		if made[k] != null:
			made[k].close()


## A place, measured from the origin of the part of the map that it belongs to.
func _in(name: String, x: float, z: float) -> Vector2:
	var p: Dictionary = parts[name]
	return Vector2(x, z).rotated(deg_to_rad(p.turn)) + Vector2(p.at[0], p.at[1])


func _tick() -> void:
	var t := Time.get_ticks_usec()
	w.body.tick(0.05)
	w.tick(0.05)
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	var one: Array = slow.get_or_add(part, [0, 0.0, 0.0])
	one[0] += 1
	one[1] += ms
	one[2] = maxf(one[2], ms)
	if tells:
		for id in w.s.course:
			if not seen_.has(id):
				seen_[id] = true
				print("%5.0f s  %-18s %s" % [w.s.clock, id, w.s.heroes.p1.at.round()])

var seen_ := {}


func _listen() -> void:
	for id in w.s.heroes:
		for n in w.news(id):
			if n.kind == "say":
				said[n.text] = w.s.clock
				if tells and id == "p1":
					print("         %s: %s" % [n.who, n.text])
			elif n.kind == "no" and tells:
				print("         no: ", n.text)


func _until(seconds: float, what: Callable) -> bool:
	for k in roundi(seconds / 0.05):
		if what.call():
			return true
		_tick()
		if w.turn % 10 == 0:
			_listen()
	return false


func _wait(seconds: float) -> void:
	_until(seconds, func(): return false)


func _go(id: String, to: Vector2, near := 3.0, most := 200.0) -> bool:
	var h: Dictionary = w.s.heroes[id]
	w.wish(id, {"do": "go", "at": to, "run": true})
	return _until(most, func():
		if w.turn % 40 == 0:
			w.wish(id, {"do": "go", "at": to, "run": true})
		return h.at.distance_to(to) < near)


func _use(id: String, target: String, how := "") -> bool:
	w.wish(id, {"do": "use", "target": target, "how": how} if how != "" else {"do": "use", "target": target})
	return _until(25.0, func(): return w.s.did.get(target, "") == id or w.s.spots[target].took.has(id))


func _heard(text: String) -> bool:
	return said.keys().any(func(t): return text in t)


func _all_in(car: String) -> bool:
	return w.s.heroes.values().all(func(h): return h.get("car", "") == car)


func _get_in() -> bool:
	for id in w.s.heroes:
		if w.s.heroes[id].get("car", "") == "":
			w.wish(id, {"do": "use", "target": "patrol", "how": "drive" if id == "p1" else "in"})
	return _until(40.0, func(): return _all_in("patrol"))


func _get_out() -> bool:
	w.wish("p1", {"do": "hold"})
	_until(8.0, func(): return absf(town.traffic.cars.patrol.speed) < 0.2)
	for id in w.s.heroes:
		if w.s.heroes[id].get("car", "") != "":
			w.wish(id, {"do": "use", "target": "patrol", "how": "out"})
	return _until(5.0, func(): return w.s.heroes.values().all(func(h): return h.get("car", "") == ""))


## Everybody to a place, one beside the other.
func _together(to: Vector2, near := 4.0, most := 240.0) -> bool:
	var n := 0
	for id in w.s.heroes:
		w.wish(id, {"do": "go", "at": to + Vector2(n % 2, n / 2) * 1.2, "run": true})
		n += 1
	return _until(most, func():
		if w.turn % 40 == 0:
			n = 0
			for id in w.s.heroes:
				w.wish(id, {"do": "go", "at": to + Vector2(n % 2, n / 2) * 1.2, "run": true})
				n += 1
		return w.s.heroes.values().all(func(h): return h.at.distance_to(to) < near))


## `stops`: takes Polina along, looks into everything and finds all that is important.
func _whole(players: int, stops: bool) -> void:
	_start(players)
	_wait(3.0)
	for id in w.s.heroes:
		kit.ok("a spade out of the snow, " + id, _use(id, "spades") and _has(w.s.heroes[id], "spade"))
	w.wish("p1", {"do": "choose", "id": "radio_off"})
	_wait(5.0)
	kit.ok("nobody has looked into the birches", not _heard("Only snow"))
	w.wish("p1", {"do": "look", "at": Vector2(-385, -460.9)})
	kit.ok("it was only snow", _until(3.0, func(): _listen(); return _heard("Only snow")))
	w.wish("p1", {"do": "look"})
	kit.ok("all get in", _get_in())
	kit.ok("to the bus stop at OP North", _go("p1", _in("op_north", -36, 1.6), 8.0, 90.0))
	if stops:
		w.wish("p1", {"do": "hold"})
		_wait(3.0)
		kit.ok("she asks, and one may take her along", _heard("Вы в город?") and w.wish("p1", {"do": "choose", "id": "take_polina"}) == "")
		kit.ok("she sits in the car", _until(30.0, func(): return town.traffic.sits_in("polina") == "patrol"))
	kit.ok("to the gate", _go("p1", _in("op_north", 0, 1.6), 9.0, 60.0) and _get_out())
	kit.ok("in", _together(_in("op_north", 9, -5.5), 4.0))
	_wait(14.0)
	kit.ok("to Hollis", _together(_in("op_north", -6, -17), 4.0))
	_wait(38.0)
	kit.ok("he sends us on, and wants to hear from us", _heard("big mast") and _heard("send somebody back"))
	if stops:
		_go("p1", _in("op_north", -8.6, -23), 2.0)
		kit.ok("a dressing out of the box", _use("p1", "north_box") and w.things.has(w.s.heroes.p1, "dressing") > 0)
	kit.ok("back into the car", _together(town.traffic.door("patrol"), 5.0) and _get_in())
	part = "drive"
	var t: float = w.s.clock
	if stops:
		kit.ok("to the ditch", _go("p1", _in("ditch", 8, -1.6), 9.0, 200.0))
		t = w.s.clock - t
		kit.ok("the other car warns, the post is dark, she talks", _heard("That means police ahead") and _heard("always the same song") and _heard("Maybe he's ill"))
		_get_out()
		_go("p1", _in("ditch", 1.4, 9), 2.0)
		kit.ok("a dressing in the glove box", _use("p1", "ditch_glove"))
		kit.ok("into the trees", _go("p1", _in("ditch", -4, 28), 3.0))
		_wait(4.0)
		kit.ok("two walked in, one went on", _heard("Further on it's one"))
		kit.ok("and back", _together(town.traffic.door("patrol"), 5.0) and _get_in())
	var again: float = w.s.clock
	var jam := _in("ostrel", 92, -1.6)
	var h: Dictionary = w.s.heroes.p1
	_go("p1", jam, 30.0, 260.0)
	t = w.s.clock - again + (t if stops else 0.0)
	print("  the drive takes %.0f s, to %s" % [t, h.at.round()])
	kit.ok("into the town (%s)" % h.at.round(), h.at.x > _in("ostrel", 30, 0).x)
	kit.ok("people on the road (%s)" % [_heard("They're all coming out") if stops else _heard("Everybody's coming out")], _heard("coming out"))
	part = "town"
	if stops:
		_until(12.0, func(): return town.traffic.sits_in("polina") == "")
	kit.ok("out", _get_out())
	if stops:
		_go("p1", _in("ostrel", 118, -4), 5.0)
		kit.ok("she thanks us and goes home", _until(60.0, func(): return _heard("I won't forget it") and town.traffic.sits_in("polina") == "" ))
		kit.ok("the ambulance's bag", _go("p1", _in("ostrel", 240.6, 9), 2.5) and _use("p1", "ambulance_bag") and w.things.has(h, "triage_kit") > 0)
	kit.ok("to the square", _together(_in("ostrel", 285, 34), 6.0, 300.0))
	kit.ok("the man", _until(110.0, func(): return w.s.flags.has("man_heard")))
	kit.ok("and what Nina asks us", _until(60.0, func(): return _heard("It's a bite")))
	_wait(8.0)
	part = "walk"
	t = w.s.clock
	for p in [_in("ostrel", 300, 2), Vector2(w.scene.places.walk_dogs.at[0], w.scene.places.walk_dogs.at[1]), Vector2(w.scene.roads.points.echo[0], w.scene.roads.points.echo[1] - 16)]:
		_together(p, 7.0)
	_wait(6.0)
	kit.ok("the walk says something (%.0f s)" % (w.s.clock - t), _heard("Every dog") and _heard("Из города не выехать") and _heard("Everybody walks funny"))
	kit.ok("into Echo", _together(_in("op_echo", -14, -1), 6.0, 240.0))
	kit.ok("which begins", _until(65.0, func(): return w.s.course.has("begin")))
	print("  %d minutes until Echo begins" % (w.s.clock / 60.0))
	part = "echo"
	_hold(players, stops)
	kit.ok("held (%s, back %d, %d minutes in all)" % [w.over, w.count.back, w.s.clock / 60.0], w.over.get("how", "") == "through")
	if stops and w.s.heroes.p1.state != "dead":
		var missing := ["satchel", "carrier", "pistol", "torch", "triage_kit"].filter(func(x): return not _has(h, x))
		kit.ok("all that is important can be found: %s" % [missing], missing.is_empty())
	for k in slow:
		print("  a tick, %-6s %.2f ms, at most %.1f" % [k, slow[k][1] / slow[k][0], slow[k][2]])
	_close()


func _has(h: Dictionary, thing: String) -> bool:
	match thing:
		"satchel":
			return not h.pack.is_empty()
		"carrier":
			return not h.vest.is_empty()
		"spade":
			return h.weapon.get("id", "") == "spade" or h.other.get("id", "") == "spade"
		"pistol":
			return h.weapon.get("id", "") == "pistol" or h.other.get("id", "") == "pistol"
	return w.things.has(h, thing) > 0


func _hold(players: int, looks: bool) -> void:
	if looks:
		for x in [["echo_hooks", -10, -9.6], ["echo_bag", -10, -7.4]]:
			_go("p1", _in("op_echo", x[1], x[2]), 1.5, 30.0)
			_use("p1", x[0])
		kit.ok("Doyle's plates", _heard("Take mine"))
	var bots := []
	for k in players:
		var b = load("res://dev/tests/holder.gd").new()
		b.setup(kit.lib, "p%d" % (k + 1), "runner" if players == 1 else "holder", 10 + k, w.body.sees, "")
		b.side = ["gate", "corner", "wire", "gate"][k]
		b.given = [[], ["gate"], ["gate", "corner"], ["gate", "corner", "wire"]][k]
		b.origin = _in("op_echo", 0, 0)
		b.began = w.s.course.begin
		bots.append(b)
	while w.over.is_empty() and w.s.clock < w.s.course.begin + 1000.0 and w.count.back < TRIES:
		_tick()
		if w.turn % 4 == 0:
			for b in bots:
				b.think(w)


## Everything has to stand where one can get to it.
func _places() -> void:
	_start(1)
	var from: Vector2 = w.s.heroes.p1.at
	for id in w.s.spots:
		var at: Vector2 = w.s.spots[id].at
		kit.ok("one gets to %s" % id, w.body.nearest(from, at).distance_to(at) < 1.6)
	for name in w.scene.places:
		var p: Dictionary = w.scene.places[name]
		if p.has("at"):
			var at := Vector2(p.at[0], p.at[1])
			kit.ok("one gets to the place %s" % name, w.body.nearest(from, at).distance_to(at) < minf(p.radius, 6.0))
	for id in crew.world.men:
		kit.ok("%s stands free" % id, w.body.nearest(from, crew.world.men[id].at).distance_to(crew.world.men[id].at) < 1.5)
	# what whoever leaves this scene out gets has to lie in it, or be on them from the beginning
	var h: Dictionary = w.s.heroes.p1
	var lie: Array = w.scene.get("their_boot", []).duplicate()
	for x in w.s.spots.values():
		lie += x.get("holds", [])
	for x in kit.lib.json("data/important").each:
		kit.ok("%s is there" % x[0], _has(h, x[0]) or lie.any(func(b): return b.thing == x[0]))
	for name in parts:
		var r: Array = parts[name].rect
		kit.ok("%s holds its own origin" % name, Rect2(r[0], r[1], r[2], r[3]).has_point(_in(name, 0, 0)))
	_close()
