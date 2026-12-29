extends SceneTree
## Soldiers of the game's own AI in a city (body_defilade/led.gd), with a made-up soldier who walks straight at whatever he is
## ordered to, rounds a corner if it is within 8 m of that, and otherwise stops at the first wall.
##   godot --headless --path . --script dev/tests/soldier_ways.gd

const DT := 0.05


class Brain:
	var suspended := false
	var stance := 0
	var order_radius := 1.0
	var squad = null
	var to := Vector2.INF
	var orders := 0
	var enemy := false
	func take_order(at: Vector3, _face, _radius, _runs) -> void:
		to = Vector2(at.x, at.z)
		orders += 1
	func clear_order(_all) -> void:
		to = Vector2.INF
	func hold_here() -> void:
		pass
	func has_target() -> bool:
		return enemy
	func target_visible() -> bool:
		return false
	func target_point() -> Vector3:
		return Vector3.ZERO


class Soldier extends Node3D:
	var brain := Brain.new()
	var fire_rule := 0
	var nerve := 1.0
	var collision_layer := 0
	var fired_ms := 0
	var dead := false
	var downed := false
	var moves := false
	func is_moving() -> bool:
		return moves
	func halt() -> void:
		moves = false


class Names:
	func can(_what) -> bool:
		return false


## What led.gd asks body.gd for.
class Body:
	var plan
	var names := Names.new()
	var targets = null
	var men := {}
	var folk := []
	var late := 0            # so often there is no time to look for a way
	var asked := 0
	func flat(p: Vector3) -> Vector2:
		return Vector2(p.x, p.z)
	func ground(p: Vector2, _above := 0.0) -> Vector3:
		return Vector3(p.x, 0, p.y)
	func clear(a: Vector2, b: Vector2) -> bool:
		return plan.clear(a, b)
	func find(a: Vector2, b: Vector2, _who := "", _shares := false) -> Dictionary:
		asked += 1
		plan.rest()
		if late > 0:
			late -= 1
			return {"path": PackedVector3Array(), "end": a, "later": true}
		var out := PackedVector3Array()
		var all: PackedVector2Array = plan._path(a, b)      # as in _own_way in body.gd
		var at := a
		var i := 0
		while i < all.size():
			for ahead in range(mini(i + 8, all.size() - 1), i, -1):
				if plan.clear(at, all[ahead]):
					i = ahead
					break
			at = all[i]
			out.append(ground(at))
			i += 1
		return {"path": out, "end": a if out.is_empty() else flat(out[-1]), "later": false}


var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_all.call_deferred()


func _walk(body: Body, led, s: Soldier, seconds: float) -> float:
	var t := 0.0
	while t < seconds and led.going:
		s.moves = false
		if s.brain.to != Vector2.INF and not s.brain.suspended:
			var at := Vector2(s.position.x, s.position.z)
			var next := at
			if body.plan.clear(at, s.brain.to):
				next = at.move_toward(s.brain.to, 5.0 * DT)
			elif at.distance_to(s.brain.to) < 8.0:
				var bit: PackedVector2Array = body.plan._path(at, s.brain.to)
				for p in bit:
					if p.distance_to(at) > 0.75 or p == bit[-1]:
						next = at.move_toward(p, 5.0 * DT)
						break
			if next != at:
				s.position = Vector3(next.x, 0, next.y)
				s.moves = true
		led.tick(DT)
		t += DT
	return t


func _all() -> void:
	var made: Array = kit.scene_with_all("map_2", 1, 1)
	var w = made[0]
	var from := Vector2.INF
	var to := Vector2.INF
	# two places in the Old Town, some streets apart, with houses between them
	w.body.take("p1")
	w.body.put("p1", "hero", Vector2(-160, 960), 0.0, {"role": "medic"})
	w.s.heroes.p1.at = Vector2(-160, 960)
	w.s.heroes.p1.from = Vector2(-160, 960)
	kit.run(w, 12.0, func(): w.s.heroes.p1.health = 100.0)
	var body := Body.new()
	body.plan = w.body
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var there := 0
	var straight := 0
	var orders := 0
	var worst := 0.0
	for n in 12:
		for k in 400:
			from = Vector2(dice.randf_range(-230, -90), dice.randf_range(890, 1030))
			to = from + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(45, 90)
			if w.body.is_free(from) and w.body.is_free(to) and w.body.is_inside(from) == "" and w.body.is_inside(to) == "" and not w.body.clear(from, to) and w.body.nearest(from, to).distance_to(to) < 0.5:
				break
		var s := Soldier.new()
		root.add_child(s)
		s.position = Vector3(from.x, 0, from.y)
		var led = kit.lib.of("body_defilade/led").new()
		led.setup(body, "man_%d" % n, {}, s)
		body.late = n % 3
		led.lead("run" if n % 2 == 0 else "go", to, 2.0)
		var t := _walk(body, led, s, 90.0)
		var left: float = led.at.distance_to(to)
		there += int(left < 4.0)
		orders = maxi(orders, s.brain.orders)
		worst = maxf(worst, t / (from.distance_to(to) / 5.0))
		if left >= 4.0:
			print("  from ", from.round(), " to ", to.round(), " stands at ", led.at.round(), " corners ", led._way.size())
		# without our corners
		body.plan = null
		var alone := from
		while alone != to and w.body.clear(alone, alone.move_toward(to, 0.25)):
			alone = alone.move_toward(to, 0.25)
		straight += int(alone.distance_to(to) < 4.0)
		body.plan = w.body
		s.free()
	kit.ok("%d of 12 get there through the lanes, at most %d orders each, %.1f times as long as the crow flies (without corners %d)" % [there, orders, worst, straight], there == 12)
	print("  %d of 12 get there, at most %d orders each, at worst %.1f times as long as the crow flies; without corners %d" % [there, orders, worst, straight])

	# pushed off his way, and called off on it
	var s := Soldier.new()
	root.add_child(s)
	s.position = Vector3(from.x, 0, from.y)
	var led = kit.lib.of("body_defilade/led").new()
	led.setup(body, "pushed", {}, s)
	led.lead("go", to, 2.0)
	_walk(body, led, s, 4.0)
	for k in 300:
		var at: Vector2 = led.at + Vector2.from_angle(k) * (4.0 + k * 0.05)
		if w.body.is_free(at) and w.body.is_inside(at) == "" and not w.body.clear(at, led._way[0] if not led._way.is_empty() else to):
			s.position = Vector3(at.x, 0, at.y)
			break
	_walk(body, led, s, 90.0)
	kit.ok("pushed behind a house he finds his way anew: %.1f m left" % led.at.distance_to(to), led.at.distance_to(to) < 4.0)
	s.position = Vector3(from.x, 0, from.y)
	led.at = from
	led.lead("go", to, 2.0)
	_walk(body, led, s, 2.0)
	var asked := body.asked
	led.stop()
	for k in 40:
		led.tick(DT)
	kit.ok("called off he stays and asks for no way", s.brain.to == Vector2.INF and body.asked == asked and not led.going)
	s.brain.enemy = true
	s.position = Vector3(from.x, 0, from.y)
	led.at = from
	led.lead("go", to, 2.0)
	asked = body.asked
	var before: int = s.brain.orders
	s.moves = false
	for k in 200:
		led.tick(DT)
	kit.ok("who stands and fights isn't sent on anew", s.brain.orders == before and body.asked == asked)
	s.free()
	kit.done(self)
