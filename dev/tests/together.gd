extends SceneTree
## A host and friends with real packets over a made-up line: what arrives is what the rules say, few bytes, nothing that a
## friend can't know, smooth, and nonsense from either side does no harm.

const Group := "res://dev/tests/group.gd"
var kit
var _groups := []


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	var only := OS.get_cmdline_user_args()
	for t in ["_wire", "_same_view", "_room", "_street", "_square", "_smooth", "_hears_only", "_help", "_drag", "_car", "_dead", "_typed", "_handset", "_away", "_newcomer", "_again", "_from_a_save", "_at_the_door", "_trading", "_scenes", "_prints", "_nonsense_to_host", "_nonsense_to_guest"]:
		if only.is_empty() or t in only or "rest" in only and t != "_scenes":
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
	# hundreds who walk, come and go, each time against what the other side made of the time before
	var here := {}
	var hers := {}
	var most := 0.0
	good = true
	rng.seed = 7
	for k in 200:
		var next := {}
		for id in here:
			if rng.randf() > 0.02:
				var at: Array = here[id].at
				next[id] = {"at": Vector2(at[0] + rng.randf_range(-0.3, 0.3), at[1] + rng.randf_range(-0.3, 0.3)), "facing": rng.randf_range(-PI, PI), "act": "walk", "kind": "infected", "look": here[id].look}
		for i in rng.randi() % 5:
			next["%s_%d" % [["lenin_street", "infected", "a"][i % 3], rng.randi() % 1000]] = {"at": Vector2(rng.randf_range(-2000, 2000), rng.randf_range(-2000, 2000)), "facing": 0.0, "act": "stand", "kind": "infected", "look": {"clothes": ["coat", "smock"][k % 2]}}
		next = wire.plain(next)
		var change: PackedByteArray = wire.pack_change(here, next)
		hers = wire.read_change(change, 0, hers)
		good = good and not wire.bad and wire.same(next, hers)
		if not good:
			break
		if next.size() > 40:
			most = maxf(most, change.size() / float(next.size()))
		here = next
	kit.ok("a crowd that walks arrives as it is", good and here.size() > 40)
	kit.ok("and takes few bytes for each (%.1f)" % most, most < 17.0)
	wire.read_change(PackedByteArray([13, 1, 255, 255, 1, 0]), 0, {"b": 1})
	kit.ok("a name that isn't there is refused", wire.bad)
	wire.read_change(PackedByteArray([13, 1, 0, 1, 97, 15, 0, 1, 98]), 0, {"c": {"kind": "infected"}})
	kit.ok("and so is being like somebody who isn't there", wire.bad)
	var likes := {"infected_7": {"kind": "infected", "look": {"clothes": "coat"}, "at": [1.0, 2.0], "facing": 0.0, "act": "wander", "since": 3.0, "state": "stand", "type": "stander", "from": 32.0, "snow": 0.0}}
	var more: Dictionary = likes.duplicate(true)
	more.infected_8 = more.infected_7.duplicate(true)
	more.infected_8.at = [8.0, -30.0]
	bytes = wire.pack_change(likes, more)
	kit.ok("one who looks like somebody there is short (%d bytes)" % bytes.size(), bytes.size() <= 30 and wire.same(more, wire.read_change(bytes, 0, likes)))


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
	kit.ok("in the room nobody has a name in a seat", not str(g.host.who.save()).contains("Host"))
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
	g.guests[n]._to("H", {"game": "dead_ground", "wire": 1, "print": "something else"}, true)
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
	# aim: 4. With eight other seeds the highest was 4.0 on average and 4.2 at most (29 December 2026)
	kit.ok("under 4.3 KB/s for each", each.max() < 4.3)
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
	rng.seed = int(OS.get_environment("SEED")) if OS.has_environment("SEED") else randi()
	var looks := 0
	var exact := 0
	var heard := 0
	var unread := 0
	var given := {}			# every view that the host sent, by its number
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
		var me: Dictionary = g.w.s.heroes.p2
		# whoever turns away in the same step may still be told of what was in sight when it happened
		var before := {}
		for o in g.w.s.heroes.values() + g.w.s.infected.values():
			before[o.id] = o.id != "p2" and (me.seen.has(o.id) or g.w.sight.is_in_sight(g.w, me, o.at))
		g.step()
		given.merge(g.host.seats[1].sent)
		for b: PackedByteArray in got:
			var kind := char(b[0])
			if not kind in ["v", "e"]:
				continue
			looks += 1
			var from := 2 if kind == "e" else 10
			var v = wire.read(b, from) if kind == "e" or b.decode_u32(6) == 0 else _bare_change(wire, b, from, given.get(b.decode_u32(6)))
			if v == null:
				unread += 1
			var text := JSON.stringify(v)
			if text.contains("\"off\"") and text.contains("typed"):
				heard += 1
			var told: Array = v[1] if kind == "e" else []
			if told.any(func(e): return e.kind in ["shot", "throw", "hit"]):
				continue
			for o in g.w.s.heroes.values() + g.w.s.infected.values():
				# `seen` follows a tenth of a second later than the look itself, which counts for what is heard
				if o.id != "p2" and not before.get(o.id, false) and not me.seen.has(o.id) and not g.w.sight.is_in_sight(g.w, me, o.at) and me.at.distance_to(o.at) > 1.0 and text.contains(JSON.stringify(g.w.plain(o.at))):
					exact += 1
					print("      SEED=", rng.seed, " told: ", o.id, " ", o.at, " ", kind, " ", text.left(600))
	kit.ok("every one of %d packets can be read (%d not)" % [looks, unread], unread == 0)
	kit.ok("%d packets: no exact place of anybody out of sight (%d)" % [looks, exact], looks > 500 and exact == 0)
	kit.ok("but words from there are heard (%d)" % heard, heard > 0)


