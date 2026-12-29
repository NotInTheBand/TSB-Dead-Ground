extends RefCounted
## Soldiers who live by themselves, and what they do about an infected: whoever has no task goes there and ends it, whoever defends
## stays, and before too many they run to the nearest post of their side. Everybody acts on what they saw or were told by somebody near.
## The course can say {"against": [ids]}: they become the players' enemies.
##   "soldiers": {"posts": [{"id", "side", "at", "radius"}],
##                "men": [{"id", "side": "west|east", "at", "facing", "task": "none|defend", "look", "name"}]}
## All of it lies in w.s.soldiers, all numbers in data/soldiers.json.
##
## Aiming, shooting and cover are the body's part if it can (`body.fights(id)`), with `body.lead(id, what, at, radius)`:
##   stay (at this place, takes cover round it), go (there, fighting on the way), run (there, whatever happens)
## and `body.show_to_guns({infected: metres})`: from how far each may be seen at all. Without that they shoot by simple rules of our own.

const KIND := "soldiers"
const SIDES := ["west", "east"]
const AGAINST := "against"   # the side in the body of whoever became the players' enemy. His own side in the rules stays
const IS := ["idle", "look", "hunt", "round", "back", "hold", "home"]

var d := {}                  # data/soldiers.json
var posts := []              # [{"id", "side", "at": Vector2, "radius"}]
var log := []                # for tests: [time, who, what]

var _w
var _shots := []             # [time, place] of the noises that shots made a moment ago
var _state


func setup(w) -> void:
	_w = w
	d = w.lib.json("data/soldiers")
	for p in w.scene.soldiers.get("posts", []):
		posts.append({"id": p.id, "side": p.side, "at": w.from_plain(p.at), "radius": float(p.get("radius", d.at_post))})
	w.s.soldiers = {"men": {}, "holds": {}, "lost": 0, "ran": 0}
	for m in w.scene.soldiers.get("men", []):
		add(m)
	w.saved.soldiers = w.s.soldiers.duplicate(true)      # the world made its first copy before we were there
	_state = w.s
	w.guests.append(self)


func add(e: Dictionary) -> void:
	var m := _new(e)
	_w.s.soldiers.men[m.id] = m
	_w.body.put(m.id, "soldier", m.at, m.facing, m.look)


## From now on these are the players' enemies. In a body where nobody can change sides alive, each is exchanged for one of the other
## side who waits unseen: while no player sees him, or after a moment all the same. Never for a player's own people.
## All of them or nobody, or one half would shoot at the other. False if there are too few to exchange them for.
func turn_against(ids: Array) -> bool:
	var men: Array = ids.map(func(id): return _w.s.soldiers.men.get(id)).filter(func(m): return m != null and m.up and m.look.side != AGAINST and m.turns < 0.0)
	if _w.body.has_method("fights"):
		var waits: int = _w.s.soldiers.men.values().filter(func(m): return m.turns >= 0.0).size()
		if men.filter(func(m): return _w.body.fights(m.id)).size() > _w.body.spare(AGAINST) - waits:
			for m in men:
				_note(m, "nobody to exchange him for")
			return false
	for m in men:
		m.turns = _w.time
		_note(m, "turns")
	return true


## A warning: their weapons go up at this place, and nobody fires at it. Call it again as whoever is meant moves. An infected
## near them comes first, and somebody who runs or is held doesn't do it.
func raise(ids: Array, at: Vector2) -> void:
	for id in ids:
		var m = _w.s.soldiers.men.get(id)
		if m != null and m.up and not is_against(m) and at.is_finite():
			if m.points == Vector2.INF:
				_note(m, "raises")
			m.points = at


func lower(ids: Array) -> void:
	for id in ids:
		var m = _w.s.soldiers.men.get(id)
		if m != null and m.points != Vector2.INF:
			_note(m, "lowers")
			m.points = Vector2.INF
			_points(m, false)


## Whether he does it now.
func _points(m: Dictionary, on: bool) -> void:
	if _w.body.has_method("point_gun") and _w.body.fights(m.id):
		_w.body.point_gun(m.id, m.points if on else Vector2.INF)
	if on:
		_lead(m, "stay", m.at if m.order[0] != "stay" else m.order[1], 3.0)
		if not _w.body.is_going(m.id):
			_w.body.turn(m.id, (m.points - m.at).angle(), 5.0)
			_w.act(m.id, "aim")
	elif _w.acting(m.id) == "aim":
		_w.act(m.id, "stand")


