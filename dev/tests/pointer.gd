extends SceneTree
## The hand: what the pointer is at and what a click would do, how generous that is, and that signs, edges and the mark of
## the goal show nothing more than the view does. The whole Yard with the real rules, without a window.

var kit
var yard
var pic


func _initialize() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _run(seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		yard._step()
		pic.frame(0.05, 1.0)


func _on(at: Vector2, high := 0.0) -> Vector2:
	return pic.camera.unproject_position(Vector3(at.x, high, at.y))


func _go() -> void:
	var P = kit.lib.of("body_yard/pointer")
	P._drawing("")
	for name in P.drawings:
		var im: Image = P.picture(name, 40).get_image()
		var used: Rect2i = im.get_used_rect()
		kit.ok("%s is drawn (%s)" % [name, used], im.get_height() == 40 and used.size.x >= 20 and used.size.y >= 20)
	for shape in P.SHAPES:
		kit.ok("%s has a point to click with" % shape, P.drawings.has(shape) and P.hot(shape, 48).x >= 8 and P.hot(shape, 96) == P.hot(shape, 48) * 2.0)
	for how in kit.lib.of("body_yard/signs").KINDS.values():
		for state in ["seen", "pointed", "remembered"]:
			kit.ok("the sign %s, %s" % [how[2], state], P.drawings.has("sign_%s_%s" % [how[2], state]))
	for verb in ["take", "search", "open", "shut", "hit", "shoot", "help", "talk", "ride", "go", "no"]:
		kit.ok("%s has a shape" % verb, P.VERBS.has(verb) and P.SHAPES.has(P.VERBS[verb]))
	kit.ok("about 40 at 1080 lines, more on a large window", P.pixels(1080) == 48 and P.pixels(2160) == 96 and P.pixels(720) == 40)

	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	var win := SubViewport.new()		# without a window the main one is 64 points wide
	win.size = Vector2i(1920, 1080)
	root.add_child(win)
	win.add_child(yard)
	yard.set_process(false)
	yard.begin()
	pic = yard.picture
	_run(2.0)
	var v: Dictionary = pic.view
	var me: Vector2 = pic._me.b
	_only_known(v)

	# every spot, thing and door in the view can be pointed at where on_screen says it is
	var tried := 0
	for list in ["spots", "things"]:
		for id in v[list]:
			pic.focus = Vector2(v[list][id].at[0], v[list][id].at[1])
			pic._move_camera(0.0, pic.focus)
			var hit: Dictionary = pic.pick(pic.on_screen(id))
			kit.ok("%s is found where it is (%s)" % [id, hit.get("id", "")], hit.id == id and hit.verb in ["take", "search"] and hit.say.contains(hit.label) and hit.say.contains(": "))
			tried += 1
	kit.ok("there was something to try", tried > 0)
	pic.focus = Vector2(0, 15)
	pic._move_camera(0.0, pic.focus)
	var w = yard.truth()

	# somebody infected: generous, and the verb follows the weapon
	var i_at := Vector2(0, 5)
	pic._show("dead_1", {"kind": "infected", "type": "stander", "at": [i_at.x, i_at.y], "facing": 0.0, "act": "come", "look": {}, "state": "awake"})
	pic._figures.dead_1.fig.stand_at(i_at, 0.0)
	var foot := _on(i_at)
	var s: float = 1.0
	pic.view.me.weapon = {"id": "spade", "rounds": 0}
	kit.ok("hit with a spade", pic.pick(foot).verb == "hit" and pic.pick(foot).type == "infected")
	pic.view.me.weapon = {"id": "pistol", "rounds": 5}
	kit.ok("shoot with a pistol", pic.pick(foot).verb == "shoot")
	pic.view.me.weapon = {"id": "pistol", "rounds": 0}
	kit.ok("an empty pistol strikes", pic.pick(foot).verb == "hit")
	kit.ok("20 points beside is still meant for it", pic.pick(foot + Vector2(20, 0) * s).type == "infected")
	kit.ok("44 points beside isn't, whoever flees walks on", pic.pick(foot + Vector2(44, 0) * s).get("type") != "infected")
	pic.over = pic.pick(foot)
	pic._find_grips()
	kit.ok("it has an edge under the pointer", pic._figures.dead_1.fig._edge.a > 0.0)
	pic.over = {}
	pic._find_grips()
	kit.ok("and none afterwards", pic._figures.dead_1.fig._edge.a == 0.0)
	pic.news([{"kind": "hit", "who": "dead_1", "at": [i_at.x, i_at.y], "by": w.players[0].id if "players" in w else "p1"}])
	kit.ok("struck: it reels and flares up", pic._figures.dead_1.push.length() > 0.2 and pic._figures.dead_1.fig._flash > 0.0)
	kit.ok("a small shake", pic._shake > 0.0 and pic._shake < 1.0)
	for k in 30:
		pic.frame(0.05, 1.0)
	kit.ok("and stands again", not pic._figures.dead_1.has("push") and pic._figures.dead_1.fig._flash <= 0.0)
	pic._show("dead_1", {"kind": "infected", "type": "stander", "at": [i_at.x, i_at.y], "facing": 0.0, "act": "lie", "look": {}, "state": "dead"})
	kit.ok("a dead one is no target", pic.pick(foot).get("id") != "dead_1")
	pic._figures.dead_1.fig.queue_free()
	pic._figures.erase("dead_1")

	# doors
	pic.focus = Vector2(0, 15)
	pic._move_camera(0.0, pic.focus)
	v = pic.view.duplicate(true)
	v.doors["yard_gate"] = {"open": false, "locked": false, "broken": false}
	pic.signs.take(v)
	var gate: Dictionary = pic.pick(_on(Vector2(0, 15), 1.0))
	kit.ok("a shut gate opens (%s)" % gate, gate.type == "door" and gate.verb == "open" and gate.say == "Open: The gate")
	v.doors.yard_gate.open = true
	pic.town.door("yard_gate", true, true)
	pic.signs.take(v)
	kit.ok("through an open one one can walk", pic.pick(_on(Vector2(0, 15))).type != "door")
	kit.ok("and shut it at its leaf", pic.pick(pic.on_screen("yard_gate")).verb == "shut")
	v.doors["echo_gate"] = {"open": false, "locked": false, "broken": false}
	pic.signs.take(v)
	pic.focus = Vector2(0, -12)
	pic._move_camera(0.0, pic.focus)
	var stays: Dictionary = pic.pick(_on(Vector2(0, -15), 1.0))
	kit.ok("one that stays shut says so", stays.verb == "no" and stays.why != "" and stays.say != "")

	# nothing there
	var free: Dictionary = pic.pick(_on(me + Vector2(1.5, 0.5)))
	kit.ok("plain ground: walk (%s)" % free, free.type == "" and free.verb == "go" and free.at is Vector2 and free.say == "")
	for h in pic.town.houses.values():
		if not h.enter:
			pic.focus = h.rect.get_center()
			pic._move_camera(0.0, pic.focus)
			var no: Dictionary = pic.pick(_on(h.rect.get_center()))
			kit.ok("into a house that nobody enters: no way", no.type != "" or (no.verb == "no" and no.why != ""))
			break
	kit.ok("what lies in the dark isn't told", pic._is_plain(Vector2(0, 100)) == false)

	_goal()
	# every spot of the street known at once: what one picture costs
	v = pic.view.duplicate(true)
	for x in yard.scene().spots:
		v.spots[x.id] = {"kind": x.kind, "at": x.at, "label": x.label, "searched": false}
	pic.signs.take(v)
	pic.focus = Vector2(6, 105)
	pic._move_camera(0.0, pic.focus)
	var began := Time.get_ticks_usec()
	for i in 200:
		pic.pick(Vector2(960 + i, 400))
		pic.signs.frame(0.0, pic.camera, pic.focus, {})
	var cost := (Time.get_ticks_usec() - began) / 200000.0
	print("pointing and signs: %.2f ms a picture" % cost)
	kit.ok("that is quick enough", cost < 3.0)
	yard.queue_free()
	await process_frame
	await process_frame
	kit.done(self)


## No sign for anything that the view doesn't have, and none for what is empty.
func _only_known(v: Dictionary) -> void:
	kit.ok("only what the view has", pic.signs._all.keys().all(func(id): return v.spots.has(id) or v.things.has(id) or v.doors.has(id)))
	var fake := v.duplicate(true)
	fake.spots["test_box"] = {"kind": "search", "at": [0, 0], "label": "Box", "searched": false}
	pic.signs.take(fake)
	kit.ok("a new spot gets a sign", pic.signs.has("test_box"))
	fake.spots.test_box.searched = true
	pic.signs.take(fake)
	kit.ok("an empty one has none", not pic.signs.has("test_box"))
	pic.signs.take(v)


## The mark of the goal, from every side and height of the camera: on the place while it is in the window, else at the edge
## and in the right direction.
func _goal() -> void:
	var way = pic.way
	way.take({"goals": [{"id": "a", "text": "", "done": true, "at": [1, 1]}, {"id": "b", "text": "", "done": false}, {"id": "c", "text": "", "done": false, "at": [5, 6]}]})
	kit.ok("the first open goal with a place", way.goal.id == "c" and way.goal.at == Vector2(5, 6))
	var room := Rect2(0, 0, 1920, 800)
	var cam: Camera3D = pic.camera
	var wrong := 0
	var tried := 0
	for turn in 12:
		for steep in [0.6, 0.9, 1.3]:
			cam.position = Vector3(3, 30, 4)
			cam.basis = Basis(Vector3.UP, TAU * turn / 12.0) * Basis(Vector3.RIGHT, -steep)
			for g in 16:
				for far in [6.0, 40.0, 200.0]:
					var look := -cam.global_basis.z
					var mid := cam.position + look * (-cam.position.y / look.y)
					way.goal = {"id": "c", "at": Vector2(mid.x, mid.z) + Vector2.from_angle(TAU * g / 16.0) * far}
					way.frame(0.05, cam, Vector2(900, 900), room)
					tried += 1
					if not room.has_point(way.spot):
						wrong += 1
						continue
					if way.outside:
						# to the right of the camera on the ground is right in the window, further away is up
						var d: Vector2 = Vector2.from_angle(TAU * g / 16.0)
						var right := Vector2(cam.global_basis.x.x, cam.global_basis.x.z).normalized()
						var ahead := Vector2(look.x, look.z).normalized()
						if d.dot(right) * way.toward.x < -0.05 or d.dot(ahead) * way.toward.y > 0.05:
							wrong += 1
					elif way.spot.distance_to(cam.unproject_position(Vector3(way.goal.at.x, 2.2, way.goal.at.y))) > 1.0:
						wrong += 1
	kit.ok("the mark points right (%d of %d wrong)" % [wrong, tried], wrong == 0)
	way.goal = {"id": "c", "at": Vector2(3, 4)}
	way.frame(0.05, cam, Vector2(3, 5), room)
	kit.ok("no mark once one is there", way.spot == Vector2.INF)
	way.goal = {}
	way.frame(0.05, cam, Vector2(3, 5), room)
	kit.ok("none without a goal", way.spot == Vector2.INF)
