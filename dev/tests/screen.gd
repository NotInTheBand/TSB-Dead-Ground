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
	_people()
	_new_things()
	_plain_files()
	print("%d right, %d wrong" % [good, bad])
	quit(1 if bad else 0)


func _layout() -> void:
	# Out of the art team's table for 1920x1080
	screen.fold_orders(false)
	for t in [["pockets", "pocket.1", Rect2(1202, 932, 64, 66)], ["pockets", "pocket.4", Rect2(1202, 1002, 64, 66)], ["orders", "order.move", Rect2(1592, 908, 76, 52)],
			["orders", "order.take", Rect2(1592, 964, 76, 52)], ["friends", "friend.p2", Rect2(0, 96, 192, 56)], ["friends", "friend.p3", Rect2(0, 160, 192, 56)], ["card", "face", Rect2(520, 864, 156, 204)]]:
		same("place of " + t[1], str(screen.get(t[0]).p.spots[t[1]]), str(t[2]))
	screen.fold_orders(true)
	for t in [["order.quiet", Rect2(1594, 920, 166, 52)], ["now.torch", Rect2(1424, 976, 166, 52)], ["now.swap", Rect2(1594, 976, 166, 52)]]:
		same("place of " + t[0], str(screen.hints.p.spots[t[0]]), str(t[1]))
	for z in [[1280, 720, 100, 294, 818, 994, 1016], [1920, 1080, 150, 324, 1192, 1448, 1516], [1280, 720, 150, 198, 778, 948, 1040], [1920, 1080, 100, 508, 1192, 1424, 1580]]:
		screen.size = Vector2(z[0], z[1])
		screen.set_text(z[2])
		same("card, pockets, hints, orders at %s" % [z.slice(0, 3)], [screen.cx, screen.px, screen.hx, screen.ox], z.slice(3))
	# Nothing lies on anything else, on many windows
	for w in [1024, 1280, 1366, 1600, 1920, 2560, 3440, 3840]:
		for h in [720, 768, 900, 1080, 1440, 2160]:
			for p in [100, 125, 150]:
				screen.size = Vector2(w, h)
				screen.set_text(p)
				var apart: bool = screen.look.m.map <= screen.cx and screen.cx + screen.cw < screen.px and screen.px + screen.pw < screen.hx and screen.hx + 2 * screen.look.m.hintw + screen.look.m.g <= w and screen.px + screen.pw < screen.ox and screen.orders.top() > screen.top - screen.look.m.H * 0.2
				check("apart at %dx%d, %d" % [w, h, p], apart)
				check("names have room at %dx%d, %d" % [w, h, p], screen.look.wide("Help up", screen.look.m.small) <= screen.look.m.cellw - 2 or not screen.look.worded)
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
	key(KEY_X)
	same("an order that is off wishes nothing", wishes, [])
	check("and says why", screen.talk.notes.any(func(n) -> bool: return n[0] == "Nobody is down."))
	view("friend_down")
	key(KEY_X)
	same("X helps the only one who is down", wishes, [{"do": "help", "target": "p2"}])
	view("hand")
	key(KEY_C)
	same("C searches", wishes, [{"do": "use", "target": "s1", "how": "search"}])
	key(KEY_T)
	same("T is the first of the other verbs", wishes, [{"do": "use", "target": "s1", "how": "force"}])
	key(KEY_T, true)
	same("Shift and T the second, which can't be done", wishes, [])
	view("held")
	key(KEY_F)
	same("held fast, F fights at once", [wishes, screen.asking], [[{"do": "attack"}], ""])
	view("car")
	key(KEY_V)
	same("V gets out of a car", wishes, [{"do": "use", "target": "van", "how": "leave"}])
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
	same("a hint has its key", screen.hints.p.labels["hint.2.key"].text, "Z")
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_SPACE]:
		key(k)
		same("%s is for the camera" % OS.get_keycode_string(k), wishes, [])


