extends RefCounted
## How a camp receives whoever comes, by the people it can see with them. Each player's group is judged by itself: the player
## and those who go with them. Whoever waits out of sight doesn't exist. Never dice: the same group always gets the same answer,
## and what one does moves it.
##   0  open      come in, trade, work
##   1  wary      its own kind may come in, the others wait outside
##   2  on edge   weapons up, one warning, then they fire at whoever comes closer. Townspeople shut their doors instead
## Whoever of `men` is one of the soldiers who live by themselves (rules/soldiers.gd) raises his weapon in earnest. For whoever comes
## closer after the warning they all become enemies, of every player, and stay it.
## One step better, each once: somebody speaks to them in their language, or a white cloth is up. Help and losses are
## remembered by the whole army. A loss that a group's player caused never goes back to open.
## Knows no window and no game. `w` answers as rules/crew_world.gd does.

const WAVES := 4.0  ## seconds in which somebody who is welcome is waved in
const WORDS := ["open", "wary", "on_edge"]

var w
var d := {}  ## data/camps.json, `rules`
var camps := {}  ## of the scene: id -> {at, men, lines, trader, ...}, with what data/camps.json says about it
var cloths := {}  ## the same list as posts.gd has: hero -> since when a white cloth is up
var lead := Callable()  ## (hero) -> those who go with that player
var m := {}  ## {"camps": {id: fresh_camp()}, "armies": {army: {"help": n, "lost": {hero: true}}}}


func setup(world, data: Dictionary, scene: Dictionary) -> void:
	w = world
	d = data.rules
	for id in scene:
		if scene[id] is Dictionary:
			camps[id] = data.camps.get(scene[id].get("as", id), {}).merged(scene[id], true)
	m = {"camps": {}, "armies": {}}
	for id in camps:
		m.camps[id] = fresh_camp()
		m.armies.get_or_add(army(id), {"help": 0, "lost": {}})


static func fresh_camp() -> Dictionary:
	return {"groups": {}, "looks": 0.0, "next": {}, "fell": false, "hit": {}}


## What a camp knows of one player's group. `is`: "", "calls" or "warned".
static func fresh() -> Dictionary:
	return {"is": "", "step": 0, "why": "", "sees": [], "since": 0.0, "nearest": 0.0, "seen_last": -1.0, "spoke": false, "listens": 0.0, "pushed": false, "known": false, "fallen": {}}


func army(id: String) -> String:
	return camps[id].get("army", "none")


# ---------------------------------------------------------------- judging

## What these people (each {side, armed}) get to hear at a camp: {step, why}. `better`: so many steps for what they do.
## `help` and `lost`: what the camp's army remembers of them.
static func judge(camp: Dictionary, rules: Dictionary, group: Array, better := 0, help := 0, lost := false) -> Dictionary:
	var is_of: String = camp.get("army", "none")
	var count := {"west": 0, "ru": 0, "town": 0}
	var with_arms := 0
	for one in group:
		count[one.side if count.has(one.side) else "town"] += 1
		with_arms += 1 if one.armed else 0
	var step := 0
	var why := "own"
	match camp.get("first", "table"):
		"open":
			why = "everybody"
		"on_edge":
			step = 2
			why = "nobody"
		"reversed":
			if count.town == 0 and maxi(count.west, count.ru) == group.size() and group.size() >= int(rules.line):
				step = 1
				why = "in_line"
			else:
				why = "everybody"
		_:
			if is_of in ["west", "ru"]:
				var others: int = count.ru if is_of == "west" else count.west
				if others * 2 >= group.size() and others > 0:
					step = 2
					why = "half_others"
				elif others > 0:
					step = 1
					why = "some_others"
			elif is_of == "town":
				if with_arms >= int(rules.many):
					step = 2
					why = "many_armed"
				elif with_arms > int(rules.few):
					step = 1
					why = "some_armed"
				else:
					why = "few"
	var shift := int(camp.get("shift", 0))
	if shift > 0 and step < 2 and why != "everybody":
		step += shift
		why = "own_story" if why == "own" else why
	if help >= int(rules.help_counts) and step > 0:
		step -= 1
		why = "helped" if step == 0 else why
	if better > 0 and step > 0:
		step -= better
		why = "you_spoke" if step <= 0 else why
	step = clampi(step, 0, 2)
	if lost and step == 0:
		step = 1
		why = "lost"
	return {"step": step, "why": why}


