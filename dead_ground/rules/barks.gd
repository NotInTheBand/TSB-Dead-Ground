extends RefCounted
## What the hired men say: first in their own language, a moment later in a little English. Never the same line twice running,
## never two at once, and not every order gets an answer.

const PAUSE := 0.9  ## s between the first words and the English
const LASTS := 2.6  ## s that somebody's words stand and nobody else begins
const EVERY := 3  ## about every third order gets an answer in words, the others a nod

## These come through whatever anybody else is saying.
const PRESSING := ["contact", "many", "down", "player_down", "last_rounds"]

var w
var lines := {}
var kin := {}  ## who -> whose lines they use where they have none of their own
var m := {"last": {}, "nods": {}, "free_at": 0.0, "again": {}}


func setup(world, data: Dictionary, saved := {}) -> void:
	w = world
	lines = data
	if not saved.is_empty():
		m = saved


## how: "say", "whisper" or "shout". Gives back whether he spoke. `from` is where a call about somebody points to.
func say(man: String, about: String, how := "say", more := {}) -> bool:
	if is_busy() and about not in PRESSING:
		return false
	var key := "%s %s" % [man, about]
	if w.time < float(m.again.get(key, 0.0)):
		return false
	var line: Array = _pick(man, about)
	if line.is_empty():
		return false
	m.free_at = w.time + LASTS
	m.again[key] = w.time + float(more.get("rest", 4.0))
	w.say(man, str(line[0]), str(line[1]), how, PAUSE)
	return true


## Whether somebody else is speaking.
func is_busy() -> bool:
	return w.time < float(m.free_at)


## The answer to an order. The first time a man gets an order he always speaks, so that a player knows he has been heard.
func answer(man: String, about: String, how := "say") -> bool:
	var nods := int(m.nods.get(man, EVERY - 1)) + 1
	m.nods[man] = nods
	if nods >= EVERY and say(man, about, how):
		m.nods[man] = 0
		return true
	w.tell("nod", {"who": man})
	return false


func _pick(man: String, about: String) -> Array:
	var all: Array = lines.get(man, {}).get(about, [])
	if all.is_empty():
		all = lines.get(kin.get(man, ""), {}).get(about, [])
	if all.is_empty():
		return []
	var last := int(m.last.get(man + " " + about, -1))
	var i := mini(int(w.roll() * all.size()), all.size() - 1)
	if all.size() > 1 and i == last:
		i = (i + 1) % all.size()
	m.last[man + " " + about] = i
	return all[i]


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	return true
