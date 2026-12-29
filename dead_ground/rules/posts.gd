extends RefCounted
## Posts of two armies that stood opposite each other, and what they make of whoever comes along. Each post belongs to a side
## and has been through something. It looks at whom it SEES with a player: one's own kind helps, the other's makes it wary.
##   open     lets them in and through
##   wary     calls, waits for an answer, shoots into the air before it aims
##   hostile  believes the others struck first, and shoots at whoever comes close
## There is always a way round: turn back, leave one's men behind, let the right one speak, a white cloth, or the long way.
## Two posts can be fighting each other. That noise draws the infected. It ends once both hold their fire: because somebody
## stands between them with a white cloth, because one of their own shouts across, or because somebody they trust tells them.

var w
var d := {}  ## data/posts.json
var posts := {}  ## data of the scene: id -> {side, at, men, begins, fights, minds, lines}
## post -> {trust, is: "" | "calls" | "warned", since, who, answered, next, ended, seen_last, dead}
const CLOTH_FAR := 70.0         # metres to a post from which a white cloth is worth holding up

var m := {}
var cloths := {}  ## hero -> since when it is up. The world keeps the weapon of whoever is in here on their back.


## A post that nobody has come near yet.
static func begins(trust: float) -> Dictionary:
	return {"trust": trust, "is": "", "since": 0.0, "who": "", "answered": [], "next": {}, "ended": false, "seen_last": -INF, "passes": false, "held": false}


func setup(world, data: Dictionary, scene: Dictionary, saved := {}) -> void:
	w = world
	d = data
	posts = scene.duplicate(true)
	posts.erase("note")
	m = saved
	if m.has("cloths"):
		cloths = m.cloths
		m.erase("cloths")
	if m.is_empty():
		for id in posts:
			m[id] = begins(float(posts[id].get("begins", 0)))


## What a post thinks of what it sees right now, as one of three words.
func stance(id: String) -> String:
	var trust: float = m[id].trust + _company(id)
	if m[id].passes and trust > d.hostile:
		return "open"
	return "hostile" if trust < d.hostile else ("open" if trust >= d.open else "wary")


## Everybody of the players' party whom somebody of the post sees.
func seen(id: String) -> Array:
	var out := []
	for who in w.party():
		for man in posts[id].men:
			if w.is_up(man) and w.sees(man, w.look(man), who, d.sees, 200.0):
				out.append(who)
				break
	# whoever walks beside somebody who is seen is seen, too: at night only one of them carries the light
	for who in w.party():
		if not who in out and out.any(func(o): return w.at(o).distance_to(w.at(who)) < 7.0) and not w.wall_between(_middle(id), w.at(who)):
			out.append(who)
	return out


## What the faces they see are worth. Whoever isn't seen doesn't count, so men who were left behind change nothing.
func _company(id: String) -> float:
	var minds: Dictionary = d.minds[posts[id].side].merged(posts[id].get("minds", {}), true)
	var worth := 0.0
	var counted := {}
	for who in m[id].get("sees", []):
		var side: String = w.side(who)
		counted[side] = int(counted.get(side, 0)) + 1
		if side == "west" and counted[side] > 1:
			continue  # four friends aren't trusted four times as much
		if counted[side] <= int(d.most_men):
			worth += float(minds.get(side, 0))
	if m[id].get("sees", []).any(func(who): return cloths.has(who)):
		worth += float(d.answers.cloth)
	return worth


func _change(id: String, by: float) -> void:
	var was := stance(id)
	m[id].trust = clampf(m[id].trust + by, -100.0, 100.0)
	if stance(id) != was:
		w.tell("stance", {"post": id, "is": stance(id)})


