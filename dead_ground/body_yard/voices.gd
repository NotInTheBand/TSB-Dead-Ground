extends Control
## Words above heads. Whoever is in sight has them above the head. Whoever is only heard has them roughly where the sound
## came from, in a paler box with a wide mark below, and they fade as they get old.
## Texts are plain Labels: they may come from strangers.

const INK := Color("#e8e4d8")
const PLATE := Color(0.055, 0.07, 0.075, 0.84)

var text_size := 1.0
var keep_off := Rect2()	# the goals: words stay beside them
var clear := {}			# id -> Rect2: whoever must not vanish under words
var window := Rect2()	# what can be done here: words go above it
var faces := Callable()		# (who, pixels) -> Texture2D or null: the painted face beside the words
var height := Callable()		# height of the land at a place, where it isn't flat
var _said := []		# {who, at, off, label, age, seconds, sure}
var _names := {}		# id -> Label
var _hint: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _label(text: String, big: float) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", int(big * text_size))
	l.add_theme_color_override("font_color", INK)
	add_child(l)
	return l


func _plate(l: Label, sure: bool) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = PLATE if sure else Color(PLATE, 0.6)
	b.set_corner_radius_all(4)
	b.set_content_margin_all(7.0 * text_size)
	b.content_margin_top = 4.0 * text_size
	b.content_margin_bottom = 4.0 * text_size
	b.border_width_bottom = 2
	b.border_color = Color("#a5b36f") if sure else Color("#8d9396")
	l.add_theme_stylebox_override("normal", b)


func say(who: String, who_name: String, text: String, at: Vector2, off: float, seconds: float, under := "", answers := false) -> void:
	for s in _said.duplicate():
		if s.who == who:		# one voice says one thing at a time
			s.label.queue_free()
			_said.erase(s)
	var l := _label((who_name + ": " if who_name != "" and off > 0.0 else "") + text, 15)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _wide(l) > 280.0 * text_size else TextServer.AUTOWRAP_OFF		# one that may wrap is a line too high
	var wide := _wide(l)
	l.custom_minimum_size.x = minf(wide + 18.0 * text_size, 300.0 * text_size)
	_plate(l, off <= 0.0)
	# a face only for whoever is seen or called by name
	var side := int(38 * text_size)
	var face = faces.call(who, side) if faces.is_valid() and (off <= 0.0 or who_name != "") else null
	if face != null:
		var pad := int(4 * text_size)
		var box: StyleBoxFlat = l.get_theme_stylebox("normal")
		box.content_margin_left += side + pad
		l.custom_minimum_size += Vector2(side + pad, 0)
		l.custom_minimum_size.y = side + 2 * pad
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var photo := TextureRect.new()
		photo.texture = face
		photo.position = Vector2(pad, pad)
		photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_child(photo)
	if under != "" and answers:
		# he says it himself, a moment later: a box of its own under the first, not a translation
		var own := _label(under, 15)
		own.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _wide(own) > 280.0 * text_size else TextServer.AUTOWRAP_OFF
		own.custom_minimum_size.x = minf(_wide(own) + 18.0 * text_size, 300.0 * text_size)
		_plate(own, off <= 0.0)
		own.reset_size()
		own.visible = false
		_said.append({"who": who, "at": at, "off": off, "label": own, "age": -0.9, "seconds": maxf(seconds, 1.5) - 0.9})
	elif under != "":
		_below(l, under)
	l.reset_size()
	_said.append({"who": who, "at": at, "off": off, "label": l, "age": 0.0, "seconds": maxf(seconds, 1.5)})


## How wide its words are in its own letters, or a short line gets an empty one below it.
func _wide(l: Label) -> float:
	return ceilf(l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x)


