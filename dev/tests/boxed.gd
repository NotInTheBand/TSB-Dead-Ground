extends SceneTree
## together/box_link.gd with a made-up Box: joining, a match that goes on from our part of a save, and parts that are damaged.
## Our scripts are loaded from text here, as in the game.

var kit
var link
var lib
var over := 0
var shades := {}
var made_with := []          # what the maker of the world was told
var refuses := ""


class Api:
	var hears := {}
	func on(what: String, f: Callable) -> void: hears.get_or_add(what, []).append(f)
	func emit(what: String, x = null) -> void:
		for f in hears.get(what, []):
			f.call(x)


class Box:
	var with := {}
	func join(id: String, one) -> String:
		if with.has(id):
			return "taken"
		with[id] = one
		return ""
	func leave(id: String) -> void: with.erase(id)


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var code := GDScript.new()
	code.source_code = FileAccess.get_file_as_string("res://dead_ground/lib.gd")
	code.reload()
	lib = code.new(ProjectSettings.globalize_path("res://dead_ground"))
	kit.lib = lib
	link = lib.of("together/box_link").new()
	link.setup(lib, _make, func(): return {"p1": {"kept": {}, "now": {}, "time": 2.0}}, func(): return {"p1": "Shown Name"})
	link.over.connect(func(w) -> void:
		over += 1
		for g in w.guests:
			if g.has_method("close"):
				g.close())
	link.began.connect(func(_w, s) -> void: shades = s)
	_no_fixed_paths()
	_finding()
	for scene in ["cooper_street", "echo_home", "the_van", "front"]:
		_goes_on(scene)
	_damaged()
	_levels_and_land()
	link.lose()
	kit.done(self)


func _make(scene: Dictionary, players: Array, seed_: int, level: String) -> Variant:
	if refuses != "":
		return refuses
	made_with = [scene, seed_, level]
	var w = kit.scene_with_all(scene.id, players.size(), seed_)[0]
	w.s.level = level
	w.saved.level = level
	return w


func _about(scene, state = null) -> Dictionary:
	return {"data": {"scene": scene, "role": "medic"}, "saved": state != null, "state": state if state != null else {}}


# In the game the mod lies in a folder of its own, and nothing of it is at res://.
func _no_fixed_paths() -> void:
	for folder in ["rules", "together"]:
		for file in DirAccess.get_files_at("res://dead_ground/" + folder):
			if file.ends_with(".gd"):
				var path := "res://dead_ground/%s/%s" % [folder, file]
				if "load(\"res://" in FileAccess.get_file_as_string(path):
					kit.ok("%s asks for a script at res://" % path, false)


func _finding() -> void:
	var api := Api.new()
	link.find(api)
	kit.ok("alone nothing happens", link.box == null)
	var box := Box.new()
	api.emit("scenario_box_here", {"box": box})
	kit.ok("a Box that comes later", link.box == box and box.with.has("dead_ground"))
	link.lose()
	kit.ok("gone", link.box == null and box.with.is_empty())
	for odd in [null, 5, {"box": 7}, {}]:
		api.emit("scenario_box_here", odd)
	var other := Api.new()
	other.on("scenario_box_connect", func(ask) -> void: ask["box"] = box)
	link.find(other)
	kit.ok("a Box that was there first", link.box == box)