## The difference as a table, without what it belongs to: only for looking inside. `old` is the view it was made against: names,
## lists and steps in the bytes can only be read beside it. null if that doesn't come out even.
func _bare_change(wire, b: PackedByteArray, from: int, old):
	wire._open(b, from)
	var out = _loose(wire, old)
	return null if wire.bad or wire._p != b.size() else out


func _loose(wire, old):
	var what: int = wire._byte()
	if what == wire.GONE:
		return "gone"
	if what == wire.STEP:
		wire._p -= 1
		return wire._take_change(old, 0)
	if what != wire.DIG:
		return wire._of(what, 0)
	var out := {}
	if old is Array:
		for i in wire._many():
			var k: int = wire._take_number()
			if wire.bad or k >= old.size():
				wire.bad = true
				return null
			out[k] = _loose(wire, old[k])
		return out
	if not old is Dictionary:
		wire.bad = true
		return null
	var many: int = wire._many()
	var there: Array = wire._names_in(old) if many > 0 else []
	for i in many:
		var k: String = wire._take_key(there)
		var beside = old.get(k)
		if not wire.bad and wire._p < wire._b.size() and wire._b[wire._p] == wire.LIKE:
			wire._p += 1
			beside = old.get(wire._take_key(there))
		if wire.bad:
			return null
		out[k] = _loose(wire, beside)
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


