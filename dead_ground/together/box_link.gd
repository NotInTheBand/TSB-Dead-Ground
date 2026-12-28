extends RefCounted
## Dead Ground as a mod that plays along in The Scenario Box: finds the Box, builds the match when a battle of ours begins, and hands
## over our part of a save. The Box stores, lists and loads it, so "Continue" on the scenario's page and "Your saves" work for us, too.
##   setup(lib, make, shades, names)
##     make(scene, players, seed) -> world     sets up the world with its body and every guest
##     shades() -> {seat: memory.save()}       what each player has seen
##     names() -> {seat: name}                 the names that are shown right now. They are never saved
##   find(api) and lose()                      when the mod is loaded and when it is switched off
## A scenario of ours says `"with_mods": {"dead_ground": {"scene": "cooper_street"}}, "saved_as": "notes"`.

signal began(world, shades: Dictionary)      # the match stands. `shades` from the save, for memory.gd of each screen
signal over(world)                           # take down whatever was built, and close the guests

const ID := "dead_ground"
const VERSION := 1
const STEP := 0.05
const MOST_STEPS := 5                        # in one step of the battle, so that a hitch doesn't make a longer one

var lib
var world = null
var seats = null
var match_id := ""
var box = null
var _make: Callable
var _shades: Callable
var _names: Callable
var _left := 0.0


func setup(lib_, make: Callable, shades := Callable(), names := Callable()) -> void:
	lib = lib_
	_make = make
	_shades = shades
	_names = names


func find(api) -> void:
	api.on("scenario_box_here", func(x = null) -> void:
		if x is Dictionary:
			_join(x.get("box")))
	var ask := {}
	api.emit("scenario_box_connect", ask)
	_join(ask.get("box"))


func _join(door) -> void:
	if door is Object and is_instance_valid(door) and door.has_method("join"):
		var why: String = str(door.join(ID, self))
		if why != "":
			push_warning("Dead Ground: " + why)
		else:
			box = door


func lose() -> void:
	if box != null:
		box.leave(ID)
	box = null
	battle_left()


# ---------------------------------------------------------------- what the Box calls

func battle_ready(about: Dictionary) -> String:
	battle_left()
	var id: Variant = about.data.get("scene")
	if not id is String or RegEx.create_from_string("^[a-z][a-z0-9_]*\\z").search(id) == null:
		return "This scenario doesn't say which scene of Dead Ground it plays."
	var scene: Dictionary = lib.json("data/scenes/" + id)
	if scene.is_empty():
		return "This version of Dead Ground has no scene \"%s\"." % id.left(40)
	var why := _go_on(scene, about.state) if about.get("saved") == true else _begin(scene, about)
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
	world = _make.call(scene, seats.players(_shown()), randi())
	began.emit(world, {})
	return ""


func _go_on(scene: Dictionary, state: Dictionary) -> String:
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
	world = _make.call(scene, keeping.seats(d), 1)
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
