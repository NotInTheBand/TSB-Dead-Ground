extends Node3D
## Builds a scene's data into something to look at. It adds nothing that is in the way: whoever walks, sees or shoots
## asks ground.gd, and that one only knows the data.

const THICK := 0.28			# of a house's wall
const SILL := 0.9
const LINTEL := 2.1
const LOW_CUT := 1.22			# how much of a house stays when it is opened
const PLASTERS := [Color("#9c8762"), Color("#768884"), Color("#8f8b79"), Color("#8f7764"), Color("#7f876c")]
const BRICKS := [Color("#6d4b3f"), Color("#735846"), Color("#614a43")]
const ROOFS := [Color("#7d4030"), Color("#6b4436"), Color("#5d6360"), Color("#70675c")]

var lib
var K
var houses := {}		# id: {rect, top, parts: [MeshInstance3D], cut, open, enter, roof}
var doors := {}			# id: {node, open, at, wide, swing, kind, now}
var lamps := {}			# house -> its lights
var _houses := []
var fires := []			# [light, strength, seed] that flicker
var goes := {}			# spot -> what stands there until somebody takes it
var props := {}			# id: node
var big := []			# what hides itself: {node, at, points, most, reach}

var beyond				# body_yard/beyond.gd: the land behind the last wall

var _dice := RandomNumberGenerator.new()
var _stuff


func setup(new_lib, scene: Dictionary, good: bool) -> void:
	lib = new_lib
	K = lib.of("body_yard/kit")
	_stuff = lib.of("body_yard/props").new()
	_stuff.K = K
	_stuff.camp = lib.of("body_yard/camp").new()
	_stuff.camp.K = K
	_dice.seed = hash(scene.id)
	_noise()
	beyond = lib.of("body_yard/beyond").new()
	beyond.make(self, scene, K, _stuff)
	_ground(scene)
	_houses = scene.get("buildings", [])
	for b in scene.get("buildings", []):
		_house(b, scene)
	_walls(scene)
	for d in scene.get("doors", []):
		_door(d)
	for p in scene.get("props", []):
		_prop(p, good)
	for x in scene.get("spots", []):
		if x.get("looks", "") == "spade":
			var k = K.new()
			# blade down, leaning against the wall, larger than it is so that it's found
			k.tool("spade", Transform3D(Basis(Vector3.BACK, 0.3) * Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * 1.8), Vector3(0, 0.8, 0)))
			var m = k.build(self, {"reach": 0.4, "snow": 0.7})
			m.position = Vector3(x.at[0], 0.03, x.at[1])
			goes[x.id] = m
	_trees(scene)


# ------------------------------------------------------------------ the ground

