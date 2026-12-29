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


# What sight.gd, ghosts.gd and view.gd ask of a body, on open ground with one wall.
class Body:
	var WALLS := 1
	var EYES := 1.55
	var game: Node3D
	var offset := Vector2(40, -300)
	var doors := {}
	var houses := [["h", Rect2(10, 10, 6, 6)]]
	var walls := [[Vector2(10, 10), Vector2(16, 10)]]
	var men := {}
	func ground(p: Vector2, above := 0.0) -> Vector3: return Vector3(p.x + offset.x, above, p.y + offset.y)
	func flat(p: Vector3) -> Vector2: return Vector2(p.x, p.z) - offset
	func everybody() -> Array: return []


class Names:
	func can(_part: String) -> bool: return false


## The picture of what was seen, as far as it can be tried without a window: the paints are whole outside of the project,
## and `has` says where the eyes are.
func _seen_and_remembered(lib) -> void:
	for file in ["shade", "copy"]:
		var code: String = lib.of("body_defilade/sight").shader(lib, "body_defilade/%s.gdshader" % file).code
		ok("the paint %s stands alone" % file, code.length() > 1000 and not "#include" in code and not "global uniform" in code and not "res://" in code)
	var body := Body.new()
	var host := Node3D.new()
	get_root().add_child(host)
	body.game = host
	var sight = lib.of("body_defilade/sight").new()
	sight.setup(host, lib, Names.new(), body, [-40, -40, 40, 40])
	sight._all[0].fresh = false             # as after a first round of rays
	var eyes := [{"at": Vector2.ZERO, "facing": 0.0, "wide": PI / 2, "far": 20.0, "near": 2.0}]
	for i in 60:
		sight._all[0].rays.fill(1.0 / 48.0)      # kept as one over the distance
		sight.frame(0.05, eyes)
	ok("in front is in sight", sight.has(Vector2(15, 0)) and sight.has(Vector2(0, 1.5)))
	ok("behind, beside and far away isn't", not sight.has(Vector2(-15, 0)) and not sight.has(Vector2(0, 15)) and not sight.has(Vector2(30, 0)))
	sight.let_go()
	host.free()


## The same rules of the hand as in the Yard, and the level as the scenario says it.
func _hand(lib) -> void:
	var h = lib.of("screen/hand").new()
	h.begin("p1")
	h.freed()
	ok("an order never takes the free camera back", h.order({"do": "go", "at": [1, 1]}).get("do") == "go" and h.follows == "")
	h.click("")
	ok("nobody chosen: no order", h.order({"do": "go", "at": [1, 1]}).is_empty())
	h.double("p1")
	ok("a double click follows", h.follows == "p1" and h.chosen == ["p1"])
	var shapes = lib.of("body_yard/pointer")
	shapes.drawings = lib.json("art/pointer")
	for one in ["walk", "hit", "no", "sign_take_seen", "sign_open_remembered"]:
		ok("the drawing %s is there" % one, not shapes._drawing(one).is_empty())
	var link = lib.of("together/box_link")
	ok("the level of a scenario", link.level_of({"level": "normal"}) == "normal" and link.level_of({"level": "x"}) == "easy" and link.level_of({}) == "easy")
	var made = lib.of("body_defilade/match").new()
	made.close()
	made.close()


func _init() -> void:
	var inside = load("res://dead_ground/lib.gd").new()
	var far = load("res://dead_ground/lib.gd").new(ProjectSettings.globalize_path("res://dead_ground"))
	for part in ["main"] + Array(DirAccess.get_files_at("res://dead_ground/body_defilade")).filter(func(f): return f.ends_with(".gd")).map(func(f): return "body_defilade/" + f.get_basename()):
		var s: GDScript = far.of(part)
		ok(part + " reads from the mods folder", s != null and s.can_instantiate())
	for f in ["mod.json", "../dead_ground_missions/mod.json", "../dead_ground_missions/pack.json", "../dead_ground_missions/scenarios/try_yard.json"]:
		ok(f + " can be read", JSON.parse_string(FileAccess.get_file_as_string("res://dead_ground".path_join(f).simplify_path())) is Dictionary)

	# DefiladeSE puts a mod into the tree before it hands over its api, so nothing may begin in _ready
	ok("the mod begins with its api", not far.of("main").get_script_method_list().any(func(m): return m.name == "_ready"))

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
	_seen_and_remembered(far)
	_hand(far)
	print("all %d ok" % good if bad == 0 else "%d wrong" % bad)
	quit(mini(bad, 1))
