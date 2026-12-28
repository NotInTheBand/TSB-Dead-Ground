extends RefCounted
## What the tests share: a count of what went right, worlds with a street or an empty field, and time passing.

var lib = load("res://dead_ground/lib.gd").new()
var good := 0
var bad := 0


func ok(what: String, yes: bool) -> void:
	if yes:
		good += 1
	else:
		bad += 1
		print("NOT OK  ", what)


func done(tree: SceneTree) -> void:
	print("all %d ok" % good if bad == 0 else "%d of %d NOT ok" % [bad, good + bad])
	tree.quit(0 if bad == 0 else 1)


func street() -> Dictionary:
	return lib.json("data/scenes/cooper_street")


## A flat field, 60 by 60, without anybody. `more` adds walls, doors, spots and so on.
func field(more := {}) -> Dictionary:
	var s := {"id": "field", "name": "Field", "size": [-30, -30, 30, 30], "light": {"hour": 17.5, "dark": 0.0}, "start": [[0, 0, 0], [0, 3, 0], [0, 6, 0], [0, 9, 0]],
		"ground": [], "walls": [], "windows": [], "buildings": [], "doors": [], "props": [], "spots": [], "infected": [], "people": [], "cars": [], "places": {}, "tide": {"budget": 0}, "course": []}
	s.merge(more, true)
	return s


func world(scene: Dictionary, roles := ["driver"], seed_ := 1):
	var body = lib.of("body_yard/ground").new()
	body.setup(scene)
	var players := []
	for i in roles.size():
		players.append({"id": "p%d" % (i + 1), "name": "Player %d" % (i + 1), "role": roles[i]})
	var w = lib.of("rules/world").new()
	w.setup(lib, body, scene, players, seed_)
	return w


## A whole scene with every guest that it asks for: [world, town, crew, refugees]. Close them afterwards, the last one first.
func scene_with_all(id: String, players := 1, seed_ := 1, kept := {}) -> Array:
	var scene: Dictionary = lib.json("data/scenes/" + id)
	var body = lib.of("body_yard/ground").new()
	body.wheels = lib.of("body_yard/wheels")
	body.setup(scene)
	var all := []
	for i in players:
		all.append({"id": "p%d" % (i + 1), "name": "Player %d" % (i + 1), "role": ["medic", "driver", "scout", "signaller"][i]})
	var w = lib.of("rules/world").new()
	w.setup(lib, body, scene, all, seed_)
	var out := [w, null, null, null]
	if scene.has("town"):
		out[1] = lib.of("rules/town").new()
		out[1].setup(w, seed_)
	if scene.has("crew"):
		out[2] = lib.of("rules/crew").new()
		out[2].setup(w, kept)
	if scene.has("refugees"):
		out[3] = lib.of("rules/refugees").new()
		out[3].setup(w, out[1])
	if scene.has("defence"):
		out.append(lib.of("rules/defence").new())
		out[4].setup(w, out[1], out[2])
	return out


func run(w, seconds: float, each := Callable()) -> void:
	for k in roundi(seconds / 0.05):
		w.body.tick(0.05)
		w.tick(0.05)
		if each.is_valid():
			each.call()


## Ticks until it is true, or gives up. Gives the seconds it took, INF if it never came.
func until(w, seconds: float, what: Callable) -> float:
	for k in roundi(seconds / 0.05):
		if what.call():
			return k * 0.05
		w.body.tick(0.05)
		w.tick(0.05)
	return INF