func _noise() -> void:
	# four soft noises of different size in one picture, used by all surfaces
	var all := []
	for i in 4:
		var n := FastNoiseLite.new()
		n.seed = 7 + i
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = [0.012, 0.02, 0.03, 0.05][i]
		n.fractal_octaves = 4
		all.append(n.get_seamless_image(256, 256))
	var im := Image.create_empty(256, 256, true, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			im.set_pixel(x, y, Color(all[0].get_pixel(x, y).r, all[1].get_pixel(x, y).r, all[2].get_pixel(x, y).r, all[3].get_pixel(x, y).r))
	im.generate_mipmaps()
	rubble = ImageTexture.create_from_image(im)
	RenderingServer.global_shader_parameter_set("rubble", rubble)

var rubble: ImageTexture


const KINDS := {
	"road": [0, Color("#4d4f4e")], "pavement": [1, Color("#686760")], "grass": [2, Color("#5c5c40")],
	"yard": [3, Color("#6a5f50")], "floor": [4, Color("#7a5f45")], "tiles": [5, Color("#6f6d63")], "waste": [6, Color("#4c4c3a")],
}


func _ground(scene: Dictionary) -> void:
	var s: Array = scene.size
	_plate("waste", [s[0] - 60.0, s[1] - 60.0, s[2] - s[0] + 120.0, s[3] - s[1] + 120.0], -0.02)
	var up := 0.0
	for g in scene.get("ground", []):
		_plate(g.kind, g.rect, up)
		up += 0.004
	for b in scene.get("buildings", []):
		if b.get("enter", false):
			_plate("tiles" if b.get("look", "") in ["official"] or b.id == "chemist" else ("yard" if b.get("look", "") == "shed" else "floor"), b.rect, 0.09, true)


func _plate(kind: String, r: Array, y: float, inside := false) -> void:
	var m := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(r[2], r[3])
	m.mesh = p
	m.position = Vector3(r[0] + r[2] * 0.5, y, r[1] + r[3] * 0.5)
	var paint := ShaderMaterial.new()
	paint.shader = load("res://dead_ground/body_yard/shaders/ground.gdshader")
	var how: Array = KINDS.get(kind, KINDS.yard)
	paint.set_shader_parameter("kind", how[0])
	paint.set_shader_parameter("tint", how[1])
	paint.set_shader_parameter("inside", inside)
	paint.set_shader_parameter("beyond", beyond.picture)
	paint.set_shader_parameter("beyond_area", Vector4(beyond.area.position.x, beyond.area.position.y, beyond.area.size.x, beyond.area.size.y))
	paint.set_shader_parameter("box", Vector4(r[0], r[1], r[2], r[3]))
	m.material_override = paint
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


# ------------------------------------------------------------------ houses

func _house(b: Dictionary, scene: Dictionary) -> void:
	var r := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
	var enter: bool = b.get("enter", false)
	var high: float = b.get("height", 6.0)
	var look: String = b.get("look", "plaster")
	var n: int = absi(hash(b.id))
	var pattern: int = K.BRICK if look == "brick" else (K.BOARDS if look == "shed" else K.PLASTER)
	var c: Color = BRICKS[n % BRICKS.size()] if look == "brick" else (Color("#7c7466") if look == "shed" else PLASTERS[n % PLASTERS.size()])
	if look == "official":
		c = Color("#988858")
		high = b.height
	var trim := Color("#918c7f") if look != "shed" else Color("#5b5145")
	var k = K.new()
	var ground_floor := 0.0
	if enter:
		ground_floor = 2.8
		_ground_floor(k, b, r, scene, pattern, c)
	else:
		# nobody ever gets in: a shell, dark inside when it is opened for the view
		k.wall(pattern, r.position, Vector2(r.end.x, r.position.y), 0, high, THICK, c, THICK * 0.5)
		k.wall(pattern, Vector2(r.position.x, r.end.y), r.end, 0, high, THICK, c, THICK * 0.5)
		k.wall(pattern, r.position, Vector2(r.position.x, r.end.y), 0, high, THICK, c, -THICK * 0.5)
		k.wall(pattern, Vector2(r.end.x, r.position.y), r.end, 0, high, THICK, c, -THICK * 0.5)
		k.box(K.PLAIN, Vector3(r.get_center().x, LOW_CUT - 0.1, r.get_center().y), Vector3(r.size.x - THICK, 0.05, r.size.y - THICK), Color("#1c1f21"))
	if enter:
		k.wall(pattern, r.position, Vector2(r.end.x, r.position.y), ground_floor, high, THICK, c, THICK * 0.5)
		k.wall(pattern, Vector2(r.position.x, r.end.y), r.end, ground_floor, high, THICK, c, THICK * 0.5)
		k.wall(pattern, r.position, Vector2(r.position.x, r.end.y), ground_floor, high, THICK, c, -THICK * 0.5)
		k.wall(pattern, Vector2(r.end.x, r.position.y), r.end, ground_floor, high, THICK, c, -THICK * 0.5)
	if look != "shed":
		# a base of stone, a band between the floors, one under the roof
		for band in [[0.0, 0.42, 0.1, c.darkened(0.45)], [2.95, 3.12, 0.08, trim], [high - 0.22, high, 0.16, trim]]:
			if enter and band[0] < 0.1:
				continue
			var o: float = band[2]
			var e := r.grow(o * 0.5)
			for w in [[e.position, Vector2(e.end.x, e.position.y)], [Vector2(e.position.x, e.end.y), e.end], [e.position, Vector2(e.position.x, e.end.y)], [Vector2(e.end.x, e.position.y), e.end]]:
				k.wall(K.PLASTER, w[0], w[1], band[0], band[1], THICK + o, band[3], (THICK + o) * 0.5)
	for w in scene.get("windows", []):
		if w.get("building", "") == b.id:
			_window(k, w, r, trim, enter)
	_blind_sides(k, b, r, scene, trim, high)
	var walls = k.build(self, {"reach": 0.42, "one_sided": 1.0, "snow": 0.95, "snow_from": 0.6 if enter else 0.05})
	# the roof is a thing of its own, because it is known as soon as the house was seen
	var t = K.new()
	var rise := 0.0
	var roof_colour: Color = ROOFS[(n / 7) % ROOFS.size()]
	var tiles: int = K.TILES if roof_colour.r > roof_colour.b * 1.35 else K.SHEET
	if look == "official":
		roof_colour = Color("#59625f")
		tiles = K.SHEET
	if look == "shed":
		roof_colour = Color("#6d6a62")
		tiles = K.SHEET
	rise = minf(r.size.x, r.size.y) * (0.16 if look == "shed" else 0.27)
	t.gable(tiles, r, high, rise, 0.45, roof_colour, pattern, c)
	for i in 1 + n % 2:
		var at := Vector3(r.position.x + r.size.x * (0.28 + 0.4 * i), high + rise * 0.72, r.position.y + r.size.y * (0.42 - 0.02 * i))
		t.box(K.BRICK, at + Vector3(0, 0.45, 0), Vector3(0.75, 1.7, 0.75), Color("#6f5146"))
		t.box(K.PLAIN, at + Vector3(0, 1.33, 0), Vector3(0.88, 0.1, 0.88), Color("#4b4a47"))
	var roof = t.build(self, {"reach": 0.5, "snow": 1.0})
	houses[b.id] = {"rect": r, "top": high + rise + 1.5, "parts": [walls, roof], "roof": roof, "cut": 1000.0, "open": 0.0, "enter": enter, "known": 0.0, "high": high}


func _ground_floor(k, b: Dictionary, r: Rect2, scene: Dictionary, pattern: int, c: Color) -> void:
	var grown := r.grow(0.1)
	for w in scene.walls:
		var a := _v(w.from)
		var e := _v(w.to)
		if not (w.kind in ["house", "inner"] and grown.has_point(a) and grown.has_point(e)) or w.height > 5.0:
			continue
		if w.kind == "inner":
			k.wall(K.PAPER, a, e, 0, w.height, 0.16, Color("#8a8468"))
		else:
			k.wall(pattern, a, e, 0, w.height, THICK, c, THICK * 0.5 if _is_corner(a, r) or _is_corner(e, r) else 0.0)
			# papered on the inside
			var into := (r.get_center() - (a + e) * 0.5)
			into = Vector2(signf(into.x), 0) if absf(a.x - e.x) < 0.01 else Vector2(0, signf(into.y))
			var off := into * (THICK * 0.5 + 0.02)
			k.wall(K.PAPER if b.get("look", "") != "shed" else K.BOARDS, a + off, e + off, 0.1, w.height, 0.03, Color("#8f8a70") if b.get("look", "") != "shed" else Color("#5e5345"))
	for w in scene.get("windows", []):
		if w.get("building", "") == b.id and int(w.get("floor", 0)) == 0 and not w.get("shut", false):
			k.wall(pattern, _v(w.from), _v(w.to), 0, 0.55 if _v(w.from).distance_to(_v(w.to)) > 3.0 else SILL, THICK, c)
			k.wall(pattern, _v(w.from), _v(w.to), LINTEL + 0.15, 2.8, THICK, c)
	for d in scene.get("doors", []):
		if grown.has_point(_v(d.from)) and grown.has_point(_v(d.to)):
			k.wall(pattern, _v(d.from), _v(d.to), 2.12 if d.kind != "gate" else 2.6, 2.8, THICK, c)
	if pattern != K.BOARDS:
		for i in 3:		# worn rugs, so that rooms aren't all the same
			var rooms: Array = b.get("rooms", [])
			if i < rooms.size():
				var q: Array = rooms[i].rect
				k.box(K.CLOTH, Vector3(q[0] + q[2] * 0.5, 0.1, q[1] + q[3] * 0.5), Vector3(minf(q[2] * 0.5, 3.2), 0.02, minf(q[3] * 0.4, 2.6)), [Color("#5c3f38"), Color("#4b5348"), Color("#5d5340")][i])


func _is_corner(p: Vector2, r: Rect2) -> bool:
	return (absf(p.x - r.position.x) < 0.05 or absf(p.x - r.end.x) < 0.05) and (absf(p.y - r.position.y) < 0.05 or absf(p.y - r.end.y) < 0.05)


func _window(k, w: Dictionary, r: Rect2, trim: Color, enter: bool) -> void:
	var a := _v(w.from)
	var b := _v(w.to)
	var m := (a + b) * 0.5
	var wide := a.distance_to(b)
	var upright := absf(a.x - b.x) < 0.01
	var out := Vector2(-1.0 if m.x < r.get_center().x else 1.0, 0) if upright else Vector2(0, -1.0 if m.y < r.get_center().y else 1.0)
	var up: bool = int(w.get("floor", 0)) == 1
	var through: bool = not w.get("shut", false)
	var low := (SILL if not up else 4.0)
	if through and wide > 3.0:
		low = 0.55
	var tall := (LINTEL + 0.15 - low) if through else 1.35
	if enter and up and houses.is_empty() and false:
		return
	_frame(k, m, out, wide, low, tall, trim, w.get("lamp", false), through)
	if w.get("lamp", false):
		var l := OmniLight3D.new()
		l.position = Vector3(m.x + out.x * 0.9, low + 0.7, m.y + out.y * 0.9)
		l.light_color = Color("#ffbd6e")
		l.omni_range = 9.0
		l.light_energy = 2.6
		l.omni_attenuation = 1.2
		add_child(l)


func _frame(k, m: Vector2, out: Vector2, wide: float, low: float, tall: float, trim: Color, lamp: bool, through: bool) -> void:
	var turn := Basis(Vector3.UP, atan2(out.x, out.y))
	var at := Vector3(m.x, low + tall * 0.5, m.y)
	var o := THICK * 0.5
	if not through:
		k.box(K.GLOW if lamp else K.GLASS, at + turn * Vector3(0, 0, o + 0.01), Vector3(wide, tall, 0.04), Color("#e9a955") if lamp else Color("#2a3438"), turn)
		if (absi(hash(m)) % 5) == 0 and not lamp:		# somebody nailed boards over it
			for i in 3:
				k.box(K.BOARDS, at + turn * Vector3(0, (i - 1) * tall * 0.3, o + 0.07), Vector3(wide * 1.15, 0.17, 0.04), Color("#6e5c47"), turn * Basis(Vector3.BACK, 0.06 * (i - 1)))
		elif (absi(hash(m)) % 3) == 0 and not lamp:		# curtains drawn
			k.box(K.CLOTH, at + turn * Vector3(-wide * 0.27, 0, o + 0.032), Vector3(wide * 0.42, tall * 0.96, 0.02), Color("#7f7a6a"), turn)
	for s in [-1, 1]:
		k.box(K.PLAIN, at + turn * Vector3(s * wide * 0.5, 0, o * 0.6), Vector3(0.09, tall + 0.1, THICK * 0.7 + 0.08), trim, turn)
		k.box(K.PLAIN, at + turn * Vector3(0, s * tall * 0.5, o * 0.6), Vector3(wide + 0.16, 0.09, THICK * 0.7 + (0.2 if s < 0 else 0.08)), trim, turn)
	if not through or wide < 3.0:
		k.box(K.PLAIN, at + turn * Vector3(0, 0, o + 0.03), Vector3(0.05, tall, 0.04), trim, turn)
		k.box(K.PLAIN, at + turn * Vector3(0, tall * 0.18, o + 0.03), Vector3(wide, 0.05, 0.04), trim, turn)


## The data only has windows where they matter, toward the street. The sides that one can see from above get blind ones.
func _blind_sides(k, b: Dictionary, r: Rect2, scene: Dictionary, trim: Color, high: float) -> void:
	if b.get("look", "") == "shed":
		return
	var first := 1 if b.get("enter", false) else 0
	var x := r.position.x + 1.6
	while x < r.end.x - 1.4:
		for f in range(first, 2):
			if 1.6 + f * 3.1 + 1.0 < high:
				_frame(k, Vector2(x, r.end.y), Vector2(0, 1), 1.1, SILL + f * 3.1, 1.35, trim, false, false)
		x += 3.4
	# steps and a painted door for houses nobody can enter
	if not b.get("enter", false):
		var west := r.get_center().x > 0.0
		var z := r.position.y + r.size.y * 0.5
		var clear := true
		for w in scene.get("windows", []):
			if w.get("building", "") == b.id and int(w.floor) == 0 and absf((w.from[1] + w.to[1]) * 0.5 - z) < 1.3:
				clear = false
		if not clear:
			z += 1.7
		var side := r.position.x if west else r.end.x
		var s := -1.0 if west else 1.0
		k.box(K.BOARDS, Vector3(side + s * (THICK * 0.5 + 0.02), 1.15, z), Vector3(0.06, 2.1, 1.05), [Color("#5a4636"), Color("#46544a"), Color("#4a4f5a")][absi(hash(b.id)) % 3])
		k.box(K.PLAIN, Vector3(side + s * (THICK * 0.5 + 0.02), 2.26, z), Vector3(0.14, 0.12, 1.3), trim)
		k.box(K.PLASTER, Vector3(side + s * 0.45, 0.08, z), Vector3(0.7, 0.16, 1.5), Color("#8a887f"))


# ------------------------------------------------------------------ walls, doors, things

func _walls(scene: Dictionary) -> void:
	var k = K.new()
	for w in scene.get("walls", []):
		var a := _v(w.from)
		var b := _v(w.to)
		var l := a.distance_to(b)
		if w.kind == "yard":
			var c := Color("#86786a") if hash(str(w.from)) % 2 == 0 else Color("#8b8779")
			k.wall(K.PLASTER, a, b, 0, w.height, 0.26, c, 0.13)
			k.wall(K.PLAIN, a, b, w.height, w.height + 0.09, 0.42, Color("#5f5d57"), 0.2)
			var n := int(l / 4.0)
			for i in range(1, n):
				var p := a.lerp(b, float(i) / n)
				k.box(K.PLASTER, Vector3(p.x, w.height * 0.5, p.y), Vector3(0.46, w.height + 0.02, 0.46), c.darkened(0.08))
		elif w.kind == "fence":
			var n := maxi(int(l / 0.16), 1)
			var along := (b - a) / l
			for i in n:
				if _dice.randf() < 0.06:
					continue
				var p := a.lerp(b, (i + 0.5) / n)
				k.box(K.CLOTH, Vector3(p.x, w.height * 0.48, p.y), Vector3(0.11, w.height * _dice.randf_range(0.88, 1.0), 0.03), Color("#695c4a").darkened(_dice.randf() * 0.25), Basis(Vector3.UP, -along.angle()))
			for y in [0.4, w.height - 0.35]:
				k.wall(K.PLAIN, a, b, y, y + 0.08, 0.06, Color("#51473a"))
	if not k.is_empty():
		k.build(self, {"reach": 0.42, "one_sided": 1.0, "snow": 1.0})


func _door(d: Dictionary) -> void:
	var a := _v(d.from)
	var b := _v(d.to)
	var wide := a.distance_to(b)
	var node := Node3D.new()
	node.position = Vector3(a.x, 0.0, a.y)
	node.rotation.y = -(b - a).angle()
	add_child(node)
	if not d.get("hides", true):
		_wire_door(d, node, a, b)
		return
	var gate: bool = d.get("kind", "door") == "gate"
	var leaves := []
	for i in (2 if gate else 1):
		var hinge := Node3D.new()
		hinge.position.x = wide * i
		hinge.rotation.y = PI * i
		node.add_child(hinge)
		var w := wide / (2.0 if gate else 1.0)
		var h := 2.5 if gate else 2.08
		var k = K.new()
		var c: Color = [Color("#5d6a5c"), Color("#6b4c38"), Color("#4e5b68")][absi(hash(d.id)) % 3] if not gate else Color("#64584a")
		k.box(K.BOARDS, Vector3(w * 0.5, h * 0.5 + 0.04, 0), Vector3(w - 0.04, h, 0.07), c)
		k.box(K.PLAIN, Vector3(w * 0.5, h * 0.8, 0), Vector3(w - 0.08, 0.1, 0.11), c.darkened(0.3))
		k.box(K.PLAIN, Vector3(w * 0.5, h * 0.2, 0), Vector3(w - 0.08, 0.1, 0.11), c.darkened(0.3))
		k.box(K.PLAIN, Vector3(w - 0.13, 1.02, 0), Vector3(0.12, 0.05, 0.2), Color("#a09a86"))
		if d.id == "no_7_front_door":		# "4 OUT, 1 IN": only that something is written there, the words are read from near
			for q in 5:
				k.box(K.PLAIN, Vector3(w * (0.25 + 0.11 * q), 1.55, 0.05), Vector3(0.05, 0.2, 0.02), Color("#cfccc0"))
		k.build(hinge, {"reach": 0.6})
		leaves.append(hinge)
	if d.get("kind", "") == "wedged":
		var c = K.new()
		_stuff.make(c, {"kind": "chair", "size": [0.45, 0.45]}, _dice)
		var chair = c.build(node, {"reach": 0.8})
		chair.position = Vector3(wide * 0.5, 0.05, -0.4)
		chair.rotation.x = -0.25
	doors[d.id] = {"leaves": leaves, "open": d.get("open", false), "now": 1.0 if d.get("open", false) else 0.0, "at": (a + b) * 0.5, "gate": gate, "a": a, "b": b}
	_swing(doors[d.id])


## Wire in a frame: a gate of it swings, and wire across a gap lies flat once it is broken.
func _wire_door(d: Dictionary, node: Node3D, a: Vector2, b: Vector2) -> void:
	var wide := a.distance_to(b)
	var gate: bool = d.get("kind", "") == "gate"
	var leaves := []
	for i in (2 if gate else 1):
		var hinge := Node3D.new()
		hinge.position.x = wide * i
		hinge.rotation.y = PI * i
		node.add_child(hinge)
		var k = K.new()
		var w := wide / (2.0 if gate else 1.0)
		_stuff.camp.wire(k, w - 0.1, 1.15, _dice)
		var m = k.build(hinge, {"reach": 0.6})
		m.position.x = w * 0.5
		leaves.append(hinge)
	doors[d.id] = {"leaves": leaves, "open": d.get("open", false), "now": 1.0 if d.get("open", false) else 0.0, "at": (a + b) * 0.5, "gate": gate, "flat": not gate, "a": a, "b": b}
	_swing(doors[d.id])


func _swing(d: Dictionary) -> void:
	if d.get("flat", false):
		d.leaves[0].scale.y = lerpf(1.0, 0.12, d.now)
		return
	var most := 1.75 if not d.gate else 1.6
	for i in d.leaves.size():
		var t: float = d.now
		var turned: float = -most * smoothstep(0.0, 1.0, t) * (-1.0 if i == 1 else 1.0)
		d.leaves[i].rotation.y = PI * i + turned


func door(id: String, open: bool, at_once := false) -> void:
	if doors.has(id):
		doors[id].open = open
		if at_once:
			doors[id].now = 1.0 if open else 0.0
			_swing(doors[id])


func _prop(p: Dictionary, good: bool) -> void:
	var k = K.new()
	var how: Dictionary = _stuff.make(k, p, _dice)
	if k.is_empty():
		return
	var size: Array = p.get("size", [1, 1])
	var flat: bool = p.get("height", 1.0) < 0.1
	var m = k.build(self, {"reach": 0.5 if not flat else 0.2, "snow": 0.0 if how.get("stove", false) or p.get("light", false) else 0.9, "snow_from": 0.25})
	var up := 0.0
	for b in houses.values():
		if b.enter and b.rect.has_point(_v(p.at)):
			up = 0.09
			K.put(m, "snow", 0.0)
	m.position = Vector3(p.at[0], up, p.at[1])
	m.rotation.y = -float(p.get("turn", 0.0))
	props[p.id] = m
	if p.get("blocks", "") == "both":
		# it hides itself: seen from one side, all of it counts as seen
		var h := Vector2(size[0], size[1]) * 0.5
		var round_it := []
		for c in [Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0)]:
			round_it.append(_v(p.at) + (c * (h + Vector2(0.06, 0.06))).rotated(float(p.get("turn", 0.0))))
		big.append({"node": m, "at": _v(p.at), "points": round_it, "most": h.length() * 2.0 + 0.3, "reach": 0.3})
	if how.get("stove", false) or p.get("light", false):
		var l := OmniLight3D.new()
		l.position = m.position + Vector3(0, 0.9, 0) + (m.basis * Vector3(0, 0, float(size[1]) * 0.5 + 0.35))
		l.light_color = Color("#ff9d4d")
		l.omni_range = 7.5
		l.light_energy = 2.4
		l.shadow_enabled = good
		add_child(l)
		fires.append([l, 2.4, _dice.randf() * 10.0])
		for b in _houses:
			if Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).has_point(_v(p.at)):
				lamps[b.id] = lamps.get(b.id, []) + [l]


