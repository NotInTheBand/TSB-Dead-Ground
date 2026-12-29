extends RefCounted
## Makes the match for a scene inside of a battle: the scene with what stands on the map, the soldiers of the scenario's
## groups, the body, the world with its rules and every guest. stage.gd uses it, and so does together/box_link.gd.
##   setup(lib, box)
##   land(scene, data) -> Dictionary                  the scene as it is here, or {"no": why}. `data`: our part of the scenario
##   make(scene, players, seed, level, loads) -> world     or why not, as a String. Always after `land`. `loads`: a save comes right after
##   far_land(scene, data, about), join(scene, about, side)      the same on a friend's computer. `about`: what the host's `numbers` say
##   numbers() -> Dictionary                          for friends: by what they find our people, and where the scene lies
##   close()                                          on every way out. May be called at any time
## Whoever drives the match calls body.tick and world.tick. What the battle around does to our people comes by itself.

var lib
var box
var names
var body
var world
var guests := {}
var scene := {}
var places := {}            # {id of a player: role in the Box}, if somebody knows. Before `make`
var kept := {}               # what comes along from the scene before (rules/onward.gd). Before `make`
var door := Callable()      # () -> the Box's door, for the numbers that soldiers have on every computer
var own_people := false      # `"models": true` in the scenario's part: see walker.gd
var _heroes := []           # the first living soldier of each group, in the order of the scenario
var _infected := []
var _soldiers := {}          # side -> those who fight for themselves
var _targets := []           # at whom they aim
var _offset := Vector2.INF
var _melee_was = null
var _guards_was = null


func setup(lib_, box_) -> void:
	lib = lib_
	box = box_


## "" or why this version of the game can't show it.
func fits() -> String:
	names = lib.of("body_defilade/names").new()
	names.get_game = box.game
	var missing: Array = names.missing()
	return "" if missing.is_empty() else "This version of Defilade has changed what we need: " + ", ".join(missing)


func land(land_: Dictionary, data: Dictionary) -> Dictionary:
	close()
	var why := fits()
	if why != "":
		return {"no": why}
	for off in names.off():
		box.problem.emit("left out: " + off)
	# only with people of our own, and half a town would be worse than none
	if data.get("models") != true and lib.of("rules/guests").ALL.any(func(n): return land_.has(n)):
		return {"no": "This scene has townspeople, soldiers or cars of its own, which Dead Ground can't bring into a battle yet."}
	if data.get("homes") == true and not names.can("homes"):
		return {"no": "This version of Defilade has changed what our own houses need."}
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
	var sides = data.get("soldiers")
	for side in sides if sides is Dictionary else {}:
		_soldiers[str(side)] = _living(box.men(str(sides[side])))
	_targets = _living(box.men(str(data.get("targets", ""))))
	return lib.of("body_defilade/scene_from_map").fill(names, _by_night(land_, data), _offset)


# it is always night in Dead Ground, unless a scenario says otherwise
static func _by_night(land_: Dictionary, data: Dictionary) -> Dictionary:
	var out := land_.duplicate(true)
	var light: Dictionary = out.get("light", {})
	out.models = data.get("models") == true
	out.homes = data.get("homes") == true
	light.night = data.get("night", true) == true
	out.light = light
	return out


## Before `make`: this seat's soldier is the first player's.
func first(seat: String) -> void:
	_heroes.sort_custom(func(a, b): return a.seat == seat and b.seat != seat)


func make(land_: Dictionary, players: Array, seed_: int, level := "hard", loads := false) -> Variant:
	if players.size() > _heroes.size() and not loads:        # a save may have people who don't come along
		return "The scenario has a soldier for %d of %d players." % [_heroes.size(), players.size()]
	scene = land_
	own_people = scene.get("models", false)
	var heroes := {}
	for h in _heroes:
		heroes[h.seat] = h.man
	var where := {}
	for p in players:
		if heroes.has(places.get(p.id)):
			where[p.id] = places[p.id]
	for p in players:            # somebody out of a save who hasn't come yet, or nobody has said
		for h in _heroes:
			if not where.has(p.id) and h.seat not in where.values():
				where[p.id] = h.seat
	body = lib.of("body_defilade/body").new()
	body.from_save = loads
	body.own_people = own_people
	body.setup(lib, names, names.game(), _offset, heroes, where, _infected, scene)
	body.arm(_soldiers, _targets)
	if scene.get("homes", false):
		body.build(scene)
	_know_doors()
	world = lib.of("rules/world").new()
	world.setup(lib, body, scene, players, seed_, level)
	guests = lib.of("rules/onward").guests(world, seed_, kept if not loads else {})
	if loads:
		body.short = []          # whoever fell before the save has no soldier any more, and needs none
	if not body.short.is_empty():
		var why := "The scenario has too few soldiers for this scene: %d are missing." % body.short.size()
		close()
		return why
	body.hide_spare()
	world.guests.append(self)
	return world


