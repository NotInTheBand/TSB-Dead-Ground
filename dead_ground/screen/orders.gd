extends RefCounted
## Twelve orders. A field never moves: in a car or on the ground the same place gets the word that fits there.

const IDS := ["move", "attack", "hold", "look", "take", "use", "help", "drop", "ride", "drive", "call", "quiet"]
const SIGNS := {"move": "move", "attack": "attack", "hold": "hold", "look": "look", "take": "pick", "use": "use", "help": "help", "drop": "drop", "ride": "getin",
	"drive": "drive", "call": "call", "quiet": "quiet", "stop": "stop", "leave": "getout", "lights": "lights", "crawl": "move", "goto": "move", "horn": "call"}

var s
var p
var states := {}            # id -> {"state", "why"}
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			s.order(id.get_slice(".", 1)))


## What the field says now: "crawl" instead of "move" on the ground, and so on.
func word_of(id: String) -> String:
	if s.look.text(s.me, "state") == "down":
		return "crawl" if id == "move" else id
	if not s.look.dict(s.me, "car").is_empty():
		return {"move": "goto", "hold": "stop", "ride": "leave", "call": "horn", "quiet": "lights"}.get(id, id)
	return id


func show(fresh: bool) -> void:
	var look = s.look
	var given: Array = look.list(s.view, "orders")
	var car: bool = not look.dict(s.me, "car").is_empty()
	var now := [given, look.text(s.me, "state"), car, s.asking, p.hovered, s.friend_down]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	states.clear()
	for o in given:
		if o is Dictionary:
			states[look.text(o, "id")] = o
	var m: Dictionary = look.m
	var top: int = s.top
	p.begin(Rect2(s.ox, top, s.ow, m.h))
	p.plate(s.ox, top, s.ow, m.h, look.LAM, look.LAM_EDGE, {"line": 1, "which": "tl", "lit": Color("9ba8a2")})
	for i in 12:
		var id: String = IDS[i]
		var state: String = look.text(states.get(id, {}), "state", "can" if states.is_empty() else "off")
		var x: int = s.ox + m.pad + (i % 4) * (m.cellw + m.g)
		var y: int = top + m.pad + (i / 4) * (m.cellh + m.g)
		var must: bool = state == "now" and s.asking != id
		var on: bool = state == "on" or s.asking == id
		var off := state == "off"
		var near: bool = p.hovered == "order." + id and not off
		p.plate(x, y, m.cellw, m.cellh, look.CAN if must else look.CAN_FILL if on else look.LAM if off else look.CELL,
			look.CAN if on or must or near else Color("2c3634") if off else look.CELL_EDGE, {"line": 2 if on else 1, "cut": roundi(m.cut / 2.0)})
		if on:
			p.block(x + 2, y + 2, m.cellw - 4 - roundi(m.cut / 2.0), 2, look.CAN)
		var c: Color = look.INK if must else look.OFF if off else look.TEXT
		var wd: int = m.LS if look.worded else 0
		var d: int = mini(m.cellh - wd - 4, roundi(m.sign * 1.45)) if look.worded else roundi(m.sign * 1.4)
		var says := word_of(id)
		p.icon("sign-" + SIGNS.get(says, "use"), x + roundi((m.cellw - d) / 2.0) + (0 if look.worded else 6),
			y + (roundi((m.cellh - wd - d) / 2.0) + 1 if look.worded else roundi((m.cellh - d) / 2.0) + 4), d, Color(c, 0.5) if off else c)
		if look.worded:
			p.text("order.%s.word" % id, x + 2, y + m.cellh - wd - 1, m.cellw - 4, wd, look.say("orders.%s.name" % says), m.small, {"a": "center", "c": c})
		var key: String = s.key_name(id)
		p.text("order.%s.key" % id, x + 6, y + 2, mini(look.wide(key, m.key, true), m.cellw - 8), look.lh(m.key), key, m.key,
			{"bold": true, "c": look.INK if must else look.OFF if off else look.CAN if on else look.SOFT})
		p.spot("order." + id, x, y, m.cellw, m.cellh)
	p.done()
