extends RefCounted
## Joins the people one lives and fights with to the world: the soldiers of both armies at a base or a post, the jobs they have,
## the men one can hire, what they say, the posts of a front line and thin ice (docs/BODY.md, "The crew").
##   var crew = lib.of("rules/crew").new()
##   crew.setup(w, kept)    # after w.setup, if the scene has a part "crew". Puts itself into w.guests
##   crew.keep()            # for `kept` of the next scene: who comes along with whom, and the purse
## The rules beside this file know nothing of the world. They ask rules/crew_world.gd.
## Everything to remember lies in w.s.crew, so a stove and a save in the middle keep it by themselves.

const AWAKE_MOST := 60  ## more than so many never walk about at once, the others wait
const HELD_HURTS := 12.0  ## health a second for whoever is held by one of the infected
const KIT := "triage_kit"  ## what triage uses up
const HEARD := ["may_pass", "peace", "truce", "post_fell", "warning_shot", "called_out"]  ## what the course can wait for
const GUARDS := {"reach": 16.0, "every": 1.6, "hits": 0.6, "harm": 35.0, "loud": 60.0}  ## soldiers of a base who have no order

const CARRIED := 30.0  ## metres

const KIND := "crew"

const SIGN_FAR := 90.0

var world  ## crew_world.gd
var jobs
var errand
var hiring
var barks
var hired
var loyalty  ## what they think of whoever leads them
var morale  ## how all of one player's people are, and quarrels among them
var gear  ## gear.gd: what each of them carries
var chatter
var posts
var camps  ## camps.gd: how they receive whoever comes, by who is with them
var ice
var words := {}
var may_fire := Callable()  ## (soldier, infected) -> bool, from whoever knows about rounds and orders
var guards_shoot := true  ## false: somebody else fires for the men who guard (docs/BODY.md, "What a scene in Defilade needs")
var listener := Callable()  ## hears everything the rules tell, for tests
var folk := {"west": [], "ru": []}  ## who stands around and talks

var _w
var _at_post := {}
var _to_keep := false  ## a job is paid or a man hired since the last safe moment was kept
var _state  ## the world's state itself, to notice when it was put back


func setup(w, kept := {}) -> void:
	_w = w
	var scene: Dictionary = w.scene.crew
	var part := func(name: String): return w.lib.of("rules/" + name).new()
	w.s.crew = {"men": {}, "trails": {}, "ways": {}, "holds": {}, "treats": {}, "at_counter": [], "guards": {}, "heard": {}, "sending": [], "sent": 0, "errands": {}, "at_list": []}
	errand = w.lib.of("rules/errand")
	world = part.call("crew_world")
	world.setup(w, self)
	words = words_of(w.lib, scene)
	var men: Dictionary = w.lib.json("data/hired")
	jobs = part.call("jobs")
	var work: Dictionary = w.lib.json("data/" + scene.jobs).duplicate(true) if scene.has("jobs") else {}
	for id in scene.get("no_jobs", []):
		work.erase(id)		# can't be done in this scene
	jobs.setup(world, work, words.talks)
	hiring = part.call("hiring")
	hiring.setup(world, men.men)
	barks = part.call("barks")
	barks.setup(world, words.barks)
	for id in men.men:
		barks.kin[id] = "any_" + men.men[id].faction
	hired = part.call("hired")
	hired.setup(world, barks, hiring, men.kinds, men.men)
	hired.sight = scene.get("sight", "owner")
	gear = part.call("gear")
	gear.setup(world, self, hired)
	hired.gear = gear
	loyalty = part.call("loyalty")
	loyalty.setup(world, hiring, barks, w.lib.json("data/loyalty"))
	loyalty.may_stay = _has_people
	morale = part.call("morale")
	morale.setup(world, hired, loyalty, w.lib.json("data/morale"), w.lib.json("data/quarrels"))
	morale.by_stove = world.by_stove
	hired.taken = morale.taken
	hired.bruised_aim = float(morale.data.bruised_aim)
	for id in scene.get("folk", {}):
		var one: Dictionary = scene.folk[id]
		world.put(id, one.merged({"name": words.names.get(id, ["", ""])[1]}))
		if one.get("talks", false):
			folk[one.side].append(id)
	jobs.folk = folk
	chatter = part.call("chatter")
	chatter.setup(world, words.chatter, folk)
	posts = part.call("posts")
	posts.setup(world, w.lib.json("data/posts"), scene.get("posts", {}))
	for post in scene.get("posts", {}).values():
		for id in post.men:
			_at_post[id] = true
	camps = part.call("camps")
	camps.cloths = posts.cloths
	camps.lead = func(hero: String): return led_by(hero)
	camps.setup(world, w.lib.json("data/camps"), scene.get("camps", {}))
	morale.tense = func(hero: String): return camps.camps.keys().any(func(id): return camps._of_known(id, hero).step > 1)
	for camp in camps.camps.values():
		for id in camp.men:
			_at_post[id] = true
	if scene.has("ice"):
		ice = part.call("ice")
		ice.setup(world, scene.ice, scene.deck)
	for name in _parts():
		w.s.crew[name] = _parts()[name].m
	w.s.crew.cloths = posts.cloths
	_state = w.s
	w.guests.append(self)
	var players: Array = w.players.map(func(p): return p.id)
	for id in kept.get("men", {}):
		if not men.men.has(id) or hiring.room() < 1:
			continue
		var one: Dictionary = kept.men[id]
		var player: String = one.player if one.player in players else players[0]
		var at: Vector2 = world.nearest_free(world.at(player) + Vector2.from_angle(w.rng.randf() * TAU) * 1.8)
		_place(id, at, world.look(player))
		hiring.m.hired[id] = player
		hired.join(id)
		var has = gear.whole(id, one.get("gear"))
		if has != null:
			has.merge({"busy": {}, "calls": "", "fetch": "", "mourned": false}, true)
			gear.m[id] = has
			gear._changed(id)
		var thinks = loyalty.whole(one.get("trust"))
		if thinks != null:
			thinks.last = {}		# the clock begins anew
			thinks.leaves = -1.0
			loyalty.m[id] = thinks
		hired.m[id].health = clampf(float(one.get("health", 100)), 20.0, 100.0)
		if one.get("bruised", false) is bool and one.get("bruised", false):
			hired.m[id].bruised = true
	for player in kept.get("moods", {}):
		if player in players:
			morale.of(player).is = clampf(float(kept.moods[player]), 0.0, 100.0)
			morale.of(player).band = morale.band_of(morale.of(player).is)
	# The world made its first copy before we were there
	w.saved.crew = w.s.crew.duplicate(true)


