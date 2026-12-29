extends RefCounted
## What each of the people one leads carries: a gun, a plate carrier with two plates and pouches, a backpack, four pockets.
## Each is a dictionary with the same parts as a player's person (`bag`, `pack`, `vest`, `weapon`, `other`), so what holds for a
## player's things (rules/things.gd, vest.gd, pack.gd) holds for theirs. They look after it by themselves: they load, put in a
## new plate and a dressing. `m`: man -> such a one, also of the dead, on whom it lies until somebody takes it.
##
## Their things open in the same window as the boot of a car (rules/boots.gd asks here), as one row of places:
##   0 gun, 1 plate carrier, 2 front plate, 3 back plate, 4 backpack, then pockets, places of the backpack, pouches
## Wishes, besides those for a boot: {"do": "boot", "how": "open", "target": man}   he comes over and opens it
##   {"do": "boot", "how": "mine", "n": FROM + 0, 1 or 4}                            one's own gun, carrier or backpack against his
##   {"do": "squad", "how": "share"}                                                  ammunition, plates and dressings evenly

const POCKETS := 4
const FIRST := 5  ## the first pocket among the places
const NEAR := 2.4  ## m from which things go from hand to hand
const COMES := 45.0  ## m from which somebody comes over when asked
const SHARES := 30.0  ## m around a player in which all take part when it is shared out
const OF_A_GUN := ["reach", "rounds", "burst", "every", "damage", "loud", "settles"]
const BUSY := ["load", "fit", "bandage"]
const DRESSING := "dressing"
const PLATE := "plate"

var w  ## crew_world.gd
var crew
var hired
var m := {}
var _by_gun := {}  ## gun -> the kind of people who bring it along
var _kinds := {}


func setup(world, crew_, hired_) -> void:
	w = world
	crew = crew_
	hired = hired_
	for k in hired.kinds:
		_by_gun[hired.kinds[k].gear.gun] = k


## ---- What they begin with

func fresh(man: String) -> Dictionary:
	var own: Dictionary = hired.kinds[hired.men[man].kind].gear.merged(hired.men[man].get("gear", {}), true)
	var k := {"id": man, "bag": range(POCKETS).map(func(_n): return {}), "pack": {}, "vest": {}, "weapon": {}, "other": {}, "busy": {}, "mourned": false, "calls": "", "fetch": ""}
	if own.gun != "":
		k.weapon = {"id": own.gun, "rounds": int(w.w.weapons[own.gun].clip)}
	if own.get("pack", "") != "":
		w.w.pack.put_on(w.w, k, own.pack, [])
	if own.get("vest", "") != "" or hired.men[man].faction in own.get("vest_of", []):
		w.w.vest.put_on(w.w, k, own.get("vest", "carrier"))
	for t in own.get("holds", []):
		take_in(k, t[0], int(t[1]))
	return k


func begin(man: String) -> void:
	if not m.has(man):
		m[man] = fresh(man)
	_changed(man)


## From before they had things of their own: so many rounds, and plates in some state.
func from_rounds(man: String, rounds: int, plates) -> Dictionary:
	var k := fresh(man)
	var gun: Dictionary = w.w.weapons.get(k.weapon.get("id", ""), {})
	if gun.has("clip"):
		var ammo := ammo_of(k.weapon.id)
		w.w.things.spend(k, ammo, w.w.things.has(k, ammo))
		k.weapon.rounds = mini(maxi(rounds, 0), int(gun.clip))
		take_in(k, ammo, maxi(rounds, 0) - int(k.weapon.rounds))
	if not k.vest.is_empty() and w.w.vest.is_plates(plates):
		k.vest.plates = plates.duplicate()
	return k


## ---- What they can do with it

func ammo_of(gun: String) -> String:
	return w.w.fight.ammo_of(w.w, gun)


func is_gun(thing: String) -> bool:
	return w.w.things.is_gun(w.w, thing)


## What he is good for with the gun he has now. With his own it is what his kind says.
func kind(man: String) -> Dictionary:
	var name_: String = hired.men[man].kind
	var base: Dictionary = hired.kinds[name_]
	var gun: String = m[man].weapon.get("id", "")
	if gun == base.gear.gun:
		return base
	var key := name_ + " " + gun
	if not _kinds.has(key):
		var now: Dictionary = base.duplicate(true)
		if not is_gun(gun):
			now.merge({"reach": 1.5, "rounds": 0}, true)
		elif _by_gun.has(gun):
			var of: Dictionary = hired.kinds[_by_gun[gun]]
			for x in OF_A_GUN:
				now[x] = of[x]
			now.aim = float(of.aim) * minf(1.0, float(base.steady))
		else:		# a pistol
			var d: Dictionary = w.w.weapons[gun]
			now.merge({"reach": float(d.far) * 0.7, "rounds": int(d.clip) * 4, "burst": 1, "every": float(d.every) * 1.6, "damage": float(d.harm), "loud": float(d.loud), "settles": 0.3, "aim": 0.7 * minf(1.0, float(base.steady))}, true)
		_kinds[key] = now
	return _kinds[key]