func _faces(who: Array) -> Array:
	return who.map(func(id): return {"side": w.faction(id), "armed": w.faction(id) != "town"})


func _judged(id: String, hero: String, who: Array, now: Dictionary) -> Dictionary:
	var better := (1 if now.get("spoke", false) else 0) + (1 if who.any(func(o): return cloths.has(o)) else 0)
	var past: Dictionary = m.armies[army(id)]
	var out := judge(camps[id], d, _faces(who), better, int(past.help), past.lost.has(hero))
	if now.get("pushed", false) and out.step < 2:
		return {"step": out.step + 1, "why": "came_closer"}
	if m.camps[id].hit.has(hero) or is_against(id):
		return {"step": 2, "why": "hit"}
	return out


func _of(id: String, hero: String) -> Dictionary:
	return m.camps[id].groups.get_or_add(hero, fresh())


## A player, and those who go with them.
func group(hero: String) -> Array:
	return ([hero] + (lead.call(hero) if lead.is_valid() else [])).filter(func(who): return w.is_up(who))


## Whether a player gets something there (trading, work): "" or why not.
func why_shut(id: String, hero: String) -> String:
	var g := _of_known(id, hero)
	return "on_edge" if not alive(id).is_empty() and g.step == 2 and g.get("is", "") != "" else ""


## The camp in which somebody lives, or "".
func home_of(man: String) -> String:
	for id in camps:
		if man in camps[id].men:
			return id
	return ""


# ---------------------------------------------------------------- what happens

func tick(dt: float) -> void:
	for id in camps:
		var now: Dictionary = m.camps[id]
		var men := alive(id)
		if men.is_empty():
			if not now.fell:
				_remember_losses(id)
				now.fell = true
				now.groups = {}
				w.tell("camp_fell", {"camp": id})
			continue
		if w.time >= now.looks:
			now.looks = w.time + 0.4
			_look_round(id, men)
		_shoot(id, men, dt)


func _look_round(id: String, men: Array) -> void:
	_remember_losses(id)
	var middle := middle_of(id)
	var heroes: Array = w.heroes()
	for hero in m.camps[id].groups.keys():
		if hero not in heroes:
			m.camps[id].groups.erase(hero)
	var up := {}
	for hero in heroes:
		var all := group(hero)
		var near: Array = all.filter(func(who): return w.at(who).distance_to(middle) <= float(d.sees))
		var known: bool = _of_known(id, hero).get("known", false)
		if not known and w.at(hero).distance_to(middle) <= float(d.afar) and not w.wall_between(w.at(hero), middle):
			_of(id, hero).known = true
		if near.is_empty() and not m.camps[id].groups.has(hero):
			continue
		var sees := near.filter(func(who): return _is_seen(who, men))
		# at night only one of them carries the light: whoever walks beside somebody who is seen is seen, too
		for who in near:
			if who not in sees and sees.any(func(o): return w.at(o).distance_to(w.at(who)) < 7.0) and not w.wall_between(middle, w.at(who)):
				sees.append(who)
		var g := _of(id, hero)
		g.sees = sees
		if sees.is_empty():
			if g.is != "" and w.time - g.seen_last > float(d.forgets):
				m.camps[id].groups[hero] = fresh()
				m.camps[id].groups[hero].known = true
			continue
		g.seen_last = w.time
		var judged := _judged(id, hero, sees, g)
		var was: int = g.step
		g.step = judged.step
		g.why = judged.why
		if g.is != "" and was != g.step:
			w.tell("camp", {"camp": id, "to": hero, "is": WORDS[g.step], "why": g.why})
			if g.step < was:
				g.is = "calls"
				g.since = w.time
				g.nearest = INF
				if g.step == 0:
					_say(id, "open")
		_meet(id, hero, g, middle)
		if g.is != "" and (g.step > 0 or w.time - g.since < WAVES):
			up[hero] = w.at(_nearest(sees, middle))
	if not up.is_empty():
		for man in men:
			var at: Vector2 = up.values()[0]
			w.turn(man, (at - w.at(man)).angle(), 0.4)
	var at_whom := Vector2.INF
	for g in m.camps[id].groups.values():
		if at_whom == Vector2.INF and g.is != "" and g.step == 2 and shoots(id) and not g.sees.is_empty() and w.time - g.seen_last < 3.0:
			at_whom = w.at(_nearest(g.sees, middle))
	for man in men:
		if _is_soldier(man):
			w.aims(man, at_whom)
			continue
		w.pose(man, _sign(id, man, men))


