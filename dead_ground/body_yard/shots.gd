extends Control
## Who shoots, from where and at whom, for a night without much sound: a flash at the muzzle, a round that can be followed
## with the eye, a line that stays for a moment, what it does where it ends, and a ring under whoever fired. Laid over the
## picture, so that it is as clear from high above, and the same in the Yard and inside of Defilade. All of it comes from
## the news (`shot`, `flash`), so it knows no more than the player's own person.
## Pale yellow: at the infected. Red: at a player or at a man of theirs. The red ones are thicker, too, for whoever can't
## tell the two colours apart.
##   shot(n, muzzle, to, under, mine)   flash(at)   frame(dt, camera, bottom)   lights()   wipe()
## All places are the world's (Vector3).

const LASTS := 0.75			# seconds the line and the ring take to go
const FLASHES := 0.13
const FAST := 170.0			# metres in a second. Slower than a real one, or nobody could follow it
const EVERY := 0.08			# seconds between the rounds of a burst
const MOST := 40
const OURS := Color("#ffe39a")
const FOES := Color("#ff5a36")
const DARK := Color("#0e1213")
const HEART := Color("#fffbea")
const BRIGHT := 4			# lights on the snow at a time

var _shots := []			# {from, to, under, foe, mine, hit, age, flies, only}
var _soft: GradientTexture2D
var _camera: Camera3D
var _times := 1.0
var _bottom := 0.0
var _n := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new()
	g.offsets = [0.0, 0.3, 1.0]
	g.colors = [Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.0)]
	_soft = GradientTexture2D.new()
	_soft.gradient = g
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)


## `n`: the news. `under`: the ground below the shooter. `mine`: one's own, which needs no ring.
func shot(n: Dictionary, muzzle: Vector3, to: Vector3, under: Vector3, mine := false) -> void:
	for k in clampi(int(n.get("n", 1)), 1, 6):
		var end := to
		if k > 0:
			var off := Vector2.from_angle(k * 2.4) * 0.35 * k
			end += Vector3(off.x, 0.0, off.y)
		_add({"from": muzzle, "to": end, "under": under, "foe": n.get("foe", false), "mine": mine, "hit": n.get("hit", false), "age": -EVERY * k,
			"flies": clampf(muzzle.distance_to(end) / FAST, 0.05, 0.3), "only": false})


## One that is only a flash somewhere out there.
func flash(at: Vector3) -> void:
	_add({"from": at, "to": at, "under": at, "foe": false, "mine": false, "hit": false, "age": 0.0, "flies": 0.0, "only": true})


func _add(s: Dictionary) -> void:
	_n += 1
	s.id = "flash_%d" % (_n % 1000)
	_shots.append(s)
	if _shots.size() > MOST:
		_shots.pop_front()


func wipe() -> void:
	_shots.clear()
	queue_redraw()


func frame(dt: float, camera: Camera3D, bottom := 0.0) -> void:
	var was := not _shots.is_empty()
	_camera = camera
	_bottom = bottom if bottom > 0.0 else size.y
	_times = clampf(size.y / 1080.0, 0.66, 2.0)
	for s in _shots:
		s.age += dt
	_shots = _shots.filter(func(s): return s.age < LASTS)
	if was:
		queue_redraw()


## The snow around a muzzle is bright for a moment, for night.gd. `kind` "flash" throws no shadows.
func lights() -> Array:
	var out := []
	for i in range(_shots.size() - 1, -1, -1):
		var s: Dictionary = _shots[i]
		if s.age >= 0.0 and s.age < FLASHES and out.size() < BRIGHT:
			out.append({"id": s.id, "kind": "flash", "at": Vector2(s.under.x, s.under.z), "look": 0.0, "power": 1.0 - s.age / FLASHES * 0.6})
	return out


func _on(p: Vector3) -> Vector2:
	return _camera.unproject_position(p)


func _draw() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	for s in _shots:
		if s.age < 0.0 or _camera.is_position_behind(s.from) or _camera.is_position_behind(s.to):
			continue
		var c: Color = FOES if s.foe else OURS
		var a := _on(s.from)
		var b := _on(s.to)
		var fades: float = 1.0 - s.age / LASTS
		if not s.only:
			if not s.mine:
				_ring(s.under, 0.75 + 0.5 * (1.0 - fades), c, fades)
			_streak(s, a, b, c, fades)
		_muzzle(s, a, b, c)