func _know_doors() -> void:
	var of_game: Dictionary = lib.of("body_defilade/scene_from_map").doors_of(names)
	for id in body.doors:
		body.doors[id].game = of_game.get(id)


# ---------------------------------------------------------------- with friends

func numbers() -> Dictionary:
	if body == null:
		return {}
	var out: Dictionary = body.numbers(func(s) -> int: return door.call().match_number(s))
	out["at"] = [_offset.x, _offset.y]
	return out


func sit(who_where: Dictionary) -> void:
	if body != null:
		body.sit(who_where)


func far_land(land_: Dictionary, data: Dictionary, about: Dictionary) -> Dictionary:
	close()
	var why := fits()
	if why != "" or not about.has("at"):
		return {"no": why if why != "" else "The host doesn't say where it is."}
	_offset = Vector2(about.at[0], about.at[1])
	return lib.of("body_defilade/scene_from_map").fill(names, _by_night(land_, data), _offset, true)


func join(land_: Dictionary, about: Dictionary, side) -> void:
	scene = land_
	body = lib.of("body_defilade/body").new()
	body.far = true
	body.own_people = land_.get("models", false)
	body.find_man = func(n: int) -> Variant:
		var it = door.call()
		var s = it.by_match_number(n) if is_instance_valid(it) else null
		return s if is_instance_valid(s) and "brain" in s else null
	body.setup(lib, names, names.game(), _offset, {}, {}, [], scene)
	if land_.get("homes", false):
		body.build(land_)
	_know_doors()
	for d in body.doors.values():
		if d.game != null and d.game.shut:
			d.shut_leaf = body._leaf_of(d, names.script("world/village_doors.gd").current)
	body.know(about)
	world = side


## As a guest of the world: harm from outside of our rules counts, too.
func tick(w, _dt: float) -> void:
	var harm: Dictionary = body.struck()
	var by: String = w.players[0].id
	for id in harm:
		var i = w.s.infected.get(id)
		var who: String = body.struck_by(id)
		if i != null and i.state != "dead" and who != "":
			w.infected.hurt(w, i, harm[id], body.where(who), who, 0.3)
		elif i != null and i.state != "dead" and w.s.heroes.has(by):
			w.infected.hurt(w, i, harm[id], w.s.heroes[by].at, by)


## What the game does by itself and our rules do instead. In every program where the rules run, with a window or without.
func hush(yes: bool) -> void:
	if yes and _guards_was == null:
		if names.can("blows"):
			var melee = names.script("ai/melee.gd")
			_melee_was = melee.enabled
			melee.enabled = false        # who grabs whom, our rules say
		_guards_was = names.script("modes/sandbox_test.gd").on
	elif not yes:
		if _melee_was != null:
			names.script("ai/melee.gd").enabled = _melee_was
			_melee_was = null
		if _guards_was != null:
			names.script("modes/sandbox_test.gd").on = _guards_was
			_guards_was = null


## Everything is over, and the story hears of it. For the closing screen, which belongs to the story: `counts` in the scenario
## says which of its values gets which number of ours, or whether a goal of the scene is done ("goal gun").
func tell_how_it_went(data: Dictionary) -> void:
	body.up_with_the_living()
	var counts = data.get("counts", {})
	for n in counts if counts is Dictionary else {}:
		var what := str(counts[n])
		if what.begins_with("goal "):
			box.set_value(str(n), world.s.flags.has(what))
		elif what.begins_with("course "):
			box.set_value(str(n), world.s.did.has(what.trim_prefix("course ")))
		elif what == "down":
			box.set_value(str(n), world.count.down.values().reduce(func(a, b): return a + b, 0))
		elif world.count.get(what) is int:
			box.set_value(str(n), world.count[what])
	box.set_value(str(data.get("tells", "dead_ground_done")), true)


func close() -> void:
	if world != null and "guests" in world:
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
	scene = {}
	_heroes = []
	_infected = []
	_soldiers = {}
	_targets = []


func _living(men: Array) -> Array:
	return men.filter(func(s) -> bool: return is_instance_valid(s) and not s.dead)
