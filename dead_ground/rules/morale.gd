extends RefCounted
## The mood of everybody who goes with one player, as one word, and what comes of a bad one: a Western and a Russian one who go
## for each other with their fists. Loyalty (loyalty.gd) is what one of them thinks of the player, this is how all of them are.
## A fight has words first. Whoever steps between them ends it, at any time. Nobody uses a weapon, nobody falls, and it stops by
## itself. It never begins while danger is near, and danger ends it.
## Knows no window and no game. `w` is the world as rules/crew_world.gd answers.
##   taken(man) -> bool       he is in it: he hears no order and walks nowhere else (hired.gd asks)
##   feels(hero, what, about) something has happened to this player's people
##   step_in(hero, man)       this player goes between them, and stays as long as it takes
##   send(man, other)         one of the others goes between them
##   begin(west, ru, hero)    for a scene that wants one

const REASONS := 5
const EVERY := 0.5  ## s between two looks at the mood
const LOW := 40.0  ## loyalty under which somebody is quicker with his fists

var w
var hiring  ## hiring.gd
var hired  ## hired.gd
var loyalty  ## loyalty.gd
var barks
var data := {}  ## data/morale.json
var lines := {}  ## data/quarrels.json
var tense := Callable()  ## (hero) -> bool: is something else going on, such as a camp that takes aim?
var by_stove := Callable()  ## (id, metres) -> bool
## squads: player -> _fresh(). fights: number -> _fight(). steps: player -> number of the fight they step into.
## fought: "west ru" -> {"at": when, "made_up": bool}. later: what two of them say when it is over.
var m := {"squads": {}, "fights": {}, "steps": {}, "fought": {}, "later": [], "next": 0}


func setup(world, hired_, loyalty_, data_: Dictionary, lines_: Dictionary) -> void:
	w = world
	hired = hired_
	hiring = hired_.hiring
	barks = hired_.barks
	loyalty = loyalty_
	data = data_
	lines = lines_


func _fresh() -> Dictionary:
	return {"is": float(data.begins), "band": "good", "why": [], "last": {}, "happened": {}, "fallen": "", "ate": w.time, "slept": w.time, "warm": 0.0, "quiet": 0.0,
		"fight": -INF}


func _fight(west: String, ru: String, hero: String, after: String) -> Dictionary:
	return {"west": west, "ru": ru, "hero": hero, "after": after, "step": "words", "since": w.time, "line": 0, "next": w.time + 1.2, "harm": {west: 0.0, ru: 0.0}, "apart": 0.0,
		"helper": "", "loud": 0.0}


func of(hero: String) -> Dictionary:
	if not m.squads.has(hero):
		m.squads[hero] = _fresh()
	return m.squads[hero]


func band_of(is_now: float) -> String:
	for name in data.bands:		# the highest first
		if is_now >= float(data.bands[name]):
			return name
	return "blows"


func feels(hero: String, what: String, about := "") -> void:
	if not data.felt.has(what) or hiring.men_of(hero).is_empty() and not m.squads.has(hero):
		return
	var one: Dictionary = data.felt[what]
	var now := of(hero)
	if float(one.rest) > 0.0 and w.time < float(now.last.get(what, -INF)) + float(one.rest):
		return
	now.last[what] = w.time
	if one.has("after"):
		now.happened[one.after] = w.time
	if what == "left_behind":
		now.fallen = about
	var was: float = now.is
	now.is = clampf(was + float(one.by), 0.0, 100.0)
	if now.is == was:
		return
	var more: float = now.is - was
	for r in now.why:
		if r.what == what and r.who == about:
			more += r.more
			now.why.erase(r)
			break
	now.why.push_front({"what": what, "more": snappedf(more, 0.1), "who": about})
	now.why = now.why.slice(0, REASONS)


## They have eaten together.
func fed(hero: String) -> void:
	of(hero).ate = w.time
	feels(hero, "fed")


func rested(hero: String) -> void:
	of(hero).slept = w.time
	feels(hero, "rested")
	for man in hiring.men_of(hero):
		if hired.m.has(man):
			hired.m[man].erase("bruised")


func tick(dt: float) -> void:
	for id in m.fights.keys():
		_go_on(id, m.fights[id], dt)
	_later()
	if fmod(w.time, EVERY) >= dt:
		return
	for hero in w.heroes():
		if not _up(hero).is_empty():
			_look_at(hero, of(hero))


