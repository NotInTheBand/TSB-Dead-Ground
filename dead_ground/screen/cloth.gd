extends RefCounted
## The ground of the bar at the lower edge: olive cloth with an uneven upper edge, as wide as the window. Everything on it is
## drawn by the parts themselves: map.gd, card.gd, pockets.gd, hints.gd. It keeps the mouse from the street.

const TOP := 870.0

var s
var p
var k
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)


func show(fresh: bool) -> void:
	var state: String = s.look.text(s.me, "state", "up")
	var down := state in ["down", "dead"]
	var slim: bool = s.bar.less
	if not fresh and p.visible and _last == [down]:
		return
	_last = [down]
	k.begin(p, s.b)
	var g: Dictionary = s.bar
	# soft and dark above it, so that it doesn't end like a cut
	var top := 1003.0 if slim else TOP
	var up := PackedVector2Array([k.at(0, top - 64), k.at(g.wide, top - 64), k.at(g.wide, top + 14), k.at(0, top + 14)])
	p.add(["ground", up, PackedColorArray([Color(0.03, 0.05, 0.06, 0), Color(0.03, 0.05, 0.06, 0), Color(0.03, 0.05, 0.06, 0.62), Color(0.03, 0.05, 0.06, 0.62)]), PackedVector2Array(), null])
	k.ground("cloth_bar", 0, top + 3, g.wide, 1092 - top, {"wave": 5.0, "shadow": 0.0, "size": 256.0})
	k.solid(0, top - 4, g.wide, 1092 - top)
	if not down and not slim:
		for x in [g.gun, g.gun + g.gun_w]:
			var threads := PackedVector2Array()
			for i in 16:
				threads.append(k.at(x, 890 + i * 12.0))
				threads.append(k.at(x, 897 + i * 12.0))
			p.add(["thread", threads, Color(s.look.THREAD, 0.42), maxf(1.0, 1.8 * k.u)])
	k.done()
