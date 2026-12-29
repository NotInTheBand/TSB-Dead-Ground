extends SceneTree
## Takes the pictures of the cars for the bar while one drives (dead_ground/art/cars), from our own models. Needs a window:
## xvfb-run godot --rendering-driver opengl3 --path . --script dev/car_pictures.gd

const PAINTS := {"small_car": "#7d8a86", "estate": "#59604a", "post_van": "#d9ab2b", "van": "#6d7a80", "ambulance": "#e4e1d8", "truck": "#5b6650", "bus": "#dfe3e6"}


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var lib = load("res://dead_ground/lib.gd").new()
	for kind in PAINTS:
		var v := SubViewport.new()
		v.size = Vector2i(1120, 760)
		v.transparent_bg = true
		v.own_world_3d = true
		v.msaa_3d = Viewport.MSAA_4X
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(v)
		var r := Node3D.new()
		v.add_child(r)
		for q in [[Vector3(-50, -40, 0), 1.5, "fff0d8"], [Vector3(-20, 140, 0), 0.6, "a8c4ff"]]:
			var light := DirectionalLight3D.new()
			light.rotation_degrees = q[0]
			light.light_energy = q[1]
			light.light_color = Color(q[2])
			r.add_child(light)
		var e := WorldEnvironment.new()
		e.environment = Environment.new()
		e.environment.background_mode = Environment.BG_CLEAR_COLOR
		e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.environment.ambient_light_color = Color("c0c4c0")
		e.environment.ambient_light_energy = 0.7
		r.add_child(e)
		var c = lib.of("body_yard/car").new()
		r.add_child(c)
		var long: float = lib.json("data/traffic").kinds[kind].long
		c.setup(lib, "one", kind, {"model": kind, "paint": PAINTS[kind]})
		c.show_state({"state": "whole", "engine": false, "lights": false})
		c.stand_at(Vector2.ZERO, -PI / 2)
		for i in 60:
			c.frame(0.05)
		if "_beam" in c and c._beam != null:
			c._beam.visible = false
		var cam := Camera3D.new()
		r.add_child(cam)
		cam.fov = 24
		cam.look_at_from_position(Vector3(-8.2, 6.2, -9.5) * long / 4.2, Vector3(0, 0.75, 0))
		cam.current = true
		for i in 20:
			await process_frame
		var image := v.get_texture().get_image()
		image = image.get_region(image.get_used_rect())
		image.resize(480, roundi(480.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
		image.save_png(ProjectSettings.globalize_path("res://dead_ground/art/cars/%s.png" % kind))
		print(kind, " ", image.get_size())
		v.queue_free()
	quit()