## What one of them shows with arms and weapon, so that a player sees what comes next before it does. The nearest speaks for
## all: palm out at the call, in with a wave if it's open. After the warning every weapon is up, and down again once it's over.
func _sign(id: String, man: String, men: Array) -> String:
	var g := {}
	for one in m.camps[id].groups.values():
		if one.is != "" and not one.sees.is_empty() and w.time - one.seen_last < 3.0 and (g.is_empty() or one.step > g.step or one.step == g.step and one.is == "warned"):
			g = one
	if g.is_empty():
		return ""
	var first: bool = man == _nearest(men, w.at(_nearest(g.sees, middle_of(id))))
	if g.step == 2 and shoots(id) and g.is == "warned":
		return "warn"
	if first and g.step > 0:
		return "halt" if g.is == "calls" and shoots(id) else "wave_off"
	if w.acting(man) in ["warn", "lower"]:
		return "lower"
	return "beckon" if first and g.step == 0 and w.time - g.since < WAVES else ""


func _is_seen(who: String, men: Array) -> bool:
	return men.any(func(man): return w.sees(man, w.look(man), who, float(d.sees), 360.0))


func _meet(id: String, hero: String, g: Dictionary, middle: Vector2) -> void:
	var nearest := _nearest(g.sees, middle)
	var far: float = w.at(nearest).distance_to(middle)
	if g.is == "":
		if far <= float(d.calls_at):
			g.is = "calls"
			g.known = true
			g.since = w.time
			g.nearest = far
			_say(id, WORDS[g.step])
			w.tell("camp", {"camp": id, "to": hero, "is": WORDS[g.step], "why": g.why})
		return
	_listen(id, hero, g, middle)
	if g.step == 0:
		return
	if g.nearest == INF:
		g.nearest = far
	if g.step == 1:
		# its own kind may come in. Of the others nobody, and into a house of townspeople only a few
		var out := unwelcome(id, g.sees).filter(func(who): return w.at(who).distance_to(middle) < float(d.too_close))
		if out.is_empty():
			if g.is == "warned":
				g.is = "calls"
			g.since = maxf(g.since, w.time - float(d.waits) + 2.0)
		elif g.is == "calls" and w.time - g.since > float(d.waits):
			g.is = "warned"
			g.since = w.time
			_say(id, "others")
			w.tell("camp_warns", {"camp": id, "to": hero, "shot": false})
		elif g.is == "warned" and w.time - g.since > float(d.waits):
			g.pushed = true
		return
	if g.is == "calls" and w.time - g.since > float(d.waits) and (far < g.nearest - 3.0 or far < float(d.too_close)):
		g.is = "warned"
		g.since = w.time
		g.nearest = far
		_say(id, "warning")
		if shoots(id):
			var men := alive(id)
			w.noise(w.at(men[0]), float(d.loud), "shot", men[0])
			w.shows(men[0], nearest, w.at(nearest) + (middle - w.at(nearest)).normalized() * 2.5, true)		# into the snow before their feet
		w.tell("camp_warns", {"camp": id, "to": hero, "shot": shoots(id)})


## Who of these would have to wait outside a camp that is wary.
func unwelcome(id: String, who: Array) -> Array:
	match army(id):
		"west", "ru":
			return who.filter(func(o): return w.faction(o) not in [army(id), "town"])
		"town":
			return who.filter(func(o): return w.faction(o) != "town").slice(int(d.few))
	return []


## Whoever speaks their language and stands there quietly for a moment is heard, also if the player sent them ahead alone.
func _listen(id: String, hero: String, g: Dictionary, middle: Vector2) -> void:
	if g.spoke or g.step == 0:
		return
	var by := speaker(id, g.sees.filter(func(who): return w.at(who).distance_to(middle) <= float(d.talks_at)))
	if by == "" or w.pace(by) > 0.4 or g.sees.any(func(who): return w.at(who).distance_to(middle) < g.nearest - 4.0 and w.pace(who) > 1.0):
		g.listens = 0.0
		return
	if g.listens == 0.0:
		g.listens = w.time
		w.tell("camp_listens", {"camp": id, "to": hero, "who": by})
	elif w.time - g.listens > float(d.talks_after):
		g.spoke = true
		w.tell("camp_heard", {"camp": id, "to": hero, "who": by})


