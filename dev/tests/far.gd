extends SceneTree
## One land of 3,980 m with places that wake and sleep (docs/FAR.md), in the plain rules.
##   godot --headless --path . --script dev/tests/far.gd [-- turned | wakes | ways | drive | ends | saved | fallen | friends]

const PARTS := ["turned", "wakes", "ways", "drive", "ends", "saved", "fallen", "friends"]

var kit
var made := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var only := OS.get_cmdline_user_args()
	for part in PARTS:
		if only.is_empty() or part in only:
			print(part)
			call("_" + part)
			_close()
	kit.done(self)


func _close() -> void:
	for i in range(made.size() - 1, 0, -1):
		if made[i] != null:
			made[i].close()
	made = []


func _start(players := 1, seed_ := 1) -> Object:
	_close()
	made = kit.scene_with_all("far_try", players, seed_)
	return made[0]


## Somebody is set down elsewhere, as if they had walked there.
func _bring(w, id: String, at: Vector2) -> void:
	var h: Dictionary = w.s.heroes[id]
	w.body.take(id)
	w.body.put(id, "hero", at, 0.0, {"role": h.role})
	h.at = at
	h.from = at


func _is(w, id: String) -> String:
	return w.s.places[id].is


const IN_STREET := Vector2(1350, 700)


# ---------------------------------------------------------------- numbers

func _turned() -> void:
	var places = kit.lib.of("rules/places")
	var e := {"id": "x", "origin": [100, 200], "turn": 1, "size": [-1, -2, 3, 4]}
	kit.ok("a quarter turn", places.point([1, 0], e) == Vector2(100, 201) and places.point([0, 1], e) == Vector2(99, 200))
	var w = _start()
	kit.ok("nothing in the land is wrong: %s" % [w.places.problems], w.places.problems.is_empty())
	kit.ok("Echo is awake, the others sleep", _is(w, "echo") == "awake" and _is(w, "street") == "asleep" and _is(w, "west") == "asleep")
	kit.ok("the stove stands in Echo", w.s.spots.stove.at == Vector2(200, -640))
	kit.ok("the crew too", w.guests.any(func(g): return g.KIND == "crew" and g.world.at("belova").distance_to(Vector2(214, -647)) < 3.0))


# ---------------------------------------------------------------- waking and sleeping

func _wakes() -> void:
	var w = _start()
	kit.run(w, 2.0)
	kit.ok("Echo's course began", w.s.course.has("echo.begin") and w.s.goals.size() > 0)
	# in the west, on its head's side, 240 m away
	_bring(w, "p1", Vector2(1350, 700 - 22 - 240))
	kit.run(w, 3.0)
	kit.ok("at 240 m it still sleeps, and Echo does already", _is(w, "street") == "asleep" and _is(w, "echo") == "asleep")
	_bring(w, "p1", Vector2(1350, 700 - 22 - 215))
	kit.run(w, 4.0)
	kit.ok("at 215 m it is awake", _is(w, "street") == "awake")
	kit.ok("with everybody", w.s.infected.size() == kit.street().infected.filter(func(e): return int(e.get("players", 1)) <= 1).size())
	kit.ok("but its story waits", not w.s.course.has("street.begin"))
	_bring(w, "p1", IN_STREET + Vector2(0, -12))
	kit.run(w, 1.0)
	kit.ok("until somebody comes in", w.s.course.has("street.begin") and w.s.course.has("street.entered"))
	var was := _do_things(w, "", "street", IN_STREET, "p1")
	_bring(w, "p1", Vector2(1350, 300))
	kit.run(w, 3.0)
	kit.ok("asleep", _is(w, "street") == "asleep" and w.s.infected.is_empty() and w.s.spots.is_empty())
	print("  what is kept of it: %d bytes" % var_to_bytes(w.s.places.street).size())
	_bring(w, "p1", Vector2(1350, 500))
	kit.run(w, 3.0)
	_as_left(w, was, "street")
	print("  longest steps in ms: ", _times(w))


func _times(w) -> String:
	return ", ".join(w.places.times.keys().map(func(k): return "%s %.1f" % [k, w.places.times[k][1] / 1000.0]))


