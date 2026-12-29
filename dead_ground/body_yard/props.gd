extends RefCounted
## What stands about, made of simple shapes. `make` draws one thing around (0, 0, 0) into a kit. Its size comes from
## the scene, so a picture never lies about what is in the way.

const WOOD := Color("#6a553f")
const DARK := Color("#2b2d2e")
const METAL := Color("#6d716f")
const CLOTH := Color("#8a8a66")
const LINEN := Color("#8f8d83")
const RUBBER := Color("#1b1c1d")

## Dull and few, none red: only the post van stands out.
const CARS := [Color("#4f4039"), Color("#3f4a57"), Color("#7f7965"), Color("#475146"), Color("#72746f"), Color("#5a5044")]

var K	# kit.gd
var camp	# camp.gd, for what soldiers bring along
var yonder	# yonder.gd, for the places beside the road
var vehicles	# vehicles.gd, our models. Null: everything is drawn from shapes
var things	# things.gd, the same for everything else


## A car or truck as a node of its own, if there is a model for it. `outside`: snow lies on it, as on all that has stood.
## Takes as many throws of the dice as the drawn one, or everything else in the scene would come out differently.
func vehicle(p: Dictionary, dice: RandomNumberGenerator, outside := true) -> MeshInstance3D:
	var m: String = vehicles.model(p.kind) if vehicles != null else ""
	if m == "":
		return null
	var before := dice.state
	var state: String = p.get("state", "whole")
	var coat: Color = CARS[dice.randi() % CARS.size()]
	var open = null
	if m == "army_truck":
		dice.state = before
		open = p.get("open", true) if state == "whole" else p.get("open")
	elif m in ["trailer", "bus", "handcart"]:
		dice.state = before
		open = p.get("open")
	elif state != "burnt":
		open = p.get("open", dice.randf() < 0.5)
		if state == "damaged" and not p.has("open"):
			open = null		# as the wreck has them
	if p.has("paint"):
		coat = coat_of(p.paint)
	var size: Array = p.get("size", [1.7, 4.0])
	var out: MeshInstance3D = vehicles.standing(m, state, minf(size[0], size[1]), maxf(size[0], size[1]), size[0] > size[1], open, outside, coat, p.get("boot", false))
	if out == null:
		dice.state = before
	return out


## Anything else as a node of its own, if there is a model for it, see things.gd. `how` gets what `make` says about it.
## It is drawn all the same and thrown away, so that everything after it in the scene comes out as before.
func thing(p: Dictionary, dice: RandomNumberGenerator, front: Vector2, lamp: Vector3, how: Dictionary) -> MeshInstance3D:
	var out: MeshInstance3D = things.standing(p, front, lamp) if things != null else null
	if out != null:
		var k = K.new()
		k.mute = true
		how.merge(make(k, p, dice))
	return out


## A colour from the data as it looks on a dirty car.
static func coat_of(paint: String) -> Color:
	var c := Color(paint).lerp(Color("#5a5d5c"), 0.28).darkened(0.16)
	# no loud cars: a red one looks like old oxblood
	var red := clampf(1.0 - absf(wrapf(c.h, -0.5, 0.5)) / 0.07, 0.0, 1.0)
	c = Color.from_hsv(lerpf(wrapf(c.h, -0.5, 0.5), 0.075, red) if red > 0.0 else c.h, minf(c.s, lerpf(0.15, 0.24, red)), c.v * (1.0 - 0.3 * red))
	c.a = 1.0
	return c


