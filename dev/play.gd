extends SceneTree
## Plays the start of the scene with the real rules and nobody at the keyboard, and takes pictures on the way.
##   godot --path . --script dev/play.gd -- <folder>

var yard
var folder := "/tmp/play"
var n := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred()


func _go() -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	await process_frame
	yard.set_process(false)
	yard.menu.set.name = "Hartley"
	yard.begin()
	await _for(3.0, [0, -2])
	_keep("wakes")
	await _for(1.5, [-14, 2])
	_wish({"do": "use", "target": "spade_wall", "how": ""})
	await _for(11.0, [-14, 2])
	_keep("spade")
	await _for(4.0, [-12, -6])
	_keep("number_35")
	_wish({"do": "attack", "target": "number_35"})
	await _for(8.0, [-12, -6])
	_keep("blow")
	_wish({"do": "use", "target": "yard_gate", "how": ""})
	await _for(16.0, [0, 20])
	_keep("gate")
	_wish({"do": "go", "at": [1.5, 24], "run": false})
	await _for(8.0, [1, 40])
	_keep("street")
	_wish({"do": "attack", "target": "street_1"})
	await _for(7.0, [1, 34])
	_keep("fight")
	await _for(8.0, [-3, 30])
	_keep("after")
	print("end: ", yard.world.over, " ", yard.world.time)
	quit()


func _wish(w: Dictionary) -> void:
	var no: String = yard.world.wish("p1", w)
	print(w, " -> ", no if no != "" else "yes")


func _for(seconds: float, look: Array) -> void:
	_wish({"do": "look", "at": look})
	for i in int(seconds / 0.05):
		if not yard.running:
			break
		yard._step()
		yard.picture.bottom = yard._card_top()
		yard.picture.frame(0.025, 0.5)
		yard.picture.frame(0.025, 1.0)
		if i % 5 == 0:
			await process_frame
	await process_frame
	await process_frame


func _keep(m: String) -> void:
	n += 1
	root.get_texture().get_image().save_png("%s/%d-%s.png" % [folder, n, m])
	print(m, " at ", yard.picture.view.me.at, " ", yard.picture.view.me.state, " ", yard.picture.view.me.weapon.id)