## Opens, takes, kills and lays down things in a place, and says what it is like then.
func _do_things(w, front: String, _place: String, origin: Vector2, who: String) -> Dictionary:
	var h: Dictionary = w.s.heroes[who]
	w.things.give(w, h, "dressing", 1)
	for d in ["workshop_back", "chemist_door", "no_7_front_door"]:
		if w.s.doors.has(front + d):
			w.doors.swing(w, front + d, true, who)
	w.s.spots[front + "spade_wall"].took[who] = 1
	w.s.spots[front + "truck"].holds = []
	h.spots[front + "truck"] = true
	w.things.lay(w, "dressing", 2, origin + Vector2(3, 20))
	var n := 0
	for i in w.s.infected.values():
		if i.id.begins_with(front) and i.at.distance_to(origin) < 260.0 and n < 6:
			w.infected.hurt(w, i, 1000.0, i.at + Vector2(1, 0), who)
			n += 1
	w.s.boots[front + "truck"] = {"holds": [{"thing": "dressing", "count": 1}, {}, {}, {}, {}, {}], "ours": true}
	kit.run(w, 1.0)
	return _look(w, front, origin)


func _look(w, front: String, origin: Vector2, reach := 300.0) -> Dictionary:
	var out := {"doors": {}, "spots": {}, "things": {}, "infected": {}, "boots": w.s.boots.duplicate(true)}
	out.boots.erase("patrol")
	for id in w.s.doors:
		if w.s.doors[id].at.distance_to(origin) > reach:
			continue
		out.doors[id] = [w.s.doors[id].open, w.s.doors[id].locked, w.s.doors[id].broken, w.body.is_open(id)]
	for id in w.s.spots:
		if w.s.spots[id].at.distance_to(origin) > reach:
			continue
		out.spots[id] = [w.s.spots[id].get("holds", []).duplicate(true), w.s.spots[id].took.duplicate(true)]
	for id in w.s.things:
		if w.s.things[id].at.distance_to(origin) < reach:
			out.things[id] = w.s.things[id].duplicate(true)
	for i in w.s.infected.values():
		out.infected[i.id] = [i.state if i.state in ["dead", "lying"] else "up", i.at, i.health]
	return out


func _as_left(w, was: Dictionary, what: String) -> void:
	kit.ok(what + " is awake again", _is(w, what) == "awake")
	var now := _look(w, "", was.get("origin", IN_STREET))
	kit.ok(what + ": doors as they were left", now.doors == was.doors)
	kit.ok(what + ": spots as they were left", now.spots == was.spots)
	kit.ok(what + ": things as they were left %s %s" % [now.things, was.things], now.things == was.things)
	kit.ok(what + ": boots as they were left", now.boots == was.boots)
	var dead := 0
	var good: bool = now.infected.keys().size() == was.infected.keys().size()
	for id in was.infected:
		if was.infected[id][0] == "dead":
			dead += 1
			good = good and now.infected.has(id) and now.infected[id][0] == "dead" and now.infected[id][1].distance_to(was.infected[id][1]) < 0.01
		else:
			good = good and now.infected.has(id) and now.infected[id][0] == was.infected[id][0] and now.infected[id][2] == was.infected[id][2] and now.infected[id][1].distance_to(was.infected[id][1]) < 60.0
	kit.ok("%s: %d dead lie where they fell, the others are there" % [what, dead], good and dead >= 6)


# ---------------------------------------------------------------- ways