## Their line is gone in the middle: their person leaves the world, and is theirs again afterwards.
func _away() -> void:
	var f: Dictionary = kit.field(STOVE)
	f.course = [{"id": "in", "when": {"enters": ["all_up", "hut"]}, "do": [{"flag": "all_in"}]}]
	f.places = {"hut": {"rect": [10, -5, 10, 10]}}
	f.start = [[0, 0, 0], [-3, 6, 0], [0, 3, 0]]
	var g = _group(f, ["driver", "scout", "medic"])
	var q = g.guests[0]
	g.w.things.give(g.w, g.w.s.heroes.p2, "dressing", 2)
	q.wish("", {"do": "go", "at": [-20, 6]})
	g.pass_time(2.0)
	g.w.news("p1")
	g.guests[1].news("")
	g.cut(0)
	g.pass_time(9.0)
	kit.ok("a line that is gone is noticed", g.host.seats.size() == 2 and g.w.s.heroes.keys() == ["p1", "p3"] and g.w.s.away.keys() == ["p2"])
	kit.ok("the others are told", g.w.news("p1").any(func(e): return e.kind == "say" and e.text.contains("line to Friend 1")))
	var news: Array = g.guests[1].news("")
	kit.ok("also on their own computers", news.any(func(e): return e.kind == "left" and e.who == "p2") and news.any(func(e): return e.kind == "say" and e.text.contains("line to Friend 1")))
	kit.ok("and don't see them among the friends any more", g.guests[1].view("").friends.map(func(x): return x.id) == ["p1"] and g.guests[1].players.map(func(p): return p.id) == ["p1", "p3"])
	kit.ok("no name is left of them", g.w.s.away.p2.name == "" and not str(g.host.save()).contains("Friend") and not str(g.host.save()).contains("Host"))
	g.w.wish("p1", {"do": "go", "at": [15, 0]})
	g.guests[1].wish("", {"do": "go", "at": [15, 2]})
	g.pass_time(12.0)
	kit.ok("nobody has to wait for them", g.w.s.flags.has("all_in"))
	var n: int = g.add("Friend 1", "scout", {}, 6, "0")
	g.pass_time(1.5)
	var back = g.guests[n]
	kit.ok("whoever comes back is their own person again", back.stage == "match" and back.me == "p2" and g.w.s.heroes.has("p2") and g.w.s.away.is_empty())
	kit.ok("with their things, beside the others", g.w.things.has(g.w.s.heroes.p2, "dressing") == 2 and g.w.s.heroes.p2.at.distance_to(Vector2(15, 1)) < 6.0)
	kit.ok("and sees at once", back.has_view() and Vector2(back.view("").me.at[0], back.view("").me.at[1]).distance_to(g.w.s.heroes.p2.at) < 0.2)
	kit.ok("the others see them, too", g.guests[1].news("").any(func(e): return e.kind == "came" and e.who == "p2") and g.guests[1].view("").friends.size() == 2)
	back.wish("", {"do": "go", "at": [16, 3]})
	g.pass_time(3.0)
	kit.ok("and can walk", g.w.s.heroes.p2.at.distance_to(Vector2(16, 3)) < 0.6)
	# the same computer again before the host has noticed that the old line is gone
	g.cut(n)
	var again: int = g.add("Friend 1", "scout", {}, 7, "0")
	g.pass_time(1.5)
	kit.ok("back before anybody noticed", g.guests[again].me == "p2" and g.host.seats.size() == 3 and g.guests[again].has_view())
	g.pass_time(9.0)
	kit.ok("and the old line takes nobody along", g.host.seats.size() == 3 and g.w.s.heroes.size() == 3)
	# whoever was taken out stays out
	g.host.remove(g.host.seats.find_custom(func(s): return s.id == "p2"))
	g.pass_time(0.5)
	kit.ok("taken out: told", g.guests[again].stage == "over" and g.guests[again].why.contains("took you out") and not g.w.s.heroes.has("p2"))
	n = g.add("Friend 1", "scout", {}, 8, "0")
	g.pass_time(0.5)
	kit.ok("and not let in again", g.guests[n].stage == "over" and g.host.seats.size() == 2)
	g.guests[1].leave()
	g.pass_time(0.5)
	kit.ok("the host is left alone", g.w.s.heroes.keys() == ["p1"] and g.host.running)
	g.host.leave()
	kit.ok("the host's end is the end", not g.host.running)


## Somebody whom the match has never seen joins while it runs, and gets a person of their own.
func _newcomer() -> void:
	var g = _group(kit.street(), ["driver", "medic"], 1, {"delay": 0.04, "loss": 0.02})
	g.pass_time(3.0)
	var third: int = g.add("Mila", "driver", {"delay": 0.04}, 5)
	g.pass_time(1.5)
	var q = g.guests[third]
	kit.ok("in the match as a new one, with a role that is free", q.stage == "match" and q.me == "p3" and q.has_view() and q.view("").me.role in ["scout", "signaller"])
	kit.ok("beside the others", g.w.s.heroes.p3.at.distance_to(g.w.s.heroes.p1.at) < 5.0)
	kit.ok("everybody has their name", g.guests[0].view("").friends.any(func(x): return x.name == "Mila") and g.guests[0].players.any(func(p): return p.name == "Mila") and q.view("").friends.size() == 2)
	kit.ok("the others hear it said", g.guests[0].news("").any(func(e): return e.kind == "say" and e.text == "Mila has joined you."))
	q.wish("", {"do": "go", "at": q.view("").me.at.map(func(x): return x + 1.0)})
	var from: Vector2 = g.w.s.heroes.p3.at
	g.pass_time(1.5)
	kit.ok("and goes where they want", g.w.s.heroes.p3.at.distance_to(from) > 0.5)
	kit.ok("not another role in a match", g.host._choose(g.host.seats[2], "driver") == null and g.w.s.heroes.p3.role == q.view("").me.role)
	g.add("Fourth", "scout", {}, 6)
	g.pass_time(1.0)
	var fifth: int = g.add("Fifth", "scout", {}, 7)
	g.pass_time(1.0)
	kit.ok("four at once", g.w.s.heroes.size() == 4 and g.guests[fifth].why.contains("full"))
	# one goes, another one comes: never the person of somebody else
	q.leave()
	g.pass_time(0.5)
	var last: int = g.add("Fifth", "scout", {}, 8, "fifth")
	g.pass_time(1.0)
	kit.ok("a new person for a new one", g.guests[last].me == "p5" and g.w.s.away.has("p3"))
	# strangers with ever new marks don't push out who is only away
	for k in 9:
		g.guests[last].leave()
		g.pass_time(0.3)
		last = g.add("Nobody", "scout", {}, 20 + k, "stranger %d" % k)
		g.pass_time(0.3)
	kit.ok("not too many strangers", g.guests[last].stage == "over" and g.guests[last].why.contains("strangers") and g.host.who.known.has("p3"))
	g.pass_time(1.0)
	last = g.add("Mila", "scout", {}, 40, str(third))
	g.pass_time(1.0)
	kit.ok("somebody known always gets in", g.guests[last].me == "p3")
	# the ninth gets the seat of the one who has been away longest, but nothing of theirs
	g.guests[last].leave()
	g.pass_time(0.3)
	g.w.things.give(g.w, g.w.s.away.p3, "dressing", 3)
	for k in 9:
		g.host._new = 4.0
		last = g.add("Nobody", "scout", {}, 50 + k, "ninth %d" % k)
		g.pass_time(0.4)
		if g.guests[last].me == "p3":
			break
		g.guests[last].leave()
		g.pass_time(0.3)
	kit.ok("a seat used again is a new person", g.guests[last].me == "p3" and g.w.s.heroes.p3.bag.all(func(b): return b.get("thing", "") != "dressing"))
	kit.ok("at most eight are known", g.host.who.known.size() == 8 and g.w.s.heroes.size() <= 4)
	kit.ok("nothing refused of what the friends sent", g.guests[0]._strange == 0)


