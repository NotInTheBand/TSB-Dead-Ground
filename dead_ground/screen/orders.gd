extends RefCounted
## All twelve orders, on a paper above the keys. They are folded away until K. A field never moves: in a car or on the ground the
## same place gets the word that fits there.

const IDS := ["move", "attack", "hold", "look", "take", "use", "help", "drop", "ride", "drive", "call", "quiet"]
const SIGNS := {"move": "move", "attack": "attack", "hold": "hold", "look": "look", "take": "pick", "use": "use", "help": "help", "drop": "drop", "ride": "getin",
	"drive": "drive", "call": "call", "quiet": "quiet", "stop": "stop", "leave": "getout", "lights": "lights", "crawl": "move", "goto": "move", "horn": "call", "fire": "attack"}
## What hired men can be told. The rest is only for one's own person.
const FOR_MEN := ["move", "attack", "hold", "look", "help", "ride"]
const OWN := ["take", "use", "drive"]
const WIDE := 456.0
const HIGH := 176.0
const TOP := 678.0

var s
var p
var k
var states := {}            # id -> {"state", "why"}
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(func(id: String, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			s.press("men.fire" if id == "order.ride" and s.only_men() else id))


## What the field says now: "crawl" instead of "move" on the ground, and so on.
func word_of(id: String) -> String:
	if s.only_men():
		return "fire" if id == "ride" else id
	if s.look.text(s.me, "state") == "down":
		return "crawl" if id == "move" else id
	if not s.look.dict(s.me, "car").is_empty():
		return {"move": "goto", "hold": "stop", "ride": "leave", "call": "horn", "quiet": "lights"}.get(id, id)
	return id


## The upper edge of the keys at the right, or of the paper with all orders above them.
func top() -> int:
	return s.fy if s.is_folded else roundi(s.size.y - (1080.0 - TOP - _down()) * s.b)


## How much lower everything lies over the one low line of "Show less".
func _down() -> float:
	return 138.0 if s.bar.less else 0.0


func show(fresh: bool) -> void:
	var look = s.look
	var given: Array = look.list(s.view, "orders")
	var men: bool = s.only_men()
	var now := [given, look.text(s.me, "state"), look.dict(s.me, "car").is_empty(), s.asking, p.hovered, s.is_folded, men]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	states.clear()
	for o in given:
		if o is Dictionary:
			states[look.text(o, "id")] = o
	if men:                         # what holds for one's own person doesn't hold for them
		for id in FOR_MEN:
			states[id] = {"id": id, "state": "can"}
		for id in OWN:
			states[id] = {"id": id, "state": "off", "why": look.say("own.no_order")}
	if s.is_folded:
		p.close()
		return
	k.begin(p, s.b)
	var x: float = k.east() - WIDE - 12
	var top_ := TOP + _down()
	k.turn(0.5, x + WIDE / 2, top_ + HIGH / 2)
	k.dark(x, top_ + 4, WIDE, HIGH)
	k.turn(0.5, x + WIDE / 2, top_ + HIGH / 2)
	for i in 12:
		_field(i, x + 12, top_ + 12)
	k.turn(0)
	k.done()


func _field(i: int, x: float, y: float) -> void:
	var look = s.look
	var id: String = IDS[i]
	var state: String = look.text(states.get(id, {}), "state", "can" if states.is_empty() else "off")
	var w := (WIDE - 24) / 3.0
	var h := (HIGH - 18) / 4.0
	x += (i % 3) * w
	y += (i / 3) * h
	var must: bool = state == "now" and s.asking != id
	var on: bool = state == "on" or s.asking == id
	var off := state == "off"
	var lit: bool = p.hovered == "order." + id and not off
	var c: Color = look.OFF if off else look.CAN if lit else look.TEXT
	var says := word_of(id)
	k.sign_("sign-" + SIGNS.get(says, "use"), x + 4, y + h / 2.0 - 12, 24, Color(c, 0.6) if off else c)
	var key: String = s.key_name("fire" if says == "fire" else id)
	var at := x + 34
	if key != "":
		var kw: float = k.wide(key, k.px(18.0, h), {"bold": true}) + 7
		k.text("order.%s.key" % id, at, y, kw, h, key, 18.0, {"bold": true, "c": look.OFF if off else look.CAN})
		at += kw
	var said: String = look.say("orders.%s.name" % says)
	var ww := minf(k.wide(said, k.px(18.0, h), {"bold": on or must}) + 3, x + w - at - 4)
	k.text("order.%s.word" % id, at, y, ww, h, said, 18.0, {"bold": on or must, "c": c})
	if on or must:
		k.stroke(at, y + h - 5, ww, look.RED_LINE if must else look.RING_LIT, 2.6)
	k.spot("order." + id, x - 2, y, w - 2, h)
