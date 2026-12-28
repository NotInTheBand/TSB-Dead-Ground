extends RefCounted
## One player's person: wishes, walking, breath, being held, being down.


## A number that differs by level. `w` needs only `numbers` and `level`, because a friend's computer asks this, too.
static func lv(w, what: String):
	var all: Dictionary = w.numbers.levels
	return all[w.level].get(what, all.hard[what])


static func add(w, player: Dictionary, start: Array) -> void:
	var role: Dictionary = w.roles.get(player.get("role", ""), w.roles.driver)
	var h := {
		"id": player.id, "name": str(player.get("name", "")), "role": player.get("role", "driver"),
		"at": Vector2(start[0], start[1]), "facing": float(start[2]), "state": "up", "left": 0.0,
		"health": 100.0, "wounds": 0, "breath": 1.0, "tired": false, "stance": "walk", "traits": role.traits.duplicate(),
		"weapon": {}, "other": {}, "bag": [], "overshoes": false, "torch": false, "bandaged": false,
		"look": null, "want": {}, "doing": {}, "choice": {}, "cool": 0.0, "aim": 0.0, "reload": 0.0, "moved": 0.0, "held": [], "free": 0.0,
		"struggled": 0.0, "rest": 0.0, "scope": false, "set": {}, "drags": "", "called": 0.0,
		"calm": 0.0, "unseen": 0.0, "strike": null, "begun": "", "begun_share": 0.0,
		"step": 0.0, "from": Vector2(start[0], start[1]), "seen": {}, "by": {}, "spots": {}, "things": {}, "doors": {}, "heard": {}, "tracks": {}, "told": {}, "mode": "walk"}
	for i in int(w.numbers.bag.places):
		h.bag.append({})
	w.s.heroes[h.id] = h
	w.body.put(h.id, "hero", h.at, h.facing, {"role": h.role})
	for t in role.get("starts", []) + (role.get("alone", []) if w.players.size() == 1 else []) + w.scene.get("kit", []):
		w.things.give(w, h, t, 1)


# ---------------------------------------------------------------- wishes

static func wish(w, h: Dictionary, what: Dictionary) -> String:
	if what.has("who"):
		what = what.duplicate()
		var others := {}
		for g in w.guests:
			if g.has_method("order"):
				others = g.order(w, h, what)
		var me: bool = h.id in str(what.who).split(",")
		what.erase("who")
		if not me:
			return others.get("no", "Nobody hears that")
		if what.do in ["follow", "fire", "hold_fire"]:
			return others.get("no", "")
		# the others are on their way. If one's own person can't do it, that is no reason to say no
		var no := wish(w, h, what)
		return "" if others.get("no", "-") == "" else no
	for g in w.guests:
		if g.has_method("wish"):
			var no = g.wish(w, h, what)
			if no != null:
				return no
	var do: String = str(what.get("do", ""))
	match do:
		"look":
			var at = _place(what)
			h.look = at
			return ""
		"choose":
			return w.things.choose(w, h, str(what.get("id", "")), int(what.get("n", 0)))
		"say":
			if h.state == "dead":
				return "Nobody hears you"
			say(w, h, str(what.get("text", "")))
			return ""
		"call":
			if h.state == "dead":
				return "Nobody hears you"
			if h.called > 0.0:
				return ""
			h.called = 1.0
			w.noise.make(w, "call", h.at, w.numbers.loud.call, h.id)
			return ""
	if h.state == "dead":
		return "You are dead until a friend reaches a stove"
	if do == "attack" and h.state == "grabbed":
		return w.fight.struggle(w, h)
	if h.state == "grabbed":
		return "Something has hold of you"
	if h.state == "down":
		if do == "pocket":
			return w.things.pocket(w, h, what)
		if do == "go":
			if _place(what) == null:
				return "Where to?"
			h.want = {"kind": "go", "at": _place(what), "run": false}
			return ""
		if do == "hold":
			h.want = {}
			return ""
		return "You are down"
	match do:
		"go":
			var at = _place(what)
			if at == null:
				return "Where to?"
			_drop_all(w, h)
			h.want = {"kind": "go", "at": at, "run": what.get("run", false) == true}
		"hold":
			_drop_all(w, h)
			w.body.stop(h.id)
			h.drags = ""
		"attack":
			if what.has("target") and h.want.get("kind", "") == "attack" and h.want.get("target", "") == what.target:
				return ""
			_drop_all(w, h)
			if what.has("target"):
				if not h.seen.has(what.target) or not w.s.infected.has(what.target):
					return "You don't see that"
				h.want = {"kind": "attack", "target": what.target}
			else:
				var at = _place(what)
				if at == null:
					return "What at?"
				h.want = {"kind": "attack", "at": at}
		"stance":
			h.stance = "creep" if what.get("to", "") == "creep" else "walk"
		"use", "help":
			var target := str(what.get("target", ""))
			var how := "help" if do == "help" else str(what.get("how", ""))
			var no: String = w.things.why_not(w, h, target, how, true)
			if no != "":
				return no
			# the same click again changes nothing, also while they are at it
			if (h.want.get("kind", "") == "use" and h.want.target == target and h.want.how == how) or (h.doing.get("target", "") == target and (how == "" or h.doing.how == how)):
				return ""
			_drop_all(w, h)
			h.want = {"kind": "use", "target": target, "how": how, "run": what.get("run", false) == true}
		"pocket":
			return w.things.pocket(w, h, what)
		"drop":
			return w.things.drop(w, h, int(what.get("n", -1)))
		"swap":
			if h.other.is_empty():
				return "Nothing else in your hands"
			var o: Dictionary = h.other
			h.other = h.weapon
			h.weapon = o
			h.reload = 0.0
			h.aim = 0.0
			h.cool = maxf(h.cool, 0.4)
		"ability":
			return w.things.ability(w, h, what)
		_:
			return "Nobody knows how to do that"
	return ""


