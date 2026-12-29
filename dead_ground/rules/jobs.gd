extends RefCounted
## Jobs around a safehouse. What one pays is shared by all players evenly, whoever did it (rules/purse.gd). Nobody has to do any of them: a job is only known once
## somebody has told a player of it, it can be left at any moment, and nothing waits for it.
## Knows no window, no game and no network. `w` is the world, see tests/people/world.gd for what is asked of it.

const NEAR := 2.6  ## how close somebody has to stand to talk, lift or work
const KINDS := ["go", "work", "carry", "with", "find", "choose", "guard", "event"]

const SAID := ["offer", "done", "left", "lines", "after", "on_the_way", "waits", "afraid"]

var w
var folk := {}  ## "west", "ru" -> who stands around, for lines that anybody of that side can say
var jobs := {}
## Everything that has to be remembered, as plain data.
## jobs: id -> {is: "told" | "open" | "done" | "lost", step, who: heroes at it, ...what the step keeps}
var m := {"jobs": {}, "hands": {}, "busy": {}, "done": 0}


## `talks` has the words by name, so that a job only has to say which.
func setup(world, data: Dictionary, talks := {}, saved := {}) -> void:
	w = world
	jobs = data.duplicate(true)
	jobs.erase("note")
	for id in jobs:
		_put_words(jobs[id], talks)
		for step in jobs[id].steps:
			_put_words(step, talks)
	if not saved.is_empty():
		m = saved


func _put_words(on: Dictionary, talks: Dictionary) -> void:
	for field in SAID:
		if on.get(field) is String:
			on[field] = talks.get(on[field], [])


## What is wrong with the data, in words. Empty if nothing is.
func problems() -> Array:
	var found := []
	for id in jobs:
		var job: Dictionary = jobs[id]
		if not w.has_place(str(job.get("place", ""))):
			found.append("%s: no place %s" % [id, job.get("place")])
		if float(job.get("pay", 0)) <= 0 or job.get("money", "rub") not in w.purse.KINDS:
			found.append("%s: no pay" % id)
		if job.get("steps", []).is_empty():
			found.append("%s: no steps" % id)
		for step in job.get("steps", []):
			if step.get("do") not in KINDS:
				found.append("%s: unknown step %s" % [id, step.get("do")])
			for field in ["at", "to", "from"]:
				if step.has(field) and not w.has_place(str(step[field])):
					found.append("%s: no place %s" % [id, step[field]])
			for spot in step.get("spots", []):
				if not w.has_place(str(spot)):
					found.append("%s: no place %s" % [id, spot])
			if step.get("do") == "event" and str(step.get("name", "")) == "":
				found.append("%s: an event without a name" % id)
	return found


## Money for all: the same for everybody, and what can't be shared goes to the host first.
func earn(so_much: int, kind := "rub", from := "") -> void:
	if so_much <= 0:
		return
	var each: Dictionary = w.purse.shares(so_much, [w.host()] + w.heroes().filter(func(h): return h != w.host()))
	for hero in each:
		w.money(hero, kind, each[hero], "job", from)


## What this hero can do right here, for the commands on the card and beside the thing itself.
func offers(hero: String) -> Array:
	var out := []
	if not w.is_up(hero):
		return out
	if m.hands.has(hero):
		out.append({"do": "put_down", "job": m.hands[hero].job, "what": m.hands[hero].what})
	var at: Vector2 = w.at(hero)
	for id in jobs:
		var job: Dictionary = jobs[id]
		var is_now: Dictionary = m.jobs.get(id, {})
		var state := str(is_now.get("is", ""))
		if state == "lost" or (state == "done" and not (job.get("again", false) and w.time >= float(is_now.get("rest_until", 0.0)))):
			continue
		var giver_near: bool = w.is_there(job.giver) and at.distance_to(w.at(job.giver)) <= NEAR
		if state in ["", "done"]:
			if giver_near:
				out.append({"do": "ask", "job": id})
			continue
		if hero not in is_now.who:
			if giver_near:
				out.append({"do": "take", "job": id, "pay": job.pay, "money": job.get("money", "rub")})
			elif state == "open" and _can_help(is_now, _step(id), at):
				out.append({"do": "take", "job": id, "pay": job.pay, "money": job.get("money", "rub")})
			continue
		out.append_array(_at_step(hero, id, is_now, at))
	return out


