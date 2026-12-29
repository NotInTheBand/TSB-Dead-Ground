extends Control
## The page before and the page after. Says what the player chose with `started`, and keeps it for the next time,
## apart from the name: that one is only remembered while the program runs.

signal started
signal onward			# into the scene that follows, with everything one has
signal changed			# a switch that counts at once: text size, whole screen
signal left
signal level_wanted(to: String)	# another level in the middle of a match
signal together			# the page for playing with others (lobby_page.gd)

const FILE := "user://yard.json"
const PLATE := Color("#0e1213")
const INK := Color("#e8e4d8")
const SOFT := Color("#a9aba2")
const CAN := Color("#6fb0ff")
const ROLES := [
	["driver", "Driver", "Opens any lock without a noise. It takes a while."],
	["medic", "Medic", "Drags a friend who is down and works on them on the way. Alone: starts with a stim."],
	["scout", "Scout", "Looks far through a scope, and sees nothing beside it."],
	["signaller", "Signaller", "Puts the radio down somewhere and lets it hiss from afar."],
]

const LEVELS := [
	["easy", "Easy", "They notice you late, and you get up again. For everybody who is new here."],
	["normal", "Normal", "They come faster and hurt more. A mistake costs you something."],
	["hard", "Hard", "Every noise counts, and one grab too many is the end. For whoever knows the street."],
]

## Whoever gives no name gets one, so that the radio has something to call.
const NAMELESS := {"p1": "Tolley", "p2": "Rudd", "p3": "Keene", "p4": "Ansell"}

var set := {"name": "", "role": "driver", "text": 100, "full": false, "quality": 1, "shake": true, "edge": false, "orders": false, "less": false, "level": "easy", "ears": true, "lessons": true, "scene": ""}

var guest := false		# somebody else hosts, and so chooses the level
var others := false		# plays with others: the match doesn't wait for a break

var _box: PanelContainer
var _in: VBoxContainer
var _first: Control


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var got = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if got is Dictionary:
		got.erase("name")
		for k in set:
			if typeof(got.get(k)) == typeof(set[k]) or (set[k] is int and got.get(k) is float):
				set[k] = int(got[k]) if set[k] is int else got[k]
	set.text = 150 if set.text >= 150 else 100
	if not LEVELS.any(func(l): return l[0] == set.level):
		set.level = "easy"
	set.quality = clampi(set.quality, 0, 1)


func save() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f != null:
		var kept := set.duplicate()
		kept.erase("name")
		f.store_string(JSON.stringify(kept, "\t"))


func _begin(wide: float) -> void:
	for c in get_children():
		c.queue_free()
	visible = true
	var back := ColorRect.new()
	back.color = Color(0.02, 0.026, 0.03, 0.72)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.follow_focus = true		# with large letters the first button would lie below the window
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var mid := CenterContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(mid)
	_box = PanelContainer.new()
	_box.custom_minimum_size.x = wide * _t()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(PLATE, 0.95)
	s.border_color = Color("#3b4245")
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(26 * _t())
	_box.add_theme_stylebox_override("panel", s)
	mid.add_child(_box)
	_in = VBoxContainer.new()
	_in.add_theme_constant_override("separation", int(9 * _t()))
	_box.add_child(_in)


func _t() -> float:
	var high := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	return set.text / 100.0 * maxf(1.0, high / 1000.0)		# as large on a 1440p screen as on one with 1080


