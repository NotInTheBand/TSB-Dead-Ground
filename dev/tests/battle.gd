extends SceneTree
## What can be tried of the mod without the game: every script reads from a folder outside of the project, as in the
## mods folder; the small scene can be played to its end; and without the game's parts nothing starts, with a reason.

var good := 0
var bad := 0


func ok(what: String, yes: bool) -> void:
	if yes:
		good += 1
	else:
		bad += 1
		print("NOT OK  ", what)


func _init() -> void:
	var inside = load("res://dead_ground/lib.gd").new()
	var far = load("res://dead_ground/lib.gd").new(ProjectSettings.globalize_path("res://dead_ground"))
	for part in ["main"] + Array(DirAccess.get_files_at("res://dead_ground/body_defilade")).filter(func(f): return f.ends_with(".gd")).map(func(f): return "body_defilade/" + f.get_basename()):
		var s: GDScript = far.of(part)
		ok(part + " reads from the mods folder", s != null and s.can_instantiate())
	for f in ["mod.json", "../dead_ground_missions/mod.json", "../dead_ground_missions/pack.json", "../dead_ground_missions/scenarios/try_yard.json"]:
		ok(f + " can be read", JSON.parse_string(FileAccess.get_file_as_string("res://dead_ground".path_join(f).simplify_path())) is Dictionary)

	var names = far.of("body_defilade/names").new()
	names.get_game = func(): return null
	ok("without the game all of it is missing, and named", names.missing().size() > 10 and names.off().size() == names.PARTS.size())

	# the scene, on the Yard's ground
	var scene: Dictionary = inside.json("data/scenes/try_yard")
	var ground = inside.of("body_yard/ground").new()
	ground.setup(scene)
	var w = inside.of("rules/world").new()
	w.setup(inside, ground, scene, [{"id": "p1", "name": "One", "role": "driver"}], 5)
	ok("ten of them", w.s.infected.size() == 10)
	w.wish("p1", {"do": "use", "target": "crate", "how": ""})
	for i in 300:
		ground.tick(0.05)
		w.tick(0.05)
	ok("the crate has a weapon", not w.s.heroes.p1.weapon.is_empty())
	for i in w.s.infected.values():
		w.infected.die(w, i, "p1")
	w.wish("p1", {"do": "go", "at": [0, -36], "run": false})
	for i in 1200:
		if w.over.is_empty():
			ground.tick(0.05)
			w.tick(0.05)
	ok("the far end ends it", w.over.get("how", "") == "through")
	print("all %d ok" % good if bad == 0 else "%d wrong" % bad)
	quit(mini(bad, 1))