func keep() -> Dictionary:
	var out := {"men": {}, "moods": {}}
	for player in morale.m.squads:
		out.moods[player] = morale.m.squads[player].is
	for id in hiring.m.hired:
		var is_: String = hired.m[id].is if hired.m.has(id) else "dead"
		# whoever lies near somebody is carried along
		if is_ == "up" or is_ == "down" and _w.s.heroes.values().any(func(h): return h.at.distance_to(world.at(id)) < CARRIED):
			out.men[id] = {"player": hiring.m.hired[id], "health": hired.m[id].health if is_ == "up" else 20.0, "trust": loyalty.of(id).duplicate(true), "gear": gear.m[id].duplicate(true), "bruised": hired.m[id].get("bruised", false)}
	return out


## The words of a scene, with those for everybody whom one can win over.
static func words_of(lib, scene: Dictionary) -> Dictionary:
	var out: Dictionary = lib.json("data/" + scene.get("words", "echo_words"))
	for part in lib.json("data/recruits_words"):
		var more = lib.json("data/recruits_words")[part]
		if more is Dictionary:
			out[part] = more.merged(out.get(part, {}), true)
	return out


## One of the twenty stands there from now on.
func _place(id: String, at: Vector2, facing := 0.0) -> void:
	var one: Dictionary = men_data()[id]
	world.put(id, {"at": _w.plain(at), "facing": facing, "side": one.faction, "look": one.look, "name": words.names[id][1]})


func _parts() -> Dictionary:
	var all := {"jobs": jobs, "hiring": hiring, "barks": barks, "hired": hired, "loyalty": loyalty, "morale": morale, "gear": gear, "chatter": chatter, "posts": posts, "camps": camps}
	if ice != null:
		all.ice = ice
	return all


## The scene is over. We and the world hold on to each other, so nobody would ever be let go of otherwise.
func close() -> void:
	_w.guests.erase(self)
	world.crew = null
	for part in _parts().values():
		part.w = null
	hired.taken = Callable()
	hired.gear = null
	gear.crew = null
	morale.by_stove = Callable()
	morale.tense = Callable()


## Somebody's player is gone (rules/coming.gd): what they carried for a job lies there. Their people are the host's now, and
## whoever isn't near the host stays there until somebody comes for them.
func left(w, h: Dictionary) -> void:
	if not is_same(w.s, _state):
		_to_keep = false
		take_up()
	jobs.gone(h.id)
	for man in hiring.left(h.id):
		_handed(man, h.id)
	for list in [w.s.crew.treats, w.s.crew.trails, w.s.crew.ways]:
		list.erase(h.id)
	w.s.crew.at_counter.erase(h.id)
	w.s.crew.at_list.erase(h.id)
	morale.left(h.id, world.host())


## The world was put back to the last stove, or loaded: the rules go on with what lies in it now, and everybody stands there again.
func take_up() -> void:
	_link()
	_w.s.crew.holds = {}
	world._seats = {}
	for id in world.men:
		var man: Dictionary = world.men[id]
		_w.body.take(id)
		_w.body.put(id, "person", man.at, man.facing, man.look)
		if not man.up:
			_w.act(id, "down" if hired.m.has(id) and hired.m[id].is == "down" else "lie")


func _link() -> void:
	_state = _w.s
	for name in _parts():
		_parts()[name].m = _w.s.crew[name]
	posts.cloths = _w.s.crew.cloths
	camps.cloths = _w.s.crew.cloths


## ---- Saving in the middle (rules/keeping.gd). Nearly all of it lies in w.s.crew

func save() -> Dictionary:
	return {"reach": world._reach.duplicate(true)}


func unfit(from: Dictionary, s: Dictionary) -> String:
	var shape = _w.lib.of("rules/shape")
	var no: String = shape.wrong(from, save())
	_older(s)
	if no == "":
		no = shape.wrong(s.get("crew"), _w.s.crew)
	for name in _parts():
		if no == "" and not name in ["hired", "posts", "loyalty", "camps", "morale", "gear"]:
			no = shape.wrong(s.crew[name], _parts()[name].m)
	if no == "" and not world.men.is_empty():
		no = shape.each(s.crew.men, world.men.values()[0])
	if no == "":
		no = shape.each(s.crew.posts, posts.begins(0.0), posts.m.keys())
	if no == "":
		no = camps.wrong(s.crew.camps)
	if no == "":
		no = morale.wrong(s.crew.morale, s.crew.hired)
	if no == "":
		for id in s.crew.hired:
			if not men_data().has(id) or not s.crew.men.has(id):
				return "somebody hired whom nobody knows"
			if not s.crew.hired[id] is Dictionary or not s.crew.hired[id].get("order") in hired.ORDERS or not s.crew.hired[id].get("is") in ["up", "down", "dead"]:
				return "an order that nobody knows"
		if not s.crew.hired.is_empty():
			no = shape.each(s.crew.hired, hired.fresh(s.crew.hired.keys()[0]))
	if no == "":
		no = gear.wrong(s)
	return no


## A save from before there were twenty of them and a purse for each player.
func _older(s: Dictionary) -> void:
	if not s.get("crew") is Dictionary or not s.crew.get("hiring") is Dictionary or not s.crew.get("jobs") is Dictionary:
		return
	if not s.crew.hiring.has("gone"):
		s.crew.hiring.gone = []
	var rubles = s.crew.jobs.get("rubles")
	if rubles is int and rubles > 0:
		var each: Dictionary = _w.purse.shares(mini(rubles, 100000), s.heroes.keys())
		for id in each:
			_w.purse.change(s.heroes[id].purse, "rub", each[id], "before", "", 0.0)
	s.crew.jobs.erase("rubles")
	var thinks := {}
	for id in s.crew.get("loyalty") if s.crew.get("loyalty") is Dictionary else {}:
		var one = loyalty.whole(s.crew.loyalty[id]) if men_data().has(id) else null
		if one != null:
			thinks[id] = one
	s.crew.loyalty = thinks
	if not s.crew.has("camps"):
		s.crew.camps = camps.m.duplicate(true)
	if not s.crew.has("gear"):
		s.crew.gear = {}
	if not s.crew.has("morale"):
		s.crew.morale = morale.m.duplicate(true)


## Those who go with this player, dead ones left out.
func led_by(hero: String) -> Array:
	return hiring.living().filter(func(id): return hiring.m.hired[id] == hero)


func men_data() -> Dictionary:
	return hiring.men


func load(from: Dictionary, whole: bool) -> void:
	_link()
	world._reach = from.reach
	if not whole:
		take_up()


## ---- What the world calls (docs/BODY.md, "Further parts")

