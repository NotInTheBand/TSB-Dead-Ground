extends SceneTree
## A player's car keeps to the main roads of the large land (`_keep_to_main` in rules/traffic.gd), and finds its way in a moment.


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var r = kit.lib.of("rules/roads").new()
	r.setup(kit.lib.json("data/scenes/map_2").roads)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var lanes: Array = r.pieces.filter(func(p): return not p.turn)
	var time := func(way: Array) -> float: return way.reduce(func(sum: float, n: int) -> float: return sum + r.pieces[n].length / r.pieces[n].speed, 0.0)
	var beside := func(way: Array) -> float: return way.reduce(func(sum: float, n: int) -> float: return sum + (0.0 if r.pieces[n].main or r.pieces[n].turn else r.pieces[n].length / r.pieces[n].speed), 0.0)
	var same := true
	var less := true
	var joined := true
	var most := 0
	for i in 60:
		var a: int = lanes[dice.randi() % lanes.size()].id
		var b: int = lanes[dice.randi() % lanes.size()].id
		if a == b:
			continue
		var old: Array = r.route(a, "", b)
		var from := Time.get_ticks_usec()
		var way: Array = r.way(a, b)
		var main: Array = r.way(a, b, 6.0)
		most = maxi(most, Time.get_ticks_usec() - from)
		same = same and old.is_empty() == way.is_empty() and absf(time.call(old) - time.call(way)) < 0.01
		less = less and main.is_empty() == way.is_empty() and beside.call(main) <= beside.call(way) + 0.01
		for one in [way, main]:
			for k in one.size() - 1:
				joined = joined and r.pieces[one[k]].next.has(one[k + 1])
	print("  two ways through the land: %.1f ms at most" % (most / 1000.0))
	kit.ok("as quick a way as by looking everywhere", same)
	kit.ok("with side streets dearer never more of them", less)
	kit.ok("every lane leads into the next", joined)
	kit.ok("the main roads are known as such", lanes.any(func(p): return p.main) and lanes.any(func(p): return not p.main))
	kit.done(self)