## "Again" for those who are there: another match, in which everybody has another mark.
func _again() -> void:
	var f: Dictionary = kit.field()
	var g = _group(f, ["driver", "scout", "medic"])
	var was: String = g.host.match_id
	var marks: Array = g.host.seats.map(func(s): return s.mark)
	g.guests[0].leave()
	g.pass_time(0.5)
	g.w.course.end(g.w, "through")
	g.pass_time(0.5)
	kit.ok("the last page for the friend", not g.guests[1].over.is_empty())
	g.w = g.make(f, g.host.players(), 2)
	g.host.begin(g.w, f.id)
	g.pass_time(1.0)
	kit.ok("another match", g.host.match_id != was and g.w.s.heroes.keys() == ["p1", "p2"] and g.host.seats[1].role == "medic")
	kit.ok("the friend is in it, as somebody else", g.guests[1].me == "p2" and g.guests[1].stage == "match" and g.guests[1].over.is_empty() and g.guests[1].has_view())
	kit.ok("with other marks", g.host.seats.all(func(s): return s.mark not in marks) and g.host.who.known.p2.mark == g.host.seats[1].mark)
	g.cut(1)
	g.pass_time(9.0)
	var n: int = g.add("Friend 2", "driver", {}, 9, "1")
	g.pass_time(1.0)
	kit.ok("and is known by the new one", g.guests[n].me == "p2" and g.guests[n].view("").me.role == "medic")
	g.host.finish()
	g.w = null
	g.pass_time(0.5)
	kit.ok("back in the room", g.guests[n].stage == "room" and not g.host.all_ready())
	g.guests[n].seat("signaller", true)
	g.pass_time(0.5)
	kit.ok("where everybody may be somebody else", g.host.seats[1].role == "signaller" and g.host.all_ready() and g.host.who.known.p2.role == "signaller")


