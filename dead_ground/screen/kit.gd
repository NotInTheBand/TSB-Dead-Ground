extends RefCounted
## Draws "Kit and papers": cloth, wood, paper, photos, labels, pencil. A window says what lies where, on a table of 1920 by
## 1080 that stands in the middle of the lower edge, and this turns it into the window's own pixels. What it draws goes onto a
## sheet (screen/sheet.gd), so spots, hovering and labels work as everywhere.
## Letters are never under 14 pixels. Larger text (up to 150 %) grows only as far as its place has room.

var s                       # screen.gd
var p                       # the sheet it draws on
var u := 1.0                # pixels for one unit of the table
var left := 0.0             # the table's corner in the window
var up := 0.0
var grown := 1.0             # how much larger the letters are asked to be than their place already is
var _t := Transform2D.IDENTITY


func _init(screen) -> void:
	s = screen


## Before everything else. The sheet covers the whole window; only what is `solid` keeps the mouse from the ground.
## `one`: pixels for one unit, for the bar and the papers on the street (screen.gd, `b`). They begin at the window's left edge.
func begin(sheet, one := 0.0) -> void:
	p = sheet
	var w := Vector2(s.look.m.w, s.look.m.H)
	u = minf(w.x / 1920.0, w.y / 1080.0)
	grown = s.larger()
	left = (w.x - 1920.0 * u) / 2.0
	if one > 0.0:
		grown = maxf(1.0, grown * u / one)
		u = one
		left = 0.0
	up = w.y - 1080.0 * u
	_t = Transform2D.IDENTITY
	p.begin(Rect2(Vector2.ZERO, w))


func done() -> void:
	p.done()


## From the table into the window, without turning.
func at(x: float, y: float) -> Vector2:
	return Vector2(left + x * u, up + y * u)


## The window's own edges on the table: wider windows show more of the cloth.
func west() -> float:
	return -left / u


func east() -> float:
	return (s.look.m.w - left) / u


func north() -> float:
	return -up / u


## Everything after this lies turned by so many degrees round a point. turn(0) ends it.
func turn(degrees: float, x := 0.0, y := 0.0) -> void:
	var c := at(x, y)
	_t = Transform2D.IDENTITY if degrees == 0.0 else Transform2D(deg_to_rad(degrees), Vector2.ZERO).translated(c) * Transform2D(0.0, -c)


func _rect(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(at(x, y), Vector2(w, h) * u)


## What the mouse meets, turned things by their outer box.
func spot(id: String, x: float, y: float, w: float, h: float) -> void:
	var r := _t * _rect(x, y, w, h)
	p.spot(id, r.position.x, r.position.y, r.size.x, r.size.y)
	p.solid.append(r)


func solid(x: float, y: float, w: float, h: float) -> void:
	p.solid.append(_t * _rect(x, y, w, h))


# ---------- letters

## So many pixels for letters of this size on the table. `room`: how high its place is, for larger text.
func px(size: float, room := 0.0) -> int:
	var least := maxf(14.0, size * u)
	var want: float = least * grown
	if room > 0.0:
		want = clampf(want, least, maxf(least, room * u / 1.24))
	return roundi(want)


func font(o: Dictionary) -> Font:
	return s.look.hand if o.get("hand", false) else s.look.bold if o.get("bold", false) else s.look.normal


func wide(said: String, size: int, o := {}) -> float:
	if o.get("hand", false):
		return (s.look.hand as Font).get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / u + 2.0
	return s.look.wide(said, size, o.get("bold", false)) / u


## One line, or several with `lines`. o: bold, hand, c, a, lines (at most so many), edge (a dark edge, for cloth and wood).
## Letters get smaller, down to their smallest size, before anything is cut off.
func text(id: String, x: float, y: float, w: float, h: float, said: String, size := 20.0, o := {}) -> void:
	var many: int = o.get("lines", 1)
	var n := px(size, h / many)
	var least := roundi(maxf(14.0, size * u))
	var f := font(o)
	while n > least:
		if many < 2 and f.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x <= w * u:
			break
		if many > 1 and f.get_multiline_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, w * u - 2.0, n, -1, s.look.WRAP).y <= h * u:
			break
		n -= 1
	var pos := at(x, y)
	var how := {"bold": o.get("bold", false), "c": o.get("c", s.look.ON_PAPER), "a": o.get("a", "left")}
	var l: Label
	if many > 1:
		p.lines(id, pos.x, pos.y, w * u, said, n, how.merged({"most": many}))
		l = p.labels[id]
	else:
		l = p.text(id, pos.x, pos.y, w * u, h * u, said, n, how)
	var hand: bool = o.get("hand", false)
	if l.get_meta("hand", false) != hand or hand:
		l.set_meta("hand", hand)
		l.set_meta("how", [])
		l.add_theme_font_override("font", f)
	var edge := roundi(3.0 * u) if o.get("edge", false) else 0
	if l.get_meta("edge", 0) != edge:
		l.set_meta("edge", edge)
		l.add_theme_constant_override("outline_size", edge)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	if _t != Transform2D.IDENTITY:
		l.position = _t * (l.position + p._at) - p._at
		l.rotation = _t.get_rotation()