## What a player can do about the posts right now.
func offers(hero: String) -> Array:
	var out := []
	if not w.is_up(hero):
		return out
	if cloths.has(hero):
		out.append({"do": "lower"})
	elif w.carries(hero, "white_cloth") and not cloth_for(hero).is_empty():
		out.append({"do": "raise"})
	for id in posts:
		var now: Dictionary = m[id]
		if _alive(id).is_empty():
			continue
		var far: float = w.at(hero).distance_to(_middle(id))
		if now.is != "" and hero in now.get("sees", []) and stance(id) != "open":
			if posts[id].get("asks", false):
				if not now.has("talk") and far >= d.talk.keeps:
					out.append({"do": "answer", "post": id})
			elif "speak" not in now.answered:
				out.append({"do": "speak", "post": id})
			var man := _countryman(id, now.sees)
			if man != "" and "man_speaks" not in now.answered:
				out.append({"do": "man_speaks", "post": id, "man": man})
		if _fights(id) != "" and not now.get("held", false):
			if stance(id) == "open" and (far < 8.0 or _alive(id).any(func(who): return w.at(hero).distance_to(w.at(who)) < 5.0)):
				out.append({"do": "truth", "post": id})
			elif far < d.shout:
				var man := _countryman(id, w.party().filter(func(who): return w.is_up(who) and w.at(who).distance_to(w.at(hero)) < 12.0))
				if man != "":
					out.append({"do": "man_shouts", "post": id, "man": man})
	return out


## The posts near enough that a white cloth could tell them something: whoever is wary there, or shoots at another one.
func cloth_for(hero: String) -> Array:
	return posts.keys().filter(func(id): return not _alive(id).is_empty() and w.at(hero).distance_to(_middle(id)) < CLOTH_FAR and (stance(id) != "open" or _fights(id) != "" and not m[id].get("held", false)))


## One of the party who speaks their language, if it isn't ours.
func _countryman(id: String, among: Array) -> String:
	if posts[id].side == "west":
		return ""
	for man in among:
		if w.side(man) == "ru":
			return man
	return ""


func wish(hero: String, what: Dictionary) -> bool:
	for offer in offers(hero):
		if offer.do != what.get("do") or offer.get("post") != what.get("post"):
			continue
		var id: String = offer.get("post", "")
		match offer.do:
			"raise":
				raise(hero)
			"lower":
				_lower(hero)
			"truth":
				_say(id, "truth")
				_hold(id)
				if _fights(id) != "" and not m[_fights(id)].get("held", false):
					w.tell("heard_truth", {"post": id, "to": hero})
			"man_shouts":
				w.noise(w.at(offer.man), d.shout, "shout", offer.man)
				_say(id, "man_shouts", offer.man)
				_hold(id)
			"answer":
				m[id].talk = {"who": hero, "left": d.talk.seconds, "far": w.at(hero).distance_to(_middle(id))}
				_say(id, "answer", hero)
				w.tell("listens", {"post": id, "to": hero})
			_:
				m[id].answered.append(offer.do)
				_say(id, offer.do, offer.get("man", hero))
				_change(id, d.answers[offer.do])
		return true
	return false


func raise(hero: String) -> void:
	cloths[hero] = w.time
	w.tell("cloth", {"by": hero, "up": true})


## Whoever holds a white cloth and can't any more.
func lower_who_must() -> void:
	for hero in cloths.keys():
		if not w.is_up(hero) or not w.carries(hero, "white_cloth"):
			_lower(hero)


func _lower(hero: String) -> void:
	cloths.erase(hero)
	w.tell("cloth", {"by": hero, "up": false})


## A post holds its fire. When both do, it is over.
func _hold(id: String) -> void:
	var other := _fights(id)
	if other == "":
		return
	m[id].held = true
	if m[other].get("held", false):
		for one in [id, other]:
			m[one].ended = true
			_change(one, d.truth)
		_say(id, "peace")
		w.tell("peace", {"posts": [id, other]})


## Somebody stands between two posts with a white cloth. They stop at once, to see what that is. If it stays quiet, for good.
func _cloths() -> void:
	lower_who_must()
	for id in posts:
		var other := _fights(id)
		if other == "" or id > other:
			continue
		var between := ""
		for hero in cloths:
			if w.at(hero).distance_to((_middle(id) + _middle(other)) / 2.0) <= d.cloth.from_middle and _sees_cloth(id, hero) and _sees_cloth(other, hero):
				between = hero
		if between == "":
			for one in [id, other]:
				m[one].erase("truce")
		elif not m[id].has("truce"):
			for one in [id, other]:
				m[one].truce = w.time
				_say(one, "stopped")
			w.tell("truce", {"posts": [id, other], "by": between})
		elif w.time - m[id].truce >= d.cloth.seconds:
			_hold(id)
			_hold(other)


