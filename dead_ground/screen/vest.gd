extends RefCounted
## The plate carrier. On the card it has a place below the backpack's, with its two plates; while the
## bag is open it lies on the cloth (screen/bag.gd): front and back plate, and the pouches with the rounds that look out.
## Pouches are counted on from POUCH, as in rules/vest.gd.

const POUCH := 30
const SPARE := "plate"
const BLINKS := 0.9

var s
var p
var k
var open: bool:             # with the bag
	get:
		return worn() != "" and s.bag.shows_vest()
var _side := -1             # the plate that was just hit or replaced
var _until := 0.0
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)
	p.let_go.connect(func(id: String, button: int, at: Vector2) -> void: s.pockets.let_go(id, button, at))


func worn() -> String:
	return s.look.text(s.look.dict(s.me, "vest"), "thing")


func holds() -> Array:
	return s.look.list(s.look.dict(s.me, "vest"), "holds").slice(0, 8)


## "whole", "cracked", "broken" or "missing", front and back.
func plates() -> Array:
	var all: Array = s.look.list(s.look.dict(s.me, "vest"), "plates")
	var out := []
	for i in 2:
		var x: int = int(all[i]) if i < all.size() and (all[i] is int or all[i] is float) else -1
		out.append(how(x))
	return out


func how(x: float) -> String:
	return "whole" if x > 2 else "cracked" if x > 0 else "broken" if x == 0 else "missing"


func has_spare() -> bool:
	return range(s.pack.POCKETS + s.pack.holds().size()).any(func(n): return s.pockets.thing(n) == SPARE)


## Something happened to a plate: its picture blinks.
func hit(side: int) -> void:
	_side = side
	_until = s.real + BLINKS


## True while the picture of this plate is lit.
func blinks(side: int) -> bool:
	return side == _side and s.real < _until


func press() -> void:
	if worn() == "" and not s.pack.open:
		s.tell(s.look.say("vest.none_more"))
	s.pack.press()


func show(fresh: bool) -> void:
	var look = s.look
	if not s.bag.shows_vest():
		p.close()
		_last = []
		return
	var now := [s.me.get("vest"), p.hovered, blinks(0), blinks(1), has_spare(), s.asking, s.pockets.is_dragged()]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	k.begin(p)
	if worn() == "":
		k.label("vest.none", 66, 460, [[look.say("vest.none"), true]], {"turn": -0.6})
		k.done()
		return
	k.spot("vest.drop", 60, 458, 388, 412)
	carrier(k, p, 60, 458, 1.0, plates(), holds(), "vest.front", "vest.back", range(holds().size()).map(func(i): return "vest.%d" % i))
	k.done()


