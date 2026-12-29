extends SceneTree
## The map that a player has seen: into the save and back, also a friend's, who only has it on their own computer.

const Group := "res://dev/tests/group.gd"
var kit
var part
var f: Dictionary


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	part = kit.lib.of("together/window_part")
	_run.call_deferred()


func _screen(scene: Dictionary):
	var s = kit.lib.of("screen/screen").new()
	root.add_child(s)
	s.setup(kit.lib)
	s.set_scene(scene)
	return s


## Plays on, and the friend's window shows each view, as stage.gd and yard.gd do it.
func _watch(g, n: int, s, seconds: float) -> void:
	for i in int(seconds * 5.0):
		g.pass_time(0.2)
		if g.guests[n].stage == "match" and g.guests[n].has_view():
			s.show_view(g.guests[n].view(g.guests[n].me))
			g.guests[n].window(s)


func _much(s) -> int:
	return s.map._points.count(255)


func _run() -> void:
	f = kit.street()
	var g = load(Group).new()
	kit.ok("everybody gets in", g.setup(kit, f, ["driver", "scout"]))
	var s = _screen(f)
	_watch(g, 0, s, 3.0)
	var first := _much(s)
	kit.ok("the friend sees something", first > 50)
	kit.ok("the host keeps nothing yet", g.host.windows.is_empty())
	g.guests[0].wish("p2", {"do": "go", "at": [g.w.s.heroes.p2.at.x + 6.0, g.w.s.heroes.p2.at.y], "run": false})
	_watch(g, 0, s, 20.0)
	kit.ok("then it has what their window handed in", g.host.windows.get("p2", {}).get("map", PackedByteArray()).size() > 20)
	var told: int = g.guests[0].told.packets
	var own = _screen(f)
	own.show_view(g.w.view("p1"))
	own.large_map.marks.assign([Vector2(3, 4)])
	var keep = kit.lib.of("rules/keep").new()
	var all: Dictionary = g.host.save({"p1": {"window": own.kept()}})
	var text: String = keep.to_text(all)
	var old: Dictionary = keep.from_text(text)
	for seat in old.world.shades:
		old.world.shades[seat].erase("window")

	# gone and back, on another computer in the middle of the match: the last seconds go along when somebody leaves properly
	_watch(g, 0, s, 3.0)
	var much := _much(s)
	g.guests[0].leave()
	g.pass_time(0.5)
	var n: int = g.add("Back", "scout", {}, 9, "0")
	var again = _screen(f)
	kit.ok("a new window is dark", _much(again) == 0)
	_watch(g, n, again, 1.5)
	kit.ok("whoever comes back has their map again (%d of %d)" % [_much(again), much], g.guests[n].me == "p2" and _much(again) >= much)
	g.let_go()

	# another day
	for without in [false, true]:
		var h = load(Group).new()
		h.setup(kit, kit.field(), ["driver"])
		h.host.finish()
		h.w = null
		h.scene = f
		h.grounds = []
		var saved: Dictionary = old if without else keep.from_text(text)
		var why: String = h.host.go_on(saved)
		if why == "":
			why = h.host.begin_saved(func(place, players, seed_): return h.make(place, players, seed_))
		h.w = h.host.world
		kit.ok("the match goes on%s (%s)" % [" from a save without maps" if without else "", why], why == "" and h.host.windows.size() == (0 if without else 2 if h.host.windows.has("p1") else 1))
		var mine = _screen(f)
		mine.take_kept(kit.lib.of("rules/keeping").shade(saved.world, "p1").get("window"))
		kit.ok("the host's own map%s" % (" begins dark" if without else " and mark are back"), _much(mine) == (0 if without else _much(own)) and mine.large_map.sheet == null)
		n = h.add("Later", "scout", {}, 4, "0")
		var later = _screen(f)
		_watch(h, n, later, 1.5)
		kit.ok("the friend's %s" % ("begins with what they see now" if without else "too"), h.guests[n].me == "p2" and (_much(later) < first * 2 if without else _much(later) >= _much(s) * 0.9))
		if not without:
			var more: Dictionary = h.host.save()
			kit.ok("and can be saved again", more.world.shades.p2.window.map.size() > 20)
			h.host.finish()
			kit.ok("a new match has none of it", h.host.windows.is_empty())
		h.let_go()

	_hostile()
	kit.done(self)


