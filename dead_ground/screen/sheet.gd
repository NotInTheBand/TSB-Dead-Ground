extends Control
## One piece of the screen: draws plates, bars and pictures itself and keeps one plain Label for each text. Everything is
## given in pixels of the window, as in the art team's layout. A part calls `begin`, says everything anew, and `done`.
## Texts are Labels, never anything that reads tags, because names come from strangers.

signal pressed(id: String, button: int)
signal let_go(id: String, button: int, at: Vector2)     # at: in the window
signal over(id: String)                                  # "" when the pointer has left

var look
var labels := {}              # id -> Label, also for the tests
var spots := {}               # id -> Rect2 in the window: what can be pressed or has a window of its own
var solid: Array[Rect2] = []  # plates: they keep the mouse from the ground
var hovered := ""
var _do := []
var _old := {}
var _at := Vector2.ZERO
var _held := ""


func _init() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	mouse_exited.connect(_left)


func begin(where: Rect2) -> void:
	_at = where.position
	if position != where.position:
		position = where.position
	if size != where.size:
		size = where.size
	_do.clear()
	spots.clear()
	solid.clear()
	_old = labels.duplicate()


func done() -> void:
	for id in _old:
		(_old[id] as Label).visible = false
	_old = {}
	visible = true
	queue_redraw()
	if hovered != "" and not spots.has(hovered):
		_hover("")


func close() -> void:
	if visible:
		visible = false
		_hover("")
		_held = ""


## The same piece at another place, without saying everything anew.
func move_to(at: Vector2) -> void:
	var by := at - _at
	if by == Vector2.ZERO:
		return
	_at = at
	position = at
	for id in spots:
		spots[id].position += by
	for i in solid.size():
		solid[i].position += by


func covers(at: Vector2) -> bool:
	if visible:
		for r in solid:
			if r.size.x > 0.0 and r.size.y > 0.0 and r.has_point(at):
				return true
	return false


func _has_point(p: Vector2) -> bool:
	return covers(p + _at)


# ---------- what a part can say

func plate(x: float, y: float, w: float, h: float, fill_with: Color, edge: Color, o := {}) -> void:
	var r := Rect2(x, y, w, h)
	var cut: int = o.get("cut", look.m.cut)
	var which: String = o.get("which", "tr")
	var line: int = o.get("line", 2) * look.m.one
	if not o.get("open", false):
		solid.append(r)
	r.position -= _at
	if fill_with.r == look.CARD.r or fill_with.r == look.LAM.r or fill_with.a < 1.0 and fill_with.r == look.INK.r:
		_paper(r, fill_with, edge, line, o)
		return
	_do.append([0, look.box(fill_with, edge, line, cut, which), r])
	if o.has("tile"):
		var t = look.tile(o.tile)
		if t != null:
			_do.append([1, _corners(r.grow(-line), cut, which), t])
	if o.has("lit"):
		_do.append([2, Rect2(r.position + Vector2((cut if which.contains("tl") else 0) + line + 1, line), Vector2(r.size.x - 2 * line - 2 - (cut if which.contains("tl") else 0) - (cut if which.contains("tr") else 0), look.m.one)), o.lit])


## A piece of dark paper, as everything on the street is written on. Only an edge that says something is drawn.
func _paper(r: Rect2, fill_with: Color, edge: Color, line: int, o: Dictionary) -> void:
	var deep: float = clampf(r.size.y * 0.09, 2.0, 7.0) * look.m.one
	for i in 3:
		_do.append([2, r.grow(deep * i / 3.0), Color(0, 0, 0, 0.15)])
	var t: Texture2D = look.paint("grounds/paper_dark")
	var off := minf(3.0, r.size.y * 0.03)
	var points := PackedVector2Array([r.position + Vector2(off, 0), Vector2(r.end.x, r.position.y + off * 0.6), r.end - Vector2(off, 0), Vector2(r.position.x, r.end.y - off * 0.8)])
	var uv := PackedVector2Array()
	for q in points:
		uv.append((q + _at) / (512.0 * maxf(1.0, look.m.H / 1080.0)))
	var c := Color.WHITE if fill_with.r != look.LAM.r else Color(0.9, 0.9, 0.9)
	_do.append([7, Transform2D.IDENTITY, ["ground", points, PackedColorArray([c, c, c, c]), uv, t]])
	if edge in [look.CAN, look.DOWN, look.GOAL]:
		_do.append([3, r, edge, line])


