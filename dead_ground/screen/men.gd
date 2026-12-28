extends VBoxContainer
## Small plates of one's own hired men, at the left edge below the friends: name, what he does, whether he may shoot, how much is left.
## A press chooses him, with Shift one more. Only what his player can know is shown.

signal chosen(men: Array)
signal followed(id: String)		## a double click

const TEXT := Color("e9e7dc")
const QUIET := Color("b4b9ae")
const DOES := {"come": "With you", "hold": "Holds", "watch": "Watches", "get_in": "Gets in"}

var names := {}
var faces := Callable()  ## (who, pixels) -> Texture2D or null, as screen.face_of
var larger := 1.0
var picked := []
var _plates := {}
var _last := ""
var _when := -10.0


func _init() -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = MOUSE_FILTER_IGNORE


## men: [{id, does, fire, health, is, left, rounds, most}]
func show_men(men: Array) -> void:
	var ids := men.map(func(man): return man.id)
	for id in _plates.keys():
		if id not in ids:
			_plates[id].queue_free()
			_plates.erase(id)
			picked.erase(id)
	for man in men:
		if not _plates.has(man.id):
			_plates[man.id] = _plate(man.id)
			add_child(_plates[man.id])
		_fill(_plates[man.id], man)


func choose(id: String, more := false) -> void:
	if not _plates.has(id):
		return
	if more:
		if id in picked:
			picked.erase(id)
		else:
			picked.append(id)
	else:
		picked = [id]
	chosen.emit(picked.duplicate())


## Chosen elsewhere. Says nothing.
func show_picked(ids: Array) -> void:
	var now := ids.filter(func(id): return _plates.has(id))
	if now != picked:
		picked = now
		for id in _plates:
			_fill(_plates[id], _plates[id].get_meta("man", {}))


func _press(id: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if id == _last and now - _when < 0.4:
		followed.emit(id)
	else:
		choose(id, Input.is_key_pressed(KEY_SHIFT))
	_last = id
	_when = now


func _plate(id: String) -> Button:
	var plate := Button.new()
	plate.name = id
	plate.custom_minimum_size = Vector2(192, 44) * larger
	plate.focus_mode = FOCUS_NONE
	plate.pressed.connect(_press.bind(id))
	plate.draw.connect(_draw_on.bind(plate))
	return plate


func _fill(plate: Button, man: Dictionary) -> void:
	var filling := Color("3a221d") if man.is == "down" else (Color("1b3048") if man.id in picked else Color("171c1be6"))
	var edge := Color("6fb0ff") if man.id in picked else (Color("f2a48c") if man.is == "down" else Color("59605a"))
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = filling.lightened(0.06) if state == "hover" else filling
		box.border_color = edge
		box.set_border_width_all(1)
		box.corner_radius_top_right = 6
		box.corner_radius_bottom_right = 6
		box.corner_detail = 1
		plate.add_theme_stylebox_override(state, box)
	plate.set_meta("man", man)
	plate.queue_redraw()


func _draw_on(plate: Button) -> void:
	var man: Dictionary = plate.get_meta("man", {})
	if man.is_empty():
		return
	var font := get_theme_default_font()
	var big := roundi(15 * larger)
	var little := roundi(13 * larger)
	var x := 8 * larger
	var face = faces.call(man.id, roundi(36 * larger)) if faces.is_valid() else null
	if face != null:
		plate.draw_texture(face, Vector2(4, 4) * larger)
		x = 48 * larger
	plate.draw_string(font, Vector2(x, 18 * larger), str(names.get(man.id, man.id)), HORIZONTAL_ALIGNMENT_LEFT, (118 - x / larger) * larger, big, TEXT)
	var says := "%s%s" % [DOES.get(man.does, ""), "" if man.fire else ", no shooting"]
	var tint := QUIET
	if man.is == "down":
		says = "Down, %d s" % ceili(man.left)
		tint = Color("f2a48c")
	elif man.rounds * 6 <= man.most:
		says = "%s, %d rounds" % [DOES.get(man.does, ""), man.rounds]
		tint = Color("e7be7c")
	plate.draw_string(font, Vector2(x, 35 * larger), says, HORIZONTAL_ALIGNMENT_LEFT, 186 * larger - x, little, tint)
	var bar := Rect2(Vector2(122, 10) * larger, Vector2(60, 7) * larger)
	plate.draw_rect(bar, Color("2c332e"))
	plate.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(man.health / 100.0, 0, 1), bar.size.y)), Color("a3b783"))
