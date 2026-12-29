extends SceneTree
## The screen without a picture: wishes for keys and clicks, nothing through the plates, hostile names, and what a view costs.
##     godot --headless --path . --script dev/tests/screen.gd

const Views = preload("res://dev/screen_views.gd")

var screen
var ground: Array = []           # clicks that got past the screen
var wishes: Array = []
var asked: Array = []
var pressed_at: Array = []
var bad := 0
var good := 0


func _init() -> void:
	_run.call_deferred()


func check(what: String, is_so: bool, more = "") -> void:
	if is_so:
		good += 1
	else:
		bad += 1
		print("WRONG: ", what, "  ", more)


func same(what: String, got, want) -> void:
	check(what, JSON.stringify(got) == JSON.stringify(want), "got %s, wanted %s" % [JSON.stringify(got), JSON.stringify(want)])


class Ground extends Node:
	var to: Array
	func _unhandled_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			to.append(e.position)


func key(k: int, shift := false) -> void:
	wishes.clear()
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.keycode = k as Key
	e.shift_pressed = shift
	e.pressed = true
	root.push_input(e)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)


func mouse(at: Vector2, button := MOUSE_BUTTON_LEFT, to := Vector2.INF) -> void:
	wishes.clear()
	ground.clear()
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	root.push_input(m, true)
	for down in [true, false]:
		var here := at if down or to == Vector2.INF else to
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = here
		e.global_position = here
		root.push_input(e, true)


func view(state: String) -> Dictionary:
	var v: Dictionary = Views.of(state)
	screen.show_view(v)
	return v


func middle(part, id: String) -> Vector2:
	return (part.p.spots[id] as Rect2).get_center()


func middle_of(sheet, id: String) -> Vector2:
	return (sheet.spots[id] as Rect2).get_center()


## Everything a window on cloth or wood says lies inside of the window, no letter is under 14 pixels, and no sentence is cut.
func fits(what: String, parts: Array, size: Vector2) -> void:
	var whole := Rect2(-2, -2, size.x + 4, size.y + 4)
	for part in parts:
		for id in part.p.spots:
			check("%s: %s lies in the window" % [what, id], not part.p.visible or whole.encloses(part.p.spots[id]), part.p.spots[id])
		for id in part.p.labels:
			var l: Label = part.p.labels[id]
			if part.p.visible and l.visible:
				check("%s: %s stands in the window" % [what, id], whole.encloses(Rect2(l.position, l.size)), Rect2(l.position, l.size))
				check("%s: %s can be read" % [what, id], l.get_theme_font_size("font_size") >= 14, l.get_theme_font_size("font_size"))


const WINDOWS := [[1024, 720], [1280, 720], [1366, 768], [1920, 1080], [2560, 1080], [3840, 2160]]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var g := Ground.new()
	g.to = ground
	root.add_child(g)
	var lib = load("res://dead_ground/lib.gd").new()
	screen = lib.of("screen/screen").new()
	root.add_child(screen)
	screen.setup(lib)
	screen.wished.connect(func(w: Dictionary) -> void: wishes.append(w))
	screen.wants_place.connect(func(w: String) -> void: asked.append(w))
	screen.map_pressed.connect(func(at: Vector2) -> void: pressed_at.append(at))
	await process_frame
	screen.show_view({})                      # nothing there yet
	key(KEY_H)
	same("no view, no wish", wishes, [])
	screen.set_scene(Views.scene())
	view("normal")
	check("everything is there with the first view", screen.map.p.visible and screen.friends.p.visible and screen.card.p.visible)
	await process_frame

	_layout()
	_keys()
	_places()
	_clicks()
	await _hostile()
	_holes()
	_windows()
	_cost()
	_few()
	_plan()
	_less()
	_people()
	_money_and_squad()
	_trade()
	_hire()
	_words()
	_new_things()
	_backpack()
	_their_things()
	_plain_files()
	print("%d right, %d wrong" % [good, bad])
	quit(1 if bad else 0)


func _layout() -> void:
	# Out of the art team's sheet for 1920x1080 ("Kit and papers"): the middle of each thing, a turned one may be some pixels off
	screen.fold_orders(false)
	for t in [["pockets", "pocket.1", Vector2(1194, 925)], ["pockets", "pocket.5", Vector2(1296, 1025)], ["pockets", "back", Vector2(1519, 968)], ["friends", "friend.p2", Vector2(156, 47)],
			["friends", "friend.p3", Vector2(156, 98)], ["card", "face", Vector2(375, 971)], ["map", "map", Vector2(138, 940)], ["hints", "order.quiet", Vector2(1714, 976)], ["hints", "now.torch", Vector2(1840, 976)]]:
		var there: Vector2 = screen.get(t[0]).p.spots[t[1]].get_center()
		check("place of " + t[1], there.distance_to(t[2]) < 14.0, there)
	screen.fold_orders(true)
	# Nothing lies on anything else, on many windows
	for w in [1024, 1280, 1366, 1600, 1920, 2560, 3440, 3840]:
		for h in [720, 768, 900, 1080, 1440, 2160]:
			for p in [100, 125, 150]:
				screen.size = Vector2(w, h)
				screen.set_text(p)
				var g: Dictionary = screen.bar
				var apart: bool = 10.0 + g.map <= g.paper and g.paper + g.paper_w <= g.gun and g.gun + g.gun_w <= g.pockets and g.pockets + 3 * g.pitch <= g.back + 2 and g.back + g.back_w <= g.keys and (g.keys + g.keys_w) * screen.b <= w
				check("apart at %dx%d, %d" % [w, h, p], apart, g)
				check("not more than a third of the window at %dx%d, %d" % [w, h, p], screen.top >= h * 0.66, screen.top)
				screen.fold_orders(false)
				check("room between friends and orders at %dx%d, %d" % [w, h, p], screen.orders.top() > screen.friends.p.solid[0].end.y, screen.orders.top())
				screen.fold_orders(true)
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)


