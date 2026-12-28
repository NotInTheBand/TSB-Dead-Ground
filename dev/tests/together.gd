extends SceneTree
## A host and friends with real packets over a made-up line: what arrives is what the rules say, few bytes, nothing that a
## friend can't know, smooth, and nonsense from either side does no harm.

const Group := "res://dev/tests/group.gd"
var kit
var _groups := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var only := OS.get_cmdline_user_args()
	for t in ["_wire", "_same_view", "_room", "_street", "_square", "_smooth", "_hears_only", "_help", "_drag", "_car", "_dead", "_typed", "_handset", "_away", "_prints", "_nonsense_to_host", "_nonsense_to_guest"]:
		if only.is_empty() or t in only:
			var began := Time.get_ticks_msec()
			call(t)
			for g in _groups:
				g.let_go()
			_groups = []
			if not only.is_empty():
				print(t, " ", Time.get_ticks_msec() - began, " ms")
	kit.done(self)


func _group(scene: Dictionary, roles: Array, seed_ := 1, line := {}):
	var g = load(Group).new()
	kit.ok("everybody gets in", g.setup(kit, scene, roles, seed_, line))
	_groups.append(g)
	return g


## The words of a field are those of no file, so nothing is known beforehand.
func _wire() -> void:
	var wire = kit.lib.of("together/wire").new()
	var rng := RandomNumberGenerator.new()
	var good := true
	var small := true
	for k in 400:
		rng.seed = k
		var a = wire.plain(_anything(rng, 0))
		var b = wire.plain(_other(a, rng)) if k % 2 else wire.plain(_anything(rng, 0))
		var bytes: PackedByteArray = wire.pack(a)
		var got = wire.read(bytes)
		good = good and not wire.bad and wire.same(a, got)
		var change: PackedByteArray = wire.pack_change(a, b)
		got = wire.read_change(change, 0, a)
		good = good and not wire.bad and wire.same(b, got)
		small = small and change.size() <= wire.pack(b).size() + 30
	kit.ok("everything comes back as it was", good)
	kit.ok("a difference isn't larger", small)
	kit.ok("steering signs are left out", wire.read(wire.pack("a\u202eb\u0007c")) == "abc")
	var bytes: PackedByteArray = wire.pack(wire.plain({"at": Vector2(12.344, 188.2), "act": "walk"}))
	kit.ok("a place is short (%d bytes)" % bytes.size(), bytes.size() <= 11)


func _anything(rng: RandomNumberGenerator, deep: int):
	match rng.randi() % (9 if deep < 4 else 6):
		0: return null
		1: return rng.randf() < 0.5
		2: return rng.randi_range(-70000, 70000)
		3: return snappedf(rng.randf_range(-300, 300), [0.01, 0.001][rng.randi() % 2])
		4: return ["at", "walk", "Ёлка", "something else", "", "a\nb"][rng.randi() % 6]
		5: return [snappedf(rng.randf() * 200, 0.01), snappedf(rng.randf() * -20, 0.01)]
		6:
			var out := []
			for i in rng.randi() % 6:
				out.append(_anything(rng, deep + 1))
			return out
	var t := {}
	for i in rng.randi() % 7:
		t[["at", "facing", "x%d" % (rng.randi() % 9), "seen"][rng.randi() % 4]] = _anything(rng, deep + 1)
	return t


func _other(v, rng: RandomNumberGenerator):
	if v is Dictionary:
		var out: Dictionary = v.duplicate()
		for k in v:
			if rng.randf() < 0.3:
				out[k] = _other(v[k], rng)
			elif rng.randf() < 0.1:
				out.erase(k)
		return out
	if v is Array and v.size() > 0:
		var out: Array = v.duplicate()
		var i: int = rng.randi() % v.size()
		out[i] = _other(v[i], rng)
		return out
	return _anything(rng, 3)


## Every view that a friend takes in is what the host's rules gave, to the last number, also over a bad line.
func _same_view() -> void:
	for line in [{}, {"delay": 0.1, "jitter": 0.05, "loss": 0.1}]:
		var g = _group(kit.street(), ["driver", "medic"], 3, line)
		var wire = g.host._wire_scene
		var given := {}
		var wrong := 0
		var looked := 0
		for k in 400:
			if k % 40 == 0:
				g.guests[0].wish("", {"do": "go", "at": [randf_range(-8, 8), randf_range(-10, 4)]})
				g.guests[0].wish("", {"do": "look", "at": [randf_range(-8, 8), randf_range(-10, 4)]})
			g.step()
			for n in g.host.seats[1].sent:
				given[n] = g.host.seats[1].sent[n]
			var last: int = g.guests[0]._last
			if given.has(last):
				looked += 1
				if not wire.same(given[last], g.guests[0]._newest):
					wrong += 1
		kit.ok("the same view arrives (%d looks, %d wrong)" % [looked, wrong], looked > 300 and wrong == 0)
		kit.ok("only one whole view, %d" % g.guests[0].told.wholes, g.guests[0].told.wholes == 1)


