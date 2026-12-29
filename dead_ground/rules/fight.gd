extends RefCounted
## Blows, shots, and getting out of a grip.


static func data(w, h: Dictionary) -> Dictionary:
	return w.weapons[h.weapon.get("id", "hands")]


## The rounds that a gun takes.
static func ammo_of(w, gun: String) -> String:
	return w.weapons.get(gun, {}).get("ammo", "pistol_rounds")


static func attack(w, h: Dictionary, dt: float) -> void:
	var want: Dictionary = h.want
	var d := data(w, h)
	var i = null
	var runs: bool = want.get("run", false)
	var at: Vector2
	if want.has("target"):
		i = foe(w, want.target)
		if i == null or i.state == "dead" and not i.doubt:
			h.want = {}
			return
		if h.seen.has(i.id):
			want.last = i.at
		elif not want.has("last"):
			h.want = {}
			return
		at = want.last
	else:
		at = want.at
	var far: float = h.at.distance_to(at)
	if i != null and not h.seen.has(i.id):
		# goes to where it was last. There it either sees it again or gives up
		want.face = null
		if far < 1.2 or not w.hero.walk_to(w, h, at, runs):
			h.want = {}
		return
	want.face = at
	var off := absf(angle_difference(h.facing, (at - h.at).angle())) if far > 0.2 else 0.0
	if d.kind == "blow":
		if i != null and far > d.reach - 0.1:
			w.hero.walk_to(w, h, at, runs)
			return
		_stand(w, h)
		if h.cool <= 0.0 and off < 0.9:
			swing(w, h, i if i != null else _before(w, h, d.reach))
			if i == null:
				h.want = {}
		return
	# whom only a friend sees for them, they look at first and then walk nearer: nobody shoots what they don't see
	if i != null and (far > d.far * 0.85 or not w.body.shot(h.at, at) or h.by.has(i.id) and off <= 0.14):
		h.aim = 0.0
		if not w.hero.walk_to(w, h, at, runs):
			w.tell(h.id, {"kind": "no", "text": "No clear shot"})
			h.want = {}
		return
	_stand(w, h)
	if h.reload > 0.0:
		return
	if int(h.weapon.get("rounds", 0)) <= 0:
		if not reload(w, h):
			w.tell(h.id, {"kind": "no", "text": "No rounds"})
			h.want = {}
		return
	if off > 0.14 or i != null and h.by.has(i.id):
		h.aim = 0.0
		return
	h.aim += dt
	if h.aim < w.numbers.fight.aim or h.cool > 0.0:
		return
	shoot(w, h, i, at)
	if i == null:
		h.want = {}


## Whom one may aim at: the infected, and soldiers who turned against the players.
static func foe(w, id: String):
	var i = w.s.infected.get(id)
	if i == null:
		for g in w.guests:
			if g.has_method("as_foe"):
				return g.as_foe(id)
	return i


static func _is_awake(w, i: Dictionary) -> bool:
	return i.kind == "soldier" or w.infected.is_awake(i)


static func _hurt(w, i: Dictionary, harm: float, from: Vector2, by: String, stagger: float, push: float) -> void:
	if i.kind != "soldier":
		w.infected.hurt(w, i, harm, from, by, stagger, push)
		return
	for g in w.guests:
		if g.has_method("as_foe"):
			g.hurt(i.id, harm)


static func _stand(w, h: Dictionary) -> void:
	if h.want.get("going", false):
		h.want.going = false
		w.body.stop(h.id)


## Whoever stands there with something heavy in hand strikes at what comes for them, without being told.
static func by_itself(w, h: Dictionary) -> void:
	if h.cool > 0.0 or h.weapon.is_empty() or data(w, h).kind != "blow":
		return
	var i = _before(w, h, data(w, h).reach)
	if i != null and _is_awake(w, i):
		swing(w, h, i)


## Every level: with nobody awake in sight for a moment and nothing in hand, the pistol gets full again.
static func in_the_quiet(w, h: Dictionary, dt: float) -> void:
	var near: bool = h.seen.keys().any(func(id): return w.s.infected.has(id) and w.infected.is_awake(w.s.infected[id]))
	h.quiet_for = 0.0 if near else minf(9.0, h.get("quiet_for", 0.0) + dt)
	if h.quiet_for > 3.0 and h.doing.is_empty() and not h.weapon.is_empty():
		reload(w, h)


