extends RefCounted
## Somebody who plays for the first time. They never hold Alt, so their person looks where it walks. They get view() and news() and the outlines on the map, know no place and no thing,
## need 1.5 s to react, forget F for the first 3 s of a grab, click beside the target one time in three, shoot at once with
## a pistol, and only go where one can see to from where they stand, or towards the mark of a goal. A car that is theirs they
## try when the goal is far away or they carry something that has to go into it.

const REACTS := 1.5
const FORGETS := 3.0
const BESIDE := 0.33
const FROM := 14.0          # how far away one clicks to walk

var id := "p1"
var drives := true          # or never sits down in a car
var rng := RandomNumberGenerator.new()
var log := {"grabs": 0, "beside": 0, "no": {}, "armed": -1.0, "out": -1.0, "wears": -1.0, "from_pack": 0, "in_pack": 0}
var _next := 0.0
var _danger := {}           # whom they saw awake -> since when
var _held := -1.0
var _been := {}             # places of 3 m -> how often they went there
var _tried := {}            # thing -> how often they clicked at it
var _to = null              # where they walk
var _to_since := 0.0
var _busy := 0.0
var _flees := 0.0
var _last = null
var _stands := 0
var _stood := Vector2.INF


func setup(seed_: int) -> void:
	rng.seed = seed_


func think(w) -> void:
	for e in w.news(id):
		if e.kind == "no":
			log.no[e.text] = log.no.get(e.text, 0) + 1
			_to = null
		elif e.kind == "back":
			_danger = {}
			_to = null
			_tried = {}		# doors are shut again, so they are worth a click again
			_been = {}
	var v: Dictionary = w.view(id)
	var me: Dictionary = v.me
	var at := Vector2(me.at[0], me.at[1])
	var t: float = v.time
	if log.armed < 0.0 and me.weapon.id != "hands":
		log.armed = t
	if log.out < 0.0 and at.y > 16.0:
		log.out = t
	if me.state == "grabbed":
		if _held < 0.0:
			_held = t
			log.grabs += 1
		if t > _held + FORGETS and t > _next:
			_next = t + 0.35
			w.wish(id, {"do": "attack"})
		return
	_held = -1.0
	_note_danger(v, at, t)
	if t < _next or me.state != "up":
		return
	_next = t + rng.randf_range(0.5, 0.9)
	if v.choice != null and v.choice.mine:
		w.wish(id, {"do": "choose", "id": v.choice.id, "n": rng.randi() % v.choice.answers.size()})
		return
	if t < _flees:
		return
	if _fight(w, v, me, at, t):
		_to = null
		return
	if me.doing != null or t < _busy:
		return
	if me.get("boot") != null:			# a boot stands open before them: they take what is in it and shut it
		_tried[me.boot.id] = 99
		if _tried.get("in " + me.boot.id, 0) == 0 and me.boot.holds.any(func(b): return b != null):
			_tried["in " + me.boot.id] = 1
			w.wish(id, {"do": "boot", "how": "all"})
		else:
			w.wish(id, {"do": "boot", "how": "shut"})
		_busy = t + 0.6
		return
	if me.health < 50:
		for n in me.bag.size():
			if me.bag[n] != null and me.bag[n].thing in ["dressing", "tin"]:
				if w.wish(id, {"do": "pocket", "n": n}) == "":
					_busy = t + 1.0
					return
	if me.pack != null:
		if log.wears < 0.0:
			log.wears = t
		log.in_pack = maxi(log.in_pack, me.pack.holds.filter(func(b): return b != null).size())
		# hurt, and what helps is on the back: the hint shows the key
		if me.health < 50 and _danger.is_empty():
			for n in me.pack.holds.size():
				if me.pack.holds[n] != null and me.pack.holds[n].thing in ["dressing", "tin"] and w.wish(id, {"do": "heal"}) == "":
					log.from_pack += 1
					_busy = t + 2.0
					return
	if not v.offers.is_empty() and t > 12.0:
		w.wish(id, {"do": "choose", "id": v.offers[0].id})
		return
	if me.get("car") != null:
		var to = _mark(v)
		if to != null:
			var no: String = w.wish(id, {"do": "go", "at": _place(to), "run": true})
			_next = t + 2.0
			_stands = _stands + 1 if at.distance_to(_stood) < 1.0 and _last == to else 0
			_last = to
			_stood = at
			if no.contains("finished") or at.distance_to(to) > 4.0 and at.distance_to(to) < 25.0 and (no.begins_with("No way") or _stands > 7):
				w.wish(id, {"do": "use", "target": str(me.car.get("id", "")), "how": "out"})
				_tried["car"] = t + 30.0
		return
	var here = v.get("at_hand")
	if here != null and here.target == "defence" and v.goals.any(func(g): return not g.done and g.id in ["rounds", "box"]):
		w.wish(id, {"do": "use", "target": "defence", "how": here.verbs[0].how})		# the button beside it, where the mark leads
		_busy = t + 1.5
		return
	if drives and _own_car(w, v, me, at, t) or _something(w, v, me, at, t):
		return
	_go_on(w, v, at, t)