func _say(text: String, big := 16, colour := INK, into: Control = null) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", int(big * _t()))
	l.add_theme_color_override("font_color", colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(into if into != null else _in).add_child(l)
	return l


func _button(text: String, chosen: bool, does: Callable, into: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_font_size_override("font_size", int(16 * _t()))
	b.add_theme_color_override("font_color", INK if not chosen else Color("#d6e8ff"))
	for state in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("#20303f") if chosen else (Color("#262c2e") if state == "hover" else Color("#1a1f21"))
		s.border_color = CAN if chosen or state in ["hover", "focus"] else Color("#3b4245")
		s.set_border_width_all(2 if chosen or state == "focus" else 1)
		s.set_corner_radius_all(3)
		s.content_margin_left = 14 * _t()
		s.content_margin_right = 14 * _t()
		s.content_margin_top = 6 * _t()
		s.content_margin_bottom = 6 * _t()
		if state == "focus":
			s.draw_center = false
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(does)
	into.add_child(b)
	return b


func _row(label: String, choices: Array, now, does: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * _t()))
	_in.add_child(row)
	var l := _say(label, 15, SOFT, row)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = 190 * _t()
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for c in choices:
		_button(("> " if c[0] == now else "") + c[1], c[0] == now, func():
			does.call(c[0])
			save()
			_again.call_deferred(), row)

var _again := Callable()


func start_page() -> void:
	_back = Callable()
	_again = start_page
	_begin(760)
	_say("DEAD GROUND", 34)
	_say("The Yard: a test bench. Is it fun to look over your shoulder?", 15, SOFT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * _t()))
	_in.add_child(row)
	var l := _say("Your name", 15, SOFT, row)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = 190 * _t()
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var e := LineEdit.new()
	e.text = set.name
	e.placeholder_text = "Empty: you are Tolley"
	e.max_length = 24
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_size_override("font_size", int(16 * _t()))
	e.text_changed.connect(func(t: String): set.name = t.strip_edges())
	row.add_child(e)
	load("res://dead_ground/body_yard/scenes.gd").add_row(self)
	_level_row(func(v): set.level = v)
	_row("What you were", ROLES.map(func(r): return [r[0], r[1]]), set.role, func(v): set.role = v)
	for r in ROLES:
		if r[0] == set.role:
			_say(r[2], 15, INK)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_say("This PC draws the simple way (OpenGL). Nothing is missing. If it is slow, choose the picture for a weak PC under Settings.", 14, Color("#e0a060"))
	_say("Right click: walk, hit, search, open. Twice: run. F: whatever is beside you. Hold Alt and your person looks where you point: you see only what they look at. A break (Esc) has all keys.", 15, INK)
	_first = _button("Begin", true, func():
		save()
		started.emit(), _in)
	_button("Play together", false, func():
		save()
		together.emit(), _in)
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", int(8 * _t()))
	_in.add_child(more)
	_button("Keys", false, func(): keys_page(start_page), more)
	_button("Settings", false, func(): settings_page(start_page), more)
	_button("Close the program", false, func(): get_tree().quit(), more)
	_first.grab_focus.call_deferred()


func settings_page(back: Callable) -> void:
	_again = settings_page.bind(back)
	_back = back
	_begin(820)
	_say("Settings", 28)
	_row("Hear from your character", [[true, "yes"], [false, "no"]], set.ears, _switch.bind("ears"))
	_say("Yes: a ring around your person shows from where a noise came that you can't see, and how far your own noises went. Later you hear from there, too. No: neither.", 13, SOFT)
	_row("Lines that teach", [[true, "yes"], [false, "no"]], set.lessons, _switch.bind("lessons"))
	_row("Orders (K)", [[false, "what you need now"], [true, "all twelve"]], set.orders, _switch.bind("orders"))
	_row("On the screen", [[false, "everything"], [true, "less"]], set.less, _switch.bind("less"))
	_row("Edge of the window", [[false, "does nothing"], [true, "moves the camera"]], set.edge, _switch.bind("edge"))
	_row("Shakes when hit", [[true, "yes"], [false, "no"]], set.shake, _switch.bind("shake"))
	_row("Text", [[100, "100 %"], [150, "150 %"]], set.text, _switch.bind("text"))
	_row("Window (F11)", [[false, "in a window"], [true, "whole screen"]], set.full, _switch.bind("full"))
	_row("Picture", [[1, "good"], [0, "for a weak PC"]], set.quality, _switch.bind("quality"))
	_back_button(back)


func _switch(v, what: String) -> void:
	set[what] = v
	changed.emit()


const KEYS := [
	["Left click, a box", "choose who gets your orders: your person, or whoever you hired. Shift: one more, or one less. On bare ground: nobody"],
	["Right click", "do it: walk, hit, shoot, search, open, take, whatever lights up. Held: walk on"],
	["Right click twice, or Shift", "run, also at one of them to strike. Held: run after the pointer. It is loud"],
	["Alt held", "your person looks where the pointer is. You see only what they look at"],
	["R", "then click: they keep looking there, also while they walk"],
	["F", "whatever is beside you: search, take, open, help up, get in and out. Held fast: again and again"],
	["G", "heal, with the smallest thing that helps, also out of the backpack"],
	["C", "throw, then click where. The ring is how far it is heard"],
	["V", "hold fire, or shoot at whoever comes close"],
	["Tab", "the other weapon"],
	["F1, F2 to F4", "your person, whoever you hired. Again: the camera follows them, like a double left click"],
	["W A S D, middle button", "move the camera. It stays where you leave it"],
	["Q, E, wheel", "turn the camera left or right, nearer or farther"],
	["Space", "everything stands still, and you can look around and give orders. Only when you play alone"],
	["Z, H", "quiet: slow, and hardly anybody hears you. Stay where you are"],
	["L, N", "your torch, if you have one. What only your person can do"],
	["1 to 6", "use what is in that pocket"],
	["B", "your backpack. Left click uses a thing, right click moves it over, or drag it"],
	["M", "the large map, where the land is large enough for one. The game goes on"],
	["J, Enter", "call out, say something"],
	["O, I, K", "what to do, how good your person is at things, and all orders"],
	["Esc, F11", "a break, whole screen"],
]