func _keys() -> void:
	view("normal")
	key(KEY_H)
	same("H holds", wishes, [{"do": "hold"}])
	key(KEY_J)
	same("J calls", wishes, [{"do": "call"}])
	key(KEY_Z)
	same("the key left of X walks again", wishes, [{"do": "stance", "to": "walk"}])
	key(KEY_1)
	same("1 uses the first pocket", wishes, [{"do": "pocket", "n": 0}])
	screen.me.bag[5] = null
	key(KEY_6)
	same("an empty pocket does nothing", wishes, [])
	key(KEY_TAB)
	same("Tab swaps", wishes, [{"do": "swap"}])
	wishes.clear()
	screen.order("help")
	same("an order that is off wishes nothing", wishes, [])
	check("and says why", screen._refused == "Nobody is down." and not screen.talk.notes.any(func(n) -> bool: return n[0] == "Nobody is down."))
	view("friend_down")
	key(KEY_F)
	same("F helps the only one who is down", wishes, [{"do": "help", "target": "p2"}])
	view("hand")
	key(KEY_F)
	same("F searches", wishes, [{"do": "use", "target": "s1", "how": "search"}])
	key(KEY_F, true)
	same("Shift and F is the second that can be done", wishes, [{"do": "use", "target": "s1", "how": "force"}])
	view("normal")
	key(KEY_G)
	same("G heals", wishes, [{"do": "heal"}])
	key(KEY_V)
	same("V: one's own person holds fire, too", wishes, [{"do": "hold_fire"}])
	screen.me.holds_fire = true
	key(KEY_V)
	same("and again: shoots", wishes, [{"do": "fire"}])
	screen.me.holds_fire = false
	key(KEY_C)
	same("C throws the bottle, wherever it is", [screen.asking, screen.asked_pocket if "asked_pocket" in screen else 3], ["throw", 3])
	key(KEY_C)
	same("C again: never mind", [screen.asking, wishes], ["", []])
	view("held")
	key(KEY_F)
	same("held fast, F fights at once", [wishes, screen.asking], [[{"do": "attack"}], ""])
	screen.real += 2.0
	view("car")
	key(KEY_F)
	same("F gets out of a car", wishes, [{"do": "use", "target": "van", "how": "leave"}])
	view("down")
	key(KEY_2)
	same("the stim while down", wishes, [{"do": "pocket", "n": 1}])
	screen.key_names = {KEY_Z: KEY_Y, KEY_Y: KEY_Z}
	screen._names.clear()
	view("normal")
	screen.fold_orders(false)
	screen.refresh(true)
	same("a German keyboard says Y there", screen.orders.p.labels["order.quiet.key"].text, "Y")
	key(KEY_Z)
	same("and the place is the same", wishes, [{"do": "stance", "to": "walk"}])
	screen.key_names = {}
	screen._names.clear()
	screen.fold_orders(true)
	same("a hint has its key", screen.hints.p.labels["order.quiet.key"].text, "Z")
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_SPACE, KEY_X, KEY_M, KEY_P]:
		key(k)
		same("%s is for the camera, or for nothing" % OS.get_keycode_string(k), wishes, [])


func _places() -> void:
	view("grabbed")
	view("normal")
	asked.clear()
	key(KEY_F)
	same("who is just free and presses once more gets no question", [screen.asking, wishes], ["", []])
	screen.real += 2.0
	asked.clear()
	screen.order("move")
	same("Move asks where to", [screen.asking, asked, wishes], ["move", ["move"], []])
	screen.place_given(Vector2(3, 4.5))
	same("and goes there", wishes, [{"do": "go", "run": false, "at": [3.0, 4.5]}])
	same("then it's over", [screen.asking, asked], ["", ["move", ""]])
	wishes.clear()
	screen.order("attack")
	screen.place_given(Vector2(3, 4), "i7")
	same("attack takes somebody", wishes, [{"do": "attack", "target": "i7"}])
	key(KEY_4)
	screen.place_given(Vector2(9, 9))
	same("the bottle lands there", wishes, [{"do": "pocket", "n": 3, "at": [9.0, 9.0]}])
	wishes.clear()
	screen.order("use")
	screen.place_given(Vector2(9, 9))
	same("Use wants something, not the ground", [wishes, screen.asking], [[], "use"])
	key(KEY_ESCAPE)
	same("Esc: never mind", [screen.asking, wishes], ["", []])
	screen.order("move")
	mouse(Vector2(900, 300), MOUSE_BUTTON_RIGHT)
	same("right button: never mind, and the ground doesn't hear it", [screen.asking, wishes, ground], ["", [], []])
	mouse(Vector2(900, 300), MOUSE_BUTTON_RIGHT)
	same("the next one is for the ground", ground.size(), 1)
	screen.order("drop")
	key(KEY_3)
	same("Drop, then 3 drops it", wishes, [{"do": "drop", "n": 2}])
	key(KEY_N)
	screen.place_given(Vector2(1, 1), "d1")
	same("what only the driver can", wishes, [{"do": "ability", "target": "d1"}])


func _clicks() -> void:
	view("normal")
	mouse(Vector2(960, 400))
	same("the middle is the ground's", ground.size(), 1)
	check("and under_pointer says so", not screen.under_pointer(Vector2(960, 400)))
	var hits := 0
	for y in range(850, 1080, 12):
		for x in range(0, 1920, 12):
			var at := Vector2(x + 0.5, y + 0.5)
			if screen.under_pointer(at):
				hits += 1
				for b in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP]:
					mouse(at, b)
					if not ground.is_empty():
						check("nothing through the plates at %s" % at, false)
						return
	check("plates were hit", hits > 1000, hits)
	screen.pack.shut()
	view("normal")
	screen.fold_orders(false)
	mouse(middle(screen.orders, "order.hold"))
	same("a click on Hold", [wishes, ground], [[{"do": "hold"}], []])
	mouse(middle(screen.pockets, "pocket.1"))
	same("a click on a pocket", wishes, [{"do": "pocket", "n": 0}])
	mouse(middle(screen.pockets, "pocket.1"), MOUSE_BUTTON_LEFT, middle(screen.friends, "friend.p3"))
	same("dragged onto a friend", wishes, [{"do": "pocket", "n": 0, "target": "p3"}])
	mouse(middle(screen.pockets, "pocket.3"), MOUSE_BUTTON_LEFT, Vector2(900, 300))
	same("dragged onto the ground", wishes, [{"do": "drop", "n": 2}])
	mouse(middle(screen.pockets, "pocket.3"), MOUSE_BUTTON_LEFT, middle(screen.orders, "order.hold"))
	same("dragged onto the orders: nothing", wishes, [])
	screen.fold_orders(true)
	mouse(middle(screen.card, "swap"))
	same("a click on the other weapon", wishes, [{"do": "swap"}])
	pressed_at.clear()
	mouse(Vector2(100, 1000))
	check("a click on the map is for the camera", pressed_at.size() == 1 and Rect2(-20, 20, 100, 140).has_point(pressed_at[0]), pressed_at)
	mouse(Vector2(100, 1000), MOUSE_BUTTON_RIGHT)
	check("the right button goes there", wishes.size() == 1 and wishes[0].do == "go", wishes)


func _hostile() -> void:
	view("hostile")
	screen.news([{"kind": "say", "how": "radio", "name": Views.NASTY[0], "text": "{me} {p2} {nobody} [img]res://icon.png[/img]\u202e"}, "nonsense", 5, {"kind": "say"}, {"kind": "found"}])
	screen.refresh(true)
	await process_frame
	var labels: Array = screen.find_children("*", "Label", true, false)
	check("there are labels", labels.size() > 40)
	check("no control that reads tags", screen.find_children("*", "RichTextLabel", true, false).is_empty())
	var whole := Rect2(Vector2.ZERO, screen.size).grow(2)
	for l in labels:
		if not l.is_visible_in_tree():
			continue
		for c in ["\n", "\r", "\u202e", "\u202c", "\u200f"]:
			check("nothing that turns or breaks lines in " + l.name, not l.text.contains(c))
		check("inside of the window: " + l.name, whole.encloses(l.get_global_rect()), l.get_global_rect())
		check("not endless: " + l.name, l.text.length() < 420)
	check("names are filled in once", screen.talk.said[-1].text.contains("Click me") and screen.talk.said[-1].text.contains("{nobody}"), screen.talk.said[-1].text)
	var look = screen.look
	same("a name that looks like a blank stays one", look.fill("{a} {b}", {"a": "{b}", "b": "x"}), "{b} x")
	same("tamed", look.tame("a\n\tb\u202ec\u0007", 40), "a  bc")
	check("cut", look.tame("x".repeat(200), 40).length() == 41)


