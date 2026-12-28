extends RefCounted
## What is that? When a thing is in a pocket for the first time in this match, its name and what it is for stand beside the
## pockets for a while, one thing after the other. Never while something has hold of the player, and what they brought along
## needs no word. Resting the pointer on a pocket says the same at any time (screen/tip.gd).

const STAYS := 7.0          # seconds

var s
var p
var known := {}             # every thing that has been in a pocket or a hand
var waits: Array = []       # things
var up := 0                 # the upper edge, 0: nothing is there
var _left := 0.0
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE


func begin() -> void:
	known = {}
	waits = []
	_left = 0.0
	p.close()


func _in_hand() -> Array:
	var look = s.look
	var all: Array = look.list(s.me, "bag").map(func(it) -> String: return look.text(it, "thing"))
	for k in ["weapon", "other"]:
		all.append(look.text(look.dict(s.me, k), "id"))
	return all.filter(func(id: String) -> bool: return id not in ["", "hands"])


func _rests() -> bool:
	return s.look.text(s.me, "state", "up") != "up" or s.tip.p.visible or s.asking != "" or s.who_shows() == ""


func show(fresh: bool) -> void:
	var first := known.is_empty()
	for id in _in_hand():
		if not known.has(id):
			known[id] = true
			if not first and s.look.thing_hint(id) != "":
				waits.append(id)
	known[""] = true                # empty pockets at the beginning count as a beginning, too
	if waits.is_empty() or _rests():
		up = 0
		p.close()
		_last = []
		return
	var look = s.look
	var m: Dictionary = look.m
	var id: String = waits[0]
	var now := [id, s.hx, m.h]
	if now == _last and not fresh:
		return
	if _last.is_empty() or _last[0] != id:
		if _left <= 0.0:
			_left = STAYS
	_last = now
	var w: int = 2 * m.hintw + m.g
	var d := roundi(m.pocket * 0.72)
	var x: int = s.hx
	var inner: int = w - 2 * m.pad - d - 10
	var th: int = look.high(look.thing_hint(id), m.small, inner)
	var h: int = maxi(d, look.lh(m.body) + 2 + th) + m.pad
	up = s.top - 8 - h
	p.begin(Rect2(x, up, w, h))
	p.plate(x, up, w, h, look.CARD, look.LAM_EDGE, {"line": 1, "cut": roundi(m.cut * 0.6)})
	if look.weapon_art(id) != "":
		p.picture(look.weapon_art(id), look.WEAPON_PART[id], x + m.pad, up + roundi((h - d) / 2.0), d, d, {"middle": true})
	else:
		p.icon(look.thing_art(id), x + m.pad, up + roundi((h - d) / 2.0), d, Color.WHITE, 48.0)
	p.text("new.name", x + m.pad + d + 10, up + roundi(m.pad / 2.0), inner, m.L, look.thing_name(id), m.body, {"bold": true})
	p.lines("new.hint", x + m.pad + d + 10, up + roundi(m.pad / 2.0) + m.L + 2, inner, look.thing_hint(id), m.small, {"c": look.TEXT})
	p.done()


## Only the time in which it can be read counts.
func tick(dt: float) -> void:
	if up == 0:
		return
	_left -= dt
	if _left <= 0.0:
		waits.pop_front()
		_last = []
		s.refresh()
