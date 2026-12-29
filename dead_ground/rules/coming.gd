extends RefCounted
## Players who go and come while a match runs, or between a save and going on with it (docs/TOGETHER.md).
## Whoever's player is gone waits in `w.s.away` with everything they carry, and comes back beside the others.
##   now(w, players) -> void      from now on these are playing: [{"id", "name", "role"}], the host first. One to four, never none
## `w.players` is what counts. The world can be put back to a stove at which others were there, so `tick` makes both agree again.

const MOST_AWAY := 8


static func now(w, players: Array) -> void:
	if players.is_empty():
		return
	w.players = players.slice(0, 4)
	settle(w)


## Somebody new got this seat from one who has been away for long (together/seats.gd). They don't get that one's person, also not
## from the last stove. Before `now`.
static func forget(w, seat: String) -> void:
	for s in [w.s, w.saved]:
		s.get("away", {}).erase(seat)
	if w.saved.heroes.size() > 1:
		w.saved.heroes.erase(seat)


static func tick(w) -> void:
	if w.s.heroes.size() != w.players.size() or not w.players.all(func(p): return w.s.heroes.has(p.id)):
		settle(w)


static func settle(w) -> void:
	var here: Array = w.players.map(func(p): return p.id)
	# first whoever comes, so that there is always somebody
	for p in w.players:
		if not w.s.heroes.has(p.id):
			_enter(w, p)
		w.s.heroes[p.id].name = str(p.get("name", ""))
	for id in w.s.heroes.keys():
		if id not in here:
			_leave(w, w.s.heroes[id])
	for id in w._news.keys():
		if id not in here:
			w._news.erase(id)
	# the same order everywhere, whoever came when
	var ids: Array = w.s.heroes.keys()
	ids.sort()
	var all := {}
	for id in ids:
		all[id] = w.s.heroes[id]
	w.s.heroes = all


static func _leave(w, h: Dictionary) -> void:
	for g in w.guests:
		if g.has_method("left"):
			g.left(w, h)
	w.fight.let_go(w, h)
	for i in w.s.infected.values():
		if i.target == h.id:
			i.target = ""
	for o in w.s.heroes.values():
		if o.drags == h.id:
			o.drags = ""
		for n in ["want", "doing"]:
			if o[n].get("target", "") == h.id:
				o[n] = {}
	# what the others can't go on without stays with them
	if h.state != "dead":
		var all: Array = h.bag + h.pack.get("holds", [])
		for n in all.size():
			if _is_shared(w, all[n].get("thing", "")):
				w.things.drop(w, h, n)
		for n in ["weapon", "other"]:
			if _is_shared(w, h[n].get("id", "")):
				w.things.lay(w, h[n].id, 1, h.at, {"rounds": h[n].rounds} if h[n].has("rounds") else {})
				h[n] = {}
	_calm(h)
	w.s.heroes.erase(h.id)
	w.body.take(h.id)
	w._acts.erase(h.id)
	h.name = ""
	if not w.s.has("away"):
		w.s.away = {}
	w.s.away.erase(h.id)
	w.s.away[h.id] = h
	while w.s.away.size() > MOST_AWAY:
		w.s.away.erase(w.s.away.keys()[0])
	if not w.s.question.is_empty() and w.s.question.who == h.id:
		w.s.question.who = w.players[0].id
	w.tell_all({"kind": "left", "who": h.id})


static func _is_shared(w, thing: String) -> bool:
	return w.things_data.get(thing, {}).get("shared", false) == true


static func _enter(w, player: Dictionary) -> void:
	var at := _place(w)
	var away: Dictionary = w.s.get("away", {})
	var h: Dictionary
	if away.has(player.id):
		h = away[player.id]
		away.erase(player.id)
		h.at = at
		h.from = at
		if h.state != "dead":
			h.state = "up"
			h.health = maxf(h.health, 30.0)
		w.s.heroes[h.id] = h
		w.body.put(h.id, "hero", at, h.facing, {"role": h.role})
	else:
		w.hero.add(w, player, [at.x, at.y, 0.0])
		h = w.s.heroes[player.id]
		w.lib.of("rules/important").comes(w, h)
	h.rest = 2.0
	w._news[h.id] = []
	for n in ["down", "ups"]:
		if not w.count[n].has(h.id):
			w.count[n][h.id] = 0
	w.act(h.id, "lie" if h.state == "dead" else "stand")
	w.sight.look(w, h)
	w.tell_all({"kind": "came", "who": h.id})


## Beside somebody on their feet who isn't in a car, else at the last stove, else where the scene begins.
static func _place(w) -> Vector2:
	var to = null
	for h in w.on_their_feet():
		if h.get("car", "") == "":
			to = h.at
			break
	if to == null and w.s.spots.has(w.s.get("stove", "")):
		to = w.s.spots[w.s.stove].at
	if to == null:
		to = Vector2(w.scene.start[0][0], w.scene.start[0][1])
	return w.body.nearest(to, to + Vector2.from_angle(1.6 * w.s.heroes.size()) * 1.6)


## Nothing under way, nobody in sight, no hand on them.
static func _calm(h: Dictionary) -> void:
	for n in ["want", "doing", "choice", "seen", "heard"]:
		h[n] = {}
	h.held = []
	h.drags = ""
	h.look = null
	h.scope = false
	if h.has("car"):
		h.car = ""
	h.free = 0.0
	h.aim = 0.0
	h.reload = 0.0
	h.breath = 1.0
	h.tired = false
	h.mode = "walk"
