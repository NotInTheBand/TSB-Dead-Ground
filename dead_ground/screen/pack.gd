extends RefCounted
## The backpack, open: its places on the cloth (screen/bag.gd), while the game goes on. A left click uses a thing, a
## right click brings it into a pocket, or from there in here. When the pockets are full, the thing waits (`swaps`) for the pocket it changes with.
## `open` says whether the bag as a whole is open, also for somebody without a backpack: pockets and carrier lie there, too.
## Places are counted on after the pockets, as in rules/pack.gd: 6 is the first one here.

const POCKETS := 6

var s
var p
var open := false
var swaps := -1             # the thing in here that waits for a pocket, counted on after the pockets
var k
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	k = s._lib.of("screen/kit").new(s)
	p.pressed.connect(_pressed)
	p.let_go.connect(func(id: String, button: int, at: Vector2) -> void: s.pockets.let_go(id, button, at))


## What is worn: "" for nothing.
func worn() -> String:
	return s.look.text(s.look.dict(s.me, "pack"), "thing")


func holds() -> Array:
	return s.look.list(s.look.dict(s.me, "pack"), "holds").slice(0, 12)


func count() -> int:
	return holds().filter(func(b) -> bool: return s.look.text(b, "thing") != "").size()


func said_full() -> String:
	return "%d / %d" % [count(), holds().size()]


func can_open() -> bool:
	return s.look.text(s.me, "state", "up") in ["up", "down"] and s.bag_shows()


func press() -> void:
	if s.boot.is_open():		# the same key shuts everything again
		s.boot.shut()
		shut()
		return
	if s.who_shows() != s.my_id() and not s.man(s.who_shows()).is_empty():
		s.boot.ask_for(s.who_shows())
		return
	if not open and not s.look.dict(s.me, "car").is_empty():
		var n: int = s.verb_for(["boot"])		# one's own things lie beside it
		if n >= 0 and s.look.list(s.look.dict(s.view, "at_hand"), "verbs")[n].get("can", true):
			s.do_verb(n)
			return
	if not can_open():
		return
	open = not open
	swaps = -1
	s.refresh()


func shut() -> void:
	open = false
	swaps = -1
	s.refresh()


## Before everything else in a refresh.
func look_after() -> void:
	if open and not can_open():
		open = false
	if swaps >= 0 and (not open or s.pockets.thing(swaps) == ""):
		swaps = -1


func show(fresh: bool) -> void:
	var look = s.look
	if not s.bag.is_open() or not s.bag.shows_own() or worn() == "":
		p.close()
		_last = []
		return
	var now := [s.me.get("pack"), p.hovered, swaps, s.asking, look.text(s.me, "state"), s.bag.mode(), s.pockets.is_dragged()]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	k.begin(p)
	var r: Rect2 = s.bag.pack_at()
	var all := holds()
	var across := 3 if all.size() <= 9 else 4
	var rows := maxi(1, ceili(all.size() / float(across)))
	if s.bag.mode() != "store":			# the backpack itself lies left of it
		k.spot("pack.drop", r.position.x - 242, r.position.y - 20, 238, 225)
		k.solid(r.position.x - 242, r.position.y - 20, 238, 225)
	var high := r.size.y if rows > 1 else r.size.y * 0.56
	k.turn(0.3, r.get_center().x, r.get_center().y)
	k.pouch(r.position.x, r.position.y, r.size.x, high, {"round": 24.0})
	var w := (r.size.x - 40) / across
	var h := (high - 24) / rows
	for i in all.size():
		var it: Dictionary = all[i] if all[i] is Dictionary else {}
		var id := "pack.%d" % i
		s.pockets.lay(k, id, r.position.x + 20 + (i % across) * w, r.position.y + 12 + (i / across) * h, w, h, it,
			{"lit": p.hovered == id and not it.is_empty() or swaps == POCKETS + i or s.asking == "drop" and not it.is_empty()})
	k.turn(0)
	k.done()


func _pressed(id: String, button: int) -> void:
	match id:
		"pack.drop":
			if button == MOUSE_BUTTON_RIGHT:
				s.wish({"do": "pack", "how": "drop"})
		_:
			var n := POCKETS + int(id.get_slice(".", 1))
			if button == MOUSE_BUTTON_RIGHT and s.boot.is_open():
				s.boot.put(n)
			elif button == MOUSE_BUTTON_RIGHT and s.vest.wants(s.pockets.thing(n)):
				s.vest.put(n)
			elif button == MOUSE_BUTTON_RIGHT:
				take(n)
			elif button == MOUSE_BUTTON_LEFT:
				s.pockets.hold(n)


## Out of the backpack. With full pockets the player says which one it changes with.
func take(n: int) -> void:
	var thing: String = s.pockets.thing(n)
	if s.asking == "drop":
		s.drop_place(n)
	elif thing == "":
		if swaps >= 0:
			swaps = -1
			s.refresh()
	elif swaps == n:
		swaps = -1
		s.refresh()
	elif s.look.text(s.me, "state") == "down" and thing == "stim":
		s.wish({"do": "pocket", "n": n})
	elif s.pockets.has_room(thing):
		swaps = -1
		s.wish({"do": "pack", "n": n})
	else:
		swaps = n
		s.refresh()


## Out of a pocket.
func put(n: int, into := -1) -> void:
	if s.pockets.thing(n) == "":
		s.tell(s.look.say("said.empty_pocket"))
		return
	var w := {"do": "pack", "n": n}
	if into >= 0:
		w.into = into
	s.wish(w)


func swap_with(pocket: int) -> void:
	var n := swaps
	swaps = -1
	s.wish({"do": "pack", "n": n, "into": pocket})
	s.refresh()