## Who could speak for a group there. Players and Western soldiers speak to Western ones, the rest talk Russian.
func speaker(id: String, who: Array) -> String:
	for o in who:
		if army(id) in ["both", "none"] or (w.faction(o) == "west") == (army(id) == "west"):
			return o
	return ""


## The infected first. Then whoever comes closer after the warning. Never somebody who goes away, holds a white cloth, or has
## only just got up again.
func _shoot(id: String, men: Array, _dt: float) -> void:
	var now: Dictionary = m.camps[id]
	if not shoots(id):
		return
	var middle := middle_of(id)
	for hero in now.groups:
		for who in now.groups[hero].sees:
			if not w.is_up(who):
				now.groups[hero].fallen[who] = w.time
	var soldiers := men.filter(_is_soldier)
	if not soldiers.is_empty() and not is_against(id) and not soldiers.any(func(man): return w.is_turning(man)):
		for hero in now.groups:
			var near := _too_near(now.groups[hero], middle)
			if not near.is_empty() and w.turn_against(soldiers):
				now.hit[hero] = true
				w.tell("camp_shoots", {"camp": id, "man": soldiers[0], "at": _nearest(near, middle)})
				w.tell("camp_turns", {"camp": id, "to": hero})
				break
	for man in men:
		if w.time < float(now.next.get(man, 0.0)) or _is_soldier(man) and (is_against(id) or w.is_turning(man)):
			continue
		var at: Vector2 = w.at(man)
		var target := ""
		for foe in (w.foes_near(at, float(d.reach)) if not _is_soldier(man) else []):
			if not w.wall_between(at, w.at(foe)) and (target == "" or at.distance_to(w.at(foe)) < at.distance_to(w.at(target))):
				target = foe
		if target == "":
			for hero in now.groups:
				var near := _too_near(now.groups[hero], middle)
				if not near.is_empty():
					target = _nearest(near, at)
		now.next[man] = w.time + lerpf(d.every[0], d.every[1], w.roll())
		if target == "":
			continue
		w.noise(at, float(d.loud), "shot", man)
		w.tell("camp_shoots", {"camp": id, "man": man, "at": target})
		var does: bool = w.roll() < float(d.hits)
		w.shows(man, target, w.at(target), does)
		if does:
			w.harm(target, 45.0 if w.is_foe(target) else float(d.damage) * float(w.lv("posts")), man)


## Those of a group who came closer all the same.
func _too_near(g: Dictionary, middle: Vector2) -> Array:
	if g.is != "warned" or g.step != 2 or w.time - g.since <= float(d.aims):
		return []
	var line := maxf(g.nearest - 2.0, float(d.too_close))
	return g.sees.filter(func(who): return w.is_up(who) and not cloths.has(who) and not _goes_away(middle, who) and w.at(who).distance_to(middle) < line and w.time - float(g.fallen.get(who, -INF)) > float(w.lv("mercy")))


func _is_soldier(man: String) -> bool:
	return w.has_method("is_soldier") and w.is_soldier(man)


## Whether its soldiers have become the players' enemies.
func is_against(id: String) -> bool:
	return camps[id].men.any(func(man): return _is_soldier(man) and w.is_against(man))


## Who died after that is a loss which the one who made them enemies has caused.
func _remember_losses(id: String) -> void:
	if camps[id].men.any(func(man): return _is_soldier(man) and w.is_against(man) and not w.is_up(man)):
		m.armies[army(id)].lost.merge(m.camps[id].hit)


func shoots(id: String) -> bool:
	return camps[id].get("shoots", army(id) != "town")


func _goes_away(middle: Vector2, who: String) -> bool:
	return w.pace(who) > 0.5 and absf(angle_difference(w.heading(who), (w.at(who) - middle).angle())) < 1.2


## Somebody of theirs was hit by a player or by one of theirs. The camp never forgets who it was, and the army neither.
func struck(man: String, hero: String) -> void:
	var id := home_of(man)
	if id == "":
		return
	m.camps[id].hit[hero] = true
	m.armies[army(id)].lost[hero] = true


## Something good was done for an army: an infected one shot before a camp's eyes, or more by the scene's course.
func helped(is_of: String, much := 1) -> void:
	if m.armies.has(is_of):
		m.armies[is_of].help = mini(int(m.armies[is_of].help) + much, 1000)


## An infected one fell to a player's group near a camp that sees them.
func foe_fell(at: Vector2, by: String) -> void:
	for id in camps:
		if middle_of(id).distance_to(at) < float(d.reach) and m.camps[id].groups.values().any(func(g): return by in g.sees):
			helped(army(id))