func tick(w, dt: float) -> void:
	if not is_same(w.s, _state):
		take_up()
	world.tick(dt)
	_hold_on(dt)
	_guard()
	_send()
	_treat(dt)
	jobs.tick(dt)
	morale.tick(dt)
	gear.tick(dt)
	hired.tick(dt)
	loyalty.tick(dt)
	_after_a_fight()
	chatter.m.eased = jobs.m.done >= 3 or not hiring.m.hired.is_empty()
	chatter.tick(dt)
	if not camps.camps.is_empty():
		camps.tick(dt)
		if posts.posts.is_empty():
			posts.lower_who_must()
	if not posts.posts.is_empty():
		posts.tick(dt)
	if ice != null:
		ice.tick(dt)
	for hero in jobs.m.hands:
		if jobs.pace(hero) < 1.0 and w.s.heroes.has(hero):
			w.s.heroes[hero].tired = true  # nobody runs with a pot of soup
	for hero in w.s.crew.at_counter.duplicate():
		if not _at_counter(hero):
			w.s.crew.at_counter.erase(hero)
	for h in w.s.heroes.values():
		if errand.due(w.s.crew.errands, h):
			var hand = at_hand(w, h)
			if hand != null and (hand.target == "crew" or hand.verbs[0].how == "part") and not hand.verbs[0].has("only_click"):
				w.wish(h.id, {"do": "use", "target": hand.target, "how": hand.verbs[0].how})
	if _to_keep and w.turn % 20 == 0 and _is_calm():
		_to_keep = false
		w.safe.keep(w, "")


## Three or more of them put down and nobody lost: that brings people together.
func _after_a_fight() -> void:
	if _w.turn % 10 != 0:
		return
	var heard: Dictionary = _w.s.crew.heard
	if world.alarmed():
		if not heard.has("fight_from"):
			heard["fight_from"] = [int(_w.count.ours), hiring.m.dead.size()]
	elif heard.has("fight_from"):
		if int(_w.count.ours) - int(heard.fight_from[0]) >= 3 and hiring.m.dead.size() == int(heard.fight_from[1]):
			loyalty.felt("held_on")
			for hero in world.heroes():
				morale.feels(hero, "held_on")
		heard.erase("fight_from")


## Whether somebody has people of their own around with whom they could stay.
func _has_people(id: String) -> bool:
	var at: Vector2 = world.at(id)
	return world.men.keys().any(func(o): return not hiring.m.hired.has(o) and world.men[o].up and world.men[o].side == men_data()[id].faction and world.men[o].at.distance_to(at) < 15.0)


## Those of one's people who see this place, and would think less of whoever does that there.
func _who_sees(what: String, at: Vector2, by: String) -> Array:
	if what == "":
		return []
	return hiring.living().filter(func(id): return world.is_up(id) and world.at(id).distance_to(at) < float(loyalty.data.sees) and _w.body.sees(world.at(id), at.move_toward(world.at(id), 0.8)) and loyalty.would(id, what, by) < 0.0)


func who_minds(h: Dictionary, what: String, at: Vector2) -> Array:
	return _who_sees(what, at, h.id).map(world.name_of)


func saw(h: Dictionary, what: String, at: Vector2) -> void:
	var who := _who_sees(what, at, h.id)
	loyalty.felt(what, h.id, "", who)
	if who.any(func(id): return hiring.m.hired[id] == h.id):
		morale.feels(h.id, what)


## Something done in front of one's people that moves all who see it.
func felt_by_all_near(what: String, h: Dictionary, at: Vector2, about: String) -> void:
	var who: Array = hiring.living().filter(func(id): return world.is_up(id) and world.at(id).distance_to(at) < float(loyalty.data.sees) and _w.body.sees(world.at(id), at.move_toward(world.at(id), 0.8)))
	loyalty.felt(what, h.id, about, who)
	if not who.is_empty():
		morale.feels(h.id, what, about)


## ---- What they carry, for rules/boots.gd and rules/things.gd

## Whether this is one of those whose things we keep: somebody's own people, and those of them who are dead.
func has_gear(id: String) -> bool:
	return gear.m.has(id) and hired.m.has(id)


func done(_w2, h: Dictionary, d: Dictionary) -> bool:
	if d.how != "farewell" or not has_gear(d.target):
		return false
	gear.farewell(h, d.target)
	return true


## A tin, opened where one's people stand around, is a meal for all of them.
func ate(h: Dictionary) -> void:
	var with: Array = led_by(h.id).filter(func(id): return world.is_up(id) and world.at(id).distance_to(h.at) < 8.0)
	if not with.is_empty():
		loyalty.felt("fed", h.id, "", with)
		morale.fed(h.id)


## Somebody goes with another player now. All hear it, so that nobody misses one of their own in a fight.
func _handed(man: String, from: String) -> void:
	var to: String = hiring.m.hired[man]
	if hired.m.has(man) and hired.m[man].is == "up":
		if world.at(man).distance_to(world.at(to)) > hired.SHOUTED / 2.0:
			hired.wait(man)
		else:
			hired.handed(man)
	_w.tell_all({"kind": "handed", "who": man, "name": world.name_of(man), "to": to, "from": from})


## Somebody comes along who was won over on the way. "" or why not.
func join(man: String, hero: String) -> String:
	if not hiring.take_on(man, hero):
		return "Twenty people follow you. More can't be led" if hiring.room() < 1 else "That doesn't work"
	if not world.men.has(man):
		_place(man, world.nearest_free(world.at(hero) + Vector2(1.6, 0.4)), world.look(hero))
	hired.join(man)
	_w.tell_all({"kind": "handed", "who": man, "name": world.name_of(man), "to": hero, "from": ""})
	return ""


## Whoever has worked for something doesn't lose it when all fall later on. Kept only while nobody is in trouble.
func _is_calm() -> bool:
	if hired.m.values().any(func(x): return x.is != "up"):
		return false  # or a man who lies there would be lost for good
	for h in _w.s.heroes.values():
		if h.state != "up" or not world.foes_near(h.at, 20.0).is_empty():
			return false
	return true


func ids() -> Array:
	return world.men.keys().filter(func(id): return not world.rides(id))


func shown(w, id: String) -> Dictionary:
	if not world.men.has(id):
		return {}
	var man: Dictionary = world.men[id]
	var state := "up"
	if not man.up:
		state = hired.m[id].is if hired.m.has(id) else "dead"
	elif w.s.crew.holds.has(id):
		state = "held"
	var look: Dictionary = man.look.merged(gear.look(id), true) if gear.m.has(id) else man.look
	if morale.is_in_it(id):
		look = look.merged({"weapon": "hands", "slung": str(look.get("weapon", ""))}, true)		# across the back
	return {"kind": "person", "look": look, "at": w.plain(man.at), "facing": snappedf(man.facing, 0.01), "act": w.acting(id), "state": state, "mood": 0, "name": man.name,
		"side": man.side}


func prey(_w2) -> Array:
	var out := []
	for id in world.men:
		if world.men[id].up and not world.rides(id):
			out.append({"id": id, "at": world.men[id].at, "loud": 0.0})
	return out


func caught(w, id: String, by: String) -> void:
	if not world.men.has(id) or not world.men[id].up or w.s.crew.holds.has(id):
		return
	var i: Dictionary = w.s.infected[by]
	w.s.crew.holds[id] = {"by": by, "health": i.health}
	i.reel = 99.0  # busy until it is over
	w.body.stop(by)
	w.act(by, "grab")