static func _corners(r: Rect2, cut: int, which: String) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	var tl := cut if which.contains("tl") else 0
	var tr := cut if which.contains("tr") else 0
	var br := cut if which.contains("br") else 0
	var bl := cut if which.contains("bl") else 0
	var all := PackedVector2Array()
	for p in [Vector2(a.x + tl, a.y), Vector2(b.x - tr, a.y), Vector2(b.x, a.y + tr), Vector2(b.x, b.y - br), Vector2(b.x - br, b.y),
			Vector2(a.x + bl, b.y), Vector2(a.x, b.y - bl), Vector2(a.x, a.y + tl)]:
		if all.is_empty() or not all[-1].is_equal_approx(p):
			all.append(p)
	if all[0].is_equal_approx(all[-1]):
		all.remove_at(all.size() - 1)
	return all


func block(x: float, y: float, w: float, h: float, c: Color) -> void:
	_do.append([2, Rect2(Vector2(x, y) - _at, Vector2(w, h)), c])


func frame(x: float, y: float, w: float, h: float, c: Color, line := 2) -> void:
	_do.append([3, Rect2(Vector2(x, y) - _at, Vector2(w, h)), c, line * look.m.one])


## A sign or thing, drawn into a square. `art` without its ending.
func icon(art: String, x: float, y: float, s: float, c := Color.WHITE, units := 24.0) -> void:
	var t = look.picture(art, s / units)
	if t != null:
		_do.append([4, t, Rect2(Vector2(x, y) - _at, Vector2(s, s)), Rect2(Vector2.ZERO, t.get_size()), c])


## A part of a drawing, as large as it fits, at the left or right edge of its place. Returns the width it took.
func picture(art: String, part: Rect2, x: float, y: float, w: float, h: float, o := {}) -> float:
	var times: float = maxf(w / part.size.x, h / part.size.y) if o.get("full", false) else minf(w / part.size.x, h / part.size.y)
	var t = look.picture(art, times, o.get("how", ""))
	var took := Vector2(w, h) if o.get("full", false) else part.size * times
	if t != null:
		var from := part.position * times
		if o.get("full", false):
			from.x += (part.size.x * times - w) / 2.0
		var to := Vector2(x, y)
		if o.get("right", false):
			to.x += w - took.x
		if o.get("middle", false):
			to.y += roundf((h - took.y) / 2.0)
		_do.append([4, t, Rect2(to - _at, took), Rect2(from, took), Color(1, 1, 1, o.get("alpha", 1.0))])
	return took.x


## A painted face, one pixel of it for each of the screen.
func face(who: String, x: float, y: float, w: int, h: int, how := "") -> void:
	var t = look.face(who, w, h, how)
	if t != null:
		_do.append([4, t, Rect2(Vector2(x, y) - _at, Vector2(w, h)), Rect2(0, 0, w, h), Color.WHITE])


func photo(t: Texture2D, x: float, y: float, side: int) -> void:
	_do.append([4, t, Rect2(Vector2(x, y) - _at, Vector2(side, side)), Rect2(0, 0, side, side), Color.WHITE])


## The steps of a trait. Gives back how wide they are.
func steps(x: float, y: float, w: int, h: int, n: int, most := 4) -> int:
	for i in most:
		block(x + i * (w + look.m.one), y, w, h, look.TEXT if i < n else look.STEP_OFF)
	return most * w + (most - 1) * look.m.one