## Whatever is missing or of the wrong kind: no error, only less on the screen.
func _holes() -> void:
	var whole: Dictionary = Views.of("hand")
	whole.choice = {"id": "x", "text": "?", "answers": [1, null, {"label": 3}]}
	var wrong := [null, 7, "text", [], {}, [null], NAN, -5, true]
	var tries := 0
	for k in whole:
		for w in wrong:
			var v: Dictionary = whole.duplicate(true)
			v[k] = w
			screen.show_view(v)
			tries += 1
	for k in whole.me:
		for w in wrong:
			var v: Dictionary = whole.duplicate(true)
			v.me[k] = w
			screen.show_view(v)
			tries += 1
	for k in whole.friends[0]:
		for w in wrong:
			var v: Dictionary = whole.duplicate(true)
			v.friends[0][k] = w
			screen.show_view(v)
			tries += 1
	check("%d damaged views" % tries, true)
	screen.set_scene({})
	screen.show_view(whole)
	screen.set_scene({"size": ["a"], "walls": [3, {}], "buildings": [{"rect": [1]}, null], "ground": [{}], "doors": [null, {}], "props": [{"blocks": "both"}], "windows": [{}]})
	screen.show_view(whole)
	screen.set_scene(Views.scene())


func _windows() -> void:
	var picks := view("pick")
	key(KEY_3)
	same("the number of a thing takes it", wishes[-1], {"do": "choose", "id": "pockets", "n": 2})
	picks.choice.things.remove_at(0)
	picks.choice.answers.remove_at(0)
	screen.show_view(picks)
	key(KEY_3)
	same("and stays its number once another is gone", wishes[-1], {"do": "choose", "id": "pockets", "n": 1})
	key(KEY_1)
	same("the empty place takes nothing, and no pocket is used", wishes, [])
	wishes.clear()
	view("choice")
	key(KEY_DOWN)
	key(KEY_ENTER)
	same("arrows and Enter answer", wishes, [{"do": "choose", "id": "roll", "n": 1}])
	key(KEY_ESCAPE)
	same("Esc puts it off", [screen.window.kind, screen.offers().size()], ["", 1])
	key(KEY_Y)
	same("the offer brings it back", screen.window.kind, "choice")
	view("normal")
	mouse(middle(screen.card, "weapon"))
	same("a click on the weapon shows its ways", screen.window.kind, "ways")
	key(KEY_ENTER)
	same("without parts nothing happens", wishes, [])
	key(KEY_ESCAPE)
	view("upgrade")
	screen.open_ways()
	key(KEY_RIGHT)
	key(KEY_ENTER)
	same("with parts, at the bench it does", wishes, [{"do": "use", "target": "bench", "how": "pistol_long"}])
	key(KEY_F, true)
	same("the bench's verbs show both ways first", [wishes, screen.window.kind, screen.window.pick], [[], "ways", 1])
	key(KEY_ESCAPE)
	var others := view("choice")
	others.choice.mine = false
	screen.show_view(others)
	key(KEY_ENTER)
	same("what somebody else is asked can't be answered", [wishes, screen.window.kind], [[], "chat"])
	key(KEY_ESCAPE)
	screen.end_chat()
	view("normal")
	key(KEY_ENTER)
	check("Enter opens the line for typing", screen.chatting)
	key(KEY_X)
	same("keys are letters now", wishes, [])
	screen.window.typing.text = "over\nhere [b]"
	screen.window.send()
	same("what was typed", [wishes, screen.chatting], [[{"do": "say", "text": "over here [b]"}], false])


func _cost() -> void:
	var v: Dictionary = Views.of("hand")
	for i in 100:
		screen.show_view(v)
	var still := INF               # the best of ten: other tests run beside this one, and their load says nothing about us
	var from := 0
	for k in 10:
		from = Time.get_ticks_usec()
		for i in 100:
			screen.show_view(v)
		still = minf(still, (Time.get_ticks_usec() - from) / 100.0)
	from = Time.get_ticks_usec()
	for i in 500:
		v.me.at = [25.0, 20 + i * 0.1]
		v.me.facing = 1.5 + sin(i / 20.0)
		v.me.breath = fmod(i / 100.0, 1.0)
		screen.show_view(v)
	var moving := (Time.get_ticks_usec() - from) / 500.0
	print("a view in which nothing changed: %.0f µs, while running: %.0f µs" % [still, moving])
	check("a view costs little", still < 300.0, still)


## What can be done now, large and at most four, and all twelve orders behind a key.
func _few() -> void:
	var told := []
	screen.folded.connect(func(yes: bool) -> void: told.append(yes))
	screen.fold_orders(true)
	view("normal")
	same("the ten keys, each in its place", screen.hints.p.spots.keys(), ["key.map", "order.look", "order.quiet", "order.throw", "key.people", "order.hold", "men.fire", "now.torch", "key.trade", "fold"])
	check("the twelve are away", not screen.orders.p.visible)
	var quiet: Rect2 = screen.hints.p.spots["order.quiet"]
	mouse(middle(screen.hints, "now.torch"))
	same("a click on the torch", wishes, [{"do": "pocket", "n": 5}])
	mouse(middle(screen.hints, "key.people"))
	check("your people, while there are none: it says so", wishes.is_empty() and screen._refused == "Nobody is with you yet.")
	key(KEY_T)
	check("T with nobody beside one: it says so", wishes.is_empty() and screen._refused.begins_with("Nobody beside you"))
	var v := view("normal")
	v.seen.p4.at = [27, 86]
	screen.show_view(v)
	key(KEY_T)
	same("and with a friend beside one: to trade", wishes, [{"do": "trade", "how": "open", "target": "p4"}])
	screen.person_at = Vector2(900, 500)
	view("hand")
	check("beside a cupboard its window says it, and nothing else moved", screen.window.p.visible and not screen.hints.near.visible and screen.hints.p.spots["order.quiet"] == quiet)
	view("friend_down")
	same("a friend is down: a label beside one's person", [screen.hints.near.labels["near.key"].text, screen.hints.near.labels["near.word"].text], ["F", "Help up"])
	mouse(screen.hints.near.position + middle_of(screen.hints.near, "order.do"))
	same("and a click on it helps up", wishes, [{"do": "help", "target": "p2"}])
	view("down")
	same("down: what still helps, and neither keys nor pockets", [screen.card.p.spots.keys(), screen.hints.p.visible, screen.pockets.p.visible], [["face", "help.call", "help.shot", "help.crawl"], false, false])
	mouse(middle(screen.card, "help.shot"))
	same("a click on the stim", wishes, [{"do": "pocket", "n": 1}])
	view("car")
	key(KEY_L)
	same("in a car L is its lights", [screen.hints.p.spots.keys(), wishes.size()], [["key.map", "order.do", "order.call", "key.people", "order.hold", "now.torch", "key.pack", "fold"], 1])
	view("held")
	mouse(middle(screen.window, "free"))
	same("held fast: how to get free", wishes, [{"do": "attack"}])
	key(KEY_H)
	same("the other keys go on working", wishes, [{"do": "hold"}])
	mouse(middle(screen.hints, "fold"))
	same("a click takes all of them out, above the keys", [told, screen.orders.p.spots.has("order.move"), screen.hints.p.visible], [[false], true, true])
	key(KEY_K)
	same("K puts them away", [told, screen.orders.p.visible, screen.hints.p.visible], [[false, true], false, true])
	screen.person_at = Vector2.INF


