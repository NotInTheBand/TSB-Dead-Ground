extends SceneTree
## A city whose blocks come and go, with the body for Defilade in a made-up game (as in far_homes.gd): its houses go into the game's
## list block by block while somebody goes through at 15 m a second, and stand there before one is close,
## or could see them on a wide screen with the camera as high as it goes.
##   godot --headless --path . --script dev/tests/city_homes.gd
## With a picture too, and pictures into the folder, if one is named:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/tests/city_homes.gd [-- friend | lived | picture <folder>]
## "lived": who lives in the houses, who roams and who drives, moved by the body for Defilade.

const OFFSET := Vector2(0, -1900)
const FROM := Vector2(2, 770)
const TO := Vector2(6, 1080)
const FAR := 119.0		# metres from the middle to a corner of a 21:9 window that shows 64 m from top to bottom, worked out for 35 degrees

var kit
var made
var game
var names
var body
var w
var lib
var steps := []
var frames := []
var late := []
var unseen := INF		# metres to the nearest house of which no picture was there
var places := 0			# things with paints of their own, at most


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	lib = kit.lib
	made = load("res://dev/tests/far_homes.gd")
	game = made.Game.new()
	names = made.Names.new()
	names.is_game = game
	root.add_child(game)
	game.add_child(game.arena)
	var scene: Dictionary = lib.json("data/scenes/map_2")
	if OS.get_cmdline_user_args().has("friend"):
		await _friend(scene)
	elif OS.get_cmdline_user_args().has("lived"):
		await _lived(scene)
	else:
		await _host(scene)
	kit.done(self)


func _put_down(at: Vector2) -> void:
	body.take("p1")
	body.put("p1", "hero", at, PI / 2.0, {"role": "driver"})
	w.s.heroes.p1.at = at
	w.s.heroes.p1.from = at


func _made_body(scene: Dictionary) -> void:
	var script := GDScript.new()		# our own person is one of ours here, because there are no soldiers
	script.source_code = "extends \"res://dead_ground/body_defilade/body.gd\"\nfunc put(id: String, kind: String, at: Vector2, f: float, look: Dictionary) -> void:\n\tsuper.put(id, \"person\" if kind == \"hero\" else kind, at, f, look)\n"
	script.reload()
	body = script.new()
	body.own_people = true
	body.setup(lib, names, game, OFFSET, {}, {}, [], scene)


func _host(scene: Dictionary) -> void:
	_made_body(scene)
	var began := Time.get_ticks_msec()
	body.build(scene)
	w = lib.of("rules/world").new()
	w.setup(lib, body, scene, [{"id": "p1", "name": "Player", "role": "driver"}], 1)
	print("  begun in %d ms: %d things in the game's list, %d weren't taken" % [Time.get_ticks_msec() - began, game.arena.boxes.size(), body.homes.missing])
	kit.ok("around Echo everything stands at once", body._stands.size() > 3 and body.homes._work.is_empty())
	_put_down(FROM)
	for i in 200:
		await _step()
		if body.homes._work.is_empty() and i > 60:
			break
	steps = []
	var first: int = game.arena.boxes.size()
	var at := FROM
	while at.distance_to(TO) > 1.0:
		at = at.move_toward(TO, 0.75)
		_put_down(at)
		await _step()
		if body.homes.town != null:
			_what_is_missing(at)
		if not body.homes._work.is_empty():
			late.append(_nearest_unfinished(at))
	var after: int = game.arena.boxes.size()
	print("  %d m, %d things more in the list, squares for the game's own ways: %d done, %d wait" % [FROM.distance_to(TO), after - first, game.anew, body.homes._ways.values().reduce(func(a, b): return a + b.size(), 0)])
	kit.ok("everything found its place", body.homes.missing == 0)
	kit.ok("no wall is missing nearer than %.0f m" % (late.min() if not late.is_empty() else INF), late.is_empty() or late.min() > 55.0)
	_times("a step of the battle", steps)
	if body.homes.town != null:
		print("  %.0f m to the nearest house without a picture, %d things with paints of their own" % [unseen, places])
	print("  longest pieces in ms: ", ", ".join(body.homes.longest.keys().map(func(k): return "%s %.1f" % [k, body.homes.longest[k] / 1000.0])))
	await physics_frame
	await physics_frame
	_as_planned(at)
	await _picture(at)
	while at.distance_to(FROM) > 1.0:
		at = at.move_toward(FROM, 0.75)
		_put_down(at)
		await _step()
	kit.ok("back again puts nothing there twice: %d" % (game.arena.boxes.size() - after), game.arena.boxes.size() - after < 1500)
	body.let_go()
	kit.ok("nothing is left in the game's list", game.arena.boxes.all(func(b): return b.dead))
	await process_frame