func _ways() -> void:
	var w = _start()
	var body = w.body
	_bring(w, "p1", IN_STREET + Vector2(-60, 0))
	kit.run(w, 3.0)
	var from := Time.get_ticks_usec()
	var far: float = body.way(IN_STREET + Vector2(-44, 30), Vector2(300, -500))
	var took := Time.get_ticks_usec() - from
	kit.ok("from the street over the land: %.0f m, %.1f ms" % [far, took / 1000.0], far < INF and far > 1500.0 and far < 2600.0)
	from = Time.get_ticks_usec()
	far = body.way(Vector2(0, 0), Vector2(0, 300))
	kit.ok("round the river: %.0f m, %.1f ms" % [far, (Time.get_ticks_usec() - from) / 1000.0], far > 1200.0 and far < 1700.0)
	kit.ok("not through a wall of the street", not body.sees(IN_STREET + Vector2(-60, 40), IN_STREET + Vector2(0, 40)) and body.sees(Vector2(0, 0), Vector2(0, 90)))
	# on foot, out of the yard into the open and back
	_bring(w, "p1", IN_STREET + Vector2(0, -12))
	w.wish("p1", {"do": "go", "at": IN_STREET + Vector2(-44, 30), "run": true})
	kit.run(w, 60.0)
	print("  walked to ", w.s.heroes.p1.at - IN_STREET)
	# round a car in the open
	var car: Vector2 = made[1].traffic.cars.patrol.at
	_bring(w, "p1", car + Vector2(20, -6))
	w.body.go("p1", car + Vector2(0, 5), 3.0)
	var through := [false]
	kit.run(w, 12.0, func(): through[0] = through[0] or absf(w.body.where("p1").x - car.x) < 2.2 and absf(w.body.where("p1").y - car.y) < 0.8)
	kit.ok("round a car that stands in the open", w.body.where("p1").distance_to(car + Vector2(0, 5)) < 0.5 and not through[0])


# ---------------------------------------------------------------- the drive

func _drive() -> void:
	var w = _start(2)
	var traffic = made[1].traffic
	kit.run(w, 1.0)
	_bring(w, "p2", IN_STREET + Vector2(0, -12))
	kit.run(w, 3.0)
	var street := _do_things(w, "", "street", IN_STREET, "p2")
	var echo := {}
	_bring(w, "p2", Vector2(303, -629))
	kit.run(w, 3.0)
	w.doors.fall(w, "wire_gap")
	w.things.lay(w, "dressing", 3, Vector2(190, -630))
	_kept_boot(w, "patrol")
	echo = _look(w, "", Vector2(200, -640))
	_bring(w, "p1", Vector2(303, -623.6))
	kit.run(w, 1.0)
	w.wish("p1", {"do": "use", "target": "patrol", "how": "drive"})
	kit.run(w, 4.0)
	w.wish("p2", {"do": "use", "target": "patrol", "how": "in"})
	kit.run(w, 4.0)
	var car = traffic.cars.patrol
	kit.ok("both sit in the car: %s %s" % [w.s.heroes.p1.get("car"), w.s.heroes.p2.get("car")], w.s.heroes.p1.get("car", "") == "patrol")
	car.top = 15.0
	for there in [true, false]:
		var seen := {"nearest": INF, "slow": 0.0, "sum": 0.0, "n": 0, "fast": 0.0, "late": []}
		var goal := Vector2(1292, 851.6) if there else Vector2(320, -629.6)
		w.wish("p1", {"do": "go", "at": goal})
		var had := {}
		for k in 20 * 400:
			if not w.places._jobs.is_empty():
				OS.delay_msec(50)		# as in a game: the other core has as long as the ticks take there
			var from := Time.get_ticks_usec()
			w.body.tick(0.05)
			w.tick(0.05)
			var took := (Time.get_ticks_usec() - from) / 1000.0
			seen.sum += took
			seen.n += 1
			seen.fast = maxf(seen.fast, car.speed)
			if took > seen.slow:
				seen.slow = took
			seen.late.append(took)
			# whoever is new stands so far from the car
			for id in w.s.infected:
				if not had.has(id):
					had[id] = true
					if k > 0:
						seen.nearest = minf(seen.nearest, w.s.infected[id].at.distance_to(car.at))
			if car.at.distance_to(goal) < 8.0 and car.speed < 0.5:
				break
			if car.speed < 0.2 and k % 100 == 99:
				w.wish("p1", {"do": "go", "at": goal})
		seen.late.sort()
		print("  %s: %d s, up to %.1f m/s, a tick %.2f ms, 99 of 100 below %.2f, longest %.1f, nobody new nearer than %.0f m" % ["there" if there else "back", seen.n / 20, seen.fast, seen.sum / seen.n, seen.late[int(seen.n * 0.99)], seen.slow, seen.nearest])
		kit.ok("arrived %s %s %s %s" % [car.at, car.state, car.why, car.mode], car.at.distance_to(goal) < 12.0)
		kit.ok("at 15 m/s", seen.fast > 14.5)
		kit.ok("nobody appears close by", seen.nearest > 150.0)
		kit.ok("no long stop", seen.slow < 16.0)
		kit.run(w, 2.0)
		if there:
			_as_left(w, street, "street")
			kit.ok("Echo sleeps", _is(w, "echo") == "asleep")
		else:
			var now := _look(w, "", Vector2(200, -640))
			kit.ok("Echo as it was left", _is(w, "echo") == "awake" and now.doors == echo.doors and now.things == echo.things and now.spots == echo.spots)
			kit.ok("the boot of the car, too", w.s.boots.patrol.holds[0].get("thing") == "dressing")
	print("  longest steps in ms: ", _times(w))


