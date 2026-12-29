extends SceneTree
## A land with places that wake and sleep (docs/FAR.md), with the body for Defilade in a made-up game: our houses go into its
## list of solid things bit by bit, and people walk, see and are stopped by them as in the Yard.
##   godot --headless --path . --script dev/tests/far_homes.gd
## With a picture, for the houses that are drawn, the map of what was seen and the lamps. Pictures into the folder, if one is named:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --fixed-fps 60 --script dev/tests/far_homes.gd [-- <folder>]

const STREET := Vector2(1350, 700)
const OFFSET := Vector2(3, -4)


## The game's ground, which rises a little toward the east.
class Terraces:
	func y_at(p: Vector3) -> float:
		return p.x * 0.01


class Arena extends Node3D:
	var boxes := []
	func add_box(base: Vector3, size: Vector3, _paint, how := {}) -> int:
		if absf(base.x) > 2000.0 or absf(base.z) > 2000.0:
			return -1
		var one := {"body": null, "dead": false, "area": Rect2(base.x - size.x / 2.0, base.z - size.z / 2.0, size.x, size.z)}
		if how.get("body", true) and not how.get("phantom", false):
			one.body = StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			shape.shape.size = size
			one.body.add_child(shape)
			one.body.position = base + Vector3(0, size.y / 2.0, 0)
			add_child(one.body)
		boxes.append(one)
		return boxes.size() - 1
	func remove_box(n: int) -> Rect2:
		for what in ["body", "shape"]:
			if boxes[n].get(what) != null:
				boxes[n][what].queue_free()
		boxes[n].dead = true
		boxes[n].body = null
		return boxes[n].area
	func _recull_planting_within(_r: Rect2) -> void:
		pass


class Game extends Node3D:
	var arena := Arena.new()
	var anew := 0
	func rebuild_terrain_near(_r: Rect2, _deck := true) -> void:
		anew += 1


class Names:
	var is_game
	var land := Terraces.new()
	func game(): return is_game
	func can(_part: String) -> bool: return false
	func script(_path: String): return land


var kit
var game := Game.new()
var names := Names.new()
var body
var w
var drawn := false
var folder := ""
var sight
var lights
var pictures := []			# milliseconds
var steps := []
var _turns := 0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	drawn = DisplayServer.get_name() != "headless"
	folder = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else ""
	RenderingServer.render_loop_enabled = not drawn		# only with --fixed-fps, and on again for each picture
	names.is_game = game
	root.add_child(game)
	game.add_child(game.arena)
	var lib = kit.lib
	var scene: Dictionary = lib.json("data/scenes/far_try")
	var script := GDScript.new()		# our own person is one of ours here, because there are no soldiers
	script.source_code = "extends \"res://dead_ground/body_defilade/body.gd\"\nfunc put(id: String, kind: String, at: Vector2, f: float, look: Dictionary) -> void:\n\tsuper.put(id, \"person\" if kind == \"hero\" else kind, at, f, look)\n"
	script.reload()
	body = script.new()
	body.own_people = true
	body.setup(lib, names, game, OFFSET, {}, {}, [], scene)
	var began := Time.get_ticks_msec()
	body.build(scene)
	w = lib.of("rules/world").new()
	w.setup(lib, body, scene, [{"id": "p1", "name": "Player", "role": "driver"}], 1)
	var guests: Dictionary = lib.of("rules/guests").add(w, 1, {})
	print("  begun in %d ms: %d things in the game's list, %d weren't taken" % [Time.get_ticks_msec() - began, game.arena.boxes.size(), body.homes.missing])
	kit.ok("Echo stands there at once", body._stands.keys() == ["echo"] and body.homes._work.is_empty() and game.arena.boxes.size() > 20)
	if drawn:
		_draw(lib, scene)
		kit.ok("Echo is drawn at once", body.homes.town._all.echo.ready)
	await _tick(20)
	if folder != "":
		await _keep("echo")

	# there, three times, and what is in the game's list doesn't grow
	var many := []
	for round_ in 3:
		await _to(STREET + Vector2(0, -230))
		await _tick(60)
		kit.ok("the street stands, %d" % round_, body._stands.has("street") and not body._stands.has("echo") and body.homes._work.is_empty())
		if drawn:
			await _wait_for("street")
		if round_ == 0:
			await _walks()
		await _to(Vector2(230, -620))
		await _tick(60)
		many.append(game.arena.boxes.size())
	kit.ok("the game's list stays as long as it was: %s" % [many], many[1] == many[2] and many[2] - many[0] < 20)
	kit.ok("everything found its place", body.homes.missing == 0)
	kit.ok("only Echo's houses are asked for", body.houses.size() < 20 and not body.doors.has("no_7_front_door"))
	_times("a step of the battle", steps)
	print("  longest pieces of a place in ms: ", ", ".join(body.homes.longest.keys().map(func(k): return "%s %.1f" % [k, body.homes.longest[k] / 1000.0])))
	if drawn:
		_times("a picture", pictures)
	body.let_go()
	await process_frame
	kit.ok("nothing is left in the game's list", game.arena.boxes.all(func(b): return b.dead))
	if drawn:
		await _friend(lib, scene)
	if drawn:
		body.places_changed.disconnect(_other)
	lib.of("rules/guests").close(guests)
	kit.done(self)


