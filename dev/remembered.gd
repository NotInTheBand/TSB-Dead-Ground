extends SceneTree
## The remembered picture of the body for Defilade beside the Yard's, without the game: the same street, the same moment,
## once with the Yard's own sight and once drawn as if everything were seen, with body_defilade/shade.gdshader over it and
## the copies of body_defilade/ghosts.gd in it. Walls are bodies here, as there.
##   xvfb-run -a godot --path . --resolution 1280x720 --script dev/remembered.gd -- <folder> [night] [crowd]
## `crowd`: 60 people, and what our part of a picture costs.

var lib
var world
var ground
var picture
var scene := {}
var body
var sight
var ghosts
var memory
var folder := ""
var times := []


## What sight.gd and ghosts.gd ask of the body in the game.
class Body:
	var WALLS := 1
	var EYES := 1.55
	var game: Node3D
	var offset := Vector2.ZERO
	var doors := {}
	var houses := []
	var men := {}
	func ground(p: Vector2, above := 0.0) -> Vector3: return Vector3(p.x, above, p.y)
	func flat(p: Vector3) -> Vector2: return Vector2(p.x, p.z)
	func everybody() -> Array: return []


class Man:
	var fig
	var shown := true
	func body_of(): return self if is_instance_valid(fig) else null
	func skeleton(): return fig
	func show(yes: bool) -> void: shown = yes


class Names:
	func can(part: String) -> bool: return part == "copies"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else "/tmp/remembered"
	DirAccess.make_dir_recursive_absolute(folder)
	lib = load("res://dead_ground/lib.gd").new()
	_go.call_deferred(args)


func _go(args: Array) -> void:
	scene = lib.json("data/scenes/cooper_street")
	if not "night" in args:
		scene.light = {"hour": 14, "dark": 0.2}
	ground = lib.of("body_yard/ground").new()
	ground.setup(scene)
	world = load("res://dev/stand_in.gd").new()
	world.setup(lib, ground, scene, [{"id": "p1", "name": "Hartley", "role": "driver"}], 1)
	for id in world.others.keys():
		if not id in ["street_1", "street_2", "street_3"]:
			world.others.erase(id)
	picture = lib.of("body_yard/picture").new()
	root.add_child(picture)
	picture.sounds = lib.of("body_yard/sounds").new()
	picture.setup(lib, scene, {"quality": 1})
	_build()
	if "crowd" in args:
		await _crowd()
		quit()
		return
	# never seen, and what one looks at
	world.others.street_1.at = Vector2(3.0, 32.0)
	world.others.street_2.at = Vector2(-2.5, 29.0)
	world.others.lies = {"kind": "infected", "type": "stander", "at": Vector2(0.5, 30.5), "facing": 0.4, "act": "lie", "look": {"clothes": "work_blue"}, "state": "dead"}
	await _stand(Vector2(0, 21), Vector2(0, 30), 1.5)
	await _both("1_looked_at")
	# turned away: the soft edge has just gone over it
	world.wish("p1", {"do": "look", "at": [14, 20]})
	await _run(0.5)
	await _both("2_just_looked_away")
	# they went on, and nobody saw it. A door opened
	world.others.street_1.at = Vector2(-4.0, 36.0)
	await _run(3.0)
	await _both("3_long_looked_away")
	world.wish("p1", {"do": "look", "at": [0, 30]})
	await _run(1.0)
	await _both("4_looked_at_again")
	print("rays ", sight.rays_cast, " houses not known ", sight._houses.size(), " at x 8.5 z 25: ", sight._roofs.get_pixelv(sight._on_map(Rect2(12, 25, 1, 1)).position), " -12: ", sight._roofs.get_pixelv(sight._on_map(Rect2(-12, 25, 1, 1)).position), sight._houses)
	sight.let_go()
	ghosts.forget()
	quit()


func _build() -> void:
	var space := Node3D.new()
	root.add_child(space)
	for w in scene.walls:
		if w.get("hides", true):
			_wall(space, Vector2(w.from[0], w.from[1]), Vector2(w.to[0], w.to[1]))
	for b in scene.buildings:
		if not b.get("enter", false):
			_solid(space, Vector2(b.rect[0] + b.rect[2] / 2.0, b.rect[1] + b.rect[3] / 2.0), Vector2(b.rect[2], b.rect[3]), 0.0)
	for p in scene.props:
		if p.get("blocks", "none") == "both":
			_solid(space, Vector2(p.at[0], p.at[1]), Vector2(p.size[0], p.size[1]), p.get("turn", 0.0))
	body = Body.new()
	body.game = space
	for b in scene.buildings:
		body.houses.append([b.id, Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])])
	for d in scene.doors:
		body.doors[d.id] = {"from": Vector2(d.from[0], d.from[1]), "to": Vector2(d.to[0], d.to[1]), "open": d.open}
	var names := Names.new()
	sight = lib.of("body_defilade/sight").new()
	sight.setup(root, lib, names, body, scene.size)
	ghosts = lib.of("body_defilade/ghosts").new()
	ghosts.setup(space, lib, names, body)
	memory = lib.of("rules/memory").new()
	_ours(false)


