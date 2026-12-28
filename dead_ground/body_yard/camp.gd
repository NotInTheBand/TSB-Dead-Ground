extends RefCounted
## What stands about at a post of soldiers: tents, wire, a generator. Like props.gd, around (0, 0, 0), as large as the scene says.

const CANVAS := Color("#5f6350")
const STEEL := Color("#7c8280")
const OILY := Color("#4a5248")
const MADE := ["tent", "wire", "wire_rolls", "generator", "railing", "hut", "mast", "lamp_post"]

var K	# kit.gd


func make(k, p: Dictionary, dice: RandomNumberGenerator) -> void:
	var w: float = p.size[0]
	var d: float = p.size[1]
	var h: float = p.height
	match p.kind:
		"tent":
			_tent(k, w, d, h, absi(hash(p.get("id", ""))))
		"wire":
			wire(k, w, h, dice)
		"wire_rolls":
			for i in maxi(1, int(w / 0.8)):
				_ring(k, Vector3(-w * 0.5 + 0.4 + i * 0.8, 0.4, dice.randf_range(-0.15, 0.15)), Vector3(cos(0.3 * i), 0, sin(0.3 * i)), 0.4, STEEL.darkened(0.15), 3)
		"generator":
			k.box(K.SHEET, Vector3(0, h * 0.55, 0), Vector3(w, h * 0.7, d), OILY)
			k.box(K.PLAIN, Vector3(0, h * 0.12, 0), Vector3(w * 0.9, h * 0.2, d * 0.8), Color("#25282a"))
			k.box(K.PLAIN, Vector3(0, h * 0.92, 0), Vector3(w * 1.02, 0.06, d * 1.03), OILY.darkened(0.25))
			for i in 5:
				k.box(K.PLAIN, Vector3(-w * 0.38 + i * 0.14, h * 0.55, d * 0.5 + 0.01), Vector3(0.05, h * 0.45, 0.03), Color("#1f2223"))
			k.pole(K.PLAIN, Vector3(w * 0.36, h * 0.9, -d * 0.2), Vector3(w * 0.36, h + 0.5, -d * 0.2), 0.05, 0.05, Color("#33312e"))
			k.box(K.GLOW, Vector3(w * 0.34, h * 0.7, d * 0.5 + 0.02), Vector3(0.1, 0.06, 0.02), Color("#d9a13f"))
		"mast":
			k.pole(K.PLAIN, Vector3.ZERO, Vector3(0, h, 0), 0.06, 0.03, STEEL.darkened(0.2))
			for i in 3:
				var a := TAU * i / 3.0 + 0.4
				k.pole(K.PLAIN, Vector3(cos(a), 0, sin(a)) * 1.5, Vector3(0, h * 0.7, 0), 0.012, 0.012, STEEL, 3)
			for y in [h * 0.82, h * 0.9]:
				k.box(K.PLAIN, Vector3(0, y, 0), Vector3(0.9, 0.03, 0.03), STEEL)
		"lamp_post":
			k.pole(K.PLAIN, Vector3.ZERO, Vector3(0, h, 0), 0.07, 0.05, Color("#5a4a37"))
			k.box(K.PLAIN, Vector3(0, h - 0.1, 0.3), Vector3(0.05, 0.05, 0.7), STEEL)
			k.box(K.PLAIN, Vector3(0, h - 0.18, 0.6), Vector3(0.34, 0.12, 0.34), OILY)
		"railing":
			for i in int(w / 2.0) + 1:
				k.pole(K.PLAIN, Vector3(-w * 0.5 + minf(i * 2.0, w), 0, 0), Vector3(-w * 0.5 + minf(i * 2.0, w), h, 0), 0.04, 0.04, STEEL)
			for y in [h, h * 0.55]:
				k.box(K.PLAIN, Vector3(0, y, 0), Vector3(w, 0.06, 0.06), STEEL)
		"hut":
			k.box(K.BOARDS, Vector3(0, h * 0.5, 0), Vector3(w, h, d), Color("#66583f"))
			k.box(K.GLASS, Vector3(0, h * 0.6, d * 0.5 + 0.01), Vector3(w * 0.55, h * 0.3, 0.03), Color("#3a474c"))
			k.box(K.SHEET, Vector3(0, h + 0.05, 0), Vector3(w + 0.4, 0.1, d + 0.4), Color("#4f5654"))


