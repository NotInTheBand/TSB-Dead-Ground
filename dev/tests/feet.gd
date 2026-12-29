extends SceneTree
## Feet stay where they stand while somebody turns, and nobody's legs move by themselves. The ones that walk straight on
## beside them say when a foot stands. godot --headless --script dev/tests/feet.gd

const DT := 1.0 / 60
var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _go() -> void:
	for who in [["infected", {}, "come"], ["hero", {"role": "driver"}, "walk"]]:
		var a = _make(who)
		var b = _make(who)
		var at := Vector2.ZERO
		var to := 0.0
		var was := [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
		var slides := 0.0
		var stands := 0.0
		var quickest := 0.0
		for i in 300:
			to += 1.15 / 0.8 * DT
			at += Vector2.from_angle(to) * 1.15 * DT
			a.act(who[2])
			b.act(who[2])
			a.stand_at(at, to)
			b.stand_at(Vector2(1.15 * DT * i, 20), 0.0)
			a.frame(DT)
			b.frame(DT)
			for k in 2:
				var here := _foot(a, k)
				var there := _foot(b, k)
				if i > 60:
					var by: float = Vector2(here.x - was[k].x, here.z - was[k].z).length()
					quickest = maxf(quickest, by / DT)
					if there.distance_to(was[k + 2]) / DT < 0.2 and there.y < b._bones.get_bone_global_rest(b._bones.find_bone("LeftFoot")).origin.y + 0.03:
						slides += by
						stands += DT
				was[k] = here
				was[k + 2] = there
		kit.ok("%s: feet stand in a tight turn (%.3f m/s)" % [who[0], slides / stands], stands > 1.0 and slides / stands < 0.04)
		kit.ok("%s: and no foot jumps (%.1f m/s)" % [who[0], quickest], quickest < 6.0)
		a.free()
		b.free()
	kit.done(self)


func _make(who: Array):
	var f = kit.lib.of("body_yard/figure").new()
	root.add_child(f)
	f.setup(kit.lib, "a7", who[0], who[1])
	f.stand_at(Vector2.ZERO, 0.0)
	f.jump()
	return f


func _foot(f, k: int) -> Vector3:
	var bones: Skeleton3D = f._bones
	return bones.global_transform * bones.get_bone_global_pose(bones.find_bone(["LeftFoot", "RightFoot"][k])).origin
