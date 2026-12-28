extends Control
## Words above people's heads. First what somebody says in their own language, a moment later and smaller the English.
## Whoever can't be seen is shown roughly where they were heard, with a broken edge.

const MOST := 6  ## at once
const TEXT := Color("e9e7dc")
const QUIET := Color("b4b9ae")
const PLATE := Color("171c1be6")
const EDGE := Color("59605a")
const MINE := Color("e7be7c")  ## edge of what one's own men say

## Where somebody's head is on the screen: Callable(id) -> {at: Vector2, seen: bool, mine: bool}, or {} if nobody would hear it.
var where := Callable()
var larger := 1.0  ## the player's size of text
var now := 0.0
var lines := []  ## {who, words, small, how, from, until, pause}


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


func say(who: String, words: String, small := "", how := "say", pause := 0.9) -> void:
	lines = lines.filter(func(l): return l.who != who)  # nobody says two things at once
	var long := 2.2 + 0.055 * (words.length() + small.length()) + (pause if small != "" else 0.0)
	lines.append({"who": who, "words": words, "small": small, "how": how, "from": now, "until": now + minf(long, 8.0), "pause": pause})
	if lines.size() > MOST:
		lines.pop_front()


func tick(dt: float) -> void:
	now += dt
	lines = lines.filter(func(l): return l.until > now)
	queue_redraw()


func _draw() -> void:
	if not where.is_valid():
		return
	var font := get_theme_default_font()
	var big := roundi(17 * larger)
	var little := roundi(14 * larger)
	var taken: Array[Rect2] = []
	for line in lines:
		var head: Dictionary = where.call(line.who)
		if head.is_empty():
			continue
		var fade: float = clampf(minf((now - line.from) / 0.15, (line.until - now) / 0.4), 0.0, 1.0)
		var both: bool = line.small != "" and now - line.from >= line.pause
		var a := font.get_string_size(line.words, HORIZONTAL_ALIGNMENT_LEFT, -1, big)
		var b := font.get_string_size(line.small, HORIZONTAL_ALIGNMENT_LEFT, -1, little) if line.small != "" else Vector2.ZERO
		# The plate has its whole size from the start, so that nothing jumps when the English comes.
		var room := Vector2(maxf(a.x, b.x) + 20, a.y + b.y + 10)
		var box := Rect2(head.at - Vector2(room.x / 2, room.y + 12), room)
		box.position.x = clampf(box.position.x, 4, maxf(4, size.x - room.x - 4))
		for i in 8:
			var hits := taken.filter(func(r): return r.grow(3).intersects(box))
			if hits.is_empty():
				break
			box.position.y = hits[0].position.y - room.y - 5
		box.position.y = maxf(box.position.y, 4)
		taken.append(box)
		var tint := Color(1, 1, 1, fade)
		var edge: Color = (MINE if head.get("mine", false) else EDGE) * tint
		draw_rect(box, PLATE * tint)
		if head.get("seen", true):
			draw_rect(box, edge, false, 1.0)
			var foot := Vector2(clampf(head.at.x, box.position.x + 10, box.end.x - 10), box.end.y)
			draw_colored_polygon([foot + Vector2(-6, 0), foot + Vector2(6, 0), foot + Vector2(0, 7)], PLATE * tint)
		else:
			for side in [[box.position, Vector2(box.end.x, box.position.y)], [Vector2(box.end.x, box.position.y), box.end], [box.end, Vector2(box.position.x, box.end.y)], [Vector2(box.position.x, box.end.y), box.position]]:
				draw_dashed_line(side[0], side[1], edge, 1.5, 6.0)
		var mid := box.get_center().x
		draw_string(font, Vector2(mid - a.x / 2, box.position.y + 5 + font.get_ascent(big)), line.words, HORIZONTAL_ALIGNMENT_LEFT, -1, big, (QUIET if line.how == "whisper" else TEXT) * tint)
		if both:
			var comes := Color(1, 1, 1, fade * clampf((now - line.from - line.pause) / 0.2, 0.0, 1.0))
			draw_string(font, Vector2(mid - b.x / 2, box.position.y + 5 + a.y + font.get_ascent(little)), line.small, HORIZONTAL_ALIGNMENT_LEFT, -1, little, QUIET * comes)