## Rows of rings between leaning posts. One sees through it, and so must whoever looks at the picture.
func wire(k, l: float, h: float, dice: RandomNumberGenerator) -> void:
	var c := STEEL
	var posts := maxi(2, int(l / 2.6) + 1)
	for i in posts:
		var x := lerpf(-l * 0.5 + 0.08, l * 0.5 - 0.08, float(i) / (posts - 1))
		k.pole(K.PLAIN, Vector3(x, 0, -0.32), Vector3(x + 0.03, h, 0.04), 0.035, 0.03, Color("#5a4a37"))
		k.pole(K.PLAIN, Vector3(x, 0, 0.32), Vector3(x, h, -0.04), 0.035, 0.03, Color("#5a4a37"))
	var r := h * 0.42
	var rings := maxi(3, int(l / 0.42))
	for i in rings:
		var x := -l * 0.5 + (i + 0.5) * l / rings
		_ring(k, Vector3(x, r + 0.02, dice.randf_range(-0.05, 0.05)), Vector3(1, 0, dice.randf_range(-0.7, 0.7)).normalized(), r, c, 1)
	for y in [h * 0.95, h * 0.5]:
		k.box(K.PLAIN, Vector3(0, y, 0), Vector3(l, 0.018, 0.018), c)


func _ring(k, middle: Vector3, along: Vector3, r: float, c: Color, times: int) -> void:
	var side := along.cross(Vector3.UP).normalized()
	const N := 9
	for t in times:
		var off := along * (t - (times - 1) * 0.5) * 0.12
		for i in N:
			var a := TAU * i / N
			var b := TAU * (i + 1) / N
			k.pole(K.PLAIN, middle + off + (side * cos(a) + Vector3.UP * sin(a)) * r, middle + off + (side * cos(b) + Vector3.UP * sin(b)) * r, 0.012, 0.012, c, 3)


func _tent(k, w: float, d: float, h: float, number: int) -> void:
	var dice := RandomNumberGenerator.new()		# its own, so that nothing else in the scene comes out differently
	dice.seed = number
	var low := h * 0.55
	k.box(K.CLOTH, Vector3(0, low * 0.5, 0), Vector3(w, low, d), CANVAS)
	var long := maxf(w, d) * 0.5
	var half := minf(w, d) * 0.5
	var u := Vector3(1, 0, 0) if w >= d else Vector3(0, 0, 1)
	var v := Vector3(0, 0, 1) if w >= d else Vector3(-1, 0, 0)
	var up := h - low - 0.1
	var own := dice.randf() * 400.0
	for s in [-1.0, 1.0]:
		# canvas sheds snow in broad strips, between the poles
		var slid := []
		for i in 2:
			slid.append([dice.randf_range(-0.85, 0.85) * long, dice.randf_range(0.35, 0.9), dice.randf_range(0.45, 0.95)])
		k.sheet(K.SNOWY_CLOTH, v * s * (half + 0.2) + Vector3(0, low - 0.05, 0), u * s, -v * s, half + 0.2, up + 0.05, long + 0.12, CANVAS.lightened(0.08), {"slid": slid, "bare": 0.3, "thick": 0.14, "seed": own})
		var end := [u * long * s - v * half + Vector3(0, low, 0), u * long * s + v * half + Vector3(0, low, 0), u * long * s + Vector3(0, low + up, 0)]
		if s > 0:
			end.reverse()
		k.face(K.CLOTH, end, CANVAS.darkened(0.1))
		for q in [[v * half * s - u * long, v * half * s + u * long, v * s], [u * long * s - v * half, u * long * s + v * half, u * s]]:
			var from := Vector2(q[0].x, q[0].z)
			var to := Vector2(q[1].x, q[1].z)
			if absf(q[2].dot(u)) > 0.5 and s > 0:		# the way in stays free
				k.bank(from, from.lerp(to, 0.3), Vector2(q[2].x, q[2].z), 0.5, 0.28)
				k.bank(from.lerp(to, 0.7), to, Vector2(q[2].x, q[2].z), 0.5, 0.28)
			else:
				k.bank(from, to, Vector2(q[2].x, q[2].z), 0.55, 0.34)
	# the pipe of its stove
	var pipe := u * long * 0.55 * (1.0 if own > 200.0 else -1.0) + v * half * 0.4
	k.pole(K.PLAIN, pipe + Vector3(0, low, 0), pipe + Vector3(0, h + 0.35, 0), 0.08, 0.08, Color("#2f2f2e"), 6)
	k.pole(K.PLAIN, pipe + Vector3(0, h + 0.4, 0), pipe + Vector3(0, h + 0.5, 0), 0.17, 0.03, Color("#3b3b39"), 6)
	# the flap, on the side of its narrow end
	var end := Vector3(w * 0.5 + 0.01, low * 0.5, 0) if w >= d else Vector3(0, low * 0.5, d * 0.5 + 0.01)
	k.box(K.CLOTH, end, Vector3(0.03, low * 0.95, 1.3) if w >= d else Vector3(1.3, low * 0.95, 0.03), Color("#2f332b"))
	for s in [-1, 1]:
		for i in 3:
			var x: float = lerpf(-w * 0.45, w * 0.45, i / 2.0)
			k.pole(K.PLAIN, Vector3(x, low, s * d * 0.5), Vector3(x, 0.02, s * (d * 0.5 + 0.8)), 0.012, 0.012, Color("#a39d88"), 3)
