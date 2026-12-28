extends RefCounted
## Makes the match for a scene inside of a battle: the scene with what stands on the map, the soldiers of the scenario's
## groups, the body, the world with its rules and every guest. stage.gd uses it, and so does together/box_link.gd.
##   setup(lib, box)
##   land(scene, data) -> Dictionary                  the scene as it is here, or {"no": why}. `data`: our part of the scenario
##   make(scene, players, seed, level, loads) -> world     or why not, as a String. Always after `land`. `loads`: a save comes right after
##   close()                                          on every way out. May be called at any time
## Whoever drives the match calls body.tick and world.tick. What the battle around does to our people comes by itself.

var lib
var box
var names
var body
var world
var guests := {}
var _heroes := []           # the first living soldier of each group, in the order of the scenario
var _infected := []
var _offset := Vector2.INF


func setup(lib_, box_) -> void:
	lib = lib_
	box = box_


func land(scene: Dictionary, data: Dictionary) -> Dictionary:
	close()
	names = lib.of("body_defilade/names").new()
	names.get_game = box.game
	var missing: Array = names.missing()
	if not missing.is_empty():
		return {"no": "This version of Defilade has changed what we need: " + ", ".join(missing)}
	for off in names.off():
		box.problem.emit("left out: " + off)
	# neither their figures nor cars can be shown here yet, and half a town would be worse than none
	if lib.of("rules/guests").ALL.any(func(n): return scene.has(n)):
		return {"no": "This scene has townspeople, soldiers or cars of its own, which Dead Ground can't bring into a battle yet."}
	_offset = box.place(str(data.get("at", "")))
	if _offset == Vector2.INF:
		return {"no": "The scenario has no place for it."}
	var groups = data.get("heroes")
	for seat in groups if groups is Dictionary else {}:
		var men := _living(box.men(str(groups[seat])))
		if not men.is_empty():
			_heroes.append({"seat": str(seat), "man": men[0]})
	if _heroes.is_empty():
		return {"no": "Nobody is there to play."}
	_infected = _living(box.men(str(data.get("infected", ""))))
	# it is always night in Dead Ground, unless a scenario says otherwise
	scene = scene.duplicate(true)
	var light: Dictionary = scene.get("light", {})
	light.night = data.get("night", true) == true
	scene.light = light
	return lib.of("body_defilade/scene_from_map").fill(names, scene, _offset)


## Before `make`: this seat's soldier is the first player's.
func first(seat: String) -> void:
	_heroes.sort_custom(func(a, b): return a.seat == seat and b.seat != seat)


func make(scene: Dictionary, players: Array, seed_: int, level := "hard", loads := false) -> Variant:
	if players.size() > _heroes.size():
		return "The scenario has a soldier for %d of %d players." % [_heroes.size(), players.size()]
	var heroes := {}
	for i in players.size():
		heroes[players[i].id] = _heroes[i].man
	body = lib.of("body_defilade/body").new()
	body.from_save = loads
	body.setup(lib, names, names.game(), _offset, heroes, _infected, scene)
	var of_game: Dictionary = lib.of("body_defilade/scene_from_map").doors_of(names)
	for id in body.doors:
		body.doors[id].game = of_game.get(id)
	world = lib.of("rules/world").new()
	world.setup(lib, body, scene, players, seed_, level)
	guests = lib.of("rules/guests").add(world, seed_)
	if loads:
		body.short = []          # whoever fell before the save has no soldier any more, and needs none
	if not body.short.is_empty():
		var why := "The scenario has too few soldiers for this scene: %d are missing." % body.short.size()
		close()
		return why
	body.hide_spare()
	world.guests.append(self)
	return world


## As a guest of the world: harm from outside of our rules counts, too.
func tick(w, _dt: float) -> void:
	var harm: Dictionary = body.struck()
	var by: String = w.players[0].id
	for id in harm:
		var i = w.s.infected.get(id)
		if i != null and i.state != "dead" and w.s.heroes.has(by):
			w.infected.hurt(w, i, harm[id], w.s.heroes[by].at, by)


func close() -> void:
	if world != null:
		world.guests.erase(self)        # or the two would hold each other for ever
		lib.of("rules/guests").close(guests)
	if body != null:
		if is_instance_valid(names.game()):
			body.let_go()
		else:
			lib.of("body_defilade/infected").forget()
	body = null
	world = null
	guests = {}
	_heroes = []
	_infected = []


func _living(men: Array) -> Array:
	return men.filter(func(s) -> bool: return is_instance_valid(s) and not s.dead)