## Who goes with this player and is on their feet.
func _up(hero: String) -> Array:
	return hiring.men_of(hero).filter(func(id): return hired.m.has(id) and hired.m[id].is == "up")


func _look_at(hero: String, now: Dictionary) -> void:
	for x in [["hungry", "ate", data.hungry_after], ["long_awake", "slept", data.awake_after]]:
		var last: float = maxf(float(now[x[1]]) + float(x[2]), float(now.last.get(x[0], -INF)) + float(data.each))
		if w.time >= last:
			feels(hero, x[0])
	var up := _up(hero)
	if up.filter(func(id): return int(hired.m[id].rounds) <= int(hired.kind(id).rounds) * float(data.low_rounds)).size() * 3 >= up.size():
		feels(hero, "no_rounds")
	var calm: bool = not w.alarmed()
	now.warm = now.warm + EVERY if calm and by_stove.is_valid() and by_stove.call(hero, float(data.warm_near)) else 0.0
	if now.warm >= float(data.warm_for):
		now.warm = 0.0
		if w.time - float(now.slept) > float(data.felt.rested.rest):
			rested(hero)
			w.tell("rested", {"to": hero, "who": up})
	var band := band_of(now.is)
	if band != now.band:
		var order: Array = data.bands.keys()
		w.tell("mood", {"to": hero, "is": band, "worse": order.find(band) > order.find(now.band)})
		now.band = band
	_dice(hero, now, up)


## Real dice, once for each quiet stretch, and only with both sides there.
func _dice(hero: String, now: Dictionary, up: Array) -> void:
	var chance := float(data.fight.get(band_of(now.is), 0.0))
	if chance <= 0.0 or w.time < float(now.fight) + float(data.fight.again) or not _is_quiet(hero):
		return
	var two := _pair(hero, up)
	if two.is_empty():
		return
	now.quiet += EVERY
	if now.quiet < float(data.fight.every):
		return
	now.quiet = 0.0
	if two.any(func(id): return float(loyalty.of(id).is) < LOW):
		chance *= float(data.fight.doubtful)
	if w.roll() < chance:
		begin(two[0], two[1], hero)


func _is_quiet(hero: String) -> bool:
	return w.is_up(hero) and not w.alarmed() and not w.danger(w.at(hero), float(data.fight.quiet_round)) and not (tense.is_valid() and tense.call(hero))


## A Western and a Russian one who stand near each other with nothing else to do, or []. Those who trust their player least come
## first. At a shared fire it can be somebody of another player's.
func _pair(hero: String, up: Array) -> Array:
	var others := up
	if by_stove.is_valid() and by_stove.call(hero, float(data.warm_near)):
		others = up + hiring.living().filter(func(id): return hiring.m.hired[id] != hero and by_stove.call(id, float(data.warm_near)))
	var best := []
	var least := INF
	for a in up:
		for b in others:
			if hiring.men[a].faction == hiring.men[b].faction or not hiring.men[a].faction in ["west", "ru"] or not hiring.men[b].faction in ["west", "ru"]:
				continue
			var two := [a, b] if hiring.men[a].faction == "west" else [b, a]
			var worth: float = loyalty.of(a).is + loyalty.of(b).is
			if worth < least and may(two[0]) and may(two[1]) and not m.fought.get(_key(two[0], two[1]), {}).get("made_up", false) and w.at(a).distance_to(w.at(b)) <= float(data.fight.near) \
					and w.can_reach(a, w.at(b)):
				best = two
				least = worth
	return best


func may(man: String) -> bool:
	return hired.m.has(man) and hired.m[man].is == "up" and hired.m[man].order in ["come", "hold"] and float(hired.m[man].health) >= float(data.fight.healthy) and not w.rides(man) and w.is_up(man) \
		and not taken(man)


func _key(west: String, ru: String) -> String:
	return west + " " + ru


func taken(man: String) -> bool:
	return fight_of(man) != ""


## The number of the fight somebody is in, or whom he was sent to part. "" if none.
func fight_of(man: String) -> String:
	for id in m.fights:
		if man in [m.fights[id].west, m.fights[id].ru, m.fights[id].helper]:
			return id
	return ""


## Whether he is one of the two, not the one who parts them.
func is_in_it(man: String) -> bool:
	return m.fights.values().any(func(f): return man in [f.west, f.ru])


func begin(west: String, ru: String, hero: String, after := "") -> bool:
	if not may(west) or not may(ru):
		return false
	m.next += 1
	var id := str(m.next)
	m.fights[id] = _fight(west, ru, hero, after if after != "" else _what_about(of(hero)))
	of(hero).fight = w.time
	of(hero).quiet = 0.0
	w.tell("quarrel", {"id": id, "west": west, "ru": ru, "to": hero, "is": "words"})
	return true


