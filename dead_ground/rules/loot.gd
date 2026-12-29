extends RefCounted
## What the dead have on them (data/loot.json). One body gives the same to whoever looks first, and nothing a second time.
## It opens like the boot of a car (rules/boots.gd), so what somebody took or left lies in `w.s.boots`. What is inside is
## worked out from the match and the body's own id, not thrown when somebody looks: nobody gets another answer by loading.


static func _data(w) -> Dictionary:
	return w.lib.json("data/loot")


## Whose body it is: "town", "ru", "west" or "trader". "": there is none, or nobody can tell yet that they are dead.
static func whose(w, id: String) -> String:
	var look: Dictionary = {}
	if w.s.infected.has(id):
		if w.infected.shown(w.s.infected[id]) != "dead":
			return ""
		look = w.s.infected[id].look
		match str(look.get("clothes", "" if look.has("coat") else "soldier")):
			"soldier":
				return "west"
			"soldier_east":
				return "ru"
		return "town"
	if w.s.heroes.has(id):
		return ""
	for g in w.guests:
		if g.has_method("shown"):
			var e: Dictionary = g.shown(w, id)
			if not e.is_empty():
				if e.get("state", "") != "dead" or e.get("kind", "") != "person":
					return ""
				return e.side if e.get("side", "") in ["ru", "west", "trader"] else "town"
	return ""


static func is_body(w, id: String) -> bool:
	return id != "" and not w.s.spots.has(id) and not w.s.things.has(id) and whose(w, id) != ""


static func at(w, id: String) -> Vector2:
	return w.s.infected[id].at if w.s.infected.has(id) else w.body.where(id)


static func places(w) -> int:
	return int(_data(w).places)


static func name_of(w, id: String) -> String:
	if w.boots._gear(w, id) != null:		# one of the players' own
		return w.boots._gear(w, id).w.name_of(id)
	return {"town": "Somebody from the town", "ru": "A Russian soldier", "west": "A Western soldier", "trader": "A trader"}[whose(w, id)]


static func verb(w) -> Dictionary:
	return w.things._verb("boot", "Search the body", _data(w).seconds, 0.0 if w.level == "easy" else float(_data(w).loud))


## [{thing, count}] for one of these who lies there.
static func inside(w, id: String, of := "") -> Array:
	var data := _data(w)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([int(w.s.get("salt", 0)), str(w.scene.get("id", "")), id])
	var out := []
	var led: bool = w.guests.any(func(g): return g.has_method("led_by") and not g.hiring.living().is_empty())
	for x in data[of if of != "" else whose(w, id)]:
		# always as many throws, so that a changed chance doesn't change all the rest
		var luck := dice.randf() * 100.0
		var many := dice.randf()
		if x.get("people", false) and not led:
			continue
		if luck < float(x.chance) + float(x.get("lost", 0.0)) * float(w.scene.get("lost", 0.0)):
			var from_to: Array = x.get("count", [1, 1])
			out.append({"thing": x.thing, "count": mini(int(from_to[1]), int(from_to[0]) + floori(many * (int(from_to[1]) - int(from_to[0]) + 1)))})
	return out


## What those would feel who see it.
static func feeling(w, id: String, thing: String) -> String:
	var of := whose(w, id)
	if of in ["town", "trader"]:
		return "looted_infected" if w.s.infected.has(id) else "looted_town"
	return "looted_soldier" if w.purse.is_money(thing) else ""


## Who watches and minds, by name.
static func watched(w, h: Dictionary, id: String) -> Array:
	var out := []
	for g in w.guests:
		if g.has_method("who_minds"):
			out.append_array(g.who_minds(h, feeling(w, id, "rub"), at(w, id)))
	return out


static func took(w, h: Dictionary, id: String, thing: String) -> void:
	var what := feeling(w, id, thing)
	for g in w.guests:
		if what != "" and g.has_method("saw"):
			g.saw(h, what, at(w, id))