## A match of three is saved. The host goes on from it another day with whoever comes, before it begins and while it runs.
func _from_a_save() -> void:
	var f: Dictionary = kit.street()
	var g = _group(f, ["driver", "scout", "medic"])
	g.w.things.give(g.w, g.w.s.heroes.p2, "dressing", 2)
	g.pass_time(4.0)
	var keep = kit.lib.of("rules/keep").new()
	var text: String = keep.to_text(g.host.save({"p1": {}}))
	kit.ok("no name in the save", not text.contains("Friend") and not text.contains("Host"))
	kit.ok("nothing to save in the room", kit.lib.of("together/host").new().save() == {})
	var before: Dictionary = g.w.s.heroes.duplicate(true)
	g.let_go()
	var h = load(Group).new()
	_groups.append(h)
	h.setup(kit, kit.field(), ["driver"])
	kit.ok("not while a match runs", h.host.go_on(keep.from_text(text)) != "")
	h.host.finish()
	h.w = null
	h.scene = f
	h.grounds = []
	# one of them is there before the host opens the save, and has another role in this room
	var a: int = h.add("Late Lena", "signaller", {}, 3, "1")
	h.guests[a].made_up = []
	h.pass_time(0.5)
	kit.ok("only a new one in this room", h.host.seats[1].id == "p2" and h.host.seats[1].role == "signaller")
	for bad in [{}, {"match": "x", "seats": {}, "world": {}}, {"match": h.host.match_id, "seats": {"known": 5}, "world": {"scene": "../lib"}}]:
		kit.ok("a damaged save is refused", h.host.go_on(bad) != "" and h.host.seats[1].id == "p2")
	var why: String = h.host.go_on(keep.from_text(text))
	kit.ok("the room goes on from it (%s)" % why, why == "")
	kit.ok("waits for the friend's mark", not h.host.all_ready())
	h.pass_time(0.5)
	kit.ok("who then is who they were", h.host.seats[1].id == "p3" and h.host.seats[1].role == "medic" and h.host.seats[1].fixed and h.guests[a].seats[1].fixed)
	kit.ok("the host too", h.host.seats[0].id == "p1" and h.host.seats[0].role == "driver")
	h.guests[a].seat("scout", true)
	h.pass_time(0.5)
	kit.ok("and stays it", h.host.seats[1].role == "medic" and h.host.all_ready())
	var made := []
	why = h.host.begin_saved(func(place, players, seed_):
		made.append(h.make(place, players, seed_))
		return made[0])
	h.w = h.host.world
	kit.ok("begins (%s)" % why, why == "" and h.w == made[0] and h.host.running)
	kit.ok("those who are there, where they were", h.w.s.heroes.keys() == ["p1", "p3"] and h.w.s.heroes.p1.at.distance_to(before.p1.at) < 0.01 and h.w.s.heroes.p3.at.distance_to(before.p3.at) < 0.01)
	kit.ok("with the names of now", h.w.s.heroes.p3.name == "Late Lena" and h.w.s.heroes.p1.name == "Host")
	h.pass_time(1.0)
	kit.ok("the friend plays on", h.guests[a].me == "p3" and h.guests[a].has_view() and h.guests[a].time > 3.0)
	var b: int = h.add("Second", "driver", {}, 4, "0")
	var c: int = h.add("Third", "driver", {}, 5, "somebody else")
	h.pass_time(1.5)
	kit.ok("the other one comes later and has their things", h.guests[b].me == "p2" and h.w.things.has(h.w.s.heroes.p2, "dressing") == 2)
	kit.ok("and a new one is new", h.guests[c].me == "p4" and h.w.s.heroes.p4.role == "signaller")
	var more: Dictionary = h.host.save()
	kit.ok("can be saved again", more["match"] == h.host.match_id and more.seats.known.size() == 4 and not str(more).contains("Second"))
	# a new match after all, instead of the save
	h.host.finish()
	h.w = null
	h.host.go_on(more)
	var all: Array = h.host.players()
	kit.ok("the host may begin anew instead", all.map(func(p): return p.id) == ["p1", "p2", "p3", "p4"] and h.host.match_id != more["match"] and h.host.begin_saved(Callable()) != "")


## Marks and first words are hostile, too.
func _at_the_door() -> void:
	var g = _group(kit.field(), ["driver", "scout"])
	var hung := []
	g.host.drop = func(from): hung.append(from)
	var sent := []
	var on: Callable = g.host.send
	g.host.send = func(to, bytes, sure):
		if to is int and to < g.back.size():
			on.call(to, bytes, sure)
		else:
			sent.append([to, char(bytes[0])])
	var wire = kit.lib.of("together/wire").new()
	var say := func(from, kind: String, v): g.host.came(from, kind.to_ascii_buffer() + wire.pack(v))
	var hello := {"game": "dead_ground", "wire": kit.lib.of("together/same").WIRE, "print": g.host._print}
	var mark: String = "a".repeat(32)
	var enter := {"match": g.host.match_id, "mark": mark, "name": "X", "role": "medic"}
	say.call(901, "E", enter)
	kit.ok("no mark before the version", 901 in hung and g.host.seats.size() == 2)
	for bad in [mark.left(31), mark + "a", "-" + mark.left(31), "g".repeat(32), "", 5, null, [mark]]:
		hung.clear()
		say.call(902, "H", hello)
		var e := enter.duplicate()
		e.mark = bad
		say.call(902, "E", e)
		kit.ok("a mark that is none: %s" % str(bad).left(8), hung == [902] and g.host.seats.size() == 2)
	hung.clear()
	say.call(903, "H", hello)
	var mine := enter.duplicate()
	mine.mark = g.host.seats[0].mark
	say.call(903, "E", mine)
	kit.ok("nobody gets the host's person", hung == [903] and g.host.seats.size() == 2)
	hung.clear()
	say.call(904, "H", hello)
	sent.clear()
	var other := enter.duplicate()
	other["match"] = "b".repeat(32)
	for k in 20:
		say.call(904, "E", other)
	kit.ok("a mark for another match: asked again, but not for ever", sent.size() < 8 and 904 in hung and g.host.seats.size() == 2)
	hung.clear()
	for k in 30:
		g.host.joined(1000 + k)
	kit.ok("eight at the door at most", hung.size() == 22)
	for k in 110:
		g.host.tick(0.05)
	kit.ok("and not for long", hung.size() >= 30 and g.host._strangers.is_empty())
	# somebody inside says another mark: theirs changes, nobody else's
	var was: String = g.host.seats[1].mark
	g.guests[0]._to("E", {"match": g.host.match_id, "mark": g.host.seats[0].mark, "name": "x", "role": "x"}, true)
	g.pass_time(0.3)
	kit.ok("the host's mark can't be taken from inside", g.host.who.known.p1.mark == g.host.seats[0].mark and g.host.who.known.p2.mark == was)
	g.host.send = on


