extends SceneTree
## What the picture draws of sight and snow, as far as it can be asked without a window: several pairs of eyes, the land
## behind the walls, who holds whom, and tracks.

var kit = load("res://dev/tests/kit.gd").new()


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_eyes()
	_beyond()
	_tracks()
	await _picture()
	kit.done(self)


func _eyes() -> void:
	var scene: Dictionary = kit.field({"walls": [{"from": [-5, 5], "to": [5, 5], "height": 3.0, "kind": "yard", "hides": true, "stops": true}],
		"doors": [{"id": "d", "from": [5, 5], "to": [8, 5], "open": false}]})
	var host := Node.new()
	root.add_child(host)
	var sight = kit.lib.of("body_yard/sight").new()
	sight.setup(scene, host, 0.0)
	var own := {"wide": 1.0, "far": 20.0, "near": 3.0}
	sight.look(Vector2.ZERO, PI / 2, own, 0.0)
	kit.ok("sees up to the wall", sight.has(Vector2(0, 4)) and not sight.has(Vector2(0, 8)))
	kit.ok("and nothing behind the back", not sight.has(Vector2(0, -8)) and sight.has(Vector2(0, -2)))
	var man := {"at": Vector2(0, 12), "facing": -PI / 2, "wide": 1.0, "far": 20.0, "near": 3.0}
	sight.look(Vector2.ZERO, PI / 2, own, 0.0, [man])
	kit.ok("somebody behind the wall sees that side for us", sight.has(Vector2(0, 8)) and not sight.has(Vector2(0, -8)))
	kit.ok("a shut door hides", not sight.has(Vector2(6.5, 4.0)))
	var all := []
	for i in 4:
		all.append({"at": Vector2(-20 + 3 * i, -20), "facing": -PI / 2, "wide": 1.0, "far": 10.0, "near": 1.0})
	for i in 3:		# not all are looked through in one picture
		sight.look(Vector2(0.01 * i, 0), PI / 2, own, 0.0, all)
	kit.ok("five pairs after a few pictures", all.all(func(e): return sight.has(e.at + Vector2(0, -5))))
	sight.look(Vector2.ZERO, PI / 2, own, 0.0, all + all)
	kit.ok("more than five don't hurt", sight.has(Vector2(0, 4)))
	sight.look(Vector2.ZERO, PI / 2, own, 0.0, [])
	kit.ok("whoever is gone sees nothing for us", not sight.has(Vector2(-20, -25)))
	sight.let_go()
	host.free()


## Nothing of what is only to look at may stand where somebody can walk.
func _beyond() -> void:
	for name in ["cooper_street", "echo_home", "the_van"]:
		var scene: Dictionary = kit.lib.json("data/scenes/" + name)
		var ground = kit.lib.of("body_yard/ground").new()
		ground.setup(scene)
		for d in scene.get("doors", []):
			ground.door(d.id, not d.has("stays"))
		var host := Node3D.new()
		var beyond = kit.lib.of("body_yard/beyond").new()
		beyond.make(host, scene, kit.lib.of("body_yard/kit"), null)
		var from := Vector2(scene.start[0][0], scene.start[0][1])
		var size := Rect2(scene.size[0], scene.size[1], scene.size[2] - scene.size[0], scene.size[3] - scene.size[1])
		var dice := RandomNumberGenerator.new()
		dice.seed = 3
		var walks := 0
		var wrong := 0
		for i in 250:
			var at := size.position + Vector2(dice.randf(), dice.randf()) * size.size
			if ground.is_free(at) and ground.way(from, at) < INF:
				walks += 1
				if beyond.off(at) > 2.9:
					wrong += 1
		kit.ok("%s: %d places to walk, %d of them taken for the land behind the walls" % [name, walks, wrong], walks > 20 and wrong == 0)
		kit.ok(name + ": something stands behind the walls", host.get_child_count() == 1)
		host.free()


