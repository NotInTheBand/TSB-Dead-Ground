extends Node2D
## Draws the small made-up world from above, to look at. Nothing of this is part of the mod.

const M := 18.0  ## px for a metre
const SIDE := {"hero": Color("6fb0ff"), "west": Color("7d8c5c"), "ru": Color("b08a55"), "town": Color("c9b8a0"), "foe": Color("8a3a34")}

var w
var middle := Vector2.ZERO
var zoom := 1.0
var paint := Callable()  ## more to draw below the people


func spot(p: Vector2) -> Vector2:
	return get_viewport_rect().size / 2 + (p - middle) * M * zoom


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(get_viewport_rect(), Color("4b4d3c"))
	if paint.is_valid():
		paint.call(self)
	for box in w.boxes:
		draw_rect(Rect2(spot(box.position), box.size * M * zoom), Color("66614c") if box.position.x < 0 else Color("6d5a42"))
		draw_rect(Rect2(spot(box.position), box.size * M * zoom), Color("2a2b22"), false, 2)
	for f in w.fences:
		draw_dashed_line(spot(f[0]), spot(f[1]), Color("c9ccc0"), 1.5, 5)
	for id in w.who:
		var p: Dictionary = w.who[id]
		var at := spot(p.at)
		if p.side == "hero":
			var cone := PackedVector2Array([at])
			for i in 21:
				cone.append(at + Vector2.from_angle(p.look + deg_to_rad(-50 + i * 5)) * 15 * M * zoom)
			draw_colored_polygon(cone, Color(1, 1, 0.8, 0.07))
		draw_circle(at, 6.5 * zoom, SIDE[p.side] if p.up else SIDE[p.side].darkened(0.5))
		draw_arc(at, 6.5 * zoom, 0, TAU, 20, Color("14181a"), 1.5)
		if p.up:
			draw_line(at, at + Vector2.from_angle(p.look) * 11 * zoom, Color("14181a"), 2)
