extends RefCounted
## What people of two sides say when they have to share a yard, overheard by whoever walks past. Each piece once, a stiff one
## while nobody has helped anybody yet and another kind after that.

const REACH := 14.0  ## how close a player has to be to hear it
const REST := [9.0, 20.0]  ## s of silence between two pieces

var w
var pieces := []  ## [{who: [roles], when: "always" | "stiff" | "eased", lines: [[role, words, small]]}]
var folk := {}  ## role ("west", "ru") -> ids of those who stand around
var m := {"said": [], "next": 6.0, "now": -1, "line": 0, "cast": {}, "eased": false}


func setup(world, data: Array, people: Dictionary, saved := {}) -> void:
	w = world
	pieces = data
	folk = people
	if not saved.is_empty():
		m = saved


func tick(dt: float) -> void:
	m.next -= dt
	if m.next > 0.0:
		return
	if m.now >= 0:
		_go_on()
		return
	m.next = 1.0
	if w.alarmed():
		return
	for i in pieces.size():
		var piece: Dictionary = pieces[i]
		if i in m.said or (piece.get("when", "always") == "stiff" and m.eased) or (piece.get("when") == "eased" and not m.eased):
			continue
		var cast := _cast(piece)
		if not cast.is_empty():
			m.said.append(i)
			m.now = i
			m.line = 0
			m.cast = cast
			_go_on()
			return


func _go_on() -> void:
	var lines: Array = pieces[m.now].lines
	if m.line >= lines.size() or w.alarmed():
		m.now = -1
		m.next = lerpf(REST[0], REST[1], w.roll())
		return
	var line: Array = lines[m.line]
	w.say(m.cast[line[0]], str(line[1]), str(line[2]), "say", 0.0)
	m.line += 1
	m.next = 2.0 + str(line[1]).length() * 0.05


## Those who play a piece stand near a player, and near each other.
func _cast(piece: Dictionary) -> Dictionary:
	var cast := {}
	var first := Vector2.INF
	for line in piece.lines:
		var role: String = line[0]
		if cast.has(role):
			continue
		var best := ""
		for id in folk.get(role.get_slice("_", 0), []):
			if id in cast.values() or not w.is_there(id):
				continue
			var at: Vector2 = w.at(id)
			var near := false
			for hero in w.heroes():
				near = near or w.at(hero).distance_to(at) <= REACH
			if not near or (first != Vector2.INF and at.distance_to(first) > 16.0):
				continue
			if best == "" or w.roll() < 0.4:
				best = id
		if best == "":
			return {}
		cast[role] = best
		if first == Vector2.INF:
			first = w.at(best)
	return cast


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	return true
