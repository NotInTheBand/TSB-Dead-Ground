extends RefCounted
## A made-up player. It gets nothing but view() and news(), as a screen does, and what anybody can see on a map: streets
## and houses. It decides four times a second, which is about as fast as a person clicks.
## Habits: careful (creeps, looks back, goes round the queue), loud (runs, shoots what it sees), greedy (searches
## everything), skipper (takes nothing and does nothing that isn't on the way south), follower (stays with a friend and watches the other way).

const EVERY := 0.25

var id := ""
var habit := "careful"
var rng := RandomNumberGenerator.new()
var memory
var sees: Callable
var todo: Array = []
var now := {}
var since := 0.0            # when this errand began
var waits := 0.0
var fled := -99.0
var looks_back := 0.0
var next := 0.0
var heard = null            # {"at", "time"}
var leader := ""
var told = null             # where the leader said they are going
var said := -99.0
var ended := false
var home := Vector2(0, 0)
var log := {"lowest": 100, "quiet": 0.0, "pressure": 0.0, "skipped": [], "found": 0}
var _quiet_from := 0.0
var _press_from := -1.0
var _calm_from := 0.0
var _was := {}


func setup(lib, id_: String, habit_: String, seed_: int, sees_: Callable, leader_ := "") -> void:
	id = id_
	habit = habit_
	leader = leader_
	sees = sees_
	rng.seed = seed_
	memory = lib.of("rules/memory").new()
	todo = _errands()


func _use(target: String, how := "", near = null) -> Dictionary:
	return {"use": target, "how": how, "near": near}


func _errands() -> Array:
	var out := [_use("spade_wall"), _use("belts", "", Vector2(3.0, 11.2)), _use("pockets", "", Vector2(9, 7.3))]
	if habit == "follower":
		return out + [{"follow": true}]
	var gate := [{"to": Vector2(0, 12)}, _use("yard_gate", "open"), {"to": Vector2(-4, 22)}]
	var seven := [{"to": Vector2(-15, 70.5)}, {"to": Vector2(-27, 72)}, {"to": Vector2(-26, 78)}, _use("bed_7", "", Vector2(-22, 77)), _use("cupboard_7", "", Vector2(-13, 76)),
		_use("sideboard_7", "", Vector2(-12, 85)), {"to": Vector2(-26, 78)}, {"to": Vector2(-15, 70.5)}, {"to": Vector2(-6, 71)}]
	var key := [_use("no_7_last_door", "open", Vector2(-20, 80)), _use("key_7", "", Vector2(-18.5, 86))]
	var truck := [_use("truck", "", Vector2(1, 97.5)), _use("truck_tools", "", Vector2(6, 98))]
	var shop := [{"to": Vector2(7, 112)}, {"to": Vector2(14, 109)}, _use("stove_1", "rest", Vector2(17, 108)), _use("bench", "gun", Vector2(13, 107)), _use("store_shelf", "", Vector2(21, 109))]
	var chemist := [{"to": Vector2(-6, 117)}, _use("chemist_door", "", Vector2(-7, 117)), _use("medicine", "", Vector2(-19.5, 118)), {"to": Vector2(-6, 117)}]
	var lane := [_use("workshop_back", "open", Vector2(23, 116)), {"to": Vector2(28, 113)}, {"to": Vector2(33, 112)}, {"to": Vector2(34, 122)}, _use("lane_shed", "", Vector2(34, 125)), _use("lane_crates", "", Vector2(33.5, 138)),
		{"to": Vector2(34, 150)}, {"to": Vector2(34, 172)}, {"to": Vector2(28, 179)}, {"to": Vector2(9, 179)}]
	var past := [{"to": Vector2(6.5, 128)}, {"to": Vector2(4, 141)}, {"bottle": Vector2(-7, 139)}, {"to": Vector2(9, 146)}, {"to": Vector2(11, 156)}, {"to": Vector2(5, 162)}, {"to": Vector2(0, 178)}]
	var front := [{"to": Vector2(0, 126)}, {"to": Vector2(0, 139)}, {"shoot_all": Vector2(0, 150)}, _use("kitchen_crates", "", Vector2(8, 148.6)), {"to": Vector2(0, 162)}, {"to": Vector2(0, 178)}]
	var end := _end()
	if habit == "skipper":
		# straight to the south, with empty hands, round the queue by the lane or past the kitchen
		var by := [{"to": Vector2(20, 54.5)}, {"to": Vector2(34, 56)}, {"to": Vector2(34, 150)}, {"to": Vector2(34, 172)}, {"to": Vector2(28, 179)}, {"to": Vector2(9, 179)}] if rng.randf() < 0.5 \
			else [{"to": Vector2(-6, 70)}, {"to": Vector2(-6, 118)}] + past.filter(func(e): return not e.has("bottle"))
		return gate + by + end
	match habit:
		"loud":
			return out + gate + [_use("car_1"), {"to": Vector2(0, 80)}] + truck + shop + front + end
		"greedy":
			return out + gate + [_use("car_1"), _use("car_2")] + seven.slice(0, 6) + key + seven.slice(6) + truck + shop + chemist + [_use("car_3")] + front + end
	var way: Array = lane if rng.randf() < 0.5 else past
	return out + gate + [_use("car_2")] + (seven if rng.randf() < 0.7 else []) + truck + shop + way + end