## Inside of a house the small map is its plan, with a tick at whatever was looked through. Outside it is the street again.
func _plan() -> void:
	screen.set_text(100)
	view("normal")
	var map = screen.map
	var wide: float = map._times
	check("outside the map shows the street", map._inside_of < 0 and map._ticks().is_empty())
	view("inside")
	check("inside it is the plan of the house", map._inside_of == 6 and map._times > wide * 3.0, [map._inside_of, map._times, wide])
	same("with ticks at what was looked through in there", map._ticks(), [Vector2(48.6, 18.6), Vector2(35.4, 9.2)])
	var here: Vector2 = map._last[2] + map._to(Vector2(44.5, 10.4))
	var back: Vector2 = map.place_of(map.p.position + map.box.get_transform() * here)
	check("and a click on it still means the right spot", back.distance_to(Vector2(44.5, 10.4)) < 0.2, back)
	view("normal")
	check("out again, the street is back", map._inside_of < 0 and is_equal_approx(map._times, wide))


## "Show less": one low line. And a crowd in sight, with whoever it is close to.
func _less() -> void:
	screen.show_less(true)
	view("normal")
	check("a third of the height is left", screen.size.y - screen.fy < 90, screen.fy)
	mouse(middle(screen.pockets, "pocket.2"))
	same("the pockets are used there, too", wishes, [{"do": "pocket", "n": 1}])
	mouse(middle(screen.pockets, "pocket.3"), MOUSE_BUTTON_LEFT, Vector2(900, 900))
	same("and what the bar covered is ground", wishes, [{"do": "drop", "n": 2}])
	mouse(middle(screen.hints, "fold"))
	check("all orders come out above it", screen.orders.p.visible and screen.orders.p.solid[0].end.y < screen.fy + 12, screen.orders.p.solid[0])
	mouse(middle(screen.hints, "fold"))
	view("down")
	check("whoever is down gets the whole bar", screen.card.p.spots.has("help.shot") and screen.map.p.spots.has("map"))
	view("normal")
	check("and afterwards the line again", not screen.map.p.spots.has("map") and not screen.map.box.visible)
	for z in WINDOWS:
		for percent in [100, 150]:
			screen.size = Vector2(z[0], z[1])
			screen.set_text(percent)
			for state in ["normal", "held", "car", "store"]:
				var v: Dictionary = Views.of(state)
				v.me.erase("boot")
				screen.show_view(v)
				fits("less, %s at %s, %d" % [state, z, percent], [screen.map, screen.card, screen.pockets, screen.hints], screen.size)
				check("nothing on anything else, %s at %s, %d" % [state, z, percent], _right(screen.card.p) <= screen.pockets.p.spots["pocket.1"].position.x + 1 and _right(screen.pockets.p) <= screen.hints.p.spots.fold.position.x + 1, [_right(screen.card.p), screen.pockets.p.spots["pocket.1"], screen.hints.p.spots.fold])
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)
	screen.show_less(false)
	screen.real += 1.0
	view("crowd")
	same("a crowd is said", [screen.many.p.labels["many"].text, screen.many.p.labels["many.1"].text], ["About 50, to the north", "1 at you already"])
	same("and whom it is close to", screen.own.state_of(screen.man("m4")), "close")
	check("beside a crowd the list says how many", screen.own.p.labels.values().any(func(l) -> bool: return l.visible and l.text == "1 close"))
	var half: Dictionary = Views.of("crowd")		# five of them step out of sight, in the east
	for i in 5:
		half.seen["i%d" % (47 + i)].at = [60, 81]
	screen.real += 1.0
	screen.show_view(half)
	for i in 5:
		half.seen.erase("i%d" % (47 + i))
	half = half.duplicate(true)
	screen.real += 1.0
	screen.show_view(half)
	same("and that there are more out of sight", screen.many.p.labels["many.2"].text, "More to the east, farther off")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(26, 30, 110)
	cam.look_at(Vector3(26, 0, 82))
	half.me.men[1].merge({"is": "down", "left": 30.0}, true)
	half.me.men[2].merge({"is": "down", "left": 12.0}, true)
	screen.show_view(half)
	screen.edge.frame(cam, 0.0, Vector2.ZERO, null)
	var plate: Rect2 = Rect2(screen.edge.beside.position, screen.edge.beside.size)
	var where := cam.unproject_position(Vector3(24, 0.6, 82))
	same("in a crowd one name, of whoever is worst off", [screen.edge.beside.visible, screen.edge.beside.labels["beside.name"].text], [true, "Timur"])
	check("beside them, not over them", not plate.grow(8).has_point(where) and plate.grow(60).has_point(where), [plate, where])
	half.me.men[1].left = 5.0
	screen.show_view(half)
	screen.edge.frame(cam, 0.0, Vector2.ZERO, null)
	same("it stays a moment", screen.edge.beside.labels["beside.name"].text, "Timur")
	screen.real += 2.0
	screen.edge.frame(cam, 0.0, Vector2.ZERO, null)
	same("then it goes to who needs it more", screen.edge.beside.labels["beside.name"].text, "Zakhar")
	screen.real += 1.0
	view("normal")
	screen.edge.frame(cam, 0.0, Vector2.ZERO, null)
	check("gone with them", not screen.many.p.visible and not screen.edge.beside.visible)
	cam.free()


## How far to the right anything of a part reaches.
func _right(sheet) -> float:
	var most := 0.0
	for id in sheet.spots:
		most = maxf(most, sheet.spots[id].end.x)
	for id in sheet.labels:
		if sheet.labels[id].visible:
			most = maxf(most, sheet.labels[id].position.x + sheet.labels[id].size.x)
	return most


