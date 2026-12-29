extends RefCounted
## A small made-up world for the tests of people, jobs and hired men: boxes that nobody sees or walks through, somebody at each
## place, a grid to find the way on. It is also the list of what those rules ask of the real one.

const CELL := 0.5
var cell := CELL  ## coarser for large scenes

var time := 0.0
var dice := RandomNumberGenerator.new()
var places := {}
var boxes: Array[Rect2] = []
var fences := []  ## lines that stop feet, not eyes
var who := {}  ## id -> {at, look, side: "hero" | "west" | "ru" | "town" | "foe", up, speed, to, way, health, after}
var the_host := ""
var _from := 0
var words := []  ## everything said: {t, who, words, small, how}
var news := []  ## everything told: {t, what, ...}
var noises := []
var trails := {}
var grid := AStarGrid2D.new()
var blocks := []
var _foes := []
var _foes_at := -1.0
var keen := true  ## the infected see all around. Without it only in front of them, and badly whoever walks softly
var men := []  ## the hired ones
var listens := []  ## Callables that want to know of everything told
var hears := []  ## Callables that want to know of every noise


func _init(seed_ := 1) -> void:
	dice.seed = seed_


func build(scene: Dictionary, area := Rect2(-80, -45, 170, 90)) -> void:
	for name in scene.places:
		places[name] = Vector2(scene.places[name][0], scene.places[name][1])
	for b in scene.get("boxes", []):
		boxes.append(Rect2(b[0], b[1], b[2], b[3]))
	for line in scene.get("fence", []):
		for i in line.size() - 1:
			fences.append([Vector2(line[i][0], line[i][1]), Vector2(line[i + 1][0], line[i + 1][1])])
	grid.region = Rect2i(Vector2i(area.position / cell), Vector2i(area.size / cell))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.cell_size = Vector2.ONE * cell
	grid.update()
	for box in boxes:
		grid.fill_solid_region(Rect2i(Vector2i((box.position / cell).floor()), Vector2i((box.size / cell).ceil()) + Vector2i.ONE))
	for f in fences:
		var steps := int(f[0].distance_to(f[1]) / 0.2) + 1
		for i in steps + 1:
			grid.set_point_solid(_cell(f[0].lerp(f[1], float(i) / steps)))
	for id in scene.get("folk", {}):
		put(id, Vector2(scene.folk[id].at[0], scene.folk[id].at[1]), scene.folk[id].side)
		who[id].look = deg_to_rad(scene.folk[id].get("look", 0.0))


func _cell(p: Vector2) -> Vector2i:
	var c := Vector2i((p / cell).round())
	return c.clamp(grid.region.position, grid.region.end - Vector2i.ONE)


func put(id: String, at_: Vector2, side: String) -> void:
	who[id] = {"at": at_, "look": 0.0, "side": side, "up": true, "speed": 0.0, "way": [], "to": at_, "health": 100.0, "after": ""}


## ---- What the rules ask

func lv(what: String):
	return {"posts": 1.0, "mercy": 0.0}.get(what)		# as on hard


func roll() -> float:
	return dice.randf()


var purse = load("res://dead_ground/rules/purse.gd")
var purses := {}
var earned := 0


func purse_of(hero: String) -> Dictionary:
	if not purses.has(hero):
		purses[hero] = purse.fresh()
	return purses[hero]


func money(hero: String, kind: String, more: int, why: String, from := "") -> bool:
	earned += more if why == "job" else 0
	return purse.change(purse_of(hero), kind, more, why, from, time)


func all_rubles() -> int:
	return heroes().reduce(func(n, h): return n + int(purse_of(h).rub), 0)


## A shot to look at, which nobody does here.
func shows(_by: String, _target: String, _to: Vector2, _does: bool, _burst := 1) -> void:
	pass


func has_place(name: String) -> bool:
	return places.has(name)


func place(name: String) -> Vector2:
	return places[name]


func heroes() -> Array:
	return who.keys().filter(func(id): return who[id].side == "hero")


func host() -> String:
	return the_host


func is_there(id: String) -> bool:
	return who.has(id)


func can_speak(id: String) -> bool:
	return is_up(id)


func needs_help(_id: String) -> bool:
	return false


func is_up(id: String) -> bool:
	return who.has(id) and who[id].up


func at(id: String) -> Vector2:
	return who[id].at


func look(id: String) -> float:
	return who[id].look


## To whom somebody is seen to belong: "west", "ru" or "town".
func faction(id: String) -> String:
	return "west" if who[id].side == "hero" else who[id].side


func pose(id: String, how: String) -> void:
	who[id].pose = how


func does(id: String, what: String, _seconds := 0.0) -> void:
	who[id].pose = what


## Where somebody is walking to, or looking if they stand.
func heading(id: String) -> float:
	return who[id].get("heading", who[id].look)


func pace(id: String) -> float:
	return who[id].speed


func turn(id: String, to: float, dt: float) -> void:
	who[id].look = rotate_toward(who[id].look, to, deg_to_rad(240.0) * dt)