## What they get at each other about: the last thing that really happened. The road is long, so there is always that.
func _what_about(now: Dictionary) -> String:
	var best := "long_without_sleep"
	var last := -INF
	for what in now.happened:
		if float(now.happened[what]) > last and w.time - float(now.happened[what]) < float(data.fight.remembers) and (what != "recruit_left_behind" or now.fallen != "") \
				and lines.before.any(func(x): return x.after == what):
			best = what
			last = now.happened[what]
	return best


func _said(f: Dictionary) -> Array:
	for x in lines.before:
		if x.after == f.after:
			return x.lines
	return lines.before[-1].lines


func _go_on(id: String, f: Dictionary, dt: float) -> void:
	var a: String = f.west
	var b: String = f.ru
	for man in [a, b]:
		if not w.is_there(man) or not w.is_up(man) or not hired.m.has(man) or hired.m[man].is != "up" or w.rides(man):
			_end(id, f, "stopped")
			return
	var at: Vector2 = (w.at(a) + w.at(b)) / 2.0
	if w.foes_near(at, float(data.fight.quiet_round)).any(w.is_after):
		_end(id, f, "danger")
		return
	var far: float = w.at(a).distance_to(w.at(b))
	for two in [[a, b], [b, a]]:		# they walk up to each other
		if far > 1.1:
			w.walk(two[0], at, 1.5)
		else:
			w.stop(two[0])
			w.turn(two[0], (w.at(two[1]) - w.at(two[0])).angle(), dt)
	if _is_parted(id, f, at, dt):
		return
	if far <= 1.6:		# the fists come up again before each blow, or he strains against whoever holds him
		var ready := "talk" if f.step == "words" else "held" if float(f.apart) > 0.0 else "guard"
		if f.step == "words" or w.time > float(f.next) - 0.3:
			for man in [a, b]:
				if w.acting(man) != ready:
					w.does(man, ready)
	if f.step == "words":
		var all := _said(f)
		if w.time >= float(f.next):
			if f.line < all.size():
				if far < 7.0:
					_say(a if all[f.line][0] == "west" else b, all[f.line], f)
					f.line += 1
					f.next = w.time + float(data.fight.line)
			elif far <= 1.4:
				f.step = "fists"
				f.since = w.time
				f.next = w.time + 0.3		# the fists come up first
				w.tell("quarrel", {"id": id, "west": a, "ru": b, "to": f.hero, "is": "fists"})
		if w.time - float(f.since) > float(data.fight.gives_up):
			_end(id, f, "stopped")		# no way to each other
		return
	if w.time - float(f.since) >= float(data.fight.lasts):
		_end(id, f, "left")
		return
	if w.time >= float(f.loud):
		f.loud = w.time + 4.0
		w.noise(at, float(data.fight.loud), "voice", a)
	if w.time >= float(f.next) and far <= 1.6:
		f.next = w.time + float(data.fight.blow) * (0.8 + 0.4 * w.roll())
		if w.roll() < 0.25:
			w.does(a, "struggle", 1.0)
			w.does(b, "struggle", 1.0)
		else:
			var two := [a, b] if w.roll() < 0.5 else [b, a]
			w.does(two[0], "punch", 0.6)
			w.does(two[1], "reel", 0.6)
			w.noise(at, 6.0, "blow", two[0])
			_hurts(two[1], f)


## Fists. Never more than a third of what somebody can bear, and nobody goes down from it.
func _hurts(man: String, f: Dictionary) -> void:
	var one: Dictionary = hired.m[man]
	var harm: float = minf(lerpf(float(data.fight.harm[0]), float(data.fight.harm[1]), w.roll()), float(data.fight.most_harm) - float(f.harm[man]))
	harm = clampf(harm, 0.0, maxf(0.0, float(one.health) - float(data.fight.never_below)))
	one.health -= harm
	one.bruised = true
	f.harm[man] += harm


func _say(who: String, line: Array, f: Dictionary) -> void:
	var fallen: String = w.name_of(of(f.hero).fallen) if of(f.hero).fallen != "" else ""
	barks.m.free_at = w.time + 3.0
	w.say(who, str(line[1]).format({"fallen": fallen}), str(line[2]).format({"fallen": fallen}), "say")


# ---------------------------------------------------------------- between them

