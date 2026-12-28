extends "res://survival/tests/people/day_before.gd"
## Pictures of the day before:  xvfb-run -a godot --path . --rendering-driver opengl3 --script survival/tests/people/show_day_before.gd -- <folder>

var camera


func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	start(2)
	camera = load(DIR + "tests/people/camera.gd").new()
	camera.setup(self, folder, w, traffic)
	w.tell("radio_off", {})
	w.who.p1.at = Vector2(-84, -184)
	w.who.p2.at = Vector2(-80, -186)
	run(48.0, _follow)
	await camera.shoot("day-1-north", Vector2(-62, -196), 0.7)
	w.who.p1.at = Vector2(92, -62)
	w.who.p2.at = Vector2(94, -65)
	run(150.0, _follow)
	await camera.shoot("day-2-jam", Vector2(125, -40), 0.55)
	w.who.p1.at = Vector2(232, 10)
	w.who.p2.at = Vector2(231, 14)
	w.who.p1.look = 0.0
	w.who.p2.look = 0.0
	run(27.0, _follow)
	await camera.shoot("day-3-square", Vector2(245, 8), 1.0)
	_clear()
	quit()


func _follow() -> void:
	camera.follow(STEP)