func _lived(scene: Dictionary) -> void:
	_made_body(scene)
	body.build(scene)
	w = lib.of("rules/world").new()
	w.setup(lib, body, scene, [{"id": "p1", "name": "Player", "role": "driver"}], 1)
	var guests: Dictionary = lib.of("rules/guests").add(w, 1)
	var town = guests.town
	var at := _open_ground(Vector2(-175, 953))
	_put_down(at)
	for i in 700:
		w.s.heroes.p1.health = 100.0
		if i == 300:
			steps = []
		await _step()
	var home: Array = town.people.all.filter(func(p): return town.dwellers.homes.has(p.home))
	kit.ok("%d at home in %d homes" % [home.size(), town.dwellers.homes.size()], home.size() > 20)
	kit.ok("each of them is somebody for this body, too", home.all(func(p): return p.state != "up" or body.men.has(p.id)))
	var calm: Array = home.filter(func(p): return p.mood < 2)
	kit.ok("and in their own house: %d of %d" % [calm.filter(func(p): return town.dwellers.homes[p.home].house.grow(6.0).has_point(p.at)).size(), calm.size()], calm.all(func(p): return town.dwellers.homes[p.home].house.grow(6.0).has_point(p.at)))
	_times("a step with all of them", steps)
	var before := {}
	var n := 0
	for id in town.dwellers.homes:
		var h: Dictionary = town.dwellers.homes[id]
		if n >= 6 or h.who.is_empty() or h.doors.is_empty() or h.house.get_center().distance_to(at) > 70.0:
			continue
		n += 1
		for one in h.who:
			before[one] = id
		var d = w.s.doors[h.doors[0]]
		var i: Dictionary = w.infected.add(w, {"id": "breaks_%d" % n, "at": [d.at.x, d.at.y], "facing": 0.0})
		w.doors.swing(w, h.doors[0], true, i.id, false)
		w.infected.wake(w, i)
		i.place = h.stands[0]
		i.last = h.stands[0]
	var there := func(one): return town.people.by_id.has(one) and town.people.by_id[one].home != before[one] and town.dwellers.homes.has(town.people.by_id[one].home) and town.dwellers.homes[town.people.by_id[one].home].house.grow(0.5).has_point(town.people.by_id[one].at)
	var ran := {}			# at any time: whoever got there may have to run on
	for i in 900:
		w.s.heroes.p1.health = 100.0
		await _step()
		if i % 10 == 0:
			for one in before:
				if there.call(one):
					ran[one] = true
		if i >= 500 and not ran.is_empty():
			break
	print("  %d houses broken into, %d people: %d got to neighbours" % [n, before.size(), ran.size()])
	kit.ok("some got to their neighbours", ran.size() > 0)
	var roams: Dictionary = w.s.crowd.get("roams", {})
	kit.ok("%d groups roam" % roams.size(), roams.size() == scene.roam.groups.size())
	print("  %d groups roam, cars on long drives: %d" % [roams.size(), town.traffic._far_ones._ways.size() if town.traffic._far_ones != null else -1])
	# a player beside a group, then where a car is about to come by: both are there for this body
	var roam = guests.crowd.roam
	var id: String = roams.keys()[0]
	var middle: Vector2 = roam.place({"herd": id, "along": 0.0, "off": 0.0})
	for i in 60:
		await _step()
	var ahead: Vector2 = roam.place({"herd": id, "along": 0.0, "off": 0.0})
	_put_down(_open_ground(ahead + middle.direction_to(ahead) * 34.0))		# they walk towards the player
	var most := 0
	for i in 300:
		w.s.heroes.p1.health = 100.0
		await _step()
		if i % 20 == 0:
			most = maxi(most, w.s.infected.keys().filter(func(o): return o.begins_with(id) and body.men.has(o)).size())
	kit.ok("%d of the group %s came to be ones that this body moves" % [most, id], most > 2)
	var trips: Array = town.traffic.trips
	var one: Dictionary = trips[0]
	var seen := false
	var went := 0.0
	var last := Vector2.INF
	_put_down(_open_ground(town.traffic._far_ones.where(one) + Vector2(town.traffic._far_ones._d.near * 0.8, 0)))
	for i in 500:
		w.s.heroes.p1.health = 100.0
		await _step()
		for t in town.traffic.trips:
			if t.car != "" and body.men.has(t.car):
				seen = true
				if t == one:
					var here: Vector2 = body.where(t.car)
					went += 0.0 if last == Vector2.INF else last.distance_to(here)
					last = here
	kit.ok("a car on a long drive comes by and drives %.0f m" % went, seen and went > 30.0)
	print("  %d of a group and a car that drove %.0f m were there" % [most, went])
	lib.of("rules/guests").close(guests)
	body.let_go()
	await process_frame