## Easy and Normal: strikes at whoever comes within reach and shoots at whoever comes close, turning to them, while the legs
## go on with what they were told. Never while creeping: whoever is quiet wants to stay it.
static func for_itself(w, h: Dictionary, dt: float) -> void:
	if h.stance == "creep":
		return
	var d := data(w, h)
	var gun: bool = d.kind == "shot"
	if gun and h.holds_fire:
		return
	if gun and h.reload <= 0.0 and int(h.weapon.get("rounds", 0)) <= 0 and not reload(w, h):
		# empty: the other hand has something
		if h.other.is_empty() or data(w, {"weapon": h.other}).kind == "shot" or _nearest(w, h, 4.0) == null:
			return
		var o: Dictionary = h.other
		h.other = h.weapon
		h.weapon = o
		h.cool = maxf(h.cool, 0.4)
		return
	var i = _nearest(w, h, w.numbers.up_again.shoots_from if gun else d.reach)
	if i == null or h.weapon.is_empty() and not _is_awake(w, i):
		if gun and h.want.is_empty():
			h.aim = 0.0
		return
	h.strike = i.at
	if absf(angle_difference(h.facing, (i.at - h.at).angle())) > (0.14 if gun else 0.9) and h.at.distance_to(i.at) > 0.2:
		return
	if not gun:
		if h.cool <= 0.0:
			swing(w, h, i)
		return
	if h.reload > 0.0:
		return
	h.aim += dt
	if h.aim >= w.numbers.fight.aim and h.cool <= 0.0:
		shoot(w, h, i, i.at)


## The nearest whom one sees oneself: with a blade also one who stands there and knows nothing, with a gun only who is awake.
## Whoever lies there might be dead, and nobody says that he isn't.
static func _nearest(w, h: Dictionary, reach: float):
	var best = null
	var least := reach
	for id in h.seen:
		var i = foe(w, id)
		if i == null or h.by.has(id) or i.state in ["dead", "lying"] or i.kind == "tied":
			continue
		var far: float = h.at.distance_to(i.at)
		if far < least and (_is_awake(w, i) or i.state == "rising" or reach < 3.0) and w.body.shot(h.at, i.at):
			least = far
			best = i
	return best


static func _before(w, h: Dictionary, reach: float):
	var best = null
	var least := reach
	for id in h.seen:
		var i = foe(w, id)
		if i == null or i.state == "dead":
			continue
		var far: float = h.at.distance_to(i.at)
		if far < least and absf(angle_difference(h.facing, (i.at - h.at).angle())) < 1.05:
			least = far
			best = i
	return best


static func swing(w, h: Dictionary, i) -> void:
	var d := data(w, h)
	var n: Dictionary = w.numbers.fight
	h.cool = d.every * (n.blow_tired if h.tired else 1.0)
	h.breath = maxf(0.0, h.breath - n.blow_breath)
	if h.breath <= 0.0:
		h.tired = true
	w.act(h.id, "blow", 0.5)
	# asked before the noise of the blow wakes it
	# One that goes to a noise or hammers at a door doesn't know of you either, if you are behind it
	var unaware: bool = i != null and (i.state in ["idle", "lying", "rising", "dead"] or i.state in ["come", "linger", "beat"] and i.reel <= 0.0
		and absf(angle_difference(i.facing, (h.at - i.at).angle())) > 1.7)
	w.noise.make(w, "blow", h.at, w.numbers.loud.blow, h.id)
	if i == null:
		return
	var harm: float = d.harm * w.rng.randf_range(0.88, 1.12) * (1.0 if h.weapon.is_empty() else w.lv("blow"))
	if unaware:
		harm *= n.unaware
	elif w.rng.randf() < w.lv("miss"):
		return      # a miss
	var stagger: float = maxf(d.stagger * w.rng.randf_range(0.5, 1.25), 0.0 if h.weapon.is_empty() else w.lv("knock"))
	_hurt(w, i, harm, h.at, h.id, stagger, d.push)


static func shoot(w, h: Dictionary, i, at: Vector2) -> void:
	var d := data(w, h)
	h.weapon.rounds = int(h.weapon.rounds) - 1
	h.cool = d.every
	h.aim = 0.0
	w.count.shots += 1
	w.act(h.id, "shoot", 0.4)
	if i == null:
		# at a place: whoever stands nearest to it, if anybody
		var least := 1.2
		for id in h.seen:
			var o = foe(w, id)
			if o != null and o.state != "dead" and not h.by.has(id) and o.at.distance_to(at) < least and w.body.shot(h.at, o.at):
				least = o.at.distance_to(at)
				i = o
	var tin = w.things.tin_at(w, at) if i == null else null
	if tin != null:
		w.s.flags["tin_shot"] = true
		if h.at.distance_to(at) <= d.far and w.rng.randf() < 0.9:
			tin.portions = 0
			for o in w.s.heroes.values():		# it rings, whoever looks elsewhere hears that it fell
				if o.spots.has(tin.id):
					o.spots[tin.id] = true
			w.noise.only_players(w, "ping", at, 30.0, "scene")
	var to: Vector2 = i.at if i != null else at
	var hits: bool = i != null and w.rng.randf() < chance(w, h, i, d)
	if not hits and (tin == null or tin.portions > 0):
		to += Vector2.from_angle(w.rng.randf() * TAU) * 0.8
	w.shot(h.id, h.at, i.id if i != null else "", to, true)       # a miss has its own way already
	# the noise comes first: whoever is hit then goes for the shooter, not for a guess
	w.noise.make(w, "shot", h.at, d.loud, h.id)
	if hits:
		_hurt(w, i, d.harm * w.rng.randf_range(0.9, 1.15), h.at, h.id, 0.45, 0.2)