func loaded(man: String) -> int:
	return int(m[man].weapon.get("rounds", 0)) if is_gun(m[man].weapon.get("id", "")) else 0


## Rounds for his gun that aren't in it.
func spare(man: String) -> int:
	var gun: String = m[man].weapon.get("id", "")
	return w.w.things.has(m[man], ammo_of(gun)) if is_gun(gun) else 0


func fired(man: String, rounds: int) -> void:
	m[man].weapon.rounds = maxi(0, loaded(man) - rounds)
	_changed(man)


func is_busy(man: String) -> bool:
	return not m[man].busy.is_empty()


## The worst that he lacks: "gun", "empty", "low", "plate" or "".
func needs(man: String) -> String:
	if not is_gun(m[man].weapon.get("id", "")):
		return "gun"
	var all := loaded(man) + spare(man)
	if all <= 0:
		return "empty"
	if all <= int(kind(man).rounds) / 4:
		return "low"
	var vest: Dictionary = m[man].vest
	return "plate" if not vest.is_empty() and vest.plates.min() <= 0 and w.w.things.has(m[man], PLATE) == 0 else ""


## A bullet, by the rules for everybody's plates.
func stops(man: String, harm: float, facing: float, at: Vector2, from: Vector2) -> float:
	var vest: Dictionary = m[man].vest
	return harm if vest.is_empty() or at.distance_to(from) < 0.01 else harm * float(w.w.vest.through(w.w, vest.plates, facing, at, from).share)


## How others see him: what he holds and what is on his back.
func look(man: String) -> Dictionary:
	var k: Dictionary = m[man]
	var out := {"weapon": k.weapon.get("id", "hands")}
	if not k.pack.is_empty():
		out.pack = k.pack.thing
	if not k.vest.is_empty():
		out.vest = k.vest.thing
	return out


## The one number that the rest of the rules, and a save from before, know.
func _changed(man: String) -> void:
	if hired.m.has(man):
		hired.m[man].rounds = loaded(man) + spare(man)


## ---- What they do by themselves

func tick(dt: float) -> void:
	for man in m:
		if not hired.m.has(man) or hired.m[man].is != "up":
			m[man].busy = {}
			m[man].calls = ""
			m[man].fetch = ""
			continue
		var k: Dictionary = m[man]
		if not k.busy.is_empty():
			_goes_on(man, k)
		elif (w.w.turn + hash(man)) % 6 == 0:
			_looks_after(man, k)


func _calm(man: String) -> bool:
	return hired.m[man].seen.is_empty() and not w.w.s.crew.holds.has(man) and not (hired.taken.is_valid() and hired.taken.call(man))


func _looks_after(man: String, k: Dictionary) -> void:
	var gun: Dictionary = w.w.weapons.get(k.weapon.get("id", ""), {})
	var calm := _calm(man)
	if gun.get("kind", "") == "shot":
		var has := loaded(man)
		var more := spare(man)
		if more > 0 and (has <= 0 or calm and has < int(gun.clip)):
			var from_pouch: bool = k.vest.get("holds", []).any(func(b): return b.get("thing", "") == ammo_of(k.weapon.id))
			_begin(man, "load", float(gun.reload) * (float(w.w.numbers.vest.reload) if from_pouch else 1.0))
			return
		if has <= 0 and more <= 0 and _other_gun(k):
			_changed(man)
			return
	elif _other_gun(k):
		_changed(man)
		return
	if not calm or float(hired.m[man].still) < 1.0:
		return
	if not k.vest.is_empty() and k.vest.plates.min() <= 0 and w.w.things.has(k, PLATE) > 0:
		_begin(man, "fit", w.w.numbers.vest.fit)
	elif float(hired.m[man].health) < 60.0 and w.w.things.has(k, DRESSING) > 0:
		_begin(man, "bandage", w.w.numbers.care.dressing_seconds)


func _begin(man: String, how: String, seconds: float) -> void:
	m[man].busy = {"how": how, "until": w.time + seconds}
	if how != "load":
		w.w.act(man, "kneel", seconds)


