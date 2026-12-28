extends SceneTree
## Pictures of everybody in the Yard beside each other: xvfb-run -a godot --path . --script dev/gallery.gd -- <folder> [near] [row 0 to 5]

var root3: Node3D


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var lib = load("res://dead_ground/lib.gd").new()
	root.size = Vector2i(1600, 900)
	root3 = Node3D.new()
	root.add_child(root3)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.light_energy = 1.6
	root3.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8b9096")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#c5ccd6")
	env.environment.ambient_light_energy = 1.0
	root3.add_child(env)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = PlaneMesh.new()
	floor_.mesh.size = Vector2(80, 80)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#8b9096")
	floor_.material_override = m
	root3.add_child(floor_)
	var near := "near" in args
	var S := {"clothes": "soldier"}
	var rows := [
		[["hero", {"role": "driver"}, "stand", "pistol", 0.0, true], ["hero", {"role": "driver"}, "stand", "pistol", 1.4, true], ["hero", {"role": "medic"}, "run", "crowbar", 4.5, false], ["hero", {"role": "scout"}, "shoot", "pistol_quiet", 0.0, true],
			["hero", {"role": "signaller"}, "blow", "spade", 0.0, false], ["hero", {"role": "medic"}, "kneel", "", 0.0, false], ["hero", {"role": "driver"}, "search", "pistol", 0.0, false], ["hero", {"role": "scout"}, "creep", "pistol", 0.9, true]],
		[["hero", {"role": "driver"}, "down", "", 0.0, false], ["hero", {"role": "signaller"}, "down", "", 0.0, false], ["hero", {"role": "medic"}, "crawl", "", 0.3, false], ["hero", {"role": "scout"}, "rise", "", 0.0, false],
			["hero", {"role": "driver"}, "grabbed", "pistol", 0.0, false], ["infected", S, "grab", "", 0.0, false], ["person", S, "sit", "", 0.0, false], ["person", {"clothes": "coat_red"}, "cower", "", 0.0, false]],
		[["infected", S, "stand", "", 0.0, false], ["infected", {"clothes": "work_yellow"}, "come", "", 1.1, false], ["infected", {"clothes": "work_blue"}, "wander", "", 0.6, false], ["infected", {"clothes": "coat_white"}, "hurry", "", 2.2, false],
			["infected", {"clothes": "coat_brown"}, "fall", "", 0.0, false], ["infected", {"clothes": "sheepskin"}, "lie", "", 0.0, false], ["infected", {"clothes": "coat_red"}, "rise", "", 0.0, false], ["infected", {"clothes": "coat_grey", "sits": true}, "sit", "", 0.0, false]],
		[["person", {"coat": "#5c5a46", "legs": "#4b4a3a", "model": "man_b", "hat": "#4a3f35"}, "stand", "", 0.0, false], ["person", {"coat": "#8d9095", "model": "man_a"}, "walk", "", 1.2, false], ["person", {"coat": "#6d4a48", "model": "man_b"}, "run", "", 3.4, false],
			["person", {"coat": "#d0702c", "model": "man_b"}, "talk", "", 0.0, false], ["person", {"coat": "#2f5a43", "model": "woman_b"}, "stand", "", 0.0, false], ["person", {"clothes": "work_blue", "tin": true}, "stand", "", 0.0, false],
			["infected", {"kind": "stander_helmet", "clothes": "soldier"}, "come", "", 0.7, false], ["infected", {"clothes": "soldier", "sheet": true}, "lie", "", 0.0, false]],
		[["person", {"clothes": "soldier"}, "stand", "rifle", 0.0, false], ["person", {"clothes": "soldier"}, "walk", "rifle", 1.3, false], ["person", {"clothes": "soldier"}, "shoot", "rifle", 0.0, false], ["person", {"clothes": "soldier"}, "down", "", 0.0, false],
			["person", {"clothes": "soldier_east"}, "stand", "rifle", 0.0, false], ["person", {"clothes": "soldier_east"}, "walk", "rifle", 1.3, false], ["person", {"clothes": "soldier_east"}, "shoot", "rifle", 0.0, false], ["person", {"clothes": "soldier_east"}, "lie", "", 0.0, false]],
		[["infected", {"clothes": "soldier"}, "stand", "", 0.0, false], ["infected", {"clothes": "soldier"}, "come", "", 1.1, false], ["infected", {"clothes": "soldier_east"}, "stand", "", 0.0, false], ["infected", {"clothes": "soldier_east"}, "come", "", 1.1, false],
			["infected", {"clothes": "soldier_east"}, "hurry", "", 2.2, false], ["infected", {"clothes": "soldier_east"}, "lie", "", 0.0, false], ["infected", {"clothes": "soldier"}, "fall", "", 0.0, false], ["infected", {"clothes": "soldier"}, "rise", "", 0.0, false]]]
	var all := []
	for r in rows.size():
		for c in rows[r].size():
			var e: Array = rows[r][c]
			var f = lib.of("body_yard/figure").new()
			var t := Time.get_ticks_msec()
			f.setup(lib, "g%d_%d" % [r, c], e[0], e[1])
			if Time.get_ticks_msec() - t > 20:
				print("%s: %d ms" % [e[1], Time.get_ticks_msec() - t])
			root3.add_child(f)
			var at := Vector2((c - 3.5) * 2.4, (r - 1.5) * 2.6)
			if e[2] == "grab":
				at.x -= 1.65
			all.append([f, e, at])
			f.stand_at(at, PI / 2 if not e[2] in ["grabbed", "grab"] else (0.0 if e[2] == "grabbed" else PI))
			f.act(e[2])
			f.hold(e[3])
			f.carry_torch(e[5])
			f.snowed(0.8 if r == 2 else 0.0)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.fov = 38 if not near else 30
	cam.look_at_from_position(Vector3(0, 13, 15.5) if not near else Vector3(0, 7, 21), Vector3(0, 0.3, 0.4))
	cam.current = true
	var row := -1
	for a in args:
		if a.is_valid_int():
			row = a.to_int()
	if row >= 0:
		cam.fov = 30
		var z := (row - 1.5) * 2.6
		cam.look_at_from_position(Vector3(0, 9, z + 13), Vector3(0, 0.6, z))
		for x in all:
			x[0].visible = absf(x[2].y - z) < 0.5
	for i in 45:
		for x in all:
			x[0].stand_at(x[2] + Vector2(0, x[1][4]) * (i - 44) / 30.0, x[0].facing)
			if x[1][2] in ["shoot", "blow"] and i == (41 if x[1][2] == "shoot" else 34):
				x[0].act(x[1][2], 0.0)
			x[0].frame(1.0 / 30.0)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join("gallery%s.png" % ("-near" if near else (str(row) if row >= 0 else ""))))
	var t0 := Time.get_ticks_usec()
	for i in 20:
		for x in all:
			x[0].frame(0.016)
	print("moving 32 of them: %.2f ms a picture" % ((Time.get_ticks_usec() - t0) / 20000.0))
	quit()