func bar(x: float, y: float, w: float, h: float, part: float, c: Color, marks := true) -> void:
	block(x - 1, y - 1, w + 2, h + 2, look.INK)
	block(x, y, w, h, look.HEALTH_OFF)
	block(x, y, roundf(w * clampf(part, 0.0, 1.0)), h, c)
	if marks and h >= 10:
		for k in 3:
			block(x + roundf(w * 0.25 * (k + 1)) - 1, y, 2, h, look.CARD)


## One line in its place: "..." if it is too long. o: bold, c, a ("left", "center", "right"), tip (whole text in a window).
func text(id: String, x: float, y: float, w: float, h: float, s: String, letters: int, o := {}) -> Label:
	return _label(id, x, y, w, h, s, letters, o, false)


## Several lines. Gives back how high they are.
func lines(id: String, x: float, y: float, w: float, s: String, letters: int, o := {}) -> int:
	var f: Font = look.bold if o.get("bold", false) else look.normal
	var h := ceili(f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w - 2.0, letters, o.get("most", -1), look.WRAP).y)
	# a Label counts its lines a little higher and leaves out one that doesn't fit by half a pixel
	var l := _label(id, x, y, w, h, s, letters, o, true)
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.size.y = h + 2 + 2 * ceili(h / f.get_height(letters))
	return h


func _label(id: String, x: float, y: float, w: float, h: float, s: String, letters: int, o: Dictionary, many: bool) -> Label:
	var l: Label = labels.get(id)
	if l == null:
		l = Label.new()
		l.name = id.replace(".", "_").replace("/", "_").replace(":", "_").replace("@", "_").replace("%", "_").replace("\"", "_")
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("line_spacing", 0)
		l.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_child(l)
		labels[id] = l
	_old.erase(id)
	var thick: bool = o.get("bold", false)
	var c: Color = o.get("c", look.TEXT)
	var how := [letters, thick, c]
	if l.get_meta("how", []) != how:
		l.set_meta("how", how)
		l.add_theme_font_override("font", look.bold if thick else look.normal)
		l.add_theme_font_size_override("font_size", letters)
		l.add_theme_color_override("font_color", c)
	if l.text != s:
		l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if many else TextServer.AUTOWRAP_OFF
	l.max_lines_visible = o.get("most", -1)
	l.horizontal_alignment = {"left": HORIZONTAL_ALIGNMENT_LEFT, "center": HORIZONTAL_ALIGNMENT_CENTER, "right": HORIZONTAL_ALIGNMENT_RIGHT}[o.get("a", "left")]
	# A Label is never lower than its letters. So one that is higher than its place goes up by half of that.
	var need := maxf(h, ceilf((look.bold if thick else look.normal).get_height(letters)))
	l.position = Vector2(x, y - floorf((need - h) / 2.0)) - _at
	l.size = Vector2(maxf(w, 1.0), need)
	l.rotation = 0.0
	l.visible = true
	return l


## Whatever screen/kit.gd draws: [what, ...], in the window, turned and moved by `t`.
func add(d: Array, t := Transform2D.IDENTITY) -> void:
	_do.append([7, t.translated(-_at), d])


## The little cap with a key's name. Gives back its width.
func key(id: String, x: float, y: float, s: String, o := {}) -> int:
	var h: int = look.lh(look.m.key)
	var w: int = maxi(h, look.wide(s, look.m.key, true) + 8)
	if o.get("measure", false):
		return w
	plate(x, y, w, h, o.get("fill", look.INK), o.get("edge", look.CELL_EDGE), {"line": 1, "cut": 3, "open": true})
	text(id, x, y, w, h, s, look.m.key, {"bold": true, "a": "center", "c": o.get("c", look.TEXT)})
	return w


## On or off: a filled box with "on", an empty one with "off". `r` is its right edge. Gives back how wide it is.
func onoff(id: String, r: float, y: float, h: float, on: bool, letters: int, c: Color) -> int:
	var yes: String = look.say("hints.on")
	var no: String = look.say("hints.off")
	var w: int = maxi(look.wide(yes, letters, true), look.wide(no, letters, true)) + 10
	var high: int = mini(int(h), look.lh(letters) + 2)
	y += roundi((h - high) / 2.0)
	plate(r - w, y, w, high, c if on else look.INK, c if on else look.OLD_BAR, {"line": 1, "cut": 3, "open": true})
	text(id, r - w, y, w, high, yes if on else no, letters, {"bold": true, "a": "center", "c": look.INK if on else look.SOFT})
	return w