## Pieces of one line behind each other: [[text, bold, colour], ...]. Gives back how wide they are.
func parts(id: String, x: float, y: float, h: float, list: Array, size := 20.0, o := {}) -> float:
	var n := px(size, h)
	var most: float = o.get("most", 0.0)
	while most > 0.0 and n > roundi(maxf(14.0, size * u)) and _parts_wide(list, n) > most:
		n -= 1
	var from := x
	for i in list.size():
		var q: Array = list[i]
		var w := wide(q[0], n, {"bold": q[1]}) + 2.0
		if most > 0.0:
			w = minf(w, from + most - x)
		if w <= 0.0:
			break
		var pos := at(x, y)
		var how: Dictionary = o.merged({"bold": q[1]}, true)
		if q.size() > 2:
			how.c = q[2]
		# the size is settled here, so the box is as wide as the letters
		_plain("%s.%d" % [id, i] if i > 0 else id, pos, w * u, h * u, q[0], n, how)
		x += w + 0.36 * n / u
	return x - from - (0.36 * n / u if not list.is_empty() else 0.0)


func _parts_wide(list: Array, n: int) -> float:
	var w := 0.0
	for q in list:
		w += wide(q[0], n, {"bold": q[1]}) + 2.0 + 0.36 * n / u
	return w - 0.36 * n / u


func _plain(id: String, pos: Vector2, w: float, h: float, said: String, n: int, o: Dictionary) -> void:
	var l: Label = p.text(id, pos.x, pos.y, w, h, said, n, {"bold": o.get("bold", false), "c": o.get("c", s.look.ON_PAPER), "a": o.get("a", "left")})
	var edge := roundi(3.0 * u) if o.get("edge", false) else 0
	if l.get_meta("edge", 0) != edge:
		l.set_meta("edge", edge)
		l.add_theme_constant_override("outline_size", edge)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	if _t != Transform2D.IDENTITY:
		l.position = _t * (l.position + p._at) - p._at
		l.rotation = _t.get_rotation()


# ---------- grounds

