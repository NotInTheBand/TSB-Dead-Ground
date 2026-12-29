extends RefCounted
## The only file that reaches into The Scenario Box. It has the functions that the Box itself may offer one day, so that
## only this file has to change then. Whoever joins has any of these functions:
##   battle_ready(about) -> String     everybody stands, the clock hasn't begun. "" or why it can't run
##   battle_step(time, passed)         while the battle runs
##   battle_ended(message)             it is decided, the closing screen comes
##   battle_left()                     on every way out
## about: {"data": our part of the scenario, "scenario", "seat", "seats": {seat: name}, "alone": bool}

signal problem(text: String)

const BOX := "scenario_box"
const BATTLE_NEEDS := ["told", "ticked", "scenario", "group_of", "man_of", "seat_of", "own_seat", "time", "engine", "hear", "is_", "load_part", "field"]

var _api
var _part := ""
var _who = null
var _battle = null           # the Box's battle, while its mod is there
var _bad = null              # one that lacks something, so that it is said once
var _is_ours := false
var _last := 0.0
var _aside = null            # the Box's own way of making the game step aside


func join(api, part: String, who: Object) -> void:
	_api = api
	_part = part
	_who = who
	look()


## Now and then: the Box can come, go, or be loaded anew while the game runs.
func look() -> void:
	var now = _find()
	if is_same(now, _battle) or is_same(now, _bad) and now != null:
		return
	_unhook()
	_battle = null
	_bad = null
	if now == null:
		return
	var lacks := BATTLE_NEEDS.filter(func(n: String) -> bool: return not (now.has_method(n) or n in now or now.has_signal(n)))
	if not lacks.is_empty():
		_bad = now
		problem.emit("this version of The Scenario Box doesn't fit: " + ", ".join(lacks))
		return
	_battle = now
	_battle.told.connect(_told)
	_battle.ticked.connect(_ticked)


func leave() -> void:
	_unhook()
	_battle = null
	_who = null


## Whether the Box plays or prepares anything.
func is_busy() -> bool:
	return _there() and int(_battle.is_) != 0


func is_open() -> bool:
	return _there()


func _there() -> bool:
	return is_instance_valid(_battle)


func _find():
	var mods = _api.get_se().get("mods")
	if not mods is Dictionary or not mods.has(BOX):
		return null
	var box = mods[BOX].get("instance")
	if not is_instance_valid(box) or not "battle" in box or not is_instance_valid(box.battle):
		return null
	return box.battle


func _unhook() -> void:
	if _there():
		if _battle.told.is_connected(_told):
			_battle.told.disconnect(_told)
		if _battle.ticked.is_connected(_ticked):
			_battle.ticked.disconnect(_ticked)
	_over()


func _over() -> void:
	step_aside(false)
	if _is_ours:
		_is_ours = false
		_call("battle_left")


func _call(what: String, with := []) -> Variant:
	return _who.callv(what, with) if is_instance_valid(_who) and _who.has_method(what) else null


func _told(message: Dictionary) -> void:
	match str(message.get("m", "")):
		"loading", "left", "problem", "released":
			_over()
		"ready", "continued":
			_over()
			var s: Dictionary = _battle.scenario()
			var with = s.get("with")
			var data = with.get(_part) if with is Dictionary else s.get(_part)
			if not data is Dictionary:
				return
			_is_ours = true
			_last = 0.0
			var why := ""
			if message.m == "continued":
				why = "Dead Ground can't go on from a save of the game yet."
			else:
				why = str(_call("battle_ready", [{"data": data.duplicate(true), "scenario": s.get("title", ""), "seat": _battle.own_seat(), "seats": _seats(s), "alone": true}]))
			if why == "":
				set_value(_part + "_runs", true)
			else:
				_is_ours = false
				_battle.told.emit.call_deferred({"m": "card", "text": "Dead Ground can't run", "sub": why, "seconds": 12.0})
		"end":
			if _is_ours:
				_call("battle_ended", [message])


func _ticked(time: float) -> void:
	if _is_ours:
		var passed := maxf(0.0, time - _last)
		_last = time
		_call("battle_step", [time, passed])


func _seats(s: Dictionary) -> Dictionary:
	var out := {}
	for n in s.get("seats", {}):
		out[n] = str(_battle.words(s.seats[n].get("name", n))) if _battle.has_method("words") else str(n)
	return out


# --- Questions ---------------------------------------------------------------------------------

## The men of a group. Some of them may be deleted already.
func men(group: String) -> Array:
	return _battle.group_of(group).get("men", []) if _there() else []


func person(who: String):
	return _battle.man_of(who) if _there() else null


func seat_of(group: String) -> String:
	return _battle.seat_of(group) if _there() else ""


## The middle of a place, or INF.
func place(n: String) -> Vector2:
	var at = _battle.scenario().get("places", {}).get(n, {}).get("at") if _there() else null
	return Vector2(at[0], at[1]) if at is Array and at.size() == 2 else Vector2.INF


func time() -> float:
	return _battle.time() if _there() else 0.0


## The game itself, or null.
func game():
	var g = _battle.field.game() if _there() and _battle.field != null else null
	return g if is_instance_valid(g) else null


# --- To the story ------------------------------------------------------------------------------

## Only values that the scenario has. Its own events then decide what follows.
func set_value(n: String, to: Variant) -> void:
	var engine = _battle.engine() if _there() else null
	if engine != null and engine.has_method("_set_value"):
		engine._set_value(n, to)
	else:
		problem.emit("the story can't be told that " + n)


# --- The screen --------------------------------------------------------------------------------

## The game's own keys and bars rest while our screen is there, and come back exactly as they were.
func step_aside(on: bool) -> void:
	if not on:
		if _aside != null:
			_aside.end()
		_aside = null
	elif _aside == null and _there() and game() != null:
		var script = _battle.load_part.call("game/aside.gd")
		if script == null:
			problem.emit("the game's own bars can't be put away")
			return
		_aside = script.new()
		_aside.begin(_battle.field, false)


## In every frame while it steps aside.
func keep_aside(seconds: float) -> void:
	if _aside != null:
		_aside.keep(seconds)