func _end() -> Array:
	return [{"to": Vector2(0, 182)}, {"to": Vector2(0, 187)}, _use("post_door", "bar", Vector2(0, 186)), _use("stove_2", "rest", Vector2(-6, 197)), {"to": Vector2(0, 197.3)}, {"handset": true}]


func think(w) -> void:
	var news: Array = w.news(id)
	var v: Dictionary = w.view(id)
	memory.keep(v, sees)
	_note(v, news)
	var me: Dictionary = v.me
	var at := _v(me.at)
	for e in news:
		if e.kind == "back":
			memory.forget()
			todo = _errands_from(at)
			now = {}
			waits = 0.0
			fled = -99.0
		if e.kind == "say" and e.how == "typed" and e.who == leader and e.text.begins_with("to "):
			told = {"at": Vector2(float(e.text.get_slice(" ", 1)), float(e.text.get_slice(" ", 2))), "time": v.time}
		if e.kind == "noise" and e.what in ["groan", "break", "beat"]:
			heard = {"at": _v(e.at), "time": v.time}
	if v.time < next or not v.over.is_empty():
		return
	next = v.time + EVERY * rng.randf_range(0.8, 1.2)
	match me.state:
		"grabbed":
			w.wish(id, {"do": "attack"})
			return
		"down":
			var n := _in_bag(me, "stim")
			if n >= 0 and me.doing == null:
				w.wish(id, {"do": "pocket", "n": n})
			elif rng.randf() < 0.1:
				w.wish(id, {"do": "call"})
			return
		"dead":
			return
	if v.choice != null and v.choice.mine:
		w.wish(id, {"do": "choose", "id": v.choice.id, "n": _pick(v.choice)})
		return
	# who is a danger now
	var close := []
	var awake := 0
	for i in v.seen:
		var e: Dictionary = v.seen[i]
		if e.kind != "infected" or not e.state in ["awake", "grab", "rising"]:
			continue
		awake += 1
		close.append([at.distance_to(_v(e.at)), i, e])
	close.sort_custom(func(a, b): return a[0] < b[0])
	if _help_friend(w, v, at, close):
		return
	if _defend(w, v, me, at, close):
		return
	if me.doing != null:
		return
	if v.time > fled + 3.0 and _mend(w, me, close):
		return
	_errand(w, v, me, at)


# ---------------------------------------------------------------- danger

