extends RefCounted
## Six pockets, and beside them the place for a backpack. Here, in the backpack, in the carrier and in a boot the same holds:
## a left click uses a thing, a right click moves it to the other side that is open, and dragging puts it anywhere: onto a
## friend it is for them, onto the ground it is dropped.

const FAR := 8.0            # pixels until a press becomes a drag

var s
var p
var held := -1              # the pocket the mouse holds, or a place of the open backpack, counted on after the pockets
var from := Vector2.ZERO
var k                       # draws on the cloth, while the bag is open
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)
	p.let_go.connect(let_go)


func show(fresh: bool) -> void:
	var look = s.look
	var now := [look.list(s.me, "bag"), look.text(s.me, "state"), p.hovered, s.asking, s.asking_pocket, s.ways_open, s.is_torch_on(), look.text(look.dict(s.me, "weapon"), "missing"), s.bag_shows(), s.me.get("pack"), s.me.get("vest"), s.pack.open, s.vest.open, s.vest.blinks(0), s.vest.blinks(1), s.pack.swaps >= 0, s.bag.mode(), is_dragged()]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	if not s.bag_shows() or s.bag.is_open() and not s.bag.shows_own():          # hired men have none, and the place stays empty
		p.close()
		held = -1
		return
	if s.bag.is_open():
		_on_cloth()
		return
	var state: String = look.text(s.me, "state", "up")
	if state in ["down", "dead"]:					# what still helps then stands beside the time (screen/card.gd)
		p.close()
		held = -1
		return
	var g: Dictionary = s.bar
	var bag: Array = look.list(s.me, "bag")
	k.begin(p, s.b)
	var slim: bool = g.less
	for i in 6:
		var x: float = g.pockets + (i if slim else i % 3) * g.pitch
		var y := 1016.0 if slim else 880.0 + (i / 3) * 100
		var id := "pocket.%d" % (i + 1)
		var it: Dictionary = bag[i] if i < bag.size() and bag[i] is Dictionary else {}
		var thing: String = look.text(it, "thing")
		var w: float = g.pitch - 10
		var lit: bool = p.hovered == id and thing != "" or s.asking_pocket == i or s.asking == "drop" and thing != "" or s.ways_open and thing == "parts" or s.pack.swaps >= 0 or thing == "torch" and s.is_torch_on()
		if thing == "" and slim:
			_dashes(x + 20, y + 18, 26, 26, s.pack.swaps >= 0 or p.hovered == id and is_dragged())
		elif thing == "":
			_dashes(x + 14, y + 16, w - 24, 58, s.pack.swaps >= 0 or p.hovered == id and is_dragged())
		else:
			lay(k, id, x + (14 if slim else 8), y + 2, w - (8 if slim else 12), 52 if slim else 82, it, {"lit": lit, "bare": true, "count": false})
			var count := int(look.num(it, "count", 1))
			if count > 1 and not look.WEAPONS.has(thing):
				k.text(id + ".count", x + 20, y + (32 if slim else 58), w - (12 if slim else 20), 30 if slim else 34, str(mini(count, 999)), 18.0 if slim else 22.0, {"bold": true, "a": "right", "c": look.TEXT, "edge": true})
		k.text(id + ".key", x + 2, y - (2 if slim else 8), 24, 28, str(i + 1), 18.0, {"bold": true, "c": look.CAN, "edge": true})
		k.spot(id, x, y - 4, g.pitch - (0 if slim else 6), 68 if slim else 98)
	_back()
	k.done()


## An empty place: threads round where something would lie.
func _dashes(x: float, y: float, w: float, h: float, lit: bool) -> void:
	k.seam(x, y, w, h)
	if lit:
		k.patch(x, y, w, h, Color(s.look.CAN, 0.16))


## The backpack that is worn, its key and how full it is. The threads of one until somebody finds it.
func _back() -> void:
	var look = s.look
	var worn: String = s.pack.worn()
	var g: Dictionary = s.bar
	var lit: bool = p.hovered == "back"
	var x: float = g.back
	var w: float = g.back_w
	if g.less:
		if worn == "":
			_dashes(x + 28, 1026, 34, 34, false)
		else:
			k.thing(worn, x + w / 2.0, 1044, 50, {"lit": lit, "high": 52.0})
			k.text("back.key", x + 2, 1014, 24, 28, s.key_name("pack"), 18.0, {"bold": true, "c": look.CAN, "edge": true})
			k.text("back.full", x + 10, 1050, w - 10, 28, "%d/%d" % [s.pack.count(), s.pack.holds().size()], 18.0, {"bold": true, "a": "right", "c": look.DOWN if s.pack.count() == s.pack.holds().size() else look.TEXT, "edge": true})
		k.spot("back", x, 1010, w, 68)
		return
	if worn == "":
		_dashes(x + 16, 906, w - 32, 128, false)
		k.sign_("thing-no_pack", x + w / 2.0 - 24, 946, 48, look.OFF, 48.0)
	else:
		k.thing(worn, x + w / 2.0, 962, w, {"turn": 4.0, "lit": lit, "high": 150.0})
		k.text("back.key", x + 2, 872, 40, 28, s.key_name("pack"), 18.0, {"bold": true, "c": look.CAN, "edge": true})
		k.text("back.full", x + 10, 1026, w - 14, 32, "%d/%d" % [s.pack.count(), s.pack.holds().size()], 22.0, {"bold": true, "a": "right", "c": look.DOWN if s.pack.count() == s.pack.holds().size() else look.TEXT, "edge": true})
	k.spot("back", x, 872, w, 194)


