extends SceneTree
## How long the processor needs for one tick and for one picture, without the graphics card:
##   godot --headless --path . --script dev/time.gd


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	await process_frame
	yard.set_process(false)
	yard.begin()
	yard._rest_screen(true)
	var step := []
	var world := []
	var ground := []
	var show := []
	var frame := []
	for i in 600:
		if i % 40 == 0:
			yard.world.wish("p1", {"do": "go", "at": [[0, -4], [0, 6], [1, 20], [1, 40], [2, 60]][i / 150], "run": true})
			yard.world.wish("p1", {"do": "use", "target": "yard_gate", "how": ""})
		yard.world.wish("p1", {"do": "look", "at": [sin(i * 0.05) * 20.0, 40.0 + cos(i * 0.05) * 20.0]})
		var t := Time.get_ticks_usec()
		yard.ground.tick(0.05)
		var t1 := Time.get_ticks_usec()
		yard.world.tick(0.05)
		var view: Dictionary = yard.world.view("p1")
		var news: Array = yard.world.news("p1")
		var t2 := Time.get_ticks_usec()
		yard.picture.show_view(view, yard.ground.sees)
		yard.picture.news(news)
		var t3 := Time.get_ticks_usec()
		ground.append(t1 - t)
		world.append(t2 - t1)
		show.append(t3 - t2)
		for j in 3:
			t = Time.get_ticks_usec()
			yard.picture.frame(0.0167, j / 3.0)
			frame.append(Time.get_ticks_usec() - t)
		await process_frame
	_tell("ground, a tick", ground)
	_tell("rules, a tick", world)
	_tell("show_view, a tick", show)
	_tell("picture.frame", frame)
	print("hero at ", yard.world.view("p1").me.at)
	quit()


func _tell(what: String, list: Array) -> void:
	list.sort()
	var sum := 0
	for x in list:
		sum += x
	print("%-20s %.2f ms on average, %.2f in the worst of a hundred, %.2f at most" % [what, sum / 1000.0 / list.size(), list[int(list.size() * 0.99)] / 1000.0, list[-1] / 1000.0])
