extends Control
## One player's screen: card, own people, map, pockets, hints, orders, friends, talk. It shows views, tells news and says wishes, as
## docs/BODY.md has them, and knows neither the rules nor the place where it all happens.
##
##     var screen = lib.of("screen/screen").new()
##     add_child(screen)                      # fills its parent
##     screen.setup(lib)
##     screen.set_scene(scene)                # for the map
##     screen.wished.connect(...)             # Dictionary, as under "Wishes" in docs/BODY.md
##     screen.show_view(view)                 # as often as there is one
##     screen.news(list)                      # after the view they belong to
##
## Clicks on the ground: whoever draws it takes them in _unhandled_input, which never sees one that hit a plate, or asks
## under_pointer(at) first. While `asking` isn't "", the next left click belongs to an order: give it to
## place_given(at, target). Esc and the right button end it here (the right button never reaches the ground then).
## Keys come through _unhandled_key_input. Where somebody else hears them first, set takes_keys = false and call key(event).

signal wished(wish: Dictionary)
signal wants_place(what: String)        ## an order needs a place or somebody on the ground; "" when it no longer does
signal map_pressed(at: Vector2)         ## a click on the map: the camera may go there
signal own_pressed(id: String, twice: bool, more: bool)     ## a click on one of one's own: choose them. Twice: follow them, too. More: Shift
signal folded(yes: bool)                ## the twelve orders were put away or taken out

## What an order can ask for on the ground, and what a target would be: "place", "being", "any".
const ASKS := {"move": "place", "attack": "any", "look": "place", "take": "being", "use": "being", "help": "being", "ride": "being", "throw": "any", "pocket": "being", "ability": "being"}
## Things that need to know where. Everything else is used where one stands.
const THROWN := ["bottle"]
## What only a role can do and who needs somebody or something for it. The signaller puts the set down on the spot, and
## the scout looks to where the pointer is.
const ABILITY_ASKS := {"medic": true, "driver": true}
const ABILITY_VERBS := ["drag", "pick"]
## By their place on the keyboard, so that they lie the same way under the hand on every one. What Defilade has a key for has the
## same one here. W, A, S, D, Q, E, Alt, Space and F1 to F4 are screen/steer.gd's.
const KEYS := {"do": KEY_F, "hold": KEY_H, "look": KEY_R, "fire": KEY_V, "throw": KEY_C, "heal": KEY_G, "pack": KEY_B, "call": KEY_J, "quiet": KEY_Z,
	"ability": KEY_N, "offer": KEY_Y, "goals": KEY_O, "traits": KEY_I, "torch": KEY_L, "all": KEY_K, "large_map": KEY_M, "people": KEY_U, "take_all": KEY_T}
## One key does all of these: whatever is beside the person.
const DOES := {"take": "do", "use": "do", "help": "do", "ride": "do"}
const NEAR := 3.5                       # metres from which F still walks to something
const HURT := 60.0                      # below this the hint says what heals

var look
var view := {}
var me := {}
var asking := ""                        # which order waits for a click
var asking_pocket := -1
var to_goal := false                    # the next order comes from the goal's sign at the edge. screen/steer.gd takes it
var takes_keys := true
var key_names := {}                     # physical key -> what is printed on it, only for tries
var pointer := Vector2.ZERO             # where the mouse is, from its events
var person_at := Vector2.INF            # where one's own person is in the window. Set by screen/steer.gd
var now := 0.0                          # time in the scene
var real := 0.0                         # seconds since the start
var turn := 0                           # views so far
var hurt := false
var chatting := false
var ways_open := false
var traits_open := false
var friend_down := false
var less := false            ## the setting "Show less"
var is_folded := true                   # only the few keys that do something now, instead of all twelve orders
var chosen: Array = []                  # ids of whoever is chosen, the first one fills the card. Empty: nobody
var follows := ""                       # whom the camera follows
var kinds := {}                         # data/hired.json: what hired men are and carry
var _men: Array = []
var _told := false                      # until somebody says who is chosen, it is the own person
var _heavy_said := false
var _free_until := 0.0
var _own_last := ""
var _own_when := -10.0

# where the pieces are
var top := 0                            # the card's upper edge. It stays where it is while nobody is chosen, so that the picture doesn't jump
var fy := 0                             # of the photo, which stands out above it
var roof := 0                           # windows stand above this
var hx := 0                             # the hints
var cx := 0
var cw := 0
var px := 0
var pw := 0
var ox := 0
var ow := 0
var x1 := 0
var b := 1.0                            # pixels for one unit of the bar and of the papers on the street, as in the art team's 1920 x 1080
var bar := {}                           # where its pieces are, in those units

var map
var large_map
var cloth                               # the bar's ground
var card
var pockets
var vest                                # the plate carrier on the card, and open
var boot                                # the open boot of a car
var pack                                # the backpack, while it is open
var bag                                 # the cloth on which all of them lie while the bag is open
var orders
var hints
var own
var edge                                # somebody of one's own who needs help outside of the picture
var fresh_thing                         # what came into a pocket for the first time
var friends
var purse                               # rubles and dollars, in the upper right corner
var hire                                # the table at which people are hired
var trade                               # buying, selling, and trading with a friend
var many                                # how many infected are in sight, once it is a crowd
var camps                               # what the nearest camp thinks of your group
var squad                               # who goes with whom, while the list is open
var talk
var tip
var window

var _lib
var _percent := 100.0
var _ready_ := false
var _hurt_until := 0.0
var _put_off := ""
var _longest := {}
var _names := {}
var _hint
var _refused := ""                      # the last "no", beside the pointer for a moment
var _refused_until := 0.0
var _refused_red := true				# a "no", or only an answer
var _shows_weapon                       # the weapon that was just changed to, beside the person
var _weapon_was = null
var _weapon_until := 0.0
var _weapon_last := ""
var _hint_last := []
var _covered := false                   # the bag lies over the bar
var _again := false
var _anew := true                       # everything has to be laid out again with the next view