func make(k, p: Dictionary, dice: RandomNumberGenerator) -> Dictionary:
	var kind: String = p.kind
	if camp != null and kind in camp.MADE:
		camp.make(k, p, dice)
		return {}
	if yonder != null and kind in yonder.MADE:
		yonder.make(k, p, dice)
		return {}
	if p.get("state", "whole") == "burnt":
		kind += "_burnt"
	var w: float = p.get("size", [1, 1])[0]
	var d: float = p.get("size", [1, 1])[1]
	var h: float = p.get("height", 0.9)
	var how := {}
	if kind.contains("lamp") or kind.contains("street_light"):
		_lamp(k)
	elif kind.contains("pole") or kind.contains("post") and h > 4.0:
		k.pole(K.PLAIN, Vector3.ZERO, Vector3(0, 7.5, 0), 0.13, 0.09, WOOD.darkened(0.25))
		k.box(K.PLAIN, Vector3(0, 6.9, 0), Vector3(1.5, 0.1, 0.1), WOOD.darkened(0.35))
	elif (kind.begins_with("tree") or kind.ends_with("_tree")):
		_tree(k, dice, maxf(h, 5.0))
	elif kind.contains("bush") or kind.contains("hedge"):
		for i in 7:
			k.box(K.CLOTH, Vector3(dice.randf_range(-w, w) * 0.33, h * dice.randf_range(0.25, 0.5), dice.randf_range(-d, d) * 0.33),
				Vector3(w, h, d) * dice.randf_range(0.35, 0.6), Color("#3f4430").lightened(dice.randf() * 0.1), Basis(Vector3.UP, dice.randf() * TAU), 0.5)
	elif kind.contains("truck") or kind.contains("lorry") or kind.contains("bus"):
		_truck(k, w, d, h, kind, p)
	elif kind.contains("van") or kind.contains("estate") or kind.contains("car") and not (kind.contains("cart") or kind.contains("card")) or kind.contains("ambulance"):
		_car(k, w, d, maxf(h, 1.4), kind, dice, p)
	elif kind.contains("cart"):
		k.box(K.BOARDS, Vector3(0, 0.75, 0), Vector3(w, 0.12, d), WOOD)
		for s in [-1, 1]:
			k.box(K.BOARDS, Vector3(s * w * 0.48, 0.95, 0), Vector3(0.06, 0.35, d), WOOD.darkened(0.1))
			k.pole(K.PLAIN, Vector3(s * w * 0.5, 0.45, 0), Vector3(s * (w * 0.5 + 0.08), 0.45, 0), 0.45, 0.45, DARK, 12)
	elif kind.contains("bod") or kind.contains("sheet"):
		_sheet(k, w, d, dice)
	elif kind.contains("laundry") and not p.get("hangs", true):
		for s in [-1, 1]:
			k.pole(K.PLAIN, Vector3(s * w * 0.5, 0, 0), Vector3(s * w * 0.5, h + 0.2, 0), 0.06, 0.05, WOOD.darkened(0.2))
		k.box(K.PLAIN, Vector3(0, h + 0.1, 0), Vector3(w, 0.025, 0.025), DARK)
	elif kind.contains("laundry") or kind.contains("line"):
		_laundry(k, w, d, dice)
	elif kind.contains("swept"):
		k.box(K.PLAIN, Vector3(0, 0.03, 0), Vector3(w, 0.02, d), Color("#5d5548"))
	elif kind.contains("radio"):
		_table(k, w, d, h, "radio", dice)
		k.box(K.PLAIN, Vector3(0, h + 0.22, -d * 0.1), Vector3(0.85, 0.4, 0.45), Color("#4d5647"))
		k.box(K.GLOW, Vector3(0.2, h + 0.3, d * 0.14), Vector3(0.22, 0.1, 0.03), Color("#e0b070"))
	elif kind.contains("bins"):
		var n := maxi(int(maxf(w, d) / 0.75), 1)
		for i in n:
			var t := (i + 0.5) / n - 0.5
			var at := Vector3(t * w if w > d else 0.0, 0, 0.0 if w > d else t * d)
			k.box(K.PLAIN, at + Vector3(0, h * 0.44, 0), Vector3(0.6, h * 0.88, 0.62), [Color("#3a4a3f"), Color("#4a4d4e"), Color("#4b4034")][dice.randi() % 3], Basis(Vector3.UP, dice.randf_range(-0.15, 0.15)), 1.08)
			k.box(K.PLAIN, at + Vector3(0, h * 0.92, 0), Vector3(0.7, 0.08, 0.72), DARK, Basis(Vector3(0.0, 1, 0), dice.randf_range(-0.15, 0.15)))
	elif kind.contains("boiler"):
		k.pole(K.BRICK, Vector3.ZERO, Vector3(0, h * 0.72, 0), w * 0.5, w * 0.48, Color("#7a6a5c"), 12)
		k.pole(K.PLAIN, Vector3(0, h * 0.72, 0), Vector3(0, h, 0), w * 0.42, w * 0.36, Color("#7b5236"), 12)
		k.pole(K.PLAIN, Vector3(0, h, 0), Vector3(0, h + 0.03, 0), w * 0.33, w * 0.33, DARK, 12)
		k.pole(K.PLAIN, Vector3(w * 0.3, h * 0.6, -d * 0.35), Vector3(w * 0.3, 3.8, -d * 0.35), 0.1, 0.1, DARK, 8)
	elif kind.contains("trough"):
		k.box(K.PLASTER, Vector3(0, h * 0.5, 0), Vector3(w, h, d), Color("#8c8a82"))
		k.box(K.GLASS, Vector3(0, h + 0.005, 0), Vector3(w * 0.78, 0.02, d * 0.94), Color("#333e42"))
	elif kind.contains("heap"):
		for i in 26:
			var u := dice.randf() * TAU
			var q := sqrt(dice.randf())
			k.box(K.PLAIN, Vector3(cos(u) * q * w * 0.45, h * (1.0 - q) * 0.75, sin(u) * q * d * 0.45), Vector3(0.6, 0.45, 0.55), Color("#25272a").lightened(dice.randf() * 0.07), Basis(Vector3(0.3, 1, 0.2).normalized(), dice.randf() * TAU), 0.6)
	elif kind.contains("shed"):
		k.box(K.BOARDS, Vector3(0, h * 0.5, 0), Vector3(w, h, d), Color("#5f5344"))
		k.box(K.SHEET, Vector3(0, h + 0.08, 0), Vector3(w + 0.3, 0.07, d + 0.3), Color("#6a6860"), Basis(Vector3.BACK, 0.09))
		k.box(K.BOARDS, Vector3(-w * 0.5 - 0.02, h * 0.45, 0), Vector3(0.05, h * 0.86, 0.9), Color("#4d5a50"))
	elif kind.contains("barricade"):
		for i in 6:
			var t := (i + 0.5) / 6.0 - 0.5
			k.box(K.BOARDS, Vector3(t * w, h * dice.randf_range(0.3, 0.55), dice.randf_range(-0.2, 0.2) * d), Vector3(w * 0.42, 0.18, 0.07), WOOD.lightened(dice.randf() * 0.12), Basis(Vector3(0.2, 0.4, 1).normalized(), dice.randf_range(-0.9, 0.9)))
		k.box(K.BOARDS, Vector3(-w * 0.2, 0.36, 0), Vector3(w * 0.4, 0.7, d * 0.7), Color("#59493a"), Basis(Vector3.UP, 0.1))
		k.box(K.CLOTH, Vector3(w * 0.26, 0.3, 0), Vector3(w * 0.4, 0.55, d * 0.8), Color("#565045"), Basis(Vector3.UP, -0.15))
	elif kind.contains("table") or kind.contains("bench") and kind.contains("work") or kind.contains("desk") or kind.contains("counter"):
		_table(k, w, d, clampf(h, 0.7, 1.1), kind, dice)
	elif kind.contains("chair") or kind.contains("stool"):
		k.box(K.BOARDS, Vector3(0, 0.45, 0), Vector3(w, 0.06, d), WOOD)
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			k.box(K.PLAIN, Vector3(c.x * w * 0.42, 0.22, c.y * d * 0.42), Vector3(0.05, 0.44, 0.05), WOOD.darkened(0.2))
		k.box(K.BOARDS, Vector3(0, 0.72, -d * 0.46), Vector3(w, 0.5, 0.05), WOOD)
	elif kind.contains("bench"):
		k.box(K.BOARDS, Vector3(0, 0.45, 0), Vector3(w, 0.07, d), WOOD)
		for s in [-1, 1]:
			k.box(K.PLAIN, Vector3(s * w * 0.4, 0.21, 0), Vector3(0.09, 0.42, d * 0.8), DARK)
	elif kind.contains("bed") or kind.contains("cot") or kind.contains("sofa"):
		k.box(K.PLAIN, Vector3(0, 0.22, 0), Vector3(w, 0.24, d), WOOD.darkened(0.2))
		k.box(K.CLOTH, Vector3(0, 0.42, 0), Vector3(w * 0.94, 0.18, d * 0.94), LINEN.darkened(0.15))
		var long := w > d
		k.box(K.CLOTH, Vector3(-w * 0.38 if long else 0.0, 0.54, 0.0 if long else -d * 0.38), Vector3(w * 0.18 if long else w * 0.6, 0.1, d * 0.6 if long else d * 0.16), LINEN)
		k.box(K.CLOTH, Vector3(w * 0.12 if long else 0.0, 0.53, 0.0 if long else d * 0.12), Vector3(w * 0.7 if long else w, 0.06, d if long else d * 0.7), Color("#4f5a52"))
	elif kind.contains("stove"):
		k.box(K.BRICK, Vector3(0, h * 0.42, 0), Vector3(w, h * 0.84, d), Color("#8f8a80"))
		k.box(K.PLAIN, Vector3(0, h * 0.86, 0), Vector3(w * 1.05, 0.06, d * 1.05), DARK)
		k.box(K.GLOW, Vector3(0, h * 0.3, d * 0.5), Vector3(w * 0.42, 0.2, 0.05), Color("#e58a3c"))
		k.pole(K.PLAIN, Vector3(-w * 0.25, h * 0.85, -d * 0.25), Vector3(-w * 0.25, 2.9, -d * 0.25), 0.08, 0.08, DARK, 8)
		how.stove = true
	elif kind.contains("kitchen"):
		_kitchen(k, w, d)
	elif kind.contains("shel") or kind.contains("cupboard") or kind.contains("cabinet") or kind.contains("sideboard") or kind.contains("post_boxes") or kind.contains("wardrobe") or kind.contains("rack") or kind.contains("pigeon"):
		_shelf(k, w, d, h, "pigeon" if kind.contains("post_boxes") else kind, dice)
	elif kind.contains("barrel") or kind.contains("drum"):
		k.pole(K.SHEET, Vector3.ZERO, Vector3(0, maxf(h, 0.85), 0), w * 0.5, w * 0.5, Color("#54605a"), 10)
	elif kind.contains("sandbag"):
		var n := maxi(int(maxf(w, d) / 0.55), 1)
		for y in maxi(int(h / 0.22), 1):
			for i in n:
				var t := (i + 0.5 + 0.5 * (y % 2)) / n - 0.5
				if absf(t) <= 0.5:
					var along := w > d
					k.box(K.CLOTH, Vector3(t * w if along else 0.0, 0.12 + y * 0.21, 0.0 if along else t * d), Vector3(0.54, 0.22, 0.34),
						Color("#857a5c").darkened(dice.randf() * 0.15), Basis(Vector3.UP, (0.0 if along else PI / 2) + dice.randf_range(-0.12, 0.12)), 0.85)
	elif kind.contains("crate"):
		var side := 0.62
		for y in maxi(roundi(h / side), 1):
			for ix in maxi(int(w / side), 1):
				for iz in maxi(int(d / side), 1):
					if y > 0 and dice.randf() < 0.35:
						continue
					var nx := maxi(int(w / side), 1)
					var nz := maxi(int(d / side), 1)
					k.box(K.BOARDS, Vector3(((ix + 0.5) / nx - 0.5) * w, (y + 0.5) * minf(side, h) * 0.98, ((iz + 0.5) / nz - 0.5) * d), Vector3(w / nx * 0.93, minf(side, h) * 0.96, d / nz * 0.93),
						[WOOD, Color("#75664c"), Color("#5b6244")][dice.randi() % 3], Basis(Vector3.UP, dice.randf_range(-0.09, 0.09)))
	elif kind.contains("box") or kind.contains("suitcase") or kind.contains("luggage"):
		var left := maxi(int(w * d * 2.0), 1)
		for i in left:
			var s := Vector3(minf(w, 0.7), minf(h, 0.5), minf(d, 0.5)) * dice.randf_range(0.8, 1.0)
			k.box(K.BOARDS if kind.contains("crate") else K.CLOTH, Vector3(dice.randf_range(-0.5, 0.5) * (w - s.x), s.y * 0.5, dice.randf_range(-0.5, 0.5) * (d - s.z)), s,
				[WOOD, Color("#5d3f31"), Color("#495058")][i % 3], Basis(Vector3.UP, dice.randf_range(-0.25, 0.25)))
	elif kind.contains("wood") or kind.contains("log") or kind.contains("board") or kind.contains("plank") or kind.contains("coffin"):
		for i in maxi(int(h / 0.12), 2):
			k.box(K.BOARDS, Vector3(dice.randf_range(-0.05, 0.05), 0.06 + i * 0.12, 0), Vector3(w * 0.96, 0.09, d * 0.92), WOOD.lightened(dice.randf() * 0.12), Basis(Vector3.UP, dice.randf_range(-0.05, 0.05)))
	elif kind.contains("rubble") or kind.contains("rubbish") or kind.contains("glass"):
		for i in 14:
			var s := dice.randf_range(0.05, 0.22)
			k.box(K.GLASS if kind.contains("glass") else K.BRICK, Vector3(dice.randf_range(-0.5, 0.5) * w, s * 0.3, dice.randf_range(-0.5, 0.5) * d), Vector3(s, s * 0.6 if not kind.contains("glass") else 0.02, s * 0.8),
				Color("#7d8f92") if kind.contains("glass") else Color("#6d5a4c"), Basis(Vector3(0.3, 1, 0.1).normalized(), dice.randf() * TAU))
	elif kind.contains("fountain"):
		k.pole(K.PLASTER, Vector3.ZERO, Vector3(0, 0.55, 0), w * 0.5, w * 0.48, Color("#83817a"), 14)
		k.pole(K.GLASS, Vector3(0, 0.55, 0), Vector3(0, 0.57, 0), w * 0.42, w * 0.42, Color("#2c383d"), 14)
		k.pole(K.PLASTER, Vector3(0, 0.5, 0), Vector3(0, 1.7, 0), 0.35, 0.2, Color("#83817a"), 8)
		k.pole(K.PLASTER, Vector3(0, 1.6, 0), Vector3(0, 1.8, 0), 0.3, 0.8, Color("#83817a"), 12)
	elif kind.contains("kiosk"):
		k.box(K.BOARDS, Vector3(0, 0.55, 0), Vector3(w, 1.1, d), Color("#4d6170"))
		k.box(K.GLASS, Vector3(0, 1.5, 0), Vector3(w * 0.96, 0.8, d * 0.96), Color("#26313a"))
		k.box(K.SHEET, Vector3(0, 2.35, 0), Vector3(w + 0.5, 0.35, d + 0.5), Color("#6d3f38"))
		k.box(K.PLAIN, Vector3(0, 1.98, 0), Vector3(w, 0.2, d), Color("#4d6170"))
	elif kind.contains("shelter"):
		for x in [-1, 1]:
			k.box(K.PLAIN, Vector3(x * w * 0.47, 1.15, 0), Vector3(0.08, 2.3, 0.08), DARK)
			k.box(K.GLASS, Vector3(x * w * 0.47, 1.2, 0), Vector3(0.03, 1.7, d * 0.9), Color("#3a474c"))
		k.box(K.GLASS, Vector3(0, 1.2, -d * 0.45), Vector3(w, 1.7, 0.03), Color("#3a474c"))
		k.box(K.SHEET, Vector3(0, 2.35, 0), Vector3(w + 0.3, 0.1, d + 0.4), Color("#5b6360"))
		k.box(K.BOARDS, Vector3(0, 0.45, -d * 0.25), Vector3(w * 0.8, 0.07, 0.4), WOOD)
	elif kind.contains("pram"):
		k.box(K.CLOTH, Vector3(0, 0.7, 0), Vector3(w, 0.35, d), Color("#3b4657"), Basis(), 1.1)
		k.box(K.CLOTH, Vector3(0, 0.95, -d * 0.3), Vector3(w, 0.3, d * 0.4), Color("#333d4c"), Basis(), 0.8)
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			k.pole(K.PLAIN, Vector3(c.x * w * 0.45, 0.2, c.y * d * 0.35), Vector3(c.x * w * 0.5, 0.2, c.y * d * 0.35), 0.18, 0.18, DARK, 8)
	elif kind.contains("radio"):
		k.box(K.PLAIN, Vector3(0, 0.5, 0), Vector3(w, 1.0, d), WOOD.darkened(0.3))
		k.box(K.PLAIN, Vector3(0, 1.15, 0), Vector3(w * 0.8, 0.32, d * 0.6), Color("#4d5647"))
		k.box(K.GLOW, Vector3(w * 0.2, 1.18, d * 0.31), Vector3(0.16, 0.08, 0.02), Color("#e0b070"))
	elif kind.contains("barrier") or kind.contains("queue"):
		for s in [-1, 1]:
			k.pole(K.PLAIN, Vector3(s * w * 0.46, 0, 0), Vector3(s * w * 0.46, 1.0, 0), 0.04, 0.04, METAL)
		k.box(K.PLAIN, Vector3(0, 0.92, 0), Vector3(w, 0.07, 0.05), Color("#a9a294"))
	elif kind.contains("blood") or kind.contains("rug") or kind.contains("carpet") or h < 0.06:
		k.box(K.CLOTH, Vector3(0, 0.03, 0), Vector3(w, 0.02, d), Color("#5a3b35"))
	else:
		k.box(K.BOARDS, Vector3(0, h * 0.5, 0), Vector3(w, h, d), WOOD.lightened(dice.randf() * 0.08))
		k.box(K.BOARDS, Vector3(0, h + 0.02, 0), Vector3(w * 1.04, 0.04, d * 1.04), WOOD.darkened(0.12))
	return how


