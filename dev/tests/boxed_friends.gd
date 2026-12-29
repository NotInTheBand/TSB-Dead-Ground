extends SceneTree
## Dead Ground on several computers through a made-up Box: everybody has a link of their own, and the made-up door has the Box's
## limits. Beginning, playing, leaving, coming back, saving, and going on with fewer, more and other people.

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
	for t in ["_together", "_alone_and_late", "_goes_on_with_others", "_nonsense", "_waits_in_line"]:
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


func _together() -> void:
	kit.ok("three begin", _match(["first", "second", "third"]) == "")
	hub.spied = []
	var h = hub.host.link
	kit.ok("the clock stands until everybody has spoken", h.host.waiting and h.world.time == 0.0)
	_pass(1.5)
	kit.ok("and then goes: %.2f" % h.world.time, not h.host.waiting and h.world.time > 0.5)
	kit.ok("three people", h.world.s.heroes.size() == 3)
	for d in hub.doors.values():
		var side = d.link.side
		kit.ok("%s sees the match" % d.place, d.link.world == side and side.has_view())
		kit.ok("%s plays their own role" % d.place, h.world.players.any(func(p): return p.id == side.me and p.role == roles[d.place]))
		kit.ok("%s sees names" % d.place, d.link.names().get(side.me) == hub.names[d.place])
	kit.ok("they know where it is", hub.doors[1].link._about.at == [10.0, -20.0] and hub.doors[1].link._about.who == h.host.places())
	var d := _door("second")
	var me: String = d.link.side.me
	var from: Vector2 = h.world.s.heroes[me].at
	d.link.side.wish("", {"do": "go", "at": from + Vector2(3, 1), "run": true})
	_pass(3.0)
	kit.ok("a friend's order is carried out", h.world.s.heroes[me].at.distance_to(from) > 1.5)
	kit.ok("and seen by them", Vector2(d.link.side.view(me).me.at[0], d.link.side.view(me).me.at[1]).distance_to(h.world.s.heroes[me].at) < 1.0)
	var before: float = h.world.time
	_pass(2.0, true)
	kit.ok("a pause stops the rules, not the line", h.world.time == before and hub.doors.size() == 2)
	var third: String = _door("third").link.side.me
	hub.part(_door("third").who)
	_pass(0.5)
	kit.ok("two are left", h.host.places().size() == 2 and h.host.places().values() == ["first", "second"])
	d = _come("third", ["first", "second", "third"])
	_pass(1.5)
	kit.ok("back as the same person", d.link.side.me == third and d.link.side.has_view())
	var told := ""
	for bytes in hub.spied:
		told += bytes.get_string_from_ascii()
	kit.ok("no name of a player went through", not "Example" in told and not "Shown" in told and told.length() > 1000)
	kit.ok("no packet too large, the largest %d" % hub.most, hub.too_large == 0)
	var ends := [0]
	for x in hub.doors.values():
		x.link.ended.connect(func(_m) -> void: ends[0] += 1)
	h.battle_ended({})
	kit.ok("nothing to save after the end", h.save() == null)
	_pass(0.3)
	kit.ok("everybody hears of the end", ends[0] == 2)


func _alone_and_late() -> void:
	_match(["first", "second"], null, ["second"])
	var h = hub.host.link
	_pass(h.PATIENCE - 1.0)
	kit.ok("still waiting", h.host.waiting and h.world.time == 0.0)
	_pass(2.0)
	kit.ok("goes on without them", not h.host.waiting and h.world.time > 0.3 and h.host.places().size() == 1)
	_come("second", ["first", "second"])
	_pass(1.5)
	kit.ok("who comes later still gets in", h.host.places().size() == 2 and _door("second").link.side.has_view())
	_close()
	hub = Hub.new()
	hub.host = Door.new()
	hub.host.hub = hub
	kit.ok("alone there is no waiting", _link(hub.host, "first").battle_ready(_about("first", ["first"])) == "" and not hub.host.link.host.waiting)