func _room() -> void:
	var g = load(Group).new()
	_groups.append(g)
	g.setup(kit, kit.field(), ["driver"])
	g.host.finish()
	g.w = null
	for i in 4:
		g.add("Lena\u202e", "driver", {}, i)
	g.pass_time(0.5)
	var seats: Array = g.host.seats
	kit.ok("four at most", seats.size() == 4 and g.guests[3].stage == "over" and g.guests[3].why.contains("full"))
	var roles := {}
	for s in seats:
		roles[s.role] = true
	kit.ok("each role once", roles.size() == 4)
	kit.ok("names can be told apart: %s" % [seats.map(func(s): return s.name)], seats[1].name == "Lena" and seats[2].name == "Lena 2")
	g.guests[0].seat(seats[2].role, true)
	g.pass_time(0.2)
	kit.ok("a taken role stays with whoever has it", roles.size() == 4 and seats[1].role != seats[2].role and seats[1].ready)
	kit.ok("not everybody is ready", not g.host.all_ready())
	g.guests[1].leave()
	g.pass_time(0.2)
	kit.ok("whoever leaves is gone", g.host.seats.size() == 3 and g.guests[0].seats.size() == 3)
	var n: int = g.add("Old", "scout", {}, 9)
	g.guests[n].leave()
	n = g.add("Old", "scout", {}, 9)
	g.there[n]._under_way = []
	g.guests[n]._to("H", {"game": "dead_ground", "wire": 1, "print": "something else", "name": "Old", "role": "scout", "token": ""}, true)
	g.pass_time(0.3)
	kit.ok("another version is told so: %s" % g.guests[n].why, g.guests[n].why.contains("version"))
	g.host.leave()
	g.pass_time(0.2)
	kit.ok("the host's end is told: %s" % g.guests[0].why, g.guests[0].stage == "over" and g.guests[0].why.contains("ended"))


## Four in the street for a while: how many bytes, and how big the first view is.
func _street() -> void:
	var g = _group(kit.street(), ["driver", "medic", "scout", "signaller"], 2, {"delay": 0.04, "loss": 0.02})
	var first: int = g.back[0].most
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	g.w.doors.swing(g.w, "yard_gate", true, "p1")
	var before: Array = g.back.map(func(l): return l.sent)
	var up: Array = g.there.map(func(l): return l.sent)
	var slow := 0
	for k in 1600:
		for n in 3:
			if rng.randf() < 0.05:
				g.guests[n].wish("", {"do": "go", "at": [rng.randf_range(-20, 20), rng.randf_range(20, 170)], "run": rng.randf() < 0.3})
			if rng.randf() < 0.3:
				g.guests[n].wish("", {"do": "look", "at": [rng.randf_range(-40, 40), rng.randf_range(-10, 200)]})
		for h in g.w.s.heroes.values():
			h.health = 100.0
		g.step()
		for q in g.guests:
			q.view("")
			q.news("")
	var each := []
	for n in 3:
		each.append(snappedf((g.back[n].sent - before[n]) / 80.0 / 1000.0, 0.01))
	print("      to each guest, KB/s: %s, back %.2f, first view %d bytes, largest packet %d" % [each, (g.there[0].sent - up[0]) / 80000.0, first, g.back[0].most])
	kit.ok("under 4 KB/s for each", each.max() < 4.0)
	kit.ok("the first view is under 20 KB", first < 20000)
	kit.ok("nothing refused", g.host.told.refused == 0 and g.guests.all(func(q): return q._strange == 0))


