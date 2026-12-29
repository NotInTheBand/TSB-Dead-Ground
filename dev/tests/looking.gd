extends SceneTree
## LOOK.md: the gaze only goes where the player says so, or where the person walks, fights or works.
##   godot --headless --path . --script dev/tests/looking.gd

var right := 0
var wrong := 0
var lib
var w


func _ok(what: String, yes: bool) -> void:
	right += int(yes)
	wrong += int(not yes)
	if not yes:
		print("WRONG  ", what)


func _run(seconds: float, each := Callable()) -> void:
	for i in int(seconds / 0.05):
		if each.is_valid():
			each.call()
		w.body.tick(0.05)
		w.tick(0.05)


func _begin(level: String) -> Dictionary:
	w = lib.of("rules/world").new()
	var ground = lib.of("body_yard/ground").new()
	var scene: Dictionary = lib.json("data/scenes/cooper_street").duplicate(true)
	scene.infected = []
	scene.erase("waves")
	ground.setup(scene)
	w.setup(lib, ground, scene, [{"id": "p1", "name": "A", "role": "driver"}], 1)
	w.wish("p1", {"do": "level", "to": level})
	_run(0.2)
	return w.s.heroes.p1


func _init() -> void:
	lib = load("res://dead_ground/lib.gd").new()
	var h := _begin("easy")
	var at: Vector2 = h.at
	var was: float = h.facing
	_run(3.0)
	_ok("nobody turns by themselves", is_equal_approx(h.facing, was))
	var side: Vector2 = at + Vector2.from_angle(was + PI / 2) * 6.0
	w.wish("p1", {"do": "look", "at": [side.x, side.y]})
	_run(1.0)
	_ok("Alt turns them", absf(angle_difference(h.facing, was + PI / 2)) < 0.05)
	w.wish("p1", {"do": "look"})
	_run(1.0)
	_ok("let go they keep looking there", absf(angle_difference(h.facing, was + PI / 2)) < 0.05 and h.look == null)
	# on the way
	var to: Vector2 = w.body.nearest(at, at + Vector2(0, -7))
	for a in 8:
		var p: Vector2 = at + Vector2.from_angle(a * TAU / 8) * 7.0
		if w.body.sees(at, p) and w.body.nearest(at, p).distance_to(p) < 0.1:
			to = p
	w.wish("p1", {"do": "go", "at": [to.x, to.y]})
	_run(1.2)
	_ok("whoever walks looks where they walk", absf(angle_difference(h.facing, (to - h.at).angle())) < 0.4)
	var back: Vector2 = h.at + (at - to).normalized() * 9.0
	w.wish("p1", {"do": "look", "at": [back.x, back.y]})
	_run(0.8)
	_ok("Alt while walking looks back, and they walk on", absf(angle_difference(h.facing, (back - h.at).angle())) < 0.1 and h.moved > 1.0)
	w.wish("p1", {"do": "look"})
	_run(0.7)
	_ok("and ahead again after it", absf(angle_difference(h.facing, (to - h.at).angle())) < 0.4)
	_run(6.0)
	# Look and a click
	w.wish("p1", {"do": "look", "at": [at.x, at.y], "keep": true})
	_run(1.0)
	_ok("Look stays", absf(angle_difference(h.facing, (at - h.at).angle())) < 0.05 and h.kept and w.view("p1").me.watches != null)
	var kept = lib.of("rules/keeping").save(w) if lib.of("rules/keeping").has_method("save") else null
	w.wish("p1", {"do": "stance", "to": "creep"})
	_ok("creeping is no other order", h.kept)
	w.wish("p1", {"do": "go", "at": [at.x, at.y]})
	_ok("walking ends it", not h.kept and h.look == null and w.view("p1").me.watches == null)
	_run(6.0)
	# a noise behind somebody who stands
	for level in ["easy", "hard"]:
		h = _begin(level)
		_run(1.0)
		was = h.facing
		var behind: Vector2 = h.at - Vector2.from_angle(was) * 5.0
		w.noise.make(w, "knock", behind, 40.0)
		var most := [0.0]
		_run(1.0, func(): most[0] = maxf(most[0], absf(angle_difference(h.facing, was))))
		_ok("%s: a noise close behind them %s" % [level, "makes them look" if level == "easy" else "is theirs to look at"], (most[0] > 2.5) == (level == "easy"))
		_run(1.2)
		_ok(level + ": and then they look as before", absf(angle_difference(h.facing, was)) < 0.1)
	h = _begin("easy")
	was = h.facing
	w.wish("p1", {"do": "look", "at": w.plain(h.at + Vector2.from_angle(was) * 5.0), "keep": true})
	w.noise.make(w, "knock", h.at - Vector2.from_angle(was) * 5.0, 40.0)
	_run(0.8)
	_ok("whoever was told to watch goes on watching", absf(angle_difference(h.facing, was)) < 0.05)
	print("%d right, %d wrong" % [right, wrong])
	quit(int(wrong > 0))
