extends Label
## Three lines for somebody who has never played this, one after the other: look, walk, search. Each stays until it was
## done once, and none comes back while the program runs.

const LINES := [
	"Move the pointer. Your person looks there, and you see only that.",
	"Right click on the ground: walk there. Twice: run, but that is loud.",
	"Stand beside something with a yellow dot and press %s: search it, or take it.",
]
const LEAST := 2.5			# seconds, so that a line can be read even if somebody does it at once

var at := 0
var third := ""			# in place of the third line, where a scene has nothing to search
var third_by = 12.0		# what ends it: "hands" full, sitting in a "car", or so many seconds

var _shown := 0.0
var _turned := 0.0
var _faced = null
var _from = null
var _did := [false, false, false]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#0e1213", 0.92)
	s.border_color = Color("#6fb0ff")
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(12)
	add_theme_stylebox_override("normal", s)
	add_theme_color_override("font_color", Color("#e8e4d8"))
	visible = false


## In every tick. `key` is what is printed on the key for searching.
func hear(view: Dictionary, news: Array, key: String, dt: float) -> void:
	if at >= LINES.size() or not view.has("me"):
		visible = false
		return
	var me: Dictionary = view.me
	var here := Vector2(me.at[0], me.at[1])
	_shown += dt
	# all three from the start: nobody is told what they have already done
	if _faced != null:
		_turned += absf(angle_difference(_faced, me.facing))
	_faced = me.facing
	if _from == null:
		_from = here
	_did[0] = _did[0] or _turned > 2.5
	_did[1] = _did[1] or here.distance_to(_from) > 3.0
	_did[2] = _did[2] or (news.any(func(n): return n.get("kind", "") == "found") if third == "" else me.get("hands", "") != "" if third_by is String and third_by == "hands" \
			else me.get("car") is Dictionary if third_by is String else at == 2 and _shown > third_by)
	while at < LINES.size() and _did[at] and (_shown == 0.0 or _shown > LEAST):
		at += 1
		_shown = 0.0
	if at < LINES.size():
		var signs: Array = me.get("signs", []).filter(func(s): return s[2])
		text = "%s: walk to the yellow sign and press %s." % [signs[0][1], key] if at == 2 and not signs.is_empty() else third if at == 2 and third != "" else LINES[at] % key if LINES[at].contains("%s") else LINES[at]
	# whoever fights or lies on the ground has no time to read
	visible = at < LINES.size() and me.state == "up"


## Above the card, in the middle, clear of the short messages that stand right on it.
func place(card_top: float, big: float) -> void:
	add_theme_font_size_override("font_size", int(18 * big))
	reset_size()
	var win := get_viewport_rect().size
	position = Vector2((win.x - size.x) / 2.0, card_top - size.y - 64.0 * big)