func _what_is_missing(at: Vector2) -> void:
	var streets = body.homes.town.streets
	for c in streets._cities:
		for b in c[1].values():
			if at.distance_to(at.clamp(b.rect.position, b.rect.end)) < unseen:
				for p in b.plots:
					var r: Rect2 = streets._plots.rect_of(lib.json_kept("data/plans")[p.plan], p)
					if not body.homes.town.houses.has(p.id):
						unseen = minf(unseen, at.distance_to(at.clamp(r.position, r.end)))
	if steps.size() % 20 == 0:
		places = maxi(places, _places(body.homes.town))


## The engine has room for 4,096 of them, the game's included.
func _places(n: Node) -> int:
	var out := 0
	if n is MeshInstance3D and n.mesh != null:
		for i in n.mesh.get_surface_count():
			var paint = n.get_active_material(i)
			if paint is ShaderMaterial and paint.shader.code.contains("instance uniform"):
				out = 1
	for c in n.get_children():
		out += _places(c)
	return out


## Metres to the next house of which a part still waits.
func _nearest_unfinished(at: Vector2) -> float:
	var best := INF
	for one in body.homes._work:
		if one[0] == "solid":
			best = minf(best, at.distance_to(Vector2(one[1].at.x, one[1].at.z)))
	return best


func _step() -> void:
	var from := Time.get_ticks_usec()
	body.tick(0.05)
	w.tick(0.05)
	steps.append((Time.get_ticks_usec() - from) / 1000.0)
	if body.homes.town != null:
		body.homes.looks = body.where("p1")
		body.homes.reach = FAR
		for i in 3:
			from = Time.get_ticks_usec()
			body.homes.frame(0.016, [body.where("p1")], 1.0, Vector2(0, 1))
			frames.append((Time.get_ticks_usec() - from) / 1000.0)
	if w.places._jobs.size() > 0:
		OS.delay_msec(30)			# the other core has as long as in a game
	if steps.size() % 10 == 0:
		await process_frame


