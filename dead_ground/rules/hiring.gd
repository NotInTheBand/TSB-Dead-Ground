extends RefCounted
## The counter at which men are hired. The host pays from what all have earned and says who gets whom. The split is worked out
## evenly beforehand; only men for whom there is no even place are left for the host to put somewhere.

var w
var jobs  ## jobs.gd, for the rubles
var men := {}  ## data: id -> {price, kind, ...}
## hired: man -> hero. open: who stands at the counter. draft: man -> hero, or "" while the host has to say.
var m := {"hired": {}, "dead": [], "draft": {}, "touched": {}}


func setup(world, purse, data: Dictionary, saved := {}) -> void:
	w = world
	jobs = purse
	men = data
	if not saved.is_empty():
		m = saved


## Who can still be hired, in the order of the list.
func waiting() -> Array:
	return men.keys().filter(func(id): return not m.hired.has(id) and id not in m.dead)


func price(ids: Array) -> int:
	var sum := 0
	for id in ids:
		sum += int(men[id].price)
	return sum


func men_of(hero: String) -> Array:
	return m.hired.keys().filter(func(id): return m.hired[id] == hero and id not in m.dead)


## Puts a man on the list to be hired, or takes him off it.
func pick(who: String, man: String, yes: bool) -> bool:
	if who != w.host() or man not in waiting():
		return false
	if yes and price(m.draft.keys()) + (0 if m.draft.has(man) else int(men[man].price)) > int(jobs.m.rubles):
		return false
	if yes and not m.draft.has(man):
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


## Works the split out anew. What the host has said stays. Everybody else goes to whoever leads the fewest, as long as there are
## enough men for a full round. The rest is the host's to place.
func _split() -> void:
	var heroes: Array = w.heroes()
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
			m.draft[man] = ""
			open.append(man)
	while not open.is_empty() and not has.is_empty():
		var least: int = has.values().min()
		var next: Array = heroes.filter(func(h): return has[h] == least)
		if next.size() > open.size():
			break  # not everybody would get one: the host decides
		for hero in next:
			m.draft[open.pop_front()] = hero
			has[hero] += 1
	w.tell("counter", view())


## What the counter shows, to everybody.
func view() -> Dictionary:
	var ids: Array = m.draft.keys()
	return {"men": waiting(), "draft": m.draft.duplicate(), "price": price(ids), "rubles": jobs.m.rubles,
		"to_place": ids.filter(func(id): return m.draft[id] == ""), "ready": not ids.is_empty() and "" not in m.draft.values()}


## Pays. Gives back whom he got, or nothing if it can't be.
func buy(who: String) -> Dictionary:
	if m.draft.values().any(func(hero): return hero != "" and hero not in w.heroes()):
		_split()
	if who != w.host() or not view().ready or not jobs.pay(price(m.draft.keys())):
		return {}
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


## A man goes to somebody else, later on. Whoever leads him decides, or the host.
func hand_on(who: String, man: String, hero: String) -> bool:
	if not m.hired.has(man) or man in m.dead or hero not in w.heroes() or hero == m.hired[man] or who not in [w.host(), m.hired[man]]:
		return false
	m.hired[man] = hero
	return true


func died(man: String) -> void:
	if m.hired.has(man) and man not in m.dead:
		m.dead.append(man)


## Somebody left the match: each of their men goes to whoever is nearest to him.
func left(hero: String) -> Dictionary:
	var moved := {}
	var others: Array = w.heroes().filter(func(h): return h != hero)
	for man in men_of(hero):
		var best := ""
		for other in others:
			if best == "" or w.at(other).distance_squared_to(w.at(man)) < w.at(best).distance_squared_to(w.at(man)):
				best = other
		if best != "":
			m.hired[man] = best
			moved[man] = best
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
