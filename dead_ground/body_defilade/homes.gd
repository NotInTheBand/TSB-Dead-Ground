extends RefCounted
## Our own houses, walls and things on the game's ground. What they look like comes from the Yard (body_yard/town.gd); what
## is in the way goes into the game's own list of solid things, so feet, eyes and shots of everybody ask one place, ours
## and the game's soldiers alike, and ways lead through our doors.
##   solids(scene) -> [{"at", "size", "turn", "feet", "eyes", "door"}]     without the game, for tests
##   setup(lib, names, scene, offset) -> how many couldn't be put there
##   door(id, open), look(view), frame(...), let_go()

const THICK := {"house": 0.28, "yard": 0.26, "inner": 0.16, "fence": 0.1}
const SILL := 0.9
const LINTEL := 2.1
const DOOR_HIGH := 2.1
const BESIDE := 0.32        # so much less wall beside a door for whoever plans ways: the game keeps men 0.45 m from it, and a door of 1.2 m would be shut
const THIN := 0.06
const PIECE := 10.0         # metres of a square in which the game's ways are made anew at once. It takes the longer the larger it is
const WORK := 2000          # microseconds in one step
const SELDOM := 5           # steps between two squares of a city

var lib
var names
var town
var _look_again := 0.0
var _overgrown: Array[Rect2] = []     # where bushes still have to go
var missing := 0              # parts that found no place, and seconds it took, for whoever looks after it
var took := 0.0
var memory := []              # megabytes on the graphics card, before and after
var offset := Vector2.ZERO
var _solid := []            # numbers in the game's list
var looks := Vector2.INF    # the middle of the picture and how far the window shows the ground from there (view.gd)
var reach := 0.0
var _doors := {}            # id -> {"open", "is": what stands there while it's shut, "has": numbers}
var _time := 0.0
var _first := true
var _put_there := {}          # places of a land whose walls are in the game's list
var _awake := {}              # of them those that are awake
var _ways := {}               # block of a city -> squares in which the game's own ways aren't made anew yet
var _areas := {}              # the same blocks -> where they lie
var _turn := 0
var _work := []               # what waits for `work`: [what, of what]
var came := Callable()        # as in body_yard/towns.gd
var went := Callable()
var also := Callable()
var longest := {}             # microseconds of the longest piece of each kind, for tests


# --- What is in the way -------------------------------------------------------------------------

static func solids(scene: Dictionary) -> Array:
	var out := []
	var full := []             # houses that nobody can go into are one block each
	for b in scene.get("buildings", []):
		if not b.get("enter", false):
			var r := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
			full.append(r.grow(0.02))
			out.append(_one(r.get_center(), 0.0, Vector3(r.size.x + THICK.house, b.get("height", 6.0), r.size.y + THICK.house)))
	var ends := []
	for d in scene.get("doors", []):
		ends.append_array([_v(d.from), _v(d.to)])
	for w in scene.get("walls", []):
		var a := _v(w.from)
		var b := _v(w.to)
		if full.any(func(r: Rect2) -> bool: return r.has_point(a) and r.has_point(b)):
			continue
		_wall(out, a, b, 0.0, w.get("height", 2.4), THICK.get(w.get("kind", ""), 0.2), w.get("hides", true), w.get("stops", true), ends)
	for w in scene.get("windows", []):
		if int(w.get("floor", 0)) == 0 and not w.get("shut", false):
			var high := 2.8
			_wall(out, _v(w.from), _v(w.to), 0.0, SILL, THICK.house, false, true, [])
			_wall(out, _v(w.from), _v(w.to), LINTEL, high - LINTEL, THICK.house, true, true, [], false)
	for p in scene.get("props", []):
		if p.get("blocks", "none") != "none":
			var size := _v(p.size)
			var s := _one(_v(p.at), 0.0, Vector3(size.x, p.get("height", 1.0), size.y))
			s.turn = -float(p.get("turn", 0.0))
			s.eyes = p.blocks == "both"
			out.append(s)
	return out


## What stands in a door while it's shut.
static func shut(d: Dictionary) -> Array:
	var out := []
	_wall(out, _v(d.from), _v(d.to), 0.0, DOOR_HIGH if d.get("kind", "door") != "gate" else 2.5, 0.12, d.get("hides", true), true, [])
	return out