func _goes_on(man: String, k: Dictionary) -> void:
	var how: String = k.busy.how
	if how != "load" and (not _calm(man) or w.w.body.where(man).distance_to(w.at(man)) > 0.3 or float(hired.m[man].still) < 0.5):
		k.busy = {}
		w.w.act(man, "stand")
		return
	if w.time < float(k.busy.until):
		return
	k.busy = {}
	match how:
		"load":
			var gun: Dictionary = w.w.weapons.get(k.weapon.get("id", ""), {})
			if gun.has("clip"):
				var more := mini(int(gun.clip) - loaded(man), spare(man))
				w.w.things.spend(k, ammo_of(k.weapon.id), more)
				k.weapon.rounds = loaded(man) + more
		"fit":
			if not k.vest.is_empty() and w.w.things.has(k, PLATE) > 0:
				w.w.things.spend(k, PLATE, 1)
				k.vest.plates[w.w.vest.worst(k.vest)] = w.w.vest.WHOLE
		"bandage":
			if w.w.things.has(k, DRESSING) > 0:
				w.w.things.spend(k, DRESSING, 1)
				hired.m[man].health = minf(100.0, float(hired.m[man].health) + float(w.w.numbers.care.dressing))
	if how != "load":
		w.w.act(man, "stand")
	_changed(man)


## His gun is empty for good: another one that he carries and has rounds for goes into his hands.
func _other_gun(k: Dictionary) -> bool:
	for list in w.w.things._lists(k):
		for n in list.size():
			var b: Dictionary = list[n]
			if b.is_empty() or not is_gun(b.thing) or int(b.get("rounds", 0)) + w.w.things.has(k, ammo_of(b.thing)) <= 0:
				continue
			list[n] = {} if k.weapon.is_empty() else {"thing": k.weapon.id, "count": 1, "rounds": int(k.weapon.get("rounds", 0))}
			k.weapon = {"id": b.thing, "rounds": int(b.get("rounds", 0))}
			return true
	return false


## ---- Where they go for it. hired.gd asks before it leads his steps

## True: we lead them at the moment.
func leads(man: String) -> bool:
	var k: Dictionary = m[man]
	for h in w.w.s.heroes.values():
		if h.boot == man:
			w.stop(man)
			hired.m[man].still += 0.05
			return true
	if k.calls == "" and k.fetch == "":
		return false
	if hired.m[man].seen.keys().any(func(f): return w.is_foe(f) and w.at(f).distance_to(w.at(man)) < 12.0):
		k.calls = ""
		k.fetch = ""
		return false
	if k.calls != "":
		var h = w.w.s.heroes.get(k.calls)
		if h == null or h.state != "up" or w.at(man).distance_to(h.at) > COMES + 10.0 or not w.can_reach(man, h.at):
			k.calls = ""
			return false
		if w.at(man).distance_to(h.at) <= NEAR - 0.5:
			k.calls = ""
			w.stop(man)
			w.w.boots.opened(w.w, h, man)
		else:
			w.walk(man, h.at, float(hired.kind(man).runs if w.at(man).distance_to(h.at) > 6.0 else hired.kind(man).walks))
		return true
	var t = w.w.s.things.get(k.fetch)
	if t == null or not w.can_reach(man, t.at):
		k.fetch = ""
		return false
	if w.at(man).distance_to(t.at) > 1.2:
		w.walk(man, t.at, float(hired.kind(man).walks if w.at(man).distance_to(t.at) < 6.0 else hired.kind(man).runs))
		return true
	w.stop(man)
	var id: String = k.fetch
	k.fetch = ""
	_pick_up(man, k, id, t)
	return true


## A player sends one of theirs to a thing that lies there: the nearest who can use it. "" or why not.
func fetch(h: Dictionary, men: Array, id: String) -> String:
	if not h.things.has(id) or not w.w.s.things.has(id):
		return "It is gone"
	var t: Dictionary = w.w.s.things[id]
	if t.thing in ["set", w.w.boots.BOX] or w.w.things_data.get(t.thing, {}).get("stays", false) or w.w.purse.is_money(t.thing):
		return "Do that yourself"
	var near: Array = men.filter(func(id_): return m.has(id_) and hired.m[id_].is == "up" and h.at.distance_to(w.at(id_)) <= hired.SHOUTED)
	if near.is_empty():
		return "Too far to hear you"
	var can: Array = near.filter(func(id_): return _wants(m[id_], t))
	if can.is_empty():
		return "They have no room for it" if w.w.pack.places_of(w.w, t.thing) + w.w.vest.pouches_of(w.w, t.thing) == 0 else "What they have is as good"
	can.sort_custom(func(a, b): return w.at(a).distance_squared_to(t.at) < w.at(b).distance_squared_to(t.at))
	m[can[0]].fetch = id
	m[can[0]].calls = ""
	return ""