func _hostile() -> void:
	var good := {"scene": "x", "map": PackedByteArray([1, 2, 3]), "sheet": PackedByteArray(), "pins": PackedVector2Array([Vector2(1, 2)])}
	kit.ok("as it was", part.from_bytes(part.to_bytes(good)) == good)
	var refused := true
	for bad in [null, 5, {}, {"scene": 3}, {"scene": ""}, {"scene": "x".repeat(65)}, {"scene": "x", "map": _bytes(50000)}]:
		refused = refused and part.clean(bad).is_empty()
	kit.ok("nonsense isn't kept", refused)
	var odd: Dictionary = part.clean({"scene": "x", "map": "text", "pins": PackedVector2Array([Vector2.INF, Vector2(NAN, 1), Vector2(1e9, 0), Vector2(7, 7)]), "more": [1]})
	kit.ok("what is of another kind is left out", odd == {"scene": "x", "map": PackedByteArray(), "sheet": PackedByteArray(), "pins": PackedVector2Array([Vector2(7, 7)])})
	kit.ok("only so many marks", part.clean({"scene": "x", "pins": _many(500)}).pins.size() == 12)
	var long := _bytes(9000)
	var pieces: Array = part.pieces(long)
	var so_far := []
	var got := PackedByteArray()
	for p in pieces:
		got = part.put_together(so_far, p)
	kit.ok("it travels in %d pieces" % pieces.size(), pieces.size() == 5 and got == long and so_far.is_empty() and pieces.all(func(p): return p.size() < 2040))
	so_far = []
	part.put_together(so_far, pieces[0])
	kit.ok("one is missing", part.put_together(so_far, pieces[2]).is_empty() and so_far.is_empty())
	for bytes in [PackedByteArray([0, 0, 1]), PackedByteArray([0, 200, 1]), PackedByteArray([3, 5, 1]), PackedByteArray([1])]:
		kit.ok("a wrong piece", part.put_together(so_far, bytes).is_empty() and so_far.is_empty())

	var g = load(Group).new()
	g.setup(kit, f, ["driver", "scout"])
	var bad_before: int = g.host.seats[1].bad
	for p in part.pieces(_bytes(3000)):
		g.guests[0]._raw("K".to_ascii_buffer() + PackedByteArray([g.host._round]) + p, true)
	g.pass_time(0.3)
	kit.ok("the host takes no nonsense", g.host.windows.is_empty() and g.host.seats[1].bad == bad_before + 1)
	for i in 10:
		for p in part.pieces(part.to_bytes({"scene": str(i), "map": _bytes(2500)})):
			g.guests[0]._raw("K".to_ascii_buffer() + PackedByteArray([g.host._round]) + p, true)
	g.pass_time(0.3)
	kit.ok("and not more than one now and then: %s" % g.host.windows.p2.scene, g.host.windows.p2.scene in ["0", "1"])
	var s = _screen(f)
	for bytes in [PackedByteArray(), PackedByteArray([1, 2, 3]), _bytes(40), _bytes(4000)]:
		s.take_kept({"scene": f.id, "map": bytes, "sheet": bytes})
	s.take_kept({"scene": "elsewhere", "map": _screen(f).map.seen(), "pins": PackedVector2Array([Vector2.ONE])})
	s.take_kept(null)
	s.take_kept([])
	kit.ok("a window takes none either", _much(s) == 0 and s.large_map.marks.is_empty())
	g.let_go()


func _bytes(n: int) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = n
	var out := PackedByteArray()
	for i in n:
		out.append(rng.randi() % 256)
	return out


func _many(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(Vector2(i, i))
	return out
