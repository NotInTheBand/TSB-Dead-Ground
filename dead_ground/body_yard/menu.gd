extends Control
## The page before and the page after. Says what the player chose with `started`, and keeps it for the next time.

signal started
signal changed			# a switch that counts at once: text size, whole screen
signal left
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

var set := {"name": "", "role": "driver", "steer": "pointer", "text": 100, "full": false, "quality": 1, "shake": true, "lean": true, "edge": false}

var others := false		# plays with others: the match doesn't wait for a break

var _box: PanelContainer
var _in: VBoxContainer
var _first: Control


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var got = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if got is Dictionary:
		for k in set:
			if typeof(got.get(k)) == typeof(set[k]) or (set[k] is int and got.get(k) is float):
				set[k] = int(got[k]) if set[k] is int else got[k]
	set.text = 150 if set.text >= 150 else 100
	set.quality = clampi(set.quality, 0, 1)


func save() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(set, "\t"))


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
	return set.text / 100.0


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
	l.custom_minimum_size.x = 170 * _t()
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for c in choices:
		_button(("● " if c[0] == now else "") + c[1], c[0] == now, func():
			does.call(c[0])
			save()
			_again.call_deferred(), row)

var _again := Callable()


func start_page() -> void:
	_again = start_page
	_begin(760)
	_say("DEAD GROUND", 34)
	_say("The Yard: a test bench in grey boxes. Is it fun to look over your shoulder?", 15, SOFT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * _t()))
	_in.add_child(row)
	var l := _say("Your name", 15, SOFT, row)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = 170 * _t()
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var e := LineEdit.new()
	e.text = set.name
	e.placeholder_text = "As it stands on the card"
	e.max_length = 24
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_size_override("font_size", int(16 * _t()))
	e.text_changed.connect(func(t: String): set.name = t.strip_edges())
	row.add_child(e)
	_row("What you were", ROLES.map(func(r): return [r[0], r[1]]), set.role, func(v): set.role = v)
	for r in ROLES:
		if r[0] == set.role:
			_say(r[2], 15, INK)
	_row("Your person looks", [["pointer", "to the pointer"], ["walk", "where they walk (hold Ctrl: to the pointer)"]], set.steer, func(v): set.steer = v)
	_row("Text", [[100, "100 %"], [150, "150 %"]], set.text, func(v):
		set.text = v
		changed.emit())
	_row("Window", [[false, "in a window"], [true, "whole screen"]], set.full, func(v):
		set.full = v
		changed.emit())
	_row("Picture", [[1, "good"], [0, "for a weak PC"]], set.quality, func(v):
		set.quality = v
		changed.emit())
	_row("Shakes when hit", [[true, "yes"], [false, "no"]], set.shake, func(v): set.shake = v)
	_row("Camera", [[true, "leans to where you look"], [false, "stays on you"]], set.lean, func(v): set.lean = v)
	_row("Edge of the window", [[false, "does nothing"], [true, "moves the camera"]], set.edge, func(v): set.edge = v)
	_say("Right click: walk, hit, search, open. Twice, or with Shift: run. W A S D and the wheel: camera. Space: back to you. Esc: break.", 14, SOFT)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_say("This PC draws without Vulkan. The houses will look wrong. A newer driver for the graphics card may help.", 15, Color("#e0a060"))
	_first = _button("Begin", true, func():
		save()
		started.emit(), _in)
	_button("Play together", false, func():
		save()
		together.emit(), _in)
	_first.grab_focus.call_deferred()


func pause_page(go_on: Callable) -> void:
	_again = pause_page.bind(go_on)
	_begin(560)
	_say("A break", 28)
	if others:
		_say("Only for you. The match goes on, and your person stands where you left them.", 15, Color("#e0a060"))
	_row("Your person looks", [["pointer", "to the pointer"], ["walk", "where they walk"]], set.steer, func(v): set.steer = v)
	_row("Shakes when hit", [[true, "yes"], [false, "no"]], set.shake, func(v): set.shake = v)
	_row("Camera", [[true, "leans"], [false, "stays on you"]], set.lean, func(v): set.lean = v)
	_row("Edge of the window", [[false, "does nothing"], [true, "moves the camera"]], set.edge, func(v): set.edge = v)
	_row("Text", [[100, "100 %"], [150, "150 %"]], set.text, func(v):
		set.text = v
		changed.emit())
	_button("Go on", true, go_on, _in).grab_focus.call_deferred()
	_button("End it here", false, func(): left.emit(), _in)


## `over`: as the rules say it at the end.
## `again`: what the first button says. "" for whoever has to wait for the host.
func end_page(over: Dictionary, me: String, again := "Again") -> void:
	_again = end_page.bind(over, me, again)
	_begin(560)
	var c: Dictionary = over.get("count", {})
	_say("ROLL CALL" if over.get("how", "") == "through" else "NOBODY ANSWERED", 32)
	_say("You are through." if over.get("how", "") == "through" else "The street keeps its silence.", 16, SOFT)
	var s: int = int(c.get("seconds", 0))
	var lines := [["Time", "%d min %02d s" % [s / 60, s % 60]], ["You woke", _num(c, "woken")], ["Shots", _num(c, "shots")], ["Put to rest", _num(c, "killed")], ["Things found", _num(c, "found")]]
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
	if again != "":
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
