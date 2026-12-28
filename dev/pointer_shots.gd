extends "res://dev/shots.gd"
## Pictures of the pointer, the edges and signs of things and the way to a goal, at the lightest and darkest places:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 --script dev/pointer_shots.gd -- <folder>
## The pointer is drawn into the window here, because the system's own isn't part of a picture.


func _go() -> void:
	only = ["nothing"]		# sets the Yard up without a picture of its own
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.set_process(false)
	await _wait(4)
	yard.menu.set.quality = 1
	yard._settings()
	yard.menu.shut()
	yard._stop()
	yard.ground = lib.of("body_yard/ground").new()
	yard.ground.setup(yard.scene())
	world = load("res://dev/stand_in.gd").new()
	yard.players = [{"id": "p1", "name": "Hartley", "role": "driver"}]
	world.setup(lib, yard.ground, yard.scene(), yard.players, 1)
	yard.world = world
	yard._picture()
	yard.cursor.drawn = true
	if OS.get_cmdline_user_args().has("sheet"):
		_sheet()
		quit()
		return
	await _yard()
	await _at("snow_spade", "spade_wall", Vector2(0, 30))
	await _at("snow_walk", "", Vector2(0, 30), Vector2(0.3, 0.75))
	await _at("shade_walk", "", Vector2(-60, -60), Vector2(0.8, 0.6))
	await _at("no_way", "", Vector2(4, -13), Vector2(0.4, 0.1))
	yard.picture.effects.clicked(yard.picture.ground_at(Vector2(root.size) * Vector2(0.3, 0.75)), Color("#6fb0ff"))
	yard.picture.effects.clicked(yard.picture.ground_at(Vector2(root.size) * Vector2(0.8, 0.6)), Color("#6fb0ff"))
	yard.picture.frame(0.15, 1.0)
	await _at("clicked", "", Vector2(0, 30), Vector2(0.5, 0.75))
	await _street()
	await _at("street_door", "yard_gate", Vector2(0, 60))
	world.others.near = {"kind": "infected", "type": "stander", "at": Vector2(2.6, 30.6), "facing": -1.6, "act": "come", "look": {"clothes": "work_blue"}, "state": "awake"}
	await _run(0.3)
	await _at("infected", "near", Vector2(0, 60))
	await _house()
	await _at("house", "cupboard_7", Vector2(-13, 90))
	await _at("house_dark", "", Vector2(-13, 90), Vector2(0.15, 0.5))
	await _stand(Vector2(10.5, 111), Vector2(17, 107))
	await _at("workshop", "stove_1", Vector2(0, 60))
	quit()


func _at(name: String, id: String, goal: Vector2, share := Vector2.INF) -> void:
	var p = yard.picture
	var on: Vector2 = p.on_screen(id) if id != "" else Vector2(root.size) * share
	if on == Vector2.INF:
		print(name, ": not in the picture")
		on = Vector2(root.size) * 0.5
	var hit: Dictionary = p.pick(on)
	print(name, " ", hit)
	p.over = hit
	p.way.goal = {"id": "x", "text": "", "at": goal}
	yard.cursor.at = on
	yard.cursor.show_shape(yard.cursor.for_verb(hit.verb))
	yard.voices.hint(yard._label_of(hit), on)
	for i in 12:
		p._find_grips()
		p.frame(0.0 if name == "clicked" else 0.03, 1.0)
	await _wait(3)
	_keep(name)


## All shapes on snow, in shade and on black, in the size for this window and twice as large.
func _sheet() -> void:
	var P = yard.cursor
	P._drawing("")
	var names: Array = P.drawings.keys()
	var sheet := Image.create_empty(names.size() * 60, 3 * 90, false, Image.FORMAT_RGBA8)
	for row in 3:
		sheet.fill_rect(Rect2i(0, row * 90, sheet.get_width(), 90), [Color("#dfe6ee"), Color("#2b3848"), Color("#0b0f13")][row])
		for i in names.size():
			var im: Image = P.picture(names[i], 32 if row == 2 else 48).get_image()
			im.convert(Image.FORMAT_RGBA8)
			sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(i * 60 + 5, row * 90 + 5))
	sheet.save_png(folder + "/sheet.png")