static func _wall(out: Array, a: Vector2, b: Vector2, low: float, high: float, thick: float, eyes: bool, shots: bool, doors: Array, feet := true) -> void:
	var along := (b - a).normalized()
	var long := a.distance_to(b)
	var s := _one((a + b) / 2.0, low, Vector3(long, high, thick))
	s.turn = -along.angle()
	s.eyes = eyes
	s.shots = shots
	s.feet = feet
	if feet:
		# who plans ways gets a line of its own, shorter beside doors
		var from := a + along * (BESIDE if doors.any(func(p: Vector2) -> bool: return p.distance_to(a) < 0.1) else 0.0)
		var to := b - along * (BESIDE if doors.any(func(p: Vector2) -> bool: return p.distance_to(b) < 0.1) else 0.0)
		s.plan = [from, to] if (to - from).dot(along) > 0.05 else []
	out.append(s)


static func _one(at: Vector2, low: float, size: Vector3) -> Dictionary:
	return {"at": Vector3(at.x, low, at.y), "size": size, "turn": 0.0, "feet": true, "eyes": true, "shots": true}


# --- In the game --------------------------------------------------------------------------------

func setup(lib_, names_, scene: Dictionary, offset_: Vector2, host: Node) -> int:
	lib = lib_
	names = names_
	offset = offset_
	var began := Time.get_ticks_msec()
	var arena = names.game().arena
	if scene.has("land"):                             # its places come later, one by one: `add`
		if DisplayServer.get_name() != "headless":
			_show(scene, host)
		return 0
	var size: Array = scene.size
	# a scene with `parts` lies on open land: only its places are cleared, or the woods between them would go
	var areas := [Rect2(size[0], size[1], size[2] - size[0], size[3] - size[1])]
	if scene.has("parts"):
		areas = scene.parts.values().map(func(p: Dictionary) -> Rect2: return Rect2(p.rect[0], p.rect[1], p.rect[2], p.rect[3]))
	for n in areas.size():
		areas[n].position += offset
	if not names.can("plants"):
		for b in scene.get("buildings", []):
			arena._recull_planting_within(Rect2(b.rect[0] + offset.x, b.rect[1] + offset.y, b.rect[2], b.rect[3]).grow(0.4))
	var out := 0
	for s in solids(scene):
		out += _put(s, _solid)
	for d in scene.get("doors", []):
		_doors[d.id] = {"open": d.get("open", false), "is": shut(d), "has": []}
		if not _doors[d.id].open:
			for s in _doors[d.id].is:
				out += _put(s, _doors[d.id].has)
	for area in areas:
		names.game().rebuild_terrain_near(area, false)
	for area in areas:                # last, because what the game plants anew it plants everywhere
		_clear_land(arena, area)
	if DisplayServer.get_name() != "headless":        # the battle of a match has a program of its own, without a picture
		var card := _on_card()
		_show(scene, host)
		memory = [card, _on_card()]
	missing = out
	took = (Time.get_ticks_msec() - began) / 1000.0
	return out


# --- Places of a land -------------------------------------------------------------------------------

## What stands in a place goes into the game's list, a little in each step (`work`), and stays there when the place falls asleep:
## the game never forgets an entry of its list, so putting everything there again each time would make it longer and longer.
func add(id: String, scene: Dictionary) -> void:
	var fresh: bool = not _put_there.has(id)
	_put_there[id] = true
	_awake[id] = true
	for d in scene.get("doors", []):
		if not _doors.has(d.id):
			_doors[d.id] = {"open": d.get("open", false), "is": shut(d), "has": [], "waits": true}
	if not fresh:
		return
	var size: Array = scene.size
	var squares := {}                                # where something stands: only there the game's ways have to be made anew
	var area := Rect2(size[0] + offset.x, size[1] + offset.y, size[2] - size[0], size[3] - size[1])
	_work.append(["land", area])
	for b in [] if names.can("plants") else scene.get("buildings", []):
		_work.append(["plants", Rect2(b.rect[0] + offset.x, b.rect[1] + offset.y, b.rect[2], b.rect[3]).grow(0.4)])
	for s in solids(scene):
		_work.append(["solid", s])
		_touch(squares, s)
	for d in scene.get("doors", []):
		_work.append(["door", d.id])
		for s in _doors[d.id].is:
			_touch(squares, s)
	if scene.get("touches", false):                  # a city has some thousand of them, and only the game's own soldiers need them: ours have their ways from the plan
		_ways[id] = squares.keys()
		_areas[id] = area
		return
	for q in squares:
		_work.append(["ways", Rect2(Vector2(q) * PIECE, Vector2(PIECE, PIECE))])
	_work.append(["land", area])                     # once more, because what the game plants anew it plants everywhere