func _places() -> void:
	view("grabbed")
	view("normal")
	asked.clear()
	key(KEY_F)
	same("who is just free and presses once more gets no question", [screen.asking, wishes], ["", []])
	screen.real += 2.0
	asked.clear()
	key(KEY_M)
	same("M asks where to", [screen.asking, asked, wishes], ["move", ["move"], []])
	screen.place_given(Vector2(3, 4.5))
	same("and goes there", wishes, [{"do": "go", "run": false, "at": [3.0, 4.5]}])
	same("then it's over", [screen.asking, asked], ["", ["move", ""]])
	key(KEY_F)
	screen.place_given(Vector2(3, 4), "i7")
	same("attack takes somebody", wishes, [{"do": "attack", "target": "i7"}])
	key(KEY_4)
	screen.place_given(Vector2(9, 9))
	same("the bottle lands there", wishes, [{"do": "pocket", "n": 3, "at": [9.0, 9.0]}])
	key(KEY_T)
	screen.place_given(Vector2(9, 9))
	same("Use wants something, not the ground", [wishes, screen.asking], [[], "use"])
	key(KEY_ESCAPE)
	same("Esc: never mind", [screen.asking, wishes], ["", []])
	key(KEY_M)
	mouse(Vector2(900, 300), MOUSE_BUTTON_RIGHT)
	same("right button: never mind, and the ground doesn't hear it", [screen.asking, wishes, ground], ["", [], []])
	mouse(Vector2(900, 300), MOUSE_BUTTON_RIGHT)
	same("the next one is for the ground", ground.size(), 1)
	key(KEY_G)
	key(KEY_3)
	same("G, then 3 drops it", wishes, [{"do": "drop", "n": 2}])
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
	mouse(middle(screen.hints, "now.swap"))
	same("a click on the other weapon", wishes, [{"do": "swap"}])
	pressed_at.clear()
	mouse(Vector2(100, 1000))
	check("a click on the map is for the camera", pressed_at.size() == 1 and Rect2(0, 0, 80, 140).has_point(pressed_at[0]), pressed_at)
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
	key(KEY_T, true)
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
	same("quiet, the torch and the other weapon", screen.hints.p.spots.keys(), ["order.quiet", "now.torch", "now.swap"])
	check("the twelve are away", not screen.orders.p.spots.has("order.move"))
	var quiet: Rect2 = screen.hints.p.spots["order.quiet"]
	mouse(middle(screen.hints, "now.torch"))
	same("a click on the torch", wishes, [{"do": "pocket", "n": 5}])
	mouse(middle(screen.card, "torch"))
	same("the same on the card", wishes, [{"do": "pocket", "n": 5}])
	view("hand")
	check("beside a cupboard: search, and nothing else moved", screen.hints.p.labels["hint.1.word"].text == "Search" and screen.hints.p.spots["order.quiet"] == quiet)
	view("friend_down")
	mouse(middle(screen.hints, "order.help"))
	same("a friend is down: a click helps up", wishes, [{"do": "help", "target": "p2"}])
	view("down")
	same("down: only to call", screen.hints.p.spots.keys(), ["order.call"])
	view("car")
	key(KEY_L)
	same("in a car L is its lights", [screen.hints.p.spots.keys(), wishes.size()], [["order.ride", "order.call", "now.torch", "order.hold"], 1])
	view("held")
	mouse(middle(screen.hints, "order.attack"))
	same("held fast: how to get free", wishes, [{"do": "attack"}])
	key(KEY_H)
	same("the other keys go on working", wishes, [{"do": "hold"}])
	mouse(middle(screen.orders, "fold"))
	same("the button takes all of them out, and the hints rest", [told, screen.orders.p.spots.has("order.move"), screen.hints.p.visible], [[false], true, false])
	key(KEY_K)
	same("K puts them away", [told, screen.orders.p.spots.has("order.move"), screen.hints.p.visible], [[false, true], false, true])


## One's own people: tabs, the card of a hired man, nobody chosen.
func _people() -> void:
	var clicks := []
	screen.own_pressed.connect(func(id: String, twice: bool, more: bool) -> void: clicks.append([id, twice, more]))
	view("normal")
	check("alone there are no tabs", not screen.own.p.visible)
	mouse(middle(screen.card, "face"))
	mouse(middle(screen.card, "face"))
	same("the face, once and twice", clicks, [["p1", false, false], ["p1", true, false]])
	clicks.clear()
	var top: int = screen.top
	screen.show_chosen([], "")
	check("nobody chosen: a strip and no card, pockets or hints", screen.own.p.visible and not screen.card.p.visible and not screen.pockets.p.visible and not screen.hints.p.visible)
	same("the picture doesn't jump", screen.top, top)
	mouse(screen.own.p.spots.strip.get_center())
	same("a click on the strip: chosen and followed", [clicks, ground], [[["p1", true, false]], []])
	clicks.clear()
	mouse(Vector2(700, 1000))
	same("where the card was is ground now", ground.size(), 1)
	view("five")
	screen.show_chosen(["zakhar", "timur"], "p1")
	same("a tab for each", screen.own.p.spots.keys(), ["own.p1", "own.zakhar", "own.timur", "own.lyosha", "own.kostya"])
	mouse(middle(screen.own, "own.lyosha"))
	same("a click on a tab", clicks, [["lyosha", false, false]])
	check("the first chosen fills the card", screen.card.p.labels["name"].text == "Захар" and screen.card.p.labels["role"].text == "Sniper" and not screen.pockets.p.visible)
	same("the four orders for men", screen.hints.p.spots.keys(), ["men.follow", "order.hold", "order.look", "men.fire"])
	mouse(middle(screen.hints, "men.follow"))
	same("with me", wishes, [{"do": "follow"}])
	key(KEY_V)
	same("V: don't shoot", wishes, [{"do": "hold_fire"}])
	key(KEY_X)
	same("X: the only one who is down", wishes, [{"do": "help", "target": "kostya"}])
	view("down_men")
	key(KEY_X)
	same("one lies there oneself: X is help for that", wishes, [{"do": "help", "target": "p1"}])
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
	for t in ["dressing", "stim", "tin", "bottle", "torch", "overshoes", "parts", "battery", "chemist_key", "pistol_rounds", "triage_kit", "rubles", "white_cloth", "set", "other"]:
		check("picture of " + t, other.look.thing_art(t) == "thing-" + t and other.look.picture("thing-" + t, 1.0) != null)
	for t in other.look.WEAPONS:
		check("picture of " + t, other.look.picture("weapon-" + t, 1.0) != null)
	for t in other.look.FACES:
		check("face of " + t, other.look.face(t, 104, 150) != null and other.look.face(t, 36, 36, "away") != null)
	other.queue_free()