func _mark(v: Dictionary):
	var mark = null
	for g in v.goals:
		if not g.done and g.has("at"):
			mark = Vector2(g.at[0], g.at[1])		# the newest one, as in the picture (way.gd)
	return mark


func _own_car(w, v: Dictionary, me: Dictionary, at: Vector2, t: float) -> bool:
	var mark = _mark(v)
	var part: bool = me.bag.any(func(b): return b != null and b.thing == "battery")
	for i in v.seen:
		var e: Dictionary = v.seen[i]
		if e.kind != "car" or not e.get("players", false) or e.state == "wreck" or t < _tried.get("car", 0.0):
			continue
		var on := Vector2(e.at[0], e.at[1])
		if at.distance_to(on) < 16.0 and (part or mark != null and (mark.distance_to(at) > 60.0 or mark.distance_to(on) < 5.0)):
			var no: String = w.wish(id, {"do": "use", "target": i})
			_tried["car"] = t + (12.0 if no != "" else 5.0)
			_busy = t + at.distance_to(on) / 1.8 + (1.5 if no == "" else 0.0)
			return no == ""
	return false


func _note_danger(v: Dictionary, at: Vector2, t: float) -> void:
	for i in _danger.keys():
		if not v.seen.has(i) or v.seen[i].state == "dead":
			_danger.erase(i)
	for i in v.seen:
		var e: Dictionary = v.seen[i]
		if e.kind == "infected" and e.state in ["awake", "grab", "rising", "stand"] and not _danger.has(i):
			_danger[i] = t


func _fight(w, v: Dictionary, me: Dictionary, at: Vector2, t: float) -> bool:
	var gun: bool = me.weapon.id.begins_with("pistol") and me.weapon.rounds + me.weapon.spare > 0
	if not gun and me.other != null and me.other.id.begins_with("pistol") and me.other.rounds > 0 and not _danger.is_empty() and me.doing == null:
		w.wish(id, {"do": "swap"})
		return true
	var best := ""
	var least := INF
	var near := 0
	for i in _danger:
		if t - _danger[i] < REACTS:
			continue
		var e: Dictionary = v.seen[i]
		var far := at.distance_to(Vector2(e.at[0], e.at[1]))
		near += int(far < 7.0 and e.state == "awake")
		# with a pistol at whoever stands there, too, although nobody had to
		if far < (18.0 if gun else (6.0 if e.state != "stand" else 0.0)) and far < least:
			least = far
			best = i
	if best == "":
		return false
	var it := Vector2(v.seen[best].at[0], v.seen[best].at[1])
	if me.health < 35 and near >= 2:
		var off := (at - it).normalized()
		w.wish(id, {"do": "go", "at": _place(w.body.nearest(at, at + off.rotated(rng.randf_range(-0.6, 0.6)) * 12.0)), "run": true})
		_flees = t + 3.0
		return true
	if rng.randf() < BESIDE:
		# the click goes to the ground beside them, so they walk there
		log.beside += 1
		w.wish(id, {"do": "go", "at": _place(it + Vector2.from_angle(rng.randf() * TAU) * 1.3)})
	else:
		w.wish(id, {"do": "attack", "target": best})
	_next = t + rng.randf_range(0.8, 1.4)
	return true


