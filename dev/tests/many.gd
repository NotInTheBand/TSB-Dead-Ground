extends SceneTree
## Light bodies (body_yard/many.gd): do they walk, stand and lie as the full ones do, and does everybody keep their place?

var kit
var many
var Figure


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	Figure = kit.lib.of("body_yard/figure")
	many = kit.lib.of("body_yard/many").new()
	many.setup(kit.lib)
	kit.ok("nobody before all is read", not many.can("infected", {}, "come"))
	while many.warm():
		pass
	if not many.is_ready():		# without a window there is no other drawing than the full one
		print("no light bodies with this way of drawing")
		many.free()
		kit.done(self)
		return
	_who()
	_same()
	_change()
	_places()
	many.free()
	kit.done(self)


func _step(id: String, look: Dictionary, act: String, at: Vector2, kind := "infected") -> void:
	many.show_one(id, kind, look, at, 0.0, 0.0, act)
	many.done()
	many.share(1.0)


func _who() -> void:
	var all: Dictionary = kit.lib.json("art/people/people").people
	var lacks := []
	for n in all:
		if all[n].get("infected", false) and not many._made.bodies.has(n) and n != "semyon_bound":
			lacks.append(n)
	kit.ok("every infected has a light body: %s" % [lacks], lacks.is_empty())
	kit.ok("who holds somebody needs the full one", many.can("infected", {}, "come") and not many.can("infected", {}, "grab"))
	kit.ok("and who has something in their hands", many.can("person", {"clothes": "coat_red"}, "walk") and not many.can("person", {"clothes": "coat_red", "holds": "crate"}, "walk"))
	kit.ok("one without a light body isn't shown", not many.knows("nobody_knows", {"clothes": "soldier"}, "x") or many.has("x") == false)


## Both walk the same way for three seconds, then another way, then lie there.
func _same() -> void:
	var looks := [{"clothes": "soldier"}, {"clothes": "work_yellow"}, {"clothes": "coat_white"}, {"clothes": "soldier_east"}, {"age": "old"}, {"age": "wind"}]
	for n in 24:
		var id := "m%d" % n
		var look: Dictionary = looks[n % looks.size()]
		var f = Figure.new()
		f.setup(kit.lib, id, "infected", look)
		root.add_child(f)
		var at := Vector2(n, 0)
		for k in 120:
			var act: String = "come" if k < 60 else "wander" if k < 90 else "stand"
			at.y += 0.05 * {"come": 1.1, "wander": 0.5, "stand": 0.0}[act]
			f.act(act)
			f.stand_at(at, 0.0)
			f.frame(0.05)
			_step(id, look, act, at)
			if k in [55, 85, 118]:
				var o = many._ones[id]
				var c: Array = many._made.clips[o.clip]
				var one: float = fposmod(o.phase / c[1], 1.0)
				var other: float = f._player.current_animation_position / f._player.current_animation_length
				kit.ok("%s, %s: the same movement (%s, %s)" % [id, act, o.clip, f._clip], o.clip == f._clip)
				kit.ok("%s, %s: as far along (%.2f, %.2f)" % [id, act, one, other], absf(angle_difference(one * TAU, other * TAU)) < 0.05 * TAU)
				kit.ok("%s, %s: as fast" % [id, act], absf(o.speed - f._speed) < 0.05)
		many.drop(id)
		f.free()
	many.done()


## From the full body to the light one and back: the same foot stays in front.
func _change() -> void:
	var f = Figure.new()
	f.setup(kit.lib, "c1", "infected", {})
	root.add_child(f)
	var at := Vector2.ZERO
	for k in 47:
		at.y += 0.05
		f.act("come")
		f.stand_at(at, 0.0)
		f.frame(0.05)
	var before: float = f._player.current_animation_position
	many.show_one("c1", "infected", {}, at, 0.0, 0.0, "come")
	many.take("c1", f)
	var o = many._ones["c1"]
	var there: float = o.phase / (many.RATE * many._stretch(o.clip))
	kit.ok("taken over in mid stride (%.3f, %.3f)" % [before, there], o.clip == f._clip and absf(there - before) < 0.02)
	kit.ok("at once, without fading in", o.ghost == 1.0 and o.blend == 1.0 and o.speed == f._speed)
	for k in 9:
		at.y += 0.05
		f.stand_at(at, 0.0)
		f.frame(0.05)
		_step("c1", {}, "come", at)
	var g = Figure.new()
	g.setup(kit.lib, "c1", "infected", {})
	root.add_child(g)
	many.give("c1", g)
	kit.ok("and given back (%.3f, %.3f)" % [f._player.current_animation_position, g._player.current_animation_position], g._clip == f._clip and absf(f._player.current_animation_position - g._player.current_animation_position) < 0.06)
	kit.ok("the light one is gone then", not many.has("c1"))
	f.free()
	g.free()


## Two hundred come and go in any order: everybody has the numbers of their own place.
func _places() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var at := {}
	for k in 60:
		for i in 12:
			var id := "p%d" % dice.randi_range(0, 199)
			if at.has(id) and dice.randf() < 0.45:
				many.drop(id)
				at.erase(id)
			elif not at.has(id):
				at[id] = Vector2(dice.randf_range(-90, 90), dice.randf_range(-90, 90))
		for id in at:
			at[id] += Vector2(0.04, 0.0)
			many.show_one(id, "infected", {"clothes": ["soldier", "coat_red", "work_blue"][id.hash() % 3]}, at[id], 0.0, 0.0, "come")
		many.done()
		many.share(1.0)
	var wrong := 0
	var count := 0
	for kind in many._kinds.values():
		count += kind.ones.size()
		for i in kind.ones.size():
			var o = kind.ones[i]
			var b := Vector2(kind.buffer[i * many.WIDE + 4], kind.buffer[i * many.WIDE + 5])
			if o.slot != i or not at.has(o.id) or b.distance_to(at[o.id]) > 0.001:
				wrong += 1
		for n in kind.all:
			if n.visible and n.multimesh.instance_count != kind.ones.size():
				wrong += 1
	kit.ok("%d of them, each at their own place" % count, wrong == 0 and count == at.size() and count == many._ones.size())
	many.fade_out(at.keys()[0])
	for k in 12:
		many.done()
	kit.ok("who goes fades and is gone", not many.has(at.keys()[0]))
	many.forget()
	kit.ok("nobody left", many._ones.is_empty())