func walk(id: String, to: Vector2, speed: float) -> void:
	var p: Dictionary = who[id]
	if p.to.distance_to(to) > 0.7 or p.way.is_empty():
		p.to = to
		p.way = _way(p.at, to)
	p.speed = speed


func stop(id: String) -> void:
	who[id].speed = 0.0
	who[id].way = []


func can_reach(id: String, to: Vector2) -> bool:
	return who[id].at.distance_to(to) < 1.0 or not _way(who[id].at, to).is_empty()


func way_free(from: Vector2, to: Vector2) -> bool:
	var steps := int(from.distance_to(to) / 0.4) + 1
	for i in range(1, steps + 1):
		if grid.is_point_solid(_cell(from.lerp(to, float(i) / steps))):
			return false
	return true


func nearest_free(p: Vector2) -> Vector2:
	for ring in 8:
		for i in 8:
			var q := p + Vector2.from_angle(i * TAU / 8.0) * ring * 0.6
			if not grid.is_point_solid(_cell(q)):
				return q
	return p


## A point where this one walked, so many metres back.
func trail(id: String, back: float) -> Vector2:
	var points: Array = trails.get(id, [])
	var left := back
	var last: Vector2 = who[id].at
	for i in range(points.size() - 1, -1, -1):
		left -= last.distance_to(points[i])
		last = points[i]
		if left <= 0.0:
			break
	return last


func wall_between(a: Vector2, b: Vector2) -> bool:
	for box in boxes:
		var c := [box.position, box.position + Vector2(box.size.x, 0), box.end, box.position + Vector2(0, box.size.y)]
		for i in 4:
			if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null:
				return true
	return false


func sees(id: String, look_: float, other: String, reach: float, wide: float) -> bool:
	if not who.has(other):
		return false
	var d: Vector2 = who[other].at - who[id].at
	if d.length() > reach or (d.length() > 2.0 and absf(angle_difference(look_, d.angle())) > deg_to_rad(wide / 2.0)):
		return false
	return not wall_between(who[id].at, who[other].at)


func is_body(_id: String) -> bool:
	return false


func holder(_id: String, _from: Vector2) -> String:
	return ""


func is_foe(id: String) -> bool:
	return who.has(id) and who[id].side == "foe" and who[id].up


## Whether it is coming for somebody.
func is_after(id: String) -> bool:
	return who[id].after != ""


func foes_near(p: Vector2, reach: float) -> Array:
	if who.size() > 200 and _foes_at != time:  # a large land looks through everybody only once a tick
		_foes_at = time
		_foes = who.keys().filter(is_foe)
	if who.size() > 200:
		return _foes.filter(func(id): return is_foe(id) and who[id].at.distance_to(p) <= reach)
	return who.keys().filter(func(id): return is_foe(id) and who[id].at.distance_to(p) <= reach)


func foes_seen(id: String, look_: float, reach: float, wide: float, ear: float) -> Array:
	return foes_near(at(id), reach).filter(func(foe): return sees(id, look_, foe, reach, wide) or sees(id, look_, foe, ear, 360.0))


func is_one_within(ids: Dictionary, p: Vector2, reach: float) -> bool:
	return ids.keys().any(func(id): return is_foe(id) and at(id).distance_to(p) < reach)


func worst_foe(ids: Array, from: Vector2, leader: String, target: String) -> String:
	var best := ""
	var best_worth := -INF
	for foe in ids:
		if not is_foe(foe):
			continue
		var worth := -from.distance_to(at(foe)) + (15.0 if is_after(foe) else 0.0) + (20.0 if leader != "" and at(foe).distance_to(at(leader)) < 6.0 else 0.0)
		worth += 200.0 if foe == target else 0.0
		if worth > best_worth:
			best = foe
			best_worth = worth
	return best


func friends_near(p: Vector2, reach: float) -> Array:
	return who.keys().filter(func(id): return who[id].side != "foe" and who[id].at.distance_to(p) <= reach)


func danger(p: Vector2, reach: float) -> bool:
	return not foes_near(p, reach).is_empty()


## Everybody who isn't infected and stands on their own feet, alive or not.
func people_near(p: Vector2, reach: float) -> Array:
	return who.keys().filter(func(id): return who[id].side != "foe" and who[id].at.distance_squared_to(p) <= reach * reach)


## Everybody who could be in the way of a car.
func all_near(p: Vector2, reach: float) -> Array:
	return who.keys().filter(func(id): return who[id].up and who[id].at.distance_squared_to(p) <= reach * reach)


## Cars of players, barriers and the like: [{at, r, v}]
func blocks_near(p: Vector2, reach: float) -> Array:
	return blocks.filter(func(b): return b.at.distance_to(p) <= reach + b.r)


func run_over(id: String, speed: float, _car: String) -> void:
	tell("run_over", {"who": id, "speed": speed})
	if is_foe(id):
		hit(id, speed * 12.0, "car")


func gets_in(id: String, _car: String) -> void:
	who.erase(id)


func gets_out(id: String, at_: Vector2) -> void:
	put(id, at_, "town")


## Out of the scene, safe.
func leaves(id: String) -> void:
	who.erase(id)


func fell(id: String) -> void:
	if who.has(id):
		who[id].up = false
		stop(id)