## Two on other computers buy at somebody who trades, and then trade with each other. Each sees the same as the host has.
func _trading() -> void:
	var g = load(Group).new()
	_groups.append(g)
	g.whole = true
	kit.ok("trading: everybody gets in", g.setup(kit, kit.lib.json("data/scenes/echo_home"), ["driver", "medic", "scout"], 4, {"delay": 0.04, "loss": 0.02}))
	for q in g.guests:
		q.made_up = []
	g.pass_time(1.0)
	var at: Vector2 = g.w.body.where("lapin")
	for i in 2:
		var h: Dictionary = g.w.s.heroes["p%d" % (i + 2)]
		g.w.body.bodies[h.id].at = g.w.body.nearest(at, at + Vector2(0.9 - 1.8 * i, 0.7))
		g.w.money(h, "rub", 300, "found")
		g.w.money(h, "usd", 20, "found")
	g.pass_time(1.0)
	var ask := func(n: int, how: String, target := "", many := 0, to := ""):
		g.guests[n].wish("", {"do": "trade", "how": how, "target": target, "n": many, "to": to})
		g.pass_time(0.6)
	var see := func(n: int): return g.guests[n].view("").me.get("trade")
	ask.call(0, "open", "lapin")
	kit.ok("trading: the window is there", see.call(0) != null and see.call(0).takes == ["rub"] and see.call(1) == null)
	ask.call(0, "want", "dressing", 2)
	ask.call(0, "deal")
	kit.ok("trading: bought", g.w.s.heroes.p2.purse.rub == 180 and g.guests[0].view("").me.money.rub == 180 and see.call(0).goods.any(func(x): return x.thing == "dressing" and x.left == 1))
	ask.call(0, "open", "p3")
	kit.ok("trading: the friend hears of it", g.guests[1].view("").offers.any(func(o): return o.id == "trade.p2"))
	g.guests[1].wish("", {"do": "choose", "id": "trade.p2", "n": 0})
	g.pass_time(0.6)
	ask.call(0, "give", "dressing", 1)
	ask.call(1, "money", "usd", 0, "15")
	kit.ok("trading: both see it", see.call(0).theirs == {"give": {}, "rub": 0, "usd": 15, "yes": false} and see.call(1).theirs.give == {"dressing": 1})
	ask.call(1, "yes")
	ask.call(0, "yes")
	for how in ["squad", "purse"]:
		g.guests[1].wish("", {"do": how, "how": "open"})
	g.pass_time(0.6)
	kit.ok("the list and what was paid open there, too", g.guests[1].view("").me.get("squad") != null and g.guests[1].view("").me.money.get("last") is Array)
	kit.ok("trading: exchanged", g.w.s.heroes.p2.purse.usd == 35 and g.w.s.heroes.p3.purse.usd == 5 and g.guests[1].view("").me.money.usd == 5)
	var refused: int = g.host.told.refused + g.guests.reduce(func(sum, q): return sum + q._strange, 0)
	kit.ok("trading: nothing refused (%d)" % refused, refused == 0)


