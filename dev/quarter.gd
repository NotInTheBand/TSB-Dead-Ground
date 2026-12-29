extends SceneTree
## A quarter of a city as an ordinary scene of the Yard: how long each part takes, how much memory, how fast the picture is.
##   godot --headless --path . --script dev/quarter.gd -- [x z size]
var lib


func _initialize() -> void:
	_go()
	quit()


func _go() -> void:
	lib = load("res://dead_ground/lib.gd").new()
	var a := OS.get_cmdline_user_args()
	var side := float(a[2]) if a.size() > 2 else 300.0
	var mid := Vector2(float(a[0]), float(a[1])) if a.size() > 1 else Vector2(0, 925)
	var t := Time.get_ticks_usec()
	var land: Dictionary = lib.json("data/land/ostrel")
	t = _told("read the city", t)
	var plots: GDScript = lib.of("rules/plots")
	var area := Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	var s: Dictionary = plots.cut(lib, land, area, {"id": "quarter", "start": [[mid.x, mid.y, 0]]})
	t = _told("cut out %d m" % side, t)
	print("  ", s.buildings.size(), " houses, ", s.walls.size(), " walls, ", s.doors.size(), " doors, ", s.props.size(), " things, ", s.spots.size(), " places to search")
	var g = lib.of("body_yard/ground").new()
	g.setup(s)
	t = _told("ground (ways and sight)", t)
	for d in s.doors:
		g._doors[d.id].open = true
	g._join()
	t = _told("all doors open", t)
	# every room can be reached from the street
	var sizes := {}
	for i in g._part.size():
		if g._part[i] >= 0:
			var k: int = g._root[g._part[i]]
			sizes[k] = sizes.get(k, 0) + 1
	var main: int = sizes.keys().reduce(func(m, k): return k if sizes[k] > sizes[m] else m)
	var bad := []
	for b in s.buildings:
		for r in b.rooms:
			var there := 0
			for x in range(int(r.rect[0] * 2), int((r.rect[0] + r.rect[2]) * 2)):
				for z in range(int(r.rect[1] * 2), int((r.rect[1] + r.rect[3]) * 2)):
					there += int(g._piece(Vector2(x, z) * 0.5 + Vector2.ONE * 0.25) == main)
			if there < 8:
				bad.append(b.id + "/" + r.id)
	var shut := 0
	for k in sizes:
		shut += sizes[k] if k != main else 0
	print("  closed off: %d places, %d square metres" % [sizes.size() - 1, shut / 4])
	var short_of: Array = s.spots.filter(func(x): return g._piece(g.nearest(mid, Vector2(x.at[0], x.at[1]))) != main or g.nearest(mid, Vector2(x.at[0], x.at[1])).distance_to(Vector2(x.at[0], x.at[1])) > 1.6)
	print("  out of reach: ", short_of.slice(0, 8).map(func(x): return x.id), " ", short_of.size())
	var sum := {}
	for x in s.spots:
		for h in x.holds:
			sum[h.thing] = sum.get(h.thing, 0) + h.count
	print("  to find: ", sum)
	t = _told("a way into each room", t)
	print("  rooms nobody gets into: ", bad)


func _told(what: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	print("%-28s %6.0f ms   %.0f MB" % [what, (now - t) / 1000.0, OS.get_static_memory_usage() / 1048576.0])
	return Time.get_ticks_usec()
