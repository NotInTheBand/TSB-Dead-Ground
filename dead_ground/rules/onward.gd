extends RefCounted
## From one scene into the next: `next` in a scene names the one that follows, and `w.over.next` hands it on.
##   var kept = lib.of("rules/onward").keep(w)          # when a scene is over, before its guests are closed
##   guests.add(w, seed, kept.crew)                     # the next one: purse and hired men (rules/crew.gd)
##   lib.of("rules/onward").bring(w, kept)              # after that: what everybody had on them
## Plain data. Nobody has to have played the scene before: without `kept` a scene gives what it asks for (`kit`).

const RESTED := 70.0  ## health of whoever comes out of a scene in a worse state


static func keep(w) -> Dictionary:
	var out := {"next": str(w.scene.get("next", "")), "heroes": {}, "crew": {}}
	for h in w.s.heroes.values():
		out.heroes[h.id] = {"health": maxf(h.health, RESTED), "weapon": h.weapon.duplicate(true), "other": h.other.duplicate(true),
			"bag": h.bag.duplicate(true), "torch": h.torch, "overshoes": h.overshoes}
	for g in w.guests:
		if g.get("KIND") == "crew":
			out.crew = g.keep()
	return out


static func bring(w, kept: Dictionary) -> void:
	for h in w.s.heroes.values():
		var had = kept.get("heroes", {}).get(h.id)
		if had == null:
			continue  # somebody who has only come now
		var given: Array = [h.weapon, h.other].filter(func(x): return not x.is_empty()) + h.bag.filter(func(x): return x.get("count", 0) > 0)
		for k in had:
			h[k] = had[k].duplicate(true) if had[k] is Dictionary or had[k] is Array else had[k]
		# what the scene can't do without comes on top, unless they have it
		for x in given:
			var thing: String = x.get("thing", x.get("id", ""))
			var lacks: int = int(x.get("count", 1)) - w.things.has(h, thing)
			if lacks > 0:
				w.things.give(w, h, thing, lacks, int(x.get("rounds", -1)))
	w.saved = w.s.duplicate(true)