func _defend(w, v: Dictionary, me: Dictionary, at: Vector2, close: Array) -> bool:
	if close.is_empty():
		if v.time < fled + 2.5:
			return true
		# something groans close behind
		if heard != null and v.time - heard.time < 1.0 and at.distance_to(heard.at) < 6.0 and me.doing == null and habit != "loud":
			w.wish(id, {"do": "look", "at": _a(heard.at)})
			looks_back = v.time + 0.8
		return false
	var least: float = close[0][0]
	var near := close.filter(func(c): return c[0] < 9.0).size()
	var gun := _gun(me)
	var ready: bool = gun != "" and (me.weapon.id == gun and (me.weapon.rounds + me.weapon.spare) > 0 or (me.other != null and me.other.id == gun and (me.other.rounds > 0 or _in_bag(me, "pistol_rounds") >= 0)))
	if v.time < fled + 2.0 and least > 2.0:
		return true
	if v.time < fled + 25.0 and least > 6.0 and least < 14.0:
		# still after me, but slower than I walk
		var away := (at - _v(close[0][2].at)).normalized()
		var best_way := away
		var most_way := -INF
		for k in 12:
			var d := away.rotated(TAU * k / 12.0)
			var score := d.dot(away) + (1.0 if sees.call(at, at + d * 9.0) else 0.0) + 0.3 * d.y
			if score > most_way:
				most_way = score
				best_way = d
		w.wish(id, {"do": "go", "at": _a(at + best_way * 9.0)})
		return true
	if close[0][2].state == "rising":
		_blade(w, me)
		w.wish(id, {"do": "attack", "target": close[0][1]})
		return true
	# too many: away from them, a bottle where they are to go
	if near >= (4 if ready else 3) or (me.health < 35 and near >= 2):
		var n := _in_bag(me, "bottle")
		var from := Vector2.ZERO
		for c in close:
			from += (at - _v(c[2].at)).normalized() / maxf(1.0, c[0])
		if n >= 0 and least > 4.0:
			w.wish(id, {"do": "pocket", "n": n, "at": _a(at - from.normalized() * 14.0)})
		if at.y > 118.0 and not now.has("handset") and at.y < 184.0 and at.distance_to(Vector2(0, 180)) < 62.0 and not _between(close, at, Vector2(0, 180)):
			# on to the post office, and the bar on the door
			todo = _end()
			now = {"to": Vector2(0, 187)}
			since = v.time
			w.wish(id, {"do": "stance", "to": "walk"})
			w.wish(id, {"do": "go", "at": [0, 187], "run": true})
			fled = v.time
			return true
		var best := at
		var most := -INF
		for k in 16:
			var to := at + Vector2.from_angle(TAU * k / 16.0) * 13.0
			var score := (to - at).normalized().dot(from.normalized()) + (1.2 if sees.call(at, to) else 0.0) + (0.2 if to.y > at.y else 0.0)
			if _between(close, at, to):
				score -= 2.0
			if score > most:
				most = score
				best = to
		w.wish(id, {"do": "stance", "to": "walk"})
		w.wish(id, {"do": "go", "at": _a(best), "run": true})
		fled = v.time
		return true
	var worry := 24.0 if ready and (habit == "loud" or close.size() >= 2) else 8.0
	if least > worry:
		return false
	var target: String = close[0][1]
	if habit == "loud" or (ready and close.size() >= 2) or (ready and close[0][2].type == "stander_helmet" and least > 3.0):
		if ready and least > 2.2:
			if me.weapon.id != gun:
				w.wish(id, {"do": "swap"})
			w.wish(id, {"do": "attack", "target": target})
			return true
	if close[0][2].type == "stander_helmet" and least < 5.0 and near == 1:
		# steel in front: round behind it, then strike
		_blade(w, me)
		var it := _v(close[0][2].at)
		var there := (at - it).angle()
		var off := angle_difference(close[0][2].facing, there)
		w.wish(id, {"do": "look", "at": close[0][2].at})
		if absf(off) > 1.45:
			w.wish(id, {"do": "attack", "target": target})
		else:
			var side := 1.0 if off >= 0.0 else -1.0
			if not sees.call(at, it + Vector2.from_angle(there + side * 0.9) * 1.6):
				side = -side
			w.wish(id, {"do": "stance", "to": "walk"})
			w.wish(id, {"do": "go", "at": _a(it + Vector2.from_angle(there + side * 0.9) * 1.6)})
		return true
	if least < 5.0:
		_blade(w, me)
		w.wish(id, {"do": "look", "at": close[0][2].at})
		# lets them come, and strikes when they are there
		if least < 2.6:
			w.wish(id, {"do": "attack", "target": target})
		else:
			w.wish(id, {"do": "hold"})
		return true
	return false


func _between(close: Array, at: Vector2, to: Vector2) -> bool:
	return close.any(func(c): return Geometry2D.get_closest_point_to_segment(_v(c[2].at), at, to).distance_to(_v(c[2].at)) < 4.0)


func _blade(w, me: Dictionary) -> void:
	if me.weapon.id.begins_with("pistol") and me.other != null:
		w.wish(id, {"do": "swap"})


func _gun(me: Dictionary) -> String:
	if me.weapon.id.begins_with("pistol"):
		return me.weapon.id
	return me.other.id if me.other != null and me.other.id.begins_with("pistol") else ""