func step_in(hero: String, man: String) -> bool:
	var id := fight_of(man)
	if id == "" or not w.is_up(hero):
		return false
	m.steps[hero] = id
	w.stop(hero)
	return true


## One of the others goes there. It takes him longer.
func send(man: String, other: String) -> bool:
	var id := fight_of(other)
	if id == "" or not may(man) or m.fights[id].helper != "":
		return false
	m.fights[id].helper = man
	return true


## How far somebody has got with parting them, 0 to 1, or -1.
func share(hero: String) -> float:
	var f = m.fights.get(m.steps.get(hero, ""))
	return -1.0 if f == null else clampf(float(f.apart) / _needs(f), 0.0, 1.0)


func _needs(f: Dictionary) -> float:
	return float(data.fight.words_apart if f.step == "words" else data.fight.apart)


## A player's hands go down again, or they would stand there with their arms out until they walk.
func _lets_go(hero: String) -> void:
	m.steps.erase(hero)
	if w.acting(hero) == "part":
		w.does(hero, "stand")


func _is_parted(id: String, f: Dictionary, at: Vector2, dt: float) -> bool:
	var hands := 0.0
	var by := ""
	for hero in m.steps.keys():
		if m.steps[hero] != id:
			if not m.fights.has(m.steps[hero]):
				_lets_go(hero)
			continue
		if not w.is_up(hero) or w.at(hero).distance_to(at) > float(data.fight.reach) + 0.6 or w.pace(hero) > 0.6:
			_lets_go(hero)
			continue
		hands += 1.0
		by = hero
		w.does(hero, "part")
	if f.helper != "":
		if not hired.m.has(f.helper) or hired.m[f.helper].is != "up" or not w.is_up(f.helper):
			f.helper = ""
		elif w.at(f.helper).distance_to(at) > 1.9:
			w.walk(f.helper, at, float(hired.kind(f.helper).runs))
		else:
			w.stop(f.helper)
			w.turn(f.helper, (at - w.at(f.helper)).angle(), dt)
			hands += float(data.fight.helper)
			w.does(f.helper, "part")
	f.apart = maxf(0.0, float(f.apart) + dt * (hands if hands > 0.0 else -1.0))
	if hands <= 0.0 or f.apart < _needs(f):
		return false
	_end(id, f, "parted", by)
	return true


## how: "parted", "left" (nobody came), "danger" or "stopped"
func _end(id: String, f: Dictionary, how: String, by := "") -> void:
	m.fights.erase(id)
	for hero in m.steps.keys():
		if m.steps[hero] == id:
			_lets_go(hero)
	var blows: bool = f.step == "fists"
	for man in [f.west, f.ru, f.helper]:
		if man != "" and hired.m.has(man) and hired.m[man].is == "up" and w.is_there(man):
			w.stop(man)
			w.does(man, "stand")
			hired.m[man].at = w.at(man)
	var key := _key(f.west, f.ru)
	if blows:
		m.fought[key] = {"at": w.time, "made_up": m.fought.get(key, {}).get("made_up", false)}
	if how == "parted":
		if not blows or w.time - float(f.since) <= float(data.fight.at_once):
			feels(f.hero, "quarrel_ended")
		# whoever thinks more of their player lets go first
		var first: String = "west" if float(loyalty.of(f.west).is) >= float(loyalty.of(f.ru).is) else "ru"
		for line in lines.broken_up if blows else []:
			if line[0] == first:
				_say(f[first], line, f)
	elif how == "left":
		feels(f.hero, "quarrel_left")
		m.later.append({"at": w.time + 1.5, "west": f.west, "ru": f.ru, "lines": lines.ended_alone, "line": 0})
	if blows and how in ["parted", "left"]:
		var words: Array = lines.afterwards[int(w.roll() * lines.afterwards.size()) % lines.afterwards.size()]
		m.later.append({"at": w.time + float(data.fight.afterwards), "west": f.west, "ru": f.ru, "lines": words, "line": 0})
	w.tell("quarrel", {"id": id, "west": f.west, "ru": f.ru, "to": f.hero, "is": how, "by": by, "blows": blows})