func _kept_boot(w, car: String) -> void:
	w.s.boots[car] = {"holds": [{"thing": "dressing", "count": 2}, {}, {}, {}, {}, {}, {}, {}], "ours": true}


# ---------------------------------------------------------------- four at four ends

const ENDS := {"p1": ["echo", Vector2(200, -620)], "p2": ["street", Vector2(1350, 688)], "p3": ["west", Vector2(-1488, -1500)], "p4": ["south", Vector2(-1400, 1412)]}


func _four(seed_ := 1) -> Object:
	var w = _start(4, seed_)
	for id in ENDS:
		_bring(w, id, ENDS[id][1])
	kit.run(w, 5.0)
	return w


func _ends() -> void:
	var w = _four()
	for id in ENDS:
		kit.ok(ENDS[id][0] + " is awake", _is(w, ENDS[id][0]) == "awake")
	print("  %d infected, %d spots" % [w.s.infected.size(), w.s.spots.size()])
	var all := []
	kit.run(w, 0.05)
	for k in 1200:
		var from := Time.get_ticks_usec()
		w.body.tick(0.05)
		w.tick(0.05)
		all.append((Time.get_ticks_usec() - from) / 1000.0)
	all.sort()
	print("  a tick with four places awake: %.2f ms in the middle, 99 of 100 below %.2f, longest %.2f" % [all[600], all[1188], all[-1]])
	var was := {}
	for id in ["p2", "p3", "p4"]:
		var front: String = {"p2": "", "p3": "w_", "p4": "s_"}[id]
		var origin: Vector2 = {"p2": IN_STREET, "p3": Vector2(-1500, -1500), "p4": Vector2(-1400, 1400)}[id]
		_do_things(w, front, ENDS[id][0], origin, id)
	was = _look(w, "", Vector2.ZERO, INF)
	# each goes on to the place of the next, so all sleep and wake once
	for id in ENDS:
		_bring(w, id, Vector2(0, -1900) + Vector2(3, 0) * ENDS.keys().find(id))
	kit.run(w, 5.0)
	kit.ok("all sleep", ENDS.values().all(func(e): return _is(w, e[0]) == "asleep"))
	print("  a tick with all asleep: %.2f ms" % _tick(w))
	for id in ENDS:
		_bring(w, id, ENDS[id][1])
	kit.run(w, 6.0)
	var now := _look(w, "", Vector2.ZERO, INF)
	kit.ok("all doors as they were left", _same(now.doors, was.doors))
	kit.ok("all spots as they were left", _same(now.spots, was.spots))
	var dead := func(x): return x.infected.keys().filter(func(i): return x.infected[i][0] == "dead" and x.infected[i][1] is Vector2)
	kit.ok("the same dead: %d" % dead.call(was).size(), _sorted(dead.call(now)) == _sorted(dead.call(was)) and dead.call(was).size() >= 18)
	kit.ok("nobody twice, nobody lost: %d and %d" % [now.infected.size(), was.infected.size()], _sorted(now.infected.keys()) == _sorted(was.infected.keys()))
	print("  longest steps in ms: ", _times(w))


func _same(a: Dictionary, b: Dictionary) -> bool:
	return a.size() == b.size() and a.keys().all(func(k): return b.has(k) and a[k] == b[k])


func _sorted(a: Array) -> Array:
	a = a.duplicate()
	a.sort()
	return a


func _tick(w) -> float:
	var from := Time.get_ticks_usec()
	kit.run(w, 10.0)
	return (Time.get_ticks_usec() - from) / 200000.0


# ---------------------------------------------------------------- a save in the middle

