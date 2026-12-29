extends RefCounted
## From one scene into the next: `next` in a scene names the one that follows, and `w.over.next` hands it on.
##   var kept = lib.of("rules/onward").keep(w)          # when a scene is over, before its guests are closed
##   guests.add(w, seed, kept.crew)                     # the next one: purse and hired men (rules/crew.gd)
##   lib.of("rules/onward").bring(w, kept)              # after that: what everybody had on them
## Plain data. Nobody has to have played the scene before: without `kept` a scene gives what it asks for (`kit`).
## Inside of Defilade the next scene is another mission, perhaps tomorrow, so there it lies in a file until another scene is
## over. Files can be old, damaged or somebody else's, so nothing in one is used before it was looked at:
##   write(kept, places, file) -> bool                  `places`: {seat: role in the Box}, so that the medic's bag stays the medic's
##   kept = read(next, file)                            {} if there is none for this scene
##   guests(w, seed, for_seats(kept, places))           for the match that begins, in place of `guests.add` and `bring`

const RESTED := 70.0  ## health of whoever comes out of a scene in a worse state
const FILE := "user://dead_ground/onward.txt"
const VERSION := 1
const LARGEST := 400000  ## bytes of the file
const RICHEST := 100000

static var library  # lib.gd, which puts itself here


static func keep(w) -> Dictionary:
	var out := {"next": str(w.scene.get("next", "")), "heroes": {}, "crew": {}, "boot": w.boots.keep(w), "store": w.boots.keep_store(w)}
	for h in w.s.heroes.values():
		out.heroes[h.id] = {"health": maxf(h.health, RESTED), "weapon": h.weapon.duplicate(true), "other": h.other.duplicate(true),
			"bag": h.bag.duplicate(true), "purse": h.purse.duplicate(true), "torch": h.torch, "overshoes": h.overshoes, "pack": _pack(w, h), "vest": _vest(w, h)}
	for g in w.guests:
		if g.get("KIND") == "crew":
			out.crew = g.keep()
	return out


## The one they wear, or the one they left lying: somebody brings it along. What is in it is never lost.
static func _pack(w, h: Dictionary) -> Dictionary:
	if h.pack.is_empty():
		for t in w.s.things.values():
			if t.get("owner", "") == h.id and t.has("holds") and not t.has("plates"):
				return {"thing": t.thing, "holds": t.holds.duplicate(true)}
	return h.pack.duplicate(true)


static func _vest(w, h: Dictionary) -> Dictionary:
	if h.vest.is_empty():
		for t in w.s.things.values():
			if t.get("owner", "") == h.id and t.has("plates"):
				return {"thing": t.thing, "plates": t.plates.duplicate(), "holds": t.holds.duplicate(true)}
	return h.vest.duplicate(true)


static func bring(w, kept: Dictionary) -> void:
	for h in w.s.heroes.values():
		var had = kept.get("heroes", {}).get(h.id)
		if had == null:
			continue  # somebody who has only come now
		var given: Array = [h.weapon, h.other].filter(func(x): return not x.is_empty()) + h.bag.filter(func(x): return x.get("count", 0) > 0)
		for k in had:
			if k in ["pack", "vest"] and had[k].is_empty():
				continue		# they have the one that everybody begins with
			h[k] = had[k].duplicate(true) if had[k] is Dictionary or had[k] is Array else had[k]
		# what the scene can't do without comes on top, unless they have it
		for x in given:
			var thing: String = x.get("thing", x.get("id", ""))
			var lacks: int = int(x.get("count", 1)) - w.things.has(h, thing)
			if lacks > 0 and not (w.things.is_gun(w, thing) and w.things.has_gun(w, h)):
				var left: int = w.things.give(w, h, thing, lacks, int(x.get("rounds", -1)))
				if left > 0:		# both hands and every pocket are full: it lies before their feet
					w.things.lay(w, thing, left, h.at, {"rounds": int(x.rounds)} if x.has("rounds") else {})
	w.boots.bring(w, kept.get("boot", []))
	w.boots.bring_store(w, kept.get("store", []))
	w.saved = w.s.duplicate(true)


# ---------------------------------------------------------------- from one mission to the next

static func write(kept: Dictionary, places := {}, file := FILE) -> bool:
	return kept.get("next", "") == "" or put(as_text(kept, places), file)


static func as_text(kept: Dictionary, places: Dictionary) -> String:
	return library.of("rules/keep").new().to_text({"version": VERSION, "places": places, "kept": kept})