## The same among people and cars, the most that there is to tell.
func _square() -> void:
	var g = load(Group).new()
	_groups.append(g)
	g.town = true
	kit.ok("everybody gets in", g.setup(kit, kit.lib.json("data/scenes/square_try"), ["driver", "medic", "scout", "signaller"], 2, {"delay": 0.04, "loss": 0.02}))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var before: Array = g.back.map(func(l): return l.sent)
	var most := 0
	var size: Array = g.scene.size
	var began := Time.get_ticks_msec()
	for k in 1200:
		for n in 3:
			if rng.randf() < 0.05:
				g.guests[n].wish("", {"do": "go", "at": [rng.randf_range(size[0], size[2]) * 0.4, rng.randf_range(size[1], size[3]) * 0.4], "run": rng.randf() < 0.3})
			if rng.randf() < 0.2:
				g.guests[n].wish("", {"do": "look", "at": [rng.randf_range(size[0], size[2]) * 0.3, rng.randf_range(size[1], size[3]) * 0.3]})
		for h in g.w.s.heroes.values():
			h.health = 100.0
		if k == 700:
			for i in 6:
				g.w.infected.add(g.w, {"id": "x%d" % i, "kind": "stander", "at": Vector2(i, 3), "facing": 0.0, "look": {}})
		g.step()
		for q in g.guests:
			most = maxi(most, q.view("").seen.size())
			q.news("")
	var each: Array = g.back.map(func(l): return snappedf((l.sent - before[g.back.find(l)]) / 60000.0, 0.01))
	print("      among people and cars, KB/s: %s, up to %d in sight, largest packet %d, a step of all four takes %.1f ms" % [each, most, g.back[0].most, (Time.get_ticks_msec() - began) / 1200.0])
	kit.ok("under 4 KB/s for each", each.max() < 4.0)
	kit.ok("nothing refused", g.host.told.refused == 0 and g.guests.all(func(q): return q._strange == 0))


## How evenly the own person and others move in the picture, and how soon after the order.
func _smooth() -> void:
	for line in [{"delay": 0.0}, {"delay": 0.04, "jitter": 0.01, "loss": 0.02}, {"delay": 0.1, "jitter": 0.02, "loss": 0.02}]:
		var f: Dictionary = kit.field({"walls": [{"from": [6, -4], "to": [6, 3], "height": 3}, {"from": [-6, -9], "to": [2, -9], "height": 3}], "start": [[-12, 0, 0], [0, 3, 0]]})
		var g = _group(f, ["driver", "medic"], 1, line)
		var q = g.guests[0]
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		var worst := 0.0
		var worst_other := 0.0
		var wrong := 0.0
		var late := []
		var last := Vector2.INF
		var last_other := Vector2.INF
		var jumps := 0
		q.wish("", {"do": "look", "at": [-12, 0]})
		g.w.wish("p1", {"do": "look", "at": [12, 0]})
		g.pass_time(2.0)
		for round_ in 12:
			var at: Array = [snappedf(rng.randf_range(-14, 14), 0.01), snappedf(rng.randf_range(-14, 14), 0.01)]
			var run := round_ % 3 == 0
			q.wish("", {"do": "go", "at": at, "run": run})
			g.w.wish("p1", {"do": "go", "at": [-12 + rng.randf_range(-3, 3), rng.randf_range(-8, 8)]})
			var from: Array = q.view("").me.at
			var began := -1.0
			for k in 90:
				g.step()
				q.wish("", {"do": "look", "at": [-12, 0]})
				var v: Dictionary = q.view("")
				var p := Vector2(v.me.at[0], v.me.at[1])
				if began < 0.0 and p.distance_to(Vector2(from[0], from[1])) > 0.05:
					began = k * 0.05
				if last != Vector2.INF:
					var step := p.distance_to(last)
					worst = maxf(worst, step)
					if step > 0.4:
						jumps += 1
				last = p
				if v.seen.has("p1"):
					var o := Vector2(v.seen.p1.at[0], v.seen.p1.at[1])
					if last_other != Vector2.INF:
						worst_other = maxf(worst_other, o.distance_to(last_other))
					last_other = o
				else:
					last_other = Vector2.INF
			late.append(began)
			# after 4.5 s they may still walk, so only the end of a walk is compared
			if not g.w.body.is_going("p2") and q._guess.is_empty():
				var real: Vector2 = g.w.s.heroes.p2.at
				wrong = maxf(wrong, real.distance_to(last))
		print("      line %.0f ms there and back: moves %.2f s after the order, largest step in 0.05 s %.2f m (own), %.2f m (others), at rest %.2f m wrong, farthest from the way %.2f m, %d jumps" % [
			line.delay * 2000, late.max(), worst, worst_other, wrong, q.told.far, q.told.snaps])
		kit.ok("the own person goes at once", late.max() <= 0.15)
		kit.ok("the own person doesn't jump (%.2f)" % worst, worst < 0.42)
		kit.ok("others don't jump (%.2f)" % worst_other, worst_other < 0.2)
		kit.ok("both agree where they stand (%.2f)" % wrong, wrong < 0.1)
		kit.ok("never set down anew", q.told.snaps == 0)