## A carrier on the cloth, seen from the front: its two plates in their pocket, below them the pouches. Those of one's people, too.
func carrier(on, q, x: float, y: float, z: float, plates_: Array, holds_: Array, front: String, back: String, ids: Array) -> void:
	var look = s.look
	var shape := [[48, 0], [124, 0], [133, 56], [163, 78], [228, 78], [256, 56], [264, 0], [340, 0], [347, 108], [388, 154], [388, 412], [0, 412], [0, 154], [42, 108]].map(func(c): return Vector2(x + c[0] * z, y + c[1] * z))
	on.ground("cloth_olive", x, y, 388 * z, 412 * z, {"shape": shape, "shadow": 8.0, "dark": 0.84, "low": 0.7})
	for i in 2:
		var id: String = [front, back][i]
		var how: String = plates_[i]
		var px: float = x + (120 + 150 * i) * z
		var lit: bool = q == p and blinks(i) or q.hovered == id and (how != "whole" and has_spare() or q != p)
		if how == "missing":
			on.patch(px - 55 * z, y + 100 * z, 110 * z, 95 * z, Color("14150f"), 8.0)
			if lit:
				on.p.add(["picture", look.glow(), Rect2(on.at(px - 80 * z, y + 60 * z), Vector2(160, 160) * z * on.u), Color(1, 0.72, 0.42, 0.42)], on._t)
		else:
			on.thing({"whole": "plate", "cracked": "plate_cracked", "broken": "plate_broken"}[how], px, y + 152 * z, 134 * z, {"lit": lit})
	on.ground("cloth_olive", x + 38 * z, y + 188 * z, 312 * z, 60 * z, {"shadow": 4.0, "dark": 0.7, "open": true})
	for i in 2:
		var how: String = plates_[i]
		var id: String = [front, back][i]
		var cx: float = x + (120 + 150 * i) * z
		on.parts(id + ".side", cx - 72 * z, y + 202 * z, 28, [[look.say("vest." + ["front", "back"][i]), true, look.ON_CLOTH], [look.say("kit.none") if how == "missing" else look.say("vest." + how).to_lower(), false, look.ON_CLOTH if how == "whole" else look.BAD_ON_CLOTH]], 20.0, {"edge": true, "most": 146 * z})
		on.spot(id, cx - 66 * z, y + 84 * z, 132 * z, 164 * z)
	var n := holds_.size()
	if n < 1:
		return
	var pitch := 374.0 / n
	for i in n:
		var it: Dictionary = holds_[i] if holds_[i] is Dictionary else {}
		var thing: String = look.text(it, "thing")
		var count := int(look.num(it, "count", 1))
		var px: float = x + (9 + i * pitch) * z
		var w: float = (pitch - 7) * z
		var top: float = y + 308 * z
		var lit: bool = q.hovered == ids[i] and thing != ""
		if lit:
			on.p.add(["picture", look.glow(), Rect2(on.at(px - 20, top - 70 * z), Vector2(w + 40, 150 * z) * on.u), Color(1, 0.72, 0.42, 0.4)], on._t)
		var kind: String = {"pistol_rounds": "pistol", "rifle_rounds": "rifle", "belt": "belt"}.get(thing, "")
		if kind != "":
			on.rounds(kind, px + 5 * z, top + (0 if z > 0.97 else 3), w - 10 * z, count / maxf(1.0, look.num(look.dict(look.things, thing), "stack", 30)))
		elif thing != "":
			on.thing(thing, px + w / 2.0, top - 10 * z, w * 0.8)
		on.ground("cloth_olive", px, top, w, 90 * z, {"shadow": 3.0, "dark": 0.64 if thing != "" else 0.36, "low": 0.52 if thing != "" else 0.3, "round": 7.0, "open": true})
		on.text(ids[i] + ".count", px, top + 26 * z, w, 30, str(count) if thing != "" else look.say("kit.none"), 20.0, {"bold": thing != "", "a": "center", "c": look.ON_CLOTH, "edge": true})
		on.spot(ids[i], px, top - 46 * z, w, 136 * z)


func _pressed(id: String, button: int) -> void:
	match id:
		"vest.drop":
			if button == MOUSE_BUTTON_RIGHT:
				s.wish({"do": "vest", "how": "drop"})
		"vest.front", "vest.back":
			s.wish({"do": "vest", "how": "fit"})
		_:
			var n := POUCH + int(id.get_slice(".", 1))
			if button == MOUSE_BUTTON_LEFT:
				s.pockets.hold(n)
			elif button == MOUSE_BUTTON_RIGHT:
				take(n)


func take(n: int, into := -1) -> void:
	if s.pockets.thing(n) != "":
		s.wish({"do": "vest", "n": n, "into": into} if into >= 0 else {"do": "vest", "n": n})


## Rounds, or a spare plate, from a pocket or the backpack.
func put(n: int) -> void:
	if s.pockets.thing(n) != "":
		s.wish({"do": "vest", "n": n})


## Whether a right click on it belongs to the carrier rather than to the backpack.
func wants(thing: String) -> bool:
	return worn() != "" and (thing == SPARE or s.look.dict(s.look.things, thing).get("ammo") == true)
