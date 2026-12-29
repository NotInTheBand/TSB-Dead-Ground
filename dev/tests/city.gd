extends SceneTree
## A city out of blocks that wake and sleep: ways through it, a drive and a walk, and what they cost.
##   godot --headless --path . --script dev/tests/city.gd [-- houses | inside | ways | walk]

const PARTS := ["houses", "inside", "ways", "walk"]
var kit
var land: Dictionary


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	land = kit.lib.json_kept("data/land/ostrel")
	var only := OS.get_cmdline_user_args()
	for part in PARTS:
		if only.is_empty() or part in only:
			print(part)
			call("_" + part)
	kit.done(self)


static func scene(at: Array, more := {}) -> Dictionary:
	var s := {"id": "city_try", "name": "City", "size": [-600, 600, 800, 1900], "light": {"night": true, "hour": 17.5, "dark": 0.45},
		"start": [[at[0], at[1], 0.0], [at[0] + 1.5, at[1], 0.0], [at[0], at[1] + 1.5, 0.0], [at[0] + 1.5, at[1] + 1.5, 0.0]],
		"land": {"places": [], "cities": [{"id": "ostrel"}]}, "ground": [], "infected": [], "tide": {"budget": 0}, "course": [], "places": {}}
	s.merge(more, true)
	return s


func _world(at: Array, more := {}):
	var s := scene(at, more)
	var body = kit.lib.of("body_yard/ground").new()
	body.setup(s)
	var w = kit.lib.of("rules/world").new()
	w.setup(kit.lib, body, s, [{"id": "p1", "name": "Player 1", "role": "driver"}], 1)
	return w


## Each turn of each plan is the same house: as many doors and walls, all within its ground.
func _houses() -> void:
	var plots = kit.lib.of("rules/plots")
	var plans: Dictionary = kit.lib.json_kept("data/plans")
	var wrong := []
	for id in plans:
		for q in 4:
			for m in [false, true]:
				var plot := {"id": "x", "plan": id, "at": [100, 200], "turn": q, "mirror": m, "number": 5, "lost": 0.5}
				var h: Dictionary = plots.house(kit.lib, plot)
				var r: Rect2 = plots.rect_of(plans[id], plot).grow(0.02)
				for l in ["walls", "windows", "doors"]:
					for e in h[l]:
						if not r.has_point(Vector2(e.from[0], e.from[1])) or not r.has_point(Vector2(e.to[0], e.to[1])):
							wrong.append("%s %d %s: %s" % [id, q, l, e])
				for e in h.props + h.spots:
					if not r.has_point(Vector2(e.at[0], e.at[1])):
						wrong.append("%s %d: %s" % [id, q, e.id])
	# how long people have been gone: the same each time, later the further south, and each age has its picture
	var part := {}
	for lost in [0.0, 0.5, 1.0]:
		part[lost] = {"lived": 0, "looted": 0, "snowed": 0}
		for n in 400:
			part[lost][plots.age({"number": n * 7919, "lost": lost})] += 1
	kit.ok("later the further south %s" % [part.values().map(func(x): return x.values())], part[0.0].lived > 330 and part[0.0].snowed == 0 and part[1.0].lived == 0 and part[1.0].snowed > part[0.5].snowed and part[0.5].snowed > 0 and part[0.5].lived > 0)
	var about: Dictionary = kit.lib.json("art/things_3d/things")
	var bare := []
	for id in ["cottage", "log_house", "house", "town_house", "flats", "shop", "garage", "workshop", "barn", "office"]:
		var half := Vector2(plans[id].size[0], plans[id].size[1]) * 0.5
		var lamp: Array = about.left_burning.get(id, [0, 0, 0])
		if absf(lamp[0]) > half.x or absf(lamp[2]) > half.y:
			bare.append(id + " lamp")
		for age in ["lived", "looted", "snowed"]:
			if not FileAccess.file_exists("res://dead_ground/art/things_3d/%s.glb.gz" % about.rooms.get(id + "_" + age, "none")):
				bare.append(id + " " + age)
	for id in plans:		# the rare ones have one age, which stands for the others
		if id != "boarded" and kit.lib.of("body_yard/things").of(kit.lib).age_near(id, "lived") == "":
			bare.append(id)
	kit.ok("every house has its three ages %s" % [bare], bare.is_empty())
	bare = []
	for kind in about.kinds:
		var m = about.kinds[kind].get("model", [])
		if about.kinds[kind].get("put", "") == "given":		# the models stand with their places
			m = about.kinds[kind].places.map(func(x): return x[0])
		for one in m if m is Array else [m]:
			if not FileAccess.file_exists("res://dead_ground/art/things_3d/%s.glb.gz" % one):
				bare.append(kind + " " + one)
	kit.ok("every kind of thing has its model %s" % [bare], bare.is_empty())
	kit.ok("every plan can be turned: %s" % [wrong.slice(0, 3)], wrong.is_empty())
	var known: Dictionary = kit.lib.json("data/things")
	known.merge(kit.lib.json("data/weapons"))
	var things := {}
	for t in kit.lib.json_kept("data/finds").tables.values():
		for k in t.things:
			if not known.has(k):
				things[k] = true
	# these come with the recruits; until then they are left out of the houses
	kit.ok("everything to find exists: %s" % [things.keys()], things.keys().all(func(k): return k in ["rifle_rounds", "belt", "plate"]))
	var rounds := []         # what 3,000 cupboards of a barracks hold, by how long ago it was lost
	var strange := false
	for lost in [0.0, 0.33, 0.67, 1.0]:
		var sum := 0
		for n in 3000:
			for x in plots.finds(kit.lib, "armoury", lost, n * 31):
				strange = strange or not known.has(x.thing)
				if x.thing in ["pistol_rounds", "rifle_rounds", "belt"]:
					sum += x.count
		rounds.append(sum)
	kit.ok("nothing that isn't there is found", not strange)
	kit.ok("hardly a round at the bottom: %s" % [rounds], rounds[2] < rounds[0] / 2 and rounds[3] < rounds[0] / 8 and rounds[2] < rounds[1] / 2)
	kit.ok("the same number, the same things", str(plots.finds(kit.lib, "office", 0.5, 77)) == str(plots.finds(kit.lib, "office", 0.5, 77)))
	_streets(plots, plans)
	var ids := {}
	var twice := []
	for p in land.plots + land.props + land.blocks:
		if ids.has(p.id):
			twice.append(p.id)
		ids[p.id] = true
	kit.ok("no name twice: %s" % [twice.slice(0, 5)], twice.is_empty())