## Whose lamps have gone out, as the view says it (`me.lamps_out`).
func put_out(houses: Array) -> void:
	for id in lamps:
		for l in lamps[id]:
			l.visible = not id in houses


## Bare trees behind the houses and in the gardens: only where nothing is planned, and only to look at.
func _trees(scene: Dictionary) -> void:
	var s: Array = scene.size
	var taken: Array[Rect2] = []
	for b in scene.get("buildings", []):
		taken.append(Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).grow(1.6))
	for g in scene.get("ground", []):
		if g.kind != "grass":
			taken.append(Rect2(g.rect[0], g.rect[1], g.rect[2], g.rect[3]).grow(0.8))
	var kinds := []
	for i in 4:
		var k = K.new()
		_stuff._tree(k, _dice, 6.0 + i)
		kinds.append(k.mesh())
	for i in 90:
		var at := Vector2(_dice.randf_range(s[0] - 8.0, s[2] + 8.0), _dice.randf_range(s[1] - 8.0, s[3] + 8.0))
		var free := true
		for t in taken:
			if t.has_point(at):
				free = false
		if free:
			var m := MeshInstance3D.new()
			m.mesh = kinds[i % 4]
			m.position = Vector3(at.x, 0, at.y)
			m.rotation.y = _dice.randf() * TAU
			m.scale = Vector3.ONE * _dice.randf_range(0.8, 1.2)
			K.put(m, "tint", Color.WHITE)
			K.put(m, "reach", 1.0)
			K.put(m, "snow", 0.8)
			add_child(m)
			taken.append(Rect2(at - Vector2(2, 2), Vector2(4, 4)))