## Whoever is held gets hurt until the other one is hit, falls, or has won.
func _hold_on(dt: float) -> void:
	for id in _w.s.crew.holds.keys():
		var hold: Dictionary = _w.s.crew.holds[id]
		var i = _w.s.infected.get(hold.by)
		if i == null or i.state == "dead" or i.health < hold.health or not world.men[id].up:
			_w.s.crew.holds.erase(id)
			if i != null and i.state != "dead":
				i.reel = 1.2 if world.men[id].up else 3.0
				i.target = ""
				i.lost = 9.0
				i.state = "come"
				i.place = i.at
			continue
		hurt(id, HELD_HURTS * dt)


## Soldiers don't watch while one of them is being eaten. Men of a post and hired ones have rules of their own.
func _guard() -> void:
	if not guards_shoot or not world.alarmed():
		return
	var next: Dictionary = _w.s.crew.guards
	for id in world.men:
		if world.side(id) == "" or not world.men[id].up or _w.s.crew.holds.has(id) or hired.m.has(id) or _at_post.has(id) or _w.time < next.get(id, 0.0):
			continue
		next[id] = _w.time + GUARDS.every * (0.8 + 0.4 * world.roll())
		var best := ""
		var least: float = GUARDS.reach
		var at_: Vector2 = world.at(id)
		for foe in world.foes_near(world.at(id), GUARDS.reach):
			var far: float = world.at(foe).distance_to(world.at(id))
			if far < least and world.is_after(foe) and world.is_light_enough(at_, foe) and not world.wall_between(world.at(id), world.at(foe)):
				best = foe
				least = far
		if best == "" or may_fire.is_valid() and not may_fire.call(id, best):
			continue
		_w.body.turn(id, (world.at(best) - world.at(id)).angle(), 6.0)
		_w.act(id, "shoot", 0.4)
		world.noise(world.at(id), GUARDS.loud, "shot", id)
		var hits: bool = world.roll() < _w.scene.crew.get("hits", GUARDS.hits) * level().get("hits", 1.0)
		world.shows(id, best, world.at(best), hits)
		if hits:
			world.hit(best, GUARDS.harm, id)


func hurt(id: String, damage: float) -> void:
	if hired.m.has(id):
		hired.hurt(id, damage)
		return
	var man: Dictionary = world.men[id]
	man.health -= damage * float(level().get("hurts", 1.0))
	if man.up and man.health <= 0.0:
		man.up = false
		_w.body.stop(id)
		_w.act(id, "fall", 1.0)
		jobs.person_lost(id)


## A player at work on a man who is down goes on until he is up, or until they walk away.
func _treat(dt: float) -> void:
	for hero in _w.s.crew.treats.keys():
		var man: String = _w.s.crew.treats[hero]
		var h = _w.s.heroes.get(hero)
		if h == null or h.state != "up" or h.moved > 0.4:
			_w.s.crew.treats.erase(hero)
			continue
		match hired.triage(hero, man, _w.things.has(h, KIT) > 0, dt):
			"treating":
				_w.act(hero, "kneel")
			"up":
				_w.things.spend(h, KIT, 1)
				_w.s.crew.treats.erase(hero)
				_w.act(hero, "stand")
			"no_material":
				_w.s.crew.treats.erase(hero)
				_w.tell(hero, {"kind": "no", "text": "You have no triage kit"})
			_:
				_w.s.crew.treats.erase(hero)


## ---- What the rules tell

func told(what: String, more: Dictionary) -> void:
	if listener.is_valid():
		listener.call(what, more)
	if what in HEARD:
		_w.s.crew.heard[what] = true
		_w.s.crew.heard["%s %s" % [what, more.get("post", "")]] = true
	match what:
		"talk":
			var post: Dictionary = posts.posts[more.post]
			_w.course.do(_w, [{"talk": more.talk, "at": post.at, "hear": 60}], "")
		"man_down":
			world.men[more.who].up = false
			_w.act(more.who, "down")
		"man_up":
			world.men[more.who].up = true
			loyalty.felt("saved_me", "", "", [more.who])
			loyalty.felt("brought_back", more.by, more.who)
			morale.feels(more.by, "brought_back", more.who)
			morale.saved(more.who)
			_w.act(more.who, "rise", 1.0)
		"man_dead":
			_w.act(more.who, "lie")
			var with: bool = _w.s.heroes.values().any(func(h): return h.at.distance_to(world.at(more.who)) < CARRIED)
			loyalty.felt("recruit_died" if with else "left_behind", hiring.m.hired.get(more.who, ""), more.who)
			morale.feels(hiring.m.hired.get(more.who, ""), "recruit_died" if with else "left_behind", more.who)
		"rested":
			loyalty.felt("rested", more.to, "", more.who)
		"mood":
			_w.tell(more.to, {"kind": "mood", "is": more["is"], "worse": more.worse})
		"quarrel":
			for h in _w.s.heroes.values():
				if h.state != "dead" and (h.at.distance_to(world.at(more.west)) < hired.SHOUTED):
					_w.tell(h.id, {"kind": "quarrel", "who": [world.name_of(more.west), world.name_of(more.ru)], "is": more["is"]})
		"trust":
			_w.tell(more.to, {"kind": "trust", "who": more.who, "name": world.name_of(more.who), "band": more.band})
		"leaves":
			_w.tell_all({"kind": "handed", "who": more.who, "name": world.name_of(more.who), "to": "", "from": more.to})
			morale.gone(more.who)
			hiring.let_go(more.who)
			hired.m.erase(more.who)
			loyalty.m.erase(more.who)
			gear.m.erase(more.who)
			for hero in _w.s.crew.treats.keys():
				if _w.s.crew.treats[hero] == more.who:
					_w.s.crew.treats.erase(hero)
			world.stop(more.who)
		"send_foe":
			_send_foe(more.to)
		"hands":
			for id in jobs.m.jobs:
				if more.by in jobs.m.jobs[id].get("who", []) or jobs.m.hands.get(more.by, {}).get("job", "") == id:
					_job({"job": id, "is": "part"})
			_w.tell_all({"kind": "hands", "who": more.by, "what": more.what})
		"job":
			_job(more)
		"nod":
			_w.tell_who_sees(world.at(more.who), {"kind": "nod", "who": more.who})
		"called":
			_w.tell(more.to, {"kind": "called", "who": more.who, "side": more.side, "at": _w.plain(more.near)})
		"not_heard":
			_w.tell(more.by, {"kind": "no", "text": "Too far to hear you"})
		"ice_cracks":
			_w.tell_all({"kind": "noise", "what": "ice", "at": _w.plain(more.at), "off": 0.0, "loud": 1.0})
		"called_out":
			if more.stance != "open":
				for h in _seen_by(more.post) if posts.posts[more.post].get("asks", false) else []:
					if h.get("car", "") == "" and h.want.get("kind", "") == "go":		# anybody stops when a rifle points at them
						_w.wish(h.id, {"do": "hold"})
				_to_seen(more.post, "He has seen you. Stand still or go back")
		"warning_shot":
			_to_seen(more.post, "That shot was a warning. Stand still or go back")
		"stance":
			if more["is"] == "hostile":
				_to_seen(more.post, "They take you for enemies. Get out of their sight")
		"may_pass":
			if posts.posts[more.post].get("asks", false) or posts.posts[more.post].has("fights"):
				_to_seen(more.post, "They let you pass")
		"listens":
			_w.wish(more.to, {"do": "hold"})
			_w.tell(more.to, {"kind": "no", "text": "He listens. Stand still"})
		"listens_no_more":
			_w.tell(more.to, {"kind": "no", "text": "You came closer. He has stopped listening"})
		"heard_truth":
			_w.tell(more.to, {"kind": "no", "text": "They hold their fire. Now tell the other side"})
		"post_shoots":
			_shot_at(more.at)
		"camp":
			_w.s.crew.heard["camp %s %s" % [more.camp, more["is"]]] = true
			_w.tell(more.to, {"kind": "camp", "id": more.camp, "name": camps.camps[more.camp].get("name", more.camp), "is": more["is"], "why": more.why})
		"camp_warns":
			_w.tell(more.to, {"kind": "no", "text": "That shot was a warning. They fire if you come closer" if more.shot else words.camps.warns.get(camps.army(more.camp), words.camps.warns.town)})
		"camp_heard":
			_w.tell(more.to, {"kind": "camp_heard", "who": world.name_of(more.who)})
			loyalty.felt("spoke_for_us", more.to, "", led_by(more.to))
		"camp_shoots":
			_shot_at(more.at)
			loyalty.felt("shot_at_a_camp", hiring.m.hired.get(more.at, more.at), "", led_by(hiring.m.hired.get(more.at, more.at)))
			morale.feels(hiring.m.hired.get(more.at, more.at), "shot_at_a_camp")
		"camp_turns":
			for h in _w.s.heroes.values():
				if h.state != "dead":
					_w.tell(h.id, {"kind": "no", "text": "%s: they are your enemies now, all of you. Get away" % camps.camps[more.camp].get("name", more.camp)})
		"camp_listens", "camp_fell":
			pass
		"counter", "cloth", "peace", "truce", "post_fell":
			pass  # stands in the view, or the course asks for it


