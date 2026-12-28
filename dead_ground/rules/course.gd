extends RefCounted
## How a scene goes on: entries that wait for something and then do something, each once. And the talks.


static func setup(w) -> void:
	w.s.course = {}         # entry -> when it came, by `clock`
	w.s.clock = 0.0
	w.s.flags = {}
	w.s.goals = []
	w.s.offers = []
	w.s.talks = []
	w.s.talked = {}
	w.s.did = {}


static func did(w, id: String, h: Dictionary) -> void:
	w.s.did[id] = h.id


static func tick(w, dt: float) -> void:
	w.s.clock += dt
	for e in w.scene.get("course", []):
		if w.s.course.has(e.id):
			continue
		var who := {"id": ""}
		if _all(w, e.when, who):
			w.s.course[e.id] = w.s.clock
			do(w, e.do, who.id)
			if not w.over.is_empty():
				return
	_talk(w, dt)
	var q: Dictionary = w.s.question
	if not q.is_empty():
		q.left -= dt
		if q.left <= 0.0:
			_answer(w, q, q.nobody)


static func _all(w, when: Dictionary, who: Dictionary) -> bool:
	for k in when:
		var v = when[k]
		var yes := false
		match k:
			"start":
				yes = true
			"after":
				var from = 0.0 if not when.has("from") else w.s.course.get(when.from)
				yes = from != null and w.s.clock - from >= v
			"from":
				yes = true
			"enters":
				var up: Array = w.on_their_feet()
				if v[0] == "all_up":
					# those who are down outside are still waited for, but not those who are dead
					yes = not up.is_empty() and up.all(func(h): return w.is_in(v[1], h.at)) and not w.s.heroes.values().any(func(h): return h.state == "down")
				else:
					for h in up:
						if (v[0] == "any" or v[0] == h.id) and w.is_in(v[1], h.at):
							yes = true
							who.id = h.id
							break
			"done":
				yes = w.s.did.has(v)
				if yes:
					who.id = w.s.did[v]
			"has":
				for h in w.s.heroes.values():
					if w.things.has(h, v) > 0:
						yes = true
						who.id = h.id
						break
			"talk_over":
				yes = w.s.talked.has(v)
			"awake":
				var n := 0
				for i in w.s.infected.values():
					if w.infected.is_awake(i) and w.is_in(v[0], i.at):
						n += 1
				yes = n >= int(v[1])
			"players":
				yes = w.players.size() >= int(v)
			"dark":
				yes = w.s.dark.has(v)
			"level":
				yes = w.level in v
			"armed":
				# whether somebody holds a weapon, or with false: whether nobody does
				for h in w.s.heroes.values():
					if not h.weapon.is_empty():
						yes = true
						who.id = h.id
				yes = yes == v
			"flag":
				yes = w.s.flags.has(v)
			_:
				for g in w.guests:
					if g.has_method("when") and g.when(w, k, v) == true:
						yes = true
		if not yes:
			return false
	return true


static func do(w, all: Array, who: String) -> void:
	for d in all:
		if w.players.size() < int(d.get("players", 1)):
			continue
		if d.has("talk"):
			if w.words.talks.has(d.talk):
				w.s.talks.append({"id": d.talk, "n": 0, "left": 0.0, "at": d.get("at"), "hear": float(d.get("hear", 0.0)), "who": who, "all": d.get("all", false)})
		elif d.has("goal"):
			if not w.s.goals.any(func(g): return g.id == d.goal):
				w.s.goals.append({"id": d.goal, "text": d.get("text", w.words.get("goals", {}).get(d.goal, d.goal)), "done": false})
				for k in ["at", "spot", "spot_after"]:
					if d.has(k):
						w.s.goals[-1][k] = d[k]
				w.tell_all({"kind": "goal", "id": d.goal})
		elif d.has("goal_done"):
			for g in w.s.goals:
				if g.id == d.goal_done and not g.done:
					g.done = true
					w.tell_all({"kind": "goal", "id": g.id})
		elif d.has("rise"):
			w.infected.rise(w, d.rise)
		elif d.has("noise"):
			w.noise.make(w, d.noise[0], Vector2(d.noise[1], d.noise[2]), float(d.get("loud", w.numbers.loud.get(d.noise[0], 25))), "scene")
		elif d.has("sound"):
			# far off, for people's ears only: nobody of the dead cares
			w.noise.only_players(w, d.sound[0], Vector2(d.sound[1], d.sound[2]), float(d.get("loud", 40.0)), "scene")
		elif d.has("offer"):
			w.s.offers.append({"id": d.offer, "label": d.label, "do": d.do})
		elif d.has("flag"):
			w.s.flags[d.flag] = true
		elif d.has("lights_out"):
			w.light.switch(w, d.lights_out, false)
		elif d.has("lights_on"):
			w.light.switch(w, d.lights_on, true)
		elif d.has("tide"):
			w.tide.add(w, int(d.tide))
		elif d.has("choice"):
			_ask(w, d, who)
		elif d.has("end"):
			end(w, d.end)
		else:
			for g in w.guests:
				if g.has_method("do") and g.do(w, d, who):
					break


