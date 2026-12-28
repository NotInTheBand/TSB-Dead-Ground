extends "res://survival/tests/people/echo_eve.gd"
## Pictures of the refugees:  xvfb-run -a godot --path . --rendering-driver opengl3 --script survival/tests/people/show_echo_eve.gd -- <folder>

var camera


func _initialize() -> void:
	start()
	camera = load(DIR + "tests/people/camera.gd").new()
	camera.setup(self, OS.get_cmdline_user_args()[0], w, traffic)
	refugees.wish("p1", {"do": "shut"})
	for i in 95:
		run(1.0)
		camera.follow(1.0)
	await camera.shoot("echo-1-refugees", Vector2(-55, -16), 0.7)
	_clear()
	quit()
