extends RefCounted
## What nobody may miss: data/important.json. A scene with `"important": true` sees to it, once for each person in a world:
##   comes(w, h, played)     `played`: they come out of the beginning with their own things. What they lack lies in the store then,
##                           or before their feet where there is none. Everybody else, also a friend who comes hours later, gets the whole list.
## Compared by kind: any gun is a pistol, any backpack a satchel. `h.outfitted` remembers it, so coming back gives nothing twice.
##
## The store is a spot of a scene with `"store": true` and `"boot"` places, opened and used like the boot of a car (rules/boots.gd).


static func all(w) -> Dictionary:
	return w.lib.json("data/important")


## How many of it somebody has, or of what is as good.
static func _has(w, h: Dictionary, thing: String) -> int:
	if w.pack.places_of(w, thing) > 0:
		return 0 if h.pack.is_empty() else 1
	if w.vest.pouches_of(w, thing) > 0:
		return 0 if h.vest.is_empty() else 1
	if w.things.is_gun(w, thing):
		return 1 if w.things.has_gun(w, h) else 0
	return all(w).as.get(thing, [thing]).reduce(func(n, t): return n + w.things.has(h, t), 0)


## [[thing, how many], ...] that they still need. The rounds in a gun are rounds, too.
static func lacks(w, h: Dictionary) -> Array:
	var out := []
	for x in all(w).each:
		var n: int = int(x[1]) - _has(w, h, x[0])
		if w.vest.is_ammo(w, x[0]):
			for gun in [h.weapon, h.other]:
				if not gun.is_empty() and w.things.is_gun(w, gun.id):
					n -= maxi(0, int(gun.rounds))
		if n > 0:
			out.append([x[0], n])
	return out


static func comes(w, h: Dictionary, played := false) -> void:
	if not w.scene.get("important", false) or h.get("outfitted", false):
		return
	h.outfitted = true
	var store := store_of(w)
	if store != "" and not w.s.get("stocked", false):
		w.s.stocked = true
		for x in all(w).store:
			_store(w, store, x[0], int(x[1]), h)
	for x in all(w).store_each:
		_store(w, store, x[0], int(x[1]), h)
	for x in lacks(w, h):
		if played:
			_store(w, store, x[0], x[1], h)
			w.tell(h.id, {"kind": "no", "text": "%s: in the store" % w.things_data.get(x[0], w.weapons.get(x[0], {})).get("name", x[0])})
		else:
			_wear(w, h, x[0], x[1])


## When a scene begins, after `bring`. `kept`: what came along, {} without.
static func begins(w, kept: Dictionary) -> void:
	if not w.scene.get("important", false):
		return
	for h in w.s.heroes.values():
		comes(w, h, kept.get("heroes", {}).has(h.id))
	w.saved = w.s.duplicate(true)


## The store of this scene, "" if it has none.
static func store_of(w) -> String:
	for id in w.s.spots:
		if w.s.spots[id].get("store", false):
			return id
	return ""


static func _wear(w, h: Dictionary, thing: String, count: int) -> void:
	# somebody who only comes now has both hands and pockets free, but a role may begin with things of its own
	var left: int = w.things.give(w, h, thing, count)
	if left > 0:
		_store(w, store_of(w), thing, left, h)


## Into the store, or on the ground where they stand if it is full, there is none, or it is something that one wears.
static func _store(w, store: String, thing: String, count: int, h: Dictionary) -> void:
	var worn: bool = w.pack.places_of(w, thing) > 0 or w.vest.pouches_of(w, thing) > 0
	var left := count
	if store != "" and not worn:
		var one: Dictionary = w.boots.of(w, store)
		one.ours = true
		left = w.things.put(w, one.holds, thing, count)
	if left > 0:
		var at: Vector2 = w.s.spots[store].at if store != "" else h.at
		var beside: Vector2 = at + Vector2.from_angle(w.rng.randf() * TAU) * 0.8
		w.things.lay(w, thing, left, w.body.nearest(h.at, beside) if w.body.has_method("nearest") else beside)