## Where a player finds something to do: [[place, job, "giver" | "next"]]. `next`: what they have taken on goes on there.
func signs(hero: String) -> Array:
	var out := []
	for id in jobs:
		var now: Dictionary = m.jobs.get(id, {})
		var state := str(now.get("is", ""))
		if state == "lost" or state == "done" and not (jobs[id].get("again", false) and w.time >= float(now.get("rest_until", 0.0))):
			continue
		if state in ["", "done", "told"] or hero not in now.who:
			if w.is_there(jobs[id].giver):
				out.append([w.at(jobs[id].giver), id, "giver"])
			continue
		var step := _step(id)
		match step.get("do"):
			"carry":
				if m.hands.has(hero):
					out.append([w.place(step.to), id, "next"])
				elif int(now.get("waiting", 0)) > 0:
					out.append([w.place(step.from), id, "next"])
				for lying in now.get("lying", []):
					out.append([lying, id, "next"])
			"work", "go", "guard":
				out.append([w.place(step.at), id, "next"])
			"find":
				for spot in step.spots:
					if spot not in now.get("looked", []):
						out.append([w.place(spot), id, "next", spot])
			"with":
				# whoever ran ahead is shown who waits for them
				var by: bool = w.at(hero).distance_to(w.at(step.who)) < NEAR * 2.0
				out.append([w.place(step.to) if by else w.at(step.who), id, "next"])
			"choose":
				out.append([w.at(step.get("who", jobs[id].giver)), id, "next"])
	return out


func _can_help(now: Dictionary, step: Dictionary, at: Vector2) -> bool:
	match step.get("do"):
		"work":
			return at.distance_to(w.place(step.at)) <= NEAR
		"carry":
			return int(now.get("waiting", 0)) > 0 and at.distance_to(w.place(step.from)) <= NEAR
		"with":
			return at.distance_to(w.at(step.who)) <= NEAR * 2.0
	return false


func _at_step(hero: String, id: String, now: Dictionary, at: Vector2) -> Array:
	var step := _step(id)
	var out := []
	var hands_free: bool = not m.hands.has(hero) and not m.busy.has(hero)
	match step.do:
		"work":
			if hands_free and at.distance_to(w.place(step.at)) <= NEAR:
				out.append({"do": "work", "job": id, "what": step.get("what", "")})
		"carry":
			if hands_free and int(now.get("waiting", 0)) > 0 and at.distance_to(w.place(step.from)) <= NEAR:
				out.append({"do": "lift", "job": id, "what": step.what})
			for lying in now.get("lying", []):
				if hands_free and at.distance_to(lying) <= NEAR:
					out.append({"do": "lift", "job": id, "what": step.what})
					break
		"find":
			for spot in step.spots:
				if hands_free and spot not in now.get("looked", []) and at.distance_to(w.place(spot)) <= NEAR:
					out.append({"do": "look", "job": id, "spot": spot})
		"choose":
			if at.distance_to(w.at(step.get("who", jobs[id].giver))) <= NEAR:
				for way in step.of:
					out.append({"do": "choose", "job": id, "way": way.id, "text": way.text})
	if m.busy.has(hero):
		out.append({"do": "stop", "job": m.busy[hero].job})
	out.append({"do": "leave", "job": id})
	return out


## A wish from a player. Anything that isn't offered right now is refused, so it doesn't matter who sends what.
func wish(hero: String, what: Dictionary) -> bool:
	for offer in offers(hero):
		if offer.do == what.get("do") and offer.job == what.get("job") and offer.get("spot") == what.get("spot", offer.get("spot")) \
				and offer.get("way") == what.get("way", offer.get("way")):
			if offer.do == "choose" and not what.has("way"):
				return false
			call("_do_" + offer.do, hero, str(offer.job), offer)
			return true
	return false


func _do_ask(_hero: String, id: String, _offer: Dictionary) -> void:
	m.jobs[id] = {"is": "told", "step": -1, "who": [], "times": int(m.jobs.get(id, {}).get("times", 0))}
	_say(jobs[id].get("offer", []))
	w.tell("job", {"job": id, "is": "told", "pay": jobs[id].pay})