static func put(text: String, file := FILE) -> bool:
	if text.length() > LARGEST:
		return false
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	# beside it first: when the disk is full, what was kept before stays
	var f := FileAccess.open(file + ".new", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	var fine := f.get_error() == OK
	f.close()
	return fine and DirAccess.rename_absolute(file + ".new", file) == OK


static func read(next: String, file := FILE) -> Dictionary:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null or f.get_length() > LARGEST:
		return {}
	var d = library.of("rules/keep").new().from_text(f.get_as_text())
	if not d is Dictionary or not d.get("version") is int or d.version != VERSION or not d.get("places") is Dictionary or not d.get("kept") is Dictionary:
		return {}
	var kept: Dictionary = d.kept
	if not kept.get("next") is String or kept.next != next or next == "" or not kept.get("heroes") is Dictionary or not kept.get("crew") is Dictionary \
			or not library.of("rules/shape").sane(kept):
		return {}
	kept.places = d.places
	return kept


## Whoever has the same role goes on with their own things. Somebody else in that seat takes over from whoever isn't there any
## more, in the order in which they sat. `places`: {seat: role in the Box} of those who play now.
static func for_seats(kept: Dictionary, places: Dictionary) -> Dictionary:
	if kept.is_empty():
		return {}
	var was: Dictionary = kept.get("places", {})
	var left: Array = kept.heroes.keys()
	var goes := {}  # their seat then -> now
	for seat in places:
		for old in left:
			if was.get(old) is String and was[old] == places[seat]:
				goes[old] = seat
				left.erase(old)
				break
	for seat in places:
		if not seat in goes.values() and not left.is_empty():
			goes[left.pop_front()] = seat
	var out := {"next": kept.next, "heroes": {}, "crew": kept.crew.duplicate(true), "boot": kept.get("boot", []), "store": kept.get("store", [])}
	for old in goes:
		out.heroes[goes[old]] = kept.heroes[old]
	var men = out.crew.get("men")
	for id in men if men is Dictionary else {}:
		if men[id] is Dictionary:
			men[id].player = goes.get(men[id].get("player"), "")  # without one they follow the first player
	return out


static func guests(w, seed_: int, kept := {}) -> Dictionary:
	var brings := whole(w, kept)
	var out: Dictionary = library.of("rules/guests").add(w, seed_, brings.get("crew", {}))
	if not brings.is_empty():
		bring(w, brings)
	library.of("rules/important").begins(w, brings)
	return out


## Only what can be true: people with a bag as the rules make it, rubles, and men whom one can hire.
static func whole(w, kept: Dictionary) -> Dictionary:
	if kept.is_empty():
		return {}
	var out := {"next": kept.next, "heroes": {}, "crew": {"men": {}}, "boot": w.boots.whole(w, kept.get("boot"), library.of("rules/keeping").is_thing),
		"store": w.boots.whole(w, kept.get("store"), library.of("rules/keeping").is_thing)}
	for id in kept.heroes:
		var had = kept.heroes[id]
		if not w.s.heroes.has(id) or not had is Dictionary:
			continue
		var mine := {}
		for n in ["health", "weapon", "other", "bag", "purse", "torch", "overshoes", "pack", "vest"]:
			if had.has(n):
				mine[n] = had[n]
		var h = library.of("rules/keeping").hero(w, w.s.heroes[id].duplicate(true).merged(mine, true))
		if h != null:
			for n in mine:
				mine[n] = h[n]
			mine.health = clampf(float(h.health), RESTED, 100.0)
			out.heroes[id] = mine
	var rubles = kept.crew.get("rubles")
	if rubles is int and rubles > 0 and not out.heroes.is_empty():		# from before everybody had a purse of their own
		var each: Dictionary = w.purse.shares(mini(rubles, RICHEST), out.heroes.keys())
		for id in each:
			if not out.heroes[id].has("purse"):
				out.heroes[id].purse = w.purse.fresh()
			w.purse.change(out.heroes[id].purse, "rub", each[id], "before", "", 0.0)
	var men = kept.crew.get("men")
	var known: Dictionary = w.lib.json("data/hired").men
	for id in men if men is Dictionary else {}:
		var one = men[id]
		if known.has(id) and one is Dictionary and one.get("player") is String:
			var health = one.get("health")
			out.crew.men[id] = {"player": one.player, "health": float(health) if (health is float or health is int) and is_finite(health) else 100.0}
			if one.get("trust") is Dictionary:		# looked through by rules/loyalty.gd
				out.crew.men[id].trust = one.trust
	return out