func _saved() -> void:
	var keeping = kit.lib.of("rules/keeping")
	for when in ["four", "one", "waking"]:
		var w = _four() if when == "four" else _start(2)
		if when == "four":
			_do_things(w, "w_", "west", Vector2(-1500, -1500), "p3")
		else:
			_bring(w, "p2", IN_STREET + Vector2(0, -12))
			kit.run(w, 3.0)
			_do_things(w, "", "street", IN_STREET, "p2")
			_bring(w, "p2", Vector2(1350, 300))
			kit.run(w, 3.0)
			if when == "waking":
				_bring(w, "p2", Vector2(1350, 500))
				for k in 200:
					w.body.tick(0.05)
					w.tick(0.05)
					if _is(w, "street") == "waking" and w.s.places.street.n > 5:
						break
				kit.ok("in the middle of waking", _is(w, "street") == "waking" and w.s.places.street.n > 5)
		var from := Time.get_ticks_usec()
		var d: Dictionary = keeping.save(w)
		var a := Time.get_ticks_usec()
		var text: String = keeping.to_text(d)
		var b := Time.get_ticks_usec()
		print("  %s: %d kB, %.1f ms to gather, %.1f ms to write; %d bytes plain" % [when, text.length() / 1024, (a - from) / 1000.0, (b - a) / 1000.0, var_to_bytes(d).size()])
		var w1 = w
		var made1 := made
		made = []
		var w2 = _start(4 if when == "four" else 2, 9)
		from = Time.get_ticks_usec()
		var no: String = keeping.load_state(w2, keeping.from_text(text))
		print("    taken in %.0f ms %s" % [(Time.get_ticks_usec() - from) / 1000.0, no])
		kit.ok("%s: taken %s" % [when, no], no == "")
		var made2 := made
		if no == "":
			for id in w1.s.places:
				kit.ok("%s: %s is %s" % [when, id, _is(w1, id)], _is(w2, id) == _is(w1, id))
			var keep = kit.lib.of("rules/keep").new()
			for k in 300:
				for o in [w1, w2]:
					if k == 40:
						o.wish("p1", {"do": "go", "at": o.s.heroes.p1.at + Vector2(6, 3)})
						o.wish("p2", {"do": "go", "at": o.s.heroes.p2.at + Vector2(2, 9), "run": true})
					o.body.tick(0.05)
					o.tick(0.05)
				if k % 20 == 0 or k < 3:
					var x := _differs(keep.plainly(keeping.save(w2)), keep.plainly(keeping.save(w1)), "")
					if x != "":
						kit.ok("%s: the same tick by tick, but at %d %s" % [when, k, x], false)
						break
			kit.ok("%s: played on" % when, true)
		# damaged ones are refused, or play on
		if when == "one":
			_damaged(keeping, text)
		for all in [made1, made2]:
			made = all
			_close()


func _damaged(keeping, text: String) -> void:
	var refused := 0
	for x in [["n", 7], ["is", "gone"], ["infected", {"nobody": {"at": "here"}}], ["infected", {"alley_1": {"state": "hunt"}}], ["things", {"x": {"thing": "no such thing", "count": 1, "at": Vector2.ZERO}}],
			["strays", ["nobody"]], ["full", {"x": {"id": "x"}}], ["left", "now"], ["knew", {"p1": 3}], ["doors", 4]]:
		var d: Dictionary = keeping.from_text(text)
		d.now.places.street[x[0]] = x[1]
		var made3: Array = kit.scene_with_all("far_try", 2, 3)
		var no: String = keeping.load_state(made3[0], d)
		if no != "":
			refused += 1
		else:
			_bring(made3[0], "p2", Vector2(1350, 500))
			kit.run(made3[0], 5.0)
		for i in range(made3.size() - 1, 0, -1):
			if made3[i] != null:
				made3[i].close()
	kit.ok("%d of 10 damaged ones are refused" % refused, refused == 10)


func _differs(a, b, path: String) -> String:
	if a is Dictionary and b is Dictionary:
		for k in b:
			if not a.has(k):
				return "%s.%s is missing" % [path, k]
			var x := _differs(a[k], b[k], "%s.%s" % [path, k])
			if x != "":
				return x
		return "" if a.size() == b.size() else "%s: %s" % [path, a.keys().filter(func(k): return not b.has(k))]
	if a is Array and b is Array:
		if a.size() != b.size():
			return "%s: %d and %d" % [path, a.size(), b.size()]
		for i in a.size():
			var x := _differs(a[i], b[i], "%s[%d]" % [path, i])
			if x != "":
				return x
		return ""
	return "" if typeof(a) == typeof(b) and a == b or a is float and b is float and is_nan(a) and is_nan(b) else "%s: %s and %s" % [path, str(a).left(80), str(b).left(80)]