## On a friend's computer nobody says which place is awake. It goes by where that friend is.
func _friend(lib, scene: Dictionary) -> void:
	var theirs = lib.of("body_defilade/body").new()
	theirs.far = true
	theirs.own_people = true
	theirs.setup(lib, names, game, OFFSET, {}, {}, [], scene)
	theirs.build(scene)
	kit.ok("for a friend Echo stands at once, too", theirs._stands.keys() == ["echo"] and theirs.homes._work.is_empty())
	for i in 600:
		theirs.homes.frame(0.05, [STREET + Vector2(0, 40)], 1.0, Vector2(0, 1))
		theirs.frame(0.05)
		if theirs._stands.has("street") and theirs.homes._work.is_empty():
			break
		OS.delay_msec(5)
		await process_frame
	kit.ok("and the street when they come there, without Echo", theirs._stands.keys() == ["street"] and theirs.homes._work.is_empty())
	kit.ok("with ways through it", theirs.way(STREET + Vector2(0, 40), STREET + Vector2(0, 140)) < 200.0)
	theirs.let_go()


func _times(what: String, all: Array) -> void:
	all.sort()
	print("  %s: %.2f ms in the middle, 99 of 100 below %.1f, longest %s" % [what, all[all.size() / 2], all[int(all.size() * 0.99)], all.slice(-4).map(func(x): return snappedf(x, 0.1))])


func _walks() -> void:
	var yard = kit.lib.of("body_yard/ground").new()
	yard.setup(kit.street())
	w.body.take("p1")
	w.body.put("p1", "hero", STREET + Vector2(0, -12), 0.0, {"role": "driver"})
	await _tick(10)
	# whom the houses hide, and where ways lead, as in the street by itself
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var all := 0
	var same := 0
	var ways := 0
	for i in 1500:
		var a := Vector2(dice.randf_range(-30, 30), dice.randf_range(-18, 210))
		var b := a + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(2, 25)
		if yard.is_free(a) and yard.is_free(b) and yard.is_inside(a) == "" and yard.is_inside(b) == "":
			all += 1
			for id in yard._doors:
				if yard._doors[id].open != body.doors[id].open:
					yard.door(id, body.doors[id].open)
			same += int(yard.sees(a, b) == body.sees(a + STREET, b + STREET))
			ways += int((yard.way(a, b) < INF) == (body.way(a + STREET, b + STREET) < INF))
	print("  as in the street by itself: seen %d and ways %d of %d" % [same, ways, all])
	kit.ok("houses hide the same", same > all * 0.97)
	kit.ok("ways lead the same", ways > all * 0.99)
	var d: Dictionary = w.s.doors.no_7_front_door
	var into: Vector2 = body.doors.no_7_front_door.from.lerp(body.doors.no_7_front_door.to, 0.5)
	var across: Vector2 = (body.doors.no_7_front_door.to - body.doors.no_7_front_door.from).normalized().orthogonal()
	d.locked = false
	w.doors.swing(w, "no_7_front_door", not d.open, "p1")
	await _tick(10)
	kit.ok("a door swings for eyes and feet", body.sees(into - across, into + across) == d.open and body.clear(into - across, into + across) == d.open)
	var open: bool = d.open
	if folder != "":
		w.body.put("p1", "hero", STREET + Vector2(0, 40), 0.0, {"role": "driver"})
		await _tick(20)
		await _keep("street")
	await _to(Vector2(230, -620))
	await _tick(40)
	await _to(STREET + Vector2(0, -230))
	await _tick(60)
	kit.ok("and is as it was left", body.doors.no_7_front_door.open == open and body.homes._doors.no_7_front_door.open == open and w.s.doors.no_7_front_door.open == open)


