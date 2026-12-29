extends RefCounted
## Snow that stays on whoever stands still outside, and the tracks that everybody leaves in it.
## A scene may say {"snow": {"falls": 1.0}}: 0 for a place without any, 2 for twice as much of it. It may also begin with
## tracks: {"tracks": [{"what": "steps" | "limps" | "car" | "drag", "points": [[x, z], ...], "age": seconds}]}.
## A track is a number in every one of the lists in `w.s.tracks`. The oldest ones make room for new ones.

const STEPS := 0
const LIMPS := 1
const CAR := 2
const DRAG := 3
const NAMES := ["steps", "limps", "car", "drag"]
const SLICES := 5           # each look goes through a fifth of them, so each is asked for twice a second


static func setup(w) -> void:
	w.s.snow = {"falls": float(w.scene.get("snow", {}).get("falls", 1.0)), "on": {}, "was": {}}
	w.s.tracks = {"n": 0, "at": PackedVector2Array(), "way": PackedFloat32Array(), "born": PackedFloat32Array(), "lasts": PackedFloat32Array(), "what": PackedInt32Array(), "from": {}}
	for e in w.scene.get("tracks", []):
		var before = null
		for p in e.points:
			var at: Vector2 = w.from_plain(p)
			if before != null:
				_lay(w, at, (at - before).angle(), maxi(0, NAMES.find(e.what)), float(e.get("age", 0.0)))
			before = at


## Whoever has stood there since before the scene began has all of it. `kept`: somebody who had some already keeps that.
static func begin(w, id: String, at: Vector2, much: float) -> void:
	if not w.s.snow.on.has(id):
		w.s.snow.on[id] = much if w.s.snow.falls > 0.0 and w.body.is_inside(at) == "" else 0.0


static func on(w, id: String) -> float:
	return snappedf(w.s.snow.on.get(id, 0.0), 0.05)


static func tick(w, _dt: float) -> void:
	if w.s.snow.falls <= 0.0:
		return
	var from: Dictionary = w.s.tracks.from
	var each: int = 4 * (1 + w.s.infected.size() / 150)      # a crowd treads no better a track than some of it
	var all: Array = w.s.infected.values()
	for k in range(posmod(-1 - w.turn, each), all.size(), each):      # some of them each time, because there can be hundreds
		var i: Dictionary = all[k]
		if not i.state in ["dead", "lying"]:
			_step(w, from, i.id, i.at, DRAG if i.kind == "liar" else LIMPS if i.look.get("limps", false) else STEPS)
	for k in range(posmod(-1 - w.turn, 20), all.size(), 20):
		var i: Dictionary = all[k]
		_settle_on(w, i.id, i.at, i.inside, true)
	if w.turn % 4 == 0:
		_tread(w)
	if w.turn % 20 == 0:
		_settle(w)


# ---------------------------------------------------------------- on head and shoulders

static func _settle(w) -> void:
	for h in w.s.heroes.values():
		_settle_on(w, h.id, h.at, w.body.is_inside(h.at), h.state == "dead")
	for g in w.guests:
		if g.has_method("ids"):
			for id in g.ids():
				var at: Vector2 = w.body.where(id)
				_settle_on(w, id, at, w.body.is_inside(at), false)
	# cars and people come and go all the time
	var ids: Dictionary = w.s.infected.merged(w.s.heroes)
	for g in w.guests:
		if g.has_method("ids"):
			for id in g.ids():
				ids[id] = true
	for all in [w.s.snow.on, w.s.snow.was, w.s.tracks.from]:
		for id in all.keys():
			if not ids.has(id):
				all.erase(id)


## Once a second. The dead keep what they have, whatever they do. The living shake it off and it melts indoors.
static func _settle_on(w, id: String, at: Vector2, inside: String, dead: bool) -> void:
	var n: Dictionary = w.numbers.snow
	var on_: Dictionary = w.s.snow.on
	var moved: bool = at.distance_squared_to(w.s.snow.was.get(id, at)) > 0.09
	w.s.snow.was[id] = at
	var much: float = on_.get(id, 0.0)
	if inside == "" and not moved:
		much += w.s.snow.falls / n.covers
	elif not dead:
		much -= n.shaken if moved else n.melts
	on_[id] = clampf(much, 0.0, 1.0)


# ---------------------------------------------------------------- tracks

static func _tread(w) -> void:
	var from: Dictionary = w.s.tracks.from
	for h in w.s.heroes.values():
		if h.state != "dead" and h.get("car", "") == "":
			_step(w, from, h.id, h.at, DRAG if h.state == "down" else STEPS)
		else:
			from.erase(h.id)
	for g in w.guests:
		if g.has_method("ids"):
			for id in g.ids():
				_step(w, from, id, w.body.where(id), CAR if g.has_method("is_car") and g.is_car(id) else STEPS)


