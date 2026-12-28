extends RefCounted
## The others, at the left edge. Whoever is out of sight is shown as they were last known, in quieter letters.
## Somebody who is down gets a larger plate, which pushes the ones below down.

var s
var p
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			s.friend_pressed(id.trim_prefix("friend.")))


## Whose plate is there, "" for none.
func at(where: Vector2) -> String:
	return p.spot_at(where).trim_prefix("friend.") if p.visible and p.covers(where) else ""


func show(fresh: bool) -> void:
	var look = s.look
	var all: Array = look.list(s.view, "friends")
	var now := [s.asking]
	for f in all:
		now.append_array([look.text(f, "id"), f.get("name") if f is Dictionary else null, look.text(f, "role"), roundi(look.num(f, "health")), look.text(f, "state"),
			ceili(look.num(f, "left")), f.get("seen") if f is Dictionary else null, f.get("away") if f is Dictionary else null])
	if not fresh and now == _last:
		return
	_last = now
	if all.is_empty():
		p.close()
		return
	var m: Dictionary = look.m
	var y: int = m.fy
	p.begin(Rect2(0, y, m.frw * 1.5, m.H * 0.6))
	for i in mini(all.size(), 3):
		if all[i] is Dictionary:
			y += _one(all[i], i, y) + m.fgap
	p.done()


func _one(f: Dictionary, i: int, y: int) -> int:
	var look = s.look
	var m: Dictionary = look.m
	var id: String = "friend." + look.text(f, "id", str(i))
	var n := "f%d" % i
	var state: String = look.text(f, "state", "up")
	var down := state == "down"
	var dead := state == "dead"
	var w: int = m.frw + ((20 if look.worded else 16) * m.one if down else 0)
	var kh: int = look.lh(m.key)
	var h: int = ceili((m.frh + roundi(m.bar * 0.5) + kh + 10) / 4.0) * 4 if down else m.frh
	var may: bool = s.asking in ["pocket", "help"] or down
	p.plate(0, y, w, h, look.DOWN_FILL if down else look.CARD, look.DOWN if down else look.CAN if may else look.CARD_EDGE,
		{"line": 2 if down else 1, "cut": roundi(m.cut * 0.66), "which": "tr br", "tile": "metal"})
	var fs: int = m.frh - 8
	p.picture(look.face_art(look.text(f, "role")), Rect2(20, 14, 124, 124), 4, y + 4, fs, fs, {"full": true, "how": "grey" if down or dead else ""})
	if down or dead:
		var d := roundi(fs * 0.72)
		p.icon("sign-lost" if dead else "sign-down", 4 + roundi(fs * 0.14), y + 4 + roundi(fs * 0.14), d, look.DOWN)
	var ps: int = m.sign - 2 * m.one
	var fx := 4 + fs + 8
	var r := w - 10
	var seen: bool = f.get("seen") is bool and f.seen
	p.icon("patch-" + look.PATCHES[i], fx, y + 4 + roundi((m.LS - ps) / 2.0), ps)
	p.text(n + ".name", fx + ps + 6, y + 4, r - fx - ps - 6, m.LS, look.tame(f.get("name")), m.small)
	var ly: int = y + 4 + m.LS + 1
	var lh: int = m.frh - 8 - m.LS - 1
	if down:
		var time: String = look.clock(look.num(f, "left"))
		var tw: int = look.wide(time, m.name, true)
		p.text(n + ".word", fx, ly, r - fx - tw - 6, lh, look.say("friends.down"), m.body, {"bold": true, "c": look.DOWN})
		p.text(n + ".time", r - tw, ly, tw, lh, time, m.name, {"bold": true, "a": "right"})
		var y4: int = y + m.frh + 1
		var bh := roundi(m.bar * 0.5)
		p.bar(8, y4, w - 18, bh, look.num(f, "left") / s.longest(id, look.num(f, "left")), look.DOWN)
		var y5: int = y4 + bh + roundi((h - m.frh - 1 - bh - kh - 1) / 2.0)
		var k: int = p.key(n + ".help.key", 8, y5, s.key_name("help"), {"edge": look.CAN, "c": look.CAN})
		p.text(n + ".help", 8 + k + 8, y5, w - 26 - k, m.LS, look.say("friends.help" if look.worded else "friends.help_short"), m.small)
	elif dead:
		p.text(n + ".word", fx, ly, r - fx, lh, look.say("friends.dead"), m.small, {"bold": true, "c": look.DOWN})
	elif state == "grabbed" and seen:
		p.text(n + ".word", fx, ly, r - fx, lh, look.say("friends.grabbed"), m.small, {"bold": true, "c": look.DOWN})
	elif f.get("away") is bool and f.away:
		# their line is gone, and their person waits
		p.text(n + ".word", fx, ly, r - fx, lh, look.say("friends.away"), m.small, {"c": look.SOFT})
	else:
		var known: bool = f.get("health") is float or f.get("health") is int
		var nw: int = look.wide("100", m.small, true)
		var bh := roundi(m.bar * 0.66)
		var most := maxf(1.0, look.num(f, "most", 100.0))
		p.bar(fx, ly + roundi((lh - bh) / 2.0), r - fx - nw - 6, bh, look.num(f, "health") / most, look.HEALTH if seen else Color(look.HEALTH, 0.45), false)
		p.text(n + ".number", r - nw, ly, nw, lh, str(ceili(look.num(f, "health"))) if known else "?", m.small, {"bold": true, "a": "right", "c": look.TEXT if seen else look.SOFT})
	p.spot(id, 0, y, w, h)
	return h
