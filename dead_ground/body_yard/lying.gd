extends RefCounted
## What a thing looks like that lies on the ground, for the Yard and inside of Defilade.

const THING_LOOK := {
	"dressing": [Vector3(0.2, 0.12, 0.16), Color("#d5d2c6")], "stim": [Vector3(0.06, 0.05, 0.24), Color("#c9b45c")],
	"tin": [Vector3(0.15, 0.16, 0.15), Color("#b78a3f")], "bottle": [Vector3(0.09, 0.28, 0.09), Color("#4d6f58")],
	"torch": [Vector3(0.07, 0.07, 0.26), Color("#3c4448")], "overshoes": [Vector3(0.3, 0.14, 0.32), Color("#6c6658")],
	"satchel": [Vector3(0.42, 0.16, 0.34), Color("#7a5a3a")], "rucksack": [Vector3(0.5, 0.22, 0.56), Color("#6d6a4d")], "mountain_pack": [Vector3(0.52, 0.26, 0.8), Color("#8a4a34")],
	"car_box": [Vector3(0.62, 0.4, 0.44), Color("#8b6b43")],
	"parts": [Vector3(0.28, 0.1, 0.2), Color("#71787a")], "pistol_rounds": [Vector3(0.18, 0.1, 0.12), Color("#a98d4b")], "rifle_rounds": [Vector3(0.24, 0.12, 0.14), Color("#8f7a45")], "belt": [Vector3(0.28, 0.18, 0.18), Color("#4f5a41")],
	"rifle": [Vector3(0.95, 0.07, 0.12), Color("#5b4430")], "rifle_sniper": [Vector3(1.0, 0.1, 0.12), Color("#4d3b2b")], "hunting_rifle": [Vector3(0.95, 0.07, 0.12), Color("#6a4d32")], "carbine": [Vector3(0.75, 0.07, 0.12), Color("#5b4a38")], "machine_gun": [Vector3(1.0, 0.13, 0.18), Color("#3c4040")],
}

const LONG := ["rifle", "rifle_sniper", "hunting_rifle", "carbine", "machine_gun"]		# they lie on their side
static var _made := {}			# thing -> its shape, because a rifle takes 6 ms to put together


static func colour(what: String) -> Color:
	return THING_LOOK.get(what, THING_LOOK.bottle)[1]


## Puts it below `host`, at the scene's own place.
static func make(lib, host: Node3D, id: String, about: Dictionary) -> MeshInstance3D:
	var K = lib.of("body_yard/kit")
	var k = K.new()
	var what := str(about.thing)
	var how: Array = THING_LOOK.get(what, [Vector3(0.24, 0.12, 0.24), Color("#8a8a66")])
	var hangs: bool = about.has("hangs")		# on a hook, this high. "turn": which way its front looks, in degrees, 0 is -Z
	var pack: Mesh = _model_of(lib, what, "_hook" if hangs else "_ground")
	if pack != null:
		var there := MeshInstance3D.new()
		there.mesh = pack
		there.position = Vector3(about.at[0], float(about.hangs) if hangs else 0.04, about.at[1])
		there.scale = Vector3.ONE * 1.25
		there.rotation.y = deg_to_rad(-float(about.get("turn", 0.0))) if hangs else float(hash(id) % 7)
		host.add_child(there)
		return there
	var key := "%s %s" % [what, lib.of("body_yard/shaders").in_game]
	if not _made.has(key):
		var full := true
		if what in LONG:
			full = k.tool(what + "_lies", Transform3D(Basis(Vector3.BACK, PI / 2).scaled(Vector3.ONE * 1.2), Vector3(0, 0.03, 0)))
		else:
			full = k.tool(what + "_lies")		# dev/make_lying.py
		# a weapon lies on its side, large enough to be found: the short ones more so
		var on_side := Basis(Vector3.BACK, 0.0 if what == "spade" else PI / 2).scaled(Vector3.ONE * (2.0 if what in ["pistol", "pistol_quiet"] else 1.5))
		if not full and not k.tool(what, Transform3D(on_side, Vector3(0, 0.03, 0))):
			k.box(K.PLAIN, Vector3(0, how[0].y * 0.7, 0), how[0] * 1.35, how[1])
		_made[key] = [k.mesh(), 0.04 if full else 0.1]
	var m := MeshInstance3D.new()
	m.mesh = _made[key][0]
	K.put(m, "tint", Color.WHITE)
	K.put(m, "reach", 0.3)
	K.put(m, "glow", 0.12)
	host.add_child(m)
	m.position = Vector3(about.at[0], _made[key][1], about.at[1])
	m.rotation.y = hash(id) % 7
	return m


static func _model_of(lib, what: String, how: String) -> Mesh:
	var people = lib.of("body_yard/figure")._people
	return people.tool(what + how) if people != null and people.lies(what) else null
