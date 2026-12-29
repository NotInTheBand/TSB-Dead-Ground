extends RefCounted
## The open bag: grey wool over the lower half of the window, and on it whatever one has and whatever lies open beside it.
## This draws the cloth, the service card, the labels and the row of keys. Pockets, backpack, carrier and boot lie on it as
## parts of their own (pockets.gd, pack.gd, vest.gd, boot.gd) and ask here where their places are.
## mode(): "" while it is closed, "bag", "boot" (a car), "store" (many places), "kit" (one of one's own people), "dead".

const STORE := 12           # more places than this are a list

var s
var p
var k
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)


func mode() -> String:
	if s.trade.is_open() or s.hire.is_open() or s.squad.is_open():
		return ""
	if s.boot.is_open():
		if s.boot.is_dead():
			return "dead"
		return "kit" if not s.boot.kit().is_empty() else "store" if s.boot.holds().size() > STORE else "boot"
	return "bag" if s.pack.open else ""


func is_open() -> bool:
	return mode() != ""


## How high the cloth stands, on the table.
func top() -> float:
	return {"kit": 335.0, "dead": 460.0, "store": 84.0}.get(mode(), 402.0)


## Where one's own things lie: x, y, width, height on the table.
func pockets_at() -> Rect2:
	return {"kit": Rect2(872, 908, 717, 108), "store": Rect2(1394, 214, 497, 152), "dead": Rect2(own_x(), 522, 536, 140)}.get(mode(), Rect2(524, 462, 735, 168))


func pack_at() -> Rect2:
	return {"kit": Rect2(1092, 574, 515, 298), "store": Rect2(1394, 460, 501, 300), "dead": Rect2(own_x(), 744, 536, 214)}.get(mode(), Rect2(742, 705, 515, 292))


## Beside the dead, one's own things take whatever is free: the middle, or the right if there is a word about the eyes. 0: neither.
func own_x() -> float:
	return 716.0 if s.boot.farewell_at() < 0 else 1330.0 if s.look.list(s.look.dict(s.me, "boot"), "watched").is_empty() else 0.0


func shows_vest() -> bool:
	return mode() in ["bag", "boot"]


func shows_own() -> bool:
	return mode() != "" and (mode() != "dead" or own_x() > 0.0)


func show(fresh: bool) -> void:
	var look = s.look
	var is_: String = mode()
	if is_ == "":
		p.close()
		_last = []
		return
	var over := _over()
	var now := [is_, over, s.pack.worn(), s.pack.count(), s.pack.holds().size(), s.pack.swaps, s.me.get("boot"), s.me.get("name"), s.me.get("role"), ceili(look.num(s.me, "health")), s.me.get("wounds"),
		s.me.get("weapon"), s.me.get("other"), look.text(s.me, "state"), look.dict(s.view, "at_hand").get("label"), s.men(), s.asking, p.hovered]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	k.begin(p)
	var y := top()
	if is_ == "store":
		k.wood(y)
		k.ground("cloth_wool", 1370, 130, k.east() - 1370, 642, {"size": 640.0, "slack": 3.0})
	else:
		k.ground("cloth_wool", k.west(), y, k.east() - k.west(), 1090 - y, {"size": 640.0, "wave": 7.0, "shadow": 10.0, "low": 0.86})
	match is_:
		"bag", "boot": _bag(is_)
		"kit": _kit()
		"store": _store()
		"dead":
			if shows_own():
				k.label("pockets", own_x() + 4, 480, [[look.say("kit.pockets"), true]], {"turn": -0.6})
				_backpack(own_x() + 4, 698, 0, 0, 0.0, "")
	k.foot("foot", _keys(is_), over)
	p.done()


func _bag(is_: String) -> void:
	var look = s.look
	_card(k.beside(42), 182, 430, 210, s.photo_of(s.my_id()), s.me, true)
	k.label("pockets", 530, 424, [[look.say("kit.pockets"), true]], {"turn": -0.6})
	_backpack(530, 648, 500, 685, 1.0, "")
	_weapon()
	if is_ == "bag":
		var near: String = look.tame(look.dict(s.view, "at_hand").get("label"), 40)
		k.label("feet", 1322, 408, [[look.say("kit.feet"), true], [near if near != "" else look.say("kit.nothing"), false]], {"turn": -0.5, "most": 560.0})
		p.add(["picture", look.glow(), Rect2(k.at(1300, 440), Vector2(600, 560) * k.u), Color(0.48, 0.52, 0.6, 0.75)])
		k.spot("feet", 1300, 446, 600, 560)