func _shot_at(who: String) -> void:
	var h = _w.s.heroes.get(who)
	if h != null and h.state == "up" and _w.time > float(_w.s.crew.heard.get("shot_at", 0.0)):
		_w.s.crew.heard["shot_at"] = _w.time + 6.0
		_w.tell(h.id, {"kind": "no", "text": "They shoot at you. Hold up the white cloth, or get away" if world.carries(h.id, "white_cloth") else "They shoot at you. Get away"})


## An infected one has fallen (rules/infected.gd). A camp that sees it remembers who helped.
func foe_fell(at: Vector2, by: String) -> void:
	camps.foe_fell(at, by)


func _seen_by(post: String) -> Array:
	return posts.m[post].get("sees", []).filter(func(id): return _w.s.heroes.has(id)).map(func(id): return _w.s.heroes[id])


func _to_seen(post: String, text: String) -> void:
	for h in _seen_by(post):
		_w.tell(h.id, {"kind": "no", "text": text})


## Somebody has told of a job: it stands among the goals from then on, and goes when it is done or lost.
func _job(more: Dictionary) -> void:
	if more["is"] == "not_here" and words.get("job_spots", {}).has(more.spot):
		_w.tell(more.by, {"kind": "no", "text": "%s: nothing wrong there" % words.job_spots[more.spot]})
	var id: String = "job_" + more.job
	var goals: Array = _w.s.goals
	var mine: Array = goals.filter(func(g): return g.id == id and not g.done)
	match more["is"]:
		"taken", "step", "part":
			var text: String = words.jobs.get(more.job, more.job)
			var now: Dictionary = jobs.m.jobs[more.job]
			var steps: Array = words.get("job_steps", {}).get(more.job, [])
			if int(now.step) >= 0 and int(now.step) < steps.size():
				text += ": " + steps[now.step].format({"n": int(now.get("brought", 0)) + 1, "of": int(jobs._step(more.job).get("times", 1))})
			if now.get("who", []).any(func(h): return jobs.m.hands.get(h, {}).get("job", "") == more.job) and words.get("job_holds", {}).has(more.job):
				text = "%s: %s" % [words.jobs.get(more.job, more.job), words.job_holds[more.job]]
			if not mine.is_empty():
				mine[0].text = text
			elif more["is"] == "taken":
				goals.append({"id": id, "text": text, "done": false, "side": true})
		"done":
			_to_keep = true
			var giver: String = jobs.jobs[more.job].giver
			loyalty.felt("job_" + (world.men[giver].side if world.men.has(giver) and world.men[giver].side != "" else "town"), more.by[0] if not more.by.is_empty() else "")
			for g in mine:
				g.done = true
		"lost", "left":
			for g in mine if more["is"] == "lost" or jobs.m.jobs[more.job].who.is_empty() else []:
				goals.erase(g)
	_w.tell_all({"kind": "job", "id": more.job, "is": more["is"]})


func _send_foe(to: String) -> void:
	var from: Array = _w.scene.crew.get("comes_from", [])
	if from.is_empty():
		return
	var id: String = _w.new_id("comes")
	var at: Vector2 = _w.from_plain(from[int(_w.rng.randf() * from.size()) % from.size()])
	_w.infected.add(_w, {"id": id, "kind": "stander", "at": world.nearest_free(at), "facing": 0.0})
	var i: Dictionary = _w.s.infected[id]
	_w.infected.wake(_w, i)
	i.place = world.place(to)


## A name in the middle of a sentence: "Talk to the woman", but "Talk to Kostya".
static func _amid(called: String) -> String:
	return "the " + called.trim_prefix("The ") if called.begins_with("The ") else called


## ---- What a player may do here

func _at_counter(hero: String) -> bool:
	if not world.has_place("counter") or not world.is_up(hero):
		return false
	var at: Vector2 = world.at(hero)
	return at.distance_to(world.place("counter")) < 3.5 or hiring.waiting().any(func(id): return world.is_there(id) and world.at(id).distance_to(at) < jobs.NEAR)


## What a right click can mean: whoever has work, where it goes on, and whoever can be hired.
func _things(h: Dictionary) -> Array:
	if jobs.m.hands.has(h.id):
		return []		# what is carried is put down by itself where it belongs
	var out: Array = jobs.signs(h.id).map(func(s): return s[0])
	for f in morale.m.fights.values():
		out.append([(world.at(f.west) + world.at(f.ru)) / 2.0, 1.8])
	for id in _w.trade.traders(_w):
		if world.is_there(id):
			out.append(world.at(id))
	if world.has_place("counter") and not hiring.waiting().is_empty():
		out.append([world.place("counter"), 3.4])
		out.append_array(hiring.waiting().filter(func(id): return world.is_there(id)).map(func(id): return world.at(id)))
	return out