func asleep(id: String) -> void:
	_awake.erase(id)


## One square of a city's block, now and then, when nothing else waits.
func _one_way() -> void:
	_turn += 1
	if _turn % SELDOM != 0:
		return
	for id in _ways:
		if _awake.has(id):
			var began := Time.get_ticks_usec()
			names.game().rebuild_terrain_near(Rect2(Vector2(_ways[id].pop_back()) * PIECE, Vector2(PIECE, PIECE)), false)
			longest["ways"] = maxi(longest.get("ways", 0), Time.get_ticks_usec() - began)
			if _ways[id].is_empty():
				_ways.erase(id)
				_work.append(["land", _areas[id]])
			return


## The squares of the map in which this stands.
func _touch(squares: Dictionary, s: Dictionary) -> void:
	var half := Vector2(s.size.x, s.size.z) / 2.0
	var on := Vector2.from_angle(-s.turn).abs()
	var at := Vector2(s.at.x, s.at.z) + offset
	var r := Rect2(at, Vector2.ZERO).grow_individual(half.x * on.x + half.y * on.y, half.x * on.y + half.y * on.x, half.x * on.x + half.y * on.y, half.x * on.y + half.y * on.x)
	for x in range(floori(r.position.x / PIECE), floori(r.end.x / PIECE) + 1):
		for y in range(floori(r.position.y / PIECE), floori(r.end.y / PIECE) + 1):
			squares[Vector2i(x, y)] = true


## In each step of the battle, until nothing waits. One piece is always done.
func work(most := WORK) -> void:
	var from := Time.get_ticks_usec()
	var arena = names.game().arena
	if _work.is_empty():
		_one_way()
	while not _work.is_empty():
		var one: Array = _work.pop_front()
		var began := Time.get_ticks_usec()
		match one[0]:
			"land":
				_clear_land(arena, one[1])
			"plants":
				arena._recull_planting_within(one[1])
			"solid":
				missing += _put(one[1], _solid)
			"door":
				var d: Dictionary = _doors[one[1]]
				d.erase("waits")
				if not d.open:
					for s in d.is:
						missing += _put(s, d.has)
			"ways":
				names.game().rebuild_terrain_near(one[1], false)
		longest[one[0]] = maxi(longest.get(one[0], 0), Time.get_ticks_usec() - began)
		if Time.get_ticks_usec() - from > most:
			return


## Trees and dry grass of the map would stand in our rooms and in the middle of the street. What grows here is in the scene.
func _clear_land(arena, area: Rect2) -> void:
	if not names.can("plants"):
		return
	if is_instance_valid(arena.growth):
		arena.growth.clear_within(area)
	_clear_bushes(arena, area)


func _clear_bushes(arena, area: Rect2) -> void:
	if not is_instance_valid(arena.skin):
		return
	if not arena.skin.shrubs_culled():
		_overgrown.append(area)
	else:
		arena.skin.cull_shrubs_within(area, func(_at: Vector3) -> bool: return true)
		arena.skin.cull_shrubs_flush()


## Into the game's list. Gives back 1 if it didn't take it, which happens at the edge of the map.
func _put(s: Dictionary, into: Array) -> int:
	var arena = names.game().arena
	var at := Vector3(s.at.x + offset.x, 0.0, s.at.z + offset.y)
	at.y = names.script("world/terraces.gd").y_at(at) + s.at.y
	var turned: float = absf(fposmod(s.turn + PI / 4.0, PI / 2.0) - PI / 4.0)
	var size: Vector3 = s.size
	var b := Basis(Vector3.UP, s.turn)
	if turned < 0.03:
		if absf(sin(s.turn)) > 0.5:
			size = Vector3(size.z, size.y, size.x)
	else:
		size = Vector3(absf(b.x.x) * s.size.x + absf(b.z.x) * s.size.z, s.size.y, absf(b.x.z) * s.size.x + absf(b.z.z) * s.size.z)
	var how := {"dress": false, "slots": false, "fixed": true, "sight": s.eyes, "walk": s.feet and not s.has("plan"), "body": s.shots and turned < 0.03}
	var id: int = arena.add_box(at, size, null, how)
	if id < 0:
		return 1
	into.append(id)
	if s.shots and turned >= 0.03 or s.eyes and not s.shots:
		var body := StaticBody3D.new()
		body.collision_layer = 1 if s.shots else lib.of("body_defilade/body").SCREENS
		body.collision_mask = 0
		body.transform = Transform3D(b, at + Vector3(0, s.size.y / 2.0, 0))
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = s.size
		shape.shape = box
		body.add_child(shape)
		arena.add_child(body)
		arena.boxes[id]["shape"] = body
	if not s.get("plan", []).is_empty():
		var from: Vector2 = s.plan[0]
		var to: Vector2 = s.plan[1]
		var r := Rect2(from, Vector2.ZERO).expand(to).grow(THIN / 2.0)
		var line: int = arena.add_box(Vector3(r.get_center().x + offset.x, at.y, r.get_center().y + offset.y), Vector3(r.size.x, s.size.y, r.size.y), null, {"phantom": true, "dress": false, "slots": false})
		if line >= 0:
			into.append(line)
	return 0