## Label, picture and what is free. Without one it says so in the same place.
func _backpack(x: float, y: float, px_: float, py: float, times: float, whose: String) -> void:
	var look = s.look
	var worn: String = s.pack.worn()
	if worn == "":
		k.label("pack.name", x, y, [[look.say("pack.none"), true]], {"turn": 0.5})
		return
	var free: int = s.pack.holds().size() - s.pack.count()
	k.label("pack.name", x, y, [[whose if whose != "" else look.thing_name(worn), true], [look.say("kit.full" if free < 1 else "kit.free_one" if free == 1 else "kit.free", {"n": free}), false]], {"turn": 0.5, "most": 720.0})
	if times > 0.0:
		k.thing(worn, px_ + 125 * times, py + 112 * times, 250 * times, {"high": 235 * times})


func _weapon() -> void:
	var look = s.look
	var gun: Dictionary = look.dict(s.me, "weapon")
	var id: String = look.text(gun, "id")
	if id == "" or id == "hands":
		k.label("weapon", 66, 922, [[look.say("card.nothing"), true]], {"turn": -0.6})
		return
	var small: bool = id.begins_with("pistol")
	var wide := 150.0 if small else 330.0
	k.thing(id, 66 + wide / 2.0, 945 if small else 922, wide, {"high": 118.0, "turn": -4.0 if small else -2.0})
	var said := [[look.say("weapons.%s.name" % id), true]]
	if gun.has("clip") or look.num(gun, "rounds") > 0:
		said.append([look.say("kit.in_it", {"n": int(look.num(gun, "rounds"))}), false])
	k.label("weapon", 236 if small else 150, 912 if small else 972, said, {"turn": -0.8, "most": 330.0})
	k.spot("weapon", 56, 885, 330, 125)


## A service book: photo, name, what they are, and lines like "Health 72".
func _card(x: float, y: float, w: float, h: float, face: String, one: Dictionary, mine: bool) -> void:
	var look = s.look
	k.turn(-1.2, x + w / 2.0, y + h / 2.0)
	k.card(x, y, w, h)
	k.text("card.book", x + 20, y + 9, 300, 26, look.say("kit.book"), 20.0, {"bold": true})
	k.photo(face, x + 20, y + 46, 114, 138, {"turn": -2.0})
	var tx := x + 152
	var tw := w - 152 - 22
	k.text("card.name", tx, y + 38, tw, 36, look.tame(one.get("name"), 60), 28.0, {"bold": true})
	k.text("card.role", tx, y + 74, tw, 26, look.say("roles.%s.name" % look.text(one, "role")) if mine else look.say("kit." + _does(look.text(one, "id")), {"role": look.say("own.kinds." + look.text(look.dict(s.kinds, look.text(one, "id")), "kind", "rifleman"))}), 20.0)
	k.row("card.health", tx, y + 104, tw, look.say("card.health"), str(ceili(look.num(one, "health"))))
	if mine:
		k.row("card.wounds", tx, y + 137, tw, look.say("kit.wounds"), str(int(look.num(one, "wounds"))), {"c": look.RED_INK if look.num(one, "wounds") > 0 else look.ON_PAPER})
	else:
		var trust: Dictionary = look.dict(_one(look.text(one, "id")), "trust")
		if not trust.is_empty():
			k.text("card.trust", tx, y + 137, tw - 90, 32, look.say("kit.trusts"), 20.0)
			k.dots(tx + tw - 88, y + 153, five(look.num(trust, "is")), 7.0, 18.0)
			k.rule(tx, y + 169, tw)
	k.turn(0)


## Which line of the book says what he does now: they follow one, or they were sent somewhere.
func _does(id: String) -> String:
	for o in s.men():
		if s.look.text(o, "id") == id:
			var does: String = s.look.text(o, "does")
			if s.look.text(o, "is") == "down":
				return "lies"
			return "follows" if does in ["come", ""] else "sent" if o.get("to") != null else "holds" if does in ["hold", "watch"] else "busy"
	return "follows"


## Trust of 0 to 100 as dots.
func five(is_: float) -> int:
	return clampi(ceili(is_ / 20.0), 0, 5)


## One of all people as the list has them, {} while it doesn't say.
func _one(id: String) -> Dictionary:
	return s.squad._one(id)


## What lies under the pointer, wherever: its name and what it is for.
func _over() -> Array:
	var look = s.look
	if s.pack.swaps >= 0:
		return [[look.thing_name(s.pockets.thing(s.pack.swaps)), true], [look.say("pack.swap"), false]]
	if s.pockets.is_dragged():
		return []
	for part in [s.pockets, s.pack, s.vest, s.boot]:
		var id: String = part.p.hovered
		if id == "":
			continue
		if id in ["vest.front", "vest.back"]:
			var how: String = s.vest.plates()[int(id == "vest.back")]
			return [[look.say(id), true], [look.say("vest." + how) + (". " + look.say("kit.fit" if s.vest.has_spare() else "vest.none_spare") if how != "whole" else ""), false]]
		if id == "vest.drop":
			return [[look.thing_name(s.vest.worn()), true], [look.say("kit.takes_off"), false]]
		if id == "pack.drop":
			return [[look.thing_name(s.pack.worn()), true], [look.say("kit.puts_down"), false]]
		var n: int = s.pockets.number(id)
		if n >= 0 and s.pockets.thing(n) != "":
			var thing: String = s.pockets.thing(n)
			return [[look.thing_name(thing), true], [look.thing_hint(thing), false]]
	return []