func _wants(k: Dictionary, t: Dictionary) -> bool:
	if w.w.pack.places_of(w.w, t.thing) > 0:
		return w.w.pack.places_of(w.w, t.thing) > w.w.pack.places_of(w.w, k.pack.get("thing", ""))
	if w.w.vest.pouches_of(w.w, t.thing) > 0:
		return k.vest.is_empty() or t.plates[0] + t.plates[1] > k.vest.plates[0] + k.vest.plates[1]
	var one := k.duplicate(true)
	return take_in(one, t.thing, t.count, int(t.get("rounds", -1))) < t.count


func _pick_up(man: String, k: Dictionary, id: String, t: Dictionary) -> void:
	if not _wants(k, t):
		return
	w.w.act(man, "kneel", 0.8)
	w.w.s.things.erase(id)
	for h in w.w.s.heroes.values():
		h.things.erase(id)
	if w.w.pack.places_of(w.w, t.thing) > 0:
		var old: Dictionary = k.pack
		w.w.pack.put_on(w.w, k, t.thing, t.get("holds", []))
		_unpack(k, old, t.at)
	elif w.w.vest.pouches_of(w.w, t.thing) > 0:
		var old: Dictionary = k.vest
		w.w.vest.put_on(w.w, k, t.thing, t)
		_unpack(k, old, t.at)
	else:
		var left := take_in(k, t.thing, t.count, int(t.get("rounds", -1)))
		if left > 0:
			w.w.things.lay(w.w, t.thing, left, t.at, {} if not t.has("rounds") else {"rounds": t.rounds})
	_changed(man)


## What was in the one he wore changes over, and that one stays there with the rest.
func _unpack(k: Dictionary, old: Dictionary, at: Vector2) -> void:
	if old.is_empty():
		return
	var rest: Array = old.holds
	for n in rest.size():
		if rest[n].get("count", 0) > 0:
			var b: Dictionary = rest[n]
			b.count = take_in(k, b.thing, b.count, int(b.get("rounds", -1)))
			if b.count == 0:
				rest[n] = {}
	var more := {"holds": rest}
	if old.has("plates"):
		more.plates = old.plates
	w.w.things.lay(w.w, old.thing, 1, at, more)


## ---- From hand to hand

## Puts it where it belongs, gives back how many had no room: ammunition into the pouches first, a gun into empty hands.
func take_in(k: Dictionary, thing: String, count: int, rounds := -1) -> int:
	if is_gun(thing):
		rounds = maxi(rounds, 0)
		if k.weapon.is_empty() and count > 0:
			k.weapon = {"id": thing, "rounds": rounds}
			count -= 1
	elif w.w.pack.places_of(w.w, thing) > 0 or w.w.vest.pouches_of(w.w, thing) > 0:
		return count
	if w.w.vest.is_ammo(w.w, thing) and not k.vest.is_empty():
		count = w.w.things.put(w.w, k.vest.holds, thing, count)
	for list in w.w.things._lists(k):
		count = w.w.things.put(w.w, list, thing, count, rounds)
	return count


## Whether this player may reach into his things: those whom they lead, and the dead.
func may(h: Dictionary, man: String) -> bool:
	return m.has(man) and hired.m.has(man) and (hired.m[man].is == "dead" or hired.leader(man) == h.id)


func is_dead(man: String) -> bool:
	return hired.m.has(man) and hired.m[man].is == "dead"


func is_near(h: Dictionary, man: String) -> bool:
	return h.at.distance_to(w.at(man)) <= NEAR + 0.6


## He comes over, wherever he is about, and his things are open then.
func call_over(h: Dictionary, man: String) -> String:
	if not may(h, man):
		return "Not one of yours"
	if h.state != "up" or h.get("car", "") != "":
		return "Not now"
	if h.at.distance_to(w.at(man)) <= NEAR:
		w.w.boots.opened(w.w, h, man)
		return ""
	if hired.m[man].is != "up":
		return "Go there first"
	if h.at.distance_to(w.at(man)) > COMES:
		return "Too far to hear you"
	if w.rides(man) or hired.taken.is_valid() and hired.taken.call(man):
		return "Not now"
	for k in m.values():
		if k.calls == h.id:
			k.calls = ""
	m[man].calls = h.id
	m[man].fetch = ""
	return ""


## The places in their order, each {} or {"thing", "count"}.
func places(man: String) -> Array:
	var k: Dictionary = m[man]
	var out := [{} if k.weapon.is_empty() else {"thing": k.weapon.id, "count": maxi(1, int(k.weapon.get("rounds", 1)))}, {} if k.vest.is_empty() else {"thing": k.vest.thing, "count": 1}]
	for side in 2:
		out.append({"thing": PLATE, "count": 1} if not k.vest.is_empty() and k.vest.plates[side] > 0 else {})
	out.append({} if k.pack.is_empty() else {"thing": k.pack.thing, "count": 1})
	return out + k.bag + k.pack.get("holds", []) + k.vest.get("holds", [])


