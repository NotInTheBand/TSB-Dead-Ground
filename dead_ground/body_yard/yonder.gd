extends RefCounted
## What stands at the places beside the great road: a train, graves, timber, chimneys, the fire tower. Like camp.gd, around (0, 0, 0),
## as large as the land's file says. Simple shapes until the art team has a model of one: then it goes there.

const WOOD := Color("#6d5b44")
const STEEL := Color("#5f6462")
const RUST := Color("#6b4a38")
const MADE := ["rails", "platform", "wagon", "grave", "timber", "saw", "chimney", "fire_tower", "instruments", "reeds", "ice_hole"]

var K	# kit.gd


func make(k, p: Dictionary, dice: RandomNumberGenerator) -> void:
	var w: float = p.size[0]
	var d: float = p.size[1]
	var h: float = p.height
	match p.kind:
		"rails":				# from west to east, on their bed of stones
			k.box(K.PLAIN, Vector3(0, 0.02, 0), Vector3(w, 0.04, d), Color("#6a6862"))
			for i in int(w / 0.75):
				k.box(K.BOARDS, Vector3(-w * 0.5 + 0.375 + i * 0.75, 0.06, 0), Vector3(0.24, 0.08, 2.5), Color("#40372d"))
			for z in [-0.76, 0.76]:
				k.box(K.PLAIN, Vector3(0, 0.15, z), Vector3(w, 0.11, 0.07), STEEL.lerp(RUST, 0.4))
		"platform":
			k.box(K.PLAIN, Vector3(0, h * 0.5, 0), Vector3(w, h, d), Color("#8b8981"))
			k.box(K.PLAIN, Vector3(0, h + 0.005, -d * 0.5 + 0.35), Vector3(w, 0.01, 0.12), Color("#c9c7ba"))
		"wagon":
			_wagon(k, w, d, h, p.get("light", false), dice)
		"grave":
			k.blob(K.PLAIN, Vector3(0, 0.02, 0), Vector3(w * 0.5, h * 0.28, d * 0.5), Color("#574b3f"))
			var lean := dice.randf_range(-0.09, 0.09)
			k.pole(K.PLAIN, Vector3(0, 0, -d * 0.5 + 0.1), Vector3(lean, h, -d * 0.5 + 0.1), 0.045, 0.045, WOOD, 4)
			k.box(K.BOARDS, Vector3(lean * 0.7, h * 0.72, -d * 0.5 + 0.1), Vector3(0.55, 0.09, 0.05), WOOD)
			k.box(K.PLAIN, Vector3(lean * 0.4, h * 0.42, -d * 0.5 + 0.14), Vector3(0.26, 0.18, 0.03), Color("#b9b4a4"))
		"timber":				# logs along the longer side, one row fewer on each layer
			var long := maxf(w, d)
			var wide := minf(w, d)
			var thick := 0.2
			for layer in int(h / (thick * 1.75)):
				var n := int(wide / (thick * 2.05)) - layer
				for i in maxi(0, n):
					var off := (i - (n - 1) * 0.5) * thick * 2.05
					var y := thick + layer * thick * 1.75
					var end := long * 0.5 - dice.randf_range(0.0, 0.35)
					var a := Vector3(-end, y, off)
					var b := Vector3(end, y, off)
					if d > w:
						a = Vector3(off, y, -end)
						b = Vector3(off, y, end)
					k.pole(K.PLAIN, a, b, thick, thick * 0.9, Color("#5f4a37").lerp(Color("#8a7253"), dice.randf()), 7)
		"saw":					# a bench on rails with the blade in its middle
			k.box(K.BOARDS, Vector3(0, h * 0.72, 0), Vector3(w, 0.12, d), WOOD)
			for x in [-w * 0.42, 0.0, w * 0.42]:
				for z in [-d * 0.36, d * 0.36]:
					k.box(K.PLAIN, Vector3(x, h * 0.35, z), Vector3(0.14, h * 0.7, 0.14), STEEL)
			var last := Vector3(0.62, 0, 0)
			for i in range(1, 17):
				var next := Vector3(cos(TAU * i / 16.0), sin(TAU * i / 16.0), 0) * 0.62
				var mid := Vector3(0, h * 0.8, 0.02)
				k.face(K.PLAIN, [mid, mid + last, mid + next], Color("#a3a8a6"))
				k.face(K.PLAIN, [mid, mid + next, mid + last], Color("#a3a8a6"))
				last = next
			k.box(K.SHEET, Vector3(w * 0.3, h * 0.35, 0), Vector3(0.9, h * 0.55, d * 0.6), Color("#4a5248"))
		"chimney":
			k.pole(K.PLAIN, Vector3.ZERO, Vector3(0, h, 0), w * 0.5, w * 0.31, Color("#7a4f42"), 14)
			for y in [0.86, 0.93]:
				k.pole(K.PLAIN, Vector3(0, h * y, 0), Vector3(0, h * y + 1.1, 0), w * 0.36, w * 0.355, Color("#b9b4aa"), 14)
			k.box(K.PLAIN, Vector3(0, 0.5, 0), Vector3(w * 1.02, 1.0, d * 1.02), Color("#6d6b66"))
		"fire_tower":
			var top := h - 2.6
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					k.pole(K.PLAIN, Vector3(x * w * 0.46, 0, z * d * 0.46), Vector3(x * w * 0.3, top, z * d * 0.3), 0.13, 0.1, WOOD, 5)
			for i in 4:
				var y := top * (i + 1) / 5.0
				var r := lerpf(0.46, 0.3, y / top)
				for s in [-1.0, 1.0]:
					k.box(K.PLAIN, Vector3(0, y, s * d * r), Vector3(w * r * 2.0, 0.1, 0.1), WOOD.darkened(0.15))
					k.box(K.PLAIN, Vector3(s * w * r, y, 0), Vector3(0.1, 0.1, d * r * 2.0), WOOD.darkened(0.15))
			for i in int(top / 0.35):		# the ladder on the south side
				var y := 0.3 + i * 0.35
				k.box(K.PLAIN, Vector3(0, y, d * lerpf(0.46, 0.3, y / top) + 0.12), Vector3(0.5, 0.05, 0.05), WOOD)
			k.box(K.BOARDS, Vector3(0, top, 0), Vector3(w * 0.85, 0.12, d * 0.85), WOOD)
			k.box(K.BOARDS, Vector3(0, top + 0.6, 0), Vector3(w * 0.68, 1.1, d * 0.68), WOOD)
			k.box(K.GLASS, Vector3(0, top + 1.5, 0), Vector3(w * 0.64, 0.7, d * 0.64), Color("#3a474c"))
			k.gable(K.SHEET, Rect2(-w * 0.36, -d * 0.36, w * 0.72, d * 0.72), top + 1.9, 0.7, 0.25, Color("#4f5654"), K.BOARDS, WOOD)
		"reeds":				# dry stalks out of the snow, some of them broken
			for i in int(w * d * 9.0):
				var at := Vector3(dice.randf_range(-w, w) * 0.5, 0, dice.randf_range(-d, d) * 0.5)
				var top := at + Vector3(dice.randf_range(-0.2, 0.2), h * dice.randf_range(0.55, 1.0), dice.randf_range(-0.2, 0.2))
				var of := Color("#8f8058").lerp(Color("#6e6346"), dice.randf())
				k.pole(K.PLAIN, at, top, 0.012, 0.008, of, 3)
				if i % 3 == 0:
					k.pole(K.PLAIN, top, top + Vector3(0, 0.16, 0), 0.026, 0.02, Color("#4a3826"), 4)
				elif i % 7 == 0:
					k.pole(K.PLAIN, top, top + Vector3(0.22, -0.3, 0.1), 0.008, 0.006, of, 3)
		"ice_hole":				# dark water in a rim of slush
			k.blob(K.PLAIN, Vector3(0, 0.0, 0), Vector3(w * 0.5, h, d * 0.5), Color("#aeb8bb"))
			k.pole(K.PLAIN, Vector3(0, h * 0.6, 0), Vector3(0, h + 0.012, 0), w * 0.3, w * 0.3, Color("#0b1114"), 12)
		"instruments":			# a white box with slats on four legs, and a mast with a wind vane beside it
			for x in [-0.3, 0.3]:
				for z in [-0.3, 0.3]:
					k.box(K.PLAIN, Vector3(x, h * 0.3, z), Vector3(0.06, h * 0.6, 0.06), Color("#c4c2ba"))
			for i in 6:
				k.box(K.PLAIN, Vector3(0, h * 0.62 + i * 0.1, 0), Vector3(0.74, 0.07, 0.74), Color("#cfcdc4") if i % 2 == 0 else Color("#8d8b84"))
			k.box(K.PLAIN, Vector3(0, h * 0.62 + 0.6, 0), Vector3(0.9, 0.05, 0.9), Color("#cfcdc4"))


