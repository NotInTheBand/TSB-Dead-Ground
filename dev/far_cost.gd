extends SceneTree
## What one land costs with the code for a single scene: Echo and Bondarnaya Street in the middle of ever wider land, everything
## awake. For docs/FAR.md. godot --headless --path . --script dev/far_cost.gd -- 250 500 1000

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	for a in OS.get_cmdline_user_args():
		_try(float(a))
	quit()


func _mb() -> float:
	return OS.get_static_memory_usage() / 1048576.0


func _both(across: float) -> Dictionary:
	var a: Dictionary = kit.street()
	var b: Dictionary = kit.lib.json("data/scenes/echo_home")
	var by := Vector2(-150, -100)
	for l in ["props", "ground", "lights", "spots", "doors"]:
		for e in b[l]:
			e = e.duplicate(true)
			for k in ["at", "from", "to"]:
				if e.get(k) is Array:
					e[k] = [e[k][0] + by.x, e[k][1] + by.y]
			if e.has("rect"):
				e.rect = [e.rect[0] + by.x, e.rect[1] + by.y, e.rect[2], e.rect[3]]
			a[l].append(e)
	a.size = [-across / 2, -across / 2, across / 2, across / 2]
	return a


func _try(across: float) -> void:
	var s := _both(across)
	var m := _mb()
	var t := Time.get_ticks_msec()
	var g = kit.lib.of("body_yard/ground").new()
	g.setup(s)
	var ground := Time.get_ticks_msec() - t
	var gm := _mb() - m
	t = Time.get_ticks_msec()
	var w = kit.lib.of("rules/world").new()
	w.setup(kit.lib, g, s, [{"id": "p1", "name": "", "role": "driver"}], 1)
	var rules := Time.get_ticks_msec() - t
	var ticks := []
	for k in 400:
		t = Time.get_ticks_usec()
		g.tick(0.05)
		w.tick(0.05)
		ticks.append(Time.get_ticks_usec() - t)
	ticks.sort()
	t = Time.get_ticks_usec()
	var k = kit.lib.of("rules/keeping")
	var d: Dictionary = k.save(w)
	var took := Time.get_ticks_usec() - t
	var text: String = k.to_text(d)
	print("%5d m: ground %6d ms, %7.1f MB; rules set up %d ms; a tick %.2f ms, at worst %.2f; a save %.1f ms and %.1f ms as text, %d KB" % [across, ground, gm, rules, ticks[200] / 1000.0, ticks[-1] / 1000.0, took / 1000.0, (Time.get_ticks_usec() - t - took) / 1000.0, text.length() / 1024])