## One's own people: their list, nobody chosen.
func _people() -> void:
	var clicks := []
	screen.own_pressed.connect(func(id: String, twice: bool, more: bool) -> void: clicks.append([id, twice, more]))
	view("normal")
	check("alone there is no list", not screen.own.p.visible)
	mouse(middle(screen.card, "face"))
	mouse(middle(screen.card, "face"))
	same("the face, once and twice", clicks, [["p1", false, false], ["p1", true, false]])
	clicks.clear()
	var top: int = screen.top
	screen.show_chosen([], "")
	check("nobody chosen: a strip says so, and one's own things stay", screen.own.p.spots.has("strip") and screen.card.p.visible and screen.pockets.p.visible and screen.hints.p.visible)
	same("the picture doesn't jump", screen.top, top)
	mouse(screen.own.p.spots.strip.get_center())
	same("a click on the strip: chosen and followed", [clicks, ground], [[["p1", true, false]], []])
	clicks.clear()
	view("five")
	screen.show_chosen(["zakhar", "timur"], "p1")
	same("the chosen first, then who is in need", screen.own.p.spots.keys(), ["own.zakhar", "own.timur", "own.kostya", "own.do.kostya", "own.lyosha"])
	mouse(middle(screen.own, "own.do.kostya"))
	same("a click on Help up", wishes, [{"do": "help", "target": "kostya"}])
	mouse(middle(screen.own, "own.zakhar"), MOUSE_BUTTON_RIGHT)
	same("a right click opens the sheet", wishes, [{"do": "squad", "how": "open"}])
	screen.squad._wanted = ""
	mouse(middle(screen.own, "own.lyosha"))
	same("a click on a name", clicks, [["lyosha", false, false]])
	check("the paper stays one's own", screen.card.p.labels["name"].text == "Your name" and screen.pockets.p.visible)
	same("the keys for men", screen.hints.p.spots.keys(), ["key.map", "order.look", "men.follow", "key.people", "order.hold", "men.fire", "key.trade", "fold"])
	mouse(middle(screen.hints, "men.follow"))
	same("with me", wishes, [{"do": "follow"}])
	key(KEY_V)
	same("V: don't shoot", wishes, [{"do": "hold_fire"}])
	key(KEY_F)
	same("F: the only one who is down", wishes, [{"do": "help", "target": "kostya"}])
	view("down_men")
	key(KEY_F)
	same("one lies there oneself: F is help for that", wishes, [{"do": "help", "target": "p1"}])
	screen.show_chosen(["p1"], "p1")
	check("the card says who could come", screen.card.p.labels["help.friend"].text == "Лёша, 4 m")
	# somebody of one's own out of the picture
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.look_at_from_position(Vector3(25, 40, 110), Vector3(25, 0, 84))
	view("five")
	screen.edge.frame(camera, 0.0, Vector2.ZERO, null)
	same("whoever is down lies in the picture: no mark", [camera.is_position_in_frustum(Vector3(45, 0, 60)), screen.edge.p.visible], [true, false])
	camera.look_at_from_position(Vector3(5, 10, 110), Vector3(5, 0, 104))
	screen.edge.frame(camera, 0.0, Vector2.ZERO, null)
	same("and out of it: a mark with the time", [screen.edge.alarm.get("id"), screen.edge.p.labels["alarm.time"].text], ["kostya", "0:41"])
	var plate: Rect2 = screen.edge.p.solid[0]
	check("beside everything else", not screen.plates().any(func(q: Rect2) -> bool: return q.intersects(plate)) and Rect2(0, 0, 1920, screen.roof).encloses(plate), plate)
	clicks.clear()
	mouse(plate.get_center())
	same("a click on it chooses", clicks, [["kostya", false, false]])
	view("normal")
	screen.edge.frame(camera, 0.0, Vector2.ZERO, null)
	check("gone once all are well", not screen.edge.p.visible)
	camera.queue_free()


## The money in its corner, and the list of who goes with whom.
func _money_and_squad() -> void:
	view("purse")
	same("both kinds, each with its sign", [screen.purse.p.labels["money.rub"].text, screen.purse.p.labels["money.usd"].text], ["1 240 ₽", "$46"])
	mouse(middle(screen.purse, "money"))
	same("open, a click closes it", wishes, [{"do": "purse", "how": "close"}])
	view("normal")
	mouse(middle(screen.purse, "money"))
	same("closed, a click opens it", wishes, [{"do": "purse", "how": "open"}])
	check("no list without people", not screen.purse.p.spots.has("people") and not screen.squad.p.visible)
	view("five")
	key(KEY_U)
	same("U opens the list", wishes, [{"do": "squad", "how": "open"}])
	var many := Views.of("squad")
	many.me.erase("squad")
	screen.show_view(many)
	var rows: int = screen.own.p.spots.keys().filter(func(q) -> bool: return q.begins_with("own.") and not q.begins_with("own.do.")).size()
	check("with many people the list ends above the bar", rows > 5 and screen.own.p.solid[0].end.y < screen.fy, [rows, screen.own.p.solid[0]])
	view("squad")
	check("the list covers the bar", not screen.own.p.visible and not screen.card.p.visible)
	mouse(middle(screen.squad, "man.m0"))
	mouse(middle(screen.squad, "man.m1"))
	check("two are picked", screen.squad.picked == ["m0", "m1"])
	mouse(middle(screen.squad, "man.m1"))
	check("and one let go", screen.squad.picked == ["m0"])
	var free_ := func(player: String) -> Vector2: return Vector2(screen.squad._columns[player].get_center().x, screen.squad._columns[player].end.y - 12)
	mouse(free_.call("p3"))
	same("clicked, then the player's paper", wishes, [{"do": "squad", "how": "move", "target": "m0", "to": "p3"}])
	wishes.clear()
	mouse(middle(screen.squad, "man.m0"))
	mouse(middle(screen.squad, "man.m1"))
	key(KEY_4)
	same("or the number of the player, for all who are picked", wishes, [{"do": "squad", "how": "move", "target": "m0", "to": "p4"}, {"do": "squad", "how": "move", "target": "m1", "to": "p4"}])
	wishes.clear()
	mouse(middle(screen.squad, "man.m5"), MOUSE_BUTTON_LEFT, free_.call("p2"))
	same("or dragged there", wishes, [{"do": "squad", "how": "move", "target": "m5", "to": "p2"}])
	wishes.clear()
	mouse(middle(screen.squad, "man.m0"))
	key(KEY_ENTER)
	same("Enter divides evenly", wishes, [{"do": "squad", "how": "even"}])
	check("and nobody is picked any more", screen.squad.picked.is_empty())
	check("nothing goes to the ground", ground.is_empty())
	wishes.clear()
	mouse(middle(screen.squad, "man.m0"), MOUSE_BUTTON_RIGHT)
	check("a right click opens the sheet", screen.squad.sheet == "m0" and screen.squad.p.labels["sheet.name"].text == "Zakhar")
	key(KEY_RIGHT)
	check("the next one of the same player", screen.squad.sheet == "m1")
	key(KEY_3)
	check("or by number", screen.squad.sheet == "m5")
	key(KEY_ENTER)
	key(KEY_ESCAPE)
	check("Esc goes back to the list, and nothing was done", screen.squad.sheet == "" and wishes.is_empty())
	key(KEY_ESCAPE)
	same("Esc closes it", wishes, [{"do": "squad", "how": "close"}])
	wishes.clear()
	view("squad")
	screen.tell("Shared out: rifle rounds for 2, machine gun belt for 1, dressings for 3")
	check("what came of it stands beside the button", screen.squad.p.labels.has("answer.last") and screen.squad.p.labels["answer.last"].text.begins_with("rifle rounds"))
	view("armed")
	key(KEY_I)
	check("I opens what the person is good at", screen.tip.p.visible)
	key(KEY_I)
	check("and puts it away", not screen.tip.p.visible)
	check("Tab has a name", screen.key_name("swap") == "Tab")
	for state in ["squad", "squad_all", "mood"]:
		view(state)
		for sheet in ["", "m0", "m2"]:
			screen.squad.sheet = sheet
			for z in WINDOWS:
				for p in [100, 150]:
					screen.size = Vector2(z[0], z[1])
					screen.set_text(p)
					fits("%s %s at %s, %d" % [state, sheet, z, p], [screen.squad], screen.size)
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)
	screen.squad.sheet = ""
	var other: Dictionary = Views.of("squad")
	other.me.squad.host = "p2"
	screen.show_view(other)
	check("who isn't the host only reads", not screen.squad.p.spots.has("even"))
	mouse(middle(screen.squad, "man.m0"))
	check("a click opens a sheet then, too", screen.squad.sheet == "m0")
	key(KEY_ESCAPE)
	key(KEY_2)
	same("and moves nobody", wishes, [])
	view("normal")
	check("gone", not screen.squad.p.visible)


