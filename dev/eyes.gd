extends SceneTree
## Pictures of whoever sees for a player, of grabs, of tracks and of what lies beyond the walls, and how long the eyes take:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/eyes.gd -- <folder> [moment ...]

const ALL := ["men", "men_front", "grab_me", "grab_them", "edge_north", "edge_west", "edge_low", "tracks", "field", "real_grab"]
const MEN := {"men": {"zakhar": {"player": "p1"}, "timur": {"player": "p1"}, "lyosha": {"player": "p1"}, "kostya": {"player": "p1"}}}

var yard
var folder := "/tmp/eyes"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred(args.slice(1))


func _go(only: Array) -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	yard.set_script(load("res://dev/yard_with_all.gd"))
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.quality = 0 if only.has("low") else 1
	yard._settings()
	for m in ALL:
		if m in only or only.filter(func(n): return n != "low").is_empty():
			await call("_" + m)
	quit()


func _begin(scene: String, kept := {}) -> void:
	yard.which = scene
	if "kept" in yard:
		yard.kept = kept
	yard.begin()
	yard.voices.wipe()
	yard.picture.zoom = 34.0


func _put(at: Vector2, to: Vector2) -> void:
	yard.ground.take("p1")
	yard.ground.put("p1", "hero", at if yard.ground.is_free(at) else yard.ground._free_beside(at), (to - at).angle(), {"role": "driver"})
	yard.wish({"do": "look", "at": [to.x, to.y], "keep": true})
	yard.picture._first = true


func _run(seconds: float, drawn := 5) -> void:
	for i in int(seconds / 0.05):
		yard._step()
		yard.picture.bottom = yard._card_top()
		yard.picture.frame(0.025, 0.5)
		yard.picture.frame(0.025, 1.0)
		if i % drawn == 0:
			await process_frame


