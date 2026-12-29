extends SceneTree
## Whoever the player leads shines through walls, and nobody else: it would give an infected or a stranger away.
## godot --headless --script dev/tests/through_walls.gd

var kit
var bad := 0
var all := 0


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _is(what: String, yes: bool) -> void:
	all += 1
	if not yes:
		bad += 1
		print("NOT OK  ", what)


func _count(m: Material) -> int:			# how many paints of ours lie over the body
	var n := 0
	var steps := 0
	var ours: Shader = kit.lib.of("body_yard/shaders").of("behind")
	while m != null and steps < 50:
		n += 1 if m.shader == ours else 0
		m = m.next_pass
		steps += 1
	return n if steps < 50 else -1


func _go() -> void:
	var fig = kit.lib.of("body_yard/figure").new()
	fig.setup(kit.lib, "anatoly", "man", {})
	root.add_child(fig)
	fig.frame(0.1)
	fig.behind(Color.TRANSPARENT)
	_is("nothing lies over somebody whom the player doesn't lead", fig._skin.material_overlay == null)
	fig.behind(Color(0.5, 0.7, 1.0, 0.3))
	_is("somebody led has it", _count(fig._skin.material_overlay) == 3)
	fig.edge(Color.RED)
	for i in 5:
		fig.frame(0.1)
	_is("also while the pointer is at them", fig._skin.material_overlay == fig._glow and _count(fig._glow) == 3)
	fig.flash()
	fig.frame(0.05)
	fig.behind(Color.TRANSPARENT)
	fig.behind(Color(0.5, 0.7, 1.0, 0.3))
	for i in 5:
		fig.frame(0.1)
	_is("and after a blow", _count(fig._skin.material_overlay) == 3)
	fig.edge(Color.TRANSPARENT)
	for i in 5:
		fig.frame(0.1)
	_is("and once the pointer has gone", fig._skin.material_overlay == fig._behind)
	fig.behind(Color.TRANSPARENT)
	_is("whoever isn't led any more has lost it", fig._skin.material_overlay == null and _count(fig._glow) == 0)

	var rings = kit.lib.of("body_yard/rings").new()
	rings.lib = kit.lib
	root.add_child(rings)
	var figures := {}
	for id in ["me", "mine", "fallen", "stranger", "foe"]:
		figures[id] = {"live": true, "kind": "infected" if id == "foe" else "person", "state": "dead" if id == "fallen" else "", "doubt": false, "fb": 0.0, "fig": fig}
	rings.show_own(["me", "mine", "fallen", "gone"], ["me"])
	var led: Dictionary = rings.frame(0.1, figures, "me", 0.0)
	_is("only those the player leads, alive and in the picture", led.keys() == ["me", "mine"])
	var asked := [0]
	rings.sees = func(_a: Vector2, b: Vector2) -> bool:
		asked[0] += 1
		return b.y < 3.0			# a wall, 3 m to the south
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var there := {}
	for south in [20.0, -20.0]:
		camera.position = Vector3(0, 25, south)
		asked[0] = 0
		for i in 60:
			there[south] = rings.frame(1.0 / 60.0, figures, "me", 0.0).keys()
		_is("asked a few times a second, not in every picture: %d" % asked[0], asked[0] >= 6 and asked[0] <= 24)
	_is("only with the wall between them and the camera", there[20.0] == ["me", "mine"] and there[-20.0] == [])
	_is("the chosen one is clearer", led.me.a > led.mine.a and led.mine.a > 0.0)
	print("all %d ok" % all if bad == 0 else "%d of %d NOT ok" % [bad, all])
	quit(1 if bad > 0 else 0)