func is_against(m: Dictionary) -> bool:
	return m.look.side == AGAINST


## Living people are nobody to aim at, with one exception: whoever turned against the players. For fight.gd, like an infected.
func as_foe(id: String):
	var m = _w.s.soldiers.men.get(id)
	if m == null or not m.up or not is_against(m):
		return null
	return {"id": id, "kind": "soldier", "state": "hunt", "at": m.at, "facing": m.facing, "reel": 0.0, "inside": "", "doubt": false}


func hurt(id: String, harm: float) -> void:
	var m = _w.s.soldiers.men.get(id)
	if m == null or not m.up:
		return
	m.health -= harm
	if m.health <= 0.0:
		_falls(m)


func _exchange(m: Dictionary) -> void:
	if _w.s.soldiers.holds.has(m.id):
		return
	if _w.time - m.turns < d.turns_within and _w.s.heroes.values().any(func(h): return h.seen.has(m.id)):
		return
	m.turns = -1.0
	lower([m.id])
	m.look = m.look.duplicate()
	m.look.side = AGAINST
	_w.body.take(m.id)
	_w.body.put(m.id, "soldier", m.at, m.facing, m.look)
	m.order = ["", m.at]
	_note(m, "against")


func do(_w2, e: Dictionary, _who: String) -> bool:
	if not e.has("against"):
		return false
	turn_against(e.against)
	return true


func _new(e: Dictionary) -> Dictionary:
	var at: Vector2 = _w.from_plain(e.at)
	var facing := float(e.get("facing", 0.0))
	var side: String = e.get("side", "west")
	var look := {"clothes": "soldier" if side == "west" else "soldier_east", "weapon": "rifle", "side": side}
	look.merge(e.get("look", {}), true)
	var id: String = e.get("id", "")
	if id == "":
		id = _w.new_id("soldier")
	return {"id": id, "side": side, "name": str(e.get("name", "")), "task": str(e.get("task", "none")), "look": look, "at": at, "facing": facing,
		"home": at, "home_facing": facing, "is": "hold" if e.get("task", "none") == "defend" else "idle", "since": _w.time, "health": float(d.health), "up": true, "knows": {}, "cause": Vector2.INF, "caused": -99.0, "told": -99.0,
		"post": "", "said": -99.0, "next": 0.0, "rounds": int(d.gun.clip * d.gun.magazines), "shot": 0, "order": ["", at], "turns": -1.0, "points": Vector2.INF}


func save() -> Dictionary:
	return {}


func unfit(_from: Dictionary, s: Dictionary) -> String:
	var shape = _w.lib.of("rules/shape")
	var no: String = shape.wrong(s.get("soldiers"), _w.s.soldiers, ["men", "holds"])
	if no != "":
		return no
	var men = s.soldiers.men
	var like := _new({"id": "a", "at": Vector2.ZERO})
	no = shape.each(men, like)
	if no != "":
		return no
	for id in men:
		var m: Dictionary = men[id]
		if m.id != id or not m.is in IS or not m.side in SIDES or not m.look.get("side") in SIDES + [AGAINST] or m.order.size() != 2 or not m.order[0] is String or not m.order[1] is Vector2 \
				or m.post != "" and not posts.any(func(p): return p.id == m.post) or not m.knows.values().all(func(t): return t is float):
			return "%s is no soldier of ours" % id
	for id in s.soldiers.holds:
		var h = s.soldiers.holds[id]
		if not men.has(id) or not h is Dictionary or not h.get("by") is String or not h.get("health") is float:
			return "nobody can be held like that"
	return ""


func load(_from: Dictionary, _whole: bool) -> void:
	_take_up()


func close() -> void:
	_w.guests.erase(self)
	_w = null


# The world was put back: everybody stands where they were then.
func _take_up() -> void:
	_state = _w.s
	for m in _w.s.soldiers.men.values():
		_w.body.take(m.id)
		_w.body.put(m.id, "soldier", m.at, m.facing, m.look)
		m.order = ["", m.at]
		if not m.up:
			_w.act(m.id, "fall")


# --- What the world calls ------------------------------------------------------------------------