func _level_row(does: Callable) -> void:
	_row("How hard", LEVELS.map(func(l): return [l[0], l[1]]), set.level, does)
	for l in LEVELS:
		if l[0] == set.level:
			_say(l[2], 15, INK)


func keys_page(back: Callable) -> void:
	_again = keys_page.bind(back)
	_back = back
	_begin(820)
	_say("Keys", 28)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(18 * _t()))
	grid.add_theme_constant_override("v_separation", int(3 * _t()))
	_in.add_child(grid)
	for k in KEYS:
		var l := _say(k[0], 15, Color("#d6e8ff"), grid)
		l.size_flags_horizontal = Control.SIZE_FILL
		l.custom_minimum_size.x = 150 * _t()
		_say(k[1], 15, INK, grid)
	_say("What you can do right now stands beside your pockets, with its key. You can click it there, too.", 13, SOFT)
	_back_button(back)

var _back := Callable()


func _back_button(back: Callable) -> void:
	_button("Back", true, back, _in).grab_focus.call_deferred()


## Esc on a page: one page back, or on with the game. False if there is nowhere to go.
func escape() -> bool:
	if visible and _back.is_valid():
		var b := _back
		_back = Callable()
		b.call()
		return true
	return false


func pause_page(go_on: Callable) -> void:
	_again = pause_page.bind(go_on)
	_back = go_on
	_begin(560)
	_say("A break", 28)
	if others:
		_say("Only for you. The match goes on, and your person stands where you left them.", 15, Color("#e0a060"))
	if not guest:
		_level_row(func(v):
			set.level = v
			level_wanted.emit(v))
	_button("Go on", true, go_on, _in).grab_focus.call_deferred()
	_button("Keys", false, func(): keys_page(pause_page.bind(go_on)), _in)
	_button("Settings", false, func(): settings_page(pause_page.bind(go_on)), _in)
	_button("End it here", false, func(): left.emit(), _in)


## `over`: as the rules say it at the end.
## `again`: what the first button says. "" for whoever has to wait for the host.
func end_page(over: Dictionary, me: String, again := "Again", next := "") -> void:
	_again = end_page.bind(over, me, again, next)
	_back = Callable()
	_begin(560)
	var c: Dictionary = over.get("count", {})
	var through: bool = over.get("how", "") == "through"
	var card := str(over.get("card", ""))
	_say((card if through and card != "" else "You are through" if through else "Nobody answered").to_upper(), 32)
	for t in [over.get("sub", ""), over.get("came", "")]:
		if str(t) != "":
			_say(str(t).replace("{me}", set.name if set.name != "" else str(NAMELESS.get(me, "Tolley"))), 17, INK)
	var s: int = int(c.get("seconds", 0))
	if next == "":
		_say("That's all there is for now. It can go another way next time." if through else "It is over here.", 14, SOFT)
	var lines := [["Time", "%d min %02d s" % [s / 60, s % 60]], ["Shots", _num(c, "shots")], ["Put to rest", _num(c, "ours")], ["Things found", _num(c, "found")], ["Rubles earned", _num(c, "earned")], ["Dollars earned", _num(c, "earned_usd")], ["Men hired", _num(c, "hired")]].filter(func(l): return l[1] != "0")
	var down = c.get("down", {})
	if down is Dictionary and int(down.get(me, 0)) > 0:
		lines.append(["Went down", str(int(down[me]))])
	var ups = c.get("ups", {})
	if ups is Dictionary and int(ups.get(me, 0)) > 0:
		lines.append(["Got friends up", str(int(ups[me]))])
	if int(c.get("back", 0)) > 0:
		lines.append(["Began again at a stove", _num(c, "back")])
	for l in lines:
		var row := HBoxContainer.new()
		_in.add_child(row)
		_say(l[0], 17, SOFT, row)
		var v := _say(l[1], 17, INK, row)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if next != "":
		_button("Go on: " + next, true, func(): onward.emit(), _in).grab_focus.call_deferred()
		_button(again, false, func(): started.emit(), _in)
	elif again != "":
		_button(again, true, func(): started.emit(), _in).grab_focus.call_deferred()
	else:
		_say("The host decides whether it begins again.", 15, SOFT)
	_button("To the first page", false, func(): left.emit(), _in)


func _num(c: Dictionary, k: String) -> String:
	return str(int(c.get(k, 0)))


func shut() -> void:
	for c in get_children():
		c.queue_free()
	visible = false