## The small English under words of another language. It lies in the same box, whose own letters move up for it.
func _below(l: Label, under: String) -> void:
	var small := _label(under, 12)
	small.reparent(l, false)
	small.add_theme_color_override("font_color", Color("#b9b8ad"))
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var side := 7.0 * text_size
	var wide := ThemeDB.fallback_font.get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * text_size)).x
	l.custom_minimum_size.x = maxf(l.custom_minimum_size.x, minf(wide + side * 2.0 + 4.0, 300.0 * text_size))
	var room: float = l.custom_minimum_size.x - side * 2.0
	var rows := ceili(wide / room)
	var high := ThemeDB.fallback_font.get_height(int(12 * text_size)) * rows + 2.0
	l.get_theme_stylebox("normal").content_margin_bottom += high
	small.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	small.offset_left = side
	small.offset_right = -side
	small.offset_top = -high - 4.0 * text_size
	small.offset_bottom = -4.0 * text_size


## `places`: id -> Vector3 above the head, for whoever is in sight now.
func frame(dt: float, camera: Camera3D, places: Dictionary, names: Dictionary, bottom: float) -> void:
	var taken: Array[Rect2] = []
	if window.has_area():
		taken.append(window)
	for s in _said.duplicate():
		s.age += dt
		var l: Label = s.label
		if s.age > s.seconds + 0.8:
			l.queue_free()
			_said.erase(s)
			continue
		l.visible = s.age >= 0.0
		var sees: bool = places.has(s.who)
		var p: Vector3 = places[s.who] if sees else Vector3(s.at.x, 2.0 + (height.call(s.at) if height.is_valid() else 0.0), s.at.y)
		if sees:
			s.at = Vector2(p.x, p.z)
		var on := camera.unproject_position(p)
		l.position = (on - Vector2(l.size.x * 0.5, l.size.y + (14.0 if not names.has(s.who) else 34.0 * text_size))).round()
		# a voice from off the picture stays at its edge
		var room := Rect2(8, 56, size.x - l.size.x - 16, bottom - l.size.y - 64)
		l.position = l.position.clamp(room.position, room.end)
		if keep_off.has_area() and keep_off.grow(6.0).intersects(Rect2(l.position, l.size)):
			l.position.x = maxf(8.0, keep_off.position.x - l.size.x - 8.0)
		var full: Array[Rect2] = taken.duplicate()
		for id in clear:
			if id != s.who:
				full.append(clear[id])
		for k in 6:		# everybody's words can be read, and nobody dangerous stands behind them
			var box := Rect2(l.position, l.size)
			var other := full.find_custom(func(t): return t.intersects(box))
			if other < 0:
				break
			var above: float = full[other].position.y - l.size.y - 5.0
			l.position.y = above if above > 50.0 else full[other].end.y + 5.0
		taken.append(Rect2(l.position, l.size))
		var old: float = clampf((s.age - s.seconds) / 0.8, 0.0, 1.0)
		l.modulate.a = (1.0 - old) * (1.0 if s.off <= 0.0 or sees else lerpf(0.95, 0.5, s.age / s.seconds))
	for id in _names.keys():
		if not names.has(id):
			_names[id].queue_free()
			_names.erase(id)
	for id in names:
		if not _names.has(id):
			var l := _label(names[id].text, 13)
			l.add_theme_constant_override("outline_size", 5)
			l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.045, 0.9))
			_names[id] = l
		var n: Label = _names[id]
		n.text = names[id].text
		n.modulate = Color(1, 1, 1, names[id].strong)
		var on := camera.unproject_position(names[id].at)
		n.position = (on - Vector2(n.size.x * 0.5, n.size.y)).round()


## What lies under the pointer.
func hint(text: String, at: Vector2) -> void:
	if _hint == null:
		_hint = _label("", 14)
		_plate(_hint, true)
		_hint.z_index = 2
	_hint.visible = text != ""
	if text != "":
		if _hint.text != text:
			_hint.text = text
			_hint.reset_size()
		_hint.position = (at + Vector2(18, 14)).clamp(Vector2(4, 4), size - _hint.size - Vector2(4, 4)).round()


func wipe() -> void:
	for s in _said:
		s.label.queue_free()
	_said.clear()
	for id in _names:
		_names[id].queue_free()
	_names.clear()
	hint("", Vector2.ZERO)
