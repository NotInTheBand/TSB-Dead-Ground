extends RefCounted
## Dead Ground as a mod that plays along in The Scenario Box: finds the Box, builds the match when a battle of ours begins, and hands
## over our part of a save. The Box stores, lists and loads it, so "Continue" on the scenario's page and "Your saves" work for us, too.
##   setup(lib, make, shades, names, land)
##     land(scene, data) -> scene              optional: the scene with what is there already (houses of a map), or {"no": why}.
##                                             Saves are compared with that one, so it has to be the same every time
##     make(scene, players, seed, level) -> world     sets up the world with its body and every guest, or says why not (a String)
##     shades() -> {seat: memory.save()}       what each player has seen
##     names() -> {seat: name}                 the names that are shown right now. They are never saved
##   find(api) and lose()                      when the mod is loaded and when it is switched off
## A scenario of ours says `"with_mods": {"dead_ground": {"scene": "cooper_street", "level": "normal"}}, "saved_as": "notes"`.
## `level`: easy, normal or hard, easy if it says nothing. `seed`: a number, if every match shall begin with the same luck.

signal began(world, shades: Dictionary)      # the match stands. `shades` from the save, for memory.gd of each screen
signal went_on                               # after each step of the battle, for the screen
signal ended(message: Dictionary)            # the Box has decided how it ended: its closing screen comes
signal over(world)                           # take down whatever was built, and close the guests

const ID := "dead_ground"
const VERSION := 1
const LEVELS := ["easy", "normal", "hard"]
const STEP := 0.05
const MOST_STEPS := 5                        # in one step of the battle, so that a hitch doesn't make a longer one

var lib
var world = null
var seats = null
var match_id := ""
var box = null
var data := {}                               # our part of the scenario that runs
var _make: Callable
var _shades: Callable
var _names: Callable
var _land: Callable
var loads := false                           # `make` is asked for a match that a save fills right afterwards
var _left := 0.0
var _away := false                           # switched off: a Box that comes later mustn't get the old one


func setup(lib_, make: Callable, shades := Callable(), names := Callable(), land := Callable()) -> void:
	lib = lib_
	_make = make
	_shades = shades
	_names = names
	_land = land


func find(api) -> void:
	_away = false
	api.on("scenario_box_here", func(x = null) -> void:
		if x is Dictionary:
			_join(x.get("box")))
	var ask := {}
	api.emit("scenario_box_connect", ask)
	_join(ask.get("box"))


func _join(door) -> void:
	if not _away and door is Object and is_instance_valid(door) and door.has_method("join"):
		var why: String = str(door.join(ID, self))
		if why != "":
			push_warning("Dead Ground: " + why)
		else:
			box = door


func lose() -> void:
	_away = true
	if box != null:
		box.leave(ID)
	box = null
	battle_left()


# ---------------------------------------------------------------- what the Box calls

func battle_ready(about: Dictionary) -> String:
	battle_left()
	data = about.data
	var id: Variant = data.get("scene")
	if not id is String or RegEx.create_from_string("^[a-z][a-z0-9_]*\\z").search(id) == null:
		return "This scenario doesn't say which scene of Dead Ground it plays."
	var scene: Dictionary = lib.json("data/scenes/" + id)
	if scene.is_empty():
		return "This version of Dead Ground has no scene \"%s\"." % id.left(40)
	if _land.is_valid():
		scene = _land.call(scene, about.data)
		if scene.has("no"):
			return scene.no
	var why := _go_on(scene, about) if about.get("saved") == true else _begin(scene, about)
	if why != "":
		battle_left()
	return why


func _begin(scene: Dictionary, about: Dictionary) -> String:
	var mark = lib.of("together/mark")
	match_id = mark.new_match()
	seats = lib.of("together/seats").new()
	var got: Dictionary = seats.enter(mark.of(match_id), str(about.data.get("role", "")), true)
	if got.has("no"):
		return got.no
	var seed_: int = int(about.data.seed) if about.data.get("seed") is int or about.data.get("seed") is float else randi()
	var why := _build(scene, seats.players(_shown()), seed_, level_of(about.data))
	if why != "":
		return why
	began.emit(world, {})
	return ""


func _build(scene: Dictionary, players: Array, seed_: int, level: String) -> String:
	var made = _make.call(scene, players, seed_, level)
	if made is String:
		return made
	world = made
	return ""


## Whoever comes from the list of scenarios is new here, so easy counts where nothing is said that we know.
static func level_of(data: Dictionary) -> String:
	return data.level if data.get("level") is String and data.level in LEVELS else "easy"


func _go_on(scene: Dictionary, about: Dictionary) -> String:
	var state: Dictionary = about.state
	if not state.get("version") is int or not state.get("match") is String or not state.get("world") is String:
		return "Dead Ground's part of this save can't be read."
	if state.version != VERSION:
		return "This was saved with another version of Dead Ground, which kept things in another way."
	var keeping = lib.of("rules/keeping")
	var mark = lib.of("together/mark")
	var d: Dictionary = keeping.from_text(state.world)
	var why: String = "Dead Ground's part of this save can't be read." if d.is_empty() else keeping.why_not(d, scene)
	if why != "":
		return why
	match_id = state["match"]
	seats = lib.of("together/seats").new()
	if mark.of(match_id) == "" or not seats.load_state(state.get("seats")):
		return "Dead Ground's part of this save can't be read."
	var got: Dictionary = seats.enter(mark.of(match_id), "", true)
	if got.has("no"):
		return got.no
	loads = true
	why = _build(scene, keeping.seats(d), 1, level_of(about.data))
	loads = false
	if why != "":
		return why
	why = keeping.load_state(world, d)
	if why != "":
		return why
	lib.of("rules/coming").now(world, seats.players(_shown()))
	var shades := {}
	for seat in seats.here:
		shades[seat] = keeping.shade(d, seat)
	began.emit(world, shades)
	return ""


func battle_step(_time: float, passed: float) -> void:
	if world == null:
		return
	_left = minf(_left + passed, STEP * MOST_STEPS)
	while _left >= STEP - 0.0001 and world != null:
		_left -= STEP
		world.body.tick(STEP)
		world.tick(STEP)
	if world != null:
		went_on.emit()


func battle_ended(message: Dictionary) -> void:
	ended.emit(message)


func battle_left() -> void:
	var was = world
	world = null
	seats = null
	match_id = ""
	_left = 0.0
	if was != null:
		over.emit(was)


func save() -> Dictionary:
	if world == null:
		return {}                    # the Box keeps it, and going on from it is refused in words
	var keeping = lib.of("rules/keeping")
	return {"version": VERSION, "match": match_id, "seats": seats.save(), "world": keeping.to_text(keeping.save(world, _shades.call() if _shades.is_valid() else {}))}


func _shown() -> Dictionary:
	return _names.call() if _names.is_valid() else {}