## Looks into every packet: whoever a friend doesn't see has no exact place in it, players included.
func _hears_only() -> void:
	var g = _group(kit.street(), ["driver", "medic", "scout"], 4)
	var inside := []
	var wire = kit.lib.of("together/wire").new()
	wire.know([g.scene, kit.lib.json("data/scenes/cooper_street.words")])
	var rng := RandomNumberGenerator.new()
	var looks := 0
	var exact := 0
	var heard := 0
	g.w.doors.swing(g.w, "yard_gate", true, "p1")
	for k in 1800:
		for n in 2:
			if rng.randf() < 0.05:
				g.guests[n].wish("", {"do": "go", "at": [rng.randf_range(-20, 20), rng.randf_range(0, 170)], "run": rng.randf() < 0.3})
			if rng.randf() < 0.2:
				g.guests[n].wish("", {"do": "look", "at": [rng.randf_range(-40, 40), rng.randf_range(-10, 180)]})
			if rng.randf() < 0.02:
				g.guests[n].wish("", {"do": ["call", "say"][rng.randi() % 2], "text": "here"})
		if rng.randf() < 0.03:
			g.w.wish("p1", {"do": "go", "at": [rng.randf_range(-20, 20), rng.randf_range(0, 170)], "run": true})
		for h in g.w.s.heroes.values():
			h.health = 100.0
		var got := []
		g.back[0].listen = func(b): got.append(b)
		g.step()
		var me: Dictionary = g.w.s.heroes.p2
		for b: PackedByteArray in got:
			var kind := char(b[0])
			if not kind in ["v", "e"]:
				continue
			looks += 1
			var from := 2 if kind == "e" else 10
			var v = wire.read(b, from) if kind == "e" or b.decode_u32(6) == 0 else _bare_change(wire, b, from)
			var text := JSON.stringify(v)
			if text.contains("\"off\"") and text.contains("typed"):
				heard += 1
			var told: Array = v[1] if kind == "e" else []
			if told.any(func(e): return e.kind in ["shot", "throw", "hit"]):
				continue
			for o in g.w.s.heroes.values() + g.w.s.infected.values():
				if o.id != "p2" and not me.seen.has(o.id) and me.at.distance_to(o.at) > 1.0 and text.contains(JSON.stringify(g.w.plain(o.at))):
					exact += 1
					print("      told: ", o.id, " ", o.at, " ", kind, " ", text.left(600))
	kit.ok("%d packets: no exact place of anybody out of sight (%d)" % [looks, exact], looks > 500 and exact == 0)
	kit.ok("but words from there are heard (%d)" % heard, heard > 0)


## The difference as a table, without what it belongs to: only for looking inside.
func _bare_change(wire, b: PackedByteArray, from: int):
	wire._open(b, from)
	return _loose(wire)


func _loose(wire):
	var what: int = wire._byte()
	if what == wire.GONE:
		return "gone"
	if what != wire.DIG:
		return wire._of(what, 0)
	# whether a list or a table was changed isn't in the bytes: here only orders, bag and friends are lists
	var out := {}
	for i in wire._many():
		var k: String = wire._take_key()
		out[k] = _loose_list(wire) if k in ["orders", "bag", "friends", "goals", "verbs", "at"] and wire._b[wire._p] == wire.DIG else _loose(wire)
	return out


func _loose_list(wire):
	wire._byte()
	var out := {}
	for i in wire._many():
		var k: int = wire._take_number()
		out[k] = _loose(wire)
	return out


func _help() -> void:
	for with in [false, true]:
		var g = _group(kit.field({"start": [[0, 0, 0], [4, 0, PI]]}), ["driver", "scout"], 1, {"delay": 0.05})
		var a: Dictionary = g.w.s.heroes.p1
		var q = g.guests[0]
		if with:
			g.w.things.give(g.w, g.w.s.heroes.p2, "dressing", 1)
		g.w.hero.hurt(g.w, a, 200.0, "")
		g.pass_time(0.6)
		var v: Dictionary = q.view("")
		kit.ok("the friend is told who is down, and how long", v.friends[0].state == "down" and v.friends[0].left > 58.0 and v.friends[0].left <= 60.0)
		kit.ok("and hears of it", q.news("").any(func(e): return e.kind == "down" and e.who == "p1"))
		q.wish("", {"do": "help", "target": "p1"})
		g.until(8.0, func(): return q.view("").me.doing != null)
		kit.ok("the friend's screen shows it", q.view("").me.doing != null and q.view("").me.doing.what == "help")
		var t: float = g.until(9.0, func(): return a.state == "up")
		kit.ok("up again after %.1f s" % t, absf(t - (3.0 if with else 5.0)) < 0.5)
		kit.ok("with 30 health and one wound", a.health == 30.0 and a.wounds == 1)