func is_empty(man: String) -> bool:
	return places(man).all(func(b): return b.is_empty())


## For `me.boot` in the view.
func seen(h: Dictionary, man: String) -> Dictionary:
	var k: Dictionary = m[man]
	var out := {"id": man, "name": w.name_of(man), "holds": places(man).map(func(b): return null if b.is_empty() else {"thing": b.thing, "count": b.count}),
		"kit": {"bag": k.bag.size(), "pack": k.pack.get("holds", []).size(), "vest": k.vest.get("holds", []).size(), "plates": k.vest.get("plates", []).duplicate(), "rounds": loaded(man) if is_gun(k.weapon.get("id", "")) else -1}}
	if is_dead(man):
		out.body = true
		out.watched = [] if k.mourned else crew._who_sees("took_from_ours", w.at(man), h.id).map(w.name_of)
	return out


## The list and the place in it that a number stands for. [] for what he wears.
func _list(k: Dictionary, n: int) -> Array:
	n -= FIRST
	for list in [k.bag, k.pack.get("holds", []), k.vest.get("holds", [])]:
		if n >= 0 and n < list.size():
			return [list, n]
		n -= list.size()
	return []


func wish(h: Dictionary, man: String, what: Dictionary) -> String:
	var k: Dictionary = m[man]
	var from: int = w.w.boots.FROM
	var n := int(what.get("n", -1))
	var into := int(what.get("into", -1))
	var no := ""
	match str(what.get("how", "")):
		"all":
			if not is_dead(man):
				return "They need it themselves"
			var got := false
			for i in range(FIRST, places(man).size()) + [2, 3, 0, 1, 4]:
				if not places(man)[i].is_empty() and _take(h, k, i, -1, false) == "":
					got = true
			no = "" if got else "Empty" if is_empty(man) else "No room for it"
			if got:
				_took(h, man)
		"use":
			if is_dead(man):
				return "Nobody needs it there"
			no = _use(man, k, n - from)
		"mine":
			if is_dead(man):
				return "Nobody needs it there"
			no = _mine(h, k, n - from)
		_:
			if n >= from:
				no = _take(h, k, n - from, into)
				if no == "":
					_took(h, man)
			elif is_dead(man):
				return "Nobody needs it there"
			else:
				no = _give(h, k, n, into - from if into >= from else -1)
	w.w.boots._look(w.w, h)
	_changed(man)
	return no


## Out of his things into the player's. `swaps`: whoever wears the same kind of thing gives theirs for it.
func _take(h: Dictionary, k: Dictionary, n: int, into: int, swaps := true) -> String:
	match n:
		0:
			if k.weapon.is_empty():
				return "Nothing there"
			if w.w.things.give(w.w, h, k.weapon.id, 1, int(k.weapon.get("rounds", 0))) > 0:
				return "No room for it"
			w.w.tell(h.id, {"kind": "found", "thing": k.weapon.id, "count": 1})
			k.weapon = {}
			k.busy = {}
			return ""
		1, 4:
			var part := "vest" if n == 1 else "pack"
			if k[part].is_empty():
				return "Nothing there"
			if not h[part].is_empty() and not swaps:
				return "You wear one already"
			_change_over(h, k, part)
			return ""
		2, 3:
			if k.vest.is_empty() or k.vest.plates[n - 2] <= 0:
				return "Nothing there"
			if k.vest.plates[n - 2] != w.w.vest.WHOLE:
				return "It is cracked. It would be no use as a spare one"
			if w.w.things.give(w.w, h, PLATE, 1) > 0:
				return "No room for it"
			k.vest.plates[n - 2] = -1
			return ""
	var place := _list(k, n)
	if place.is_empty() or place[0][place[1]].is_empty():
		return "Nothing there"
	var pockets: int = h.bag.size()
	if into >= 0 and into < pockets + h.pack.get("holds", []).size():
		var side: Array = h.bag if into < pockets else h.pack.holds
		var at: int = into if into < pockets else into - pockets
		if side[at].is_empty() or not w.w.boots._stays(w.w, side[at].thing) and _fits_there(k, place[0], side[at].thing):
			return w.w.boots._change(w.w, h, {"holds": null}, place[0], place[1], side, at)
		return "You keep that on you" if w.w.boots._stays(w.w, side[at].thing) else "Only ammunition goes into the pouches"
	var one: Dictionary = w.w.pack.lift(w.w, place[0], place[1])
	var left: int = w.w.things.give(w.w, h, one.thing, one.count, one.get("rounds", -1))
	if left < one.count:
		w.w.tell(h.id, {"kind": "found", "thing": one.thing, "count": one.count - left})
	if left > 0:
		var rest: Dictionary = one.duplicate(true)
		rest.count = left
		w.w.pack._into(w.w, place[0], rest, place[1])
	return "" if left < one.count else "No room for it"


