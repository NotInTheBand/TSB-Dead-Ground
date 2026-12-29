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


class Ground extends "res://dead_ground/body_yard/ground.gd":
	var asked := []
	func put(id: String, kind: String, at: Vector2, facing_: float, look: Dictionary) -> void:
		asked.append(id)
		super(id, kind, at, facing_, look)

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
	link.setup(lib, _make, func(): return {"p1": {"kept": {}, "now": {}, "time": 2.0}})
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
	_leads_on()
	_damaged_on_the_way()
	_levels_and_land()
	link.lose()
	kit.done(self)


func _make(scene: Dictionary, players: Array, seed_: int, level: String) -> Variant:
	if refuses != "":
		return refuses
	made_with = [scene, seed_, level]
	var w = kit.scene_with_all(scene.id, players.size(), seed_)[0] if link.kept.is_empty() else _with_what_they_bring(scene, players, seed_)
	w.s.level = level
	w.saved.level = level
	return w


func _with_what_they_bring(scene: Dictionary, players: Array, seed_: int):
	var body = Ground.new()
	body.wheels = lib.of("body_yard/wheels")
	body.setup(scene)
	var w = lib.of("rules/world").new()
	w.setup(lib, body, scene, players, seed_)
	lib.of("rules/onward").guests(w, seed_, link.kept)
	# in Defilade each asks for a soldier, and there are only as many as the scenario places
	kit.ok("nobody has to stand there but the people of the scene", body.asked.all(func(id): return id != "a pattern"))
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
	kit.ok("no name in it", lib.of("rules/keeping").from_text(part.world).now.heroes.values().all(func(h): return h.name == ""))
	var before: String = _all(w)
	var ended := over
	link.battle_left()
	link.battle_left()
	kit.ok("over once", over == ended + 1 and link.world == null and link.save() == null)
	link.battle_step(1.0, 0.1)
	kit.ok("goes on", link.battle_ready(_about(scene, part)) == "")
	kit.ok("as it was", _all(link.world) == before)
	kit.ok("what was seen, and what the screen calls you", shades.p1.time == 2.0 and link.names().p1 == lib.json("data/roles").medic.name)
	link.battle_step(1.0, 0.2)
	kit.ok("and runs", link.world.time > w.time)


# Everything that is saved, but for the names.
func _all(w) -> String:
	return lib.of("rules/keeping").to_text(lib.of("rules/keeping").save(w))


