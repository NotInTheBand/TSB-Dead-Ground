extends RefCounted
## What happens in a scene besides the rules: who says what when somebody comes near, what is handed over, when the infected
## come. All of it is data, each beat happens once, and none of them ever closes a way.
##   {id, when: {near: [place, m], event, <field of the event>: value}, wait: s, unless: id of another beat, do: [...]}
##   do: {talk} {give, near} {leave: people, to} {send, each_more, from, to, within} {goal} {tell} {noise, at}
## With `event` and `near`, both have to have come true, in any order.

const KNOWN := ["talk", "give", "send", "goal", "tell", "noise", "leave"]

var w
var beats := []
var talks := {}
## Plain data. done: ids, due: id -> time, heard: id -> true, lines: waiting to be said, sending: [{at, from, to}]
var m := {"done": [], "due": {}, "heard": {}, "lines": [], "next": 0.0, "sending": []}


func setup(world, data: Array, words: Dictionary, saved := {}) -> void:
	w = world
	beats = data
	talks = words
	if not saved.is_empty():
		m = saved


func problems() -> Array:
	var out := []
	var ids := beats.map(func(b): return b.id)
	for b in beats:
		if ids.count(b.id) > 1:
			out.append("%s twice" % b.id)
		if b.has("unless") and b.unless not in ids:
			out.append("%s: no beat %s" % [b.id, b.unless])
		if b.when.has("near") and not w.has_place(b.when.near[0]):
			out.append("%s: no place %s" % [b.id, b.when.near[0]])
		for step in b.do:
			if not KNOWN.any(func(k): return step.has(k)):
				out.append("%s: unknown step %s" % [b.id, step])
			if step.has("talk") and not talks.has(step.talk):
				out.append("%s: no talk %s" % [b.id, step.talk])
			for place in step.get("from", []) + ([step.to] if step.has("to") else []) + ([step.near] if step.has("near") else []):
				if not w.has_place(place):
					out.append("%s: no place %s" % [b.id, place])
	return out


## Everything the rules tell comes through here.
func happened(what: String, more: Dictionary) -> void:
	for b in beats:
		if b.when.get("event", "") == what and b.when.keys().all(func(k): return k in ["event", "near"] or more.get(k) == b.when[k]):
			m.heard[b.id] = true


func tick(dt: float) -> void:
	for b in beats:
		if b.id in m.done or b.get("unless", "") in m.done:
			continue
		if not m.due.has(b.id):
			if b.when.has("event") and not m.heard.has(b.id):
				continue
			if b.when.has("near") and _near(b.when.near[0], b.when.near[1]) == "":
				continue
			m.due[b.id] = w.time + float(b.get("wait", 0.0))
		if w.time >= m.due[b.id]:
			m.done.append(b.id)
			for step in b.do:
				_do(step)
	_talk(dt)
	while not m.sending.is_empty() and w.time >= m.sending[0].at:
		var one: Dictionary = m.sending.pop_front()
		w.tell("send_foe", {"from": one.from, "to": one.to})


func _near(place: String, reach: float) -> String:
	for hero in w.heroes():
		if w.is_up(hero) and w.at(hero).distance_to(w.place(place)) <= reach:
			return hero
	return ""


func _do(step: Dictionary) -> void:
	if step.has("talk"):
		say(step.talk)
	elif step.has("give"):
		var to := _near(step.near, 14.0)
		w.tell("give", {"what": step.give, "to": to, "at": step.near})
	elif step.has("send"):
		var many: int = int(step.send) + int(step.get("each_more", 0)) * (w.heroes().size() - 1)
		for i in many:
			m.sending.append({"at": w.time + float(step.get("within", 0.0)) * i / many, "from": step.from[i % step.from.size()], "to": step.to})
		m.sending.sort_custom(func(a, b): return a.at < b.at)
	elif step.has("goal"):
		w.tell("goal", {"goal": step.goal})
	elif step.has("leave"):
		w.tell("leave", {"who": step.leave, "to": step.to})
	elif step.has("tell"):
		w.tell(str(step.tell), {})
	elif step.has("noise"):
		w.noise(w.place(step.at), float(step.noise), step.get("kind", "other"), "")


## A talk is said line by line, one talk after the other. Whoever can't speak any more is left out.
func say(talk: String) -> void:
	m.lines.append_array(talks.get(talk, []))


func _talk(dt: float) -> void:
	m.next -= dt
	if m.next > 0.0 or m.lines.is_empty():
		return
	var line: Array = m.lines.pop_front()
	if w.is_there(line[0]) and w.is_up(line[0]):
		w.say(line[0], line[1], line[2], line[3])
		m.next = 1.6 + str(line[1]).length() * 0.055