func _drag() -> void:
	var g = _group(kit.field({"start": [[0, 0, 0], [3, 0, PI]]}), ["driver", "medic"], 1, {"delay": 0.05})
	var a: Dictionary = g.w.s.heroes.p1
	var q = g.guests[0]
	g.w.hero.hurt(g.w, a, 200.0, "")
	g.pass_time(0.5)
	q.wish("", {"do": "ability", "target": "p1"})
	g.until(9.0, func(): return q.view("").me.ability.state == "on")
	q.wish("", {"do": "go", "at": [15, 0]})
	g.pass_time(6.0)
	kit.ok("the medic drags them along (%.1f m)" % a.at.x, a.at.x > 3.0 and a.state == "down")
	var t: float = g.until(12.0, func(): return a.state == "up")
	kit.ok("and has them up on the way", t < 12.0 and a.wounds == 1)


func _car() -> void:
	var g = load(Group).new()
	_groups.append(g)
	g.town = true
	g.setup(kit, kit.lib.json("data/scenes/square_try"), ["driver", "medic"], 2, {"delay": 0.05})
	var q = g.guests[0]
	g.w.body.bodies.p2.at = Vector2(7, -20)
	g.pass_time(0.5)
	q.wish("", {"do": "look", "at": [4.7, -20.5]})
	g.pass_time(0.8)
	q.wish("", {"do": "use", "target": "beige_car", "how": "drive"})
	var t: float = g.until(12.0, func(): return q.view("").me.get("car") != null and q.view("").me.car.engine)
	kit.ok("a friend gets in and starts it (%.1f s)" % t, t < 12.0)
	q.wish("", {"do": "go", "at": [1.6, -50]})
	var last := Vector2.INF
	var worst := 0.0
	for k in 160:
		g.step()
		var v: Dictionary = q.view("")
		var at := Vector2(v.me.at[0], v.me.at[1])
		if last != Vector2.INF:
			worst = maxf(worst, at.distance_to(last))
		last = at
	kit.ok("drives (%s)" % last, last.distance_to(Vector2(4.7, -20.5)) > 8.0 and last.distance_to(g.w.s.heroes.p2.at) < 3.0)
	kit.ok("evenly (%.2f m)" % worst, worst < 0.9)
	kit.ok("no view refused", q._strange == 0)


const STOVE := {"id": "field", "buildings": [{"id": "hut", "name": "Hut", "rect": [10, -5, 10, 10], "enter": true}],
	"props": [{"id": "s", "kind": "stove", "at": [18, 0], "size": [1, 1], "height": 1, "blocks": "walk", "light": true}],
	"spots": [{"id": "stove", "kind": "stove", "at": [18, 0], "label": "Stove", "seconds": 5, "holds": []}]}


func _dead() -> void:
	var g = _group(kit.field(STOVE), ["driver", "scout"], 1, {"delay": 0.05})
	var b: Dictionary = g.w.s.heroes.p2
	var q = g.guests[0]
	g.w.hero.hurt(g.w, b, 200.0, "")
	g.pass_time(0.5)
	b.left = 0.2
	g.pass_time(1.0)
	kit.ok("dead, and their screen says so", q.view("").me.state == "dead")
	g.w.wish("p1", {"do": "go", "at": [15, 0]})
	g.until(20.0, func(): return b.state == "up")
	g.pass_time(1.0)
	var v: Dictionary = q.view("")
	kit.ok("back at the stove the other reached", v.me.state == "up" and Vector2(v.me.at[0], v.me.at[1]).distance_to(Vector2(18, 0)) < 4.0)
	kit.ok("told: %s" % [q.news("").map(func(e): return e.kind)], true)


func _typed() -> void:
	var g = _group(kit.field({"walls": [{"from": [5, -30], "to": [5, 30], "height": 3}], "start": [[0, 0, 0], [9, 0, 0]]}), ["driver", "scout"])
	var q = g.guests[0]
	q.news("")
	g.w.wish("p1", {"do": "say", "text": "over here"})
	g.pass_time(0.5)
	var e: Array = q.news("").filter(func(n): return n.kind == "say")
	kit.ok("typed words come through a wall, at a rough place", e.size() == 1 and e[0].text == "over here" and e[0].name == "Host" and e[0].off >= 3.0)
	g.pass_time(1.0)
	q.news("")
	g.w.wish("p1", {"do": "call"})
	g.pass_time(0.5)
	e = q.news("").filter(func(n): return n.kind == "noise" and n.what == "call")
	kit.ok("a call, too", e.size() == 1 and e[0].off >= 3.0)
	kit.ok("and the friend is marked as heard", q.view("").friends[0].heard != null)
	g.w.news("p1")
	q.wish("", {"do": "say", "text": "x".repeat(700)})
	g.pass_time(0.4)
	e = g.w.news("p1").filter(func(n): return n.kind == "say")
	kit.ok("the other way round, not longer than 160", e.size() == 1 and e[0].text.length() == 160 and e[0].name == "Friend 1")
	for k in 40:
		q.wish("", {"do": "say", "text": "%d" % k})
	g.pass_time(1.0)
	e = g.w.news("p1").filter(func(n): return n.kind == "say")
	kit.ok("nobody floods the others (%d of 40)" % e.size(), e.size() <= 7)