## The rays of the made-up game and the plan of the rules know the same walls.
func _as_planned(at: Vector2) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var all := 0
	var same := 0
	for i in 3000:
		var a := at + Vector2(dice.randf_range(-60, 60), dice.randf_range(-60, 60))
		var b := a + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(2, 25)
		if body.plan.is_free(a) and body.plan.is_free(b) and body.plan.is_inside(a) == "" and body.plan.is_inside(b) == "":
			all += 1
			same += int(body.plan.sees(a, b) == body.sees(a, b))
	kit.ok("houses hide what the plan says: %d of %d" % [same, all], all > 500 and same > all * 0.95)		# eyes are higher than a small car, and trunks and lamp posts are thin


func _picture(at: Vector2) -> void:
	if body.homes.town == null:
		return
	_times("a picture of ours", frames)
	kit.ok("no house was missing in the picture: the nearest %.0f m away" % unseen, unseen > FAR)
	kit.ok("things with paints of their own: %d at most" % places, places > 200 and places < 1800)
	var town = body.homes.town
	kit.ok("houses are drawn: %d" % town.houses.size(), town.houses.size() > 40 and town.streets.awake.size() > 5)
	kit.ok("their doors too", not town.doors.is_empty())
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		return
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.1, 0.6, 0)
	game.add_child(sun)
	var camera := Camera3D.new()
	camera.rotation.x = -1.0
	camera.far = 400.0
	game.add_child(camera)
	camera.position = body.ground(at, 60.0) + Vector3(0, 0, 40)
	camera.make_current()
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(args[1] + "/city.png")


## On a friend's computer the picture says which block is there, so this needs one.
func _friend(scene: Dictionary) -> void:
	body = lib.of("body_defilade/body").new()
	body.far = true
	body.own_people = true
	body.setup(lib, names, game, OFFSET, {}, {}, [], scene)
	body.build(scene)
	kit.ok("around Echo everything stands for a friend, too: %d places" % body._stands.size(), body._stands.size() > 3 and body.homes._work.is_empty())
	var seen := {}
	for at in [FROM, FROM + Vector2(0, 150), TO]:
		for i in 900:
			body.homes.frame(0.016, [at], 1.0, Vector2(0, 1))
			body.frame(0.016)
			OS.delay_msec(2)
			if i % 10 == 0:
				await process_frame		# what went is only deleted between two pictures
			if i > 150 and body.homes._work.is_empty():
				break
		var here: Array = body._stands.keys()
		kit.ok("%s: %d places stand" % [at, here.size()], here.size() > 5 and here.all(func(id): return body.plan.far.all.has(id) if "all" in body.plan.far else true))
		seen[at] = here
	kit.ok("others than at first", seen[FROM] != seen[TO])
	kit.ok("no house brings trees of its own", body.homes.town.streets._moulds.values().all(func(m): return m.rest.size() + m.inside.size() < 45))
	# from open ground to open ground 40 m on, all around
	var ways := 0
	var asked := 0
	for a in 12:
		var from := _open_ground(TO + Vector2.from_angle(a * TAU / 12.0) * 12.0)
		var to := _open_ground(TO + Vector2.from_angle(a * TAU / 12.0 + 1.0) * 45.0)
		if from != Vector2.INF and to != Vector2.INF:
			asked += 1
			ways += int(body.way(from, to) < 200.0)
	kit.ok("ways through the streets: %d of %d" % [ways, asked], asked >= 8 and ways >= asked - 1)
	body.let_go()
	await process_frame


func _open_ground(at: Vector2) -> Vector2:
	for r in 14:
		for k in 8:
			var p := at + Vector2.from_angle(k * TAU / 8.0) * r
			if body.plan.is_free(p) and body.plan.is_inside(p) == "":
				return p
	return Vector2.INF


func _times(what: String, all: Array) -> void:
	all.sort()
	print("  %s: %.2f ms in the middle, 99 of 100 below %.1f, longest %s" % [what, all[all.size() / 2], all[int(all.size() * 0.99)], all.slice(-4).map(func(x): return snappedf(x, 0.1))])
