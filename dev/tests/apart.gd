extends SceneTree
## Dead Ground alone, with its battle in a program of its own: the battle's half has no window, and the player's own window is a guest
## of it, through a made-up door with the Box's limits.

const DT := 0.025
var kit
var lib
var roles := {"first": "medic", "second": "driver", "third": "scout", "fourth": "signaller"}
var hub


class Door:                      # one computer's Box
	var hub
	var place := ""
	var who := 0                 # for a guest: their number on the host
	var link
	func join(_id: String, _one) -> String: return ""
	func leave(_id: String) -> void: pass
	func names() -> Dictionary: return hub.names
	func send(_id: String, to: int, bytes: PackedByteArray, sure := true) -> bool:
		if hub.busy > 0:
			hub.busy -= 1
			return false
		if bytes.size() > (65536 if who == 0 else 8192):
			hub.too_large += 1
			return false
		hub.most = maxi(hub.most, bytes.size())

		if hub.spied is Array:
			hub.spied.append(bytes)
		if sure or hub.rng.randf() > 0.05:
			hub.mail.append([hub.time + 0.05, self, to, bytes])
		return true
	func drop(_id: String, to: int) -> void: hub.part(who if who != 0 else to)


class Hub:                       # the match between them
	var host
	var doors := {}              # who -> Door
	var mail := []
	var time := 0.0
	var next := 1
	var busy := 0                # so many sends are refused
	var too_large := 0
	var most := 0
	var spied = null
	var names := {"first": "Ann Example", "second": "Bob Example", "third": "Cy Example", "fourth": "Di Example"}
	var rng := RandomNumberGenerator.new()
	func part(who: int) -> void:
		var d = doors.get(who)
		doors.erase(who)
		if d != null:
			host.link.gone(who)
			d.link.gone(0)


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	lib = kit.lib
	for t in ["_alone", "_saved", "_leads_on"]:
		if OS.get_cmdline_user_args().is_empty() or t in OS.get_cmdline_user_args():
			call(t)
			_close()
	kit.done(self)


func _link(door: Door, mark: String):
	var link = lib.of("together/box_link").new()
	link.setup(lib, func(scene: Dictionary, players: Array, seed_: int, _level: String) -> Variant:
		return _world(scene, players, seed_), func(): return {},
		func(scene: Dictionary, _data) -> Dictionary:
			var out := scene.duplicate(true)            # what the map adds, which a friend hasn't heard of yet
			out.buildings.append({"id": "map_1", "name": "", "rect": [500, 500, 5, 5], "enter": true, "height": 3.0, "rooms": []})
			return out)
	link.over.connect(func(w) -> void:
		if "guests" in w:
			for g in w.guests:
				if g.has_method("close"):
					g.close())
	link.fits = func() -> String: return ""
	link.numbers = func() -> Dictionary: return {"at": [10.0, -20.0], "men": {"p1": 4}, "out": [9]}
	link.joined_in.connect(func(_side, scene: Dictionary, _about) -> void: link.shown(scene))
	link.mark_at = "user://tries/boxed_%s/mark" % mark
	link.box = door
	link.line.box = door
	door.link = link
	return link


func _world(scene: Dictionary, players: Array, seed_: int):
	var body = lib.of("body_yard/ground").new()
	body.wheels = lib.of("body_yard/wheels")
	body.setup(scene)
	var w = lib.of("rules/world").new()
	w.setup(lib, body, scene, players, seed_)
	lib.of("rules/guests").add(w, seed_, {})
	return w


func _about(place: String, places: Array, state = null) -> Dictionary:
	return {"scenario": "x", "seat": place, "seats": [place] + places.filter(func(p) -> bool: return p != place), "data": {"scene": "cooper_street", "roles": roles, "seed": 4}, "saved": state != null, "state": state if state != null else {}}


## `places`: who plays, the host first. `late`: these are on the list, but come later or never.
func _match(places: Array, state = null, late := []) -> String:
	_close()
	hub = Hub.new()
	hub.rng.seed = 3
	hub.host = Door.new()
	hub.host.hub = hub
	hub.host.place = places[0]
	var why: String = _link(hub.host, places[0]).battle_ready(_about(places[0], places, state))
	if why != "":
		return why
	for p in places.slice(1):
		if p not in late:
			_come(p, places)
	return ""


func _come(place: String, places: Array, mark := ""):
	var d := Door.new()
	d.hub = hub
	d.place = place
	d.who = hub.next
	hub.next += 1
	kit.ok("a friend is ready", _link(d, mark if mark != "" else place).guest_ready(_about(place, places)) == "")
	hub.doors[d.who] = d
	hub.host.link.joined(d.who, place, "Shown Name")
	d.link.joined(0, "", "")
	return d


func _pass(seconds: float, paused := false) -> void:
	for k in roundi(seconds / DT):
		hub.time += DT
		var now: Array = hub.mail.filter(func(m) -> bool: return m[0] <= hub.time)
		hub.mail = hub.mail.filter(func(m) -> bool: return m[0] > hub.time)
		for m in now:
			if m[1].who == 0:
				if hub.doors.has(m[2]):
					hub.doors[m[2]].link.came(0, m[3])
			elif hub.doors.get(m[1].who) == m[1]:
				hub.host.link.came(m[1].who, m[3])
		if not paused:
			hub.host.link.battle_step(hub.time, DT)
		hub.host.link.process(DT)
		for d in hub.doors.values():
			d.link.process(DT)


