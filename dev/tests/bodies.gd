extends SceneTree
## Everybody who can join wears each backpack, with and without the plate carrier, and without a second picture on the card. The
## oldest infected have bodies and a walk of their own that nobody else gets.
## godot --headless --script dev/tests/bodies.gd

const JOIN := {"timur": {}, "kostya": {}, "zakhar": {}, "lyosha": {}, "polina": {}, "nina": {}, "anatoly": {}, "vera": {}, "ivan": {}, "a": {"clothes": "soldier"}, "b": {"clothes": "soldier"}, "c": {"clothes": "soldier_east"},
	"d": {"clothes": "soldier_east"}, "e": {"clothes": "coat_grey"}, "f": {"clothes": "work_blue"}, "g": {"clothes": "coat_green"}, "h": {"clothes": "sheepskin"}, "i": {"clothes": "coat_brown"}}
var kit


func _init() -> void:
	kit = load("res://dev/tests/kit.gd").new()
	_go.call_deferred()


func _go() -> void:
	var wrong := []
	var seen := {}
	for id in JOIN:
		for vest in ["", "carrier"]:
			for pack in ["", "satchel", "rucksack", "mountain_pack"]:
				if vest + pack == "":
					continue
				var f = _one(id, "man", JOIN[id].merged({"vest": vest, "pack": pack}))
				var there: bool = (f.find_child("Vest", true, false) != null) == (vest != "") and (f.find_child("VestStraps", true, false) != null) == (vest != "" and pack != "")
				if f._model == null or not there or f._lies.is_empty() or (pack != "" and not f._lies.has("at")):
					wrong.append([id, vest, pack])
				elif not seen.has(f._as):
					seen[f._as] = f._people.make_ready(f._as)
					var own: Node3D = f._people.person(f._as)
					if own.find_child("Body", true, false).mesh.surface_get_material(0) != f._skin.mesh.surface_get_material(0):
						wrong.append([id, "a second picture"])
					own.free()
				f.free()
	# what the rules call a backpack or a carrier is what the models are called, or nobody would see it
	var strange := []
	var things: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://dead_ground/data/things.json"))
	for t in things:
		if things[t] is Dictionary and (things[t].has("vest") or things[t].has("pack")):
			var worn: Dictionary = {"vest": t} if things[t].has("vest") else {"pack": t}
			var f = _one("timur", "man", worn)
			if f._lies.is_empty() or not f._people.lies(t) or (worn.has("vest") and f.find_child("Vest", true, false) == null):
				strange.append(t)
			f.free()
			seen["rule " + t] = t
	kit.ok("each backpack and carrier of the rules has its model %s" % [strange], strange.is_empty() and seen.has("rule carrier") and seen.has("rule satchel"))
	for t in seen.keys().filter(func(k): return k.begins_with("rule ")):
		seen.erase(t)
	kit.ok("%d kinds of people wear every backpack and the carrier %s" % [seen.size(), wrong], wrong.is_empty() and seen.size() >= 12)
	var bad := []
	for i in 40:
		for c in ["soldier", "soldier_east", "sheepskin", "coat_white", "work_blue", "coat_green", "coat_grey", "coat_brown", "work_yellow"]:
			for age in ["", "old"]:
				var body: Array = kit.lib.of("body_yard/figure").body_of("infected", {"clothes": c, "age": age}, "x%d" % i)
				if body[0].ends_with("_old") != (age == "old"):
					bad.append([c, age, body[0]])
		for age in ["", "old"]:
			var f = _one("x%d" % i, "infected", {"age": age, "clothes": "sheepskin"})
			f.act("come")
			for k in 5:
				f.stand_at(Vector2(0.02 * k, 0), 0.0)
				f.frame(1.0 / 60)
			if (f._gait[0] in ["wander_g", "wander_h"]) != (age == "old") or not f._people.clips.has_animation(f._gait[1]):
				bad.append([age, f._gait])
			f.free()
	for age in ["wind", "bound"]:
		var f = _one("x", "infected", {"age": age})
		f.act("come")
		for k in 90:
			f.stand_at(Vector2(0.01 * k, 0), 0.0)
			f.frame(1.0 / 60)
		if not f._as.ends_with("_" + age) or not f._gait[0] in ["wander_i", "wander_j"] or f._rags.size() != (7 if age == "bound" else 0):
			bad.append([age, f._as])
		if age == "bound" and absf(f._trail[-1].x - f._trail[0].x + 1.7) > 0.15:
			bad.append(["the blanket lies wrong", f._trail])
		f.free()
	kit.ok("the oldest have their own bodies and walks, the others theirs %s" % [bad.slice(0, 3)], bad.is_empty())
	kit.done(self)


func _one(id: String, kind: String, look: Dictionary):
	var f = kit.lib.of("body_yard/figure").new()
	root.add_child(f)
	f.setup(kit.lib, id, kind, look)
	return f