func _lamp(k) -> void:
	k.pole(K.PLAIN, Vector3.ZERO, Vector3(0, 5.2, 0), 0.09, 0.06, METAL.darkened(0.25))
	k.pole(K.PLAIN, Vector3(0, 5.15, 0), Vector3(1.1, 5.45, 0), 0.05, 0.04, METAL.darkened(0.25))
	k.box(K.PLAIN, Vector3(1.25, 5.42, 0), Vector3(0.5, 0.1, 0.2), METAL.darkened(0.1))


func _tree(k, dice: RandomNumberGenerator, h: float) -> void:
	var bark := Color("#4a4238")
	k.pole(K.CLOTH, Vector3.ZERO, Vector3(0.1, h * 0.45, 0), 0.17, 0.11, bark, 7)
	_twig(k, dice, Vector3(0.1, h * 0.43, 0), Vector3(0.05, 1, 0), h * 0.3, 0.1, 3, bark)


func _twig(k, dice: RandomNumberGenerator, a: Vector3, way: Vector3, l: float, r: float, left: int, c: Color) -> void:
	for i in 3 if left > 1 else 2:
		var d := (way + Vector3(dice.randf_range(-1, 1), dice.randf_range(-0.1, 0.5), dice.randf_range(-1, 1)) * 0.75).normalized()
		var b := a + d * l * dice.randf_range(0.7, 1.1)
		k.pole(K.PLAIN, a, b, r, r * 0.5, c, 4)
		if left > 0:
			_twig(k, dice, b, d, l * 0.62, r * 0.5, left - 1, c)