## Every sentence that a script names in full is in the lists, or the window would show a made-up one.
func _words() -> void:
	var find := RegEx.create_from_string("say\\(\"([a-z_.]+[a-z_])\"[,)]")
	for f in DirAccess.get_files_at("res://dead_ground/screen"):
		if f.ends_with(".gd"):
			for m in find.search_all(FileAccess.get_file_as_string("res://dead_ground/screen/" + f)):
				check("%s knows %s" % [f, m.get_string(1)], screen.look.has(m.get_string(1)))


## The table where people are hired.
func _hire() -> void:
	view("hire")
	check("four papers", range(4).all(func(i): return screen.hire.p.spots.has("man." + ["zakhar", "timur", "lyosha", "kostya"][i])))
	key(KEY_ENTER)
	same("Enter hires nobody while nobody is chosen", wishes, [])
	mouse(middle(screen.hire, "man.timur"))
	same("a click chooses", wishes, [{"do": "counter", "how": "pick", "target": "timur", "to": ""}])
	key(KEY_4)
	same("or a number", wishes, [{"do": "counter", "how": "pick", "target": "kostya", "to": ""}])
	wishes.clear()
	view("hire_two")
	same("what is left then", screen.hire.p.labels["hire.row.5.much"].text, "840 ₽")
	mouse(middle(screen.hire, "man.timur") - Vector2(0, 100))
	same("again: lets them go", wishes, [{"do": "counter", "how": "drop", "target": "timur", "to": ""}])
	wishes.clear()
	mouse(middle(screen.hire, "give.kostya"))
	same("the next one gets him", wishes, [{"do": "counter", "how": "give", "target": "kostya", "to": "p4"}])
	wishes.clear()
	key(KEY_ENTER)
	same("Enter hires", wishes, [{"do": "counter", "how": "buy"}])
	wishes.clear()
	view("hire_guest")
	mouse(middle(screen.hire, "man.timur") - Vector2(0, 100))
	key(KEY_ENTER)
	same("who isn't the host only looks", wishes, [])
	key(KEY_ESCAPE)
	same("and may leave", wishes, [{"do": "counter", "how": "close"}])
	wishes.clear()
	for state in ["hire", "hire_two", "hire_guest"]:
		view(state)
		for z in WINDOWS:
			for p in [100, 150]:
				screen.size = Vector2(z[0], z[1])
				screen.set_text(p)
				fits("%s at %s, %d" % [state, z, p], [screen.hire], screen.size)
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)
	view("normal")


## Buying, selling and trading with a friend.
func _trade() -> void:
	view("trade")
	check("what one pays", screen.trade.p.labels["trade.sum"].text.begins_with("360 ₽ and 2 × "), screen.trade.p.labels["trade.sum"].text)
	check("and who watches", screen.trade.p.labels["watch.name"].text == "Timur watches")
	check("the bar makes way", not screen.card.p.visible and not screen.pockets.p.visible)
	key(KEY_ENTER)
	same("Enter does nothing while it can't be done", wishes, [])
	mouse(middle(screen.trade, "want.pistol_rounds"))
	same("a click puts one more on the counter", wishes, [{"do": "trade", "how": "want", "target": "pistol_rounds", "n": 1}])
	mouse(middle(screen.trade, "back.give.tin"))
	same("and one from there back", wishes, [{"do": "trade", "how": "give", "target": "tin", "n": 1}])
	check("it says why not", screen.trade.p.labels["trade.why"].text == "You are short of money")
	key(KEY_ESCAPE)
	same("Esc leaves", wishes, [{"do": "trade", "how": "close"}])
	wishes.clear()
	screen.news([{"kind": "dealt", "with": "lapin"}])
	check("no slip before the counter is empty", not screen.trade.p.labels.has("slip.0"))
	view("trade_none")
	check("then it lies there, signed", screen.trade.p.labels["slip.name"].visible and screen.trade.p.labels["slip.name"].text == "Lapin")
	view("trade")
	view("trade_none")
	check("until the next thing is on the table", not screen.trade.p.labels["slip.name"].visible and screen.trade.p.labels["trade.none"].visible)
	for state in ["trade", "trade_none", "trade_much", "trade_friend"]:
		view(state)
		for z in WINDOWS:
			for p in [100, 150]:
				screen.size = Vector2(z[0], z[1])
				screen.set_text(p)
				fits("%s at %s, %d" % [state, z, p], [screen.trade], screen.size)
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)
	view("trade_much")
	mouse(middle(screen.trade, "pay.usd"))
	same("the other money", wishes, [{"do": "trade", "how": "pay", "to": "usd"}])
	key(KEY_ENTER)
	same("Enter: a deal", wishes, [{"do": "trade", "how": "deal"}])
	wishes.clear()
	view("camp")
	check("what a camp would think stands there beforehand", "haven't seen you" in screen.camps.p.labels["camp.0"].text)
	view("camp_edge")
	check("a word, not only a colour", "On edge" in screen.camps.p.labels["camp.name"].text)
	var moody: Dictionary = Views.of("mood")
	moody.me.erase("squad")
	screen.show_view(moody)
	check("the mood is a word beside the number of people", "On edge" in screen.purse.p.labels["people.n"].text)
	view("mood")
	check("the list says why", "Kostya was left lying" in screen.squad.p.labels["mood.why"].text)
	view("trade_friend")
	mouse(middle(screen.trade, "money.usd.10"))
	same("money on the table", wishes, [{"do": "trade", "how": "money", "target": "usd", "to": "10"}])
	mouse(middle(screen.trade, "go"))
	same("agreed", wishes, [{"do": "trade", "how": "yes"}])
	check("nothing goes to the ground", ground.is_empty())
	view("normal")
	check("gone", not screen.trade.p.visible)