# ---------------------------------------------------------------- everybody falls elsewhere

func _fallen() -> void:
	var w = _start(1)
	kit.run(w, 4.0)
	kit.ok("the stove of Echo kept a copy", w.s.stove == "stove" and w.saved.places.echo.is == "awake")
	_bring(w, "p1", IN_STREET + Vector2(0, -12))
	kit.run(w, 4.0)
	_do_things(w, "", "street", IN_STREET, "p1")
	var from := Time.get_ticks_usec()
	w.safe.back(w)
	print("  put back in %.0f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
	kit.ok("Echo is there, the street sleeps untouched", _is(w, "echo") == "awake" and _is(w, "street") == "asleep" and not w.s.places.street.has("known") and w.s.spots.has("stove") and w.s.infected.is_empty())
	kit.run(w, 3.0)
	kit.ok("and it goes on", w.s.heroes.p1.at.distance_to(Vector2(200, -640)) < 60.0 and w.body.is_free(w.s.heroes.p1.at))


# ---------------------------------------------------------------- with a friend, over a made-up line

func _friends() -> void:
	var g = load("res://dev/tests/group.gd").new()
	g.whole = true
	kit.ok("a friend gets in", g.setup(kit, kit.lib.json("data/scenes/far_try"), ["driver", "medic"], 1, {"delay": 0.05}))
	var wire = g.host._wire_scene
	var given := {}
	var looked := 0
	var wrong := 0
	for k in 400:
		if k == 60:
			_bring(g.w, "p2", IN_STREET + Vector2(0, 40))
		if k % 40 == 0:
			g.guests[0].wish("", {"do": "look", "at": [1350 + randf_range(-8, 8), 740 + randf_range(-10, 40)]})
		g.step()
		if not g.w.places._jobs.is_empty():
			OS.delay_msec(20)
		for n in g.host.seats[1].sent:
			given[n] = g.host.seats[1].sent[n]
		if given.has(g.guests[0]._last):
			looked += 1
			wrong += int(not wire.same(given[g.guests[0]._last], g.guests[0]._newest))
	kit.ok("both places are awake", _is(g.w, "echo") == "awake" and _is(g.w, "street") == "awake")
	kit.ok("the friend gets the same view (%d looks, %d wrong)" % [looked, wrong], looked > 300 and wrong == 0)
	var at = g.guests[0].view("").me.at
	kit.ok("and is in the street in it: %s" % [at], Vector2(at[0], at[1]).distance_to(IN_STREET) < 120.0)
	var own = kit.lib.of("body_yard/ground").new()		# what a friend's own steps go by
	own.setup(kit.lib.json("data/scenes/far_try"))
	var town = kit.lib.of("body_yard/towns").new()
	root.add_child(town)
	town.setup(kit.lib, kit.lib.json("data/scenes/far_try"), false)
	town.all_at_once(Vector2(200, -640))
	town.lead(own)
	town.focus = IN_STREET
	for k in 3000:
		town.frame(0.02, 0.0, null)
		if own.far._all.has("street") and not own.far._all.has("echo"):
			break
		OS.delay_msec(2)
	kit.ok("the friend's own ground follows the picture: %s" % [own.far._all.keys()], own.far._all.keys() == ["street"])
	var walls := 0
	var other := 0
	for k in 3000:
		var p: Vector2 = IN_STREET + Vector2(randf_range(-40, 40), randf_range(-60, 60))
		walls += int(not g.w.body.is_free(p))
		other += int(own.is_free(p) != g.w.body.is_free(p))
	kit.ok("and has the host's walls (%d in them, %d other)" % [walls, other], walls > 100 and other == 0)
	town.free()
	print("  bytes of the friend's views in 20 s: ", g.host.told if "told" in g.host else "")
	kit.lib.of("rules/guests").close(g.parts)
	g.let_go()
