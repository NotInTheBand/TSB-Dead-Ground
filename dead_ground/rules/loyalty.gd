extends RefCounted
## What somebody thinks of whoever leads them: 0 to 100, slow both ways, and always with the reasons beside it. Only what they
## see or hear of counts (whoever calls `felt` says who that is). What the player does whom they go with counts in full, what
## another player does by half. One mistake costs nobody: a single thing never takes more than `most_down`.
## Whoever wants to leave says so first, does it only among people of their own, and never in a fight.
## Knows no window and no game. `w` is the world as rules/crew_world.gd answers.

const REASONS := 5
const EVERY := 1.0  ## s between two looks

var w
var hiring  ## hiring.gd: who leads whom
var men := {}  ## data: id -> {faction, ...}
var barks
var data := {}  ## data/loyalty.json
var may_stay := Callable()  ## (who) -> bool: are they among people with whom they could stay?
## who -> {"is", "why": [{"what", "more", "who"}], "last": {what and by whom: time}, "band", "leaves": time at which they said so, or -1}
var m := {}


func setup(world, hiring_, barks_, data_: Dictionary) -> void:
	w = world
	hiring = hiring_
	men = hiring_.men
	barks = barks_
	data = data_


func fresh() -> Dictionary:
	return {"is": float(data.begins), "why": [], "last": {}, "band": "fine", "leaves": -1.0}


func of(man: String) -> Dictionary:
	if not m.has(man):
		m[man] = fresh()
	return m[man]


func band_of(is_now: float) -> String:
	for name in data.bands:		# the highest first
		if is_now >= float(data.bands[name]):
			return name
	return "gone"


## How much this would move them, before anybody does it. `about`: the one whom it happened to. `by`: the player who did it.
func would(man: String, what: String, by := "", about := "") -> float:
	var one: Dictionary = data.felt[what]
	var side: String = men[man].faction
	var more := float(one.get(side, one.all))
	if about != "" and one.has("own") and men.get(about, {}).get("faction", "") == side:
		more = float(one.own)
	if by != "" and hiring.m.hired.get(man, "") != by:
		more *= float(data.half)
	return maxf(more, -float(data.most_down))


## Something has happened. `who`: those who know of it, all of them if left out.
func felt(what: String, by := "", about := "", who: Variant = null) -> void:
	if not data.felt.has(what):
		return
	var rest := float(data.felt[what].rest)
	for man in hiring.living() if who == null else who:
		if man == about:
			continue
		var more := would(man, what, by, about)
		var now := of(man)
		var key := "%s %s" % [what, by]
		if more == 0.0 or rest > 0.0 and w.time < float(now.last.get(key, -INF)) + rest:
			continue
		if rest > 0.0:
			now.last[key] = w.time
		var was: float = now.is
		now.is = clampf(was + more, 0.0, 100.0)
		if not now.why.is_empty() and now.why[0].what == what and now.why[0].who == about:
			now.why[0].more = snappedf(now.why[0].more + now.is - was, 0.1)
		elif now.is != was:
			now.why.push_front({"what": what, "more": snappedf(now.is - was, 0.1), "who": about})
			if now.why.size() > REASONS:
				now.why.resize(REASONS)


func tick(dt: float) -> void:
	if fmod(w.time, EVERY) >= dt or w.alarmed():
		return
	for man in hiring.living():
		if not w.is_up(man):
			continue
		var now := of(man)
		var band := band_of(now.is)
		if band != "gone":
			now.leaves = -1.0
		if band != now.band:
			var order: Array = data.bands.keys()
			var line := "trusts" if band == "high" else "uneasy" if order.find(band) > order.find(now.band) and band != "gone" else ""
			if line != "" and barks.is_busy():
				continue		# they say it as soon as nobody else is speaking
			if line != "":
				barks.say(man, line)
			now.band = band
			w.tell("trust", {"who": man, "band": band, "to": hiring.m.hired[man]})
		elif band == "gone" and now.leaves < 0.0:
			if barks.say(man, "leaves_soon"):
				now.leaves = w.time
				w.tell("trust", {"who": man, "band": "leaves", "to": hiring.m.hired[man]})
		elif band == "gone" and w.time > now.leaves + float(data.stays_after) and may_stay.is_valid() and may_stay.call(man):
			barks.say(man, "leaves")
			w.tell("leaves", {"who": man, "to": hiring.m.hired[man]})


## For the player who leads them.
func view(man: String) -> Dictionary:
	var now := of(man)
	return {"is": roundi(now.is), "band": band_of(now.is), "leaves": now.leaves >= 0.0, "why": now.why.map(func(x): return [x.what, x.who, x.more])}


## What a save or a file says about one of them, or null.
func whole(from):
	if not from is Dictionary or not (from.get("is") is float or from.get("is") is int) or not is_finite(from.is):
		return null
	var out := fresh()
	out.is = clampf(float(from.is), 0.0, 100.0)
	out.band = from.band if from.get("band") in data.bands else band_of(out.is)
	if from.get("leaves") is float and is_finite(from.leaves):
		out.leaves = from.leaves
	for x in from.get("why") if from.get("why") is Array else []:
		if x is Dictionary and x.get("what") in data.felt and (x.get("more") is float or x.get("more") is int) and is_finite(x.more) and (x.get("who") == "" or men.has(x.get("who"))) and out.why.size() < REASONS:
			out.why.append({"what": x.what, "more": float(x.more), "who": x.who})
	for key in from.get("last") if from.get("last") is Dictionary else {}:
		if key is String and from.last[key] is float and out.last.size() < 100:
			out.last[key] = from.last[key]
	return out