# ------------------------------------------------------------------ while it runs

## Which houses have to be opened, so that nobody one follows is hidden: those they are in, and those that stand between
## them and the camera: `to_camera` is the way there on the ground, south as long as nobody turns it.
func open_for(people: Array, slope: float, to_camera := Vector2(0, 1)) -> void:
	var all := people.duplicate()
	for h in houses.values():		# the whole room one stands in has to be free, not only the person
		if h.enter and not people.is_empty() and h.rect.has_point(people[0]):
			var way: Vector2 = _through(h.rect, people[0], to_camera)
			all.append(people[0] + to_camera * maxf(way.y - 0.3, 0.0))
	for id in houses:
		var h: Dictionary = houses[id]
		var want := 0.0
		for p in all:
			if _hides(h, p, slope, to_camera):
				want = 1.0
				break
		h.want = want


func _hides(h: Dictionary, p: Vector2, slope: float, to_camera: Vector2) -> bool:
	if h.rect.has_point(p):
		return h.enter
	for beside in [0.0, -0.8, 0.8]:		# people are wide, and one wants to see a little around them
		var way := _through(h.rect, p + to_camera.orthogonal() * beside, to_camera)
		if way.y > way.x and way.x > -0.2 and 0.9 + way.x * slope < h.high + 0.6:
			return true
	return false