func _goes_on_with_others() -> void:
	_match(["first", "second", "third"])
	_pass(4.0)
	var h = hub.host.link
	var was := {}
	for id in h.host.places():
		h.world.s.heroes[id].purse.rub = 10 + id.unicode_at(1)
		was[h.host.places()[id]] = id
	var part = h.save()
	var time: float = h.world.time
	kit.ok("a save with friends: %d letters" % JSON.stringify(part).length(), part is Dictionary and JSON.stringify(part).length() < 1000000)
	kit.ok("without names", not "Example" in str(part) and not "Example" in str(lib.of("rules/keeping").from_text(part.world)))
	part = JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(part), "", false, true)))     # as the Box does

	var why := _match(["first", "second", "third"], part)
	kit.ok("the same three go on: " + why, why == "")
	if why != "":
		return
	h = hub.host.link
	kit.ok("everybody stands there while we wait", h.world.s.heroes.size() == 3)
	_pass(1.5)
	kit.ok("time goes on: %.1f after %.1f" % [h.world.time, time], h.world.time > time and h.world.time < time + 2.0)
	for place in was:
		var id: String = h.host.places().find_key(place)
		kit.ok("%s is who they were" % place, id == was[place] and h.world.s.heroes[id].purse.rub == 10 + id.unicode_at(1))

	kit.ok("fewer go on", _match(["first", "second"], part) == "")
	_pass(1.5)
	h = hub.host.link
	kit.ok("the third isn't there", h.host.places().size() == 2 and h.world.s.heroes.size() == 2 and not h.host.waiting)

	kit.ok("more go on", _match(["first", "second", "third", "fourth"], part) == "")
	_pass(2.0)
	h = hub.host.link
	kit.ok("a fourth is there, too: %s" % h.host.places(), h.host.places().size() == 4 and h.world.s.heroes.size() == 4)
	kit.ok("and sees it", _door("fourth").link.side.has_view())

	kit.ok("only the host goes on", _match(["first"], part) == "")
	_pass(1.0)
	h = hub.host.link
	kit.ok("alone, and it runs", h.world.s.heroes.size() == 1 and h.world.time > time)

	kit.ok("another computer has the place now", _match(["first", "second"], part, ["second"]) == "")
	var d = _come("second", ["first", "second"], "somebody_else")
	_pass(2.0)
	h = hub.host.link
	kit.ok("they are in: %s" % h.host.places(), h.host.places().size() == 2 and d.link.side.has_view())


func _nonsense() -> void:
	_match(["first", "second"])
	_pass(1.5)
	var h = hub.host.link
	var d := _door("second")
	var rng := RandomNumberGenerator.new()
	for k in 600:
		var bytes := PackedByteArray()
		for i in rng.randi_range(0, 60):
			bytes.append(rng.randi() % 256)
		if k % 3 == 0 and not bytes.is_empty():
			bytes[0] = [78, 88, 98][k / 3 % 2]
		if k % 2 and hub.doors.has(d.who):
			h.came(d.who, bytes)
		elif d.link.side != null and (bytes.is_empty() or bytes[0] != 88):
			d.link.came(0, bytes)
	h.came(77, PackedByteArray([1, 2]))
	var wire = lib.of("together/wire").new()
	var was: Dictionary = d.link._about
	for odd in [5, {"who": 3}, {"who": {}, "men": {"../x": 3}}, {"who": {}, "men": {"p1": "a"}}, {"who": {"p1": [1]}}, {"who": {"x y": "a"}}, {"who": {}, "at": [1]}, {"who": {}, "out": {}}]:
		if d.link.side != null:
			d.link.came(0, PackedByteArray([78]) + wire.pack(odd))
			kit.ok("odd numbers are left out: %s" % [odd], is_same(d.link._about, was))
	_pass(0.5)
	kit.ok("the host plays on", h.world != null and h.world.time > 1.0)


func _waits_in_line() -> void:
	_match(["first", "second"])
	for k in 60:
		hub.busy = 3
		_pass(DT)
	hub.busy = 0
	_pass(2.0)
	kit.ok("a busy line only takes longer", _door("second") != null and _door("second").link.side.has_view())
	kit.ok("packets had to wait", hub.host.link.line.told.refused + _door("second").link.line.told.refused > 0)
	kit.ok("none waits any more", hub.host.link.line._waits.is_empty())