static func _step(w, from: Dictionary, id: String, at: Vector2, what: int) -> void:
	var last = from.get(id)
	if last == null:
		from[id] = at
		return
	var far: float = at.distance_squared_to(last)
	var each: float = w.numbers.snow.each_car if what == CAR else w.numbers.snow.each
	if far < each * each:
		return
	from[id] = at
	# whoever was set down elsewhere didn't walk there
	if far < 36.0 and w.body.is_inside(at) == "":
		_lay(w, at, (at - last).angle(), what)


static func _lay(w, at: Vector2, way: float, what: int, age := 0.0) -> void:
	var t: Dictionary = w.s.tracks
	var n: Dictionary = w.numbers.snow
	# on the road there is only trodden slush, which soon closes again
	var lasts: float = n.fills * (n.on_road if _is_road(w, at) else 1.0) / maxf(w.s.snow.falls, 0.01)
	if age >= lasts or w.s.snow.falls <= 0.0:
		return
	var k: int = t.n % int(n.most)
	if k >= t.at.size():
		t.at.append(at)
		t.way.append(way)
		t.born.append(w.time - age)
		t.lasts.append(lasts)
		t.what.append(what)
	else:
		for h in w.s.heroes.values():
			h.tracks.erase(t.n - int(n.most))
		t.at[k] = at
		t.way[k] = way
		t.born[k] = w.time - age
		t.lasts[k] = lasts
		t.what[k] = what
	t.n += 1


static func _is_road(w, at: Vector2) -> bool:
	var road := false
	for g in w.scene.get("ground", []):
		var r: Array = g.rect
		if at.x >= r[0] and at.y >= r[1] and at.x < r[0] + r[2] and at.y < r[1] + r[3]:
			road = g.kind == "road"
	return road


## What a player makes out, as news. At once: that there is something, which way it goes, and how full it is already.
## After a while near it: whether they limped. After longer still: how long ago.
## `h.tracks` has how often each was looked at.
static func look(w, h: Dictionary, eyes: Array) -> void:
	var t: Dictionary = w.s.tracks
	var n: Dictionary = w.numbers.snow
	var points := []
	var all: bool = w._all_tracks.has(h.id)
	if all:
		w._all_tracks.erase(h.id)
		for serial in h.tracks:
			points.append(_told(w, serial, h.tracks[serial]))
	var size: int = t.at.size()
	var most := int(n.most)
	var older: int = maxi(0, t.n - most)
	var far2: float = n.seen * n.seen
	var from := PackedVector2Array()
	var ahead := PackedVector2Array()
	var edge := PackedFloat64Array()
	var most2 := PackedFloat64Array()
	for e in eyes:
		from.append(e.at)
		ahead.append(Vector2.from_angle(e.look))
		edge.append(cos(minf(e.width / 2.0, PI)))
		most2.append(minf(far2, e.far * e.far))
	var places: PackedVector2Array = t.at
	var each := range(from.size())
	var enough := int(n.age_after)
	var read2: float = n.read * n.read
	for k in range(w.turn / 2 % SLICES, size, SLICES):
		var at := places[k]
		for c: int in each:
			var d := at - from[c]
			var len2 := d.length_squared()
			if len2 > most2[c] or ahead[c].dot(d) < edge[c] * sqrt(len2):
				continue
			var serial: int = older + posmod(k - older, most)
			var times: int = h.tracks.get(serial, 0)
			if times >= enough or times > 0 and len2 > read2 or w.time - t.born[k] >= t.lasts[k]:
				break
			if not w.body.sees(from[c], at):
				continue
			times += 1
			h.tracks[serial] = times
			if times == 1 or times == int(n.gait_after) and t.what[k] < CAR or times == enough:
				points.append(_told(w, serial, times))
			break
	if all:
		w.tell(h.id, {"kind": "tracks", "all": true, "points": points})
	elif not points.is_empty():
		w.tell(h.id, {"kind": "tracks", "points": points})


static func _told(w, serial: int, times: int) -> Array:
	var t: Dictionary = w.s.tracks
	var n: Dictionary = w.numbers.snow
	var k: int = serial % int(n.most)
	var what: int = t.what[k]
	var gait := ""
	if what <= LIMPS and times >= int(n.gait_after):
		gait = "limps" if what == LIMPS else "even"
	var age: float = w.time - t.born[k]
	return [serial, snappedf(t.at[k].x, 0.01), snappedf(t.at[k].y, 0.01), snappedf(t.way[k], 0.01), NAMES[STEPS if what == LIMPS else what],
		snappedf(clampf(1.0 - age / t.lasts[k], 0.0, 1.0), 0.01), snappedf(t.lasts[k], 1.0), gait, int(snappedf(age, 30.0)) if times >= int(n.age_after) else -1]