static func say(w, h: Dictionary, text: String) -> void:
	text = text.strip_edges().left(160)
	if text == "":
		return
	var loud: float = w.numbers.loud.say
	w.tell(h.id, {"kind": "say", "who": h.id, "name": h.name, "how": "typed", "text": text, "seconds": 5.0, "at": w.plain(h.at), "off": 0.0})
	for o in w.s.heroes.values():
		if o.id == h.id or o.state == "dead" or o.at.distance_to(h.at) > loud * 3.0:
			continue
		var heard: Dictionary = w.noise.guess(w, o, h.at, loud * 3.0)
		w.tell(o.id, {"kind": "say", "who": h.id, "name": h.name, "how": "typed", "text": text, "seconds": 5.0, "at": w.plain(heard.at), "off": heard.off})
	w.noise.make(w, "voice", h.at, loud, h.id, false)


static func _place(what: Dictionary):
	var a = what.get("at")
	if a is Vector2:
		return a
	if a is Array and a.size() == 2:
		return Vector2(float(a[0]), float(a[1]))
	return null


static func _drop_all(w, h: Dictionary) -> void:
	# long work that a click breaks off says so, or nobody knows why the gate still stands open
	if float(h.doing.get("seconds", 0.0)) >= 5.0 and float(h.doing.get("done", 0.0)) > 0.6 and h.state == "up":
		w.tell(h.id, {"kind": "no", "text": "Broken off: %s" % str(h.doing.get("label", "that")).to_lower()})
	h.want = {}
	h.doing = {}
	h.scope = false
	h.aim = 0.0
	if not h.choice.is_empty() and h.choice.get("goes", true):
		h.choice = {}


# ---------------------------------------------------------------- every tick

