extends SceneTree
## Pictures of the scenes with people, cars, soldiers and posts, played by somebody who is set down where it matters:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/scenes.gd -- <folder> [moment ...]
## Time passes without a picture until shortly before each moment, so what lies in shade is only what was seen in the last seconds.

const MOMENTS := {  # name: [scene, seconds before, where, looks to, seconds there with a picture, zoom]
	"north": ["day_before", 6, [-31, -206], [-30, -214], 5.0, 40],
	"jam": ["day_before", 150, [122, -34], [140, -41], 4.0, 46],
	"square": ["day_before", 60, [240, 2], [248, 10], 9.0, 44],
	"man": ["day_before", 60, [240, 2], [248, 10], 32.0, 34],
	"n1_road": ["first_night", 20, [-170, -477], [-150, -484], 4.0, 46],
	"n1_bend": ["first_night", 6, [246, -372], [262, -350], 3.0, 46],
	"n1_lake": ["first_night", 6, [290, -330], [330, -325], 3.0, 60],
	"n1_ditch": ["first_night", 6, [168, -198], [171, -190], 3.0, 40],
	"n1_street": ["first_night", 60, [-88, 60], [-90, 90], 4.0, 50],
	"n1_square": ["first_night", 60, [156, 146], [150, 158], 6.0, 46],
	"n1_turn": ["first_night", 10, [328, 230], [330, 268], 4.0, 50],
	"n1_gate": ["first_night", 10, [440, 268], [420, 270], 60.0, 46],
	"n1_echo": ["first_night", 10, [450, 274], [445, 262], 240.0, 60],
	"home": ["echo_home", 20, [6, 6], [-4, -2], 6.0, 44],
	"home_2": ["echo_home", 40, [-12, 4], [-2, 0], 6.0, 44],
	"arms": ["echo_eve", 5, [-10, 3.2], [-9.4, 0], 4.0, 36],
	"gate": ["echo_eve", 50, [0, 6], [0, -20], 5.0, 44],
	"gate_2": ["echo_eve", 95, [2, 2], [0, -20], 5.0, 48],
	"two": ["echo_eve", 132, [-28, -2], [-50, -5], 6.0, 40],
	"horn": ["echo_eve", 195, [-28, -2], [-50, -5], 22.0, 46],
	"east": ["echo_eve", 480, [24, 8], [60, -10], 16.0, 50],
	"van": ["the_van", 1, [4, 209], [0, 206], 4.0, 34],
	"lane": ["the_van", 1, [-34, 216], [-34, 200], 4.0, 44],
	"cellar": ["the_van", 1, [-12.6, 164], [-13.4, 159], 4.0, 34],
	"crossroads": ["front", 1, [1.5, 104], [0, 122], 9.0, 46],
	"bridge": ["front", 1, [6, 500], [0, 540], 6.0, 60]}

var folder := "/tmp/scenes"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_go.call_deferred(args.slice(1))


func _go(only: Array) -> void:
	var yard = load("res://dead_ground/body_yard/yard.tscn").instantiate()
	yard.set_script(load("res://dev/yard_with_all.gd"))
	root.add_child(yard)
	yard.set_process(false)
	yard.menu.set.quality = 1
	yard._settings()
	for name in MOMENTS:
		if not only.is_empty() and name not in only:
			continue
		var m: Array = MOMENTS[name]
		yard.which = m[0]
		yard.begin()
		yard.voices.wipe()
		for i in int(m[1] / 0.05):
			yard.ground.tick(0.05)
			yard.world.tick(0.05)
		var w = yard.world
		w.news("p1")
		var to := Vector2(m[2][0], m[2][1])
		yard.ground.take("p1")
		yard.ground.put("p1", "hero", yard.ground._free_beside(to) if not yard.ground.is_free(to) else to, (Vector2(m[3][0], m[3][1]) - to).angle(), {"role": "driver"})
		w.wish("p1", {"do": "look", "at": m[3]})
		yard.picture._first = true
		yard.picture.zoom = m[5]
		for i in int(m[4] / 0.05):
			RenderingServer.render_loop_enabled = m[4] - i * 0.05 < 4.0		# a picture takes the longest here
			yard._step()
			yard.picture.bottom = yard._card_top()
			yard.picture.frame(0.05, 1.0)
			if i % 5 == 0:
				await process_frame
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [folder, name])
		print("%s at %.0f s: %d people or cars in sight" % [name, w.time, w.view("p1").seen.size()])
	quit()
