extends PanelContainer
## The counter at which the host hires men and says who gets whom. Everybody sees it, only the host can press something.
## It decides nothing: it shows what hiring.gd says (`view`) and sends wishes.

signal wish(what: Dictionary)

const TEXT := Color("e9e7dc")
const QUIET := Color("b4b9ae")
const CHOSEN := Color("6fb0ff")
const MISSING := Color("e7be7c")

var words := {}  ## echo_words.json
var men := {}  ## hired.json, men
var names := {}  ## hero -> name to show, as plain text
var faces := Callable()  ## (who, pixels) -> Texture2D or null, as screen.face_of
var me := ""
var host := ""
var larger := 1.0
var _rows: VBoxContainer
var _keep := ""  ## what has the keys, so that a new picture doesn't take them away


func _init() -> void:
	add_theme_stylebox_override("panel", _box(Color("171c1bf5"), Color("59605a"), 18))


func show_view(view: Dictionary) -> void:
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	_keep = str(held.name) if held != null and is_ancestor_of(held) else _keep
	for child in get_children():
		child.queue_free()
		remove_child(child)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", roundi(8 * larger))
	add_child(_rows)
	var mine: bool = me == host
	var top := HBoxContainer.new()
	top.add_child(_label(words.counter.purse.format({"n": view.rubles}), 20, TEXT))
	_rows.add_child(top)
	for man in view.men:
		_rows.add_child(_man(man, view, mine))
	if view.men.is_empty():
		_rows.add_child(_label("Nobody is left to hire.", 16, QUIET))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", roundi(12 * larger))
	var says := ""
	var tint := QUIET
	if not view.to_place.is_empty():
		says = "Who gets %s?" % _name(view.to_place[0])
		tint = MISSING
	elif not mine:
		says = "%s decides." % names.get(host, host)
	elif view.draft.is_empty():
		says = "Nobody has to be hired."
	else:
		says = "%d rubles" % view.price
	var told := _label(says, 16, tint)
	told.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(told)
	if mine:
		var buy := _button(words.counter.hire, "buy", view.ready, {"do": "buy"})
		foot.add_child(buy)
		foot.add_child(_button("Close", "close", true, {"do": "close"}))
	_rows.add_child(foot)
	if _keep != "" and mine:
		var again := find_child(_keep, true, false)
		if again is Button and not again.disabled:
			again.grab_focus.call_deferred()


func _man(man: String, view: Dictionary, mine: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(10 * larger))
	var picked: bool = view.draft.has(man)
	var price := int(men[man].price)
	var left: int = int(view.rubles) - int(view.price)
	var face = faces.call(man, roundi(48 * larger)) if faces.is_valid() else null
	if face != null:
		var photo := TextureRect.new()
		photo.texture = face
		photo.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(photo)
	var who := VBoxContainer.new()
	who.custom_minimum_size.x = 210 * larger
	who.add_theme_constant_override("separation", 0)
	who.add_child(_label(_name(man), 18, TEXT))
	who.add_child(_label(str(words.roles[man]), 14, QUIET))
	row.add_child(who)
	if not picked:
		var enough := left >= price
		var says: String = "%d rubles" % price if enough else words.counter.short.format({"n": price - left})
		var label := _label(says, 16, QUIET if enough else MISSING)
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(label)
		if mine:
			row.add_child(_button("Choose", "pick_" + man, enough, {"do": "pick", "man": man, "yes": true}))
		return row
	for hero in names:
		var chosen: bool = view.draft[man] == hero
		var button := _button(str(names[hero]), "give_%s_%s" % [man, hero], mine, {"do": "give", "man": man, "hero": hero}, chosen)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(button)
	if mine:
		row.add_child(_button("Not him", "drop_" + man, true, {"do": "pick", "man": man, "yes": false}))
	return row


func _name(man: String) -> String:
	return "%s (%s)" % [words.names[man][0], words.names[man][1]]


func _label(text: String, size_: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_font_size_override("font_size", roundi(size_ * larger))
	label.add_theme_color_override("font_color", tint)
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	return label


func _button(text: String, id: String, on: bool, what: Dictionary, chosen := false) -> Button:
	var button := Button.new()
	button.name = id
	button.text = ("✓ " if chosen else "") + text
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.disabled = not on
	button.clip_text = text.length() > 14
	button.custom_minimum_size = Vector2(90, 36) * larger
	button.add_theme_font_size_override("font_size", roundi(16 * larger))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var filling := Color("1b3048") if chosen else Color("28312f")
		button.add_theme_stylebox_override(state, _box(filling.lightened(0.08) if state == "hover" else filling,
			CHOSEN if chosen or state == "focus" else Color("3f4a47"), 8, 2 if state == "focus" else 1))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, TEXT)
	button.add_theme_color_override("font_disabled_color", TEXT if chosen else Color("8b918a"))
	button.pressed.connect(func(): wish.emit(what))
	return button


func _box(filling: Color, edge: Color, room: int, wide := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = filling
	box.border_color = edge
	box.set_border_width_all(wide)
	box.set_corner_radius_all(5)
	box.corner_detail = 1
	box.set_content_margin_all(room * larger)
	return box