func _wall(space: Node3D, a: Vector2, b: Vector2) -> void:
	_solid(space, (a + b) / 2.0, Vector2(a.distance_to(b), 0.06), (b - a).angle())


func _solid(space: Node3D, at: Vector2, size: Vector2, turn: float) -> void:
	var one := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(size.x, 3.0, size.y)
	one.add_child(shape)
	space.add_child(one)
	one.position = Vector3(at.x, 1.5, at.y)
	one.rotation.y = -turn


## Which of the two is drawn.
func _ours(yes: bool) -> void:
	sight.on = yes
	sight._sheet.visible = yes
	ghosts.host.visible = yes
	RenderingServer.global_shader_parameter_set("sight_how", Vector4(32, 3, 0.0 if yes else 1.0, 0.0 if yes else 0.55))
	for id in picture._figures:
		var f = picture._figures[id]
		f.fig.visible = f.live or not yes
	for n in picture.camera.get_children():
		n.visible = not yes


func _run(seconds: float) -> void:
	for i in int(seconds / 0.05):
		# drawing is slow on a computer without a graphics card. A few pictures are enough for the map of what was seen
		RenderingServer.render_loop_enabled = i % (6 if world.others.size() < 20 else 25) == 0
		ground.tick(0.05)
		world.tick(0.05)
		var v: Dictionary = world.view("p1")
		# before the Yard freezes them
		body.men = {}
		for id in picture._figures:
			var m := Man.new()
			m.fig = picture._figures[id].fig
			m.shown = picture._figures[id].live
			body.men[id] = m
		memory.keep(v, ground.sees)
		var start := Time.get_ticks_usec()
		ghosts.show_view(v, memory.stale())
		var copied := Time.get_ticks_usec() - start
		picture.show_view(v, ground.sees)
		for k in 3:
			await physics_frame
			var me: Dictionary = v.me
			var eyes := [{"at": Vector2(me.at[0], me.at[1]), "facing": me.facing, "wide": me.sight.wide, "far": me.sight.far, "near": me.sight.near}]
			sight.cast(eyes)
			var cast: int = sight.took
			picture.frame(0.0166, (k + 1) / 3.0)
			sight.on = true
			sight.frame(0.0166, eyes)
			start = Time.get_ticks_usec()
			ghosts.frame(0.0166, sight)
			times.append([cast, sight.took - cast, Time.get_ticks_usec() - start + (copied if k == 0 else 0)])
			sight._sheet.visible = ghosts.host.visible
	RenderingServer.render_loop_enabled = true
	await process_frame


func _stand(at: Vector2, look: Vector2, seconds: float) -> void:
	world.place(at, (look - at).angle())
	picture._first = true
	await _run(seconds)


func _both(n: String) -> void:
	var out := []
	for ours in [false, true]:
		_ours(ours)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		out.append(root.get_texture().get_image())
	_ours(false)
	var half := Image.create_empty(out[0].get_width() * 2, out[0].get_height(), false, Image.FORMAT_RGB8)
	for i in 2:
		out[i].convert(Image.FORMAT_RGB8)
		half.blit_rect(out[i], Rect2i(Vector2i.ZERO, out[i].get_size()), Vector2i(out[0].get_width() * i, 0))
	half.save_png("%s/%s.png" % [folder, n])
	print(n, ": copies ", ghosts.copies())


func _crowd() -> void:
	for i in 60:
		world.others["c%d" % i] = {"kind": "infected", "type": "stander", "at": Vector2(-5 + (i % 10) * 1.1, 25 + (i / 10) * 1.6), "facing": 1.57, "act": "stand", "look": {"clothes": "soldier"}, "state": ""}
	await _stand(Vector2(0, 20), Vector2(0, 30), 1.0)
	times = []
	for turn in 4:
		world.wish("p1", {"do": "look", "at": [14, 16] if turn % 2 == 0 else [0, 30]})
		await _run(1.5)
	_tell()


func _tell() -> void:
	for i in 3:
		var one := times.map(func(t): return t[i])
		one.sort()
		var sum := 0
		for x in one:
			sum += x
		print("%s: %d us on average, %d in the middle, %d in the slowest of 100, %d at most" % [["rays", "sight in a picture", "copies"][i], sum / one.size(), one[one.size() / 2], one[int(one.size() * 0.99)], one[-1]])