## Without a window the engine keeps nothing of what lies in a MultiMesh, so only its places can be asked.
func _tracks() -> void:
	var tracks = kit.lib.of("body_yard/tracks").new()
	root.add_child(tracks)
	tracks.setup(0.05)
	var one := func(n: int, gait := "", what := "steps") -> Array: return [n, 1.0, 2.0, 0.0, what, 0.5, 100.0, gait, -1]
	tracks.told({"points": [one.call(4), one.call(5, "", "car"), one.call(6, "", "drag")]}, 10.0)
	kit.ok("three tracks", tracks.multimesh.visible_instance_count == 7)
	tracks.told({"points": [one.call(4, "limps")]}, 12.0)
	kit.ok("the same number again replaces it", tracks.multimesh.visible_instance_count == 7)
	tracks.told({"points": range(3000).map(func(n): return one.call(n + 100000))}, 12.0)
	kit.ok("never more than fit", tracks.multimesh.visible_instance_count <= tracks.MOST)
	tracks.told({"all": true, "points": [one.call(2)]}, 12.0)
	kit.ok("all anew", tracks.multimesh.visible_instance_count == 3)
	tracks.free()


func _picture() -> void:
	var scene: Dictionary = kit.field({"start": [[0, 0, 0]]})
	var picture = kit.lib.of("body_yard/picture").new()
	root.add_child(picture)
	picture.sounds = kit.lib.of("body_yard/sounds").new()
	picture.setup(kit.lib, scene, {"quality": 0})
	var ground = kit.lib.of("body_yard/ground").new()
	ground.setup(scene)
	var w = load("res://dev/stand_in.gd").new()
	w.setup(kit.lib, ground, scene, [{"id": "p1", "name": "One", "role": "driver"}], 1)
	w.place(Vector2.ZERO, 0.0)
	w.others = {"near": {"kind": "person", "at": Vector2(6, 0), "facing": 0.0, "act": "struggle", "look": {"model": "man_a", "coat": "#6b5a4a"}, "state": "held"}}
	for i in 3:
		w.others["x%d" % i] = {"kind": "infected", "type": "stander", "at": Vector2(6.3, 0.1 * i), "facing": 3.1, "act": "grab", "look": {}, "state": "grab"}
	w.others.far = {"kind": "infected", "type": "stander", "at": Vector2(12, 0), "facing": 3.1, "act": "grab", "look": {}, "state": "grab"}
	for i in 30:
		picture.show_view(w.view("p1"), ground.sees)
		picture.frame(0.05, 1.0)
	kit.ok("three hold one, and the one far away holds nobody", picture._held.size() == 1 and picture._held.get("near", []).size() == 3)
	var at := []
	for id in ["near", "x0", "x1", "x2"]:
		at.append(Vector2(picture._figures[id].fig.position.x, picture._figures[id].fig.position.z))
	var least := INF
	for i in 4:
		for j in i:
			least = minf(least, at[i].distance_to(at[j]))
	kit.ok("nobody stands in anybody (%.2f m)" % least, least > 0.9)
	w.others.near.state = "up"
	w.others.near.act = "stand"
	for i in 3:
		w.others["x%d" % i].act = "come"
	for i in 30:
		picture.show_view(w.view("p1"), ground.sees)
		picture.frame(0.05, 1.0)
	kit.ok("let go: nobody holds, and they stand where they are", picture._held.is_empty() and picture._figures.x1.fig.position.distance_to(Vector3(6.3, 0, 0.1)) < 0.05)
	var v: Dictionary = w.view("p1")
	v.eyes = [{"who": "p1", "x": 0.0, "z": 0.0, "look": 0.0, "width": 1.7, "far": 30.0, "ear": 3.0}, {"who": "m", "x": -10.0, "z": 0.0, "look": PI, "width": 1.7, "far": 15.0, "ear": 3.0}]
	for i in 30:
		picture.show_view(v, ground.sees)
		picture.frame(0.05, 1.0)
	kit.ok("the picture has a hired man's eyes", picture.sight.has(Vector2(-18, 0)))
	picture.let_go()
	picture.queue_free()
	await process_frame