## Every scene that there is, with all its guests: what the rules show and tell gets through, and so do the wishes for it.
func _scenes() -> void:
	var all: Array = Array(DirAccess.get_files_at("res://dead_ground/data/scenes")).filter(func(n): return n.ends_with(".json") and not n.ends_with(".words.json")).map(func(n): return n.get_basename())
	var shape = kit.lib.of("together/shape")
	for id in all:
		var g = load(Group).new()
		_groups.append(g)
		g.whole = true
		kit.ok("%s: everybody gets in" % id, g.setup(kit, kit.lib.json("data/scenes/" + id), ["driver", "medic", "scout"], 4, {"delay": 0.04, "loss": 0.02}))
		for q in g.guests:
			q.made_up = []				# they know it by its file
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var hows := {}
		var kinds := {}
		var close := []
		if g.parts.has("crew"):
			# at the counter, with money: the men come along and stand in the view
			g.parts.crew.jobs.earn(1000)
		var places: Array = _places(g)
		var before: Array = g.back.map(func(l): return l.sent)
		var began: float = g.w.time
		for k in 900:
			if k % 30 == 0 and k > 100:
				# by magic to the next place where there is something to do, or they would need an hour
				var who: String = ["p2", "p3"][k / 30 % 2]
				var to: Vector2 = places[(k / 30) % places.size()]
				if g.w.s.heroes.has(who) and g.w.s.heroes[who].get("car", "") == "":
					g.w.body.bodies[who].at = g.w.body.nearest(to, to + Vector2(0.7, 0.7))
			for n in 2:
				var q = g.guests[n]
				var v: Dictionary = q.view("")
				if v.is_empty():
					continue
				var h: Dictionary = g.w.s.heroes.get(q.me, {})
				if v.at_hand != null and rng.randf() < 0.1:
					var verb: Dictionary = v.at_hand.verbs[rng.randi() % v.at_hand.verbs.size()]
					hows[verb.how] = true
					q.wish("", {"do": "use", "target": v.at_hand.target, "how": verb.how})
				elif rng.randf() < 0.04 and not h.is_empty():
					q.wish("", {"do": "go", "at": g.w.plain(h.at + Vector2(rng.randf_range(-15, 15), rng.randf_range(-15, 15))), "run": rng.randf() < 0.3})
				elif rng.randf() < 0.1 and not h.is_empty():
					q.wish("", {"do": "look", "at": g.w.plain(h.at + Vector2(rng.randf_range(-15, 15), rng.randf_range(-15, 15)))})
				elif v.choice != null and v.choice.mine:
					q.wish("", {"do": "choose", "id": v.choice.id, "n": 0})
				for e in q.news(""):
					kinds[e.kind] = true
			for h in g.w.s.heroes.values():
				h.health = 100.0
			if g.parts.has("crew") and k == 60:
				_hire(g)
			g.step()
			if k == 400:
				g.guests[1].leave()
			if k == 500:
				close.append(g.add("Friend 2", "scout", {"delay": 0.04}, 3, "1"))
				g.guests[close[0]].made_up = []
		var refused: int = g.host.told.refused + g.guests.reduce(func(sum, q): return sum + q._strange, 0)
		kit.ok("%s: nothing refused (%d)" % [id, refused], refused == 0)
		kit.ok("%s: one went and came back" % id, g.guests[close[0]].me == "p3" and g.guests[close[0]].has_view() and g.w.s.heroes.size() == 3)
		var rate: float = (g.back[0].sent - before[0]) / (g.w.time - began) / 1000.0
		kit.ok("%s: under 5 KB/s (%.1f)" % [id, rate], rate < 5.0)
		for how in hows:
			kit.ok("%s: the verb '%s' gets through" % [id, how], g.host.clean_wish(shape, {"do": "use", "target": "x", "how": how}).get("how") == how)
		print("      %s: %.1f KB/s, largest %d, verbs %s, news %s" % [id, rate, g.back[0].most, hows.keys(), kinds.keys()])
		g.let_go()


## Where there may be something to do: whoever has a job, posts, what is in front of the wire, cars, cupboards.
func _places(g) -> Array:
	var out := []
	var s: Dictionary = g.scene
	for name in s.get("crew", {}).get("points", {}):
		out.append(g.w.from_plain(s.crew.points[name]))
	for side in s.get("defence", {}).get("sides", {}).values():
		out.append(g.w.from_plain(side.at))
		out.append(g.w.from_plain(side.box))
	for x in [s.get("defence", {}).get("boxes")] + s.get("cars", []) + s.get("spots", []).slice(0, 8):
		if x is Dictionary and x.has("at"):
			out.append(g.w.from_plain(x.at))
	if g.parts.has("crew"):
		for man in g.parts.crew.world.men.values():
			out.append(man.at)
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	for i in out.size():
		var o: int = dice.randi_range(i, out.size() - 1)
		var x = out[i]
		out[i] = out[o]
		out[o] = x
	return out if not out.is_empty() else [Vector2(s.start[0][0], s.start[0][1])]