func _table(k, w: float, d: float, h: float, kind: String, dice: RandomNumberGenerator) -> void:
	if kind.contains("counter"):
		k.box(K.BOARDS, Vector3(0, h * 0.5, 0), Vector3(w * 0.96, h, d * 0.9), WOOD.darkened(0.15))
	else:
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			k.box(K.PLAIN, Vector3(c.x * w * 0.44, h * 0.48, c.y * d * 0.42), Vector3(0.08, h * 0.96, 0.08), WOOD.darkened(0.3))
	k.box(K.BOARDS, Vector3(0, h, 0), Vector3(w, 0.07, d), WOOD)
	var laid := kind.contains("laid") or kind.contains("dinner") or kind.contains("kitchen") or kind == "table"
	for i in (5 if laid else 4):
		var at := Vector3(dice.randf_range(-0.4, 0.4) * w, h + 0.06, dice.randf_range(-0.36, 0.36) * d)
		if laid:
			k.pole(K.PLAIN, at - Vector3(0, 0.03, 0), at, 0.11, 0.13, LINEN, 8)
		else:
			var s := Vector3(dice.randf_range(0.1, 0.3), dice.randf_range(0.05, 0.2), dice.randf_range(0.1, 0.25))
			k.box(K.CLOTH, at + Vector3(0, s.y * 0.5 - 0.03, 0), s, [METAL, CLOTH, WOOD.lightened(0.15), DARK][i % 4], Basis(Vector3.UP, dice.randf() * TAU))