func tick(w, dt: float) -> void:
	if not is_same(w.s, _state):
		_take_up()
	var men: Dictionary = w.s.soldiers.men
	var n := 0
	var every: int = maxi(1, roundi(d.every / 0.05))
	for m in men.values():
		n += 1
		if not m.up:
			continue
		m.at = w.body.where(m.id)
		m.facing = w.body.facing(m.id)
		if w.body.has_method("fights") and w.body.fights(m.id):
			_reads_gun(m)
			if not m.up:
				continue
		if w.s.soldiers.holds.has(m.id):
			continue
		if (w.turn + n) % every == 0:
			_think(m)
		if m.turns >= 0.0:
			_exchange(m)
		# for the game an enemy of the players has nothing against the infected, so our own rules do that for him
		if not (w.body.has_method("fights") and w.body.fights(m.id)) or is_against(m) and not w.body.aims(m.id):
			_shoot(m)
	_hold_on(dt)
	if w.turn % 8 == 0 and w.body.has_method("show_to_guns"):
		w.body.show_to_guns(_to_be_seen())


func ids() -> Array:
	return _w.s.soldiers.men.keys()


func shown(w, id: String) -> Dictionary:
	var m = w.s.soldiers.men.get(id)
	if m == null:
		return {}
	return {"kind": "person", "look": m.look, "at": w.plain(m.at), "facing": snappedf(m.facing, 0.01), "act": w.acting(id),
		"state": "dead" if not m.up else "held" if w.s.soldiers.holds.has(id) else "up", "mood": 0, "name": m.name, "side": m.side}


func prey(_w2) -> Array:
	return _w.s.soldiers.men.values().filter(func(m): return m.up).map(func(m): return {"id": m.id, "at": m.at, "loud": 0.0})


func caught(w, id: String, by: String) -> void:
	var m = w.s.soldiers.men.get(id)
	if m == null or not m.up or w.s.soldiers.holds.has(id):
		return
	var i: Dictionary = w.s.infected[by]
	w.s.soldiers.holds[id] = {"by": by, "health": i.health}
	i.reel = 99.0                # busy until it is over
	w.body.stop(by)
	w.act(by, "grab")
	_points(m, false)
	w.body.stop(id)
	w.act(id, "grabbed")
	m.order = ["", m.at]
	_note(m, "grabbed")


## A scream or a shot: whoever has no task goes and looks.
func hear(w, what: String, at: Vector2, _loud: float, by: String) -> void:
	if not d.hears.has(what) or w.s.soldiers.men.has(by):
		return
	for m in w.s.soldiers.men.values():
		if m.up and m.at.distance_to(at) < d.hears[what] and m.at.distance_to(at) > 2.0:
			m.cause = at
			m.caused = w.time


## Where a frightened person finds soldiers: those who stand, not those who run themselves.
func havens() -> Array:
	return _w.s.soldiers.men.values().filter(func(m): return m.up and not is_against(m) and m.is != "back" and not _w.s.soldiers.holds.has(m.id)).map(func(m): return m.at)


# --- What somebody sees and is told --------------------------------------------------------------

func _sees(m: Dictionary, i: Dictionary) -> bool:
	if i.state in ["dead", "lying"] or i.kind in ["tied", "liar"]:
		return false
	var off: Vector2 = i.at - m.at
	var far := off.length()
	var most: float = d.sees.far if not _w.light.is_night(_w) else _w.light.far(_w, i.at, d.sees.night, d.sees.lit)
	if i.state in ["idle", "rising"] and not m.knows.has(i.id):
		most = minf(most, d.sees.standing)       # somebody who only stands there is one more person in the dark
	if far > most or far > d.sees.near and absf(angle_difference(m.facing, off.angle())) > deg_to_rad(d.sees.wide) / 2.0:
		return false
	return _w.body.sees(m.at, i.at)


func _look(m: Dictionary) -> void:
	var infected: Dictionary = _w.s.infected
	for id in m.knows.keys():
		if not infected.has(id) or infected[id].state in ["dead", "lying"] or _w.time - m.knows[id] > d.remembers:
			m.knows.erase(id)
	var new := false
	var some := []           # nearest first, and only so many looks at once: he need not count hundreds
	var most: float = d.sees.lit if _w.light.is_night(_w) else d.sees.far
	var knows: Dictionary = m.knows
	var at: Vector2 = m.at
	var old: float = _w.time - d.sure
	for ring in [most / 6.0, most / 3.0, most / 1.5, most]:
		some = []
		for i in _w.near_infected(at, ring):
			var far := at.distance_squared_to(i.at)
			if far <= ring * ring and i.state != "dead" and knows.get(i.id, -99.0) < old:
				some.append([far, i.id])
		if some.size() >= d.looks:
			break
	some.sort()
	for e in some.slice(0, int(d.looks)):
		if _sees(m, infected[e[1]]):
			new = new or not m.knows.has(e[1])
			m.knows[e[1]] = _w.time
	if new and _w.time - m.told > 1.0:
		var before: float = m.told
		m.told = _w.time
		_tells(m, "sees", before)