## While the bag is open: a strip of six on the cloth, each with a dark edge that it looks out of, and its number below.
func _on_cloth() -> void:
	var look = s.look
	k.begin(p)
	var r: Rect2 = s.bag.pockets_at()
	var state: String = look.text(s.me, "state", "up")
	k.turn(-0.4, r.get_center().x, r.get_center().y)
	k.pouch(r.position.x, r.position.y, r.size.x, r.size.y)
	var pitch := (r.size.x - 20.0) / 6.0
	var low := r.position.y + r.size.y * (0.63 if r.size.y > 140 else 0.55)			# where the edges are
	for i in 6:
		var id := "pocket.%d" % (i + 1)
		var x := r.position.x + 10 + i * pitch
		var all: Array = look.list(s.me, "bag")
		var it: Dictionary = all[i] if i < all.size() and all[i] is Dictionary else {}
		var thing: String = look.text(it, "thing")
		var lit: bool = p.hovered == id and thing != "" or s.asking_pocket == i or s.asking == "drop" and thing != "" or state == "down" and thing == "stim" or s.pack.swaps >= 0
		lay(k, id, x + 4, r.position.y + 8, pitch - 8, low - r.position.y - 4, it, {"lit": lit, "off": state == "down" and thing != "stim", "count": false})
		k.patch(x + 4, low, pitch - 8, r.size.y * 0.14, Color("2f2b1c") if not lit else Color("55492a"))
		k.patch(x + 4, low, pitch - 8, 2, Color(1, 1, 1, 0.1))
		var count := int(look.num(it, "count", 1))
		var said := [[str(i + 1), true]]
		if thing == "":
			said.append([look.say("kit.empty_place"), false])
		elif count > 1:
			said.append(["× %d" % count, false])
		var n: int = k.px(20.0, 26.0)
		var w: float = k._parts_wide(said, n)
		k.parts(id + ".key", x + (pitch - minf(w, pitch - 6)) / 2.0, low + r.size.y * 0.14 + 1, 26, said, 20.0, {"c": look.ON_CLOTH, "edge": true, "most": pitch - 6})
		k.spot(id, x + 2, r.position.y + 4, pitch - 4, r.size.y - 8)
	k.turn(0)
	k.done()


## One thing in its place on the cloth, with its number beside it. o: lit, off, count (false: said elsewhere), size, bare (no spot).
func lay(on, id: String, x: float, y: float, w: float, h: float, it: Dictionary, o := {}) -> void:
	var look = s.look
	var thing: String = look.text(it, "thing")
	if thing != "":
		var gun: bool = look.WEAPONS.has(thing)
		var size: float = minf(w * (1.0 if gun else 0.94), 330.0 if gun else h * 0.98)
		var taken: bool = is_dragged() and number(id) == held
		on.thing(thing, x + w / 2.0, y + h / 2.0, size, {"lit": o.get("lit", false), "off": o.get("off", false) or taken, "high": h * 0.92})
		var count := int(look.num(it, "count", 1))
		if count > 1 and o.get("count", true) and not gun:
			on.text(id + ".count", x + 2, y + h - 25, w - 6, 26, "× %d" % mini(count, 9999), 20.0, {"bold": true, "a": "right", "c": look.ON_CLOTH, "edge": true})
	if not o.get("bare", false):
		on.spot(id, x, y, w, h)


## The place that a spot stands for, counted as the rules do: "pocket.1" is 0, "pack.0" is 6. -1: none.
func number(id: String) -> int:
	var n := id.get_slice(".", 1)
	if not n.is_valid_int():
		return -1
	return int(n) + {"pocket": -1, "pack": 6, "vest": s.vest.POUCH, "boot": s.boot.FROM}.get(id.get_slice(".", 0), -1000)


## What the mouse holds goes along under the pointer.
func carried() -> String:
	return thing(held) if is_dragged() else ""


func _at(n: int):
	var all: Array = s.look.list(s.me, "bag") if n < 6 else s.pack.holds() if n < s.vest.POUCH else s.vest.holds() if n < s.boot.FROM else s.boot.holds()
	n = n if n < 6 else n - 6 if n < s.vest.POUCH else n - s.vest.POUCH if n < s.boot.FROM else n - s.boot.FROM
	return all[n] if n >= 0 and n < all.size() else null