func _goes_on(scene: String) -> void:
	kit.ok("%s begins" % scene, link.battle_ready(_about(scene)) == "" and link.world.s.heroes.p1 != null and shades.is_empty())
	link.world.wish("p1", {"do": "go", "at": link.world.s.heroes.p1.at + Vector2(3, 1), "run": true})
	for i in 60:
		link.battle_step(i * 0.1, 0.1)
	var w = link.world
	kit.ok("in time with the battle: %.2f" % w.time, absf(w.time - 6.0) < 0.06)
	link.battle_step(7.0, 30.0)
	kit.ok("a hitch doesn't make a long step", w.time < 6.4)
	var part: Dictionary = link.save()
	kit.ok("small enough for the Box: %d" % part.world.length(), JSON.stringify(part).length() < 1000000)
	kit.ok("no name in it", not "Shown Name" in str(lib.of("rules/keeping").from_text(part.world)))
	var before: String = _all(w)
	var ended := over
	link.battle_left()
	link.battle_left()
	kit.ok("over once", over == ended + 1 and link.world == null and link.save() == {})
	link.battle_step(1.0, 0.1)
	kit.ok("goes on", link.battle_ready(_about(scene, part)) == "")
	kit.ok("as it was", _all(link.world) == before)
	kit.ok("what was seen, and the name of today", shades.p1.time == 2.0 and link.world.s.heroes.p1.name == "Shown Name")
	link.battle_step(1.0, 0.2)
	kit.ok("and runs", link.world.time > w.time)


# Everything that is saved, but for the names.
func _all(w) -> String:
	return lib.of("rules/keeping").to_text(lib.of("rules/keeping").save(w))


func _damaged() -> void:
	link.battle_ready(_about("cooper_street"))
	var good: Dictionary = link.save()
	var bad := [{}, {"version": 9}]
	for x in [["version", 9], ["version", "1"], ["match", "x"], ["match", 4], ["seats", {}], ["seats", null], ["world", ""], ["world", 5], ["world", good.world.left(200)], ["world", "DG1:99999999999:AAAA"]]:
		var one := good.duplicate(true)
		one[x[0]] = x[1]
		bad.append(one)
	for one in bad:
		var said: String = link.battle_ready(_about("cooper_street", one))
		kit.ok("refused in words: %s" % said.left(60), said != "" and link.world == null)
	kit.ok("another scene", link.battle_ready(_about("front", good)) != "")
	for scene in ["../numbers", "nowhere", 5, null, ""]:
		kit.ok("no such scene: %s" % scene, link.battle_ready(_about(scene)) != "" and link.world == null)
	kit.ok("and the good one still goes", link.battle_ready(_about("cooper_street", good)) == "")


func _levels_and_land() -> void:
	for x in [["normal", "normal"], ["hard", "hard"], ["easy", "easy"], ["", "easy"], ["HARD", "easy"], [3, "easy"], [null, "easy"]]:
		var about := _about("cooper_street")
		about.data.level = x[0]
		kit.ok("level %s gives %s" % x, link.battle_ready(about) == "" and link.world.level == x[1])
	var one := _about("cooper_street")
	one.data.merge({"level": "normal", "seed": 7.0})
	link.battle_ready(one)
	kit.ok("the luck that the scenario asks for", made_with[1] == 7)
	link.world.wish("p1", {"do": "level", "to": "hard"})
	var changed: Dictionary = link.save()
	var again := _about("cooper_street", changed)
	again.data.level = "normal"
	kit.ok("a save keeps the level that was chosen in the match", link.battle_ready(again) == "" and link.world.level == "hard")

	refuses = "Too few soldiers."
	kit.ok("the maker can say why not", link.battle_ready(_about("cooper_street")) == refuses and link.world == null)
	refuses = ""
	var steps := [0]
	link.went_on.connect(func(): steps[0] += 1)
	link._land = func(scene: Dictionary, data: Dictionary) -> Dictionary:
		if data.get("at") != "here":
			return {"no": "No place."}
		var out := scene.duplicate(true)
		out.buildings.append({"id": "map_1", "name": "", "rect": [500, 500, 5, 5], "enter": true, "height": 3.0, "rooms": []})
		return out
	kit.ok("the land can say why not", link.battle_ready(_about("cooper_street")) == "No place." and link.world == null)
	var here := _about("cooper_street")
	here.data.at = "here"
	kit.ok("the maker gets the land as it is there", link.battle_ready(here) == "" and made_with[0].buildings.back().id == "map_1")
	link.battle_step(0.1, 0.2)
	kit.ok("the screen hears of each step once", steps[0] == 1)