func _close() -> void:
	if hub != null:
		for d in hub.doors.values() + [hub.host]:
			d.link.battle_left()
	hub = null


func _door(place: String) -> Door:
	for d in hub.doors.values():
		if d.place == place:
			return d
	return null


func _apart(state = null) -> Door:
	_close()
	hub = Hub.new()
	hub.names = {}
	hub.host = Door.new()
	hub.host.hub = hub
	hub.host.place = "first"
	var about := _about("first", ["first"], state)
	kit.ok("the battle's half begins", _link(hub.host, "battle").battle_ready(about.merged({"window": false, "leader": true})) == "")
	hub.host.link.began.connect(func(_w, _s): kit.ok("nothing to show in there", false))
	_pass(0.5)
	return _window()


func _window() -> Door:
	var d := Door.new()
	d.hub = hub
	d.place = "first"
	d.who = hub.next
	hub.next += 1
	var about := _about("first", ["first"])
	about.erase("saved")
	about.erase("state")
	kit.ok("the window's half, too", _link(d, "window").guest_ready(about.merged({"window": true, "leader": true})) == "")
	hub.doors[d.who] = d
	hub.host.link.joined(d.who, "first", "")
	d.link.joined(0, "", "")
	return d


func _alone() -> void:
	var d := _apart()
	var h = hub.host.link
	_pass(1.0)
	var side = d.link.side
	kit.ok("one person, not two", h.world.s.heroes.size() == 1 and h.world.players.size() == 1)
	kit.ok("the window sees them as its own", d.link.world == side and side.has_view() and side.me == h.world.players[0].id)
	kit.ok("the role", h.world.players[0].role == roles.first)
	var from: Vector2 = h.world.s.heroes[side.me].at
	side.wish("", {"do": "go", "at": from + Vector2(3, 1), "run": true})
	_pass(3.0)
	kit.ok("an order is carried out", h.world.s.heroes[side.me].at.distance_to(from) > 1.5)
	kit.ok("and seen", Vector2(side.view(side.me).me.at[0], side.view(side.me).me.at[1]).distance_to(h.world.s.heroes[side.me].at) < 1.0)
	kit.ok("nothing was refused: %s" % h.host.told, h.host.told.refused == 0 and hub.too_large == 0)
	hub.part(d.who)
	_pass(2.0)
	kit.ok("without its window the person stays", h.world.s.heroes.size() == 1 and d.link.world == null)
	var again := _window()
	_pass(1.0)
	kit.ok("and the window gets everything when it is back", again.link.side.has_view() and again.link.side.me == h.world.players[0].id and h.world.s.heroes.size() == 1)


func _saved() -> void:
	var d := _apart()
	var h = hub.host.link
	_pass(1.0)
	d.link.side.wish("", {"do": "go", "at": h.world.s.heroes[d.link.side.me].at + Vector2(3, 1), "run": true})
	_pass(2.0)
	var state = h.save()
	kit.ok("a save", state is Dictionary)
	var at: Vector2 = h.world.s.heroes[h.world.players[0].id].at
	d = _apart(bytes_to_var(var_to_bytes(state)))
	h = hub.host.link
	_pass(0.5)
	kit.ok("goes on where they were: %s %s" % [at, h.world.s.heroes[h.world.players[0].id].at], d.link.side.has_view() and h.world.s.heroes.size() == 1 and h.world.s.heroes[h.world.players[0].id].at.distance_to(at) < 0.5)


## Only the window writes down what goes along into the next scene, also if it was away when the scene was over.
func _leads_on() -> void:
	var on = lib.of("rules/onward")
	kit.ok("the Box hears that it isn't tried yet", lib.of("together/box_link").new().can_be_apart() == false)
	for away in [false, true]:
		var d := _apart()
		var h = hub.host.link
		var files := ["user://tries/apart/battle.txt", "user://tries/apart/window.txt"]
		h.kept_in = files[0]
		d.link.kept_in = files[1]
		for f in files:
			DirAccess.remove_absolute(f)
		_pass(1.0)
		h.world.s.heroes[h.world.players[0].id].weapon = {"id": "pistol", "rounds": 3}
		if away:
			hub.part(d.who)
		h.world.over = {"how": "through", "count": {}}
		_pass(1.0)
		if away:
			kit.ok("nobody there to write it", not FileAccess.file_exists(files[1]))
			d = _window()
			d.link.kept_in = files[1]
		h.battle_ended({})
		_pass(1.0)
		var kept: Dictionary = on.read(str(lib.json("data/scenes/cooper_street").next), files[1])
		kit.ok("the window has written it, away %s: %s %s" % [away, kept.get("places"), kept.get("heroes", {}).values().map(func(x): return x.weapon)], not kept.is_empty() and kept.heroes.values()[0].weapon.get("rounds") == 3 and kept.places == {"p1": "first"})
		kit.ok("the battle's program nothing", not FileAccess.file_exists(files[0]))
