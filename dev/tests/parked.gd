extends SceneTree
## body_defilade/parked.gd: ways around cars that stand, with random cars and places, without the game.
##   godot --headless --path . --script dev/tests/parked.gd

class M:
	var kind := "car"
	var wheels = true
	var at := Vector2.ZERO
	var facing := 0.0
	var look := {"long": 4.2, "wide": 1.8}

var _bad := 0
var _n := 0


func _init() -> void:
	var P: GDScript = load("res://dead_ground/body_defilade/parked.gd")
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var none := 0
	var far := 0.0
	var tried := 0
	var took := 0
	for round_ in 60:
		var p = P.new()
		var men := {}
		for i in 6:
			var m := M.new()
			m.at = Vector2(dice.randf_range(-12, 12), dice.randf_range(-12, 12))
			m.facing = dice.randf_range(-PI, PI)
			men["c%d" % i] = m
		p.tick(men, 0.05)
		for k in 20:
			var a := Vector2(dice.randf_range(-16, 16), dice.randf_range(-16, 16))
			var b := Vector2(dice.randf_range(-16, 16), dice.randf_range(-16, 16))
			if p.is_in(a):
				continue
			tried += 1
			var from := Time.get_ticks_usec()
			var way: Array = p.around(a, b, func(_a, _b): return true)
			took = maxi(took, Time.get_ticks_usec() - from)
			if way.is_empty():
				none += 1
				continue
			var last := a
			var long := 0.0
			var through := false
			for q in way:
				through = through or _crosses(men.values(), last, q)
				long += last.distance_to(q)
				last = q
			if through:
				_ok("a way leads through no car: %s to %s, %s" % [a, b, way], false)
			if not p.is_in(b):
				_ok_quiet(last == b, "it ends where it should")
				far = maxf(far, long / maxf(a.distance_to(b), 6.0))
	_ok("of %d ways %d weren't found, at most one in 25" % [tried, none], none * 25 <= tried)
	_ok("none is much longer than straight ahead, at most %.2f times" % far, far < 2.5)
	_ok("the longest took %.1f ms" % (took / 1000.0), took < 20000)

	var p2 = P.new()
	var car := M.new()
	p2.tick({"c": car}, 0.05)
	_ok("a car in between is noticed", p2.between(Vector2(0, -5), Vector2(0, 5)) == "c")
	_ok("whoever stands in it may leave", p2.between(Vector2(0, 0.2), Vector2(0, 5)) == "")
	var into: Array = p2.around(Vector2(0, -5), Vector2.ZERO, func(_a, _b): return true)
	_ok("who wants into it ends beside it, %s" % [into], into.size() == 1 and absf(into[0].y) > 1.0 and absf(into[0].y) < 1.4)
	_ok("walls on both sides leave no way", p2.around(Vector2(0, -5), Vector2(0, 5), func(a, b): return absf(a.x) < 1.0 and absf(b.x) < 1.0).is_empty())
	car.at.x = 1.0
	p2.changed = false
	p2.tick({"c": car}, 0.05)
	_ok("one that moves is in nobody's way", p2.changed and p2.between(Vector2(0, -5), Vector2(0, 5)) == "")
	for i in 21:
		p2.tick({"c": car}, 0.05)
	_ok("and is again once it has stood", p2.between(Vector2(0, -5), Vector2(0, 5)) == "c")
	p2.changed = false
	p2.tick({}, 0.05)
	_ok("one that is gone is forgotten", p2.changed and p2.between(Vector2(0, -5), Vector2(0, 5)) == "")
	# where the ways are the Yard's own
	var kit = load("res://dev/tests/kit.gd").new()
	var plan = kit.lib.of("body_yard/ground").new()
	plan.setup(kit.field())
	var p3 = P.new()
	car.at = Vector2(0.3, 0.2)
	car.facing = 0.4
	p3.tick({"c": car}, 0.05, plan)
	var way: PackedVector2Array = plan._path(Vector2(0, -5), Vector2(0, 5))
	_ok("the plan leads around it, too", not plan.clear(Vector2(0, -5), Vector2(0, 5)) and way.size() > 1 and way[-1].distance_to(Vector2(0, 5)) < 0.3 and range(1, way.size()).all(func(i): return not _crosses([car], way[i - 1], way[i])))
	car.at.x = 4.0
	p3.tick({"c": car}, 0.05, plan)
	_ok("not while it moves", plan.clear(Vector2(0, -5), Vector2(0, 5)) and plan.clear(Vector2(4, -5), Vector2(4, 5)))
	for i in 21:
		p3.tick({"c": car}, 0.05, plan)
	_ok("again where it stands now", plan.clear(Vector2(0, -5), Vector2(0, 5)) and not plan.clear(Vector2(4, -5), Vector2(4, 5)))
	p3.tick({}, 0.05, plan)
	_ok("nothing of it stays behind", plan.clear(Vector2(4, -5), Vector2(4, 5)))
	print("all %d ok" % _n if _bad == 0 else "%d of %d FAILED" % [_bad, _n])
	quit(1 if _bad else 0)


# worked out in another way than the script does it: many points of the line
func _crosses(cars: Array, a: Vector2, b: Vector2) -> bool:
	for m in cars:
		for i in 101:
			var d: Vector2 = (a.lerp(b, i / 100.0) - m.at).rotated(-m.facing)
			if absf(d.x) < 2.1 + 0.19 and absf(d.y) < 0.9 + 0.19:
				return true
	return false


func _ok(what: String, good: bool) -> void:
	_n += 1
	if not good:
		_bad += 1
	print("ok      " if good else "FAILED  ", what)


func _ok_quiet(good: bool, what: String) -> void:
	if not good:
		_ok(what, false)
