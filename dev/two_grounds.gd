extends SceneTree
## Our ground on another one at the same height, as in Defilade: how much of the other shines through while the camera moves.
##   xvfb-run -a godot --path . --resolution 480x270 --script dev/two_grounds.gd

const HEIGHTS := [14.0, 30.0, 60.0, 110.0]


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	kit.lib.of("body_yard/shaders").in_game = true
	var other := MeshInstance3D.new()
	other.mesh = PlaneMesh.new()
	other.mesh.size = Vector2(600, 600)
	other.position = Vector3(50, 3.7, -20)
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(1, 0, 0)
	other.material_override = red
	root.add_child(other)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.4, 0)
	root.add_child(sun)
	var town = kit.lib.of("body_yard/town").new()
	town.position = Vector3(120.3, 3.7, -80.7)
	root.add_child(town)
	town.in_game = true
	town.shift = Vector2(120.3, -80.7)
	town.setup(kit.lib, kit.lib.json("data/scenes/cooper_street"), true)
	var c := Camera3D.new()
	root.add_child(c)
	c.fov = 40
	c.current = true
	var bad := 0
	for high in HEIGHTS:
		var most := 0
		for i in 6:
			var on := Vector3(120.3 + [0.0, 34.0, 0.0][i % 3] + i * 0.13, 3.7, -80.7 + [60.0, 100.0, 0.0][i % 3] + i * 0.37)
			c.position = on + Vector3(0, high, high * 0.55)
			c.near = 0.05 if i < 3 else high * 0.4       # as the game may set it
			c.look_at(on)
			await process_frame
			await RenderingServer.frame_post_draw
			var p := root.get_texture().get_image()
			var n := 0
			for y in range(0, p.get_height(), 2):
				for x in range(0, p.get_width(), 2):
					var q := p.get_pixel(x, y)
					if q.r > 0.8 and q.g < 0.1:
						var way := c.project_ray_normal(Vector2(x, y))
						var at := c.position + way * ((3.7 - c.position.y) / way.y)
						n += int(Rect2(-38, -14, 76, 222).has_point(Vector2(at.x - 120.3, at.z + 80.7)))
			most = maxi(most, n)
			if i == 1:
				p.save_png("/tmp/two_grounds_%d.png" % high)
		print("%s from %d m: %d points of the other ground" % ["ok  " if most == 0 else "BAD ", high, most])
		bad += int(most > 0)
	quit(bad)