## Four corners round a face: the camera follows this one.
func corners(x: float, y: float, w: float, h: float, times := 1.0) -> void:
	var side := roundf(minf(w, h) * 0.24)
	var d := 3.0 * times
	var a := Vector2(x + d, y + d) - _at
	var b := Vector2(x + w - d, y + h - d) - _at
	for q in [[a, 1, 1], [Vector2(b.x, a.y), -1, 1], [b, -1, -1], [Vector2(a.x, b.y), 1, -1]]:
		_do.append([5, PackedVector2Array([q[0] + Vector2(0, side * q[2]), q[0], q[0] + Vector2(side * q[1], 0)]), times])


func shape(points: Array, c: Color) -> void:
	_do.append([6, PackedVector2Array(points.map(func(q: Vector2) -> Vector2: return q - _at)), c])


func spot(id: String, x: float, y: float, w: float, h: float) -> void:
	spots[id] = Rect2(x, y, w, h)


func _draw() -> void:
	for d in _do:
		match d[0]:
			0: draw_style_box(d[1], d[2])
			1:
				var uv := PackedVector2Array()
				var t: Texture2D = d[2]
				for p in d[1]:
					uv.append((p - d[1][0]) / t.get_size())
				draw_colored_polygon(d[1], Color.WHITE, uv, t)
			2: draw_rect(d[1], d[2])
			3: draw_rect((d[1] as Rect2).grow(-d[3] / 2.0), d[2], false, d[3])
			4: draw_texture_rect_region(d[1], d[2], d[3], d[4])
			5:
				# square ends, also at the bend, like the art team's
				for k in [[look.RING_DARK, 6.0 * d[2], 0.9], [look.RING, 2.6 * d[2], 1.0]]:
					var half := Vector2(k[1], k[1]) / 2.0
					draw_rect(Rect2(d[1][0], Vector2.ZERO).expand(d[1][1]).grow_individual(half.x, half.y, half.x, half.y), Color(k[0], k[2]))
					draw_rect(Rect2(d[1][2], Vector2.ZERO).expand(d[1][1]).grow_individual(half.x, half.y, half.x, half.y), Color(k[0], k[2]))
			6: draw_colored_polygon(d[1], d[2])
			7: _kit(d[1], d[2])


func _kit(t: Transform2D, d: Array) -> void:
	draw_set_transform_matrix(t)
	match d[0]:
		"ground": draw_polygon(d[1], d[2], d[3], d[4])
		"picture": draw_texture_rect(d[1], d[2], false, d[3])
		"line": draw_polyline(d[1], d[2], d[3], true)
		"thread": draw_multiline(d[1], d[2], d[3])
		"box": draw_style_box(d[1], d[2])
		"dot":
			if d[4] > 0.0:
				draw_arc(d[1], d[2], 0.0, TAU, 28, d[3], d[4], true)
			else:
				draw_circle(d[1], d[2], d[3], true, -1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# ---------- the mouse

func spot_at(at: Vector2) -> String:
	var got := ""
	for id in spots:                # the last one lies on top
		if spots[id].has_point(at):
			got = id
	return got


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover(spot_at(event.position + _at) if covers(event.position + _at) else "")
	elif event is InputEventMouseButton:
		if event.pressed:
			var id := spot_at(event.position + _at)
			if event.button_index == MOUSE_BUTTON_LEFT:
				_held = id
			if id != "":
				pressed.emit(id, event.button_index)
		elif event.button_index == MOUSE_BUTTON_LEFT and _held != "":
			var id := _held
			_held = ""
			let_go.emit(id, event.button_index, event.position + _at)
	accept_event()


func _left() -> void:
	_hover("")


func _hover(id: String) -> void:
	if id != hovered:
		hovered = id
		over.emit(id)