## The goals as a player gets them. `at` says where, if that is known: a goal with a `spot` says it only once that player had
## the spot in sight, or once the flag `spot_after` is set.
static func goals(w, h: Dictionary) -> Array:
	var out := []
	for g in w.s.goals:
		var e := {"id": g.id, "text": g.text, "done": g.done}
		if not g.done:
			if g.get("spot") is String and w.s.spots.has(g.spot) and (h.spots.has(g.spot) or w.s.flags.has(g.get("spot_after", ""))):
				e.at = w.plain(w.s.spots[g.spot].at)
			elif g.get("at") is Array and g.at.size() == 2 and g.at.all(func(x): return x is float or x is int):
				e.at = [float(g.at[0]), float(g.at[1])]
		out.append(e)
	return out


static func end(w, how: String) -> void:
	w.count.minutes = snappedf(w.time / 60.0, 0.1)
	w.over = {"how": how, "count": w.count.duplicate(true)}
	var last: Dictionary = w.words.get("end", {})
	w.over.merge({"card": last.get("card", ""), "sub": last.get("sub", "") if how == "through" else last.get("lost", ""), "came": "", "next": w.scene.get("next", "")})
	# one line for what the players chose, by the talk that came of it
	for t in last.get("came", {}):
		if w.s.talked.has(t):
			w.over.came = last.came[t]


# ---------------------------------------------------------------- questions

static func _ask(w, d: Dictionary, who: String) -> void:
	var answers := []
	var does := []
	for a in d.answers:
		if not a.has("if") or w.s.flags.has(a["if"]):
			answers.append(a.text)
			does.append(a.do)
	# whoever answers nothing gets the last one, whatever was left out before it
	w.s.question = {"id": d.choice, "text": w.words.get(d.choice, {}).get("text", d.get("text", "")), "answers": answers, "does": does,
		"who": who, "left": float(d.get("seconds", 25)), "nobody": answers.size() - 1}


static func choose(w, h: Dictionary, id: String, n: int) -> String:
	var q: Dictionary = w.s.question
	if not q.is_empty() and q.id == id:
		if q.who != h.id:
			return "Somebody else holds the handset"
		if n < 0 or n >= q.answers.size():
			return "Which one?"
		_answer(w, q, n)
		return ""
	for o in w.s.offers:
		if o.id == id:
			w.s.offers.erase(o)
			do(w, o.do, h.id)
			return ""
	return "Nobody asked that"


static func _answer(w, q: Dictionary, n: int) -> void:
	w.s.question = {}
	do(w, q.does[n], q.who)


# ---------------------------------------------------------------- talks

## Those with the same place wait for each other. A talk at a place waits while nobody is there to hear it.
static func _talk(w, dt: float) -> void:
	var busy := {}
	for t in w.s.talks.duplicate():
		var where := str(t.at)
		if busy.has(where):
			continue
		busy[where] = true
		var hear := _who_hears(w, t)
		if hear.is_empty():
			continue
		t.left -= dt
		if t.left > 0.0:
			continue
		var lines: Array = w.words.talks[t.id]
		if t.n >= lines.size():
			w.s.talks.erase(t)
			w.s.talked[t.id] = true
			continue
		var line: Array = lines[t.n]
		t.n += 1
		if line[0] == "pause":
			t.left = float(str(line[2]).to_float())
			continue
		var n: Dictionary = w.numbers.talk
		var who = w.s.heroes.get(t.who, w.s.heroes.values()[0])
		var text := fill(w, line[2], who)
		var seconds: float = n.seconds + n.each_letter * text.length()
		t.left = seconds + n.between
		var speaker: String = who.id if line[0] == "me" else line[0]
		var called: String = who.name if line[0] == "me" else w.words.get("names", {}).get(line[0], "")
		for h in hear:
			w.tell(h.id, {"kind": "say", "under": fill(w, line[3], who) if line.size() > 3 else "", "who": speaker, "name": called, "how": "all" if t.get("all", false) else line[1] if line[1] != "" else "text", "text": text, "seconds": snappedf(seconds, 0.1),
				"at": t.at if t.at != null else w.plain(h.at), "off": 0.0})


static func _who_hears(w, t: Dictionary) -> Array:
	var up: Array = w.s.heroes.values().filter(func(h): return h.state != "dead")
	if t.at == null:
		return up
	var at: Vector2 = w.from_plain(t.at)
	return up.filter(func(h): return h.at.distance_to(at) <= t.hear)


## Fills in names in one go. A name may be anything, also "{p2}", so it is never looked at again.
static func fill(w, text: String, me: Dictionary) -> String:
	var out := ""
	var from := 0
	while true:
		var a := text.find("{", from)
		var b := text.find("}", a)
		if a < 0 or b < 0:
			return out + text.substr(from)
		var word := text.substr(a + 1, b - a - 1)
		out += text.substr(from, a - from)
		if word == "me":
			out += me.name
		elif word == "number":
			out += str(31 + maxi(0, w.s.heroes.keys().find(me.id)))
		elif word.length() == 2 and word[0] == "p" and word[1].is_valid_int() and int(word[1]) >= 1 and int(word[1]) <= 4:
			# whose seat that is, or somebody who is there instead
			var there: Array = w.players.filter(func(p): return p.id == word)
			var n := int(word[1]) - 1
			if there.is_empty() and n >= w.players.size() and not w.s.get("away", {}).has(word):
				out += "{" + word + "}"
			else:
				out += str((there[0] if not there.is_empty() else w.players[n % w.players.size()]).get("name", ""))
		else:
			out += text.substr(a, b - a + 1)
		from = b + 1
	return out
