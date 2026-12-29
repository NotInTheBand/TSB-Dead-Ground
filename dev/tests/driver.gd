extends "res://dev/tests/bot.gd"
## A test player for the van: fetches the battery out of the cellar, starts the van and drives south. Habits say what happens
## with whoever is tied there: "leaves" him to call, "strikes" him, "torch" leaves him the torch, "before" strikes him before
## the lamp goes out. "friend" goes along with the leader and gets in. It sees what a player sees.

const VAN := "post_van"
const WAY := [Vector2(0, 216), Vector2(-20, 222.5), Vector2(-33, 221.5), Vector2(-34, 214), Vector2(-34, 173), Vector2(-26, 172)]

var back := false
var clicked := -99.0
var ran := -1.0             # when the van began to run
var shut_by := 0.0


func _errands() -> Array:
	if habit == "friend":
		return []
	var out := [_use("mail_sacks", "", Vector2(5.8, 209.8)), _use("yard_gate", "open", Vector2(0, 211.5))]
	for p in WAY:
		out.append({"to": p})
	return out + [_use("cellar_door", "open", Vector2(-25, 172)), {"to": Vector2(-21.5, 173)}, {"to": Vector2(-17.5, 178.5)}, {"to": Vector2(-13.5, 172)}, {"to": Vector2(-12, 160.5)}]


func _errands_from(_at: Vector2) -> Array:
	back = false
	return [] if habit == "friend" else _errands()


func _has_battery(me: Dictionary) -> bool:
	return _in_bag(me, "battery") >= 0 or me.get("pack", {}).get("holds", []).any(func(x): return x is Dictionary and x.get("thing", "") == "battery")


func _defend(w, v: Dictionary, me: Dictionary, at: Vector2, close: Array) -> bool:
	if me.has("car") or close.is_empty():
		return false
	var least: float = close[0][0]
	var target: String = close[0][1]
	var gun := _gun(me)
	var ready: bool = gun != "" and _in_bag(me, "pistol_rounds") >= 0 or me.weapon.id == gun and me.weapon.rounds > 0 or me.other != null and me.other.id == gun and me.other.get("rounds", 0) > 0
	if least < 2.6 and (not ready or least < 1.8):
		_blade(w, me)
		w.wish(id, {"do": "attack", "target": target})
		return true
	if me.doing != null:
		return least > 4.0
	if ready and least < 13.0 and (habit != "friend" or close.size() > 1) and (least < 6.0 or not _has_battery(me) and habit != "friend"):
		if me.weapon.id != gun:
			w.wish(id, {"do": "swap"})
		w.wish(id, {"do": "attack", "target": target})
		return true
	if least < (7.0 if habit == "friend" else 4.0) and not _has_battery(me):
		_blade(w, me)
		w.wish(id, {"do": "look", "at": close[0][2].at})
		w.wish(id, {"do": "hold"})
		return true
	return false


