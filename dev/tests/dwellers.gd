extends SceneTree
## Who lives in the houses of the large land (rules/dwellers.gd): at home as their block wakes, the same ones each time, hiding and
## running to neighbours, and gone for good once they are.
##   godot --headless --path . --script dev/tests/dwellers.gd

var kit
var w
var town


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_all.call_deferred()


func _put(at: Vector2) -> void:
	for id in w.s.heroes:
		var h: Dictionary = w.s.heroes[id]
		w.body.take(id)
		w.body.put(id, "hero", at, 0.0, {"role": h.role})
		h.at = at
		h.from = at
		h.health = 100.0


func _at_home() -> Array:
	return town.people.all.filter(func(p): return town.dwellers.homes.has(p.home))


func _names() -> Array:
	var out := _at_home().map(func(p): return [p.id, p.look])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


func _all() -> void:
	var made: Array = kit.scene_with_all("map_2", 2, 1)
	w = made[0]
	town = made[1]
	if OS.get_environment("NONE") != "":
		town.dwellers._d.most = 0
	# the middle of the Old Town
	var block := ""
	var most := 0
	for e in w.scene.land.places:
		if e.get("city", "") == "ostrel":
			var n: int = town.dwellers._plots("ostrel", e.id).filter(func(p): return p.quarter == "upper_town" and town.dwellers._lives(p) > 0).size()
			if n > most:
				most = n
				block = e.id
	var r: Rect2 = w.places._rects[block]
	var spot: Vector2 = r.get_center()
	for i in 200:
		var at := r.position + Vector2(fposmod(i * 7.3, r.size.x), fposmod(i * 3.1, r.size.y))
		if w.body.is_inside(at) == "" and w.body.is_free(at) and at.distance_to(r.get_center()) < 40.0:
			spot = at
			break
	_put(spot)
	kit.run(w, 12.0)
	var first := _names()
	var where := {}
	for p in _at_home():
		where[p.id] = p.at
	kit.ok("%d people are at home in %d homes around %s" % [first.size(), town.dwellers.homes.size(), spot.round()], first.size() > 20)
	var off := _at_home().filter(func(p): return p.mood < 2 and not town.dwellers.homes[p.home].house.grow(6.0).has_point(p.at))
	kit.ok("everybody is in their own house or its yard: %s" % [off.slice(0, 3).map(func(p): return [p.id, p.at, p.plan])], off.is_empty())
	var least := 99.0
	for a in _at_home():
		for b in _at_home():
			if a.id < b.id:
				least = minf(least, a.at.distance_to(b.at))
	kit.ok("nobody stands in somebody else: %.2f m" % least, least > 0.3)
	var took := []
	for i in 600:
		w.body.tick(0.05)
		var t := Time.get_ticks_usec()
		w.tick(0.05)
		took.append((Time.get_ticks_usec() - t) / 1000.0)
		if i % 20 == 0:
			for h in w.s.heroes.values():
				h.health = 100.0
	if OS.get_environment("NONE") != "":
		took.sort()
		print("  a tick without them: %.2f ms in the middle, %.2f one in a hundred, %.2f at worst" % [took[300], took[594], took[599]])
		quit()
		return
	took.sort()
	print("  a tick with them: %.2f ms in the middle, %.2f one in a hundred, %.2f at worst" % [took[300], took[594], took[599]])
	var moved := _at_home().filter(func(p): return where.has(p.id) and where[p.id].distance_to(p.at) > 0.8).size()
	kit.ok("in half a minute %d of %d have gone about their rooms" % [moved, first.size()], moved > first.size() / 5)
	print("  moods: %s, still there %d" % [[0, 1, 2, 3].map(func(m): return _at_home().filter(func(p): return p.mood == m).size()), _at_home().size()])

	# one of them comes in
	var victim = null
	for p in _at_home():
		if p.state == "up" and p.mood < 2 and town.dwellers.homes[p.home].who.size() > 1 and p.at.distance_to(spot) < 70.0:
			victim = p
			break
	var home: String = victim.home
	var h: Dictionary = town.dwellers.homes[home]
	var there: Array = h.who.duplicate()
	# in the same room, where they see it
	var into := Vector2.INF
	for k in 24:
		var at: Vector2 = victim.at + Vector2.from_angle(k * TAU / 24.0) * (1.4 + 0.2 * (k % 5))
		if w.body.is_free(at) and w.body.sees(victim.at, at) and h.house.has_point(at):
			into = at
			break
	w.infected.wake(w, w.infected.add(w, {"id": "comes_in", "at": [into.x, into.y], "facing": 0.0}))
	for k in 7:
		kit.run(w, 2.0)
	var fate := there.map(func(id): return [id, town.people.by_id[id].state, town.people.by_id[id].plan, town.people.by_id[id].home] if town.people.by_id.has(id) else [id, "gone"])
	kit.ok("somebody breaks in, and nobody stands about there any more: %s" % [fate], fate.all(func(f): return f[1] != "up" or f[2] != "day"))

	# and into six more, by the front door
	var ran := {}
	var broken := 0
	for id in town.dwellers.homes.keys():
		var o: Dictionary = town.dwellers.homes[id]
		if broken >= 6 or id == home or o.who.is_empty() or o.doors.is_empty() or o.house.get_center().distance_to(spot) > 60.0 or town.dwellers.homes.values().filter(func(x): return x.house == o.house).size() > 1:
			continue
		broken += 1
		for one in o.who:
			ran[one] = id
		var d = w.s.doors[o.doors[0]]
		var i: Dictionary = w.infected.add(w, {"id": "breaks_%d" % broken, "at": [d.at.x, d.at.y], "facing": 0.0})
		w.doors.swing(w, o.doors[0], true, i.id, false)
		w.infected.wake(w, i)
		i.place = o.stands[0]
		i.last = o.stands[0]
	var opened := {}
	for k in 500:
		w.body.tick(0.05)
		w.tick(0.05)
		for door in town.dwellers._swung:
			opened[door] = true
	var ends := {"with neighbours": 0, "on the way": 0, "caught": 0, "hiding at home": 0, "elsewhere": 0}
	for one in ran:
		var p = town.people.by_id.get(one)
		if p == null or p.state in ["held", "down"]:
			ends["caught"] += 1
		elif p.home != ran[one] and town.dwellers.homes.has(p.home):
			if OS.get_environment("SAY") != "":
				print("  ", one, " ", p.at, " to ", p.home, " ", p.goal, " goes ", p.goes, " plan ", p.plan, " still ", p.still, " from ", town.dwellers.homes[ran[one]].house, " doors ", town.dwellers.homes[ran[one]].doors.map(func(d): return [d, w.s.doors[d].open, w.s.doors[d].at]))
			ends["with neighbours" if town.dwellers.homes[p.home].house.grow(0.5).has_point(p.at) else "on the way"] += 1
		elif town.dwellers.homes.has(p.home) and town.dwellers.homes[p.home].house.grow(0.5).has_point(p.at):
			ends["hiding at home"] += 1
		else:
			ends["elsewhere"] += 1
	kit.ok("%d houses broken into, %d people: %s, %d doors opened by them" % [broken, ran.size(), ends, opened.size()], ends["with neighbours"] > 0 and opened.size() > 0)
	print("  %d houses broken into, %d people: %s, %d doors opened by them, %d still open" % [broken, ran.size(), ends, opened.size(), town.dwellers._swung.size()])

	# away and back
	var dead: String = victim.id
	if town.people.by_id.has(dead) and victim.state != "down":
		town.people._fall(victim, false)
	kit.run(w, 0.5)
	_put(spot + Vector2(-700, 300))
	kit.run(w, 6.0)
	kit.ok("far away they are gone from the list: %d left, %d kept as lost" % [_at_home().filter(func(p): return p.at.distance_to(spot) < 100.0).size(), town.dwellers.gone.size()], _at_home().filter(func(p): return p.at.distance_to(spot) < 100.0).is_empty() and town.dwellers.gone.has(dead))
	_put(spot)
	kit.run(w, 12.0)
	var again := _names()
	var lost: Array = town.dwellers.gone.keys()
	print("  missing: %s" % [first.filter(func(x): return not again.has(x) and not lost.has(x[0])).map(func(x): return [x[0], town.people.by_id.has(x[0])]).slice(0, 6)])
	print("  new: %s, blocks %d, waits %d" % [again.filter(func(x): return not first.has(x)).map(func(x): return [x, first.filter(func(y): return y[0] == x[0])]).slice(0, 3), town.dwellers._blocks.size(), town.dwellers._waits.size()])
	kit.ok("back again the same ones are at home, without who was lost: %d and %d" % [first.size(), again.size()], again.all(func(x): return first.has(x)) and first.all(func(x): return again.has(x) or lost.has(x[0])) and not town.people.by_id.has(dead))

	# a save in the middle
	var s: Dictionary = town.save()
	kit.ok("their save is whole: %s" % [town.unfit(s, w.s)], town.unfit(s, w.s) == "")
	print("  a save of them: %d KB" % (var_to_bytes(s.dwellers).size() / 1024))
	var old: Dictionary = s.duplicate(true)
	old.erase("dwellers")
	old.copy.erase("dwellers")
	kit.ok("a save from before opens, too: %s" % [town.unfit(old, w.s)], town.unfit(old, w.s) == "")
	var bad: Dictionary = s.duplicate(true)
	bad.dwellers.homes[bad.dwellers.homes.keys()[0]].hide = "here"
	kit.ok("a damaged one doesn't", town.unfit(bad, w.s) != "")
	bad = s.duplicate(true)
	bad.dwellers.homes[bad.dwellers.homes.keys()[0]].house = Rect2(NAN, 0, 5, 5)
	kit.ok("nor one with a house nowhere", town.unfit(bad, w.s) != "")

	# the whole game, saved in the middle of somebody's flight and gone on with in another program
	var keeping = kit.lib.of("rules/keeping")
	for h2 in w.s.heroes.values():
		h2.health = 100.0
	var one = town.dwellers.homes.keys().filter(func(x): return town.dwellers.homes[x].who.size() > 1 and town.dwellers.homes[x].doors.size() > 0 and x != home)[3]
	var runner = town.people.by_id[town.dwellers.homes[one].who[0]]
	w.infected.wake(w, w.infected.add(w, {"id": "chases", "at": [runner.at.x + 1.8, runner.at.y], "facing": 0.0}))
	kit.run(w, 1.5)
	var t0 := Time.get_ticks_msec()
	var text: String = keeping.to_text(keeping.save(w))
	print("  the whole save: %d KB in %d ms" % [text.length() / 1024, Time.get_ticks_msec() - t0])
	var there2: Array = kit.scene_with_all("map_2", 2, 9)
	var w2 = there2[0]
	var town2 = there2[1]
	var no: String = keeping.load_state(w2, keeping.from_text(text))
	kit.ok("it opens: %s" % no, no == "")
	var here: Array = town.people.all.map(func(p): return [p.id, p.at, p.home, p.look, p.plan])
	var also: Array = town2.people.all.map(func(p): return [p.id, p.at, p.home, p.look, p.plan])
	here.sort()
	also.sort()
	kit.ok("everybody is where they were: %d and %d" % [here.size(), also.size()], str(here) == str(also))
	kit.ok("and the same homes, blocks and lost ones", town2.dwellers.homes.keys() == town.dwellers.homes.keys() and town2.dwellers.gone == town.dwellers.gone and str(town2.dwellers._blocks) == str(town.dwellers._blocks))
	kit.run(w2, 5.0)
	kit.ok("it goes on: %d at home" % town2.dwellers.homes.size(), town2.dwellers.homes.size() == town.dwellers.homes.size())

	# back at the last stove
	var before: int = town2.dwellers.gone.size()
	town2._copy = town2._copy_now()
	var well := []           # who was up then; somebody may have been caught before
	for x in town2.dwellers.homes.values().slice(0, 4):
		well.append_array(x.who.filter(func(id): return town2.people.by_id.has(id) and town2.people.by_id[id].state == "up"))
	for x in town2.dwellers.homes.values().slice(0, 4):
		for id in x.who.duplicate():
			if town2.people.by_id.has(id):
				town2.people._fall(town2.people.by_id[id], false)
	kit.run(w2, 1.0)
	var fell := well.filter(func(id): return not town2.people.by_id.has(id) or town2.people.by_id[id].state == "down").size()
	town2._back()
	kit.ok("back at the last stove %d who fell since are up again: %d and %d lost" % [fell, before, town2.dwellers.gone.size()], fell > 3 and town2.dwellers.gone.size() == before and well.all(func(id): return town2.people.by_id.has(id) and town2.people.by_id[id].state == "up"))
	kit.done(self)