func setup(lib) -> void:
	_lib = lib
	name = "Screen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	look = lib.of("screen/look").new()
	look.setup(lib)
	look.measure(Vector2(1920, 1080), 100.0)
	kinds = lib.json("data/hired").get("men", {})
	for part in ["cloth", "map", "friends", "card", "own", "bag", "pockets", "pack", "vest", "boot", "hints", "orders", "edge", "fresh_thing", "talk", "window", "purse", "squad", "trade", "hire", "camps", "many", "tip", "large_map"]:
		set(part, lib.of("screen/" + part).new())
		get(part).setup(self)
	_hint = new_sheet()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shows_weapon = new_sheet()
	_shows_weapon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for q in [card.p, own.p, hints.near, bag.p, pockets.p, pack.p, vest.p, boot.p, hints.p, orders.p, window.p, friends.p, edge.p, purse.p, squad.p, trade.p, hire.p]:
		q.over.connect(func(_id: String) -> void: _again = true)
	resized.connect(_lay)
	_ready_ = true
	_lay()


func new_sheet() -> Control:
	var p = _lib.of("screen/sheet").new()
	p.look = look
	add_child(p)
	return p


func set_scene(scene: Dictionary) -> void:
	map.set_scene(scene)
	large_map.set_scene()
	hire.set_scene(scene)
	talk.said.clear()
	talk.notes.clear()
	fresh_thing.begin()
	_longest.clear()
	_put_off = ""
	cancel_place()
	refresh(true)


## What this window wants in the save: the map as this person has seen it, and the marks on it (together/window_part.gd).
func kept() -> Dictionary:
	if map.scene.is_empty():
		return {}
	var out := {"scene": look.text(map.scene, "id"), "map": map.seen(), "sheet": PackedByteArray(), "pins": PackedVector2Array(large_map.marks)}
	if large_map.sheet != null:
		out.sheet = large_map.sheet.seen()
	return out


## And back, after set_scene. {} from a save that has none yet: then the map begins dark.
func take_kept(part) -> void:
	part = _lib.of("together/window_part").clean(part)
	if part.is_empty() or part.scene != look.text(map.scene, "id"):
		return
	map.take_seen(part.map)
	if large_map.sheet != null:
		large_map.sheet.take_seen(part.sheet)
		large_map.marks.assign(Array(part.pins))
	refresh(true)


## 100 to 150. Everything that holds letters grows with them.
func set_text(percent: float) -> void:
	_percent = clampf(percent, 100.0, 150.0)
	_lay()


## "Show less": one low line at the lower edge instead of the whole bar. Whoever is down gets all of it, whatever they chose.
func show_less(yes: bool) -> void:
	if less != yes:
		less = yes
		_lay()


func is_slim() -> bool:
	return less and look.text(me, "state", "up") not in ["down", "dead"]


func fold_orders(yes: bool) -> void:
	if is_folded != yes:
		is_folded = yes
		refresh(true)


## The button and its key.
func fold_all() -> void:
	fold_orders(not is_folded)
	folded.emit(is_folded)


## What screen/hand.gd knows: `chosen` and `follows`.
func show_chosen(ids: Array, whom := "") -> void:
	if not _told or ids != chosen or whom != follows:
		_told = true
		chosen = ids.duplicate()
		follows = whom
		refresh()


func my_id() -> String:
	return look.text(me, "id", "me")


## One's hired men, as the view has them.
func men() -> Array:
	return _men


func man(id: String) -> Dictionary:
	for m in men():
		if m.id == id:
			return m
	return {}


func chosen_men() -> Array:
	return men().filter(func(m) -> bool: return m.id in chosen)


## Only hired men are chosen: orders go to them, and what one's own person could do right now doesn't matter.
func only_men() -> bool:
	return not chosen.is_empty() and not my_id() in chosen


## Whose card stands there: an id of one's own, "" for nobody.
func who_shows() -> String:
	return chosen[0] if not chosen.is_empty() else ""


## Whether the pockets and what is worn stand there: with one's own card, and beside the things of one of one's people.
func bag_shows() -> bool:
	return true


## How much larger than usual the letters are: 1 to 1.5.
func larger() -> float:
	return _percent / 100.0


func has_tabs() -> bool:
	return not men().is_empty()


## The name of somebody's painted face.
func painted(id: String) -> String:
	return look.face_art(look.text(me, "role")) if id == my_id() else id if look.faces.has(id) else "man"


## Whose photograph stands for somebody: a player's is the one of their part. Without a file kit.gd draws a grey figure.
func photo_of(id: String) -> String:
	if id == my_id():
		return look.face_art(look.text(me, "role"))
	for f in look.list(view, "friends"):
		if f is Dictionary and look.text(f, "id") == id:
			return look.face_art(look.text(f, "role"))
	return id


func press_own(id: String, more := false) -> void:
	var twice := id == _own_last and real - _own_when < 0.4
	_own_last = id
	_own_when = real
	own_pressed.emit(id, twice, more and not twice)


## A click on a hint or an order.
func press(id: String) -> void:
	match id:
		"fold": fold_all()
		"key.map":
			if map.scene.has("land"):
				large_map.open(true)
			else:
				tell(look.say("hints.map_is_there"))
		"key.people":
			if men().is_empty():
				tell(look.say("hints.no_people"))
			else:
				squad.press()
		"key.pack": pack.press()
		"key.trade": trade_near()
		"now.swap": swap()
		"now.torch": torch()
		"men.follow": wish({"do": "follow"})
		"men.fire": men_fire()
		_: order(id.get_slice(".", 1))


## Whether whoever is chosen shoots without being told. If one of them doesn't, all may. Otherwise none.
func men_fire() -> void:
	if chosen.is_empty():
		wish({"do": "go", "at": [0, 0]})        # says that nobody is chosen
		return
	wish({"do": "hold_fire" if may_fire() else "fire"})
	if my_id() in chosen:
		tell(look.say("said.holds_fire" if may_fire() else "said.fires"), false)


func may_fire() -> bool:
	return chosen_men().all(func(m) -> bool: return m.get("fire") is bool and m.fire) and not (my_id() in chosen and me.get("holds_fire") is bool and me.holds_fire)


## How far this weapon shoots.
func reach_of(weapon: String) -> float:
	return look.num(look.dict(_lib.json("data/weapons"), weapon), "far", 0.0)


func is_torch_on() -> bool:
	return "torch" in look.list(me, "conditions")


func has_lights_on() -> bool:
	return look.list(view, "orders").any(func(o) -> bool: return look.text(o, "id") == "quiet" and look.text(o, "state") == "on")


## What there is to do just now: the newest open goal that has a place, as body_yard/way.gd marks it, else the newest open one.
func goal() -> Dictionary:
	var open: Array = look.list(view, "goals").filter(func(q) -> bool: return q is Dictionary and not (q.get("done") is bool and q.done) and look.text(q, "text") != "")
	var placed := open.filter(func(q) -> bool: return look.place(q.get("at")).is_finite())
	return placed[-1] if not placed.is_empty() else open[-1] if not open.is_empty() else {}