func _handset() -> void:
	var g = _group(kit.field({"course": [{"id": "ask", "when": {"start": true}, "do": [{"choice": "handset", "for": "whoever", "text": "Who speaks?", "seconds": 60, "answers": [{"text": "We do", "do": [{"flag": "we"}]}, {"text": "Nobody", "do": []}]}]}]}), ["driver", "scout"])
	var q = g.guests[0]
	var v: Dictionary = q.view("")
	var mine: String = g.w.s.question.who
	kit.ok("both see the question", v.choice != null and v.choice.answers == ["We do", "Nobody"] and g.w.view("p1").choice != null)
	kit.ok("only one may answer it", v.choice.mine == (mine == "p2"))
	g.w.s.question.who = "p1"
	q.wish("", {"do": "choose", "id": "handset", "n": 0})
	g.pass_time(0.4)
	kit.ok("not somebody else", not g.w.s.question.is_empty() and q.news("").any(func(e): return e.kind == "no"))
	g.w.s.question.who = "p2"
	g.pass_time(0.3)
	kit.ok("now it is theirs", q.view("").choice.mine)
	q.wish("", {"do": "choose", "id": "handset", "n": 0})
	g.pass_time(0.4)
	kit.ok("and it counts", g.w.s.flags.has("we") and q.view("").choice == null)


func _away() -> void:
	var f: Dictionary = kit.field(STOVE)
	f.infected = [{"id": "a", "kind": "stander", "at": [-3, 3], "facing": 0.0, "players": 1}]
	f.course = [{"id": "in", "when": {"enters": ["all_up", "hut"]}, "do": [{"flag": "all_in"}]}]
	f.places = {"hut": {"rect": [10, -5, 10, 10]}}
	f.start = [[0, 0, 0], [-3, 6, 0]]
	var g = _group(f, ["driver", "scout"])
	var q = g.guests[0]
	var token: String = q.token
	q.wish("", {"do": "go", "at": [-20, 6]})
	g.pass_time(2.0)
	g.there[0].cut = true
	g.back[0].cut = true
	g.pass_time(9.0)
	kit.ok("a line that is gone is noticed", not g.host.seats[1].here and g.w.away.has("p2"))
	kit.ok("the others are told", g.w.news("p1").any(func(e): return e.kind == "say" and e.text.contains("line")))
	g.w.s.infected.a.at = g.w.s.heroes.p2.at + Vector2(1.2, 0)
	g.w.body.bodies.a.at = g.w.s.infected.a.at
	g.pass_time(6.0)
	kit.ok("nobody goes for them", g.w.s.heroes.p2.state == "up" and g.w.s.heroes.p2.health == 100.0)
	g.w.infected.hurt(g.w, g.w.s.infected.a, 500.0, Vector2.ZERO, "p1")
	g.w.wish("p1", {"do": "go", "at": [15, 0]})
	g.pass_time(12.0)
	kit.ok("nobody has to wait for them", g.w.s.flags.has("all_in"))
	kit.ok("they come along to the stove", g.w.s.heroes.p2.at.distance_to(Vector2(18, 0)) < 4.0)
	var n: int = g.add("Somebody", "scout", {}, 5, "0123456789abcdef0123456789abcdef")
	g.pass_time(0.5)
	kit.ok("a stranger doesn't get their person", g.guests[n].stage == "over" and not g.host.seats[1].here)
	for k in 3000:
		g.w.tell("p2", {"kind": "no", "text": "Something from while they were away"})
	g.pass_time(0.1)
	n = g.add("Friend 1", "scout", {}, 6, token)
	g.pass_time(1.5)
	var back = g.guests[n]
	kit.ok("nobody hears all they missed", back.news("").size() < 20)
	kit.ok("whoever comes back is their own person again", back.stage == "match" and back.me == "p2" and g.host.seats[1].here and not g.w.away.has("p2"))
	kit.ok("and sees at once", back.has_view() and Vector2(back.view("").me.at[0], back.view("").me.at[1]).distance_to(g.w.s.heroes.p2.at) < 0.2)
	back.wish("", {"do": "go", "at": [16, 3]})
	g.pass_time(3.0)
	kit.ok("and can walk", g.w.s.heroes.p2.at.distance_to(Vector2(16, 3)) < 0.6)
	# everybody falls: whoever is away doesn't keep it from ending
	g.guests[n].leave()
	g.pass_time(0.3)
	g.w.hero.hurt(g.w, g.w.s.heroes.p1, 500.0, "")
	g.pass_time(5.0)
	# a kept match, begun again: the places wait for the same people
	var kept: Dictionary = JSON.parse_string(JSON.stringify(g.host.keep()))
	var again = kit.lib.of("together/host").new()
	again.setup(kit.lib, "Host", "driver")
	again.put_back(kept)
	kit.ok("a kept match knows who was who", again.players().size() == 2 and again.seats[1].name == "Friend 1" and again.all_ready())
	again._hello(5, {"game": "dead_ground", "wire": 1, "print": again._print, "name": "x", "role": "medic", "token": token})
	kit.ok("and gives them their place", again.seats.size() == 2 and again.seats[1].here and again.seats[1].from == 5)
	kit.ok("the others fall: back to the stove", g.w.count.back == 1 and g.w.s.heroes.p1.state == "up")