## The lines along which a crowd walks (dev/make_crowd.py) run clear of every house, car and fence, over their whole width.
func _streets(plots, plans: Dictionary) -> void:
	var solid := {}
	for city in ["ostrel", "studyonsk", "country"]:
		var land: Dictionary = kit.lib.json("data/land/" + city)
		var all: Array = land.plots.map(func(p): return plots.rect_of(plans[p.plan], p))
		for p in land.props:
			if p.blocks != "none" and not p.has("turn"):
				all.append(Rect2(p.at[0] - p.size[0] * 0.5, p.at[1] - p.size[1] * 0.5, p.size[0], p.size[1]))
		for f in land.fences:
			all.append(Rect2(Vector2(f.from[0], f.from[1]), Vector2(f.to[0] - f.from[0], f.to[1] - f.from[1])).abs())
		for r in all:
			for x in range(floori(r.position.x / 20.0), floori(r.end.x / 20.0) + 1):
				for z in range(floori(r.position.y / 20.0), floori(r.end.y / 20.0) + 1):
					var k := Vector2i(x, z)
					if not solid.has(k):
						solid[k] = []
					solid[k].append(r)
	var hits := []
	var count := 0
	for e in kit.lib.json("data/scenes/map_2").crowd:
		count += int(e.count)
		for i in e.along.size() - 1:
			var a := Vector2(e.along[i][0], e.along[i][1])
			var b := Vector2(e.along[i + 1][0], e.along[i + 1][1])
			var side: Vector2 = (b - a).normalized().orthogonal() * float(e.wide) * 0.5
			for n in ceili(a.distance_to(b)) + 1:
				for off in [-1.0, -0.5, 0.0, 0.5, 1.0]:
					var p: Vector2 = a.move_toward(b, n) + side * off
					if solid.get(Vector2i((p / 20.0).floor()), []).any(func(r): return r.has_point(p)):
						hits.append([e.id, p])
	kit.ok("%d walk in the streets, none through a house or a car: %s" % [count, hits.slice(0, 3)], hits.is_empty() and count > 1000)


## From the street into every room and to everything that can be searched or gone through, in each plan.
func _inside() -> void:
	var plots = kit.lib.of("rules/plots")
	var plans: Dictionary = kit.lib.json_kept("data/plans")
	var wrong := []
	var tried := 0
	for id in plans:
		if not plans[id].enter:
			continue
		for q in 2:
			var part := {"plots": [{"id": "x", "plan": id, "at": [0, 0], "turn": q, "number": 5, "lost": 0.5}], "fences": [], "props": [], "streets": [], "blocks": []}
			var one = kit.lib.of("body_yard/ground").new()
			var scene: Dictionary = plots.cut(kit.lib, part, Rect2(-50, -50, 100, 100), {"id": "one", "size": [-50, -50, 50, 50]})
			one.setup(scene)
			for x in scene.doors:
				one.door(x.id, true)
			var from := Vector2(45, 45)
			var to := {}
			for x in scene.spots:
				to["spot " + x.id] = [Vector2(x.at[0], x.at[1]), 1.6]
			for x in scene.doors:
				to["door " + x.id] = [(Vector2(x.from[0], x.from[1]) + Vector2(x.to[0], x.to[1])) / 2.0, 1.2]
			for x in plans[id].rooms:
				var c: Vector2 = plots.turned(Vector2(x.rect[0] + x.rect[2] / 2.0, x.rect[1] + x.rect[3] / 2.0), q, false)
				to["room " + x.id] = [c, minf(x.rect[2], x.rect[3]) / 2.0 - 0.3]
			for n in to:
				tried += 1
				var there := false
				for ring in 8:
					for k in 16:
						var at: Vector2 = to[n][0] + Vector2.from_angle(k * TAU / 16.0) * to[n][1] * ring / 7.0
						if not there and one.is_free(at) and one.way(from, at) < 300.0:
							there = true
				if not there:
					wrong.append("%s, turn %d: %s" % [id, q, n])
	kit.ok("everything inside of %d plans can be reached, %d places: %s" % [plans.size(), tried, wrong], wrong.is_empty())


