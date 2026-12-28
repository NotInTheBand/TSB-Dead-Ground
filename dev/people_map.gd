extends SceneTree
## Draws the square from above at several moments, to look at:
##   xvfb-run -a godot --path . --script dev/people_map.gd -- <folder> [seed] [seconds, seconds, ...]
## Ring around a person: grey calm, yellow uneasy, orange afraid, red panic. Green: infected.

const SCALE := 9.0

class Map:
	extends Node2D
	var town
	var lines: Array = []
	var trails := {}

	func _at(p: Vector2) -> Vector2:
		return (p + Vector2(70, 70)) * SCALE

	func _draw() -> void:
		var s: Dictionary = town.scene
		var ground := {"grass": Color("#5d6349"), "road": Color("#4a4b4d"), "pavement": Color("#8a8780"), "yard": Color("#6d6a64")}
		for g in s.ground:
			draw_rect(Rect2(_at(Vector2(g.rect[0], g.rect[1])), Vector2(g.rect[2], g.rect[3]) * SCALE), ground.get(g.kind, Color.GRAY))
		for p in town.traffic.roads.pieces:
			if not p.turn:
				for i in range(0, p.points.size() - 1, 2):
					draw_line(_at(p.points[i]), _at(p.points[i + 1]), Color(1, 1, 1, 0.12), 1.0)
		for b in s.buildings:
			draw_rect(Rect2(_at(Vector2(b.rect[0], b.rect[1])), Vector2(b.rect[2], b.rect[3]) * SCALE), Color("#a08f7c"))
			_text(Vector2(b.rect[0] + 1, b.rect[1] + b.rect[3] * 0.5), b.name, Color(0, 0, 0, 0.6), 13)
		for h in town.people._homes.values():
			draw_circle(_at(h.at), 5, Color("#d03030") if h.barred else Color("#6b4a2a"))
			if not h.in.is_empty():
				_text(h.at + Vector2(0.7, 0.4), "%d in" % h.in.size(), Color.WHITE, 12)
		for p in s.props:
			draw_set_transform(_at(Vector2(p.at[0], p.at[1])), p.turn, Vector2.ONE)
			var w := Vector2(p.size[0], p.size[1]) * SCALE
			draw_rect(Rect2(-w * 0.5, w), Color("#3f6b3a") if p.kind == "tree" else Color("#57606a"))
			if p.kind == "tree":
				draw_circle(Vector2.ZERO, 16, Color(0.2, 0.36, 0.18, 0.55))
			draw_set_transform(Vector2.ZERO)
		for c in town.traffic.all:
			draw_set_transform(_at(c.at), c.facing, Vector2.ONE)
			var w := Vector2(c.half, c.wide) * SCALE
			var paint := Color(c.look.paint) if c.state != "burnt" else Color("#1c1a19")
			draw_rect(Rect2(-w, w * 2), paint)
			draw_rect(Rect2(Vector2(w.x * 0.15, -w.y * 0.8), Vector2(w.x * 0.35, w.y * 1.6)), Color("#20262c"))
			if c.allowed < c.speed - 0.3 or c.mode == "drive" and c.speed < 0.2:
				draw_rect(Rect2(Vector2(-w.x - 1, -w.y), Vector2(3, w.y * 2)), Color.RED)
			if c.doors:
				draw_line(Vector2(0, -w.y), Vector2(-6, -w.y - 9), paint, 3)
				draw_line(Vector2(0, w.y), Vector2(-6, w.y + 9), paint, 3)
			draw_rect(Rect2(-w, w * 2), Color.BLACK if c.driver != "" else Color(1, 1, 1, 0.7), false, 1.5)
			draw_set_transform(Vector2.ZERO)
			if town.traffic._time < c.alarm_until or town.traffic._time < c.horn:
				draw_arc(_at(c.at), 30, 0, TAU, 24, Color.YELLOW, 2)
		for id in trails:
			var t: PackedVector2Array = trails[id]
			if t.size() > 1:
				draw_polyline(t, Color(1, 1, 1, 0.35) if not town.infected.has(id) else Color(0.4, 1, 0.3, 0.5), 1.5)
		for p in town.people.all:
			if p.state in ["car", "inside"]:
				continue
			var at := _at(p.at)
			if p.state == "down":
				draw_line(at - Vector2(9, 3), at + Vector2(9, 3), Color(p.look.coat), 8)
				draw_circle(at + Vector2(11, 4), 3.5, Color("#caa48a"))
				continue
			draw_circle(at, 7.5, [Color("#c9c9c9"), Color("#e8d44a"), Color("#f08a24"), Color("#e02020")][p.mood])
			draw_circle(at, 5, Color(p.look.coat))
			draw_line(at, at + Vector2.from_angle(town.body.facing(p.id)) * 10, Color.WHITE, 1.5)
			if p.state == "held":
				draw_arc(at, 14, 0, TAU, 20, Color.RED, 3)
		for id in town.infected:
			var i: Dictionary = town.infected[id]
			draw_circle(_at(i.at), 8, Color("#2f8f2a"))
			draw_circle(_at(i.at), 3, Color.BLACK)
		for h in town.heroes:
			draw_circle(_at(h.at), 7, Color("#3a7be0"))
		for l in lines:
			_text(l.at + Vector2(0.8, -1.6), l.text, Color.WHITE, 14, true)
			_text(l.at + Vector2(0.8, -0.2), l.under, Color(1, 1, 1, 0.75), 11, true)
		draw_rect(Rect2(0, 0, 560, 26), Color(0, 0, 0, 0.7))
		var n: Array = town.people._mood_n
		_text(Vector2(-69, -68), "%d s   calm %d  uneasy %d  afraid %d  panic %d   cars %d%s" % [town.time, n[0], n[1], n[2], n[3], town.traffic.moving(),
				"   everybody leaves" if town.traffic.broken else ""], Color.WHITE, 16)

	func _text(p: Vector2, t: String, c: Color, size: int, dark := false) -> void:
		if dark:
			draw_string_outline(ThemeDB.fallback_font, _at(p), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.8))
		draw_string(ThemeDB.fallback_font, _at(p), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0] if args.size() > 0 else "/tmp"
	var seed_ := int(args[1]) if args.size() > 1 else 3
	var when: Array = Array(args.slice(2)).map(func(a): return float(a)) if args.size() > 2 else [28.0, 58.0, 66.0, 72.0, 80.0, 95.0]
	var script = load("res://dev/tests/try_out.gd")
	var town = script.new()
	town.setup(script.read("square_try"), seed_)
	town.heroes = [{"id": "p1", "at": Vector2(12, -20)}, {"id": "p2", "at": Vector2(5, -2)}, {"id": "p3", "at": Vector2(30, -8)}]
	var view := SubViewport.new()
	view.size = Vector2i(1260, 1260)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var map := Map.new()
	map.town = town
	view.add_child(map)
	var n := 0
	while not when.is_empty():
		n += 1
		town.tick()
		if n == 600:
			town.add("first", Vector2(6, -66), Vector2(20, -22))
		for p in town.people.all:
			if p.state == "up":
				_trail(map, p.id, p.at)
			else:
				map.trails.erase(p.id)
		for id in town.infected:
			_trail(map, id, town.infected[id].at)
		for l in town.said:
			l["until"] = town.time + l.seconds
			map.lines.append(l)
		town.said.clear()
		map.lines = map.lines.filter(func(l): return l.until > town.time)
		if town.time >= when[0]:
			when.pop_front()
			map.queue_redraw()
			await process_frame
			await process_frame
			var name := "%s/square_%03d.png" % [folder, int(town.time)]
			view.get_texture().get_image().save_png(name)
			print(name)
	quit()


func _trail(map: Map, id: String, at: Vector2) -> void:
	var t: PackedVector2Array = map.trails.get(id, PackedVector2Array())
	t.append(map._at(at))
	if t.size() > 40:
		t.remove_at(0)
	map.trails[id] = t
