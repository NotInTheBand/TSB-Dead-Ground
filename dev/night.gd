extends SceneTree
## Pictures of the night, each place once without and once with the torch, and of what was seen a moment ago:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --script dev/night.gd -- <folder> [day] [bare] [moment ...]
## "bare" leaves out card, map and words. "day" takes the same pictures without the night, to compare what is only remembered: that has to stay as it is, point by point.

const MOMENTS := {	# name: [scene, seconds before, where, looks there first, then there, zoom, torch, lights that are out]
	"street_dark": ["cooper_street", 1, [0, 30], [0, 60], [0, 10], 40, false, []],
	"street_torch": ["cooper_street", 1, [0, 30], [0, 60], [0, 10], 40, true, []],
	"no_lamp": ["cooper_street", 1, [0, 103], [0, 118], [0, 90], 34, false, []],
	"no_lamp_torch": ["cooper_street", 1, [0, 103], [0, 118], [0, 90], 34, true, []],
	"faced": ["cooper_street", 1, [1, 30], [2, 20], [1, 34], 18, true, []],
	"house": ["cooper_street", 1, [-14, 80], [-20, 80], [-10, 84], 30, false, []],
	"house_torch": ["cooper_street", 1, [-14, 80], [-20, 80], [-10, 84], 30, true, []],
	"echo": ["echo_eve", 50, [0, 6], [-10, 10], [0, -20], 46, false, []],
	"echo_out": ["echo_eve", 50, [0, 6], [-10, 10], [0, -20], 46, false, ["echo", "town"]],
	"echo_out_torch": ["echo_eve", 50, [0, 6], [-10, 10], [0, -20], 46, true, ["echo", "town"]],
	"echo_road": ["echo_eve", 132, [-28, -2], [-10, -2], [-50, -5], 46, false, []],
	"echo_road_out": ["echo_eve", 132, [-28, -2], [-10, -2], [-50, -5], 46, true, ["echo", "town"]],
	"home": ["echo_home", 20, [6, 6], [14, 6], [-4, -2], 44, false, []],
	"home_near": ["echo_home", 20, [17, 4], [22, 1], [14, -2], 20, true, []],
	"cross_near": ["front", 6, [1.5, 113], [3, 118], [0, 122], 18, true, []],
	"north": ["day_before", 8, [-44, -207], [-60, -215], [-50, -222], 46, false, []],
	"town": ["day_before", 20, [30, -47], [40, -47], [20, -45], 46, false, []],
	"square": ["day_before", 8, [240, -8], [255, -10], [245, 8], 46, true, []],
	"cross": ["front", 6, [1.5, 112], [5, 112], [0, 122], 46, true, []],
	"bridge": ["front", 8, [0, 500], [0, 490], [0, 540], 50, true, []],
	"post": ["the_van", 6, [4, 200], [10, 200], [-6, 200], 40, true, []],
	"garage": ["the_van", 6, [6, 236], [0, 230], [14, 246], 40, true, []]}

var folder := "/tmp/night"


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
	yard.menu.set.quality = 0 if only.has("low") else 1
	yard._settings()
	for name in MOMENTS:
		if not only.filter(func(n): return n not in ["day", "low", "bare"]).is_empty() and name not in only:
			continue
		var m: Array = MOMENTS[name]
		yard.which = m[0]
		yard.by_day = only.has("day")
		yard.begin()
		yard.voices.wipe()
		var w = yard.world
		for i in int(m[1] / 0.05):
			yard.ground.tick(0.05)
			w.tick(0.05)
		w.news("p1")
		for from in m[7]:
			w.light.switch(w, from, false)
		var to := Vector2(m[2][0], m[2][1])
		yard.ground.take("p1")
		yard.ground.put("p1", "hero", to, 0.0, {"role": "driver"})
		w.s.heroes.p1.torch = m[6]
		yard.picture._first = true
		yard.picture.zoom = m[5]
		for part in 2:
			w.wish("p1", {"do": "look", "at": m[3 + part]})
			for i in 30:
				yard._step()
				yard.picture.bottom = yard._card_top()
				yard.picture.frame(0.05, 1.0)
				if i % 3 == 0:
					await process_frame
		yard._over.visible = not only.has("bare")
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [folder, name])
		print("%s: %d in sight" % [name, w.view("p1").seen.size()])
	quit()