func _keys(is_: String) -> Array:
	var look = s.look
	var click: String = look.say("kit.left")
	var right: String = look.say("kit.right")
	var esc: String = look.say("keys.esc")
	match is_:
		"dead":
			return ([[click, look.say("kit.takes_one")]] if s.boot.count() > 0 else []) + ([[s.key_name("take_all"), look.say("boot.all"), "all"]] if s.boot.count() > 0 else []) + [[esc, look.say("kit.leave_him"), "shut"]]
		"kit":
			var name_: String = look.text(look.dict(s.me, "boot"), "name")
			return [[click, look.say("kit.uses")], [right, look.say("kit.gives", {"name": name_})], [esc, look.say("pack.shut"), "shut"]]
		"boot", "store":
			var all := [[click, look.say("kit.uses")], [right, look.say("kit.moves")]]
			if is_ == "boot" and s.boot.count() > 0:
				all.append([s.key_name("take_all"), look.say("boot.all"), "all"])
			return all + [[esc, look.say("pack.shut"), "shut"]]
	return [[click, look.say("kit.uses")], [right, look.say("kit.moves")], [look.say("kit.drag"), look.say("kit.drops")], [esc, look.say("pack.shut"), "shut"]]


## T takes everything out of a boot, and from the dead. True if the key was for this.
func take_all() -> bool:
	if not mode() in ["boot", "dead"] or s.boot.count() < 1:
		return false
	s.wish({"do": "boot", "how": "all"})
	return true


func _pressed(id: String, button: int) -> void:
	if id == "weapon" and button == MOUSE_BUTTON_LEFT:
		s.swap()
	elif button != MOUSE_BUTTON_LEFT:
		return
	elif id == "all":
		take_all()
	elif id == "shut":
		s.cancel()
	elif id.begins_with("own."):
		s.press_own(id.trim_prefix("own."))


# ---------- one of one's own people

func _kit() -> void:
	var look = s.look
	var id: String = s.boot.id()
	var one: Dictionary = s.man(id)
	_card(k.beside(42), 62, 430, 212, s.photo_of(id), one, false)
	var all: Array = s.men()
	k.turn(0.2, 1260, 416)
	k.paper(640, 352, 1240, 126)
	var pitch := minf(153.0, 1210.0 / maxi(1, all.size()))
	for i in all.size():
		var x := 658 + i * pitch
		var m: Dictionary = all[i]
		k.text("own.%s.name" % m.id, x, 360, pitch - 8, 27, look.tame(m.get("name"), 40), 22.0, {"bold": true})
		var needs: String = look.text(m, "needs")
		var bad: bool = needs in s.squad.NEEDS or look.text(m, "is") in ["down", "dead"]
		k.text("own.%s.is" % m.id, x, 387, pitch - 8, 24, look.say("own.kinds." + look.text(look.dict(s.kinds, m.id), "kind", "rifleman")), 18.0)
		if bad:
			k.text("own.%s.needs" % m.id, x, 411, pitch - 8, 24, look.say("squad.is." + look.text(m, "is")) if look.text(m, "is") in ["down", "dead"] else look.say("gear.needs." + needs), 18.0, {"bold": true, "c": look.RED_INK})
		k.spot("own." + m.id, x - 10, 354, pitch, 120)
		if m.id == id:
			k.ring(x - 14, 356, minf(pitch, 146.0), 108)
	k.turn(0)
	_backpack(880, 520, 850, 556, 1.0, look.say("kit.your", {"what": look.thing_name(s.pack.worn()).to_lower()}) if s.pack.worn() != "" else "")
	k.label("pockets", 880, 872, [[look.say("kit.your_pockets"), true]], {"turn": -0.4})


func _store() -> void:
	var look = s.look
	k.label("pockets", 1396, 152, [[look.say("kit.your_pockets"), true]], {"turn": -0.6})
	var worn: String = s.pack.worn()
	var free: int = s.pack.holds().size() - s.pack.count()
	if worn != "":
		k.label("pack.name", 1396, 408, [[look.say("kit.your", {"what": look.thing_name(worn).to_lower()}), true], [look.say("kit.full" if free < 1 else "kit.free_one" if free == 1 else "kit.free", {"n": free}), false]], {"turn": 0.4, "most": 490.0})
	else:
		k.label("pack.name", 1396, 408, [[look.say("pack.none"), true]], {"turn": 0.4})