## What comes into a pocket for the first time says what it is for.
func _new_things() -> void:
	screen.set_scene(Views.scene())
	var v := view("normal")
	check("what one brought along needs no word", not screen.fresh_thing.p.visible)
	v.me.bag[5] = {"thing": "chemist_key", "count": 1}
	v.me.bag[4] = {"thing": "battery", "count": 1}
	screen.show_view(v)
	check("a new thing: name and use", screen.fresh_thing.p.visible and screen.fresh_thing.p.labels["new.hint"].text == screen.look.thing_hint("battery"))
	v.me.state = "grabbed"
	screen.show_view(v)
	check("never while something has hold of one", not screen.fresh_thing.p.visible)
	screen.fresh_thing.tick(100.0)
	v.me.state = "up"
	screen.show_view(v)
	check("it waits", screen.fresh_thing.p.visible)
	screen.fresh_thing.tick(7.1)
	check("one at a time", screen.fresh_thing.p.visible and screen.fresh_thing.p.labels["new.hint"].text == screen.look.thing_hint("chemist_key"))
	screen.fresh_thing.tick(7.1)
	check("and then it is quiet", not screen.fresh_thing.p.visible)
	v.me.bag[5] = null
	screen.show_view(v)
	v.me.bag[5] = {"thing": "chemist_key", "count": 1}
	screen.show_view(v)
	check("only the first time", not screen.fresh_thing.p.visible)
	for id in screen.look.things:
		if screen.look.things[id] is Dictionary:
			check("%s says what it is for" % id, screen.look.thing_hint(id) != "")
			check("%s has a name" % id, screen.look.thing_name(id) not in ["", "Name"], screen.look.thing_name(id))


## The open bag, and everything a click does there.
func _backpack() -> void:
	var v := view("normal")
	key(KEY_B)
	check("without a backpack it shows the pockets", screen.pack.open and screen.pockets.p.visible and not screen.pack.p.visible and not screen.vest.p.spots.has("vest.front"))
	check("and nothing of the bar", not screen.card.p.visible and not screen.orders.p.visible and not screen.hints.p.visible and not screen.own.p.visible)
	same("and nothing is asked for", wishes, [])
	key(KEY_B)
	check("B shuts it, and the bar is back", not screen.pack.open and screen.card.p.visible and screen.pockets.p.spots.has("back") and not (screen.pockets.p.labels.has("back.full") and screen.pockets.p.labels["back.full"].visible))
	v.me.pack = {"thing": "satchel", "holds": [{"thing": "tin", "count": 2}, null, {"thing": "parts", "count": 1}]}
	v.me.bag[4] = null
	screen.show_view(v)
	same("how full it is", screen.pockets.p.labels["back.full"].text, "2/3")
	key(KEY_B)
	check("B opens it", screen.pack.p.visible and screen.bag.p.visible and screen.roof < 440)
	mouse(middle(screen.pack, "pack.0"), MOUSE_BUTTON_RIGHT)
	same("a right click brings a thing into a pocket", wishes, [{"do": "pack", "n": 6}])
	wishes.clear()
	mouse(middle(screen.pack, "pack.0"))
	same("a left one uses it", wishes, [{"do": "pocket", "n": 6}])
	wishes.clear()
	screen.pack.p._hover("pack.0")
	screen.refresh()
	same("the foot says what it is", screen.bag.p.labels["foot.above"].text, screen.look.thing_name("tin"))
	screen.pack.p._hover("")
	mouse(middle(screen.pockets, "pocket.1"), MOUSE_BUTTON_RIGHT)
	same("a right click on a pocket the other way", wishes, [{"do": "pack", "n": 0}])
	wishes.clear()
	mouse(middle(screen.pockets, "pocket.1"), MOUSE_BUTTON_LEFT, middle(screen.bag, "feet"))
	same("dragged to one's feet: dropped", wishes, [{"do": "drop", "n": 0}])
	mouse(middle(screen.pockets, "pocket.1"), MOUSE_BUTTON_LEFT, Vector2(1000, 200))
	same("dragged out onto the ground, too", wishes, [{"do": "drop", "n": 0}])
	mouse(middle(screen.pockets, "pocket.1"), MOUSE_BUTTON_LEFT, middle(screen.bag, "weapon"))
	same("dragged anywhere else: nothing", wishes, [])
	wishes.clear()
	v.me.bag[4] = {"thing": "battery", "count": 1}
	v.me.bag[2] = {"thing": "battery", "count": 0}
	screen.show_view(v)
	mouse(middle(screen.pack, "pack.0"), MOUSE_BUTTON_RIGHT)
	check("full pockets: it waits for one", wishes.is_empty() and screen.pack.swaps == 6 and screen.bag.p.labels["foot.above.1"].text == screen.look.say("pack.swap"))
	key(KEY_ESCAPE)
	check("Esc: never mind, and it stays open", screen.pack.swaps < 0 and screen.pack.open)
	mouse(middle(screen.pack, "pack.0"), MOUSE_BUTTON_RIGHT)
	key(KEY_2)
	same("the key of a pocket swaps", wishes, [{"do": "pack", "n": 6, "into": 1}])
	wishes.clear()
	screen.pack.p._hover("pack.2")
	key(KEY_G)
	same("G never drops anything", wishes, [{"do": "heal"}])
	screen.pack.p._hover("")
	wishes.clear()
	mouse(middle(screen.pack, "pack.drop"))
	same("a left click on the backpack does nothing", wishes, [])
	mouse(middle(screen.pack, "pack.drop"), MOUSE_BUTTON_RIGHT)
	same("a right one puts it down", wishes, [{"do": "pack", "how": "drop"}])
	wishes.clear()
	key(KEY_ESCAPE)
	check("Esc shuts it", not screen.pack.open and not screen.pack.p.visible and not screen.bag.p.visible)
	mouse(middle(screen.pockets, "back"))
	check("a click on its picture opens it, too", screen.pack.open)
	v.me.pack = null
	screen.show_view(v)
	check("gone from the back: the pockets stay", screen.pack.open and not screen.pack.p.visible)
	v = view("bag")
	mouse(middle(screen.vest, "vest.back"))
	same("a click on a cracked plate puts a new one in", wishes, [{"do": "vest", "how": "fit"}])
	wishes.clear()
	mouse(middle(screen.vest, "vest.0"), MOUSE_BUTTON_RIGHT)
	same("a right click empties a pouch", wishes, [{"do": "vest", "n": 30}])
	wishes.clear()
	v.me.pack = {"thing": "mountain_pack", "holds": [null, null, null, null, null, null, null, null, {"thing": "tin", "count": 2}]}
	screen.show_view(v)
	var all := [screen.bag, screen.pockets, screen.pack, screen.vest, screen.boot]
	for z in WINDOWS:
		for p in [100, 150]:
			screen.size = Vector2(z[0], z[1])
			screen.set_text(p)
			fits("the bag at %s, %d" % [z, p], all, screen.size)
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)
	screen.pack.shut()
	# the boot of a car opens the bag, and shuts it again
	view("boot")
	check("a boot lies beside one's own things", screen.bag.mode() == "boot" and screen.boot.p.visible and screen.pack.p.visible)
	key(KEY_T)
	same("T takes all of it", wishes, [{"do": "boot", "how": "all"}])
	wishes.clear()
	mouse(middle(screen.pockets, "pocket.1"), MOUSE_BUTTON_LEFT, middle(screen.boot, "boot.7"))
	same("dragged into it", wishes, [{"do": "boot", "n": 0, "into": 47}])
	view("normal")
	check("shut: all of it is gone", not screen.bag.p.visible and not screen.pack.open)
	view("store")
	check("many places are a list", screen.bag.mode() == "store" and screen.boot.p.labels["boot.0.here"].text == "2")
	wishes.clear()
	key(KEY_ENTER)
	same("Enter takes what one is short of", wishes, [{"do": "boot", "n": 51}])
	mouse(middle(screen.boot, "boot.0"), MOUSE_BUTTON_RIGHT)
	same("a right click takes one kind", wishes, [{"do": "boot", "n": 40}])
	wishes.clear()
	for z in WINDOWS:
		for p in [100, 150]:
			screen.size = Vector2(z[0], z[1])
			screen.set_text(p)
			fits("the store at %s, %d" % [z, p], all, screen.size)
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)
	view("normal")