## A piece of cloth, wood or paper. o: size (how large the picture lies, 512), dark (1 as painted), low (how dark its lower edge
## is), wave (height of its uneven upper edge), slack (how far each corner is off, as if cut by hand), round (corners),
## shadow (how far), shape (points of its own, on the table), open (the mouse goes through).
func ground(what: String, x: float, y: float, w: float, h: float, o := {}) -> void:
	var t: Texture2D = s.look.paint("grounds/" + what)
	var points := PackedVector2Array()
	if o.has("shape"):
		for q in o.shape:
			points.append(at(q.x, q.y))
	else:
		var off: float = o.get("slack", 0.0)
		var wave: float = o.get("wave", 0.0)
		var r: float = o.get("round", 0.0)
		if wave > 0.0:
			var n := maxi(8, roundi(w / 40.0))
			for i in n + 1:
				var q := x + w * i / n
				points.append(at(q, y + wave * (sin(q * 0.0071) + 0.6 * sin(q * 0.019 + 1.3) + 0.3 * sin(q * 0.047 + 0.4)) / 1.9))
			points.append(at(x + w, y + h))
			points.append(at(x, y + h))
		elif r > 0.0:
			for c in 4:
				var mid: Vector2 = [Vector2(x + r, y + r), Vector2(x + w - r, y + r), Vector2(x + w - r, y + h - r), Vector2(x + r, y + h - r)][c]
				for i in 6:
					var a := PI + PI / 2.0 * (c + i / 5.0)
					points.append(at(mid.x + cos(a) * r, mid.y + sin(a) * r))
		else:
			points = PackedVector2Array([at(x + off, y), at(x + w, y + off * 0.6), at(x + w - off, y + h), at(x, y + h - off * 0.8)])
	var deep: float = o.get("shadow", 6.0)
	if deep > 0.0:
		_shadow(points, deep * u)
	var uv := PackedVector2Array()
	var colours := PackedColorArray()
	var one: float = o.get("size", 512.0) * u
	var size := Vector2(one, one * (t.get_height() / float(t.get_width()) if t != null else 1.0))
	var dark: float = o.get("dark", 1.0)
	var low: float = o.get("low", dark)
	var tint: Color = o.get("tint", Color.WHITE)
	var top := points[0].y
	var end := points[0].y
	for q in points:
		top = minf(top, q.y)
		end = maxf(end, q.y)
	for q in points:
		uv.append((q - at(0, 0)) / size)
		var d := lerpf(dark, low, (q.y - top) / maxf(1.0, end - top))
		colours.append(Color(tint.r * d, tint.g * d, tint.b * d) if t != null else Color(0.3, 0.3, 0.26) * d)
	p.add(["ground", points, colours, uv, t], _t)
	if not o.get("open", false):
		solid(x, y, w, h)


## Some thin layers under it, so that its edge is soft.
func _shadow(points: PackedVector2Array, deep: float) -> void:
	for i in 7:
		var grown := Geometry2D.offset_polygon(points, deep * (0.1 + 0.2 * i), Geometry2D.JOIN_ROUND)
		if grown.is_empty():
			return
		var all := PackedVector2Array()
		for q in grown[0]:
			all.append(q + Vector2(0, deep * 0.5))
		p.add(["ground", all, PackedColorArray([Color(0, 0, 0, 0.085)]), PackedVector2Array(), null], _t)


func paper(x: float, y: float, w: float, h: float, o := {}) -> void:
	ground("paper", x, y, w, h, {"size": 1024.0, "slack": 3.0, "shadow": 8.0}.merged(o, true))


## A table of boards from this height down.
func wood(y: float) -> void:
	ground("wood", west(), y, east() - west(), 1090 - y, {"size": 1100.0, "shadow": 10.0, "low": 0.72})
	patch(west(), y, east() - west(), 3, Color(1, 0.93, 0.8, 0.16))


## The friends' plates stand at the left edge: whatever lies up there goes beside them.
func beside(x: float) -> float:
	return maxf(x, west() + s.friends.reach() / u + 14) if not s.look.list(s.view, "friends").is_empty() else x


## The grey card of a service book.
func card(x: float, y: float, w: float, h: float, o := {}) -> void:
	ground("card_grey", x, y, w, h, {"slack": 2.0, "shadow": 8.0}.merged(o, true))


## Olive cloth with a seam: pockets, backpack.
func pouch(x: float, y: float, w: float, h: float, o := {}) -> void:
	ground("cloth_olive", x, y, w, h, {"slack": 3.0, "shadow": 6.0, "dark": 0.8, "low": 0.7}.merged(o, true))
	if o.get("seam", true):
		seam(x + 7, y + 7, w - 14, h - 14)