## Plates that marks at the edge of the window go around.
func plates() -> Array:
	var all := []
	for q in [friends.p, talk.what, talk.g, talk.p, talk.o, talk.t, many.p, own.p, camps.p, orders.p, fresh_thing.p, tip.p, window.p, map.p, card.p]:
		if q.visible:
			all.append_array(q.solid)
	return all


func torch_at() -> int:
	for i in 6:
		if pockets.thing(i) == "torch":
			return i
	return -1


func torch() -> void:
	if not look.dict(me, "car").is_empty():
		order("quiet")                  # the car's lights: L is always light
		return
	var n := torch_at()
	if n < 0:
		tell(look.say("said.torch_in_pack" if pack.holds().any(func(b) -> bool: return look.text(b, "thing") == "torch") else "said.no_torch"))
	else:
		wish({"do": "pocket", "n": n})


func _lay() -> void:
	if not _ready_ or size.x < 64 or size.y < 64:
		return
	look.measure(size, _percent)
	_names.clear()
	var m: Dictionary = look.m
	cw = m.pad + m.face + 16 + m.c1 + 20 + m.c2 + m.pad
	pw = 4 * m.pocket + 4 * m.g + 1 + 2 * m.pad - 4
	# Everything is as the art team drew it, 1920 wide. On a small window, or with larger letters, the bar takes more of it
	# instead of shrinking with it, and its pieces move together: at 1500 it is as narrow as it gets.
	var fit := minf(size.x / 1920.0, size.y / 1080.0)
	b = maxf(fit, minf(maxf(fit * larger(), 0.78), size.x / 1520.0))
	var wide := size.x / b
	var t := clampf((1920.0 - wide) / 400.0, 0.0, 1.0)
	var off := maxf(0.0, (wide - 1920.0) / 2.0)
	bar = {"less": is_slim(), "wide": wide, "tight": t, "map": lerpf(256, 216, t)}
	bar.paper = 10.0 + bar.map + lerpf(24, 14, t) + off
	bar.paper_w = lerpf(438, 376, t)
	bar.gun = bar.paper + bar.paper_w + lerpf(24, 14, t)
	bar.gun_w = lerpf(378, 306, t)
	bar.pockets = bar.gun + bar.gun_w + lerpf(16, 10, t)
	bar.pitch = lerpf(102, 88, t)
	bar.back = bar.pockets + 3.0 * bar.pitch + 2.0
	bar.back_w = lerpf(134, 108, t)
	bar.keys = maxf(bar.back + bar.back_w + 10, wide - 264.0 - lerpf(14, 8, t))
	bar.keys_w = wide - bar.keys - lerpf(14, 8, t)
	if bar.less:                    # one line, its places from the right: the word for all orders, the backpack, the pockets
		bar.map = 48.0
		bar.keys_w = 118.0
		bar.keys = wide - 22.0 - bar.keys_w
		bar.back_w = 78.0
		bar.back = bar.keys - lerpf(100, 10, t) - bar.back_w
		bar.pitch = lerpf(71, 60, t)
		bar.pockets = bar.back - 6.0 * bar.pitch - 4.0
		bar.paper = 164.0
		bar.gun_w = lerpf(240, 210, t)
		bar.gun = lerpf(860, 590, t) + off
	m.map = roundi(bar.map * b)
	ow = 4 * m.cellw + 3 * m.g + 2 * m.pad
	top = roundi(size.y - (74.0 if bar.less else 210.0) * b)
	fy = roundi(size.y - (84.0 if bar.less else 222.0) * b)
	roof = fy
	ox = m.w - ow
	cx = roundi(bar.paper * b)
	cw = roundi((bar.gun + bar.gun_w - bar.paper) * b)
	px = roundi(bar.pockets * b)
	pw = roundi((bar.back + bar.back_w - bar.pockets) * b)
	hx = mini(roundi(bar.keys * b), m.w - 2 * m.hintw - m.g)
	x1 = roundi((bar.paper + 20) * b)
	window.top = roof - 10
	refresh(true)


# ---------- what comes in

func show_view(given: Dictionary) -> void:
	view = given
	me = look.dict(view, "me")
	now = look.num(view, "time", now)
	turn += 1
	_men = look.list(me, "men").filter(func(m) -> bool: return m is Dictionary and look.text(m, "id") != "").slice(0, 20)
	if not _told:
		chosen = [my_id()]
		follows = my_id()
	friend_down = look.list(view, "friends").any(func(f) -> bool: return look.text(f, "state") == "down")
	if view.get("choice") == null:
		_put_off = ""
	if look.text(me, "state") != "down":
		_longest.erase("me")
		_longest.erase("own." + my_id())
	for f in look.list(view, "friends"):
		if look.text(f, "state") != "down":
			_longest.erase("friend." + look.text(f, "id"))
	for m in men():
		if look.text(m, "is") != "down":
			_longest.erase("own." + m.id)
	if not _heavy_said and "laden" in look.list(me, "conditions"):
		_heavy_said = true
		talk.note(look.say("said.laden"), look.WARN)
	var state: String = look.text(me, "state", "up")
	if state == "grabbed":
		_free_until = real + 0.8
	var weapon: String = look.text(look.dict(me, "weapon"), "id")
	if _weapon_was != null and weapon != _weapon_was and weapon != "":
		_weapon_until = real + 1.2
	_weapon_was = weapon
	if state != "up" and ways_open:
		ways_open = false
	if state == "dead" and asking != "":
		cancel_place()
	refresh()


## Whatever lies over the lower part of the window and covers the bar: a table, or the open bag. null for nothing.
func table():
	for part in [trade, hire, squad, bag]:
		if part.is_open():
			return part
	return null


## A part has changed its size, and others stand beside it: all are drawn anew with the next view.
func again() -> void:
	_anew = true


