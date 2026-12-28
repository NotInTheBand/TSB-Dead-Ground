extends Node2D
## Draws the small made-up world from above, to look at. Nothing of this is part of the mod.

const M := 18.0  ## px for a metre
const SIDE := {"hero": Color("6fb0ff"), "west": Color("7d8c5c"), "ru": Color("b08a55"), "town": Color("c9b8a0"), "foe": Color("8a3a34")}

var w
var middle := Vector2.ZERO
var zoom := 1.0
var paint := Callable()  ## more to draw below the people
var traffic = null
var ground := Color("4b4d3c")
var eyes := []  ## more pairs of eyes than the players' own
const CARS := {"small_car": Color("c9b68c"), "post_van": Color("d9ab2b"), "bus": Color("e6e4da"), "ambulance": Color("f2f2f0")}


## Every road and car, and what people said just now.
func town(over: CanvasItem) -> void:
	for a in traffic.next:
		for b in traffic.next[a]:
			draw_line(spot(traffic.nodes[a]), spot(traffic.nodes[b]), Color("6f7475"), 7.4 * M * zoom)
			draw_circle(spot(traffic.nodes[b]), 3.7 * M * zoom, Color("6f7475"))
	for id in traffic.m.cars:
		var car: Dictionary = traffic.m.cars[id]
		var long: float = traffic.kind(id).long * M * zoom
		var wide: float = traffic.kind(id).wide * M * zoom
		draw_set_transform(spot(traffic.at(id)), traffic.look(id))
		var tint: Color = CARS[car.kind]
		if car.kind == "small_car":
			tint = Color.from_hsv(float(hash(id) % 100) / 100.0, 0.28, 0.66)
		draw_rect(Rect2(-long / 2, -wide / 2, long, wide), tint.darkened(0.35) if car.is in ["left", "crashed"] else tint)
		draw_rect(Rect2(-long / 2, -wide / 2, long, wide), Color("1b1f20"), false, 1.0)
		draw_rect(Rect2(long * 0.12, -wide * 0.38, long * 0.14, wide * 0.76), Color("2a3336"))
		draw_set_transform(Vector2.ZERO, 0.0)




func spot(p: Vector2) -> Vector2:
	return get_viewport_rect().size / 2 + (p - middle) * M * zoom


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(get_viewport_rect(), ground)
	if traffic != null:
		town(self)
	if paint.is_valid():
		paint.call(self)
	for box in w.boxes:
		draw_rect(Rect2(spot(box.position), box.size * M * zoom), Color("66614c") if box.position.x < 0 else Color("6d5a42"))
		draw_rect(Rect2(spot(box.position), box.size * M * zoom), Color("2a2b22"), false, 2)
	for f in w.fences:
		draw_dashed_line(spot(f[0]), spot(f[1]), Color("c9ccc0"), 1.5, 5)
	for e in eyes:
		var cone := PackedVector2Array([spot(Vector2(e.x, e.z))])
		for i in 21:
			cone.append(spot(Vector2(e.x, e.z) + Vector2.from_angle(e.look + deg_to_rad(e.width * (i / 20.0 - 0.5))) * e.far))
		draw_colored_polygon(cone, Color(1, 0.85, 0.5, 0.12))
	for id in w.who:
		var p: Dictionary = w.who[id]
		var at := spot(p.at)
		if p.side == "hero":
			var cone := PackedVector2Array([at])
			for i in 21:
				cone.append(at + Vector2.from_angle(p.look + deg_to_rad(-50 + i * 5)) * 15 * M * zoom)
			draw_colored_polygon(cone, Color(1, 1, 0.8, 0.07))
		draw_circle(at, maxf(6.5 * zoom, 3.4), SIDE[p.side] if p.up else SIDE[p.side].darkened(0.5))
		draw_arc(at, maxf(6.5 * zoom, 3.4), 0, TAU, 20, Color("14181a"), 1.5)
		if p.up:
			draw_line(at, at + Vector2.from_angle(p.look) * 11 * zoom, Color("14181a"), 2)
