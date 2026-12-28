extends RefCounted
## Six pockets. A key or a click uses what is in one. Dragged onto a friend it is for them, onto the ground it is dropped.

const FAR := 8.0            # pixels until a press becomes a drag

var s
var p
var held := -1              # the pocket the mouse holds
var from := Vector2.ZERO
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(_pressed)
	p.let_go.connect(_let_go)


func show(fresh: bool) -> void:
	var look = s.look
	var now := [look.list(s.me, "bag"), look.text(s.me, "state"), p.hovered, s.asking, s.asking_pocket, s.ways_open, look.text(look.dict(s.me, "weapon"), "missing"), s.who_shows() == s.my_id()]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	if s.who_shows() != s.my_id():          # hired men have none, and the place stays empty
		p.close()
		held = -1
		return
	var m: Dictionary = look.m
	var px: int = s.px
	var top: int = s.top
	var bag: Array = look.list(s.me, "bag")
	var state: String = look.text(s.me, "state", "up")
	p.begin(Rect2(px, top, s.pw, m.h))
	p.plate(px, top, s.pw, m.h, look.CANVAS, Color("23251d"), {"tile": "canvas", "which": "tl tr"})
	var ph := floori((m.h - 2 * m.pad - m.g) / 2.0)
	for i in 6:
		var x: int = px + m.pad - 2 + (i % 3) * (m.pocket + m.g)
		var y: int = top + m.pad + (ph + m.g if i > 2 else 0)
		var id := "pocket.%d" % (i + 1)
		var it: Dictionary = bag[i] if i < bag.size() and bag[i] is Dictionary else {}
		var thing: String = look.text(it, "thing")
		var lit: bool = p.hovered == id or s.asking_pocket == i or s.asking == "drop" and thing != "" or state == "down" and thing == "stim" or s.ways_open and thing == "parts"
		var off: bool = state == "dead" or state == "down" and thing != "stim"
		p.plate(x, y, m.pocket, ph, look.CAN_FILL if lit else look.WELL if thing != "" else look.EMPTY, look.CAN if lit else look.WELL_EDGE if thing != "" else look.EMPTY_EDGE,
			{"line": 2 if lit else 1, "cut": roundi(m.cut / 2.0)})
		if thing != "":
			var d: int = mini(m.pocket, ph) - (14 if look.small_one else 16 if look.worded else 8) * m.one
			if look.weapon_art(thing) != "":
				p.picture(look.weapon_art(thing), look.WEAPON_PART[thing], x + 4, y, m.pocket - 8, ph, {"middle": true, "alpha": 0.4 if off else 1.0})
			else:
				p.icon(look.thing_art(thing), x + roundi((m.pocket - d) / 2.0) + 2, y + roundi((ph - d) / 2.0), d, Color(1, 1, 1, 0.4 if off else 1.0), 48.0)
		var n := str(i + 1)
		p.text(id + ".key", x + 5, y + 2, look.wide(n, m.key, true), look.lh(m.key), n, m.key, {"bold": true, "c": look.CAN if lit else look.TEXT if thing != "" else look.SOFT})
		var count := int(look.num(it, "count", 1))
		if thing != "" and count > 1:
			var many := str(mini(count, 999))
			var w: int = look.wide(many, m.small, true) + 4
			p.block(x + m.pocket - w - 3, y + ph - m.LS - 1, w, m.LS - 1, look.CAN_FILL if lit else look.WELL)
			p.text(id + ".count", x + m.pocket - w - 3, y + ph - m.LS - 1, w - 2, m.LS - 1, many, m.small, {"bold": true, "a": "right"})
		p.spot(id, x, y, m.pocket, ph)
	p.done()


func thing(n: int) -> String:
	var bag: Array = s.look.list(s.me, "bag")
	return s.look.text(bag[n], "thing") if n >= 0 and n < bag.size() else ""


func _pressed(id: String, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		held = int(id.get_slice(".", 1)) - 1
		from = s.pointer


func is_dragged() -> bool:
	return held >= 0 and thing(held) != "" and s.pointer.distance_to(from) > FAR


func _let_go(id: String, _button: int, at: Vector2) -> void:
	var n := held
	held = -1
	if n < 0:
		return
	if at.distance_to(from) <= FAR or thing(n) == "":
		if p.spot_at(at) == id:
			s.use_pocket(n)
		return
	var friend: String = s.friends.at(at)
	if friend != "":
		s.wish({"do": "pocket", "n": n, "target": friend})
	elif s.card.p.covers(at):
		s.use_pocket(n)
	elif not s.under_pointer(at):
		s.wish({"do": "drop", "n": n})