# Through the safehouse, then the street, perhaps tomorrow: a file has everything, and a save of the street, too.
func _leads_on() -> void:
	link.kept_in = "user://tries/onward/kept.txt"
	DirAccess.remove_absolute(link.kept_in)
	link.battle_ready(_about("echo_home"))
	var w = link.world
	kit.ok("nobody brings anything the first time", link.kept.is_empty() and w.s.heroes.p1.pack.get("thing", "") == "satchel" and w.s.heroes.p1.pack.holds.all(func(b): return b.is_empty()))
	var h: Dictionary = w.s.heroes.p1
	w.pack.put_on(w, h, "rucksack", [])
	h.pack.holds[2] = {"thing": "tin", "count": 2}
	h.weapon.rounds = 5		# the pistol that everybody gets there
	var crew = w.guests.filter(func(g): return g.get("KIND") == "crew")[0]
	crew.jobs.earn(570)
	crew.hiring.pick("p1", "kostya", true)
	crew.hiring.give("p1", "kostya", "p1")
	for man in crew.hiring.buy("p1"):
		crew.hired.join(man)
	link.battle_step(1.0, 0.1)
	kit.ok("nothing is written before it is over", not FileAccess.file_exists(link.kept_in))
	w.over = {"how": "through", "count": {}}
	link.battle_step(1.1, 0.1)
	link.battle_left()
	kit.ok("then it is, without a name", FileAccess.file_exists(link.kept_in) and not "Player" in str(lib.of("rules/onward").read("cooper_street", link.kept_in)))
	kit.ok("another scene doesn't get it", link.battle_ready(_about("front")) == "" and link.kept.is_empty())
	for again in 2:
		kit.ok("the street begins", link.battle_ready(_about("cooper_street")) == "")
		h = link.world.s.heroes.p1
		var me: Dictionary = link.world.view("p1").me
		kit.ok("with the pistol, the backpack and what is in it: %s %s %s %s" % [h.weapon, h.other, h.bag, h.pack], [h.weapon, h.other].any(func(x): return x.get("id", "") == "pistol" and x.rounds == 5) and h.pack.get("thing", "") == "rucksack" and link.world.things.has(h, "tin") == 2)
		kit.ok("the man and 70 rubles, %s %s" % [me.men.map(func(m): return m.id), me.money.rub], me.men.size() == 1 and me.money.rub == 70)
	link.battle_step(2.0, 0.2)
	var part: Dictionary = link.save()
	var before := _all(link.world)
	kit.ok("all of it in a save", link.battle_ready(_about("cooper_street", part)) == "" and _all(link.world) == before and link.world.view("p1").me.men.size() == 1)
	var one := _about("cooper_street")
	one["test"] = true
	kit.ok("a try from the editor brings nothing", link.battle_ready(one) == "" and link.kept.is_empty())
	link.world.over = {"how": "through", "count": {}}
	link.battle_step(1.0, 0.1)
	kit.ok("and leaves nothing", not lib.of("rules/onward").read("cooper_street", link.kept_in).is_empty())
	link.battle_left()
	var on = lib.of("rules/onward")
	var kept: Dictionary = {"next": "x", "places": {"p1": "medic", "p2": "driver", "p3": "scout"}, "heroes": {"p1": {"health": 1}, "p2": {"health": 2}, "p3": {"health": 3}},
		"crew": {"rubles": 5, "men": {"kostya": {"player": "p2"}, "timur": {"player": "p1"}}}}
	var got: Dictionary = on.for_seats(kept, {"p1": "driver", "p2": "signaller"})
	kit.ok("everybody keeps the things of their role, a new one takes over", got.heroes == {"p1": {"health": 2}, "p2": {"health": 1}} and got.crew.men.kostya.player == "p1" and got.crew.men.timur.player == "p2")
	kit.ok("whose player is gone follows the first", on.for_seats(kept, {"p1": "scout"}).crew.men.kostya.player == "")
	kit.ok("four can go on where one was", on.for_seats(kept, {"p1": "a", "p2": "b", "p3": "c", "p4": "d"}).heroes.size() == 3)


# A file that is old, damaged or somebody else's never keeps the street from beginning.
func _damaged_on_the_way() -> void:
	var good: String = FileAccess.get_file_as_string(link.kept_in)
	var keep = lib.of("rules/keep").new()
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var all := ["", "nonsense", good.left(300), "DG1:99999999999:AAAA", keep.to_text({"version": 1}), keep.to_text({"version": 1, "places": {}, "kept": {"next": "cooper_street", "heroes": [], "crew": {}}})]
	for i in 150:
		var d: Dictionary = keep.from_text(good)
		var at = d.kept
		for deep in dice.randi_range(1, 5):
			var keys: Array = at.keys() if at is Dictionary else range(at.size())
			if keys.is_empty():
				break
			var k = keys[dice.randi() % keys.size()]
			if deep == 4 or not (at[k] is Dictionary or at[k] is Array) or dice.randf() < 0.3:
				at[k] = [null, 7, -1e30, NAN, "x", [], {}, {"thing": "nothing", "count": 1}, Vector2.INF, true][dice.randi() % 10]
				break
			at = at[k]
		all.append(keep.to_text(d))
	var begun := 0
	for text in all:
		var f := FileAccess.open(link.kept_in, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		if link.battle_ready(_about("cooper_street")) == "":
			for i in 3:
				link.battle_step(i * 0.1, 0.1)
			var why: String = link.battle_ready(_about("cooper_street", link.save()))
			begun += int(why == "")
			if why != "":
				print("    %s: %s" % [why, str(keep.from_text(text)).left(1500)])
	kit.ok("the street begins and can be saved with %d damaged files, %d times" % [all.size(), begun], begun == all.size())
	DirAccess.remove_absolute(link.kept_in)
	link.battle_left()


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
