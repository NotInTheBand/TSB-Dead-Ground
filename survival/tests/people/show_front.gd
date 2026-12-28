extends "res://survival/tests/people/front_scene.gd"
## Pictures of the front line and of the men's eyes:  xvfb-run -a godot --path . --rendering-driver opengl3 --script survival/tests/people/show_front.gd -- <folder>

var camera


func _initialize() -> void:
	start(1, ["kostya", "timur", "lyosha"])
	camera = load(DIR + "tests/people/camera.gd").new()
	camera.setup(self, OS.get_cmdline_user_args()[0], w)
	w.who.p1.at = Vector2(1, 96)
	for man in hired.m:
		w.who[man].at = Vector2(-2, 90)
	w.who.p1.look = PI / 2
	_run(9.0)
	camera.show.eyes = hired.eyes("p1")
	await camera.shoot("front-1-crossroads", Vector2(0, 108), 0.9)
	camera.show.eyes = []
	for id in ["p1", "kostya", "timur", "lyosha"]:
		w.who[id].at.y = 480.0
	w.who.p1.bag = ["white_cloth"]
	do("raise")
	w.who.p1.at = Vector2(0.5, 534)
	_run(4.0)
	camera.show.paint = func(c):
		c.draw_rect(Rect2(c.spot(Vector2(-80, 520)), Vector2(160, 40) * c.M * c.zoom), Color("8fb0bf"))
		c.draw_rect(Rect2(c.spot(Vector2(-3.5, 518)), Vector2(7, 44) * c.M * c.zoom), Color("6f7475"))
	await camera.shoot("front-2-bridge", Vector2(0, 540), 0.75)
	_run(38.0)
	_run(30.0)
	await camera.shoot("front-3-wave", Vector2(20, 540), 0.6)
	_clear()
	quit()


func _run(seconds: float) -> void:
	for i in int(seconds):
		run(1.0)
		camera.follow(1.0)