## What is in a pocket, or in a place of the backpack: those are counted on after the pockets. "" for nothing.
func thing(n: int) -> String:
	return s.look.text(_at(n), "thing")


## Would this go into the pockets without another one going out? The rules have the last word.
func has_room(what: String) -> bool:
	var most := int(s.look.num(s.look.dict(s.look.things, what), "stack", 1))
	for i in 6:
		if thing(i) == "" or thing(i) == what and int(s.look.num(_at(i), "count", 1)) < most:
			return true
	return false


func _pressed(id: String, button: int) -> void:
	if id == "back":
		if button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			s.pack.press()
	elif id == "chest":
		if button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			s.vest.press()
	elif button == MOUSE_BUTTON_LEFT:
		hold(int(id.get_slice(".", 1)) - 1)
	elif button == MOUSE_BUTTON_RIGHT and s.boot.is_open():
		s.boot.put(int(id.get_slice(".", 1)) - 1)
	elif button == MOUSE_BUTTON_RIGHT and s.vest.wants(thing(int(id.get_slice(".", 1)) - 1)):
		s.vest.put(int(id.get_slice(".", 1)) - 1)
	elif button == MOUSE_BUTTON_RIGHT and s.pack.worn() != "" and thing(int(id.get_slice(".", 1)) - 1) != "":
		s.pack.put(int(id.get_slice(".", 1)) - 1)


func hold(n: int) -> void:
	held = n
	from = s.pointer


func is_dragged() -> bool:
	return held >= 0 and thing(held) != "" and s.pointer.distance_to(from) > FAR


func let_go(id: String, _button: int, at: Vector2) -> void:
	var n := held
	held = -1
	if n < 0:
		return
	var boot: bool = n >= s.boot.FROM
	var pouch: bool = n >= s.vest.POUCH and not boot
	if at.distance_to(from) <= FAR or thing(n) == "":
		# a click uses it, wherever it lies
		var side = s.boot.p if boot else s.vest.p if pouch else s.pack.p if n >= 6 else p
		if side.spot_at(at) != id:
			return
		if boot and (not s.boot.kit().is_empty() or s.boot.is_dead()):		# of one of one's people, or of the dead
			s.boot.click(n)
			return
		if n >= 6 and s.pack.swaps >= 0:
			s.pack.swaps = -1
			s.refresh()
		else:
			s.use_pocket(n)
		return
	# from the pockets into the backpack and back, also onto the closed one
	var onto: String = p.spot_at(at) if p.covers(at) else ""
	if onto == "" and s.card.p.covers(at) and s.card.p.spot_at(at) == "chest":
		onto = "chest"
	if pouch:
		var there: String = s.pack.p.spot_at(at).get_slice(".", 1) if s.pack.open and s.pack.p.covers(at) else ""
		if onto.begins_with("pocket."):
			s.vest.take(n, int(onto.get_slice(".", 1)) - 1)
		elif there.is_valid_int():
			s.vest.take(n, 6 + int(there))
		elif p.covers(at) or s.pack.open and s.pack.p.covers(at) or s.card.p.covers(at):
			s.vest.take(n)
		return
	if onto == "chest" or s.vest.open and s.vest.p.covers(at):
		if boot:
			s.boot.take(n)
		elif s.vest.worn() != "":
			s.vest.put(n)
		return
	if boot:			# onto one place, onto the backpack or the pockets as a whole, or nowhere
		var deep: String = s.pack.p.spot_at(at).get_slice(".", 1) if s.pack.open and s.pack.p.covers(at) else ""
		if onto.begins_with("pocket."):
			s.boot.take(n, int(onto.get_slice(".", 1)) - 1)
		elif deep.is_valid_int():
			s.boot.take(n, 6 + int(deep))
		elif p.covers(at) or s.pack.open and s.pack.p.covers(at) or s.card.p.covers(at):
			s.boot.take(n)
		return
	if s.boot.is_open() and s.boot.p.covers(at):
		var place_in: String = s.boot.p.spot_at(at).get_slice(".", 1)
		s.boot.put(n, int(place_in) if place_in.is_valid_int() else -1)
		return
	if n < 6 and onto == "back":
		if s.pack.worn() != "":
			s.pack.put(n)
		return
	if n < 6 and s.pack.p.covers(at):
		var place_there: String = s.pack.p.spot_at(at).get_slice(".", 1)
		s.pack.put(n, 6 + int(place_there) if place_there.is_valid_int() else -1)
		return
	if n >= 6 and p.covers(at):
		if onto.begins_with("pocket."):
			s.wish({"do": "pack", "n": n, "into": int(onto.get_slice(".", 1)) - 1})
		return
	var friend: String = s.friends.at(at)
	if friend != "" and n < 6:
		s.wish({"do": "pocket", "n": n, "target": friend})
	elif s.card.p.covers(at) and n < 6:
		s.use_pocket(n)
	elif not s.under_pointer(at) or s.bag.p.visible and s.bag.p.spot_at(at) == "feet":
		s.wish({"do": "drop", "n": n})