func _keep(m: String) -> void:
	yard.first.visible = false
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, m])
	print(m, ": %d draw calls" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


# ------------------------------------------------------------------ whoever sees for this player

func _men() -> void:
	_begin("echo_home", MEN)
	await _run(4.0, 20)
	yard.wish({"do": "look", "at": [-12, 2], "keep": true})
	await _run(2.0)
	yard.picture.zoom = 46.0
	await _run(1.0)
	print("eyes: ", yard.picture.view.get("eyes", []).size())
	await _keep("men")
	await _measure("the camp")
	_begin("cooper_street")
	await _run(0.5)
	await _measure("the street")


func _men_front() -> void:
	_begin("front", MEN)
	_put(Vector2(1.5, 100), Vector2(0, 122))
	for id in MEN.men:
		yard.guests.crew.world.men[id].at = Vector2(4, 102)
	yard.wish({"do": "go", "at": [0, 116], "run": false})
	await _run(9.0)
	yard.picture.zoom = 46.0
	await _run(1.0)
	print("eyes: ", yard.picture.view.get("eyes", []).size())
	await _keep("men_front")


## One picture's work for the processor, with 1 and with 5 pairs that all walk and turn.
func _measure(where: String) -> void:
	var sight = yard.picture.sight
	var at := Vector2(0, 0) if where == "the camp" else Vector2(0, 45)
	for many in [0, 4]:
		var took := 0
		for i in 200:
			var others := []
			for n in many:
				others.append({"at": at + Vector2(-6 + 4 * n, 3 + 0.02 * i), "facing": n + 0.03 * i, "wide": 1.75, "far": 32.0, "near": 3.0})
			var t := Time.get_ticks_usec()
			sight.look(at + Vector2(0, 0.02 * i), 0.03 * i, {"wide": 1.75, "far": 32.0, "near": 3.0}, 0.5, others)
			took += Time.get_ticks_usec() - t
		await process_frame
		var from := Time.get_ticks_usec()
		for i in 40:
			await process_frame
		print("%d pairs of eyes, in %s: %.2f ms for the processor in each picture, %.1f ms for all of a picture as it stands" % [many + 1, where, took / 200000.0, (Time.get_ticks_usec() - from) / 40000.0])


# ------------------------------------------------------------------ who holds whom

func _grab(me_too: bool) -> void:
	_begin("cooper_street")
	var w = load("res://dev/stand_in.gd").new()
	w.setup(yard.lib, yard.ground, yard.scene(), yard.players, 1)
	yard.world = w
	w.others.clear()
	w.place(Vector2(0, 21), 1.2)
	w.weapon = "crowbar"
	var one := func(id: String, kind: String, at: Vector2, facing: float, act: String, look: Dictionary, state: String):
		w.others[id] = {"kind": kind, "type": "stander" if kind == "infected" else kind, "at": at, "facing": facing, "act": act, "look": look, "state": state}
	if me_too:
		w.state = "grabbed"
		w.act = "hit"
		one.call("a", "infected", Vector2(0.5, 21.6), -2.27, "grab", {"clothes": "coat_grey"}, "grab")
	else:
		one.call("p2", "hero", Vector2(-0.6, 26), 0.4, "hit", {"role": "medic", "weapon": "pistol"}, "grabbed")
		w.friends = [{"id": "p2", "name": "Okafor", "role": "medic", "health": 80, "state": "grabbed", "left": 0, "seen": true, "heard": null}]
		one.call("a", "infected", Vector2(0.1, 26.2), -2.9, "grab", {"clothes": "soldier"}, "grab")
		one.call("b", "infected", Vector2(-0.9, 26.7), -1.1, "grab", {"clothes": "work_blue"}, "grab")
		one.call("woman", "person", Vector2(2.5, 27), 2.0, "struggle", {"model": "woman_a", "coat": "#6b5a4a", "legs": "#2f3036", "hat": ""}, "held")
		one.call("c", "infected", Vector2(3.1, 27.4), -2.5, "grab", {"model": "man_a", "coat": "#6f5550", "legs": "#2f3036", "hat": ""}, "grab")
		one.call("d", "infected", Vector2(0.4, 31), -1.6, "come", {"clothes": "coat_brown"}, "awake")
	yard.picture._first = true
	await _run(1.6)


func _grab_me() -> void:
	await _grab(true)
	await _keep("grab_me")


func _grab_them() -> void:
	await _grab(false)
	await _keep("grab_them")


# ------------------------------------------------------------------ beyond the walls

func _edge(m: String, at: Vector2, to: Vector2, zoom := 34.0) -> void:
	_begin("cooper_street")
	_put(at, to)
	yard.picture.zoom = zoom
	await _run(2.0)
	await _keep(m)


func _edge_north() -> void:
	await _edge("edge_north", Vector2(0, -12), Vector2(-8, -3))


func _edge_west() -> void:
	await _edge("edge_west", Vector2(-13, 0), Vector2(-5, 3), 44.0)


func _edge_low() -> void:
	await _edge("edge_low", Vector2(33, 100), Vector2(34, 80), 40.0)


func _field() -> void:
	_begin("echo_home")
	_put(Vector2(-70, 30), Vector2(-60, 20))
	await _run(1.5)
	await _keep("field")


# ------------------------------------------------------------------ tracks

func _tracks() -> void:
	_begin("cooper_street")
	_put(Vector2(-10, 4), Vector2(8, 6))
	yard.wish({"do": "go", "at": [9, 4], "run": false})
	await _run(8.0, 20)
	yard.picture.news([{"kind": "tracks", "points": range(12).map(func(i): return [90000 + i, 9.0 - i * 1.1, 8.0, PI, "steps", 0.9, 300.0, "limps", 60])},
		{"kind": "tracks", "points": range(10).map(func(i): return [90100 + i, -10.0 + i * 1.1, 10.0, 0.0, "drag", 0.9, 300.0, "", -1])},
		{"kind": "tracks", "points": range(7).map(func(i): return [90200 + i, -10.0 + i * 3.0, 12.4, 0.0, "car", 0.9, 300.0, "", -1])}])
	yard.wish({"do": "look", "at": [0, 8], "keep": true})
	await _run(1.0)
	await _keep("tracks")


## The rules themselves: one of them grabs one's own person.
func _real_grab() -> void:
	_begin("cooper_street")
	await _run(1.0, 20)
	var w = yard.world
	w.infected.add(w, {"id": "x", "kind": "stander", "at": Vector2(1.5, -11), "facing": -2.3, "look": {"clothes": "coat_grey"}, "lying": false})
	yard.wish({"do": "look", "at": [1.5, -11], "keep": true})
	for i in 300:
		await _run(0.05)
		if yard.picture._held.has("p1"):
			break
	await _run(0.5)
	print("held: ", yard.picture._held)
	await _keep("real_me")