func _shelf(k, w: float, d: float, h: float, kind: String, dice: RandomNumberGenerator) -> void:
	var c := WOOD.darkened(0.12)
	if kind.contains("shel") or kind.contains("rack") or kind.contains("pigeon"):
		var along := w >= d
		var l := w if along else d
		var t := d if along else w
		var turn := Basis() if along else Basis(Vector3.UP, PI / 2)
		for s in [-1, 1]:
			k.box(K.BOARDS, turn * Vector3(s * l * 0.49, h * 0.5, 0), Vector3(0.05, h, t), c, turn)
		var n := maxi(int(h / 0.42), 2)
		for i in n + 1:
			k.box(K.BOARDS, turn * Vector3(0, 0.05 + i * (h - 0.1) / n, 0), Vector3(l, 0.04, t), c.lightened(0.05), turn)
			if i < n:
				var x := -l * 0.45
				while x < l * 0.42:
					var s := Vector3(dice.randf_range(0.08, 0.24), dice.randf_range(0.1, 0.28), t * 0.6)
					if dice.randf() < 0.6:
						k.box(K.CLOTH, turn * Vector3(x + s.x * 0.5, 0.07 + i * (h - 0.1) / n + s.y * 0.5, 0), s, [LINEN, CLOTH, Color("#5c4a40"), Color("#4d5d66")][dice.randi() % 4], turn)
					x += s.x + 0.05
	else:
		k.box(K.BOARDS, Vector3(0, h * 0.5, 0), Vector3(w, h, d), c)
		k.box(K.BOARDS, Vector3(0, h + 0.02, 0), Vector3(w * 1.04, 0.05, d * 1.06), c.darkened(0.15))
		var along := w >= d
		for s in [-1, 1]:		# the gap between two doors, seen from both sides
			k.box(K.PLAIN, Vector3(0, h * 0.5, s * d * 0.5) if along else Vector3(s * w * 0.5, h * 0.5, 0), Vector3(0.03, h * 0.86, 0.02) if along else Vector3(0.02, h * 0.86, 0.03), c.darkened(0.5))