func alive(id: String) -> Array:
	return camps[id].men.filter(func(man): return w.is_up(man))


func middle_of(id: String) -> Vector2:
	return Vector2(camps[id].at[0], camps[id].at[1])


func _nearest(all: Array, to: Vector2) -> String:
	var best := ""
	for who in all:
		if best == "" or w.at(who).distance_squared_to(to) < w.at(best).distance_squared_to(to):
			best = who
	return best


## A line of the scene: "lines": {open, wary, others, on_edge, warning: [what, what it means]}.
func _say(id: String, about: String) -> void:
	var line: Array = camps[id].get("lines", {}).get(about, [])
	if not line.is_empty():
		w.say(alive(id)[0], str(line[0]), str(line[1]) if line.size() > 1 else "", "shout")


# ---------------------------------------------------------------- what a player sees of it

## The white cloth, if somebody near could be calmed by it.
func offers(hero: String) -> Array:
	if not w.is_up(hero) or cloths.has(hero) or not w.carries(hero, "white_cloth"):
		return []
	return [{"do": "raise"}] if camps.keys().any(func(id): return _of_known(id, hero).step > 0 and not alive(id).is_empty() and w.at(hero).distance_to(middle_of(id)) < float(d.sees) + 10.0) else []


func _of_known(id: String, hero: String) -> Dictionary:
	return m.camps[id].groups.get(hero, {"step": 0})


## [{id, name, at, is, why, would, would_why, afar, speaker}]: every camp that this player sees from afar or has met. `is`: "" until it
## has seen them. `would`: what the whole group near the player would get if it walked in now, so that nobody is surprised.
func seen(hero: String) -> Array:
	var out := []
	if not w.is_there(hero):
		return out
	for id in camps:
		if alive(id).is_empty():
			continue
		var middle := middle_of(id)
		var far: float = w.at(hero).distance_to(middle)
		if far > float(d.afar):
			continue
		var g: Dictionary = m.camps[id].groups.get(hero, {})
		if not g.get("known", false):
			continue
		var with: Array = group(hero).filter(func(who): return w.at(who).distance_to(w.at(hero)) <= float(d.together))
		var would := _judged(id, hero, with, g) if not with.is_empty() else {"step": g.step, "why": g.why}
		var one := {"id": id, "name": camps[id].get("name", id), "at": [middle.x, middle.y], "is": WORDS[g.step] if g.is != "" else "", "why": g.why if g.is != "" else "",
			"would": WORDS[would.step], "would_why": would.why, "warned": g.is == "warned", "afar": camps[id].get("afar", ""), "shoots": shoots(id)}
		if would.step > 0 and not g.spoke:
			var by := speaker(id, with)
			if by != "":
				one.speaker = by
		out.append(one)
	out.sort_custom(func(a, b): return w.at(hero).distance_squared_to(Vector2(a.at[0], a.at[1])) < w.at(hero).distance_squared_to(Vector2(b.at[0], b.at[1])))
	return out.slice(0, 2)


# ---------------------------------------------------------------- saving

## "" if a save can go on with this.
func wrong(from) -> String:
	if not from is Dictionary or not from.get("camps") is Dictionary or not from.get("armies") is Dictionary or from.camps.keys().any(func(id): return not m.camps.has(id)):
		return "camps that nobody knows"
	for id in m.camps:
		var one = from.camps.get(id)
		if not one is Dictionary or not one.get("groups") is Dictionary or not one.get("next") is Dictionary or not one.get("hit") is Dictionary or not one.get("fell") is bool or not (one.get("looks") is float or one.get("looks") is int):
			return "a camp in no shape"
		for g in one.groups.values():
			if not g is Dictionary or fresh().keys().any(func(k): return not g.has(k) or typeof(g[k]) != typeof(fresh()[k]) and not (g[k] is int and fresh()[k] is float) and not (g[k] is float and fresh()[k] is int)):
				return "a camp that thinks nothing sensible"
			if not g["is"] in ["", "calls", "warned"] or g.step < 0 or g.step > 2 or not g.sees.all(func(who): return who is String):
				return "a camp that thinks nothing sensible"
	for a in m.armies:
		var one = from.armies.get(a)
		if not one is Dictionary or not (one.get("help") is int or one.get("help") is float) or not one.get("lost") is Dictionary:
			return "an army that remembers nothing sensible"
	return ""