## What two of them still say to each other, if they are near and nothing else is going on.
func _later() -> void:
	for x in m.later.duplicate():
		if w.time < float(x.at):
			continue
		if w.time > float(x.at) + 120.0 or [x.west, x.ru].any(func(id): return not hired.m.has(id) or hired.m[id].is != "up" or not w.is_there(id)) or x.line >= x.lines.size():
			m.later.erase(x)
		elif not w.alarmed() and not barks.is_busy() and w.at(x.west).distance_to(w.at(x.ru)) < 10.0:
			var line: Array = x.lines[x.line]
			barks.m.free_at = w.time + 3.0
			w.say(x.west if line[0] == "west" else x.ru, line[1], line[2], "say")
			x.line += 1
			x.at = w.time + 3.4


## One of them got up again, and whoever stands beside him has helped. Two who fought and did that don't fight again.
func saved(man: String) -> void:
	for key in m.fought:
		var two: PackedStringArray = key.split(" ")
		var other: String = two[1] if man == two[0] else two[0] if man == two[1] else ""
		if other != "" and hired.m.has(other) and hired.m[other].is == "up" and w.at(other).distance_to(w.at(man)) < 5.0:
			m.fought[key].made_up = true


## A player has left. Their people are somebody else's now.
func left(hero: String, host: String) -> void:
	m.steps.erase(hero)
	for f in m.fights.values():
		if f.hero == hero:
			of(host)
			f.hero = host
	m.squads.erase(hero)


## Somebody has gone for good.
func gone(man: String) -> void:
	for id in m.fights.keys():
		if man in [m.fights[id].west, m.fights[id].ru]:
			_end(id, m.fights[id], "stopped")


# ---------------------------------------------------------------- for the view

## {"is": the word, "why": [[what, who, more]]}, or {} without people.
func view(hero: String) -> Dictionary:
	if hiring.men_of(hero).is_empty():
		return {}
	var now := of(hero)
	return {"is": band_of(now.is), "why": now.why.map(func(x): return [x.what, w.name_of(x.who) if x.who != "" and w.is_there(x.who) else "", x.more])}


## The nearest quarrel that this player can hear, or {}: {"who": [ids], "names", "step", "at"}.
func heard(hero: String) -> Dictionary:
	var best := {}
	var least := 45.0
	for f in m.fights.values():
		var at: Vector2 = (w.at(f.west) + w.at(f.ru)) / 2.0
		if w.at(hero).distance_to(at) < least:
			least = w.at(hero).distance_to(at)
			best = {"who": [f.west, f.ru], "names": [w.name_of(f.west), w.name_of(f.ru)], "step": f.step, "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]}
	return best


# ---------------------------------------------------------------- saving

static func _is_number(x) -> bool:
	return x is float or x is int


## "" if a save can go on with this.
func wrong(from, men: Dictionary) -> String:
	var no := "a mood that makes no sense"
	if not from is Dictionary or m.keys().any(func(k): return not from.has(k) or typeof(from[k]) != typeof(m[k])):
		return no
	var pattern := _fresh()
	for s in from.squads.values():
		if not s is Dictionary or pattern.keys().any(func(k): return not s.has(k) or typeof(s[k]) != typeof(pattern[k]) and not (_is_number(s[k]) and _is_number(pattern[k]))):
			return no
		if not data.bands.has(s.band) or not (s.last.values() + s.happened.values()).all(_is_number) or s.fallen != "" and not hiring.men.has(s.fallen):
			return no
		if not s.why.all(func(r): return r is Dictionary and data.felt.has(r.get("what")) and _is_number(r.get("more")) and r.get("who") is String):
			return no
	var one := _fight("a", "b", "", "")
	for f in from.fights.values():
		if not f is Dictionary or one.keys().any(func(k): return not f.has(k) or typeof(f[k]) != typeof(one[k]) and not (_is_number(f[k]) and _is_number(one[k]))):
			return no
		if not f.step in ["words", "fists"] or f.line < 0 or not from.squads.has(f.hero) or [f.west, f.ru].any(func(x): return not men.has(x) or not _is_number(f.harm.get(x))) or f.helper != "" and not men.has(f.helper):
			return no
	if not from.steps.values().all(func(x): return x is String) or not from.fought.keys().all(func(k): return k is String and k.split(" ").size() == 2):
		return no
	if not from.fought.values().all(func(x): return x is Dictionary and _is_number(x.get("at")) and x.get("made_up") is bool):
		return no
	for x in from.later:
		if not x is Dictionary or not _is_number(x.get("at")) or not x.get("line") is int or x.line < 0 or not x.get("west") is String or not x.get("ru") is String or not x.get("lines") is Array:
			return no
		if not x.lines.all(func(l): return l is Array and l.size() == 3 and l.all(func(t): return t is String)):
			return no
	return ""