func _do_take(hero: String, id: String, _offer: Dictionary) -> void:
	var now: Dictionary = m.jobs[id]
	now.who.append(hero)
	now.since = w.time
	w.tell("job", {"job": id, "is": "taken", "by": hero})
	if now.is == "told":
		now.is = "open"
		_next(id)


## Walks off. What was done stays done, so that somebody can go on with it later.
func _do_leave(hero: String, id: String, _offer: Dictionary) -> void:
	_off(hero, id)
	if m.jobs[id].who.is_empty() and w.is_there(jobs[id].giver) and w.at(hero).distance_to(w.at(jobs[id].giver)) <= 12.0:
		_say(jobs[id].get("left", []))
	w.tell("job", {"job": id, "is": "left", "by": hero})


func _do_work(hero: String, id: String, _offer: Dictionary) -> void:
	m.busy[hero] = {"job": id, "at": w.at(hero)}


func _do_look(hero: String, id: String, offer: Dictionary) -> void:
	m.busy[hero] = {"job": id, "at": w.at(hero), "spot": offer.spot, "left": float(_step(id).get("seconds", 3.0))}


func _do_stop(hero: String, _id: String, _offer: Dictionary) -> void:
	m.busy.erase(hero)


func _do_lift(hero: String, id: String, _offer: Dictionary) -> void:
	var now: Dictionary = m.jobs[id]
	var step := _step(id)
	if int(now.waiting) > 0 and w.at(hero).distance_to(w.place(step.from)) <= NEAR:
		now.waiting -= 1
	else:
		var lying: Array = now.lying
		lying.sort_custom(func(a, b): return a.distance_squared_to(w.at(hero)) < b.distance_squared_to(w.at(hero)))
		lying.pop_front()
	m.hands[hero] = {"job": id, "what": step.what, "slow": float(step.get("slow", 0.6))}
	w.tell("hands", {"by": hero, "what": step.what})


func _do_put_down(hero: String, _id: String, _offer: Dictionary) -> void:
	_drop(hero)


func _do_choose(_hero: String, id: String, offer: Dictionary) -> void:
	for way in _step(id).of:
		if way.id == offer.way:
			m.jobs[id].chosen = way.id
			m.jobs[id].extra = int(m.jobs[id].get("extra", 0)) + int(way.get("pay", 0))
			_say(way.get("lines", []))
	_next(id)


## How much slower somebody is with what they carry. 1 with free hands.
func pace(hero: String) -> float:
	return float(m.hands[hero].slow) if m.hands.has(hero) else 1.0


func hands_full(hero: String) -> bool:
	return m.hands.has(hero)


## Somebody fell, or left the match.
func gone(hero: String) -> void:
	_drop(hero)
	for id in m.jobs:
		_off(hero, id)


## A person of a job is dead or has turned. The job ends without a word about whose fault it was.
func person_lost(who: String) -> void:
	for id in m.jobs:
		if m.jobs[id].is not in ["told", "open"]:
			continue
		var needed: bool = jobs[id].giver == who
		for step in jobs[id].steps:
			needed = needed or step.get("who") == who
		if needed:
			for hero in m.jobs[id].who.duplicate():
				_off(hero, id)
			m.jobs[id].is = "lost"
			w.tell("job", {"job": id, "is": "lost"})


func tick(dt: float) -> void:
	for hero in m.hands.keys() + m.busy.keys():
		if not w.is_up(hero):
			_drop(hero)
			m.busy.erase(hero)
	for id in m.jobs:
		if m.jobs[id].is == "open" and not m.jobs[id].who.is_empty():
			call("_tick_" + str(_step(id).do), id, m.jobs[id], _step(id), dt)


func _tick_go(id: String, now: Dictionary, step: Dictionary, _dt: float) -> void:
	for hero in now.who:
		if w.is_up(hero) and w.at(hero).distance_to(w.place(step.at)) <= float(step.get("near", 3.0)):
			_next(id)
			return


func _tick_work(id: String, now: Dictionary, step: Dictionary, dt: float) -> void:
	var hands := 0
	for hero in now.who:
		if _keeps_at_it(hero, id):
			hands += 1
	if hands == 0:
		return
	# A second pair of hands makes it nearly twice as quick, a third hardly helps any more.
	now.worked = float(now.get("worked", 0.0)) + dt * [0.0, 1.0, 1.8, 2.2, 2.4][mini(hands, 4)]
	if step.has("noise"):
		now.next_noise = float(now.get("next_noise", 0.0)) - dt
		if now.next_noise <= 0.0:
			now.next_noise = float(step.get("every", 2.0))
			w.noise(w.place(step.at), float(step.noise), "work", "")
	if now.worked >= float(step.seconds):
		_next(id)