## Stands up again as one of the infected, in the same clothes.
func rises(id: String, limps: bool) -> void:
	if who.has(id):
		put(id, who[id].at, "foe")
		who[id].limps = limps


## Whether there is anything going on that ends small talk.
func alarmed() -> bool:
	return who.values().any(func(p): return p.side == "foe" and p.up and p.after != "")


func noise(p: Vector2, reach: float, kind: String, by: String) -> void:
	noises.append({"t": time, "at": p, "reach": reach, "kind": kind, "by": by})
	for one in hears:
		one.call(p, reach, kind, by)
	for id in who:
		if is_foe(id) and who[id].at.distance_to(p) <= reach and who[id].after == "":
			who[id].goes_to = p


func hit(id: String, damage: float, _by: String) -> void:
	who[id].health -= damage
	if who[id].health <= 0.0:
		who[id].up = false
		stop(id)


## Hurts whoever it is, by the rules for them.
func harm(id: String, damage: float, by: String) -> void:
	tell("harm", {"who": id, "damage": damage, "by": by})
	hit(id, damage, by)


## The name that people see for a player.
func name_of(id: String) -> String:
	return str(who[id].get("name", id))


func carries(id: String, what: String) -> bool:
	return what in who[id].get("bag", [])


## Players and the men they lead.
func party() -> Array:
	return who.keys().filter(func(id): return who[id].side == "hero" or id in men)


## Which army somebody is seen to belong to: "west", "ru" or "" for neither.
func side(id: String) -> String:
	return {"hero": "west", "west": "west", "ru": "ru"}.get(who[id].side, "")


func board(_id: String, _hero: String) -> bool:
	return false


func rides(_id: String) -> bool:
	return false


func say(id: String, text: String, small: String, how: String, pause := 0.9) -> void:
	words.append({"t": time, "who": id, "words": text, "small": small, "how": how, "pause": pause})


func tell(what: String, more: Dictionary) -> void:
	news.append({"t": time, "what": what}.merged(more))
	for one in listens:
		one.call(what, more)


## ---- The world itself

func _way(from: Vector2, to: Vector2) -> Array:
	var way := Array(grid.get_point_path(_cell(from), _cell(to), true))
	if not way.is_empty():
		way.pop_front()
		if way_free(way.back() if not way.is_empty() else from, to):
			way.append(to)
	return way


func tick(dt: float, bites: Callable = Callable()) -> void:
	time += dt
	for id in who:
		var p: Dictionary = who[id]
		if p.side == "foe" and p.up:
			_foe(id, p, dt, bites)
		if p.up and p.speed > 0.0 and not p.way.is_empty():
			var left: float = p.speed * dt
			while left > 0.0 and not p.way.is_empty():
				var d: Vector2 = p.way[0] - p.at
				if d.length() > 0.01:
					p.heading = d.angle()
					if p.side != "hero":
						p.look = rotate_toward(p.look, d.angle(), 5.0 * dt)
				if d.length() <= left:
					p.at = p.way.pop_front()
					left -= d.length()
				else:
					p.at += d.normalized() * left
					left = 0.0
			if p.way.is_empty() and p.side == "hero":
				p.speed = 0.0
		if p.side == "hero":
			var t: Array = trails.get_or_add(id, [p.at])
			if t.back().distance_to(p.at) > 0.5:
				t.append(p.at)
				if t.size() > 60:
					t.pop_front()


func _notices(p: Dictionary, other: Dictionary) -> bool:
	var to: Vector2 = other.at - p.at
	var reach := 18.0 if absf(angle_difference(p.look, to.angle())) < 1.0 else 5.0
	return to.length() < reach * (0.6 if other.speed < 1.2 else 1.0)


## Slow, deaf to nothing: goes to noises, comes for whom it sees, bites when it is there.
func _foe(id: String, p: Dictionary, dt: float, bites: Callable) -> void:
	if p.get("deaf", false):
		return
	var near := ""
	for other in friends_near(p.at, 22.0):
		if not keen and not _notices(p, who[other]):
			continue
		if is_up(other) and not wall_between(p.at, who[other].at) and (near == "" or p.at.distance_to(who[other].at) < p.at.distance_to(who[near].at)):
			near = other
	p.after = near
	if near != "":
		if p.at.distance_to(who[near].at) < 1.1:
			stop(id)
			if bites.is_valid():
				bites.call(near, 12.0 * dt)
		else:
			walk(id, who[near].at, 1.3 if p.get("limps", false) else 2.0)
	elif p.has("goes_to"):
		walk(id, p.goes_to, 1.4)


func save() -> Dictionary:
	return {"time": time, "dice": dice.state, "who": who, "trails": trails, "men": men, "said": words.size() - _from, "last": words.back() if not words.is_empty() else {}, "blocks": blocks}.duplicate(true)


func load(data: Dictionary) -> bool:
	time = data.time
	dice.state = data.dice
	who = data.who
	trails = data.trails
	men = data.men
	blocks = data.blocks
	_foes_at = -1.0
	words = [data.last]
	_from = 1 - int(data.said)
	return true