func _errand(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	if me.has("car"):
		_drive(w, v, me, at)
	elif v.goals.any(func(g): return g.id == "out") or habit == "friend" and "p1" in v.seen.get(VAN, {}).get("sits", []):
		_board(w, v, at, "in" if habit == "friend" else "drive")
	elif habit == "friend":
		if v.goals.any(func(g): return g.id == "start" and v.doors.get("yard_gate", {}).get("open", true)) and at.y > 214.0 and v.friends.all(func(f): return f.id != "p1" or not f.seen):
			_to(w, Vector2(3.5, 209), at)
			return
		_beside(w, v, at)
	elif _has_battery(me) or v.goals.any(func(g): return g.id == "start") and at.y > 200.0:
		_home(w, v, me, at)
	elif not todo.is_empty() or not now.is_empty():
		super._errand(w, v, me, at)
	else:
		if habit == "before" and v.seen.has("tied") and v.seen.tied.state != "dead":
			_blade(w, me)
			w.wish(id, {"do": "attack", "target": "tied"})
		elif v.spots.has("battery") and not v.spots.battery.searched:
			w.wish(id, {"do": "use", "target": "battery"})
		else:
			_to(w, Vector2(-12, 160), at)


func _home(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	if not back:
		var him = v.seen.get("tied")
		if habit == "strikes" and (him == null or him.state != "dead") and at.distance_to(Vector2(-13.4, 159.4)) < 8.0:
			if him == null:
				w.wish(id, {"do": "look", "at": [-13.4, 159.4]})
				return
			_blade(w, me)
			w.wish(id, {"do": "attack", "target": "tied"})
			return
		if habit == "torch" and _in_bag(me, "torch") >= 0:
			var hand = v.at_hand
			if hand != null and hand.target == "tied":
				w.wish(id, {"do": "use", "target": "tied", "how": "leave_torch"})
			else:
				_to(w, Vector2(-12.4, 159.2), at)
			return
		back = true
		todo = [{"to": Vector2(-17.5, 178)}, {"to": Vector2(-21.5, 173)}]
		var way := WAY.duplicate()
		way.reverse()
		for p in way:
			todo.append({"to": p})
		now = {}
	if not todo.is_empty() or not now.is_empty():
		super._errand(w, v, me, at)
		shut_by = v.time + 15.0
		return
	var hand = v.at_hand
	if v.doors.get("yard_gate", {}).get("open", false) and not v.doors.yard_gate.broken and v.time < shut_by and v.friends.all(func(f): return f.seen or f.state != "up"):
		if at.distance_to(Vector2(0, 211.8)) > 1.2:
			_to(w, Vector2(0, 211.8), at)
		else:
			w.wish(id, {"do": "use", "target": "yard_gate", "how": "close"})
	elif hand != null and hand.target == VAN and hand.verbs[0].how == "fit" and hand.verbs[0].can:
		w.wish(id, {"do": "use", "target": VAN, "how": "fit"})
	elif at.distance_to(Vector2(1.9, 206.5)) > 1.2:
		_to(w, Vector2(1.9, 206.5), at)
	elif not v.seen.has(VAN):
		w.wish(id, {"do": "look", "at": [0, 206.5]})
	else:
		_board(w, v, at, "drive")


func _board(w, v: Dictionary, at: Vector2, how: String) -> void:
	if v.time < clicked + 1.5:
		return
	clicked = v.time
	if v.seen.has(VAN) and at.distance_to(_v(v.seen[VAN].at)) < 8.0:
		w.wish(id, {"do": "use", "target": VAN, "how": how, "run": true})
	else:
		w.wish(id, {"do": "look", "at": [0, 206.5]})
		_to(w, Vector2(1.9, 206.5), at)


func _drive(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	if not me.car.drives or not me.car.engine or v.time < clicked + 2.0 or absf(me.car.speed) > 1.0:
		return
	if ran < 0.0:
		ran = v.time
	if v.friends.any(func(f): return f.state != "dead" and f.state != "down" and not f.id in me.car.sits) and v.time < ran + 25.0:
		return
	clicked = v.time
	w.wish(id, {"do": "go", "at": [0, 226] if at.y < 212.0 else [0, minf(at.y + 200.0, 590.0)]})


func _beside(w, v: Dictionary, at: Vector2) -> void:
	for f in v.friends:
		if f.id == "p1":
			var where = _v(v.seen.p1.at) if v.seen.has("p1") else (_v(f.heard.at) if f.heard != null else null)
			if where == null:
				_to(w, Vector2(-20, 222) if at.y > 200.0 else at, at)
			elif at.distance_to(where) > 4.0:
				_to(w, where + (at - where).normalized() * 2.0, at)
			else:
				w.wish(id, {"do": "look", "at": _a(at + (at - where).rotated(sin(v.time * 0.6)) * 5.0)})


func _to(w, to: Vector2, at: Vector2) -> void:
	w.wish(id, {"do": "stance", "to": "walk"})
	w.wish(id, {"do": "look", "at": _a(to)})
	w.wish(id, {"do": "go", "at": _a(to), "run": at.distance_to(to) > 6.0})
