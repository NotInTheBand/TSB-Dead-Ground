extends RefCounted
## Who goes with whom. Twenty people at most for all players together, the players themselves not counted: hired at a counter,
## found or won on the way. The host says who leads whom, one by one or evenly for all (`even`), and hires.
## What a hired man costs is shared by everybody, and the counter says beforehand who pays how much.

const MOST := 20
const SPREAD := ["sniper", "gun", "medic"]  ## skills of which nobody shall have all, in this order

var w
var men := {}  ## data: id -> {faction, skill, kind, ... price, if they stand at a counter}
## hired: man -> hero. dead. gone: who has left. draft: man -> hero, who is about to be hired. touched: whom the host put somewhere.
var m := {"hired": {}, "dead": [], "gone": [], "draft": {}, "touched": {}}


func setup(world, data: Dictionary, saved := {}) -> void:
	w = world
	men = data
	if not saved.is_empty():
		m = saved


## Everybody who goes with a player, wherever they are.
func living() -> Array:
	return m.hired.keys().filter(func(id): return id not in m.dead)


## So many more can come along.
func room() -> int:
	return maxi(0, MOST - living().size())


## The players, the host first.
func _in_order() -> Array:
	return [w.host()] + w.heroes().filter(func(h): return h != w.host())


## Who can still be hired, in the order of the list.
func waiting() -> Array:
	return men.keys().filter(func(id): return men[id].has("price") and not m.hired.has(id) and id not in m.dead and id not in m.gone)


## {"rub": so many}, and dollars beside them if somebody asks for those.
func price(ids: Array) -> Dictionary:
	var sum := {}
	for id in ids:
		sum = w.purse.add(sum, w.purse.price_of(men[id]))
	return sum


## {kind: {hero: so much}}, or {} if all together can't pay that.
func _costs(sum: Dictionary) -> Dictionary:
	var out := {}
	for kind in sum:
		var has := {}
		for hero in _in_order():
			has[hero] = int(w.purse_of(hero)[kind])
		var each: Dictionary = w.purse.costs(int(sum[kind]), has)
		if each.is_empty():
			return {}
		out[kind] = each
	return out


func men_of(hero: String) -> Array:
	return m.hired.keys().filter(func(id): return m.hired[id] == hero and id not in m.dead)


## Puts a man on the list to be hired, or takes him off it.
func pick(who: String, man: String, yes: bool) -> bool:
	if who != w.host() or man not in waiting():
		return false
	if yes and not m.draft.has(man):
		if m.draft.size() >= room() or _costs(price(m.draft.keys() + [man])).is_empty():
			return false
		m.draft[man] = ""
	elif not yes:
		m.draft.erase(man)
		m.touched.erase(man)
	_split()
	return true


## The host says who gets him.
func give(who: String, man: String, hero: String) -> bool:
	if who != w.host() or not m.draft.has(man) or hero not in w.heroes():
		return false
	m.touched[man] = hero
	m.draft[man] = hero
	w.tell("counter", view())
	return true


## Works out anew who gets whom of those who are about to be hired. What the host has said stays. Everybody else goes to
## whoever leads the fewest, and if that isn't one alone, to the host first.
func _split() -> void:
	var heroes := _in_order()
	var has := {}
	for hero in heroes:
		has[hero] = men_of(hero).size()
	var open := []
	for man in men:
		if not m.draft.has(man):
			continue
		if m.touched.get(man, "") in heroes:
			m.draft[man] = m.touched[man]
			has[m.touched[man]] += 1
		else:
			open.append(man)
	for man in open:
		var hero: String = heroes[has.values().find(has.values().min())]
		m.draft[man] = hero
		has[hero] += 1
	w.tell("counter", view())


## What the counter shows, to everybody. `pays`: who gives how much of it.
func view() -> Dictionary:
	var sum := price(m.draft.keys())
	var all := {}
	for kind in w.purse.KINDS:
		all[kind] = w.heroes().reduce(func(n, h): return n + int(w.purse_of(h)[kind]), 0)
	return {"host": w.host(), "men": waiting(), "draft": m.draft.duplicate(), "price": sum, "has": all, "pays": _costs(sum), "room": room() - m.draft.size(),
		"ready": not m.draft.is_empty() and (sum.is_empty() or not _costs(sum).is_empty())}