func _wagon(k, w: float, d: float, h: float, lit: bool, dice: RandomNumberGenerator) -> void:
	var paint := Color("#3f5a48")
	k.box(K.PLAIN, Vector3(0, 0.75, 0), Vector3(w, 0.3, d * 0.86), Color("#2a2b2a"))
	for x in [-w * 0.36, w * 0.36]:
		k.box(K.PLAIN, Vector3(x, 0.45, 0), Vector3(3.0, 0.35, d * 0.7), Color("#242524"))
		for a in [-0.95, 0.95]:
			for z in [-0.78, 0.78]:
				k.pole(K.PLAIN, Vector3(x + a, 0.48, z - 0.06), Vector3(x + a, 0.48, z + 0.06), 0.42, 0.42, STEEL.darkened(0.3), 10)
	k.box(K.SHEET, Vector3(0, 0.9 + (h - 1.3) * 0.5, 0), Vector3(w, h - 1.3, d), paint)
	k.box(K.PLAIN, Vector3(0, h * 0.42, 0), Vector3(w + 0.01, 0.1, d + 0.02), Color("#b3a35e"))
	k.box(K.SHEET, Vector3(0, h - 0.28, 0), Vector3(w, 0.26, d * 0.9), Color("#565b59"))
	k.box(K.SHEET, Vector3(0, h - 0.08, 0), Vector3(w, 0.2, d * 0.62), Color("#565b59"))
	var n := int((w - 3.0) / 1.55)
	for i in n:
		var x := (i - (n - 1) * 0.5) * 1.55
		for s in [-1.0, 1.0]:
			k.box(K.GLOW if lit else K.GLASS, Vector3(x, h * 0.62, s * (d * 0.5 + 0.01)), Vector3(0.9, 0.75, 0.03),
				Color("#d8a65a").darkened(dice.randf_range(0.0, 0.35)) if lit else Color("#2f3a3e"))
	for x in [-w * 0.5 + 0.75, w * 0.5 - 0.75]:
		for s in [-1.0, 1.0]:
			k.box(K.PLAIN, Vector3(x, 0.95 + (h - 1.5) * 0.45, s * (d * 0.5 + 0.015)), Vector3(0.75, (h - 1.5) * 0.88, 0.03), paint.darkened(0.25))
			k.box(K.PLAIN, Vector3(x, 0.5, s * (d * 0.5 + 0.12)), Vector3(0.7, 0.06, 0.3), STEEL)
