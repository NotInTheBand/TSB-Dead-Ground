extends "res://dev/scenes.gd"
## Somebody the player leads behind a wall, a fence as high as the hip and, not chosen, behind a wall again:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/shine.gd -- <folder>


func _go(_only: Array) -> void:
	var yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	yard.set_script(load("res://dev/yard_with_all.gd"))
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.quality = 1
	yard._settings()
	yard.which = "cooper_street"
	yard.begin()
	yard.voices.wipe()
	var town = yard.picture.town
	var n := 0
	yard.picture.rings.sees = Callable()		# the rules know nothing of the walls put up here
	var all: Array = town.houses.keys()
	all.sort_custom(func(a, b): return town.houses[a].top > town.houses[b].top)
	for id in all:
		var r: Rect2 = town.houses[id].rect
		if n >= 3:
			break
		var at := Vector2(r.get_center().x, r.position.y - [0.9, 3.0, 2.0][n])
		if not yard.ground.is_free(at):
			continue
		yard.ground.take("p1")
		yard.ground.put("p1", "hero", at, 0.3, {"role": "driver"})
		var wall := MeshInstance3D.new()
		wall.mesh = BoxMesh.new()
		wall.mesh.size = Vector3(5, [3.2, 1.0, 3.2][n], 0.3)
		wall.position = Vector3(at.x, wall.mesh.size.y / 2.0, at.y + 0.9)
		wall.mesh.material = StandardMaterial3D.new()
		wall.mesh.material.albedo_color = Color("#6d5a50")
		yard.picture.town.add_child(wall)
		yard.picture._first = true
		yard.picture.zoom = 30.0
		for i in 60:
			RenderingServer.render_loop_enabled = i > 40
			yard._step()
			yard.picture.bottom = yard._card_top()
			if n == 2:
				yard.picture.rings.show_own(["p1"], [])		# not chosen
			yard.picture.frame(0.05, 1.0)
			if i % 5 == 0:
				await process_frame
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/shine_%d.png" % [folder, n])
		print(id, " ", at)
		n += 1
	quit()
