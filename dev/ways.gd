extends SceneTree
## Goes one fixed way through a scene in the real window, by the player's own orders, and keeps pictures. Not a test player:
## it shows that a scene can be played from the first page to the last, and what it looks like.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/ways.gd -- <folder> <scene>

const WAYS := {
	"day_before": [["wait", 6], ["keep", "radio"], ["offer", "radio_off"], ["wait", 8], ["keep", "ready"], ["do", {"do": "use", "target": "patrol", "how": "drive"}], ["wait", 7],
		["go", [-60, -198.4], 9], ["do", {"do": "hold"}], ["wait", 3], ["keep", "north"], ["do", {"do": "use", "target": "patrol", "how": "out"}], ["wait", 1],
		["go", [-31, -205.5], 2], ["wait", 12], ["keep", "book"], ["go", [-46, -217], 2], ["wait", 20], ["keep", "sergeant"], ["go", [120, -36], 4], ["keep", "jam"],
		["go", [245, -8], 4], ["wait", 40], ["keep", "man"], ["wait", 50], ["keep", "nina"], ["go", [380, 66], 6], ["wait", 2], ["keep", "end"]],
	"front": [["wait", 3], ["keep", "begin"], ["go", [1.5, 113], 1.5], ["wait", 4], ["keep", "crossroads"], ["go", [3, 121], 1.5], ["wait", 25], ["go", [3, 265], 1.5], ["do", {"do": "hold"}], ["wait", 1],
		["verb", "post answer"], ["wait", 8], ["keep", "farm"], ["go", [1, 298], 1.5], ["wait", 1], ["go", [10, 330], 2], ["go", [20, 480], 2], ["keep", "river"], ["verb", "post raise"],
		["go", [1.5, 516], 2], ["go", [-2.2, 536], 2], ["keep", "bridge"], ["wait", 22], ["verb", "post lower"], ["wait", 60], ["keep", "wave"], ["wait", 40], ["go", [0, 622], 6], ["wait", 2], ["keep", "end"]]}

var yard
var folder := "/tmp/ways"
var wrong := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	folder = a[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_play.call_deferred(a[1])


func _play(scene: String) -> void:
	yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	root.add_child(yard)
	yard.menu.set.merge({"scene": scene, "name": "Hartley", "role": "driver", "text": 100, "quality": 1, "full": false}, true)
	yard._settings()
	yard.menu.start_page()
	await process_frame
	yard.set_process(false)
	yard.begin()
	for step in WAYS[scene]:
		if not yard.running and step[0] not in ["keep", "wait"]:
			_say(step, "the match is over already")
			continue
		match step[0]:
			"wait":
				await _pass(step[1])
			"keep":
				await _keep(step[1])
			"do":
				_say(step, yard.world.wish("p1", step[1]))
			"offer":
				_say(step, yard.world.wish("p1", {"do": "choose", "id": step[1]}))
			"verb":
				var hand = yard.world.view("p1").at_hand
				var all: Array = [] if hand == null else hand.verbs.filter(func(v): return v.how.begins_with(step[1]))
				_say(step, "not at hand" if all.is_empty() else yard.world.wish("p1", {"do": "use", "target": hand.target, "how": all[0].how}))
			"go":
				await _walk(Vector2(step[1][0], step[1][1]), step[2])
	print("%s: %.0f s, over %s, %d wrong" % [scene, yard.world.time if yard.world != null else 0.0, not yard.running, wrong])
	quit(1 if wrong > 0 or yard.running else 0)


func _say(step: Array, no) -> void:
	if str(no) != "":
		wrong += 1
		print("%s: %s" % [step, no])


func _walk(to: Vector2, near: float) -> void:
	for i in 8000:
		if not yard.running or yard.world.s.heroes.p1.at.distance_to(to) < near:
			return
		if i % 60 == 0:
			yard.world.wish("p1", {"do": "go", "at": to, "run": yard.scenes.playing != "front"})
		await _pass(0.05)
	_say(["go", to], "didn't get there, stands at %s" % yard.world.s.heroes.p1.at)


func _pass(seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		yard._process(0.05)
	if Engine.get_process_frames() % 2 == 0 or seconds > 1.0:
		await process_frame


func _keep(what: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		if yard.running:
			yard._process(0.02)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, what])
	RenderingServer.render_loop_enabled = false      # nothing is drawn on the way: Yard moves by its own steps, not by frames