static func tick(w, h: Dictionary, dt: float) -> void:
	if h.state == "dead":
		return
	var n: Dictionary = w.numbers
	h.cool = maxf(0.0, h.cool - dt)
	h.rest = maxf(0.0, h.rest - dt)
	h.struggled = maxf(0.0, h.struggled - dt)
	h.called = maxf(0.0, h.called - dt)
	h.unseen = maxf(0.0, h.unseen - dt)
	h.strike = null
	_heal(w, h, dt)
	var moving: float = h.at.distance_to(h.from) / dt
	h.from = h.at
	h.moved = moving
	if h.get("car", "") != "":
		# sits in a car: goes where it goes, gets breath back, can only look about
		h.want = {}
		h.doing = {}
		_face(w, h)
		_breathe(w, h, dt, 0.0)
		return
	match h.state:
		"down":
			_be_down(w, h, dt)
			return
		"grabbed":
			w.fight.be_held(w, h, dt)
			_breathe(w, h, dt, 0.0)
			return
	if h.reload > 0.0:
		h.reload -= dt
		if h.reload <= 0.0:
			w.fight.loaded(w, h)
	if h.drags != "":
		w.things.drag(w, h, dt)
	if h.want.get("kind", "") != "attack":
		w.fight.in_the_quiet(w, h, dt)
	if lv(w, "fights"):
		# also on the way somewhere and at work. A target or a place to hit that somebody chose goes first
		if h.want.get("kind", "") != "attack":
			w.fight.for_itself(w, h, dt)
	elif h.doing.is_empty() and h.want.is_empty():
		w.fight.by_itself(w, h)
	if not h.doing.is_empty():
		w.things.work(w, h, dt)
	elif not h.want.is_empty():
		_follow(w, h, dt)
	_face(w, h)
	_breathe(w, h, dt, moving)
	_steps(w, h, dt, moving)
	if h.doing.is_empty() and h.cool <= 0.0:
		w.act(h.id, h.mode if moving > 0.15 else "stand")


static func _follow(w, h: Dictionary, dt: float) -> void:
	var want: Dictionary = h.want
	match want.kind:
		"go":
			if not walk_to(w, h, want.at, want.get("run", false) == true):
				h.want = {}
				var far: float = h.at.distance_to(want.at)
				if far > 1.5 and lv(w, "fights") and w.things.open_on_the_way(w, h, want):
					return
				if far > 4.0:
					w.tell(h.id, {"kind": "no", "text": "You can't get there"})
		"use":
			var no: String = w.things.why_not(w, h, want.target, want.how, true)
			if no != "":
				w.tell(h.id, {"kind": "no", "text": no})
				h.want = {}
				return
			if not want.has("stand") or w.s.heroes.has(want.target):
				want.stand = w.things.stand_for(w, h, want.target)
			if w.things.is_in_reach(w, h, want.target, 0.9 if want.get("came", false) else 0.0):
				w.body.stop(h.id)
				h.want = {}
				w.things.begin(w, h, want.target, want.how)
			elif not walk_to(w, h, want.stand, want.get("run", false) == true):
				if want.get("came", false):
					w.tell(h.id, {"kind": "no", "text": "You can't get there"})
					h.want = {}
				want.came = true
		"attack":
			w.fight.attack(w, h, dt)


## Goes on walking there. False once it can't get any nearer.
static func walk_to(w, h: Dictionary, at: Vector2, run: bool) -> bool:
	var want: Dictionary = h.want
	var speed := _speed(w, h, at, run)
	if not want.get("going", false) or want.get("to", at).distance_to(at) > 0.5:
		want.going = true
		want.to = at
		w.body.go(h.id, at, speed)
		return w.body.is_going(h.id)
	if not w.body.is_going(h.id):
		return false
	w.body.go(h.id, want.to, speed)
	return true


static func _speed(w, h: Dictionary, at: Vector2, run: bool) -> float:
	var n: Dictionary = w.numbers.walk
	h.mode = "creep" if h.stance == "creep" else "walk"
	if run and not h.tired and not h.overshoes and h.drags == "":
		h.mode = "run"
	var speed: float = n[h.mode]
	if h.drags != "":
		speed = w.numbers.down.drag_speed
	if h.look != null and h.moved > 0.1 and h.mode != "run":
		# whoever looks elsewhere walks slower: watching your back has its price
		var way: Vector2 = h.at - h.get("before", h.at)
		var off := absf(angle_difference(h.facing, way.angle())) if way.length() > 0.02 else 0.0
		speed *= lv(w, "backwards") if off > 2.0 else (lv(w, "sideways") if off > 1.1 else 1.0)
	h.before = h.at
	return speed * (1.0 - n.wound_slows * h.wounds) * (n.heavy if w.things.has(h, "battery") > 0 else 1.0)


static func _face(w, h: Dictionary) -> void:
	var to = h.strike
	if to != null:
		pass
	elif not h.doing.is_empty():
		to = h.doing.at
	elif h.want.get("kind", "") == "attack" and h.want.get("face") != null:
		to = h.want.face
	elif h.mode == "run" and h.moved > 2.5:
		return      # nobody runs backwards
	elif h.look != null:
		to = h.look
	if to != null and h.at.distance_to(to) > 0.2:
		w.body.turn(h.id, (to - h.at).angle(), deg_to_rad(lv(w, "turn")))