## Thousands of prints in the snow at once, as after coming back: they come a few at a time, and the newest word on each counts.
func _prints() -> void:
	var f: Dictionary = kit.field()
	f.start = [[0, 0, 0], [4, 0, 0]]
	var g = _group(f, ["driver", "scout"])
	g.guests[0].news("")
	var one := func(n: int, age: int) -> Array: return [100000 + n, 0.5 * n, -12.25, 1.57, "steps", 0.8, 900.0, "" if age < 0 else "limps", age]
	g.w.tell("p2", {"kind": "tracks", "points": [one.call(9999, -1)]})
	g.w.tell("p2", {"kind": "tracks", "all": true, "points": range(3000).map(func(n): return one.call(n, -1))})
	g.w.tell("p2", {"kind": "tracks", "points": [one.call(2999, 60)]})
	var has := {}
	var firsts := 0
	var before: int = g.back[0].sent
	g.back[0].most = 0
	for k in 280:
		g.pass_time(0.05)
		for e in g.guests[0].news(""):
			if e.kind == "tracks":
				if e.get("all", false):
					has = {}
					firsts += 1
				for p in e.points:
					if p[0] >= 100000:		# the world may have prints of its own
						has[p[0]] = p
	print("      3000 prints: %d KB, largest packet %d" % [(g.back[0].sent - before) / 1000, g.back[0].most])
	kit.ok("all prints arrive, the old ones are forgotten first", has.size() == 3000 and firsts == 1 and has.get(100007) == one.call(7, -1))
	kit.ok("the newest word on one counts", has.get(102999) == one.call(2999, 60))
	kit.ok("in packets that go through in one piece", g.back[0].most < 1200)
	var shape = kit.lib.of("together/shape")
	kit.ok("a print that is none is refused", not shape.fits_news({"kind": "tracks", "points": [[1, 2, 3]]}) and not shape.fits_news({"kind": "tracks", "points": [[1, INF, 3, 0, "steps", 1, 1, "", -1]]}))


func _garbage(rng: RandomNumberGenerator, wire, k: int, kinds: String) -> PackedByteArray:
	var b := PackedByteArray([kinds.unicode_at(rng.randi() % kinds.length())])
	match k % 8:
		0:
			for i in rng.randi() % 60:
				b.append(rng.randi() % 256)
		1:
			b.append(1)
			b.append_array(wire.pack(_anything(rng, 0)))
		2:		# far too deep
			b.append(1)
			for i in 1500:
				b.append_array([wire.LIST, 1])
		3:		# claims a million parts
			b.append_array([1, wire.LIST, 255, 255, 255, 127])
		4:		# far too long
			b.resize(5000 + rng.randi() % 60000)
		5:		# a wish that looks almost right
			b = PackedByteArray([87, 1])
			var w := {"do": ["go", "use", "say", "choose", "pocket", "attack", "stance", "ability"][rng.randi() % 8], "at": [[1.0, INF], ["a", 2.0], [1e30, 1.0], [1.0], 5, _anything(rng, 2)][rng.randi() % 6],
				"target": [_anything(rng, 2), "../../x", "p1", "yard_gate"][rng.randi() % 4], "n": [-5, 1e18, "x", 3][rng.randi() % 4], "text": _anything(rng, 2), "id": _anything(rng, 3), "to": _anything(rng, 3), "run": _anything(rng, 3)}
			b.append_array(wire.pack([_anything(rng, 4) if rng.randf() < 0.3 else k, wire.plain(w)]))
		6:		# an answer that looks almost right
			b = PackedByteArray([65])
			b.append_array(wire.pack([1, rng.randi() % 5000, k * 10, [[INF, 0.0], [5.0, 5.0], "x", null][rng.randi() % 4]]))
		7:
			b.append_array(wire.pack({"role": _anything(rng, 2), "ready": _anything(rng, 3), "token": "x", "text": _anything(rng, 2), "name": 5, "scene": "../lib", "players": [], "you": "p2", "round": 1, "seats": _anything(rng, 1), "seat": 9}))
	return b