## Ways from block to block, beside those on one ground in one piece.
func _ways() -> void:
	var w = _world([0, 925])
	kit.ok("nothing is wrong with the land: %s" % [w.places.problems.slice(0, 3)], w.places.problems.is_empty())
	print("  awake: %d blocks, %d doors, %d places to search, %d joints" % [w.s.places.values().filter(func(p): return p.is == "awake").size(), w.s.doors.size(), w.s.spots.size(), w.body.far._joints.size()])
	print("  ", w.places.times)
	var one = kit.lib.of("body_yard/ground").new()
	one.setup(kit.lib.of("rules/plots").cut(kit.lib, land, Rect2(-150, 775, 300, 300), {"id": "one"}))
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var none := 0
	var long := []
	var worst := 0
	var sum := 0
	var bad := []
	var tries := 0
	while tries < 150:
		var a := Vector2(dice.randf_range(-100, 100), dice.randf_range(825, 1020))
		var b := Vector2(dice.randf_range(-100, 100), dice.randf_range(825, 1020))
		if not (one.is_free(a) and one.is_free(b) and w.body.is_free(a) and w.body.is_free(b)) or one._piece(a) != one._piece(b):
			continue
		var l: float = one.way(a, b)
		if l == INF:
			continue
		tries += 1
		var t := Time.get_ticks_usec()
		var path: PackedVector2Array = w.body._path(a, b)
		t = Time.get_ticks_usec() - t
		sum += t
		worst = maxi(worst, t)
		if path.is_empty() or path[-1].distance_to(b) > 1.5:
			none += 1
			bad.append([a, b])
			continue
		long.append(w.body.way(a, b) / l)
	long.sort()
	print("  %d ways: longer than on one ground by %.2f in the middle, %.2f for one in ten, %.2f at most. %.2f ms each, %.1f at worst" % [tries, long[long.size() / 2], long[long.size() * 9 / 10], long[-1], sum / 1000.0 / tries, worst / 1000.0])
	kit.ok("a way everywhere: %d missing %s" % [none, bad.slice(0, 2)], none == 0)
	kit.ok("hardly longer", long[long.size() * 9 / 10] < 1.25)
	# sight across borders is that of one ground
	var other := 0
	for k in 3000:
		var a := Vector2(dice.randf_range(-100, 100), dice.randf_range(825, 1020))
		var b := a + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(3, 45)
		if one.sees(a, b) != w.body.sees(a, b) and Rect2(-120, 805, 240, 240).has_point(b):
			other += 1
	kit.ok("sight across the borders is the same: %d of 3000 differ" % other, other <= 3)


## On foot for 260 m through the city: everything wakes ahead and sleeps behind.
func _walk() -> void:
	var w = _world([-124, 812])
	var goal := Vector2(40.6, 931)
	var at: Vector2 = w.s.heroes.p1.at
	w.places.times = {}
	var ticks := []
	w.wish("p1", {"do": "go", "at": goal})
	var turn := 0
	while w.body.where("p1").distance_to(goal) > 2.0 and turn < 3500:
		var t := Time.get_ticks_usec()
		w.body.tick(0.05)
		var t2 := Time.get_ticks_usec()
		w.tick(0.05)
		ticks.append([Time.get_ticks_usec() - t, t2 - t, turn])
		if turn % 100 == 99 and not w.body.is_going("p1"):
			w.wish("p1", {"do": "go", "at": goal})
		turn += 1
		if not w.places._jobs.is_empty():
			OS.delay_msec(50)		# as in a game: the other cores have as long as the ticks take there
	kit.ok("walked %.0f m as the crow flies in %.0f s" % [at.distance_to(goal), turn * 0.05], w.body.where("p1").distance_to(goal) < 2.5)
	ticks.sort_custom(func(a, b): return a[0] < b[0])
	print("  a tick: %.2f ms in the middle, %.2f for one in a hundred, %.1f at worst" % [ticks[ticks.size() / 2][0] / 1000.0, ticks[ticks.size() * 99 / 100][0] / 1000.0, ticks[-1][0] / 1000.0])
	for k in w.places.times:
		print("  %-16s %4d times, %.1f ms at most" % [k, w.places.times[k][0], w.places.times[k][1] / 1000.0])
	kit.ok("those far away sleep again", w.s.places.values().filter(func(p): return p.is != "asleep").size() < 40)