func _sees_cloth(id: String, hero: String) -> bool:
	return _alive(id).any(func(man): return w.at(man).distance_to(w.at(hero)) <= d.cloth.seen and not w.wall_between(w.at(man), w.at(hero)))


## Somebody inside asks for words that no infected could say. Talk goes on while nobody comes closer. With men of the other
## side it takes longer.
func _talk(id: String, now: Dictionary, dt: float) -> void:
	var hero: String = now.talk.who
	var far: float = w.at(hero).distance_to(_middle(id))
	if not w.is_up(hero) or hero not in now.get("sees", []) or far < minf(now.talk.far - 3.0, d.talk.keeps) or stance(id) == "open":
		now.erase("talk")
		if w.is_up(hero) and stance(id) != "open":
			w.tell("listens_no_more", {"post": id, "to": hero})
		return
	if w.pace(hero) > 0.3:
		return
	var others: bool = now.sees.any(func(who): return w.side(who) != posts[id].side)
	now.talk.left -= dt / (d.talk.with_others if others else 1.0)
	if now.talk.left <= 0.0:
		now.erase("talk")
		now.trust = maxf(now.trust, d.hostile + 1.0 - minf(_company(id), 0.0))
		now.passes = true
		_say(id, "open")
		w.tell("may_pass", {"post": id})


func _fights(id: String) -> String:
	var other: String = posts[id].get("fights", "")
	return "" if other == "" or m[id].ended or _alive(id).is_empty() or _alive(other).is_empty() else other


## A shot, a hit, a dead infected near a post. Call these from where they happen.
func shot(at: Vector2, by: String) -> void:
	if by not in w.party():
		return
	for hero in cloths.keys():
		if by == hero or w.at(hero).distance_to(at) < 30.0:
			_lower(hero)  # a white cloth and a shot don't go together
	for id in posts:
		if _middle(id).distance_to(at) < d.sees and w.foes_near(at, 40.0).is_empty():
			_change(id, d.shot_near)


func struck(man: String, by: String) -> void:
	for id in posts:
		if man in posts[id].men and by in w.party():
			m[id].passes = false
			_change(id, d.hit)


func helped(at: Vector2) -> void:
	for id in posts:
		if _middle(id).distance_to(at) < d.sees and not m[id].get("sees", []).is_empty():
			_change(id, d.helped)


func tick(dt: float) -> void:
	_cloths()
	for id in posts:
		var now: Dictionary = m[id]
		var men := _alive(id)
		if men.is_empty():
			if not now.get("fell", false):
				now.fell = true
				now.is = ""
				w.tell("post_fell", {"post": id})
			continue
		if w.time >= float(now.get("looks", 0.0)):
			now.looks = w.time + 0.4 + 0.2 * w.roll()
			var before := stance(id)
			now.sees = seen(id)
			if now.sees.is_empty():
				if w.time - now.seen_last > d.forgets:
					now.is = ""
					now.answered = []
			else:
				now.seen_last = w.time
				if stance(id) != before:
					w.tell("stance", {"post": id, "is": stance(id)})
				_meet(id, now, men)
		if now.has("talk"):
			_talk(id, now, dt)
		_shoot(id, now, men)


func _meet(id: String, now: Dictionary, men: Array) -> void:
	var nearest := _nearest(now.sees, _middle(id))
	var far: float = w.at(nearest).distance_to(_middle(id))
	if now.passes and stance(id) != "hostile":
		return
	match now.is:
		"":
			if far <= d.calls_at:
				now.is = "calls"
				now.since = w.time
				now.nearest = far
				_say(id, "friend" if stance(id) == "open" else ("others" if _brings_others(id) else "call"), men[0])
				w.tell("called_out", {"post": id, "to": nearest, "stance": stance(id)})
		"calls":
			# Whoever stops when called has given an answer, too.
			if w.time - now.since > 3.0 and "stands_still" not in now.answered and now.sees.all(func(who): return w.pace(who) < 0.3):
				now.answered.append("stands_still")
				_change(id, d.answers.stands_still)
			if stance(id) == "open":
				now.passes = true
				_say(id, "pass", men[0])
				w.tell("may_pass", {"post": id})
			elif w.time - now.since > d.waits and (far < now.nearest - 3.0 or far < d.too_close or stance(id) == "hostile"):
				now.is = "warned"
				now.since = w.time
				now.nearest = far
				w.noise(_middle(id), d.loud, "shot", men[0])
				w.shows(men[0], nearest, w.at(nearest) + (_middle(id) - w.at(nearest)).normalized() * 2.5, true)       # into the snow before their feet
				_say(id, "warn", men[0])
				w.tell("warning_shot", {"post": id})
		"warned":
			if stance(id) == "open":
				now.passes = true
				w.tell("may_pass", {"post": id})
			elif w.time - now.since > 4.0 and stance(id) == "wary" and far < minf(now.nearest - 3.0, d.calls_at):
				now.trust = d.hostile - 5.0 - _company(id)
				w.tell("stance", {"post": id, "is": "hostile"})