func seam(x: float, y: float, w: float, h: float) -> void:
	var c := PackedVector2Array([at(x, y), at(x + w, y), at(x + w, y + h), at(x, y + h), at(x, y)])
	var threads := PackedVector2Array()
	for i in 4:
		var long := c[i].distance_to(c[i + 1])
		var n := maxi(1, roundi(long / (12.0 * u)))
		for k in n:
			threads.append(c[i].lerp(c[i + 1], (k + 0.15) / n))
			threads.append(c[i].lerp(c[i + 1], (k + 0.75) / n))
	p.add(["thread", threads, Color(s.look.THREAD, 0.55), maxf(1.0, 2.0 * u)], _t)


## A plain area, such as a strip that is darker than the cloth.
func patch(x: float, y: float, w: float, h: float, c: Color, round_ := 0.0) -> void:
	p.add(["box", s.look.box(c, Color(0, 0, 0, 0), 0, 0, "") if round_ <= 0.0 else _round(c, round_ * u), _rect(x, y, w, h)], _t)


func _round(c: Color, r: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(roundi(r))
	return b


## A stroke of the pencil under something, a little uneven.
func stroke(x: float, y: float, w: float, c: Color, thick := 3.2) -> void:
	var points := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		points.append(at(x + w * t, y + 3.0 * sin(t * PI) - 4.0 * t))
	p.add(["line", points, c, maxf(1.5, thick * u)], _t)


## A dark paper of the street.
func dark(x: float, y: float, w: float, h: float, o := {}) -> void:
	ground("paper_dark", x, y, w, h, {"slack": 3.0, "shadow": 8.0}.merged(o, true))


## A sign of ours in one colour, in the middle of its square.
func sign_(art: String, x: float, y: float, size: float, c: Color, units := 24.0) -> void:
	var from := _t * at(x, y)
	p.icon(art, from.x, from.y, size * u, c, units)


## A thin pencil line under a row of a list.
func rule(x: float, y: float, w: float, c := Color(0.1, 0.12, 0.13, 0.42)) -> void:
	p.add(["thread", PackedVector2Array([at(x, y), at(x + w, y)]), c, maxf(1.0, 1.6 * u)], _t)


# ---------- labels and pencil

## A cream label with one line on it, as wide as its words. o: turn (degrees), size, right (x is its right edge), high.
## Gives back how wide it is.
func label(id: String, x: float, y: float, list: Array, o := {}) -> float:
	var size: float = o.get("size", 20.0)
	var high: float = o.get("high", maxf(33.0 * size / 20.0, px(size) * 1.5 / u))
	var side: float = o.get("side", 14.0)
	var n := px(size, high)
	var most: float = o.get("most", 0.0)
	while most > 0.0 and n > roundi(maxf(14.0, size * u)) and _parts_wide(list, n) + 2 * side > most:
		n -= 1
	var w := _parts_wide(list, n) + 2 * side
	if most > 0.0:
		w = minf(w, most)
	if o.get("right", false):
		x -= w
	elif o.get("middle", false):
		x -= w / 2.0
	var before := _t
	if o.has("turn"):
		turn(o.turn, x + w / 2.0, y + high / 2.0)
	ground("card", x, y, w, high, {"shadow": 4.0, "slack": 1.0, "open": o.get("open", false)})
	parts(id, x + side, y, high, list, size, {"c": s.look.ON_LABEL, "most": w - 2 * side})
	if o.has("spot"):
		spot(o.spot, x, y, w, high)
	_t = before
	return w


## Under a thing: its name, and below it a number or price. `x` is the middle.
func small_label(id: String, x: float, y: float, name_: String, more: Array, most: float, o := {}) -> void:
	var n := px(18.0, 24.0)
	var list := [[name_, true]]
	var first := ""
	if more.is_empty() and _parts_wide(list, roundi(maxf(14.0, 18.0 * u))) + 18 > most and name_.contains(" "):		# in two lines
		var cut := name_.find(" ", maxi(0, name_.length() / 2 - 3))
		cut = cut if cut > 0 else name_.rfind(" ")
		more = [[name_.substr(cut + 1), true]]
		list = [[name_.left(cut), true]]
		y -= 14
	elif not more.is_empty() and name_.contains(" ") and _parts_wide(list, roundi(maxf(14.0, 18.0 * u))) + 14 > most:		# in three
		var cut := name_.rfind(" ")
		if name_.substr(cut + 1).is_valid_int():		# a number stays with its word
			cut = maxi(name_.rfind(" ", cut - 1), 0) if name_.count(" ") > 1 else cut
		first = name_.left(cut)
		list = [[name_.substr(cut + 1), true]]
		y -= 12
	while n > roundi(maxf(14.0, 18.0 * u)) and maxf(_parts_wide(list, n), _parts_wide(more, n)) + 18 > most:
		n -= 1
	var w := minf(maxf(_parts_wide(list, n), _parts_wide(more, n)) + 18.0, most)
	var row := maxf(22.0, n * 1.24 / u)
	if first != "":
		w = minf(maxf(w, wide(first, n, {"bold": true}) + 20.0), most)
	var h := row * ((2 if not more.is_empty() else 1) + int(first != "")) + 5
	ground("card", x - w / 2.0, y, w, h, {"shadow": 3.0, "slack": 0.0, "dark": 0.96, "open": true})
	var c: Color = s.look.ON_LABEL if o.get("on", true) else Color(s.look.ON_LABEL, 0.72)
	if first != "":
		var fw := minf(wide(first, n, {"bold": true}) + 2.0, w - 14)
		parts(id + ".first", x - fw / 2.0, y + 2, row, [[first, true]], 18.0, {"c": c, "most": fw + 1})
		y += row
	var nw := minf(_parts_wide(list, n), w - 14)
	parts(id, x - nw / 2.0, y + 2, row, list, 18.0, {"c": c, "most": nw + 1})
	if not more.is_empty():
		var mw := minf(_parts_wide(more, n), w - 14)
		parts(id + ".more", x - mw / 2.0, y + 2 + row, row, more, 18.0, {"c": c, "most": mw + 1})


## Round the one thing that Enter does, or whoever is chosen: blue pencil, drawn once round and a little further.
func ring(x: float, y: float, w: float, h: float, c = null) -> void:
	var points := PackedVector2Array()
	for i in 45:
		var a := -2.0 + i / 44.0 * (TAU + 0.5)
		var far := 1.0 + 0.035 * sin(a * 2.0 + 0.7) + 0.02 * i / 44.0
		points.append(at(x + w / 2.0 + cos(a) * w / 2.0 * far, y + h / 2.0 + sin(a) * h / 2.0 * far))
	p.add(["line", points, s.look.RING_PENCIL if c == null else c, maxf(2.0, (3.4 if c == null else 2.6) * u)], _t)


## The large words that Enter does, with the ring. Gives back how wide it is.
func enter(id: String, x: float, y: float, said: String, o := {}) -> float:
	var n := px(32.0, 46.0)
	var on: bool = o.get("on", true)
	var list := [[said, true]]
	var key: String = o.get("key", s.look.say("kit.enter"))
	var w := parts(id + ".word", x, y, 46, list, 32.0, {"c": s.look.ON_PAPER if on else Color(s.look.ON_PAPER, 0.6), "most": o.get("most", 0.0)})
	if on:
		w += 10 + parts(id + ".key", x + w + 10, y + 5, 40, [[key, true]], 20.0)
		ring(x - 18, y - 9, w + 38, 62)
	spot(id, x - 18, y - 9, w + 38, 62)
	return w + 0.0 * n


## One filled dot around a middle.
func dot(x: float, y: float, r: float, c: Color) -> void:
	p.add(["dot", at(x, y), r * u, c, 0.0], _t)


## Five dots, so many of them full.
func dots(x: float, y: float, n: int, r := 11.0, gap := 36.5) -> void:
	for i in 5:
		p.add(["dot", at(x + r + i * gap, y), r * u, s.look.PENCIL, 0.0 if i < n else maxf(1.5, 2.5 * u)], _t)


## The one row of keys at the foot: [["Left click", "uses"], ...]. `above`: what lies under the pointer, [[text, bold], ...].
func foot(id: String, keys: Array, above := []) -> void:
	var list := []
	for k in keys:
		list.append([k[0], true])
		list.append([k[1], false])
	var n := px(20.0, 40.0)
	var gap := 26.0
	var w := func() -> float:
		var all := 0.0
		for i in list.size():
			all += wide(list[i][0], n, {"bold": list[i][1]}) + (0.3 * n / u if i % 2 == 0 else gap)
		return all - gap
	while n > roundi(maxf(14.0, 20.0 * u)) and w.call() > 1820.0:
		n -= 1
	var full: float = w.call() + 52.0
	var x := 960.0 - full / 2.0
	ground("card", x, 1032, full, 40, {"shadow": 5.0, "slack": 1.0})
	x += 26.0
	for i in list.size():
		var q := wide(list[i][0], n, {"bold": list[i][1]})
		_plain("%s.%d" % [id, i], at(x, 1032), (q + 2.0) * u, 40 * u, list[i][0], n, {"bold": list[i][1], "c": s.look.ON_LABEL})
		if i % 2 == 1 and keys[i / 2].size() > 2:
			var kw := wide(list[i - 1][0], n, {"bold": true}) + 0.3 * n / u
			spot(keys[i / 2][2], x - kw - 8, 1032, kw + q + 16, 40)
		x += q + (0.3 * n / u if i % 2 == 0 else gap)
	if not above.is_empty():
		label(id + ".above", 960, 994, above, {"middle": true, "most": 1500.0, "side": 18.0})


# ---------- pictures

func picture(n: String, x: float, y: float, w: float, h: float, c := Color.WHITE) -> bool:
	var t: Texture2D = s.look.paint(n)
	if t == null:
		return false
	p.add(["picture", t, _rect(x, y, w, h), c], _t)
	return true


## A thing with its shadow; x and y are its middle, `size` the side of its square. A weapon is wider than high. o: lit, off, turn.
func thing(what: String, x: float, y: float, size: float, o := {}) -> void:
	var before := _t
	if o.has("turn"):
		turn(o.turn, x, y)
	if o.get("lit", false):
		p.add(["picture", s.look.glow(), _rect(x - size, y - size, 2 * size, 2 * size), Color(1.0, 0.72, 0.42, 0.42)], _t)
	var c := Color(1, 1, 1, 0.42 if o.get("off", false) else 1.0)
	if what in ["rub", "usd"]:
		notes(what, x, y, size, c)
		_t = before
		return
	var n: String = s.look.paint_of(what)
	if n == "":
		var art: String = s.look.weapon_art(what) if s.look.weapon_art(what) != "" else s.look.thing_art(what)
		var from := at(x - size / 2.0, y - size / 2.0)
		p.icon(art, from.x, from.y, size * u, c, 48.0)
		_t = before
		return
	var t: Texture2D = s.look.paint(n)
	var full := Vector2(size, size * t.get_height() / float(t.get_width()))
	var most: float = o.get("high", size)
	if full.y > most:
		full *= most / full.y
	var shade: Texture2D = s.look.shadow(n)
	if shade != null and not o.get("off", false):
		var side: Vector2 = s.look.shadow_side(n) * full
		p.add(["picture", shade, _rect(x - full.x / 2.0 - side.x, y - full.y / 2.0 - side.y + size * 0.05, full.x + 2 * side.x, full.y + 2 * side.y), Color(0, 0, 0, 0.62)], _t)
	p.add(["picture", t, _rect(x - full.x / 2.0, y - full.y / 2.0, full.x, full.y), c], _t)
	_t = before


## Some notes, one on the other.
func notes(kind: String, x: float, y: float, size: float, c := Color.WHITE) -> void:
	var all := ["money/dollars_10", "money/dollars_5", "money/dollars_5"] if kind == "usd" else ["money/rubles_25", "money/rubles_50", "money/rubles_100"]
	var before := _t
	for i in 3:
		turn([-9.0, -4.0, 1.5][i], x, y)
		var w := size * 0.92
		_t = before * _t
		patch(x - w / 2.0 + (i - 1) * size * 0.09 + 2, y - w * 0.23 + (i - 1) * size * 0.16 + 3, w, w * 0.46, Color(0, 0, 0, 0.35 * c.a))
		picture(all[i], x - w / 2.0 + (i - 1) * size * 0.09, y - w * 0.23 + (i - 1) * size * 0.16, w, w * 0.46, c)
	_t = before


## Rounds that look out of a pouch, `part` of a full one.
func rounds(kind: String, x: float, y: float, w: float, part: float) -> void:
	var n := clampi(ceili(part * 13.0), 0, 13)
	var one := w / 7.0
	for row in 2:
		for i in (6 if row == 0 else 7):
			var k := i + (7 if row == 0 else 0)
			if k < n:
				picture("rounds/round_" + kind, x + (i + (0.5 if row == 0 else 0.0)) * one, y - 42 + row * 5, one, one * 3.5)


## A photo with its white edge. `who`: a painted face; whoever has none is a grey shape. o: turn, dead.
func photo(who: String, x: float, y: float, w: float, h: float, o := {}) -> void:
	var before := _t
	if o.has("turn"):
		turn(o.turn, x + w / 2.0, y + h / 2.0)
		_t = before * _t
	var edge := maxf(3.0, w * 0.034)
	var b := StyleBoxFlat.new()
	b.bg_color = o.get("frame", s.look.FRAME)
	b.shadow_color = Color(0, 0, 0, 0.5)
	b.shadow_size = roundi(6 * u)
	b.shadow_offset = Vector2(2, 4) * u
	p.add(["box", b, _rect(x, y, w, h)], _t)
	x += edge
	y += edge
	w -= 2 * edge
	h -= 2 * edge
	patch(x, y, w, h, Color("7d8685"))
	var full_: bool = o.get("colour", false) and s.look.paint("faces/" + who) != null		# the street has them as they were painted
	var t: Texture2D = s.look.paint(("faces/%s" if full_ else "photos/%s_bruised" if o.get("bruised") == true and s.look.paint("photos/%s_bruised" % who) != null else "photos/%s_photo") % who)
	if full_ and o.get("bruised") == true:
		t = s.look.bruised(who)
	if t == null:
		var grey := Color("4b5150")
		p.add(["dot", at(x + w * 0.5, y + h * 0.4), minf(w, h) * 0.2 * u, grey, 0.0], _t)
		var back := PackedVector2Array()
		for i in 13:
			var a := PI + PI * i / 12.0
			back.append(at(x + w * (0.5 + 0.42 * cos(a)), y + h * (1.0 + 0.4 * sin(a))))
		p.add(["ground", back, PackedColorArray([grey]), PackedVector2Array(), null], _t)
	else:
		# as much of it as fits the frame, its white edge left out
		var full := Vector2(t.get_width(), t.get_height())
		var in_ := Rect2(Vector2.ZERO, full) if full_ else Rect2(full * 0.05, full * 0.9)
		var want := w / h
		if in_.size.x / in_.size.y > want:
			var nw := in_.size.y * want
			in_.position.x += (in_.size.x - nw) / 2.0
			in_.size.x = nw
		else:
			in_.size.y = in_.size.x / want
		var r := _rect(x, y, w, h)
		var points := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
		var uv := PackedVector2Array([in_.position / full, (in_.position + Vector2(in_.size.x, 0)) / full, in_.end / full, (in_.position + Vector2(0, in_.size.y)) / full])
		var c := Color(0.45, 0.47, 0.48) if o.get("dead", false) else Color.WHITE
		p.add(["ground", points, PackedColorArray([c, c, c, c]), uv, t], _t)
	_t = before


## A row of a list on paper: what, and how much at the right, with a thin line below.
func row(id: String, x: float, y: float, w: float, what: String, much: String, o := {}) -> void:
	var h: float = o.get("high", 32.0)
	var c: Color = o.get("c", s.look.ON_PAPER)
	var mw := wide(much, px(20.0, h), {"bold": true}) + 6
	text(id, x, y, w - mw - 8, h, what, 20.0, {"c": s.look.ON_PAPER})
	text(id + ".much", x + w - mw, y, mw, h, much, 20.0, {"bold": true, "a": "right", "c": c})
	rule(x, y + h, w)