static func _breathe(w, h: Dictionary, dt: float, moving: float) -> void:
	var n: Dictionary = w.numbers.walk
	if h.mode == "run" and moving > 2.5:
		h.breath -= dt / (n.breath + n.breath_each_legs * (h.traits.legs - 2))
	else:
		h.breath += dt / (n.breath_back_standing if moving < 0.15 else n.breath_back_walking)
	h.breath = clampf(h.breath, 0.0, 1.0)
	if h.breath <= 0.0:
		h.tired = true
	elif h.breath > n.breath_to_run_again:
		h.tired = false


static func _steps(w, h: Dictionary, dt: float, moving: float) -> void:
	if moving < 0.15:
		h.step = 0.0
		return
	h.step += dt
	var n: Dictionary = w.numbers.loud
	if h.step < n.step_every:
		return
	h.step = 0.0
	var loud: float = n[h.mode] * (n.overshoes if h.overshoes else 1.0)
	for p in w.scene.places.values():
		if p.has("steps") and w.is_in(p, h.at):
			loud = maxf(loud, p.steps * (1.0 if h.mode != "creep" else 0.35))
	w.noise.make(w, "step", h.at, loud, h.id)


# ---------------------------------------------------------------- down

## After some quiet seconds health comes back by itself, but only so far.
static func _heal(w, h: Dictionary, dt: float) -> void:
	if h.state == "grabbed" or h.state == "down" or w.s.infected.values().any(func(i): return i.state == "hunt" and i.target == h.id):
		h.calm = 0.0
		return
	h.calm += dt
	var to: float = minf(lv(w, "heals_to"), most(w, h))
	if h.calm > w.numbers.up_again.heal_after and h.health < to:
		h.health = minf(to, h.health + lv(w, "heals") * dt)


static func hurt(w, h: Dictionary, harm: float, by: String) -> void:
	h.calm = 0.0
	h.health -= harm
	if h.health <= 0.0 and h.state in ["up", "grabbed"]:
		fall(w, h)


static func fall(w, h: Dictionary) -> void:
	var n: Dictionary = w.numbers.down
	w.fight.let_go(w, h)
	_drop_all(w, h)
	h.drags = ""
	h.state = "down"
	h.health = 0.0
	h.most_left = maxf(12.0, n.seconds + n.each_nerve * (h.traits.nerve - 2) - n.each_wound * h.wounds)
	h.left = h.most_left
	h.mode = "crawl"
	w.body.stop(h.id)
	w.act(h.id, "down")
	w.count.down[h.id] += 1
	w.tell_all({"kind": "down", "who": h.id})


static func _be_down(w, h: Dictionary, dt: float) -> void:
	h.left -= dt
	h.mode = "crawl"
	if not h.doing.is_empty():
		w.things.work(w, h, dt)
	elif h.want.get("kind", "") == "go":
		w.act(h.id, "crawl")
		if not walk_down(w, h):
			h.want = {}
	else:
		w.act(h.id, "down")
	if h.look != null:
		w.body.turn(h.id, (h.look - h.at).angle(), 2.0)
	if h.left <= 0.0 and h.state == "down":
		h.state = "dead"
		h.doing = {}
		h.want = {}
		w.body.stop(h.id)
		w.act(h.id, "lie")
		w.tell_all({"kind": "dead", "who": h.id})


static func walk_down(w, h: Dictionary) -> bool:
	if not h.want.get("going", false):
		h.want.going = true
		w.body.go(h.id, h.want.at, w.numbers.walk.crawl)
	return w.body.is_going(h.id)


static func get_up(w, h: Dictionary, health: float, by: String) -> void:
	h.state = "up"
	h.wounds = mini(h.wounds + 1, int(w.numbers.down.wounds_most))
	h.health = health
	h.left = 0.0
	h.want = {}
	h.doing = {}
	h.rest = 2.0
	h.mode = "walk"
	w.body.stop(h.id)
	w.act(h.id, "rise", 1.0)
	if by != "" and by != h.id:
		w.count.ups[by] = w.count.ups.get(by, 0) + 1
	w.tell_all({"kind": "up", "who": h.id})


static func most(w, h: Dictionary) -> float:
	return 100.0 - w.numbers.down.wound_health * h.wounds