## The host hires a man for the friend, who then gives him an order, all by wishes.
func _hire(g) -> void:
	var crew = g.parts.crew
	if crew.hiring.men.is_empty() or not crew.world.has_place("counter"):
		return
	var q = g.guests[0]
	var at: Vector2 = crew.world.place("counter")
	for id in ["p1", "p2"]:
		g.w.body.bodies[id].at = g.w.body.nearest(at, at + Vector2(0.8, 0.8))
	g.pass_time(0.3)
	if crew.hiring.waiting().is_empty():
		print("      nobody waits at the counter")
		return
	for id in ["p1", "p2"]:
		(g.w if id == "p1" else q).wish(id, {"do": "use", "target": "crew", "how": "counter"})
	g.pass_time(0.5)
	kit.ok("the friend sees the counter", q.view("").me.get("counter") != null)
	var man: String = crew.hiring.waiting()[0]
	g.w.wish("p1", {"do": "counter", "how": "pick", "target": man})
	g.w.wish("p1", {"do": "counter", "how": "give", "target": man, "to": "p2"})
	g.pass_time(0.3)
	kit.ok("and what the host chose", q.view("").me.counter.draft == {man: "p2"})
	q.wish("", {"do": "counter", "how": "buy"})
	g.pass_time(0.3)
	kit.ok("but can't buy", crew.hiring.m.hired.is_empty())
	g.w.wish("p1", {"do": "counter", "how": "buy"})
	g.pass_time(0.5)
	kit.ok("the man is theirs", q.view("").me.get("men", []).map(func(m): return m.id) == [man])
	q.wish("", {"do": "hold", "who": man})
	g.pass_time(0.5)
	kit.ok("and hears them", crew.hired.m[man].order == "hold" and q.view("").me.men[0].does == "hold")
	q.wish("", {"do": "look", "who": man + ",nobody", "at": g.w.plain(at), "keep": true})
	g.pass_time(0.5)
	kit.ok("also with a place", q.view("").me.men[0].does == "watch")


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
			b.append_array(wire.pack({"role": _anything(rng, 2), "ready": _anything(rng, 3), "mark": [_anything(rng, 2), "a".repeat(32)][k % 2], "match": [_anything(rng, 2), "a".repeat(32)][k % 3 % 2], "text": _anything(rng, 2), "name": 5, "scene": "../lib", "players": [], "you": "p2", "round": 1, "seats": _anything(rng, 1), "seat": 9}))
	return b


func _nonsense_to_host() -> void:
	var g = _group(kit.street(), ["driver", "medic"], 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var wire = g.host._wire_scene
	var was := JSON.stringify(g.w.view("p1").me.bag)
	var hung := [false]
	var outs := 0
	g.host.drop = func(_from): hung[0] = true
	for k in 1200:
		g.host.came(0 if k % 3 else 77, _garbage(rng, wire, k, "SAWLHQPExz"))
		if g.host.seats.size() < 2:
			# has been thrown out: comes in again
			outs += 1
			g.host._out = {}
			var mark: String = g.host.who.known.p2.mark
			g.host._enter(0, {"mark": mark, "name": "Friend", "role": "medic"})
			g.host.seats[1].loaded = true
		if k % 10 == 0:
			g.step()
	kit.ok("the host goes on", g.host.running and g.host.seats.size() == 2 and g.w.s.heroes.size() == 2)
	kit.ok("whoever sends nonsense is thrown out (%d times)" % outs, hung[0] and outs > 0)
	kit.ok("nothing of the host's own person has changed", JSON.stringify(g.w.view("p1").me.bag) == was)
	var h: Dictionary = g.w.s.heroes.p2
	kit.ok("all numbers are sound", is_finite(h.at.x) and is_finite(h.at.y) and (h.look == null or h.look.is_finite()))
	var shape = g.host._shape
	kit.ok("a verb with words, a list of men", g.host.clean_wish(shape, {"do": "use", "target": "defence", "how": "leave south"}).how == "leave south" and g.host.clean_wish(shape, {"do": "men", "who": "a,b", "how": "watch", "at": [1.0, 2.0]}).size() == 4)
	for bad in [{"do": "use", "how": "a\nb"}, {"do": "men", "who": "../x"}, {"do": "men", "who": "a,".repeat(200)}, {"do": "counter", "how": "give", "to": ["p1"]}, {"do": "men", "at": [NAN, 1.0]}, {"do": "use", "target": "a b"}]:
		kit.ok("no wish: %s" % str(bad).left(40), g.host.clean_wish(shape, bad).is_empty())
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
		var kind := "verhbm"[rng.randi() % 6]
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
