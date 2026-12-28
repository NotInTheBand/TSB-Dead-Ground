extends SceneTree
## The place itself: walls, doors, ways, sight, and that a person can get everywhere they have to.

var good := 0
var bad := 0


func ok(what: String, yes: bool) -> void:
	if yes:
		good += 1
	else:
		bad += 1
		print("NOT OK  ", what)


func _init() -> void:
	var lib = load("res://dead_ground/lib.gd").new()
	var scene: Dictionary = lib.json("data/scenes/cooper_street")
	var g = lib.of("body_yard/ground").new()
	var t := Time.get_ticks_usec()
	g.setup(scene)
	print("setup %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var start := Vector2(0, -13)
	ok("starts stand free", scene.start.all(func(s): return g.is_free(Vector2(s[0], s[1]))))
	ok("shut gate, no way", g.way(start, Vector2(0, 30)) == INF)
	g.door("yard_gate", true)
	var w: float = g.way(start, Vector2(0, 30))
	ok("open gate, a way (%.1f)" % w, w > 42.0 and w < 50.0)
	for d in scene.doors:
		g.door(d.id, not d.has("stays"))
	for s in scene.spots:
		var at := Vector2(s.at[0], s.at[1])
		var n: Vector2 = g.nearest(start, at)
		ok("spot %s can be reached (%.2f m)" % [s.id, n.distance_to(at)], n.distance_to(at) < 1.5)
	for i in scene.infected:
		var at := Vector2(i.at[0], i.at[1])
		ok("%s stands free" % i.id, g.is_free(at) and g.way(start, at) < INF)
	for p in [Vector2(44, 0), Vector2(-44, 100), Vector2(0, -20), Vector2(44, 150), Vector2(-20, 210), Vector2(16, 45)]:
		ok("nobody gets out to %s" % p, g.way(start, p) == INF)
	t = Time.get_ticks_usec()
	for k in 20:
		g.way(start, Vector2(0, 196))
	print("way through the whole town %.2f ms" % ((Time.get_ticks_usec() - t) / 20000.0))
	# sight
	g.door("no_7_front_door", false)
	ok("a shut door hides", not g.sees(Vector2(-4, 80), Vector2(-12, 80)))
	g.door("no_7_front_door", true)
	ok("an open door doesn't", g.sees(Vector2(-4, 80), Vector2(-12, 80)))
	ok("a window doesn't", g.sees(Vector2(-6, 84), Vector2(-10, 84)) and not g.clear(Vector2(-6, 84), Vector2(-10, 84)))
	ok("a wall does", not g.sees(Vector2(-4, 74), Vector2(-9, 74)))
	ok("the truck hides", not g.sees(Vector2(4, 90), Vector2(4, 100)))
	ok("a fence doesn't hide, but nobody walks through", g.sees(Vector2(28, 100), Vector2(34, 100)) and not g.clear(Vector2(28, 100), Vector2(34, 100)))
	# the picture from a point has to agree with single rays
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var wrong := 0
	for k in 40:
		var at := Vector2(rng.randf_range(-7, 7), rng.randf_range(20, 180))
		if not g.is_free(at):
			continue
		var a := rng.randf_range(-PI, PI)
		var p: Dictionary = g.look_around(at, a, 1.75, 32.0, 90)
		for i in 90:
			var dir := Vector2.from_angle(p.angles[i])
			if not g.sees(at, at + dir * (p.distances[i] - 0.02)) or (p.distances[i] < 31.9 and g.sees(at, at + dir * (p.distances[i] + 0.02))):
				wrong += 1
	ok("the picture from a point agrees with rays (%d wrong of 3600)" % wrong, wrong <= 4)
	t = Time.get_ticks_usec()
	for k in 50:
		g.look_around(Vector2(0, 60 + k), 1.0, 1.75, 32.0)
	print("360 rays %.2f ms" % ((Time.get_ticks_usec() - t) / 50000.0))
	t = Time.get_ticks_usec()
	for k in 2000:
		g.sees(Vector2(0, 60), Vector2(3, 60 + k % 30))
	print("one ray %.1f us" % ((Time.get_ticks_usec() - t) / 2000.0))
	# walking
	g.put("a", "hero", start, 0.0, {})
	g.go("a", Vector2(0, 30), 1.8)
	var seconds := 0.0
	var through := 0
	while g.is_going("a") and seconds < 60:
		g.tick(0.05)
		seconds += 0.05
		if not g.is_free(g.where("a")):
			through += 1
	ok("walks there in about the time it should (%.1f s)" % seconds, g.where("a").distance_to(Vector2(0, 30)) < 0.3 and absf(seconds - w / 1.8) < 1.5)
	ok("never inside a wall", through == 0)
	for k in 12:
		g.put("c%d" % k, "infected", Vector2(-6 + k, 20), 0.0, {})
		g.go("c%d" % k, Vector2(0, 40), 2.2)
	for k in 400:
		g.tick(0.05)
	var least := INF
	for k in 12:
		for j in k:
			least = minf(least, g.where("c%d" % k).distance_to(g.where("c%d" % j)))
	ok("a crowd doesn't stand inside itself (%.2f m)" % least, least > 0.4)
	# as near as one can
	g.stop("a")
	g.go("a", Vector2(16, 26), 4.5)
	for k in 600:
		g.tick(0.05)
	ok("a place in a shut house: comes near (%s)" % g.where("a"), g.where("a").distance_to(Vector2(8, 26)) < 9.0 and not g.is_going("a"))
	print("all %d ok" % good if bad == 0 else "%d of %d NOT ok" % [bad, good + bad])
	quit(0 if bad == 0 else 1)