func _fits_there(k: Dictionary, list: Array, thing: String) -> bool:
	return not is_same(list, k.vest.get("holds")) or w.w.vest.is_ammo(w.w, thing)


## Out of a player's pocket, backpack or pouch to him.
func _give(h: Dictionary, k: Dictionary, n: int, into: int) -> String:
	var from: Array = h.bag
	if n >= w.w.vest.POUCH:
		from = h.vest.get("holds", [])
		n -= w.w.vest.POUCH
	elif n >= h.bag.size():
		from = h.pack.get("holds", [])
		n -= h.bag.size()
	if n < 0 or n >= from.size() or from[n].is_empty():
		return "Nothing there"
	var thing: String = from[n].thing
	if w.w.boots._stays(w.w, thing):
		return "You keep that on you"
	if into in [2, 3] and thing == PLATE:
		if k.vest.is_empty():
			return "It goes into a plate carrier"
		if k.vest.plates[into - 2] == w.w.vest.WHOLE:
			return "That plate is whole"
	if into == 0 and is_gun(thing) and not k.weapon.is_empty():
		var his: Dictionary = k.weapon
		k.weapon = {"id": thing, "rounds": int(from[n].get("rounds", 0))}
		from[n] = {"thing": his.id, "count": 1, "rounds": int(his.get("rounds", 0))}
		k.busy = {}
		return ""
	var place := _list(k, into) if into >= FIRST else []
	if not place.is_empty() and not (is_gun(thing) and k.weapon.is_empty()):
		if not _fits_there(k, place[0], thing):
			return "Only ammunition goes into the pouches"
		if from == h.vest.get("holds") and not place[0][place[1]].is_empty() and not w.w.vest.is_ammo(w.w, place[0][place[1]].thing):
			return "Only ammunition goes into the pouches"
		var no: String = w.w.boots._change(w.w, h, {"holds": null}, from, n, place[0], place[1])
		return "No room for it there" if no != "" else ""
	var one: Dictionary = w.w.pack.lift(w.w, from, n)
	var left := take_in(k, one.thing, one.count, int(one.get("rounds", -1)))
	if left > 0:
		var rest: Dictionary = one.duplicate(true)
		rest.count = left
		w.w.pack._into(w.w, from, rest, n)
	return "" if left < one.count else "No room for it there"


## Told to do now what he would do by himself later: load, put in a plate, see to a wound, take the other gun.
func _use(man: String, k: Dictionary, n: int) -> String:
	var all := places(man)
	if n in [2, 3]:
		if k.vest.is_empty() or w.w.things.has(k, PLATE) == 0:
			return "No spare plate there"
		n = range(FIRST, all.size()).filter(func(i): return all[i].get("thing", "") == PLATE)[0]
	var place := _list(k, n)
	if place.is_empty() or place[0][place[1]].is_empty():
		return "Nothing there"
	var b: Dictionary = place[0][place[1]]
	if not k.busy.is_empty():
		return "Busy at the moment"
	if is_gun(b.thing):
		if is_same(place[0], k.vest.get("holds")) or not k.weapon.is_empty() and k.weapon.id == b.thing:
			return "That is in their hands already"
		place[0][place[1]] = {} if k.weapon.is_empty() else {"thing": k.weapon.id, "count": 1, "rounds": int(k.weapon.get("rounds", 0))}
		k.weapon = {"id": b.thing, "rounds": int(b.get("rounds", 0))}
		return ""
	if not _calm(man) and b.thing != ammo_of(k.weapon.get("id", "")):
		return "Not while they are fighting"
	var gun: Dictionary = w.w.weapons.get(k.weapon.get("id", ""), {})
	if w.w.vest.is_ammo(w.w, b.thing):
		if not is_gun(k.weapon.get("id", "")) or ammo_of(k.weapon.id) != b.thing:
			return "It doesn't fit their gun"
		if loaded(man) >= int(gun.clip):
			return "It is loaded"
		_begin(man, "load", gun.reload)
	elif b.thing == PLATE:
		if k.vest.is_empty():
			return "It goes into a plate carrier"
		if k.vest.plates.min() >= w.w.vest.WHOLE:
			return "Both plates are whole"
		_begin(man, "fit", w.w.numbers.vest.fit)
	elif b.thing == DRESSING:
		if float(hired.m[man].health) >= 95.0:
			return "Not hurt"
		_begin(man, "bandage", w.w.numbers.care.dressing_seconds)
	else:
		return "No use for that now"
	return ""