## In large steps, 60 m in one second.
func _to(at: Vector2) -> void:
	while body.where("p1").distance_to(at) > 1.0:
		var p: Vector2 = body.where("p1").move_toward(at, 60.0)
		w.body.take("p1")
		w.body.put("p1", "hero", p, (at - p).angle(), {"role": "driver"})
		w.s.heroes.p1.at = p
		w.s.heroes.p1.from = p
		await _tick(20)


func _tick(n: int) -> void:
	for i in n:
		var from := Time.get_ticks_usec()
		body.tick(0.05)
		w.tick(0.05)
		steps.append((Time.get_ticks_usec() - from) / 1000.0)
		if drawn:
			_frame(0.05)
		if i % 5 == 4:
			_turns += 1
			# draws now and then, or what waits for the graphics card piles up and stops a picture at the end
			RenderingServer.render_loop_enabled = _turns % 6 == 0 or not drawn
			await physics_frame
			await process_frame
			RenderingServer.render_loop_enabled = not drawn
		if w.places._jobs.size() > 0 or drawn and body.homes.town._all.values().any(func(p): return p.job >= 0):
			OS.delay_msec(40)			# the other core has as long as in a game


# ---------------------------------------------------------------- the picture

func _draw(lib, scene: Dictionary) -> void:
	sight = lib.of("body_defilade/sight").new()
	sight.night = true
	sight.setup(game, lib, names, body, scene.size)
	lights = lib.of("body_defilade/lights").new()
	lights.setup(game, lib, body, sight, scene)
	body.places_changed.connect(_other)
	_other(body._stands)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.1, 0.6, 0)
	game.add_child(sun)
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.rotation.x = -1.0
	camera.far = 300.0
	game.add_child(camera)


## As stage.gd has it.
func _other(all: Dictionary) -> void:
	var now := {"doors": [], "lights": []}
	for place in all.values():
		now.lights.append_array(place.get("lights", []))
	sight.places_changed()
	lights.land(now)


func _frame(dt: float) -> void:
	var from := Time.get_ticks_usec()
	var at: Vector2 = body.where("p1")
	var eyes := [{"at": at, "facing": body.facing("p1"), "wide": 1.75, "far": 32.0, "near": 3.0, "most": 0.0}]
	sight.cast(eyes)
	lights.step()
	sight.frame(dt, eyes)
	body.homes.look(w.view("p1"))
	body.homes.frame(dt, [at], 1.0, Vector2(0, 1))
	lights.frame(dt, at, w.view("p1"), [])
	pictures.append((Time.get_ticks_usec() - from) / 1000.0)


func _wait_for(place: String) -> void:
	for i in 200:
		if body.homes.town._all.has(place) and body.homes.town._all[place].ready:
			break
		await _tick(1)
	kit.ok(place + " is drawn", body.homes.town._all.get(place, {}).get("ready", false))
	kit.ok("at a distance: %.0f m" % body.homes.town.nearest, body.homes.town.nearest > 100.0)


func _keep(what: String) -> void:
	var camera: Camera3D = game.get_node("Camera")
	camera.position = body.ground(body.where("p1"), 45.0) + Vector3(0, 0, 32)
	camera.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	for on in [true, false]:
		sight.on = on
		sight._sheet.visible = on
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/homes_%s_%s.png" % [folder, what, "as_seen" if on else "all"])
	sight.on = true
	RenderingServer.render_loop_enabled = false