## Those of his own side near him hear it, and know what he knows. With `since` only what he learned after that: the rest he told before.
func _tells(m: Dictionary, what: String, since := -99.0) -> void:
	var loud: bool = _w.time - m.said > 5.0
	if loud:
		m.said = _w.time
		var pool: Array = d.words[m.side][what] if d.words.has(m.side) else []
		if not pool.is_empty() and what != "clear":
			_w.noise.make(_w, "call", m.at, d.tells, m.id)
		for h in _w.s.heroes.values():
			if not pool.is_empty() and h.state != "dead" and h.at.distance_to(m.at) < d.tells:
				_w.tell(h.id, {"kind": "say", "who": m.id, "name": m.name, "how": "shout" if what != "clear" else "text", "text": pool[_w.rng.randi() % pool.size()], "seconds": 2.5, "at": _w.plain(m.at), "off": 0.0})
	if what == "clear":
		return
	var tells := []
	for id in m.knows:
		if m.knows[id] > since:
			tells.append([id, m.knows[id]])
	for o in _w.s.soldiers.men.values():
		if o.up and o.id != m.id and o.side == m.side and o.at.distance_to(m.at) < d.tells:
			var his: Dictionary = o.knows
			for t in tells:
				if his.get(t[0], -99.0) < t[1]:
					his[t[0]] = t[1]


# --- What somebody does --------------------------------------------------------------------------

func _think(m: Dictionary) -> void:
	_look(m)
	if m.points != Vector2.INF:
		var free: bool = m.is != "back" and not m.knows.keys().any(func(id): return _w.s.infected[id].at.distance_to(m.at) < d.points_past)
		_points(m, free)
		if free:
			return
	if m.task == "defend":
		_lead(m, "stay", m.home, d.at_post)
		return
	var foes := []           # awake and near enough to matter
	for id in m.knows:
		var i: Dictionary = _w.s.infected[id]
		if i.at.distance_to(m.at) < d.within:
			foes.append(i)
	var mates: int = _w.s.soldiers.men.values().filter(func(o): return o.up and o.side == m.side and o.at.distance_to(m.at) < d.beside).size()
	var many: bool = foes.size() > mates * d.too_many or not foes.is_empty() and m.rounds < d.gun.clip
	match m.is:
		"back":
			var post: Dictionary = _post(m.post)
			if m.at.distance_to(post.at) < post.radius:
				_turns(m, "hold")
				return
			_fall_back(m, foes, post)        # all the way: whoever turns round too early runs twice
			return
		"hold":
			_lead(m, "stay", _post(m.post).at if m.post != "" else m.home, d.at_post)
			if not foes.is_empty():
				m.since = _w.time
			elif _w.time - m.since > d.calm:
				_turns(m, "home")
			return
	if many:
		var post := _nearest_post(m)
		if post.is_empty():
			_lead(m, "stay", m.at, d.at_post)        # nowhere to go: stands with the others
			return
		m.post = post.id
		_w.s.soldiers.ran += 1
		_turns(m, "back")
		_tells(m, "many")
		for o in _w.s.soldiers.men.values():         # those beside him come along
			if o.up and o.id != m.id and o.side == m.side and o.task != "defend" and not o.is in ["back", "hold"] and o.at.distance_to(m.at) < d.beside:
				o.post = post.id
				_turns(o, "back")
		_fall_back(m, foes, post)
		return
	if not foes.is_empty() and m.home.distance_to(m.at) < d.goes:
		if not m.is in ["hunt"]:
			_turns(m, "hunt")
		_hunt(m, foes)
		return
	match m.is:
		"hunt":
			_turns(m, "round")
			_lead(m, "stay", m.at, 2.0)
			_tells(m, "clear")
		"round":
			if _w.time - m.since > d.looks_round:
				_turns(m, "home")
		"idle", "home", "look":
			if m.cause != Vector2.INF and _w.time - m.caused < 20.0 and m.home.distance_to(m.cause) < d.goes:
				if m.is != "look":
					_turns(m, "look")
				if m.at.distance_to(m.cause) < 6.0:
					m.cause = Vector2.INF
					_turns(m, "round")
				else:
					_lead(m, "go", m.cause, 4.0)
			elif m.is != "idle":
				if m.at.distance_to(m.home) < 1.5:
					_turns(m, "idle")
					_lead(m, "stay", m.home, 2.0)
					_w.body.turn(m.id, m.home_facing, 3.0)
				else:
					m.is = "home"
					_lead(m, "go", m.home, 1.0)


