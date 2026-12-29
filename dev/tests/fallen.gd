extends SceneTree
## Whoever lies when they come into sight has fallen before: they are down at once and don't fall again.
##   godot --headless --path . --script dev/tests/fallen.gd

var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _go() -> void:
	var lib = kit.lib
	for look in [["walker", {}, "fall"], ["person", {"clothes": "work_yellow"}, "fall"], ["hero", {"role": "driver"}, "down"]]:
		var fig = lib.of("body_yard/figure").new()
		fig.setup(lib, "a_1", look[0], look[1])
		root.add_child(fig)
		for i in 10:
			fig.frame(0.05)
		fig.act(look[2])
		for i in 80:
			fig.frame(0.05)
		var lies: Transform3D = _head(fig)
		var again = lib.of("body_yard/figure").new()
		again.setup(lib, "a_1", look[0], look[1])
		root.add_child(again)
		again.act(look[2])
		again.settle()
		again.frame(0.016)
		var first: Transform3D = _head(again)
		for i in 40:
			again.frame(0.05)
		kit.ok("%s lies there at once (%.2f m from where the fall ends, %.2f m later on)" % [look[0], first.origin.distance_to(lies.origin), first.origin.distance_to(_head(again).origin)],
			first.origin.distance_to(lies.origin) < 0.12 and first.origin.distance_to(_head(again).origin) < 0.12)
	_in_defilade()
	# the memory keeps a dead one on whom one no longer has light
	var m = lib.of("rules/memory").new()
	var v := {"time": 1.0, "me": {"at": [0, 0], "facing": 0.0, "sight": {"wide": 2.0, "far": 20.0, "near": 2.0}}, "seen": {"z": {"at": [12, 0], "state": "dead", "from": 20.0}}}
	m.keep(v)
	v = v.duplicate(true)
	v.seen = {}
	m.keep(v)
	kit.ok("a dead one in the dark stays", m.stale().has("z"))
	v.me.at = [11, 0]
	m.keep(v)
	kit.ok("and goes when one stands there and nobody is", not m.stale().has("z"))
	kit.done(self)


func _head(fig) -> Transform3D:
	if fig._model == null:
		return fig._joints.head.global_transform
	return fig._bones.global_transform * fig._bones.get_bone_global_pose(fig._bones.find_bone("Head"))


class Land extends RefCounted:
	var offset := Vector2.ZERO
	var men := {"z": Man.new(), "a": Man.new()}
	func ground(at: Vector2) -> Vector3:
		return Vector3(at.x, 0, at.y)


class Man extends RefCounted:
	var wheels := []
	func body_of():
		return null


## The same through body_defilade/crowd.gd: looks away and back, after going on from a save, and with the simple bodies.
func _in_defilade() -> void:
	for look in [["z", "infected", {}], ["a", "person", {"clothes": "work_yellow"}]]:
		var crowd = _crowd()
		var v := {"seen": {}, "me": {"id": "p1", "car": {}, "at": [0, 0]}}
		var one := {"kind": look[1], "at": [3, 0], "facing": 0.0, "act": "stand", "state": "awake", "look": look[2], "type": "walker"}
		if look[1] == "person":
			one.erase("type")
		v.seen[look[0]] = one
		_ticks(crowd, v, {}, 10)
		one.act = "fall"
		one.state = "dead"
		_ticks(crowd, v, {}, 60)
		var lies: Vector3 = _head(crowd._figures[look[0]].fig).origin
		var away := v.duplicate(true)
		away.seen = {}
		_ticks(crowd, away, {look[0]: one}, 40)                 # remembered
		kit.ok("%s in Defilade: looked away and back" % look[0], _most(crowd, v, look[0], lies) < 0.12)
		one.act = "lie"
		_ticks(crowd, away, {look[0]: one}, 40)
		kit.ok("%s: seen again long after" % look[0], _most(crowd, v, look[0], lies) < 0.12)
		_ticks(crowd, away, {}, 40)                             # forgotten
		kit.ok("%s: forgotten, and seen again" % look[0], _most(crowd, v, look[0], lies) < 0.12)
		crowd.simple = true
		var off := _most(crowd, v, look[0], lies)
		crowd.simple = false
		kit.ok("%s: from far away and near again" % look[0], maxf(off, _most(crowd, v, look[0], lies)) < 0.12)
		for how in ["lie", "fall"]:
			one.act = how
			kit.ok("%s: after going on from a save (%s)" % [look[0], how], _most(_crowd(), v, look[0], lies) < 0.12)


func _crowd():
	var c = kit.lib.of("body_defilade/crowd").new()
	c.setup(root, kit.lib, Land.new())
	return c


func _ticks(crowd, v: Dictionary, stale: Dictionary, n: int) -> void:
	for i in n:
		crowd.show_view(v, stale)
		for k in 3:
			crowd.frame(1.0 / 60.0)


## How far the head is at most from where it lies, in the two seconds after they come into sight.
func _most(crowd, v: Dictionary, id: String, lies: Vector3) -> float:
	var most := 0.0
	for i in 40:
		crowd.show_view(v, {})
		for k in 3:
			crowd.frame(1.0 / 60.0)
			most = maxf(most, _head(crowd._figures[id].fig).origin.distance_to(lies))
	return most