func _ring(at: Vector3, wide: float, c: Color, strong: float) -> void:
	var line := PackedVector2Array()
	for i in 33:
		var v := Vector2.from_angle(TAU * i / 32.0) * wide
		line.append(_on(at + Vector3(v.x, 0.1, v.y)))
	draw_polyline(line, Color(DARK, 0.45 * strong), 5.0 * _times, true)
	draw_polyline(line, Color(c, 0.95 * strong), 2.4 * _times, true)


func _streak(s: Dictionary, a: Vector2, b: Vector2, c: Color, fades: float) -> void:
	if a.distance_to(b) < 2.0:
		return
	var thick: float = (2.6 if s.foe else 1.7) * _times
	var head := clampf(s.age / s.flies, 0.0, 1.0)
	var on := a.lerp(b, head)
	draw_line(a, on, Color(DARK, 0.28 * fades), thick + 2.5 * _times, true)
	draw_line(a, on, Color(c, 0.7 * fades * fades), thick, true)
	if s.age < s.flies + 0.03:
		# the round itself, with a bright tail
		var tail := on.move_toward(a, maxf(a.distance_to(b) * 0.28, 26.0 * _times))
		draw_line(tail, on, Color(c, 0.55), thick * 3.4, true)
		draw_line(tail.lerp(on, 0.35), on, HEART, thick * 1.7, true)
		return
	var since: float = s.age - s.flies
	if since < 0.32:
		# where it ends: a burst if it hit somebody, a puff of snow if not
		var share := since / 0.32
		var wide := (9.0 + 13.0 * share) * _times
		if s.hit:
			for i in 6:
				var v := Vector2.from_angle(i * TAU / 6.0 + 0.4)
				draw_line(b + v * wide * (0.25 + 0.5 * share), b + v * wide, Color(DARK, 0.5 * (1.0 - share)), 4.4 * _times, true)
				draw_line(b + v * wide * (0.25 + 0.5 * share), b + v * wide, Color(c, 1.0 - share), 2.2 * _times, true)
		else:
			_glow(b, wide * 1.2, Color(0.86, 0.91, 0.96, 0.6 * (1.0 - share)))


func _muzzle(s: Dictionary, a: Vector2, b: Vector2, c: Color) -> void:
	if s.age > FLASHES * 1.6:
		return
	var strong := clampf(1.0 - (s.age - FLASHES * 0.5) / (FLASHES * 1.1), 0.0, 1.0)
	# as large as it is, and never too small to be seen from high above
	var metre := _on(s.from + _camera.global_basis.x).distance_to(a)
	var wide := maxf(metre * 0.8, 24.0 * _times)
	var all := Rect2(Vector2.ZERO, Vector2(size.x, _bottom)).grow(-14.0 * _times)
	if not all.has_point(a):
		# outside of the window: at its edge, on that side
		a = a.clamp(all.position, all.end)
		wide *= 0.8
	_glow(a, wide * 2.6, Color(c, 0.8 * strong))
	var way := (b - a).normalized() if b.distance_to(a) > 2.0 else Vector2.ZERO
	var tips := PackedVector2Array()
	var turn: float = way.angle() if way != Vector2.ZERO else 0.3
	for i in 16:
		var far: float = wide * (0.2 if i % 2 == 1 else [1.5, 0.55, 0.8, 0.4, 0.45, 0.4, 0.8, 0.55][i / 2] if way != Vector2.ZERO else 0.7)
		tips.append(a + Vector2.from_angle(turn + TAU * i / 16.0) * far * (0.6 + 0.4 * strong))
	draw_colored_polygon(tips, Color(c, strong))
	draw_circle(a, wide * 0.24, Color(HEART, strong), true, -1.0, true)


func _glow(at: Vector2, wide: float, c: Color) -> void:
	draw_texture_rect(_soft, Rect2(at - Vector2.ONE * wide, Vector2.ONE * wide * 2.0), false, c)
