extends SceneTree
## The 50, 200 or 500 houses of Ostrel that lie closest together, as ordinary scenes (docs/BODY.md) around 0, 0: for measuring
## what they cost in the real game.
##   godot --headless --path . --script dev/some_houses.gd -- <folder>
const AT := Vector2(0, 860)


func _initialize() -> void:
	var lib = load("res://dead_ground/lib.gd").new()
	var plots = lib.of("rules/plots")
	var land: Dictionary = lib.json("data/land/ostrel")
	var all: Array = land.plots.duplicate()
	var far := func(p): return maxf(absf(p.at[0] - AT.x), absf(p.at[1] - AT.y))
	all.sort_custom(func(a, b): return far.call(a) < far.call(b))
	for n in [50, 200, 500]:
		var some := all.slice(0, n)
		var half: float = ceilf(far.call(some[-1]) + 14.0)
		var part := land.duplicate()
		part.plots = some
		var scene := {"id": "houses_%d" % n, "size": [-half, -half, half, half], "ground": [], "walls": [], "windows": [], "buildings": [], "doors": [], "props": [], "spots": []}
		scene = plots.cut(lib, part, Rect2(AT - Vector2(half, half), Vector2(half, half) * 2.0), scene)
		_move(scene, -AT)
		scene.size = [-half, -half, half, half]
		scene.start = [0, 0]
		var kinds := {}
		for p in some:
			kinds[p.plan] = kinds.get(p.plan, 0) + 1
		var name_ := "%s/houses_%d.json" % [OS.get_cmdline_user_args()[0], n]
		var f := FileAccess.open(name_, FileAccess.WRITE)
		f.store_string(JSON.stringify(scene))
		f.close()
		print("%s: %d x %d m, %d walls, %d doors, %d windows, %d things, %d places to search, %d kB, %s" % [name_.get_file(), half * 2, half * 2, scene.walls.size(), scene.doors.size(), scene.windows.size(), scene.props.size(), scene.spots.size(), FileAccess.get_file_as_bytes(name_).size() / 1024, kinds])
	quit()


func _move(e, by: Vector2) -> void:
	if e is Array:
		for x in e:
			_move(x, by)
	elif e is Dictionary:
		for k in e:
			if k in ["at", "from", "to", "rect", "of", "stand"] and e[k] is Array and e[k].size() >= 2 and e[k][0] is float:
				e[k][0] += by.x
				e[k][1] += by.y
			elif e[k] is Array or e[k] is Dictionary:
				_move(e[k], by)