## The infected first, then those they fight, then a party they hold for enemies: only after a warning, and never who goes away.
## Whoever has just been brought down by them and gets up again is left alone for a while (`mercy`, by level).
func _shoot(id: String, now: Dictionary, men: Array) -> void:
	var other := _fights(id)
	var party: Array = w.party()
	for who in party:
		if not w.is_up(who):
			now.get_or_add("fallen", {})[who] = w.time
	for man in men:
		if w.time < float(now.next.get(man, 0.0)):
			continue
		var at: Vector2 = w.at(man)
		var target := ""
		var hits: float = d.hits
		var pause: Array = d.every
		for foe in w.foes_near(at, d.reach):
			if not w.wall_between(at, w.at(foe)) and (target == "" or at.distance_to(w.at(foe)) < at.distance_to(w.at(target))):
				target = foe
		if target == "" and now.is == "warned" and stance(id) == "hostile" and w.time - now.since > 4.0 and not now.has("talk"):
			var near: Array = now.get("sees", []).filter(func(who): return w.is_up(who) and not cloths.has(who) and w.at(who).distance_to(_middle(id)) < d.calls_at and not _goes_away(id, who) and w.time - float(now.get("fallen", {}).get(who, -INF)) > w.lv("mercy"))
			var others: Array = near.filter(func(who): return w.side(who) != posts[id].side)
			target = _nearest(others if not others.is_empty() else near, at)
		if target == "" and other != "" and not now.has("truce") and not now.get("held", false):
			target = _nearest(_alive(other), at)
			# They have been at it for a day. A fight never ends by itself, and never before a player has seen it.
			hits = d.fight_hits if _alive(other).size() > int(posts[other].get("left", d.left)) else 0.0
			pause = d.fight_every
			if target != "" and at.distance_to(w.at(target)) > d.fight_reach:
				target = ""
		now.next[man] = w.time + lerpf(pause[0], pause[1], w.roll())
		if target != "":
			w.noise(at, d.loud, "shot", man)
			w.tell("post_shoots", {"post": id, "man": man, "at": target})
			var does: bool = w.roll() < hits
			w.shows(man, target, w.at(target), does)
			if does:
				w.harm(target, 45.0 if w.is_foe(target) else d.damage * (w.lv("posts") if target in party else 1.0), man)


func _brings_others(id: String) -> bool:
	return posts[id].get("lines", {}).has("others") and m[id].sees.any(func(who): return w.side(who) != posts[id].side and w.side(who) != "west")


func _goes_away(id: String, who: String) -> bool:
	return w.pace(who) > 0.5 and absf(angle_difference(w.heading(who), (w.at(who) - _middle(id)).angle())) < 1.2


func _alive(id: String) -> Array:
	return posts[id].men.filter(func(man): return w.is_up(man) and not w.is_foe(man))


func _middle(id: String) -> Vector2:
	return Vector2(posts[id].at[0], posts[id].at[1])


func _nearest(all: Array, to: Vector2) -> String:
	var best := ""
	for who in all:
		if best == "" or w.at(who).distance_squared_to(to) < w.at(best).distance_squared_to(to):
			best = who
	return best


func _say(id: String, about: String, who := "") -> void:
	var line = posts[id].get("lines", {}).get(about, [])
	if line is String:  # a whole talk of the scene
		w.tell("talk", {"talk": line, "post": id})
		return
	if line.is_empty():
		return
	var men := _alive(id)
	var speaker: String = who if who != "" else (men[0] if not men.is_empty() else "")
	if speaker != "":
		w.say(speaker, str(line[0]), str(line[1]), "shout")


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m, "cloths": cloths}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	cloths = all.cloths
	return true