## For feet, eyes and shots. The picture shows what a player knows: `look`.
func door(id: String, open: bool) -> void:
	var d = _doors.get(id)
	if d == null or d.open == open:
		return
	d.open = open
	if d.has("waits"):
		return                       # it isn't there yet, see `work`
	var arena = names.game().arena
	var where := Rect2()
	for s in d.is:
		var half: float = maxf(s.size.x, s.size.z) / 2.0
		where = Rect2(s.at.x + offset.x, s.at.z + offset.y, 0, 0).grow(half + 0.5)
	if open:
		for n in d.has:
			arena.remove_box(n)
		d.has = []
	else:
		for s in d.is:
			_put(s, d.has)
	names.game().rebuild_terrain_near(where, false)


static func _on_card() -> float:
	return snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 1.0)


func _show(scene: Dictionary, host: Node) -> void:
	lib.of("body_yard/shaders").in_game = true
	if scene.has("land"):
		town = lib.of("body_yard/towns").new()
		town.name = "Homes"
		town.position = Vector3(offset.x, 0.0, offset.y)
		town.in_game = true
		town.shift = offset
		town.high = func(at: Vector2) -> float: return names.script("world/terraces.gd").y_at(Vector3(at.x + offset.x, 0, at.y + offset.y))
		host.add_child(town)
		town.came = came
		town.went = went
		town.also = also
		town.setup(lib, scene, true)
		if scene.has("start"):
			town.all_at_once(_v(scene.start[0]))
		return
	town = lib.of("body_yard/town").new()
	town.name = "Homes"
	town.position = Vector3(offset.x, names.script("world/terraces.gd").y_at(Vector3(offset.x, 0, offset.y)), offset.y)
	host.add_child(town)
	town.in_game = true
	town.shift = offset
	town.setup(lib, scene, true)


## What this player knows of doors, things that were taken, and lamps.
func look(view: Dictionary) -> void:
	if town == null:
		return
	for id in view.get("doors", {}):
		town.door(id, view.doors[id].get("open", false) or view.doors[id].get("broken", false), _first)
	_first = false
	if view.me.has("post"):
		town.post(view.me.post)
	var open: Dictionary = view.get("spots", {}).get(view.me.boot.id, {}) if view.me.get("boot") != null else {}
	town.boot(Vector2(open.at[0], open.at[1]) if not open.is_empty() else Vector2.INF)
	for id in view.get("spots", {}):
		if town.goes.has(id):
			town.goes[id].visible = not view.spots[id].get("searched", false)
	town.put_out(view.me.get("lamps_out", []))


## In every picture. `people`: whom this player follows, in the scene's own places, the first one is their own.
func frame(dt: float, people: Array, slope: float, to_camera: Vector2, ahead := []) -> void:
	if town == null:
		return
	_time += dt
	if "focus" in town:
		town.focus = people[0]
		town.looks = looks
		town.reach = maxf(town.reach, reach)
	if not _overgrown.is_empty() and _time > _look_again:         # the game was still planting: once more, until it's done
		_look_again = _time + 0.5
		var still := _overgrown
		_overgrown = []
		for area in still:
			_clear_bushes(names.game().arena, area)
	town.open_for(people, slope, to_camera, ahead)
	town.frame(dt, _time, null)


func let_go() -> void:
	var game = names.game()
	if is_instance_valid(game) and is_instance_valid(game.arena):
		var where := Rect2()
		for list in [_solid] + _doors.values().map(func(d): return d.has):
			for n in list:
				var r: Rect2 = game.arena.remove_box(n)
				where = r if where.size == Vector2.ZERO else where.merge(r)
		if where.size != Vector2.ZERO:
			game.rebuild_terrain_near(where, false)
	_solid = []
	_doors = {}
	_work = []
	_ways = {}
	_awake = {}
	if is_instance_valid(town):
		town.queue_free()
	town = null


static func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])