## What stands out: things, spots and doors in sight, each tried a few times.
func _something(w, v: Dictionary, me: Dictionary, at: Vector2, t: float) -> bool:
	var best := ""
	var where := Vector2.ZERO
	var least := 13.0
	for i in v.spots:
		var x: Dictionary = v.spots[i]
		if x.searched or x.kind == "stove" and me.health > 70 or x.kind == "bench" and me.weapon.missing != "" or x.kind == "bench" and me.weapon.ways.is_empty() or _tried.get(i, 0) > (1 if x.kind == "read" else 5):
			continue
		var p := Vector2(x.at[0], x.at[1])
		if at.distance_to(p) < least:
			least = at.distance_to(p)
			best = i
			where = p
	for i in v.things:
		# a bag no larger than their own: whoever changes it each time does nothing else any more
		if me.pack != null and w.pack.places_of(w, v.things[i].thing) in range(1, me.pack.holds.size() + 1):
			continue
		var p := Vector2(v.things[i].at[0], v.things[i].at[1])
		if at.distance_to(p) < least and _tried.get(i, 0) < 3:
			least = at.distance_to(p)
			best = i
			where = p
	for d in w.scene.doors:
		if v.doors.has(d.id) and not v.doors[d.id].open and not v.doors[d.id].broken and _tried.get(d.id, 0) < 4:
			var p: Vector2 = (w.from_plain(d.from) + w.from_plain(d.to)) / 2.0 if d.has("from") else w.from_plain(d.at)
			if at.distance_to(p) + 2.0 < least:
				least = at.distance_to(p) + 2.0
				best = d.id
				where = p
	if best == "":
		return false
	_tried[best] = _tried.get(best, 0) + 1
	if rng.randf() < BESIDE:
		log.beside += 1
		if v.doors.has(best):
			_tried[best] -= 1		# nobody gives a shut door up because they missed it
		w.wish(id, {"do": "go", "at": _place(where + Vector2.from_angle(rng.randf() * TAU) * 1.4)})
	else:
		w.wish(id, {"do": "use", "target": best})
	_busy = t + at.distance_to(where) / 1.8 + 1.5
	_to = null
	return true


func _go_on(w, v: Dictionary, at: Vector2, t: float) -> void:
	if _to != null and at.distance_to(_to) > 1.5 and t < _to_since + 9.0:
		return
	var cell := Vector2i((at / 3.0).round())
	_been[cell] = _been.get(cell, 0) + 1
	var mark = _mark(v)
	if _last != mark:
		_last = mark
		_been = {}		# somewhere else to go: the way back is as good as any
	var crowd := []
	for i in v.seen:
		if v.seen[i].kind == "infected" and v.seen[i].state in ["stand", "awake"]:
			crowd.append(Vector2(v.seen[i].at[0], v.seen[i].at[1]))
	var most := -INF
	var best := at
	for k in 24:
		for far in [FROM, 8.0, 4.0]:
			var to: Vector2 = w.body.nearest(at, at + Vector2.from_angle(TAU * k / 24.0 + rng.randf() * 0.2) * far)
			if to.distance_to(at) < 1.5 or not w.body.sees(at, to):
				continue
			var score: float = far * 0.05 + rng.randf() * 0.6
			if mark != null:
				score += (at.distance_to(mark) - to.distance_to(mark)) / FROM * 2.0
			for step in [0.5, 1.0]:
				score -= 0.8 * _been.get(Vector2i((at.lerp(to, step) / 3.0).round()), 0)
			# whoever sees a crowd walks round it if there is room
			for p in crowd:
				if Geometry2D.get_closest_point_to_segment(p, at, to).distance_to(p) < 4.0:
					score -= 0.5
			if score > most:
				most = score
				best = to
	if mark != null and at.distance_to(mark) < FROM and w.body.sees(at, mark):
		best = mark
	if mark != null and at.distance_to(mark) < 2.5:
		return      # that is the place
	_to = best
	_to_since = t
	var end := Vector2i((best / 3.0).round())
	_been[end] = _been.get(end, 0) + 1
	w.wish(id, {"do": "go", "at": _place(best), "run": rng.randf() < 0.3})


func _place(p: Vector2) -> Array:
	return [p.x, p.y]