## What the player wears or holds, against his. One of the two may have none.
func _mine(h: Dictionary, k: Dictionary, n: int) -> String:
	match n:
		0:
			if not is_gun(h.weapon.get("id", "")):
				return "Take the gun into your hand first"
			var his: Dictionary = k.weapon
			k.weapon = {"id": h.weapon.id, "rounds": int(h.weapon.get("rounds", 0))}
			h.weapon = {} if his.is_empty() else {"id": his.id, "rounds": int(his.get("rounds", 0))}
			h.reload = 0.0
			k.busy = {}
			return ""
		1, 4:
			var part := "vest" if n == 1 else "pack"
			if h[part].is_empty():
				return "You wear no plate carrier" if n == 1 else "You have no backpack"
			_change_over(h, k, part)
			return ""
	return "That doesn't work"


## With all that is in it, so that nothing has to find room. What only a player may carry stays with the player.
func _change_over(h: Dictionary, k: Dictionary, part: String) -> void:
	var mine: Dictionary = h[part]
	h[part] = k[part]
	k[part] = mine
	h.erase("smaller")
	for n in mine.get("holds", []).size():
		if mine.holds[n].get("count", 0) > 0 and w.w.boots._stays(w.w, mine.holds[n].thing):
			var one: Dictionary = w.w.pack.lift(w.w, mine.holds, n)
			if w.w.things.give(w.w, h, one.thing, one.count) > 0:
				w.w.things.lay(w.w, one.thing, one.count, h.at)


## ---- The dead

## What can be done with one of them who lies there: his eyes first. Whoever only takes, the others see it.
func body_verbs(man: String) -> Array:
	var out := []
	if not m[man].mourned:
		out.append(w.w.things._verb("farewell", "Close the eyes", 3.0))
	if not is_empty(man):
		out.append(w.w.things._verb("boot", "Take what is left", 1.0))
	return out


func farewell(h: Dictionary, man: String) -> void:
	if not is_dead(man) or m[man].mourned:
		return
	m[man].mourned = true
	crew.felt_by_all_near("mourned", h, w.at(man), man)


func _took(h: Dictionary, man: String) -> void:
	if is_dead(man) and not m[man].mourned:
		m[man].mourned = true		# once is enough
		crew.felt_by_all_near("took_from_ours", h, w.at(man), man)


## ---- Evenly

## Ammunition goes to those whose guns need it, plates to whoever has broken ones, dressings to everybody. What the player
## carries for guns that they have none of themselves is shared out, too. "" or why not.
func share_out(h: Dictionary) -> String:
	var all: Array = hired.hiring.men_of(h.id).filter(func(id): return m.has(id) and hired.m.has(id) and hired.m[id].is == "up" and h.at.distance_to(w.at(id)) <= SHARES)
	if all.is_empty():
		return "Nobody of yours is near"
	if all.any(func(id): return not _calm(id)):
		return "Not while they are fighting"
	var t = w.w.things
	var said := []
	var kinds := {}
	for id in all:
		m[id].busy = {}
		if is_gun(m[id].weapon.get("id", "")):
			kinds.get_or_add(ammo_of(m[id].weapon.id), []).append(id)
	for ammo in kinds:
		var users: Array = kinds[ammo]
		var pool := 0
		for id in all:
			pool += _out(m[id], ammo)
		var own: bool = [h.weapon, h.other].any(func(g): return is_gun(g.get("id", "")) and ammo_of(g.id) == ammo) or t._lists(h).any(func(l): return l.any(func(b): return is_gun(b.get("thing", "")) and ammo_of(b.thing) == ammo))
		if not own:
			pool += _out(h, ammo)
		# as many shots for each, by what a full load of theirs is
		var weigh := users.map(func(id): return float(kind(id).rounds))
		var sum: float = weigh.reduce(func(a, b): return a + b, 0.0)
		var rest := pool
		for i in users.size():
			var part := mini(rest, roundi(pool * weigh[i] / sum)) if i < users.size() - 1 else rest
			rest -= part - take_in(m[users[i]], ammo, part)
		_put_away(h, all, ammo, rest)
		said.append("%s for %d" % [str(w.w.things_data[ammo].name).to_lower(), users.size()])
	var plates := 0
	for id in all:
		plates += _out(m[id], PLATE)
	var worn: Array = all.filter(func(id): return not m[id].vest.is_empty())
	var given := {}
	if not worn.is_empty():
		var lacks := func(id: String) -> int: return 6 - m[id].vest.plates.map(func(p): return maxi(p, 0)).reduce(func(a, b): return a + b, 0) - 3 * int(given.get(id, 0))
		for i in plates:
			worn.sort_custom(func(a, b): return lacks.call(a) > lacks.call(b))
			for id in worn:
				if take_in(m[id], PLATE, 1) == 0:
					given[id] = int(given.get(id, 0)) + 1
					plates -= 1
					break
		if not given.is_empty():
			said.append("plates for %d" % given.size())
	_put_away(h, all, PLATE, plates)
	var dressings := 0
	for id in all:
		dressings += _out(m[id], DRESSING)
	var by_need := all.duplicate()
	by_need.sort_custom(func(a, b): return hired.m[a].health < hired.m[b].health)
	var had := dressings
	for i in dressings:
		dressings -= 1 - take_in(m[by_need[i % by_need.size()]], DRESSING, 1)
	_put_away(h, all, DRESSING, dressings)
	if had > 0:
		said.append("dressings for %d" % mini(had, all.size()))
	for id in all:
		_changed(id)
	w.w.tell(h.id, {"kind": "no", "text": "Shared out: %s" % ", ".join(said) if not said.is_empty() else "Nobody has anything to share"})
	return ""