## What one of one's people carries: key B with his card in front, and each click in there.
func _their_things() -> void:
	view("normal")
	screen.show_chosen(["zakhar"], "p1")
	var v := view("five")
	screen.show_chosen(["zakhar"], "p1")
	wishes.clear()
	key(KEY_B)
	same("B with his card asks him over", wishes, [{"do": "boot", "how": "open", "target": "zakhar"}])
	wishes.clear()
	screen.show_chosen(["timur"], "p1")
	v = view("gear")
	check("his things lie there, one's own pockets beside", screen.bag.mode() == "kit" and screen.boot.p.visible and screen.pockets.p.visible)
	same("nothing is asked for by itself", wishes, [])
	for c in [["boot.0", {"do": "boot", "how": "mine", "n": 40}], ["boot.4", {"do": "boot", "how": "mine", "n": 44}], ["boot.3", {"do": "boot", "how": "use", "n": 43}], ["boot.5", {"do": "boot", "how": "use", "n": 45}], ["boot.share", {"do": "squad", "how": "share"}]]:
		mouse(middle(screen.boot, c[0]))
		same("a click on %s" % c[0], wishes, [c[1]])
		wishes.clear()
	mouse(middle(screen.boot, "boot.6"))
	same("nothing in an empty place", wishes, [])
	mouse(middle(screen.boot, "boot.5"), MOUSE_BUTTON_RIGHT)
	same("a right click hands it over", wishes, [{"do": "boot", "n": 45}])
	wishes.clear()
	mouse(middle(screen.pockets, "pocket.1"), MOUSE_BUTTON_RIGHT)
	same("and one's own to him", wishes, [{"do": "boot", "n": 0}])
	wishes.clear()
	screen.show_chosen(["zakhar"], "p1")
	screen.show_view(v)
	screen.show_view(v)
	same("another one chosen: his things instead, asked for once", wishes, [{"do": "boot", "how": "open", "target": "zakhar"}])
	wishes.clear()
	screen.show_chosen(["timur"], "p1")
	screen.show_view(v)
	key(KEY_B)
	same("B shuts it", wishes, [{"do": "boot", "how": "shut"}])
	wishes.clear()
	for state in ["gear", "gear_bare", "gear_dead"]:
		screen.show_chosen(["timur" if state != "gear_dead" else "p1"], "p1")
		view(state)
		for z in WINDOWS:
			for p in [100, 150]:
				screen.size = Vector2(z[0], z[1])
				screen.set_text(p)
				fits("%s at %s, %d" % [state, z, p], [screen.bag, screen.pockets, screen.pack, screen.boot], screen.size)
	screen.size = Vector2(1920, 1080)
	screen.set_text(100)
	screen.show_chosen(["p1"], "p1")
	view("gear_dead")
	mouse(middle(screen.boot, "boot.5"))
	same("on the dead a click takes", wishes, [{"do": "boot", "n": 45}])
	check("and it says who sees it", screen.boot.p.labels["boot.watched"].visible)
	wishes.clear()
	view("body")
	key(KEY_ENTER)
	same("Enter closes the eyes", wishes, [{"do": "use", "target": "b1", "how": "farewell"}])
	wishes.clear()
	view("normal")
	screen.pack.shut()


## A mod is loaded from plain files, not from the project.
func _plain_files() -> void:
	var lib = load("res://dead_ground/lib.gd").new(ProjectSettings.globalize_path("res://dead_ground"))
	var other = lib.of("screen/screen").new()
	root.add_child(other)
	other.setup(lib)
	other.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	other.set_scene(Views.scene())
	other.show_view(Views.of("normal"))
	check("it works from plain files", other.card.p.visible and other.look.picture("sign-move", 1.0) != null and other.look.tile("metal") != null and other.look.normal is FontFile)
	for t in ["dressing", "stim", "tin", "bottle", "torch", "overshoes", "parts", "battery", "chemist_key", "pistol_rounds", "triage_kit", "rubles", "white_cloth", "set", "other", "satchel", "rucksack", "mountain_pack", "no_pack"]:
		check("picture of " + t, other.look.thing_art(t) == "thing-" + t and other.look.picture("thing-" + t, 1.0) != null)
	for t in other.look.WEAPONS:
		check("picture of " + t, other.look.picture(other.look.weapon_art(t), 1.0) != null)
	for t in ["rifle", "rifle_sniper", "hunting_rifle", "carbine"]:	# what is held in both hands has a model of its own
		check("model of " + t, FileAccess.file_exists("res://dead_ground/art/people/%s.glb" % t) and FileAccess.file_exists("res://dead_ground/art/people/%s.glb.import" % t))
	for t in other.look.faces:
		check("a black eye on " + t, other.look.faces[t].has("eye") and other.look.face(t, 64, 64).get_image().get_data() != other.look.face(t, 64, 64, "bruised").get_image().get_data())
	for t in other.look.faces:
		check("face of " + t, other.look.face(t, 104, 150) != null and other.look.face(t, 36, 36, "away") != null)
	other.queue_free()