## Where a line from `p` goes into a box and out of it, in metres. The second is less than the first: it misses.
func _through(r: Rect2, p: Vector2, way: Vector2) -> Vector2:
	var into := -INF
	var out := INF
	for k in 2:
		if absf(way[k]) < 0.0001:
			if p[k] < r.position[k] or p[k] > r.end[k]:
				return Vector2(1, 0)
			continue
		var a := (r.position[k] - p[k]) / way[k]
		var b := (r.end[k] - p[k]) / way[k]
		into = maxf(into, minf(a, b))
		out = minf(out, maxf(a, b))
	return Vector2(into, out)


func frame(dt: float, time: float, sight) -> void:
	for h in houses.values():
		var want: float = h.get("want", 0.0)
		if h.open != want:
			h.open = move_toward(h.open, want, dt * 3.0)
			var cut := 1000.0
			if h.open > 0.0:
				cut = lerpf(h.top, LOW_CUT, 1.0 - pow(1.0 - h.open, 2.0))
			for p in h.parts:
				K.put(p, "cut", cut)
				p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if h.open < 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if sight != null and h.known < 1.0:
			if h.known > 0.0 or _was_seen(h.rect, sight):
				h.known = minf(h.known + dt * 2.0, 1.0)
				K.put(h.roof, "known_all", h.known)
	if sight != null:
		for b in big:
			var to := 0.3
			if sight.may_reach(Rect2(b.at, Vector2.ZERO).grow(6.0)):
				for p in b.points:
					if sight.has(p, 0.12):
						to = b.most
						break
			if b.reach != to:
				b.reach = move_toward(b.reach, to, dt * 14.0)
				K.put(b.node, "reach", b.reach)
	for d in doors.values():
		var to := 1.0 if d.open else 0.0
		if d.now != to:
			d.now = move_toward(d.now, to, dt * 3.2)
			_swing(d)
	for f in fires:
		f[0].light_energy = f[1] * (0.82 + 0.18 * sin(time * 7.0 + f[2]) * sin(time * 3.1 + f[2] * 2.0))


func _was_seen(r: Rect2, sight) -> bool:
	if sight.may_reach(r):
		for t in [0.08, 0.5, 0.92]:
			for p in [Vector2(r.position.x, lerpf(r.position.y, r.end.y, t)), Vector2(r.end.x, lerpf(r.position.y, r.end.y, t)),
					Vector2(lerpf(r.position.x, r.end.x, t), r.position.y), Vector2(lerpf(r.position.x, r.end.x, t), r.end.y)]:
				if sight.has(p, 0.4):
					return true
	return false


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