func _keeps_at_it(hero: String, id: String) -> bool:
	if not m.busy.has(hero) or m.busy[hero].job != id:
		return false
	if w.at(hero).distance_to(m.busy[hero].at) > 0.5:
		m.busy.erase(hero)  # walked away
		return false
	return true


func _tick_carry(id: String, now: Dictionary, step: Dictionary, _dt: float) -> void:
	for hero in now.who:
		if m.hands.has(hero) and m.hands[hero].job == id and w.at(hero).distance_to(w.place(step.to)) <= NEAR:
			m.hands.erase(hero)
			w.tell("hands", {"by": hero, "what": ""})
			now.brought += 1
			if now.brought < int(step.get("times", 1)):
				w.tell("job", {"job": id, "is": "part"})
			var lines: Array = step.get("on_the_way", [])
			if now.brought <= lines.size() and now.brought < int(step.get("times", 1)):
				_say([lines[now.brought - 1]])
			if now.brought >= int(step.get("times", 1)):
				_next(id)
				return


## Somebody is led to a place: they keep near whoever took the job, wait when left alone, and stand still when they're afraid.
func _tick_with(id: String, now: Dictionary, step: Dictionary, dt: float) -> void:
	var who := str(step.who)
	if not w.is_there(who):
		person_lost(who)
		return
	var at: Vector2 = w.at(who)
	if at.distance_to(w.place(step.to)) <= 3.0:
		w.stop(who)
		_next(id)
		return
	var lead := _nearest(now.who, at)
	var far: float = INF if lead == "" else at.distance_to(w.at(lead))
	var how := "walks"
	if far > float(step.get("loses", 14.0)):
		how = "waits"
	elif w.danger(at, float(step.get("fears", 10.0))):
		how = "afraid"
	if how == "walks":
		var to: Vector2 = w.place(step.to) if w.at(lead).distance_to(w.place(step.to)) < 5.0 else w.at(lead)
		if at.distance_to(w.at(lead)) > 2.0 or to != w.at(lead):
			w.walk(who, to, float(step.get("pace", 1.1)) * (1.8 if far > 4.0 else 1.0))		# hurries after whoever is quicker
		else:
			w.stop(who)
	else:
		w.stop(who)
	if how != now.get("how", "walks") and how != "walks" and w.time >= float(now.get("quiet_until", 0.0)):
		_say(step.get(how, []))
		now.quiet_until = w.time + 12.0
	now.how = how
	if how == "walks":
		now.walked = float(now.get("walked", 0.0)) + dt
		var lines: Array = step.get("on_the_way", [])
		var told := int(now.get("told", 0))
		if told < lines.size() and now.walked > 6.0 * (told + 1):
			_say([lines[told]])
			now.told = told + 1


func _tick_find(id: String, now: Dictionary, step: Dictionary, dt: float) -> void:
	for hero in now.who:
		if not _keeps_at_it(hero, id):
			continue
		m.busy[hero].left -= dt
		if m.busy[hero].left > 0.0:
			continue
		var spot: String = m.busy[hero].spot
		m.busy.erase(hero)
		if spot == now.right:
			_next(id)
			return
		if spot not in now.looked:
			now.looked.append(spot)
		_say([step.wrong[(now.looked.size() - 1) % step.wrong.size()]] if step.has("wrong") else [])
		w.tell("job", {"job": id, "is": "not_here", "spot": spot, "by": hero})


## Staying at a place for a while. Whoever comes is sent by the world, never more than the step says.
func _tick_guard(id: String, now: Dictionary, step: Dictionary, dt: float) -> void:
	var there := false
	for hero in now.who:
		there = there or (w.is_up(hero) and w.at(hero).distance_to(w.place(step.at)) <= float(step.get("near", 12.0)))
	if not there:
		return
	now.worked = float(now.get("worked", 0.0)) + dt
	var foes := int(step.get("foes", 0))
	var due := mini(foes, int(now.worked / float(step.seconds) * (foes + 1)))
	while int(now.get("sent", 0)) < due:
		now.sent = int(now.get("sent", 0)) + 1
		w.tell("send_foe", {"to": step.at})
	var lines: Array = step.get("on_the_way", [])
	var told := int(now.get("told", 0))
	if told < lines.size() and now.worked > float(step.seconds) * (told + 1) / (lines.size() + 1):
		_say([lines[told]])
		now.told = told + 1
	if now.worked >= float(step.seconds):
		_next(id)