func refresh(fresh := false) -> void:
	_anew = _anew or fresh
	if not _ready_ or view.is_empty():
		return
	fresh = _anew
	_anew = false
	if bar.less != is_slim():
		_lay()              # draws everything itself
		return
	boot.look_after()
	pack.look_after()
	many.count()
	var on_top = table()
	var covers: bool = on_top != null
	if covers != _covered:
		_covered = covers
		fresh = true
	roof = roundi(size.y - (1080.0 - on_top.top()) * minf(size.x / 1920.0, size.y / 1080.0)) if covers else fy
	cloth.show(fresh)
	if covers:
		cloth.p.close()
	map.show(fresh)
	map.p.visible = not covers and map.p.visible
	large_map.show()
	if covers and on_top.top() < 300.0:
		friends.p.close()
	else:
		friends.show(fresh)
	bag.show(fresh)
	for part in [pockets, pack, vest, boot]:
		if covers and on_top != bag:
			part.p.close()
		else:
			part.show(fresh)
	for part in [card, orders, own, hints, tip]:
		if covers:
			part.p.close()
			if part == hints:
				hints.near.close()
		else:
			part.show(fresh)
	fresh_thing.show(fresh)
	if covers:
		fresh_thing.p.close()
	window.show(fresh)
	if not covers:
		hints.place()           # rests while the window says the same
	camps.show(fresh)
	many.show(fresh)
	if covers:
		many.p.close()
	talk.show(fresh)
	purse.show(fresh)
	squad.show(fresh)
	trade.show(fresh)
	hire.show(fresh)


func news(list: Array) -> void:
	for n in list:
		if not n is Dictionary:
			continue
		match look.text(n, "kind"):
			"say":
				if look.text(n, "how") in ["radio", "over", "text", "all"]:
					talk.hear(n)
			"plate": vest.hit(int(look.num(n, "side", 0)))
			"no": tell(look.text(n, "text"))
			"found":
				var thing: String = look.thing_name(look.text(n, "thing", "other"))
				var count := int(look.num(n, "count", 1))
				var said: String = look.say("found.one", {"thing": thing}) if count < 2 else look.say("found.many", {"thing": thing, "n": count})
				if count > 1 or not fresh_thing.is_new(look.text(n, "thing")):		# or its paper says it, with what it is for
					talk.note(look.say("found.in_pack", {"what": said}) if n.get("pack") is bool and n.pack else said, look.TEXT)
			"money":
				var more := int(look.num(n, "more", 0))
				if more != 0:
					purse.change(look.text(n, "money", "rub"), more)
			"dealt":
				trade.dealt()
				talk.note(look.say("trade.done"), look.HEALTH)
			"handed":
				if look.text(n, "to") == "":
					talk.note(look.say("squad.stays", {"who": look.text(n, "name")}), look.WARN)
				else:
					talk.note(look.say("squad.handed_you" if look.text(n, "to") == my_id() else "squad.handed", {"who": look.text(n, "name"), "to": names().get(look.text(n, "to"), "?")}), look.TEXT)
			"camp_heard": talk.note(look.say("camps.heard", {"name": look.text(n, "who")}), look.TEXT)
			"mood":
				if n.get("worse") == true and look.has("morale.worse." + look.text(n, "is")):
					talk.note(look.say("morale.worse." + look.text(n, "is")), look.WARN)
			"quarrel":
				var two: Array = look.list(n, "who")
				if two.size() == 2 and look.text(n, "is") in ["words", "fists", "parted", "left"]:
					talk.note(look.say("morale." + look.text(n, "is"), {"a": look.tame(two[0], 40), "b": look.tame(two[1], 40)}), look.WARN if look.text(n, "is") in ["words", "fists"] else look.TEXT)
			"trust":
				if look.text(n, "band") in ["low", "leaves"]:
					talk.note(look.say("squad." + look.text(n, "band"), {"who": look.text(n, "name")}), look.WARN)
			"hit":
				if look.text(n, "who") == look.text(me, "id", "?"):
					_hurt_until = real + 0.35
					hurt = true
					_again = true


## A sentence for the player, such as why something didn't work: beside the pointer, where they are looking, and a long one
## above the card. Never in both places.
func tell(text: String, refuses := true) -> void:
	if text.length() > 64 or asking != "" or pockets.is_dragged():		# no room beside the pointer
		if squad.is_open():
			squad.answer(text)
		else:
			talk.note(text, look.WARN if refuses else look.TEXT)
		return
	_refused = look.tame(text, 64)
	_refused_until = real + 2.4
	_refused_red = refuses


func _process(dt: float) -> void:
	real += dt
	if hurt and real > _hurt_until:
		hurt = false
		_again = true
	if _again:
		_again = false
		refresh()
	if _ready_:
		talk.fade()
		fresh_thing.tick(dt)
		_point()
		_show_weapon()


# ---------- what goes out

func wish(w: Dictionary) -> void:
	wished.emit(w)


static func _flat(at: Vector2) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]


## F: whatever stands beside its hint. Out of a grip first, then a friend who is down, then what is beside one, then the nearest
## thing a few steps away.
func do_it() -> void:
	if asking != "":
		cancel_place()
	var state: String = look.text(me, "state", "up")
	if only_men():
		if state == "down" or men().any(func(m) -> bool: return look.text(m, "is") == "down"):
			order("help")
		else:
			tell(look.say("said.not_theirs", {"key": "F1"}))
	elif state == "grabbed":
		wish({"do": "attack"})                  # each time a little more free
	elif real < _free_until:                    # who is just free pressed once too often
		pass
	elif state == "down":
		wish({"do": "heal"} if stim_at() >= 0 else {"do": "call"})
	elif not look.dict(me, "car").is_empty():
		order("ride")
	elif friend_down:
		order("help")
	else:
		var n: int = window.keys_for(look.list(look.dict(view, "at_hand"), "verbs")).find("do")
		var there := {} if n >= 0 else near_thing()
		if n >= 0:
			do_verb(n)
		elif not there.is_empty():
			wish({"do": "use", "target": there.id, "how": ""})
		else:
			var verbs: Array = look.list(look.dict(view, "at_hand"), "verbs")
			tell(look.text(verbs[0], "why", look.say("said.nothing_near")) if not verbs.is_empty() and verbs[0] is Dictionary else look.say("said.nothing_near"))


## The nearest thing within a few steps that one could take or search: {"id", "word"}. {} for none.
func near_thing() -> Dictionary:
	var here: Vector2 = look.place(me.get("at"))
	var best := {}
	var least := NEAR
	if not here.is_finite():
		return best
	for kind in ["things", "spots"]:
		var all: Dictionary = look.dict(view, kind)
		for id in all:
			var x: Dictionary = all[id] if all[id] is Dictionary else {}
			var at: Vector2 = look.place(x.get("at"))
			if not at.is_finite() or x.get("searched") is bool and x.searched or at.distance_to(here) >= least:
				continue
			least = at.distance_to(here)
			best = {"id": id, "word": "take" if kind == "things" else "search" if look.text(x, "kind") == "search" else "use"}
	return best