func _nonsense_to_host() -> void:
	var g = _group(kit.street(), ["driver", "medic"], 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var wire = g.host._wire_scene
	var was := JSON.stringify(g.w.view("p1").me.bag)
	var hung := [false]
	g.host.drop = func(_from): hung[0] = true
	for k in 1200:
		g.host.came(0 if k % 3 else 77, _garbage(rng, wire, k, "SAWLHQPxzz"))
		if g.host.seats[1].from == null:
			# has been thrown out: comes in again
			g.host.seats[1].from = 0
			g.host.seats[1].here = true
			g.host.seats[1].bad = 0
			g.host.seats[1].loaded = true
		if k % 10 == 0:
			g.step()
	kit.ok("the host goes on", g.host.running and g.host.seats.size() == 2 and g.w.s.heroes.size() == 2)
	kit.ok("whoever sends nonsense is thrown out", hung[0])
	kit.ok("nothing of the host's own person has changed", JSON.stringify(g.w.view("p1").me.bag) == was)
	var h: Dictionary = g.w.s.heroes.p2
	kit.ok("all numbers are sound", is_finite(h.at.x) and is_finite(h.at.y) and (h.look == null or h.look.is_finite()))
	# too many
	g = _group(kit.field(), ["driver", "medic"], 1)
	var began := Time.get_ticks_msec()
	var before: int = g.host.told.refused
	for k in 3000:
		g.guests[0].wish("", {"do": "go", "at": [k % 20, k % 13]})
	g.pass_time(0.5)
	kit.ok("3000 orders at once don't hold anybody up (%d ms)" % (Time.get_ticks_msec() - began), Time.get_ticks_msec() - began < 1500)
	kit.ok("most aren't even read (%d)" % (g.host.told.refused - before), g.host.told.refused - before > 2500)
	kit.ok("one's own person only", g.host.clean_wish(g.host._shape, {"do": "go", "at": [1.0, 2.0], "player": "p1", "by": "p1"}).keys() == ["do", "at"])
	kit.ok("several units by their ids", g.host.clean_wish(g.host._shape, {"do": "go", "at": [1.0, 2.0], "who": "p2,timur"}).get("who") == "p2,timur"
		and g.host.clean_wish(g.host._shape, {"do": "go", "at": [1.0, 2.0], "who": "p2, [b]"}).is_empty() and g.host.clean_wish(g.host._shape, {"do": "go", "at": [1.0, 2.0], "who": ["p2"]}).is_empty())
	before = g.w.s.heroes.p1.want.hash()
	g.w.wish("p2", {"do": "go", "at": Vector2(1, 2), "who": "p1"})
	kit.ok("somebody else's person doesn't listen", g.w.s.heroes.p1.want.hash() == before)


func _nonsense_to_guest() -> void:
	var g = _group(kit.street(), ["driver", "medic"], 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var q = g.guests[0]
	var wire = kit.lib.of("together/wire").new()
	wire.know([g.scene, kit.lib.json("data/scenes/cooper_street.words")])
	var shape = kit.lib.of("together/shape")
	var good := true
	for k in 1500:
		var kind := "verhbx"[rng.randi() % 6]
		var b := _garbage(rng, wire, k, kind)
		if k % 2 and q.has_view():
			# a real view in which one part is something else
			var v: Dictionary = q._newest.duplicate(true)
			var where: Dictionary = [v, v.me, v.seen, v.me.sight][rng.randi() % 4]
			if not where.is_empty():
				where[where.keys()[rng.randi() % where.size()]] = _anything(rng, 2)
			b = PackedByteArray([118, q._round]) + g.host._four(q._last + 1 + k % 3) + g.host._four(0)
			b.append_array(wire.pack(wire.plain(v)))
		q.came(b)
		if q.stage != "match":
			q.stage = "match"
			q._loaded = true
		q._strange = 0
		q.tick(0.05)
		if q.has_view():
			good = good and shape.fits(q._newest, shape.VIEW)
			for e in q.news(""):
				good = good and shape.fits_news(e)
			q.view("")
	kit.ok("only what has the right shape gets to the screen", good)
	q = load("res://dead_ground/together/guest.gd").new()
	q.setup(kit.lib, "x", "scout")
	for k in 100:
		q.came(_garbage(rng, wire, k, "verbx"))
	kit.ok("before the welcome nothing counts", q.stage in ["", "over"])