## In the form of `at_hand`. null: nothing of ours here.
func at_hand(w, h: Dictionary):
	for id in hired.m:
		if hired.m[id].is == "down" and h.at.distance_to(world.at(id)) < 2.2:
			return {"target": id, "label": world.name_of(id), "verbs": [_verb("triage", "Get him up", float(hired.kind(id).triage), w.things.has(h, KIT) > 0, "You have no triage kit")]}
	var quarrel: Dictionary = morale.heard(h.id)
	if not quarrel.is_empty() and h.at.distance_to(Vector2(quarrel.at[0], quarrel.at[1])) <= float(morale.data.fight.reach):
		return {"target": quarrel.who[0], "label": " and ".join(quarrel.names), "verbs": [_verb("part", "Break it up", float(morale.data.fight.words_apart if quarrel.step == "words" else morale.data.fight.apart))]}
	var verbs := []
	var label := ""
	var asked := {}
	for o in jobs.offers(h.id):
		var giver: String = jobs.jobs[o.job].giver
		if o.do == "stop":
			continue		# whoever walks away stops
		if o.do == "ask":
			if asked.has(giver):
				continue	# one thing after the other
			asked[giver] = true
		if o.do == "leave" and (h.at.distance_to(world.at(giver)) > jobs.NEAR or jobs.m.hands.has(h.id) or world.time - float(jobs.m.jobs[o.job].get("since", -9.0)) < 5.0):
			continue		# whoever gives a job up tells the one it is for
		if o.do == "put_down" and h.moved > 0.1:
			continue
		var seconds := 0.0
		if o.do in ["work", "look"]:
			seconds = float(jobs._step(o.job).get("seconds", 0.0))
		verbs.append(_verb(_key(o), _says(o), seconds))
		if o.do in ["leave", "put_down"]:
			verbs[-1].only_click = true		# no key: nobody gives up a job or puts a thing down because they press the usual one
		if label == "":
			label = words.jobs.get(o.job, "") if o.do != "ask" else world.name_of(jobs.jobs[o.job].giver)
	for o in _offers(h.id):
		verbs.append(_verb("post " + _key(o), words.do.get(o.do, o.do), 0.0))
		if label == "":
			label = "The white cloth" if o.do in ["raise", "lower"] else "The soldiers there"
	if _at_counter(h.id) and h.id not in w.s.crew.at_counter and not hiring.waiting().is_empty():
		verbs.append(_verb("counter", words.do.counter, 0.0))
	var trader: String = w.trade.near(w, h)
	if trader != "" and h.trade.is_empty():
		verbs.append(_verb("trade " + trader, words.do.trade.format({"name": _amid(w.trade.data(w, trader).name)}), 0.0))
		if label == "":
			label = w.trade.data(w, trader).name
	verbs = verbs.filter(func(v): return not v.has("only_click")) + verbs.filter(func(v): return v.has("only_click"))
	return null if verbs.is_empty() else {"target": "crew", "label": label, "verbs": verbs}


func _verb(how: String, label: String, seconds: float, can := true, why := "") -> Dictionary:
	return {"how": how, "label": label, "seconds": seconds, "loud": 0.0, "can": can, "why": "" if can else why}


## What one can do about soldiers nearby. The white cloth helps at a post and at a camp alike, and is offered once.
func _offers(hero: String) -> Array:
	var out: Array = posts.offers(hero)
	return out if out.any(func(o): return o.do in ["raise", "lower"]) else out + camps.offers(hero)


## An offer as one text, so that a wish names exactly this one.
func _key(o: Dictionary) -> String:
	return " ".join([o.do, o.get("job", o.get("post", "")), o.get("spot", ""), o.get("way", "")]).strip_edges()


func _says(o: Dictionary) -> String:
	if o.do == "choose":
		return o.text
	return str(words.do.get(o.do + "_" + o.get("what", o.job), words.do.get(o.do, o.do))).format({"job": words.jobs.get(o.job, o.job), "pay": "%d %s" % [int(o.get("pay", 0)), words.money.get(o.get("money", "rub"))],
		"giver": _amid(world.name_of(jobs.jobs[o.job].giver))})


## An order for several (`who`: ids with commas between). Hired men get theirs here. The first one of all gets the place that was
## named, and `what.at` becomes the place of the player's own person. {"no": ""} if one of the men heard it, {} without any men.
func order(_w2, h: Dictionary, what: Dictionary) -> Dictionary:
	var mine: Array = hiring.men_of(h.id).filter(func(id): return hired.m.has(id) and hired.m[id].is == "up")
	var who: Array = Array(str(what.who).split(",", false)).filter(func(id): return id == h.id or id in mine)
	var men := who.filter(func(id): return id != h.id)
	if men.is_empty():
		return {}
	var do := str(what.get("do", ""))
	var target := str(what.get("target", ""))
	# two of them are at each other: they hear nothing, and somebody else can be sent to part them
	var free: Array = men.filter(func(id): return not morale.taken(id))
	if free.is_empty():
		return {"no": "They don't listen. Go there and break it up"}
	men = free
	if do == "use" and _w.s.things.has(target) and not h.id in who:
		return {"no": gear.fetch(h, men, target)}
	for id in men:
		gear.m[id].calls = ""
		gear.m[id].fetch = ""
	var parts := _sent_to_part(h, do, target, what.get("at", Vector2.INF))
	if parts != "" and (do == "help" or not h.id in who):
		men.sort_custom(func(a, b): return world.at(a).distance_squared_to(world.at(parts)) < world.at(b).distance_squared_to(world.at(parts)))
		return {"no": "" if world.at(h.id).distance_to(world.at(men[0])) <= hired.SHOUTED and morale.send(men[0], parts) else "Too far to hear you"}
	var to: Variant = what.get("at", Vector2.INF)
	var how := ""
	match do:
		"follow":
			how = "come"
		"fire", "hold_fire", "hold":
			how = do
			to = Vector2.INF
		"go", "attack":
			if target == "" or do == "go":
				if not to.is_finite():
					return {"no": "Where to?"}
				to = hired.places(who.filter(func(id): return id == h.id or id in men), to)
				what.at = to.get(h.id, what.at)
			elif not world.is_foe(target) and not world.is_against(target) and not (world.is_body(target) and h.seen.has(target)):
				return {"no": "You don't see that"}
			how = "hold" if do == "go" else do
		"look":
			if not what.has("at"):
				return {"no": ""}
			how = "watch" if what.get("keep", false) == true else "eyes"
		"help":
			if not world.needs_help(target):
				return {"no": "Do that yourself"}
			men.sort_custom(func(a, b): return world.at(a).distance_squared_to(world.at(target)) < world.at(b).distance_squared_to(world.at(target)))
			men = [men[0]]
			how = "help"
		"counter":
			return {}
		_:
			return {"no": "Do that yourself"}
	return {"no": "" if not hired.order(h.id, men, how, to, target, what.get("run")).is_empty() else "Too far to hear you"}