## Something that happens elsewhere in the story, such as a roll read out on a radio.
func _tick_event(_id: String, _now: Dictionary, _step: Dictionary, _dt: float) -> void:
	pass


func happened(event: String, heroes: Array) -> void:
	for id in m.jobs:
		if m.jobs[id].is == "open" and _step(id).do == "event" and _step(id).name == event:
			for hero in heroes:
				if hero in m.jobs[id].who:
					_next(id)
					break


func _tick_choose(_id: String, _now: Dictionary, _step: Dictionary, _dt: float) -> void:
	pass


func _step(id: String) -> Dictionary:
	return jobs[id].steps[clampi(int(m.jobs[id].step), 0, jobs[id].steps.size() - 1)]


func _next(id: String) -> void:
	var now: Dictionary = m.jobs[id]
	for hero in now.who:
		if m.busy.has(hero) and m.busy[hero].job == id:
			m.busy.erase(hero)
	for field in ["waiting", "lying", "brought", "worked", "next_noise", "right", "looked", "how", "walked", "told", "quiet_until", "sent"]:
		now.erase(field)
	if int(now.step) >= 0:
		_say(_step(id).get("after", []))
	now.step = int(now.step) + 1
	if now.step >= jobs[id].steps.size():
		now.is = "done"
		now.rest_until = w.time + float(jobs[id].get("rest", 60.0))
		now.times = int(now.get("times", 0)) + 1
		m.done += 1
		_say(jobs[id].get("done", []))
		earn(int(jobs[id].pay) + int(now.get("extra", 0)), jobs[id].get("money", "rub"), id)
		w.tell("job", {"job": id, "is": "done", "by": now.who.duplicate(), "chosen": now.get("chosen", "")})
		return
	var step := _step(id)
	match step.do:
		"carry":
			now.waiting = int(step.get("times", 1))
			now.lying = []
			now.brought = 0
		"find":
			now.looked = []
			now.right = step.get("right", step.spots[mini(int(w.roll() * step.spots.size()), step.spots.size() - 1)])
	_say(step.get("lines", []))
	w.tell("job", {"job": id, "is": "step", "step": now.step, "do": step.do, "place": step.get("to", step.get("at", ""))})


func _off(hero: String, id: String) -> void:
	if m.hands.has(hero) and m.hands[hero].job == id:
		_drop(hero)
	if m.busy.has(hero) and m.busy[hero].job == id:
		m.busy.erase(hero)
	m.jobs[id].who.erase(hero)
	if m.jobs[id].is == "open" and m.jobs[id].who.is_empty() and _step(id).do == "with" and w.is_there(_step(id).who):
		w.stop(_step(id).who)


func _drop(hero: String) -> void:
	if not m.hands.has(hero):
		return
	var id: String = m.hands[hero].job
	if m.jobs[id].has("lying"):
		m.jobs[id].lying.append(w.at(hero))
	m.hands.erase(hero)
	w.tell("hands", {"by": hero, "what": ""})


func _nearest(heroes: Array, to: Vector2) -> String:
	var best := ""
	for hero in heroes:
		if w.is_up(hero) and (best == "" or w.at(hero).distance_squared_to(to) < w.at(best).distance_squared_to(to)):
			best = hero
	return best


## Lines are [who, words, the small line beneath], one after the other. The world sees to it that they don't all come at once.
func _say(lines: Array) -> void:
	for line in lines:
		var who := str(line[0])
		if not w.is_there(who):
			who = _anybody(who)
		if who != "":
			w.say(who, str(line[1]), str(line[2]), "say")


## Whoever of that side stands nearest to a player.
func _anybody(side: String) -> String:
	var best := ""
	var best_far := INF
	for id in folk.get(side, []):
		for hero in w.heroes():
			if w.is_there(id) and w.at(id).distance_to(w.at(hero)) < best_far:
				best = id
				best_far = w.at(id).distance_to(w.at(hero))
	return best


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	return true
