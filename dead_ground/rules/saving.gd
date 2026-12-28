extends RefCounted
## A match in the middle, as plain data, and back (docs/BODY.md, "Saving in the middle").
##   var saving = lib.of("rules/saving").new()
##   var text := saving.take(w)          # everything that is true now, as one line of text
##   var no := saving.put(w, text)       # into the same scene, set up anew with the same players. "" or why not
## The world's state is plain data by itself. Whoever keeps something beside it (a guest, a body) has two functions:
## `save() -> Dictionary` and `load(data) -> bool`, and names its kind in `KIND` if it is a guest.
## A save is a stranger's file: every part looks through its own before anything is changed, and what is wrong is refused whole.
## Names of players are never in it: they come from whoever plays.

const VERSION := 1
const OF_WORLD := ["time", "turn", "count", "over"]

var _shape = load("res://dead_ground/rules/shape.gd")


func take(w) -> String:
	return w.lib.of("rules/keep").new().to_text(data(w))


func data(w) -> Dictionary:
	var out := {"version": VERSION, "scene": w.scene.id, "players": w.players.map(func(p): return {"id": p.id, "role": p.role}), "s": _nameless(w.s), "saved": _nameless(w.saved),
		"rng": w.rng.state, "acts": w._acts.duplicate(), "guests": {}}
	for k in OF_WORLD:
		out[k] = w.get(k).duplicate(true) if w.get(k) is Dictionary else w.get(k)
	for g in w.guests:
		if g.has_method("save"):
			out.guests[g.KIND] = g.save()
	if w.body.has_method("save"):
		out.body = w.body.save()
	return out


func put(w, text: String) -> String:
	var from = w.lib.of("rules/keep").new().from_text(text)
	if from == null:
		return "This is no save"
	var no := _wrong(w, from)
	if no != "":
		return no
	w.s = _named(w, from.s)
	w.saved = _named(w, from.saved)
	w.rng.state = from.rng
	w._acts = from.acts
	for k in OF_WORLD:
		w.set(k, from[k])
	# With a body that remembers, the others needn't put anybody anywhere
	var whole: bool = w.body.has_method("load")
	if whole:
		w.body.load(from.body)
	else:
		_stand(w)
	for g in w.guests:
		if g.has_method("load"):
			g.load(from.guests[g.KIND], whole)
	return ""


## Why this can't be taken, "" if it can. Changes nothing.
func _wrong(w, from: Dictionary) -> String:
	if not from.get("version") is int or from.version != VERSION:
		return "It was made with another version"
	if not from.get("scene") is String or from.scene != w.scene.id:
		return "It belongs to another scene"
	var now := data(w)
	var no: String = _shape.wrong(from, now, ["s", "saved", "acts", "guests", "body", "players", "over"])
	if no != "":
		return no
	if from.acts.size() > 5000 or not from.acts.values().all(func(x): return x is String):
		return "movements that aren't any"
	if hash(from.players) != hash(now.players):
		return "It was played by others"
	var models := _models(w)
	for state in [from.s, from.saved]:
		no = _shape.wrong(state, now.s, ["heroes", "infected", "crew"] + _shape.lists(now.s))
		if no == "":
			no = _shape.each(state.heroes, models[0], now.s.heroes.keys())
		if no == "" and state.infected.size() > 2000:
			no = "too many infected"
		if no == "":
			no = _shape.each(state.infected, models[1])
		if no != "":
			return no
	for g in w.guests:
		if g.has_method("load"):
			if not from.guests.get(g.KIND) is Dictionary:
				return "%s is missing" % g.KIND
			no = g.unfit(from.guests[g.KIND], from.s)
			if no != "":
				return "%s: %s" % [g.KIND, no]
	return w.body.unfit(from.body) if w.body.has_method("load") else ""


## What a hero and an infected look like as data when they are new: made for a moment, so that fields which only turn up later
## (somebody lies dead, sits in a car) aren't asked for.
func _models(w) -> Array:
	var kept := [w.s.next, w.rng.state]
	w.hero.add(w, {"id": "model", "role": w.players[0].role}, [0, 0, 0])
	w.infected.add(w, {"id": "model_2", "kind": "stander", "at": Vector2.ZERO, "facing": 0.0})
	var out := [w.s.heroes.model, w.s.infected.model_2]
	w.s.heroes.erase("model")
	w.s.infected.erase("model_2")
	for id in ["model", "model_2"]:
		w.body.take(id)
		w._acts.erase(id)
	w.s.next = kept[0]
	w.rng.state = kept[1]
	return out


func _nameless(s: Dictionary) -> Dictionary:
	var out := s.duplicate(true)
	for h in out.get("heroes", {}).values():
		h.name = ""
	return out


func _named(w, s: Dictionary) -> Dictionary:
	for p in w.players:
		if s.heroes.has(p.id):
			s.heroes[p.id].name = p.name
	return s


## For a body that remembers nothing: everybody of the world stands where they were.
func _stand(w) -> void:
	for id in w.body.bodies if "bodies" in w.body else []:
		w.body.take(id)
	for id in w.s.doors:
		w.body.door(id, w.s.doors[id].open)
	for h in w.s.heroes.values():
		w.body.put(h.id, "hero", h.at, h.facing, {"role": h.role})
	for i in w.s.infected.values():
		w.body.put(i.id, "infected", i.at, i.facing, i.look)
	for id in w._acts:
		w.body.act(id, w._acts[id], 0.0)