## One of two who are at each other, if an order means them. "" if not.
func _sent_to_part(_h: Dictionary, do: String, target: String, at) -> String:
	if not do in ["help", "go"]:
		return ""
	if do == "help":
		return target if morale.is_in_it(target) else ""
	for f in morale.m.fights.values():
		if at is Vector2 and at.distance_to((world.at(f.west) + world.at(f.ru)) / 2.0) < 1.8:
			return f.west
	return ""


## null: isn't about the crew, the world goes on with it.
func wish(w, h: Dictionary, what: Dictionary):
	errand.note(w.s.crew.errands, h, what, _things(h) if what.get("do", "") == "go" else [])
	var how: String = what.get("how", "")
	if str(what.get("do", "")) == "boot" and how == "open":
		return gear.call_over(h, str(what.get("target", "")))
	match str(what.get("do", "")):
		"counter":
			return _counter(h, how, str(what.get("target", "")), str(what.get("to", "")))
		"squad":
			return _squad(h, how, str(what.get("target", "")), str(what.get("to", "")))
		"use":
			var target: String = what.get("target", "")
			if hired.m.has(target) and hired.m[target].is == "up":
				return "" if h.state == "up" and world.at(h.id).distance_to(world.at(target)) <= float(morale.data.fight.reach) + 0.6 and morale.step_in(h.id, target) else "Go there first"
			if hired.m.has(target) and hired.m[target].is == "dead":
				return null
			if hired.m.has(target):
				w.s.crew.treats[h.id] = target
				world.stop(h.id)
				return ""
			if target != "crew":
				return null
			if h.state != "up":
				return "Not now"
			if how.begins_with("trade "):
				var no: String = w.trade.open(w, h, how.trim_prefix("trade "))
				if no == "":
					w.s.crew.at_counter.erase(h.id)		# one table at a time
				return no
			if how == "counter":
				if _at_counter(h.id) and h.id not in w.s.crew.at_counter:
					w.trade.close(w, h)
					w.s.crew.at_counter.append(h.id)
					w.s.crew.heard["counter"] = true
				return ""
			for o in jobs.offers(h.id):
				if _key(o) == how or how == "":
					world.stop(h.id)
					jobs.wish(h.id, o)
					return ""
			for o in _offers(h.id):
				if "post " + _key(o) == how:
					if o.do == "raise":
						posts.raise(h.id)
					else:
						posts.wish(h.id, o)
					return ""
			return "Not here"
		"go", "attack", "help":
			w.s.crew.treats.erase(h.id)
	return null


## The list of everybody who comes along. All can read it, the host says who goes with whom, wherever they are.
func _squad(h: Dictionary, how: String, man: String, hero: String) -> String:
	var list: Array = _w.s.crew.at_list
	match how:
		"open":
			if h.id not in list:
				list.append(h.id)
		"close":
			list.erase(h.id)
		"share":
			return gear.share_out(h) if h.state == "up" else "Not now"
		"move", "even":
			if h.id != world.host():
				return "The host decides that"
			var was: Dictionary = hiring.m.hired.duplicate()
			if how == "even":
				if hiring.living().is_empty():
					return "Nobody goes with you yet"
				hiring.even(h.id)
			elif not hiring.hand_on(h.id, man, hero):
				return "That doesn't work"
			for id in was:
				if hiring.m.hired[id] != was[id]:
					_handed(id, was[id])
		_:
			return "That doesn't work"
	return ""


## Whoever isn't the host reads of other players' people only who they are and with whom they go: the rest they don't see.
func _list(h: Dictionary) -> Dictionary:
	var all := []
	for id in hiring.living():
		var lead: String = hiring.m.hired[id]
		var one := {"id": id, "name": world.name_of(id), "skill": str(words.roles.get(id, "")), "side": men_data()[id].faction, "to": lead}
		if h.id in [lead, world.host()] and hired.m.has(id):
			one["is"] = hired.m[id].is
			one.health = roundi(hired.m[id].health)
			one.at = _w.plain(world.at(id))
			one.order = hired.m[id].order
			one.trust = loyalty.view(id)
			one.bruised = hired.m[id].get("bruised", false)
			one.needs = gear.needs(id)
		all.append(one)
	return {"people": all, "most": hiring.MOST, "host": world.host()}


func _counter(h: Dictionary, how: String, man: String, hero: String) -> String:
	if not _at_counter(h.id):
		return "Not from here"
	var yes := true
	match how:
		"pick", "drop":
			yes = hiring.pick(h.id, man, how == "pick")
		"give":
			yes = hiring.give(h.id, man, hero)
		"buy":
			var got: Dictionary = hiring.buy(h.id)
			yes = not got.is_empty()
			for id in got:
				hired.join(id)
			_to_keep = _to_keep or yes
			_w.count.hired = int(_w.count.get("hired", 0)) + got.size()
			if yes:
				_w.s.crew.at_counter = []
		"close":
			hiring.close(h.id)
			_w.s.crew.at_counter.erase(h.id)
		_:
			yes = false
	return "" if yes else "That doesn't work"


## For `me` in the view: one's men, what one carries, the purse, and the counter while one stands at it.
func me(w, h: Dictionary) -> Dictionary:
	var out := {}
	var men := []
	for id in hiring.men_of(h.id):
		if hired.m.has(id) and hired.m[id].is != "dead":
			var now: Dictionary = hired.m[id]
			men.append({"id": id, "name": world.name_of(id), "does": "watch" if now.get("watch", false) else now.order, "fire": now.fire, "health": roundi(now.health), "is": now.is,
				"left": snappedf(now.left, 0.1), "bruised": now.get("bruised", false), "rounds": gear.loaded(id), "most": gear.spare(id), "gun": gear.m[id].weapon.get("id", ""), "needs": gear.needs(id), "at": w.plain(world.at(id)),
				"target": now.target, "trust": loyalty.view(id), "to": w.plain(now.at) if now.order in ["hold", "attack"] and world.at(id).distance_to(now.at) > 1.0 else null})
	if not men.is_empty():
		out.men = men
		out.mood = morale.view(h.id)
	var quarrel: Dictionary = morale.heard(h.id)
	if not quarrel.is_empty():
		out.quarrel = quarrel
	if h.id in w.s.crew.at_list:
		out.squad = _list(h)
	if jobs.m.hands.has(h.id):
		out.hands = jobs.m.hands[h.id].what
	if morale.share(h.id) >= 0.0:
		out.doing = {"what": "work", "label": "Break it up", "share": snappedf(morale.share(h.id), 0.01), "target": ""}
	elif jobs.m.busy.has(h.id):
		out.doing = _work(h.id)
	else:
		for id in jobs.m.jobs:
			var step: Dictionary = jobs._step(id) if h.id in jobs.m.jobs[id].get("who", []) and jobs.m.jobs[id].is == "open" else {}
			if step.get("do", "") == "guard" and world.at(h.id).distance_to(world.place(step.at)) <= float(step.get("near", 12.0)):
				out.doing = {"what": "guard", "label": words.jobs.get(id, ""), "share": snappedf(clampf(float(jobs.m.jobs[id].get("worked", 0.0)) / float(step.seconds), 0.0, 1.0), 0.01), "target": ""}
	var signs := []
	for s in jobs.signs(h.id):
		signs.append([w.plain(s[0]), "%s has work" % world.name_of(jobs.jobs[s[1]].giver) if s[2] == "giver" else str(words.get("job_spots", {}).get(s[3] if s.size() > 3 else "", words.jobs.get(s[1], s[1]))), s[2] == "next"])
	if world.has_place("counter") and not hiring.waiting().is_empty():
		signs.append([w.plain(world.place("counter")), "Men for hire", false])
	# a thing that everybody needs says so, until this player has it: "sign" at a spot of the scene. Not from the next town
	for x in w.s.spots.values():
		if x.has("sign") and x.at.distance_to(h.at) < SIGN_FAR and not w.things.is_empty_for(w, h, x) and not x.holds.all(func(t): return w.things.has(h, t.thing) > 0):
			signs.append([w.plain(x.at), x.sign, true])
	if not signs.is_empty():
		out.signs = signs
	if h.id in w.s.crew.at_counter:
		out.counter = hiring.view()
	if posts.cloths.has(h.id):
		out.cloth = true
	var near: Array = camps.seen(h.id)
	if not near.is_empty():
		out.camps = near
	return out