static func chance(w, h: Dictionary, i: Dictionary, d: Dictionary) -> float:
	var far: float = h.at.distance_to(i.at)
	var c := 0.95 - 0.65 * clampf((far - d.sure) / (d.far - d.sure), 0.0, 1.0)
	var dark: float = float(w.scene.light.get("dark", 0.0))
	if i.inside != "" and not w.s.lit.has(i.inside):
		dark = 0.85
	if h.torch and far < w.numbers.sight.far_torch:
		dark *= 0.3
	c *= 1.0 - 0.3 * dark
	if i.state == "hunt" and i.reel <= 0.0:
		c *= 0.9
	if h.wounds > 0:
		c *= 1.0 - 0.06 * h.wounds
	if h.tired:
		c *= 0.8
	return c


static func reload(w, h: Dictionary) -> bool:
	var d := data(w, h)
	if d.kind != "shot" or h.reload > 0.0 or int(h.weapon.rounds) >= int(d.clip) or w.things.has(h, ammo_of(w, h.weapon.id)) <= 0:
		return false
	# out of a pouch it is quicker than out of a pocket
	h.reload = d.reload * (w.numbers.vest.reload if h.vest.get("holds", []).any(func(b): return b.get("thing", "") == ammo_of(w, h.weapon.id)) else 1.0) * (1.0 - w.numbers.search.each_hands * (h.traits.hands - 2))
	return true


static func loaded(w, h: Dictionary) -> void:
	h.reload = 0.0
	var d := data(w, h)
	if d.kind != "shot":
		return
	var need := mini(int(d.clip) - int(h.weapon.rounds), w.things.has(h, ammo_of(w, h.weapon.id)))
	w.things.spend(h, ammo_of(w, h.weapon.id), need)
	h.weapon.rounds = int(h.weapon.rounds) + need


# ---------------------------------------------------------------- held

static func held(w, h: Dictionary, by: String) -> void:
	if not by in h.held:
		h.held.append(by)
	if h.state == "up":
		h.state = "grabbed"
		h.free = 0.0
		h.want = {}
		h.doing = {}
		h.scope = false
		h.drags = ""
		h.reload = 0.0
		h.choice = {}
		w.body.stop(h.id)
		w.act(h.id, "hit")
	w.noise.make(w, "grabbed", h.at, w.numbers.loud.grabbed, h.id)
	w.tell_who_sees(h.at, {"kind": "hit", "who": h.id, "at": w.plain(h.at), "by": by}, h.id)


static func be_held(w, h: Dictionary, dt: float) -> void:
	var n: Dictionary = w.numbers.fight
	h.held = h.held.filter(func(id): return w.s.infected.has(id) and w.s.infected[id].state == "grab" and w.s.infected[id].target == h.id)
	if h.held.is_empty():
		_loose(w, h)
		return
	w.hero.hurt(w, h, w.lv("grab") * dt * h.held.size(), h.held[0])
	if h.state != "grabbed":
		return
	if w.lv("by_itself") > 0:
		h.free += dt / (w.lv("by_itself") * _needs(w, h) / n.free_seconds)
	else:
		h.free += dt / _needs(w, h)
	if h.free >= 1.0:
		_break_free(w, h)


static func _needs(w, h: Dictionary) -> float:
	var n: Dictionary = w.numbers.fight
	return n.free_seconds * (1.0 - n.free_each_nerve * (h.traits.nerve - 2) / 1.5) * (1.0 + 0.4 * (h.held.size() - 1))


## Each press counts, but not faster than a person can pull.
static func struggle(w, h: Dictionary) -> String:
	if h.struggled <= 0.0:
		h.struggled = w.numbers.fight.struggle_every
		h.free += w.lv("pull") / (_needs(w, h) / (w.numbers.fight.free_seconds if w.lv("by_itself") > 0 else 1.0))
	return ""


static func _break_free(w, h: Dictionary) -> void:
	var n: Dictionary = w.numbers.fight
	for id in h.held:
		var i: Dictionary = w.s.infected[id]
		i.state = "hunt"
		i.reel = w.lv("reel")
		i.last = h.at
		i.lost = 0.0
		w.body.shove(id, (i.at - h.at).normalized() * n.push_away)
		w.act(id, "hit", w.lv("reel"))
	h.held = []
	_loose(w, h)


static func _loose(w, h: Dictionary) -> void:
	h.held = []
	h.free = 0.0
	h.rest = w.lv("rest")
	if h.state == "grabbed":
		h.state = "up"
		w.act(h.id, "stand")


## This infected lost its hold: hit, or dead.
static func loses(w, i: Dictionary) -> void:
	if i.state != "grab":
		return
	i.state = "hunt"
	var h = w.s.heroes.get(i.target)
	if h != null:
		h.held.erase(i.id)
		if h.held.is_empty() and h.state == "grabbed":
			_loose(w, h)


## Lets everybody go who holds this hero, who falls or is put elsewhere.
static func let_go(w, h: Dictionary) -> void:
	for id in h.held:
		var i = w.s.infected.get(id)
		if i != null and i.state == "grab":
			i.state = "linger"
			i.left = 8.0
			i.target = ""
	h.held = []