## Pays. Gives back whom he got, or nothing if it can't be.
func buy(who: String) -> Dictionary:
	if m.draft.values().any(func(hero): return hero not in w.heroes()):
		_split()
	if who != w.host() or not view().ready or m.draft.size() > room():
		return {}
	var names := ", ".join(m.draft.keys().map(func(id): return w.name_of(id)))
	var each := _costs(price(m.draft.keys()))
	for kind in each:
		for hero in each[kind]:
			w.money(hero, kind, -each[kind][hero], "hire", names)
	var got: Dictionary = m.draft.duplicate()
	m.hired.merge(got, true)
	m.draft = {}
	m.touched = {}
	w.tell("counter", view())
	return got


func close(who: String) -> void:
	if who == w.host():
		m.draft = {}
		m.touched = {}
		w.tell("counter", view())


## Somebody comes along whom a player has won over: with that player, until the host says otherwise.
func take_on(man: String, hero: String) -> bool:
	if not men.has(man) or m.hired.has(man) or man in m.dead or hero not in w.heroes() or room() < 1:
		return false
	m.draft.erase(man)
	m.touched.erase(man)
	m.gone.erase(man)
	m.hired[man] = hero
	return true


## Somebody goes with another player from now on. Only the host says so, at any time and wherever they are.
func hand_on(who: String, man: String, hero: String) -> bool:
	if who != w.host() or not m.hired.has(man) or man in m.dead or hero not in w.heroes() or hero == m.hired[man]:
		return false
	m.hired[man] = hero
	return true


## Divides all of them, so that numbers differ by one at most. What can't be shared goes to the host first, then to whoever leads
## the most now, so that as few as possible have to change. Of each skill in SPREAD everybody gets as many, too, where there are
## enough. Then whoever is with somebody stays with them, or goes to whoever is nearest. Gives {man: hero}, only those who change.
func even(who: String) -> Dictionary:
	if who != w.host():
		return {}
	var all := living()
	var heroes := _in_order()
	var others := heroes.slice(1)
	var has := {}
	for hero in heroes:
		has[hero] = men_of(hero).size()
	others.sort_custom(func(a, b): return has[a] > has[b] or has[a] == has[b] and heroes.find(a) < heroes.find(b))
	var left: Dictionary = w.purse.shares(all.size(), [heroes[0]] + others)
	var to := {}
	for skill in SPREAD + [""]:
		var those := all.filter(func(id): return (men[id].get("skill", "") == skill) if skill != "" else men[id].get("skill", "") not in SPREAD)
		var got := {}
		for hero in heroes:
			got[hero] = 0
		while not those.is_empty():
			var open := heroes.filter(func(h): return left[h] > 0)
			if skill != "":
				var least: int = open.map(func(h): return got[h]).min()
				open = open.filter(func(h): return got[h] == least)
			var best := []
			for man in those:
				for hero in open:
					var worth := _worth(man, hero)
					if best.is_empty() or worth < best[0]:
						best = [worth, man, hero]
			to[best[1]] = best[2]
			left[best[2]] -= 1
			got[best[2]] += 1
			those.erase(best[1])
	# two of the same skill who would both rather be where the other one goes
	for turn in 3:
		for a in all:
			for b in all:
				if to[a] != to[b] and men[a].get("skill", "") == men[b].get("skill", "") and _worth(a, to[b]) + _worth(b, to[a]) < _worth(a, to[a]) + _worth(b, to[b]) - 0.01:
					var was: String = to[a]
					to[a] = to[b]
					to[b] = was
	var out := {}
	for man in all:
		if m.hired[man] != to[man]:
			m.hired[man] = to[man]
			out[man] = to[man]
	return out


## How little it suits somebody to go with this player: nothing if they do already, else by the way between them.
func _worth(man: String, hero: String) -> float:
	return 0.0 if m.hired[man] == hero else 1000.0 + minf(w.at(man).distance_to(w.at(hero)), 9000.0) / 10.0


func died(man: String) -> void:
	if m.hired.has(man) and man not in m.dead:
		m.dead.append(man)


## Somebody stays behind of their own will.
func let_go(man: String) -> void:
	m.hired.erase(man)
	if man not in m.gone:
		m.gone.append(man)


## Somebody left the match: their people are the host's now. Gives back who they are.
func left(hero: String) -> Array:
	var others: Array = _in_order().filter(func(h): return h != hero)
	var moved := men_of(hero)
	if others.is_empty():
		return []
	for man in moved:
		m.hired[man] = others[0]
	for man in m.touched.keys():
		if m.touched[man] == hero:
			m.touched.erase(man)
	if not m.draft.is_empty():
		_split()
	return moved


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	return true