## What somebody has in both arms.
func carried(hero: String) -> String:
	return jobs.m.hands[hero].what if jobs.m.hands.has(hero) else ""


## The work somebody is at, for the bar.
func _work(hero: String) -> Dictionary:
	var busy: Dictionary = jobs.m.busy[hero]
	var step: Dictionary = jobs._step(busy.job)
	var share := float(jobs.m.jobs[busy.job].get("worked", 0.0)) / maxf(float(step.get("seconds", 3.0)), 0.1)
	if busy.has("left"):
		share = 1.0 - float(busy.left) / maxf(float(step.get("seconds", 3.0)), 0.1)
	return {"what": "work", "label": words.jobs.get(busy.job, ""), "share": snappedf(clampf(share, 0.0, 1.0), 0.01), "target": ""}


## The eyes of one's men: [{who, x, z, look, width, far, ear, owner, sight, can_see}].
func eyes(player: String) -> Array:
	var out: Array = hired.eyes(player)
	for e in out:
		e.width = deg_to_rad(e.width)     # the rules count in radians
	return out


## ---- The scene's course

## `when`: "post": [post, "may_pass" and the like], "peace": true, "job": [id, "open" | "done" | "lost"], "hired": so many, "counter": true once somebody saw who can be hired
func when(_w2, k: String, v):
	match k:
		"job":
			return jobs.m.jobs.get(v[0], {}).get("is", "") == v[1]
		"post":
			return _w.s.crew.heard.has("%s %s" % [v[1], v[0]])
		"camp":		# [camp, "open" | "wary" | "on_edge"]: somebody was received there like that
			return _w.s.crew.heard.has("camp %s %s" % [v[0], v[1]])
		"counter":
			return _w.s.crew.heard.has("counter")
		"peace":
			return _w.s.crew.heard.has("peace")
		"hired":
			return hiring.m.hired.size() >= int(v)
	return null


## `do`: {"happened": event} for a job that waits for one, {"give": thing, "near": [x, z, metres]} to whoever stands there,
## {"send": how many, "each_more": for each further player, "from": [[x, z]], "to": [x, z], "within": seconds, "kinds": [kind for each in turn]}
func do(w, d: Dictionary, who: String) -> bool:
	if d.has("happened"):
		jobs.happened(d.happened, world.heroes())
	elif d.has("give"):
		for h in w.on_their_feet():
			if h.id == who or h.at.distance_to(Vector2(d.near[0], d.near[1])) <= d.near[2]:
				w.things.give(w, h, d.give, 1)
				break
	elif d.has("joins"):		# {"joins": one of the twenty, "to": player}, or whoever has set it off
		join(d.joins, str(d.get("to", who if w.s.heroes.has(who) else world.host())))
	elif d.has("quarrel"):		# {"quarrel": [Western one, Russian one], "about": what has happened}, for a scene that wants one
		morale.begin(d.quarrel[0], d.quarrel[1], str(hiring.m.hired.get(d.quarrel[0], world.host())), str(d.get("about", "")))
	elif d.has("mood"):		# {"mood": 0 to 100} for everybody's people
		for hero in world.heroes():
			morale.of(hero).is = clampf(float(d.mood), 0.0, 100.0)
	elif d.has("camp_helped"):		# {"camp_helped": army, "much": so many times as shooting one infected}
		camps.helped(d.camp_helped, int(d.get("much", 5)))
	elif d.has("shut"):
		w.doors.swing(w, d.shut, false, "")
	elif d.has("send"):
		var many := maxi(1, roundi((int(d.send) + int(d.get("each_more", 0)) * (w.players.size() - 1)) * float(level().get("send", 1.0))))
		for i in many:
			w.s.crew.sending.append({"at": w.time + float(d.get("within", 0.0)) * i / many, "from": d.from[i % d.from.size()], "to": d.to,
				"kind": d.kinds[i % d.kinds.size()] if d.has("kinds") else "stander"})
	else:
		return false
	return true


## What the scene changes at the level that is played: {"send": share of those who are sent, "awake": so many of them at once for a
## lone player, "awake_more": for each further one, "hits": times how often soldiers hit, "hurts": times what hurts them}. Asked anew each time, because the level may change in a match.
func level() -> Dictionary:
	return _w.scene.get("crew", {}).get("levels", {}).get(str(_w.s.get("level")), {})


func most_awake() -> int:
	var l := level()
	return mini(AWAKE_MOST, int(l.awake) + int(l.get("awake_more", 0)) * (_w.players.size() - 1)) if l.has("awake") else AWAKE_MOST


## Whoever is due comes once there is room. Nobody is left out, so a wave with little room takes longer.
func _send() -> void:
	if _w.s.crew.sending.is_empty() or _w.turn % 4 != 0:
		return
	var room: int = most_awake() - _w.s.infected.values().filter(func(i): return _w.infected.is_awake(i)).size()
	for one in _w.s.crew.sending.duplicate():
		if room > 0 and _w.time >= one.at:
			room -= 1
			_w.s.crew.sending.erase(one)
			_w.s.crew.sent += 1
			var id := "sent_%d" % _w.s.crew.sent
			var at := Vector2(one.from[0], one.from[1]) + Vector2(_w.rng.randf_range(-1.5, 1.5), _w.rng.randf_range(-1.5, 1.5))
			_w.infected.add(_w, {"id": id, "kind": one.kind, "at": world.nearest_free(at), "facing": 0.0,
				"look": {"clothes": ["coat_grey", "work_blue", "soldier", "soldier_east"][_w.rng.randi() % 4]}})
			_w.infected.wake(_w, _w.s.infected[id])
			_w.s.infected[id].place = Vector2(one.to[0], one.to[1])