## Something to throw, wherever it is: then the click says where to.
func throw_first() -> void:
	if asking == "throw":
		cancel_place()
		return
	for n in pack.POCKETS + pack.holds().size():
		if pockets.thing(n) in THROWN:
			ask("throw", n)
			return
	tell(look.say("said.nothing_to_throw"))


## Whether there is something that would help somebody who is hurt.
func can_heal() -> bool:
	return range(pack.POCKETS + pack.holds().size()).any(func(n) -> bool: return pockets.thing(n) in ["dressing", "tin"])


## One of the twelve orders, by click, and those that have a key by it.
func order(id: String) -> void:
	var given: Dictionary = orders.states.get(id, {})
	var state: String = look.text(given, "state", "can")
	if asking == id:                                # the same key again: never mind
		cancel_place()
		return
	if state == "off":
		var why: String = look.tame(given.get("why"), 160)
		tell(why if why != "" else look.say("said.not_now"))
		return
	var car: Dictionary = look.dict(me, "car")
	if only_men() and id in ["help", "ride"]:       # what is at one's own hand is nothing to them
		if id == "ride":
			men_fire()
		elif look.text(me, "state") == "down":
			wish({"do": "help", "target": my_id()})
		else:
			var fallen := men().filter(func(m) -> bool: return look.text(m, "is") == "down")
			if fallen.size() == 1:
				wish({"do": "help", "target": fallen[0].id})
			else:
				ask("help")
		return
	match id:
		"do": do_it()
		"heal": wish({"do": "heal"})
		"throw": throw_first()
		"fire": men_fire()
		"attack":
			if look.text(me, "state") == "grabbed" and not only_men():
				wish({"do": "attack"})          # each time a little more free
			elif real >= _free_until:        # who is just free pressed once too often, and has no time for a question
				ask(id)
		"hold":
			cancel_place()
			wish({"do": "hold"})
		"call": wish({"do": "call"})
		"quiet":
			if car.is_empty():
				wish({"do": "stance", "to": "walk" if look.text(me, "stance") == "creep" else "creep"})
			else:
				wish({"do": "use", "target": look.text(car, "id"), "how": "lights"})
		"drive":
			if car.is_empty():
				_from_hand("drive", "ride")
			else:
				wish({"do": "use", "target": look.text(car, "id"), "how": "drive"})
		"ride":
			if car.is_empty():
				_from_hand("ride", "ride")
			else:
				wish({"do": "use", "target": look.text(car, "id"), "how": "leave"})
		"take": _from_hand("take", "take")
		"use": _from_hand("use", "use")
		"help":
			var all: Array = look.list(view, "friends").filter(func(f) -> bool: return look.text(f, "state") == "down")
			if all.is_empty():
				if not _from_hand("help", ""):
					tell(look.say("said.nobody_down"))
			elif all.size() == 1:
				wish({"do": "help", "target": look.text(all[0], "id")})
			else:
				ask("help")
		"drop":
			var on: String = card.p.hovered if card.p.hovered == "chest" else pockets.p.hovered if pockets.p.hovered != "" else pack.p.hovered if pack.p.hovered != "" else vest.p.hovered
			if on == "chest" and vest.worn() != "":
				wish({"do": "vest", "how": "drop"})
			elif on == "back" and pack.worn() != "":
				wish({"do": "pack", "how": "drop"})
			elif on.begins_with("pocket."):
				drop_place(int(on.get_slice(".", 1)) - 1)
			elif on.begins_with("vest."):
				if on.get_slice(".", 1).is_valid_int():
					vest.take(vest.POUCH + int(on.get_slice(".", 1)))
			elif on.get_slice(".", 1).is_valid_int():
				drop_place(pack.POCKETS + int(on.get_slice(".", 1)))
			else:
				ask("drop")
		_: ask(id)


## The verb of what is at hand that belongs to this order. Otherwise the player shows what is meant.
func _from_hand(id: String, else_ask: String) -> bool:
	var hand: Dictionary = look.dict(view, "at_hand")
	var verbs: Array = look.list(hand, "verbs")
	var n: int = -1
	for i in verbs.size():
		if n < 0 and window.kind_of(verbs[i]) == id:
			n = i
	if n >= 0:
		do_verb(n)
		return true
	if else_ask != "":
		ask(else_ask)
	return false


## Which of the verbs at hand does one of these, or -1.
func verb_for(hows: Array) -> int:
	var verbs: Array = look.list(look.dict(view, "at_hand"), "verbs")
	for i in verbs.size():
		if verbs[i] is Dictionary and look.text(verbs[i], "how") in hows:
			return i
	return -1


func do_verb(n: int) -> void:
	var hand: Dictionary = look.dict(view, "at_hand")
	var verbs: Array = look.list(hand, "verbs")
	if n < 0 or n >= verbs.size() or not verbs[n] is Dictionary:
		return
	var v: Dictionary = verbs[n]
	if v.get("can") is bool and not v.can:
		tell(look.text(v, "why", look.say("said.not_now")))
	elif look.WEAPONS.has(look.text(v, "how")):       # a weapon is for good, so the player sees both first
		window.pick = maxi(0, ways().ways.find(v.how))
		ways_open = true
		refresh()
		window.pick = maxi(0, ways().ways.find(v.how))
		refresh()
	elif look.text(v, "how") == "help":
		wish({"do": "help", "target": look.text(hand, "target")})
	else:
		wish({"do": "use", "target": look.text(hand, "target"), "how": look.text(v, "how")})


func use_pocket(n: int) -> void:
	if asking == "drop":
		drop_place(n)
		return
	if pack.swaps >= 0 and n >= 0 and n < pack.POCKETS:
		pack.swap_with(n)
		return
	var thing: String = pockets.thing(n)
	if thing == "":
		if n >= 0:
			tell(look.say("said.empty_pocket"))
	elif asking == "pocket" and asking_pocket == n:
		cancel_place()
	elif thing in THROWN and n < vest.POUCH:
		ask("throw", n)
	elif thing == "parts" and not ways().ways.is_empty():
		open_ways()
	else:
		cancel_place()
		wish({"do": "pocket", "n": n})


func drop_place(n: int) -> void:
	cancel_place()
	if pockets.thing(n) == "":
		tell(look.say("said.empty_pocket"))
	else:
		wish({"do": "drop", "n": n})