## Whoever holds somebody comes first, then the nearest. Near enough to be sure they stop and shoot.
func _hunt(m: Dictionary, foes: Array) -> void:
	var best: Dictionary = {}
	var least := INF
	for i in foes:
		var far: float = i.at.distance_to(m.at) - (30.0 if i.state == "grab" or i.reel > 50.0 else 0.0)
		if far < least:
			least = far
			best = i
	var far: float = best.at.distance_to(m.at)
	if far < d.near_enough and _w.body.sees(m.at, best.at):
		if is_clear(m, best.at):
			_lead(m, "stay", m.at if m.order[0] != "stay" else m.order[1], 3.0)
			return
		# somebody is in the line: a few steps to that side on which it is clear
		for side in [0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
			var to: Vector2 = best.at + (m.at - best.at).normalized().rotated(side) * maxf(far, 4.0)
			if _w.body.way(m.at, to) < 14.0 and _w.body.sees(to, best.at) and is_clear(m, best.at, to):
				_lead(m, "go", to, 1.0)
				return
		_lead(m, "stay", m.at, 3.0)
	else:
		_lead(m, "go", best.at, 4.0)


## By turns: one half stands and fires while the other runs. Alone, or with one right behind him, he only runs.
func _fall_back(m: Dictionary, foes: Array, post: Dictionary) -> void:
	var least := INF
	for i in foes:
		least = minf(least, i.at.distance_to(m.at))
	var with: Array = _w.s.soldiers.men.values().filter(func(o): return o.up and o.is == "back" and o.post == m.post and o.at.distance_to(m.at) < d.beside)
	var fires: bool = with.size() > 1 and least > d.covers_from and least < d.covers_to and int(_w.time / d.bounds) % 2 == with.find(m) % 2
	if fires:
		_lead(m, "stay", m.at if m.order[0] != "stay" else m.order[1], 1.0)
	else:
		_lead(m, "run", post.at, 3.0)


func _turns(m: Dictionary, to: String) -> void:
	_note(m, to)
	m.is = to
	m.since = _w.time


func _note(m: Dictionary, what: String) -> void:
	if log.size() < 2000:
		log.append([snappedf(_w.time, 0.1), m.id, what])


func _lead(m: Dictionary, what: String, at: Vector2, radius: float) -> void:
	if m.order[0] == what and m.order[1].distance_to(at) < 1.5:
		if what == "stay" or _w.body.is_going(m.id):
			return
	m.order = [what, at]
	if _w.body.has_method("lead") and _w.body.fights(m.id):
		_w.body.lead(m.id, what, at, radius)
		return
	if what == "stay" and m.at.distance_to(at) < 1.0:
		_w.body.stop(m.id)
		_w.act(m.id, "stand")
	else:
		_w.body.go(m.id, at, d.speeds["run" if what == "run" else "hunt" if m.is == "hunt" else "walk"])
		_w.act(m.id, "run" if what == "run" or m.is == "hunt" else "walk")


func _post(id: String) -> Dictionary:
	for p in posts:
		if p.id == id:
			return p
	return {"id": "", "at": Vector2.ZERO, "radius": d.at_post}


## Of his own side, and none that lies behind those he runs from.
func _nearest_post(m: Dictionary) -> Dictionary:
	var best := {}
	var least := INF
	for p in posts:
		if p.side != m.side:
			continue
		var far: float = _w.body.way(m.at, p.at)
		for id in m.knows:
			var off: Vector2 = _w.s.infected[id].at - m.at
			if off.length() < d.within and off.normalized().dot((p.at - m.at).normalized()) > 0.7 and off.length() < m.at.distance_to(p.at):
				far += 40.0
				break
		if far < least:
			least = far
			best = p
	return best


# --- Shooting, being held, being hurt -----------------------------------------------------------

## With the game's own AI: how many rounds he has left, whether he fired, whether the battle around killed him.
func _reads_gun(m: Dictionary) -> void:
	var gun: Dictionary = _w.body.gun(m.id)
	m.rounds = gun.rounds
	if gun.shots > m.shot:
		m.shot = gun.shots
		# several beside each other who fire at once are one noise, and hundreds listen: so no more than one in a tick
		_shots = _shots.filter(func(x): return _w.time - x[0] < 0.35)
		if not _shots.any(func(x): return x[0] == _w.time or x[1].distance_to(m.at) < 10.0):
			_shots.append([_w.time, m.at])
			_w.noise.make(_w, "shot", m.at, d.loud, m.id)
	if gun.dead:
		_falls(m)


func _shoot(m: Dictionary) -> void:
	if _w.time < m.next or m.rounds <= 0 or m.order[0] == "run":
		return
	m.next = _w.time + 0.25
	var g: Dictionary = d.gun
	var best: Dictionary = {}
	var least: float = g.reach
	for id in m.knows:
		var i = _w.s.infected.get(id)
		if i != null and i.at.distance_to(m.at) < least and _w.time - m.knows[id] < 1.0 and _w.body.shot(m.at, i.at) and is_clear(m, i.at):
			least = i.at.distance_to(m.at)
			best = i
	if best.is_empty():
		return
	m.next = _w.time + g.every * _w.rng.randf_range(0.8, 1.2)
	if not (_w.body.has_method("fights") and _w.body.fights(m.id)):      # there the game counts
		m.rounds -= 1
		m.shot += 1
	if m.rounds % int(g.clip) == 0:
		m.next += g.reload
	_w.body.turn(m.id, (best.at - m.at).angle(), 6.0)
	_w.act(m.id, "shoot", 0.4)
	_w.noise.make(_w, "shot", m.at, d.loud, m.id)
	if _w.rng.randf() < g.hits * clampf(1.4 - least / g.reach, 0.3, 1.0):
		_w.infected.hurt(_w, best, g.harm, m.at, m.id, 0.3)


## Nobody who isn't one of them stands in the line or right behind.
func is_clear(m: Dictionary, to: Vector2, from := Vector2.INF) -> bool:
	if from == Vector2.INF:
		from = m.at
	var end: Vector2 = to + (to - from).normalized() * 2.0
	for p in _w.near_prey((from + end) / 2.0, from.distance_to(end) / 2.0 + 1.0):
		if p.id != m.id and _near_line(p.at, from, end):
			return false
	return not _w.s.heroes.values().any(func(h): return h.state != "dead" and _near_line(h.at, from, end))


static func _near_line(p: Vector2, a: Vector2, b: Vector2) -> bool:
	return Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 0.5


## Whoever is held gets hurt until the other one is hit, falls, or has won.
func _hold_on(dt: float) -> void:
	var holds: Dictionary = _w.s.soldiers.holds
	for id in holds.keys():
		var m: Dictionary = _w.s.soldiers.men[id]
		var i = _w.s.infected.get(holds[id].by)
		if i == null or i.state == "dead" or i.health < holds[id].health or not m.up:
			holds.erase(id)
			if m.up:
				_w.act(id, "stand")
			if i != null and i.state != "dead":
				i.reel = 1.2 if m.up else 3.0
				i.target = ""
				i.lost = 9.0
				i.state = "come"
				i.place = i.at
			continue
		m.health -= d.held_hurts * dt
		if m.health <= 0.0:
			_falls(m)
		elif _w.rng.randf() < d.tears_free * dt:
			_w.infected.hurt(_w, i, d.blow, m.at, id, 1.0, 1.0)      # the butt of the rifle, or a knife


func _falls(m: Dictionary) -> void:
	m.up = false
	m.health = 0.0
	_w.s.soldiers.lost += 1
	_note(m, "falls")
	_w.body.stop(m.id)
	_w.act(m.id, "fall", 1.0)
	_w.noise.make(_w, "fall", m.at, _w.numbers.loud.fall, m.id)


## {infected: metres}: whoever a soldier knows of can be aimed at, as far as the light allows.
func _to_be_seen() -> Dictionary:
	var out := {}
	var night: bool = _w.light.is_night(_w)
	for m in _w.s.soldiers.men.values():
		if m.up:
			for id in m.knows:
				if not out.has(id) and _w.s.infected.has(id):
					out[id] = d.sees.far if not night else _w.light.far(_w, _w.s.infected[id].at, d.sees.night, d.sees.lit)
	return out