## The dead of the yard: laid out under a sheet with care. The outline of a person has to be plain to see.
func _sheet(k, w: float, d: float, dice: RandomNumberGenerator) -> void:
	var turn := Basis() if d >= w else Basis(Vector3.UP, PI / 2)
	var l := maxf(maxf(w, d), 1.7)
	var c := Color("#96938a").darkened(dice.randf() * 0.1)
	var r := l * 0.5
	k.blob(K.CLOTH, Vector3(0, 0.0, 0), Vector3(0.44, 0.07, r * 1.02), c.darkened(0.16), turn, 0.0, 10, 2)
	k.blob(K.CLOTH, turn * Vector3(0, 0.1, -r * 0.8), Vector3(0.15, 0.2, 0.18), c, turn, 0.0)
	k.blob(K.CLOTH, turn * Vector3(0, 0.05, -r * 0.35), Vector3(0.31, 0.27, r * 0.42), c, turn, 0.0)
	for s in [-1, 1]:
		k.blob(K.CLOTH, turn * Vector3(s * 0.1, 0.03, r * 0.35), Vector3(0.14, 0.2, r * 0.6), c, turn, 0.0)
		k.blob(K.CLOTH, turn * Vector3(s * 0.11, 0.05, r * 0.87), Vector3(0.09, 0.26, 0.11), c, turn, 0.0)
	k.box(K.PLAIN, turn * Vector3(0.0, 0.325, -r * 0.3), Vector3(0.17, 0.015, 0.12), Color("#d8d2bf"), turn)


func _laundry(k, w: float, d: float, dice: RandomNumberGenerator) -> void:
	var along := w >= d
	var l := maxf(w, d)
	var turn := Basis() if along else Basis(Vector3.UP, PI / 2)
	for s in [-1, 1]:
		k.pole(K.PLAIN, turn * Vector3(s * l * 0.5, 0, 0), turn * Vector3(s * l * 0.5, 2.25, 0), 0.06, 0.05, WOOD.darkened(0.2))
	k.box(K.PLAIN, Vector3(0, 2.15, 0), Vector3(l, 0.02, 0.02), DARK, turn)
	var x := -l * 0.46
	while x < l * 0.4:
		var s := dice.randf_range(0.5, 1.5)
		var h := dice.randf_range(0.7, 1.6)
		if dice.randf() < 0.75 and x + s < l * 0.48:
			k.box(K.CLOTH, turn * Vector3(x + s * 0.5, 2.14 - h * 0.5, 0), Vector3(s, h, 0.03), [LINEN, Color("#7b7e7c"), Color("#6b777c"), Color("#8c8473")][dice.randi() % 4], turn * Basis(Vector3.RIGHT, dice.randf_range(-0.1, 0.1)))
		x += s + 0.12