func swap() -> void:
	if look.text(look.dict(me, "other"), "id") == "":
		tell(look.say("said.no_other"))
	else:
		wish({"do": "swap"})


func ability() -> void:
	var mine: Dictionary = look.dict(me, "ability")
	if look.text(mine, "state") == "off":
		tell(look.tame(mine.get("why"), 160) if look.text(mine, "why") != "" else look.say("said.not_now"))
	elif asking == "ability":
		cancel_place()
	elif ABILITY_ASKS.get(look.text(me, "role"), false) and look.text(mine, "state") != "on":
		if not _from_hand("ability", ""):
			ask("ability")
	else:
		wish({"do": "ability"})


## T: with whoever is beside you and trades, or with a friend who stands here.
func trade_near() -> void:
	var with := who_trades()
	if with.is_empty():
		tell(look.say("hints.nobody_trades"))
	else:
		wish(with)


## The wish that begins a trade with whoever is there for it, or {}.
func who_trades() -> Dictionary:
	var hand: Dictionary = look.dict(view, "at_hand")
	for v in look.list(hand, "verbs"):
		if look.text(v, "how").get_slice(" ", 0) in ["trade", "buy"]:
			return {"do": "use", "target": look.text(hand, "target"), "how": v.how}
	var here: Vector2 = look.place(me.get("at"))
	for f in look.list(view, "friends"):
		var there: Vector2 = look.place(look.dict(look.dict(view, "seen"), look.text(f, "id")).get("at"))
		if there.is_finite() and here.is_finite() and there.distance_to(here) < 6.0 and look.text(f, "state", "up") == "up":
			return {"do": "trade", "how": "open", "target": f.id}
	return {}


func friend_pressed(id: String) -> void:
	if asking in ["pocket", "help", "ability", "throw"]:
		place_given(Vector2.INF, id)
		return
	for f in look.list(view, "friends"):
		if look.text(f, "id") == id:
			if look.text(f, "state") == "down":
				wish({"do": "help", "target": id})
			else:
				var at: Vector2 = where_is(id)
				if at.is_finite():
					map_pressed.emit(at)


## Where a friend is, as far as this person knows: seen, or heard with an error. INF if neither.
func where_is(id: String) -> Vector2:
	var at: Vector2 = look.place(look.dict(look.dict(view, "seen"), id).get("at"))
	if not at.is_finite():
		for f in look.list(view, "friends"):
			if look.text(f, "id") == id:
				at = look.place(look.dict(f, "heard").get("at"))
	return at


## "a", "b" or "c": the shape and colour of a friend, for the map, the plates and above their head. "" for nobody of ours.
func patch_of(id: String) -> String:
	var all: Array = look.list(view, "friends")
	for i in mini(all.size(), 3):
		if look.text(all[i], "id") == id:
			return look.PATCHES[i]
	return ""