func _help_friend(w, v: Dictionary, at: Vector2, close: Array) -> bool:
	for f in v.friends:
		if f.state != "down":
			continue
		if v.me.doing != null and v.me.doing.what == "help":
			return true
		if not close.is_empty() and close[0][0] < 5.0:
			return false
		if f.seen:
			w.wish(id, {"do": "help", "target": f.id})
			return true
		var where = memory.stale().get(f.id)
		var to = _v(where.at) if where != null else (_v(f.heard.at) if f.heard != null else null)
		if to != null:
			w.wish(id, {"do": "look", "at": _a(to)})
			w.wish(id, {"do": "go", "at": _a(to)})
			return true
	return false


func _mend(w, me: Dictionary, close: Array) -> bool:
	if not close.is_empty() and close[0][0] < 15.0:
		return false
	if me.health <= me.most - (35 if habit != "loud" else 50):
		var n := _in_bag(me, "dressing")
		if n < 0:
			n = _in_bag(me, "tin")
		if n >= 0:
			return w.wish(id, {"do": "pocket", "n": n}) == ""
	return false


# ---------------------------------------------------------------- errands

func _errand(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	if now.is_empty():
		if todo.is_empty():
			return
		now = todo.pop_front()
		since = v.time
	if v.time - since > (60.0 if not now.has("handset") else 400.0) and not now.has("follow"):
		log.skipped.append(str(now))
		now = {}
		return
	if habit != "follower" and v.friends.any(func(f): return f.state == "dead") and at.y > 60.0 and not now.has("handset"):
		var stove := Vector2(16, 108) if at.y < 150.0 else Vector2(-6, 197)
		if at.distance_to(stove) > 2.0 and v.time - since < 50.0:
			_walk(w, v, at, stove)
			return
	# friends talk: where to, now and then, if somebody can't see them
	if habit != "follower" and v.time > said + 8.0 and v.friends.any(func(f): return f.state == "up" and not f.seen):
		var there = now.get("to", now.get("near"))
		if there != null:
			said = v.time
			w.wish(id, {"do": "say", "text": "to %d %d" % [there.x, there.y]})
	# doesn't leave a friend behind, but doesn't wait for ever either
	for f in v.friends:
		if habit != "loud" and f.state == "up" and not f.seen and (f.heard == null or _v(f.heard.at).distance_to(at) > 9.0) and now.has("to"):
			var where = memory.stale().get(f.id)
			if (where == null or where.age > 3.0) and v.time - since < 14.0:
				var last = _v(where.at) if where != null else (_v(f.heard.at) if f.heard != null else at + Vector2.from_angle(v.time * 2.0) * 5.0)
				w.wish(id, {"do": "look", "at": _a(last)})
				if at.distance_to(last) > 9.0:
					w.wish(id, {"do": "go", "at": _a(last)})
				return
	_pace(w, v, me, at)
	if now.has("to"):
		if at.distance_to(now.to) < 1.6:
			now = {}
		else:
			_walk(w, v, at, now.to)
	elif now.has("use"):
		_use_it(w, v, me, at)
	elif now.has("bottle"):
		var n := _in_bag(me, "bottle")
		if n >= 0:
			w.wish(id, {"do": "pocket", "n": n, "at": _a(now.bottle)})
			waits = v.time + 8.0
			now = {"wait": true}
		else:
			now = {}
	elif now.has("wait"):
		if v.time > waits:
			now = {}
	elif now.has("shoot_all"):
		_shoot_all(w, v, me, at)
	elif now.has("handset"):
		if v.spots.has("handset"):
			w.wish(id, {"do": "use", "target": "handset"})
		else:
			# watches the door while the names are read
			w.wish(id, {"do": "look", "at": [0, 186] if rng.randf() < 0.8 else [0, 199]})
	elif now.has("follow"):
		_follow(w, v, me, at)


func _use_it(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	var how: String = now.how
	if how == "gun":
		how = "pistol_long" if habit == "loud" else "pistol_quiet"
	var known: bool = v.spots.has(now.use) or v.doors.has(now.use)
	if v.spots.has(now.use) and v.spots[now.use].searched:
		now = {}
		return
	if v.doors.has(now.use) and v.doors[now.use].open and how != "bar":
		now = {}
		return
	if v.doors.has(now.use) and how == "bar" and v.doors[now.use].barred:
		now = {}
		return
	if known:
		var no: String = w.wish(id, {"do": "use", "target": now.use, "how": how})
		if no != "":
			log.skipped.append("%s: %s" % [now.use, no])
			if now.use == "chemist_door" and not todo.is_empty() and todo[0].get("use", "") == "medicine":
				todo.pop_front()
			now = {}
		elif how in ["rest", "gun"] or how.begins_with("pistol"):
			waits += EVERY
			if waits > 12.0:
				waits = 0.0
				now = {}
		return
	var near = now.near
	if near == null:
		near = {"car_1": Vector2(4, 64), "car_2": Vector2(-3.5, 80), "car_3": Vector2(-4, 141), "spade_wall": Vector2(-12, 2), "yard_gate": Vector2(0, 13)}.get(now.use, at)
	if at.distance_to(near) < 1.5:
		# here, but it isn't in sight yet: a look round
		w.wish(id, {"do": "look", "at": _a(at + Vector2.from_angle(v.time * 2.5) * 5.0)})
	else:
		_walk(w, v, at, near)


## Creeps where somebody stands, and walks where it seems to be free.
func _pace(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	if habit == "loud":
		return
	var near := false
	var all: Dictionary = v.seen.duplicate()
	all.merge(memory.stale())
	for i in all:
		var e: Dictionary = all[i]
		if e.kind == "infected" and e.state == "stand" and at.distance_to(_v(e.at)) < (10.0 if habit == "careful" else 7.0):
			near = true
			# one alone, close, and nobody else in reach: from behind if that is possible
			if v.seen.has(i) and at.distance_to(_v(e.at)) < 7.0 and _alone(all, i) and not now.has("handset"):
				_blade(w, me)
				var behind := _v(e.at) - Vector2.from_angle(e.facing) * 1.5
				if at.distance_to(behind) > 1.2 and at.distance_to(_v(e.at)) > 1.9 and absf(angle_difference(e.facing, (at - _v(e.at)).angle())) < 1.9:
					break
				w.wish(id, {"do": "stance", "to": "creep"})
				w.wish(id, {"do": "attack", "target": i})
				next = v.time + 1.0
				now.busy = v.time + 1.0
				return
	w.wish(id, {"do": "stance", "to": "creep" if near else "walk"})


func _alone(all: Dictionary, i: String) -> bool:
	for o in all:
		if o != i and all[o].kind == "infected" and all[o].state != "dead" and _v(all[o].at).distance_to(_v(all[i].at)) < 6.5:
			return false
	return true


func _walk(w, v: Dictionary, at: Vector2, to: Vector2) -> void:
	if now.get("busy", 0.0) > v.time:
		return
	if v.time > looks_back:
		var back: bool = habit in ["careful", "follower"] and rng.randf() < 0.06
		if back:
			looks_back = v.time + 0.8
			w.wish(id, {"do": "look", "at": _a(at - (to - at).normalized() * 6.0)})
		else:
			w.wish(id, {"do": "look", "at": _a(to + Vector2.from_angle(rng.randf() * TAU) * 1.5)})
	w.wish(id, {"do": "go", "at": _a(to), "run": habit == "loud" and at.distance_to(to) > 6.0})


func _shoot_all(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	var gun := _gun(me)
	var best := ""
	var least := 24.0
	for i in v.seen:
		var e: Dictionary = v.seen[i]
		if e.kind == "infected" and e.state != "dead" and at.distance_to(_v(e.at)) < least:
			least = at.distance_to(_v(e.at))
			best = i
	w.wish(id, {"do": "look", "at": _a(now.shoot_all)})
	if best == "" and v.time - since > 3.0:
		now = {}
	if best == "":
		return
	if gun == "" or (me.weapon.id == gun and me.weapon.rounds + me.weapon.spare == 0):
		now = {}      # no rounds: on as it is
		return
	if me.weapon.id != gun:
		w.wish(id, {"do": "swap"})
	w.wish(id, {"do": "attack", "target": best})
	next = v.time + 0.6


func _follow(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	for f in v.friends:
		if f.id != leader:
			continue
		if f.state == "dead":
			# to a stove, the nearest one: that brings them back
			var stove := Vector2(16, 108) if at.y < 150.0 else Vector2(-6, 197)
			since = v.time
			if at.distance_to(stove) > 2.0:
				_walk(w, v, at, stove)
			return
		var to = null
		var facing := 0.0
		if v.seen.has(leader):
			to = _v(v.seen[leader].at)
			facing = v.seen[leader].facing
		elif memory.stale().has(leader):
			to = _v(memory.stale()[leader].at)
		if f.heard != null and not f.seen:
			to = _v(f.heard.at)
		if not f.seen and told != null and v.time - told.time < 40.0 and (to == null or at.distance_to(to) < 3.5):
			if at.distance_to(told.at) > 2.5:
				w.wish(id, {"do": "look", "at": _a(told.at)})
				w.wish(id, {"do": "go", "at": _a(told.at)})
				return
		if to == null:
			# lost them: calls, looks round, and goes on slowly
			w.wish(id, {"do": "look", "at": _a(at + Vector2.from_angle(v.time * 2.0) * 5.0)})
			if rng.randf() < 0.05:
				w.wish(id, {"do": "call"})
			if v.time - since < 25.0:
				return
			to = Vector2(0, clampf(at.y + 4.0, 12.0, 197.0))
		else:
			since = v.time
		if at.distance_to(to) > 2.8:
			w.wish(id, {"do": "look", "at": _a(to)})
			w.wish(id, {"do": "go", "at": _a(to)})
		elif not f.seen:
			w.wish(id, {"do": "look", "at": _a(at + Vector2.from_angle(v.time * 2.0) * 5.0)})
		else:
			# back to back, with a look at the friend now and then
			var there: float = facing + PI if fmod(v.time, 4.0) > 0.8 else (to - at).angle()
			w.wish(id, {"do": "look", "at": _a(at + Vector2.from_angle(there) * 6.0)})


## After a new beginning: what still lies ahead from here.
func _errands_from(at: Vector2) -> Array:
	var all := _errands()
	if at.y < 16.0:
		return all
	for k in all.size():
		if all[k].get("use", "") == "stove_1":
			return all.slice(k + 1)
	return all


# ---------------------------------------------------------------- notes for the numbers

func _note(v: Dictionary, news: Array) -> void:
	var t: float = v.time
	log.lowest = mini(log.lowest, int(v.me.health))
	var something := false
	var press: bool = v.me.state == "grabbed"
	for e in news:
		if e.kind in ["hit", "found", "say", "goal", "down", "up", "shot", "break"] or (e.kind == "noise" and e.what in ["groan", "beat", "break", "glass", "grabbed", "shuffle", "cart"]):
			something = true
		if e.kind == "found":
			log.found += 1
	for i in v.seen:
		var e: Dictionary = v.seen[i]
		if e.kind == "infected" and e.state != "dead":
			if not _was.has(i) or t - _was[i] > 20.0 or e.state == "awake":
				something = true
			_was[i] = t
			if e.state in ["awake", "grab"] and _v(e.at).distance_to(_v(v.me.at)) < 9.0:
				press = true
	if something:
		_quiet_from = t
	if t - _quiet_from > log.quiet:
		log.quiet = t - _quiet_from
		log.quiet_at = "%s, %.0f s, %s" % [_v(v.me.at).round(), t, str(now).left(60)]
	if press:
		_calm_from = t
		if _press_from < 0.0:
			_press_from = t
		if t - _press_from > log.pressure:
			log.pressure = t - _press_from
			log.pressure_at = "%s, %.0f s" % [_v(v.me.at).round(), t]
	elif t - _calm_from > 4.0:
		_press_from = -1.0


func _pick(c: Dictionary) -> int:
	if c.id == "pockets":
		var want: Array = {"careful": ["Felt overshoes", "Empty bottle", "Dressing"], "loud": ["Dressing", "Tin of peaches"], "greedy": ["Torch", "Dressing"], "follower": ["Dressing", "Empty bottle"], "skipper": []}[habit]
		for x in want:
			if x in c.answers and rng.randf() < 0.8:
				return c.answers.find(x)
	return rng.randi() % c.answers.size()


func _in_bag(me: Dictionary, thing: String) -> int:
	for n in me.bag.size():
		if me.bag[n] != null and me.bag[n].thing == thing:
			return n
	return -1


func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


func _a(v: Vector2) -> Array:
	return [v.x, v.y]