func _wheels(k, w: float, l: float, r: float, places: Array) -> void:
	for z in places:
		for s in [-1, 1]:
			k.pole(K.PLAIN, Vector3(s * (w * 0.5 - 0.2), r, z * l), Vector3(s * (w * 0.5 + 0.01), r, z * l), r, r, RUBBER, 12)
			k.pole(K.PLAIN, Vector3(s * w * 0.5, r, z * l), Vector3(s * (w * 0.5 + 0.02), r, z * l), r * 0.55, r * 0.5, METAL, 8)


## Cars look along their longer side. `burnt` ones are dark and stand on their rims.
func _car(k, w: float, d: float, h: float, kind: String, dice: RandomNumberGenerator, p := {}) -> void:
	var turned := w > d
	var l := maxf(w, d)
	var b := minf(w, d)
	var c: Color = CARS[dice.randi() % CARS.size()]
	var burnt := kind.contains("burn") or kind.contains("wreck")
	if kind.contains("post"):
		c = Color("#b08a35")
	elif kind.contains("ambulance"):
		c = Color("#8a8982")
	if p.has("paint"):
		c = Color(p.paint).lerp(Color("#5a5d5c"), 0.25).darkened(0.4)
	if burnt:
		c = Color("#3b332d")
	var car = K.new()
	var van := kind.contains("van") or kind.contains("ambulance")
	var estate := kind.contains("estate")
	var glass := Color("#26313a")
	var deck := h * 0.52
	_wheels(car, b, l, 0.31, [-0.32, 0.32])
	car.box(K.PLAIN if not burnt else K.SHEET, Vector3(0, (deck + 0.26) * 0.5, 0), Vector3(b, deck - 0.26, l), c)
	car.box(K.PLAIN, Vector3(0, 0.3, 0), Vector3(b * 1.02, 0.14, l * 1.02), DARK)
	if van:
		car.box(K.PLAIN, Vector3(0, deck + (h * 1.25 - deck) * 0.5, l * 0.1), Vector3(b * 0.98, h * 1.25 - deck, l * 0.8), c, Basis(), 0.94)
		car.box(K.GLASS, Vector3(0, deck + 0.3, -l * 0.3), Vector3(b * 0.99, 0.48, l * 0.06), glass)
		car.box(K.GLASS, Vector3(0, deck + 0.34, -l * 0.2), Vector3(b * 1.0, 0.4, l * 0.12), glass)
		car.box(K.PLAIN, Vector3(0, h * 1.26, l * 0.1), Vector3(b * 0.8, 0.03, l * 0.7), c.lightened(0.08))
	elif estate:
		car.box(K.GLASS, Vector3(0, deck + (h - deck) * 0.5, l * 0.13), Vector3(b * 0.92, h - deck, l * 0.7), glass, Basis(), 0.84)
		car.box(K.PLAIN if not burnt else K.SHEET, Vector3(0, h, l * 0.13), Vector3(b * 0.8, 0.05, l * 0.58), c.lightened(0.05))
		for s in [-1, 1]:
			for z in [-0.02, 0.2, 0.42]:
				car.box(K.PLAIN, Vector3(s * b * 0.42, deck + (h - deck) * 0.5, l * z), Vector3(0.05, h - deck, 0.07), c, Basis(Vector3.BACK, s * 0.12))
	else:
		car.box(K.GLASS, Vector3(0, deck + (h - deck) * 0.5, l * 0.05), Vector3(b * 0.92, h - deck, l * 0.52), glass, Basis(), 0.78)
		car.box(K.PLAIN if not burnt else K.SHEET, Vector3(0, h, l * 0.05), Vector3(b * 0.74, 0.05, l * 0.38), c.lightened(0.05))
		for s in [-1, 1]:
			car.box(K.PLAIN, Vector3(s * b * 0.405, deck + (h - deck) * 0.5, l * 0.05), Vector3(0.05, h - deck, 0.07), c, Basis(Vector3.BACK, s * 0.16))
	if not burnt:
		for s in [-1, 1]:
			car.box(K.PLAIN, Vector3(s * b * 0.36, deck * 0.78, -l * 0.5), Vector3(0.28, 0.14, 0.06), Color("#9fa39c"))
			car.box(K.PLAIN, Vector3(s * b * 0.38, deck * 0.8, l * 0.5), Vector3(0.24, 0.12, 0.06), Color("#6a2420"))
		if p.get("state", "") == "damaged":
			car.box(K.SHEET, Vector3(b * 0.2, deck * 0.95, -l * 0.4), Vector3(b * 0.55, 0.1, l * 0.2), c.darkened(0.4), Basis(Vector3(0.4, 0.2, 1).normalized(), 0.2))
		if p.get("open", dice.randf() < 0.5):
			# somebody left in a hurry
			car.box(K.PLAIN, Vector3(b * 0.5 + 0.38, deck * 0.72, -l * 0.1), Vector3(0.85, deck * 0.75, 0.06), c, Basis(Vector3.UP, 0.45))
	_into(k, car, PI / 2 if turned else 0.0)