func map_was_pressed(at: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		if asking != "" and ASKS.get(asking, "") in ["place", "any"]:
			place_given(at)
		else:
			map_pressed.emit(at)
	elif button == MOUSE_BUTTON_RIGHT:
		if asking != "":
			cancel_place()
		else:
			wish({"do": "go", "at": _flat(at), "run": false})


# ---------- asking for a place

func ask(what: String, pocket := -1) -> void:
	ways_open = false
	asking = what
	asking_pocket = pocket
	refresh()
	wants_place.emit(what if what != "drop" else "")


## The click the order waited for. `target` is the id of whoever or whatever was hit, "" for the bare ground.
func place_given(at: Vector2, target := "") -> void:
	var what := asking
	var pocket := asking_pocket
	if what == "" or what == "drop":
		return
	if target == "" and (not at.is_finite() or ASKS.get(what, "any") == "being"):
		return                                      # still waits: that was nobody
	cancel_place()
	var to := {"target": target} if target != "" and ASKS.get(what, "any") != "place" else {"at": _flat(at)}
	var w := {}
	match what:
		"move": w = {"do": "go", "run": false}
		"attack": w = {"do": "attack"}
		"look": w = {"do": "look", "keep": true}
		"take", "use", "ride": w = {"do": "use", "how": ""}
		"help": w = {"do": "help"}
		"throw", "pocket": w = {"do": "pocket", "n": pocket}
		"ability": w = {"do": "ability"}
	w.merge(to)
	if w.has("at") or w.has("target"):
		wish(w)


func cancel_place() -> void:
	if asking != "":
		asking = ""
		asking_pocket = -1
		refresh()
		wants_place.emit("")


# ---------- windows

func open_ways() -> void:
	if ways().ways.is_empty() or look.text(me, "state", "up") != "up":
		return
	cancel_place()
	ways_open = not ways_open
	refresh()


## What a weapon can become: {"id", "ways", "missing", "target"}. `target` is the workbench if the person stands at one,
## and then the ways are the bench's, also for the weapon that isn't in the hands just now.
func ways() -> Dictionary:
	var weapon: Dictionary = look.dict(me, "weapon")
	var hand: Dictionary = look.dict(view, "at_hand")
	var at_bench := []
	var missing := ""
	for v in look.list(hand, "verbs"):
		if look.WEAPONS.has(look.text(v, "how")):
			at_bench.append(v.how)
			if v.get("can") is bool and not v.can:
				missing = "parts"
	if at_bench.is_empty():
		return {"id": look.text(weapon, "id"), "ways": look.list(weapon, "ways"), "missing": look.text(weapon, "missing"), "target": ""}
	var id: String = look.text(weapon, "id")
	if look.list(weapon, "ways").is_empty() and look.text(look.dict(me, "other"), "id") != "":
		id = look.text(look.dict(me, "other"), "id")
	return {"id": id, "ways": at_bench, "missing": missing, "target": look.text(hand, "target")}


## A question can be for somebody else. Then one only sees that it is being asked.
func is_mine(choice: Dictionary) -> bool:
	return not (choice.get("mine") is bool and not choice.mine)


func is_put_off(choice: Dictionary) -> bool:
	return _put_off != "" and _put_off == str(choice.get("id"))


func offers() -> Array:
	var all := []
	var choice: Dictionary = look.dict(view, "choice")
	if not choice.is_empty() and is_mine(choice) and is_put_off(choice):
		all.append({"id": "?", "label": look.say("choice.waiting") + ": " + look.tame(choice.get("text"), 80)})
	for o in look.list(view, "offers").slice(0, 3):
		if o is Dictionary:
			all.append({"id": look.text(o, "id"), "label": look.tame(o.get("label"), 120)})
	return all


func take_offer(id: String) -> void:
	if id == "?":
		_put_off = ""
		refresh()
	else:
		wish({"do": "choose", "id": id, "n": 0})


func confirm() -> void:
	match window.kind:
		"chat": window.send()
		"ways":
			var all := ways()
			if all.missing != "":
				tell(look.say("card.needs", {"what": look.thing_name(all.missing).to_lower()}))
			elif all.target == "":
				tell(look.say("ways.bench"))
			elif window.pick < all.ways.size():
				ways_open = false
				wish({"do": "use", "target": all.target, "how": all.ways[window.pick]})
				refresh()
		"choice":
			if window.boxes > 0:
				wish({"do": "choose", "id": str(look.dict(view, "choice").get("id")), "n": window.pick})


## Esc and "Not now". True if there was something to end.
func cancel() -> bool:
	if chatting:
		end_chat()
	elif asking != "":
		cancel_place()
	elif window.kind == "ways":
		ways_open = false
		refresh()
	elif hire.is_open():
		hire.shut()
	elif trade.is_open():
		trade.shut()
	elif squad.is_open():
		squad.back()
	elif pack.swaps >= 0:
		pack.swaps = -1
		refresh()
	elif boot.is_open():
		boot.shut()
	elif pack.open:
		pack.shut()
	elif window.kind == "choice":
		_put_off = str(look.dict(view, "choice").get("id"))
		refresh()
	elif traits_open:
		traits_open = false
		refresh()
	elif purse.is_open():
		purse.press()
	else:
		return false
	return true


## Only one table lies there at a time. A key that opens another one clears the one that lies there. F, which opened it,
## shuts it again: then this is all it does.
func clear_table(what: String) -> bool:
	if what not in ["do", "pack", "people"]:
		return false
	for part in [hire, trade]:
		if part.is_open():
			part.shut()
			return what == "do"
	if what == "pack" and squad.is_open():
		squad.press()
	elif what == "people" and not men().is_empty() and not squad.is_open():
		if boot.is_open():
			boot.shut()
		pack.shut()
	return false


func show_traits() -> void:
	traits_open = not traits_open
	refresh()


func start_chat() -> void:
	cancel_place()
	ways_open = false
	chatting = true
	refresh()
	window.typing.text = ""
	window.typing.grab_focus()


func end_chat() -> void:
	chatting = false
	window.typing.release_focus()
	refresh()


# ---------- keys and mouse

## What is printed on a key of this keyboard: on a German one Quiet is Y and the offer Z.
func key_name(what: String) -> String:
	what = DOES.get(what, what)
	if what.begins_with("+"):
		return "⇧" + key_name(what.substr(1)) if look.normal.has_char(0x21e7) else "Shift " + key_name(what.substr(1))
	if what == "swap":
		return look.say("keys.tab")
	if not KEYS.has(what):
		return ""                       # by a click only
	if not _names.has(what):
		var k: int = KEYS[what]
		var said: int = key_names.get(k, 0)
		if said == 0:
			said = k
			if DisplayServer.get_name() != "headless":
				var got: int = DisplayServer.keyboard_get_label_from_physical(k)
				if got != 0:
					said = got
		_names[what] = OS.get_keycode_string(said)
	return _names[what]


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _ready_:
		_names.clear()                  # the keyboard may be another one now
		refresh(true)


func _unhandled_key_input(event: InputEvent) -> void:
	if takes_keys and is_visible_in_tree() and key(event):
		get_viewport().set_input_as_handled()


## True if the key was for the screen.
func key(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo or view.is_empty() or chatting:
		return false
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if k == KEY_ESCAPE:
		if large_map.is_open():
			large_map.open(false)
			return true
		return cancel()
	if window.kind in ["ways", "choice"]:
		if k in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN]:
			window.pick = posmod(window.pick + (1 if k in [KEY_RIGHT, KEY_DOWN] else -1), maxi(1, window.boxes))
			refresh()
			return true
		if k in [KEY_ENTER, KEY_KP_ENTER]:
			confirm()
			return true
		if window.kind == "choice" and k >= KEY_1 and k <= KEY_6:		# as the numbers of the pockets
			if window.numbered(k - KEY_1) >= 0:
				window.pick = window.numbered(k - KEY_1)
				confirm()
			return true
	if k in [KEY_ENTER, KEY_KP_ENTER]:
		if squad.is_open():
			squad.enter()
			return true
		if hire.is_open():
			hire.enter()
			return true
		if trade.is_open():
			trade.enter()
			return true
		if bag.is_open() and boot.enter():
			return true
		start_chat()
		return true
	if squad.is_open() and squad.sheet != "" and k in [KEY_LEFT, KEY_RIGHT]:
		squad.turn_page(1 if k == KEY_RIGHT else -1)
		return true
	if k == KEY_TAB:
		swap()
		return true
	if k >= KEY_1 and k <= KEY_6:
		if hire.is_open():
			hire.number(k - KEY_1)
		elif squad.is_open():
			squad.number(k - KEY_1)
		else:
			use_pocket(k - KEY_1)
		return true
	if event.shift_pressed:
		if k != KEYS["do"]:
			return false
		do_verb(verb_for(["off", "start"]) if not look.dict(me, "car").is_empty() else window.keys_for(look.list(look.dict(view, "at_hand"), "verbs")).find("+do"))
		return true
	for what in KEYS:
		if KEYS[what] == k:
			if clear_table(what):
				refresh()
				return true
			match what:
				"ability": ability()
				"goals": talk.show_goals()
				"traits": show_traits()
				"torch": torch()
				"pack": pack.press()
				"all": fold_all()
				"take_all":
					if not bag.is_open():
						trade_near()
					elif not bag.take_all():
						return false
				"large_map":
					if not map.scene.has("land"):
						tell(look.say("asks.no_map"))
						return true
					large_map.open(not large_map.is_open())
				"people":
					if men().is_empty() and not squad.is_open():
						tell(look.say("hints.no_people"))
						return true
					if squad.sheet != "":
						squad.back()
					else:
						squad.press()
				"offer":
					var all := offers()
					if all.is_empty():
						return false
					take_offer(all[0].id)
				_: order(what)
			refresh()
			return true
	return false


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer = event.position - global_position
	# Never mind: caught here, or the right click would send the person walking.
	if asking != "" and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and is_visible_in_tree():
		if event.pressed:
			cancel_place()
		get_viewport().set_input_as_handled()


## Is a plate of ours at this point of the window? Then the click isn't for the ground.
func under_pointer(at: Vector2) -> bool:
	var here := at - global_position
	for part in get_children():
		if part.mouse_filter == Control.MOUSE_FILTER_STOP and part.has_method("covers") and part.covers(here):
			return true
	return false


# ---------- small things the parts ask

## Pocket with a stim, or its place in the backpack, -1 without.
func stim_at() -> int:
	for i in pack.POCKETS + pack.holds().size():
		if pockets.thing(i) == "stim":
			return i
	return -1


## The time somebody had when they went down: the longest seen since, for the bar. It starts anew when they are up.
func longest(who: String, left: float) -> float:
	var had: float = _longest.get(who, 0.0)
	if left > had:
		_longest[who] = maxf(left, 1.0)
	return _longest.get(who, 1.0)


## The painted face of somebody who plays or speaks, `high` pixels square. null: nobody painted them.
func face_of(who: String, high: int) -> Texture2D:
	var painted := who
	if who in ["me", look.text(me, "id", "?")]:
		painted = look.text(me, "role")
	else:
		for f in look.list(view, "friends"):
			if look.text(f, "id") == who:
				painted = look.text(f, "role")
	return look.face(painted, high, high) if look.faces.has(painted) else null


## Names for {me} and {p1} to {p4} in texts of the story.
func names() -> Dictionary:
	var all := {"me": look.apart(look.tame(me.get("name")))}
	all[look.text(me, "id", "me")] = all.me
	for f in look.list(view, "friends"):
		all[look.text(f, "id", "?")] = look.apart(look.tame(f.get("name") if f is Dictionary else ""))
	return all


## Beside the pointer: what is asked for, or the thing that is being carried.
func _point() -> void:
	var dragged: bool = pockets.is_dragged()
	var refused: bool = _refused != "" and real < _refused_until
	if asking == "" and not dragged and not refused:
		_hint.close()
		_hint_last = []
		return
	var m: Dictionary = look.m
	if pointer == Vector2.ZERO and is_inside_tree():		# not moved yet since this screen is there
		pointer = get_local_mouse_position()
		if not Rect2(Vector2.ONE, size).has_point(pointer):
			pointer = size * Vector2(0.5, 0.45)
	var at := pointer + Vector2(20, 24)
	var state := [asking, dragged, pockets.held, m.H, [_refused, _refused_red] if asking == "" and not dragged else null]
	if state != _hint_last:
		_hint_last = state
		if dragged:
			_hint.begin(Rect2(at, Vector2(m.pocket, m.pocket)))
			var carried: String = pockets.thing(pockets.held)
			if look.weapon_art(carried) != "":
				_hint.picture(look.weapon_art(carried), look.WEAPON_PART[carried], at.x, at.y, m.pocket, m.pocket)
			else:
				_hint.icon(look.thing_art(carried), at.x, at.y, m.pocket * 0.75, Color.WHITE, 48.0)
		elif asking == "":
			var wn: int = look.wide(_refused, m.body, true) + 2 * m.pad
			_hint.begin(Rect2(at, Vector2(wn, m.L + 10)))
			_hint.plate(at.x, at.y, wn, m.L + 10, Color(look.INK, 0.92), look.WARN if _refused_red else look.SEAM, {"line": 1, "cut": roundi(m.cut / 2.0)})
			_hint.text("ask", at.x + m.pad, at.y, wn - 2 * m.pad, m.L + 10, _refused, m.body, {"bold": true, "c": look.WARN if _refused_red else look.TEXT})
		else:
			var said: String = look.say("asks." + asking)
			var esc: String = look.say("keys.esc")
			var never: String = look.say("asks.never")
			var w1: int = look.wide(said, m.body, true)
			var k: int = _hint.key("", 0, 0, esc, {"measure": true})
			var w2: int = look.wide(never, m.small)
			var w: int = w1 + k + w2 + 24 + 2 * m.pad
			var h: int = m.L + 10
			_hint.begin(Rect2(at, Vector2(w, h)))
			_hint.plate(at.x, at.y, w, h, Color(look.INK, 0.92), look.CAN, {"line": 1, "cut": roundi(m.cut / 2.0)})
			_hint.text("ask", at.x + m.pad, at.y, w1, h, said, m.body, {"bold": true})
			_hint.key("ask.key", at.x + m.pad + w1 + 16, at.y + roundi((h - look.lh(m.key)) / 2.0), esc)
			_hint.text("ask.never", at.x + m.pad + w1 + 24 + k, at.y, w2, h, never, m.small, {"c": look.SOFT})
		_hint.done()
	if asking == "" and not dragged:            # above the pointer: below it stands what it is at
		at = pointer + Vector2(18, -_hint.size.y - 12)
	_hint.position = at.max(Vector2(4, 4)).min(size - _hint.size - Vector2(4, 4)).round()


## The weapon that is in the hands now, for a moment above the person, where one is looking anyway.
func _show_weapon() -> void:
	var id := str(_weapon_was) if _weapon_was != null else ""
	if real >= _weapon_until or not person_at.is_finite() or look.weapon_art(id) == "":
		if _weapon_last != "":
			_weapon_last = ""
			_shows_weapon.close()
		return
	var m: Dictionary = look.m
	var empty: bool = reach_of(id) > 0.0 and int(look.num(look.dict(me, "weapon"), "rounds", 0)) <= 0
	var state := "%s %s %d" % [id, empty, m.H]
	var w: int = roundi(m.pocket * 1.9)
	var h: int = m.pocket + (m.L if empty else 0)
	if state != _weapon_last:
		_weapon_last = state
		_shows_weapon.begin(Rect2(Vector2.ZERO, Vector2(w, h)))
		_shows_weapon.plate(0, 0, w, h, Color(look.INK, 0.8), look.WARN if empty else look.CAN, {"line": 1, "cut": roundi(m.cut / 2.0)})
		_shows_weapon.picture(look.weapon_art(id), look.WEAPON_PART[id], 8, 0, w - 16, m.pocket, {"middle": true})
		if empty:
			_shows_weapon.text("empty", 0, m.pocket - 4, w, m.L, look.say("said.empty"), m.body, {"bold": true, "a": "center", "c": look.WARN})
		_shows_weapon.done()
	_shows_weapon.position = (person_at + Vector2(-w / 2.0, -h - m.pocket * 1.4)).max(Vector2(4, 4)).round()
