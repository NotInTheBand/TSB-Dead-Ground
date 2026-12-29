extends SceneTree
## The hand in the Yard, through its own functions and without a window: who is chosen, whom the camera follows, the turned
## picture, the small map, the pages with the level. screen/hand.gd alone is tried in hand.gd.

var kit
var yard


func _initialize() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _go() -> void:
	root.size = Vector2i(1280, 720)
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.scene = "cooper_street"
	yard.menu.set.level = "easy"
	kit.ok("the first page has the levels", ["Easy", "Normal", "Hard"].all(func(n): return _buttons().any(func(b): return b.text.trim_prefix("> ") == n)))
	kit.ok("Easy is chosen", _buttons().any(func(b): return b.text == "> Easy"))
	yard.begin()
	await _run(0.5)
	var p = yard.picture
	var h = yard.hand
	kit.ok("the camera begins at the own person", p.focus.distance_to(_at()) < 0.5 and h.chosen == ["p1"])
	var me: Vector2 = _on("p1")
	kit.ok("the own person is found under the pointer", p.own_at(me, h.mine) == "p1")

	# free
	h.freed()
	p.go_to(_at() + Vector2(9, 0))
	await _run(1.5)
	var was: Vector2 = p.focus
	kit.ok("the free camera goes there", was.distance_to(p.spot) < 0.3 and was.distance_to(_at()) > 5.0)
	p.go_to(_at() + Vector2(60, 0))
	await _run(1.0)
	yard.plates.mark(p.camera, p.view, yard._card_top())
	kit.ok("the own person is pointed to when they are out of the picture", yard.plates._signs.any(func(s): return s[1] == "You" and s[2]))
	p.go_to(was)
	await _run(1.5)
	yard.plates.mark(p.camera, p.view, yard._card_top())
	kit.ok("and not when they are in it", not yard.plates._signs.any(func(s): return s[1] == "You"))
	var from := _at()
	yard.steer.right(p.camera.unproject_position(Vector3(from.x + 1.5, 0, from.y)), false)
	await _run(1.5)
	kit.ok("a right click walks", _at().distance_to(from) > 0.5)
	kit.ok("and no order moves the free camera", p.focus.distance_to(was) < 0.3 and h.follows == "")
	yard.steer.left(Vector2(5, 60), false)
	kit.ok("a click on empty ground lets go", h.chosen == [] and yard.picture.rings.chosen == [])
	await _run(1.0)
	from = _at()
	yard.steer.right(p.camera.unproject_position(Vector3(from.x - 1.5, 0, from.y)), false)
	kit.ok("the rings blink", p.rings._blink > 0.0)
	await _run(1.0)
	kit.ok("nobody goes when nobody is chosen", _at().distance_to(from) < 0.1)
	kit.ok("the card says so", yard.screen.own.p.labels["strip.word"].text == "Nobody chosen")
	yard.steer.left(_on("p1"), false)
	kit.ok("a click chooses again, the camera stays", h.chosen == ["p1"] and h.follows == "")
	yard.steer.left(_on("p1"), false)
	await _run(1.5)
	kit.ok("a double click follows", h.follows == "p1" and p.focus.distance_to(_at()) < 0.5)

	# time to think: what was ordered stays to be seen until it goes on
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	yard._unhandled_input(space)
	from = _at()
	yard.steer.right(p.camera.unproject_position(Vector3(from.x + 1.5, 0, from.y)), false)
	await _run(1.5)
	kit.ok("in a pause nobody goes", yard.stands and _at().distance_to(from) < 0.05)
	kit.ok("but the order is still to be seen", yard.steer._told.has("p1") and yard.steer._told.p1[0].distance_to(from + Vector2(1.5, 0)) < 0.2)
	yard._unhandled_input(space)
	await _run(1.5)
	kit.ok("then they go, and the mark goes away", yard.steer._told.is_empty() and yard.steer._lines.is_empty() and _at().distance_to(from) > 0.5)

	# turned
	for turn in [0.0, PI / 2, PI, -PI / 2, 0.6]:
		p.yaw = turn
		await _run(0.2)
		var mid: Vector2 = p.camera.unproject_position(Vector3(p.focus.x, 0, p.focus.y))
		var there: Vector2 = p.focus + p.from_screen(Vector2(3, 0))
		var right: Vector2 = p.camera.unproject_position(Vector3(there.x, 0, there.y)) - mid
		there = p.focus + p.from_screen(Vector2(0, -3))
		var up: Vector2 = p.camera.unproject_position(Vector3(there.x, 0, there.y)) - mid
		kit.ok("turned by %d degrees D is right and W is up" % rad_to_deg(turn), right.x > 20.0 and absf(right.y) < 2.0 and up.y < -20.0 and absf(up.x) < 2.0)
		kit.ok("and the pointer finds the ground", p.ground_at(mid).distance_to(p.focus) < 0.05)
		kit.ok("and turning keeps following", h.follows == "p1" and p.focus.distance_to(_at()) < 0.5)
		var far: PackedVector2Array = p.in_picture()
		kit.ok("the small map shows which way is up", ((far[0] + far[1]) / 2 - (far[2] + far[3]) / 2).normalized().dot(p.from_screen(Vector2(0, -1))) > 0.99)

	# houses open that stand between somebody and the camera, wherever that is
	var house := {"rect": Rect2(0, 0, 8, 6), "enter": false, "high": 4.0}
	for t in [[Vector2(4, -1), Vector2(0, 1), true], [Vector2(4, 7), Vector2(0, 1), false], [Vector2(4, 7), Vector2(0, -1), true], [Vector2(-1, 3), Vector2(1, 0), true],
			[Vector2(9, 3), Vector2(1, 0), false], [Vector2(9, 3), Vector2(-1, 0), true], [Vector2(4, -9), Vector2(0, 1), false], [Vector2(8.4, 3), Vector2(0, 1), false], [Vector2(-1, -1), Vector2(1, 1).normalized(), true]]:
		kit.ok("a house hides %s from %s: %s" % t, yard.picture.town._hides(house, t[0], tan(p.PITCH), t[1]) == t[2])

	# a right click walks to a thing or a door and does what there is to do, from anywhere
	p.yaw = 0.0
	var w = yard.truth()
	for i in w.s.infected.values():
		i.state = "dead"
	var tried := 0
	var did := 0
	var known: Dictionary = {}
	for id in w.s.spots if w.s.has("spots") else {}:
		known[id] = w.s.spots[id].at
	for s in yard.scene().get("spots", []):
		known[s.id] = Vector2(s.at[0], s.at[1])
	for d in yard.scene().doors:
		known[d.id] = (Vector2(d.from[0], d.from[1]) + Vector2(d.to[0], d.to[1])) / 2.0
	for id in known:
		var hero: Dictionary = w.s.heroes.p1
		var here := Vector2.INF
		for a in 16:
			var q: Vector2 = known[id] + Vector2.from_angle(a * TAU / 16) * 4.0
			if yard.ground.is_free(q) and yard.ground.sees(q, known[id]):
				here = q
				break
		if here == Vector2.INF:
			continue
		hero.choice = {}
		hero.want = {}
		hero.doing = {}
		hero.state = "up"
		hero.at = here
		w.body.put("p1", "hero", here, 0.0, {"role": "driver"})
		await _run(0.2)
		var no: String = w.wish("p1", {"do": "use", "target": id, "how": ""})
		if no != "":
			print("     %s: %s" % [id, no])
			continue
		tried += 1
		var began := false
		for i in 160:
			yard._step()
			if not hero.doing.is_empty() or not hero.choice.is_empty() or hero.want.is_empty():
				began = _at().distance_to(known[id]) < 2.5
				break
		did += 1 if began else 0
		if not began:
			print("     %s was not reached: %s" % [id, hero.want])
	kit.ok("things and doors are reached and used from 4 m (%d of %d)" % [did, tried], tried > 5 and did >= tried - 1)

	# several
	yard.truth().s.heroes.p1.state = "up"
	h.own(["p1", "timur"])
	h.click("timur")
	var got: Dictionary = h.order({"do": "go", "at": [1.0, 1.0]})
	kit.ok("an order says for whom it is", got.get("who") == "timur")
	h.begin("p1")

	# the level reaches the rules, as soon as they know levels
	if yard._takes(yard.truth(), "setup", 6):
		kit.ok("the match has the level of the first page", yard.truth().level == "easy")
		yard.menu.level_wanted.emit("hard")
		await _run(0.2)
		kit.ok("and it changes in a match", yard.truth().level == "hard")

	# pages
	yard._pause(true)
	await process_frame
	kit.ok("the break has the levels", _buttons().any(func(b): return b.text == "Hard"))
	yard.menu.guest = true
	yard.menu.pause_page(func(): pass)
	await process_frame
	await process_frame
	kit.ok("but not for somebody who joined", not _buttons().any(func(b): return b.text == "Hard"))
	kit.done(self)


func _run(seconds: float) -> void:
	for i in int(seconds / 0.05):
		if not yard.stands:
			yard._step()
		yard.steer.frame(0.05)
		yard.picture.frame(0.05, 1.0)
	await process_frame


func _at() -> Vector2:
	var at = yard.truth().view("p1").me.at
	return at if at is Vector2 else Vector2(at[0], at[1])


func _on(id: String) -> Vector2:
	return yard.picture.camera.unproject_position(yard.picture._figures[id].fig.position + Vector3(0, 0.9, 0))


func _buttons() -> Array:
	return yard.menu.find_children("*", "Button", true, false).filter(func(x): return x.is_inside_tree() and not _dying(x))


func _dying(n: Node) -> bool:
	while n != null:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false