func _truck(k, w: float, d: float, h: float, kind: String, p := {}) -> void:
	var l := maxf(w, d)
	var b := minf(w, d)
	h = maxf(h, 2.5)
	var burnt := kind.contains("burn") or kind.contains("wreck")
	var c := Color("#6c6f6b") if kind.contains("bus") else Color("#5b6244")
	if p.has("paint") and not kind.contains("bus"):
		c = Color(p.paint).lerp(Color("#5a5d5c"), 0.25).darkened(0.4)
	if burnt:
		c = Color("#3a332c")
	var car = K.new()
	if kind.contains("bus"):
		_wheels(car, b, l, 0.45, [-0.34, 0.3])
		car.box(K.PLAIN, Vector3(0, 0.85, 0), Vector3(b, 1.0, l), Color("#3f5c7a") if not burnt else c)
		car.box(K.GLASS, Vector3(0, 1.75, 0), Vector3(b * 0.97, 0.8, l * 0.98), Color("#26313a"))
		car.box(K.PLAIN, Vector3(0, 2.4, 0), Vector3(b, 0.5, l), c, Basis(), 0.95)
	else:
		_wheels(car, b, l, 0.5, [-0.34, 0.2, 0.38])
		car.box(K.PLAIN, Vector3(0, 0.75, 0), Vector3(b * 0.5, 0.25, l), DARK)
		car.box(K.SHEET, Vector3(0, 1.1, -l * 0.42), Vector3(b * 0.72, 0.75, l * 0.16), c)
		car.box(K.SHEET, Vector3(0, 1.55, -l * 0.26), Vector3(b * 0.92, 1.45, l * 0.17), c, Basis(), 0.9)
		car.box(K.GLASS, Vector3(0, 1.9, -l * 0.345), Vector3(b * 0.74, 0.5, 0.05), Color("#15191b"))
		car.box(K.BOARDS, Vector3(0, 1.0, l * 0.16), Vector3(b, 0.12, l * 0.66), WOOD.darkened(0.4))
		for s in [-1, 1]:
			car.box(K.BOARDS, Vector3(s * b * 0.49, 1.35, l * 0.16), Vector3(0.07, 0.6, l * 0.66), c.darkened(0.1))
			if p.get("open", true):
				car.box(K.SHEET, Vector3(s * (b * 0.46 + 0.4), 1.5, -l * 0.31), Vector3(0.8, 1.2, 0.06), c, Basis(Vector3.UP, s * 0.5))	# doors left open
		car.box(K.BOARDS, Vector3(0, 1.35, l * 0.49), Vector3(b, 0.6, 0.07), c.darkened(0.1))
		for i in 4:		# the hoops that held the canvas
			var z := l * (-0.12 + i * 0.19)
			for s in [-1, 1]:
				car.pole(K.PLAIN, Vector3(s * b * 0.48, 1.5, z), Vector3(s * b * 0.44, h, z), 0.035, 0.035, DARK, 4)
			car.pole(K.PLAIN, Vector3(-b * 0.44, h, z), Vector3(b * 0.44, h, z), 0.035, 0.035, DARK, 4)
		car.box(K.CLOTH, Vector3(-b * 0.22, h - 0.05, l * 0.33), Vector3(b * 0.5, 0.05, l * 0.2), CLOTH.darkened(0.45), Basis(Vector3.BACK, 0.12))
	_into(k, car, PI / 2 if w > d else 0.0)


func _kitchen(k, w: float, d: float) -> void:
	var l := maxf(w, d)
	var b := minf(w, d)
	var c := Color("#5b6244")
	var it = K.new()
	_wheels(it, b * 0.9, l, 0.4, [0.0])
	it.box(K.SHEET, Vector3(0, 0.85, 0), Vector3(b * 0.8, 0.7, l * 0.8), c)
	for i in 3:
		it.pole(K.PLAIN, Vector3(0, 1.2, l * (-0.24 + i * 0.22)), Vector3(0, 1.34, l * (-0.24 + i * 0.22)), b * 0.28, b * 0.26, METAL, 10)
	it.pole(K.PLAIN, Vector3(0, 1.1, l * 0.38), Vector3(0, 2.6, l * 0.38), 0.09, 0.09, DARK, 8)
	it.box(K.PLAIN, Vector3(0, 0.6, -l * 0.52), Vector3(0.08, 0.08, l * 0.3), DARK)
	_into(k, it, PI / 2 if w > d else 0.0)


## Takes over the shapes of another kit, turned.
func _into(k, other, turn: float) -> void:
	var b := Basis(Vector3.UP, turn)
	for pattern in other._parts:
		if not k._parts.has(pattern):
			k._parts[pattern] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		var from: Array = other._parts[pattern]
		var into: Array = k._parts[pattern]
		for i in from[0].size():
			into[0].append(b * from[0][i])
			into[1].append(b * from[1][i])
			into[2].append(from[2][i])