func _out(k: Dictionary, thing: String) -> int:
	var n: int = w.w.things.has(k, thing)
	w.w.things.spend(k, thing, n)
	return n


## What found no room where it should go: with anybody who has some, and on the ground at the very end.
func _put_away(h: Dictionary, all: Array, thing: String, n: int) -> void:
	for id in all:
		n = take_in(m[id], thing, n) if n > 0 else 0
	if n > 0:
		n = w.w.things.give(w.w, h, thing, n)
	if n > 0:
		w.w.things.lay(w.w, thing, n, h.at)


## ---- Kept, and looked through

## What goes along into the next scene or comes out of a save: null if it can't be true.
func whole(man: String, k):
	if not k is Dictionary or not hired.men.has(man):
		return null
	var keeping = w.w.lib.of("rules/keeping")
	var out := {"id": man, "bag": [], "pack": {}, "vest": {}, "weapon": {}, "other": {}, "busy": {}, "mourned": false, "calls": "", "fetch": ""}
	if not k.get("bag") is Array or k.bag.size() != POCKETS or not k.bag.all(func(b): return _is_place(keeping, b)):
		return null
	out.bag = k.bag.duplicate(true)
	if not k.get("pack") is Dictionary or not k.get("vest") is Dictionary or not k.get("weapon") is Dictionary:
		return null
	if not k.pack.is_empty():
		if not k.pack.get("thing") is String or w.w.pack.places_of(w.w, k.pack.thing) < 1 or not k.pack.get("holds") is Array or k.pack.holds.size() != w.w.pack.places_of(w.w, k.pack.thing) or not k.pack.holds.all(func(b): return _is_place(keeping, b)):
			return null
		out.pack = {"thing": k.pack.thing, "holds": k.pack.holds.duplicate(true)}
	if not k.vest.is_empty():
		if not w.w.vest.is_sane(w.w, k.vest, keeping.is_thing):
			return null
		out.vest = {"thing": k.vest.thing, "plates": k.vest.plates.duplicate(), "holds": k.vest.holds.duplicate(true)}
	if not k.weapon.is_empty():
		if not k.weapon.get("id") is String or not is_gun(k.weapon.id) or not k.weapon.get("rounds") is int or k.weapon.rounds < 0 or k.weapon.rounds > int(w.w.weapons[k.weapon.id].clip):
			return null
		out.weapon = {"id": k.weapon.id, "rounds": k.weapon.rounds}
	if k.get("busy") is Dictionary and k.busy.get("how") in BUSY and k.busy.get("until") is float and is_finite(k.busy.until) and k.busy.until < w.time + 1.0e6:
		out.busy = {"how": k.busy.how, "until": k.busy.until}
	out.mourned = k.get("mourned") is bool and k.mourned
	for x in ["calls", "fetch"]:
		if k.get(x) is String:
			out[x] = k[x]
	return out


func _is_place(keeping, b) -> bool:
	return b is Dictionary and (b.is_empty() or keeping.is_thing(w.w, b) and not b.has("holds") and w.w.pack.places_of(w.w, b.thing) == 0 and w.w.vest.pouches_of(w.w, b.thing) == 0 and (not b.has("rounds") or b.rounds is int and b.rounds >= 0 and b.rounds < 1000))


## Looks through those of a save, and gives everybody from an older one what they would have. "" or what is wrong.
func wrong(s: Dictionary) -> String:
	var all = s.crew.get("gear")
	if not all is Dictionary:
		return "nobody carries anything"
	for man in all:
		var k = whole(str(man), all[man]) if man is String else null
		if k == null:
			return "somebody carries what can't be"
		all[man] = k
	for man in s.crew.hired:
		if not all.has(man):
			all[man] = from_rounds(man, int(s.crew.hired[man].get("rounds", 0)), s.get("plates", {}).get(man) if s.get("plates") is Dictionary else null)
	return ""
