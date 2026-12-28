extends RefCounted
## The Liar: looked at, he lies like the dead around him. While nobody looks he crawls to whoever is nearest, without a
## sound, and holds their legs. One blow ends it. Noise means nothing to him, and nobody is told what he is: until he moves
## in front of somebody he is shown as a dead one.
## States: lying (still), come (crawls), grab, dead.


static func tick(w, i: Dictionary, dt: float, think: bool) -> void:
	if i.state == "dead":
		return
	if i.reel > 0.0:
		i.reel -= dt
		return
	if i.state == "grab":
		var h = w.s.heroes.get(i.target)
		if h != null and h.state == "grabbed" and i.id in h.held:
			return
		_still(w, i)
	elif i.state != "lying" and i.state != "come":
		_still(w, i)            # was torn off, or hit
	if is_looked_at(w, i.at):
		_still(w, i)
		return
	if think or i.state == "come":
		_on(w, i, dt)


## In somebody's cone. Close by, people notice what is behind them, too, and that doesn't stop him: it is their warning.
static func is_looked_at(w, at: Vector2) -> bool:
	for h in w.s.heroes.values():
		if h.state == "dead" or h.get("car", "") != "":
			continue
		var c: Dictionary = h.get("cone", {})
		if absf(angle_difference(h.facing, (at - h.at).angle())) < float(c.get("wide", 1.7)) / 2.0 and w.sight.is_in_sight(w, h, at):
			return true
	return false


static func _still(w, i: Dictionary) -> void:
	if i.state != "lying":
		i.state = "lying"
		i.reach = 0.0
		i.target = ""
		w.body.stop(i.id)
		w.act(i.id, "fall")


static func _on(w, i: Dictionary, dt: float) -> void:
	var kind: Dictionary = w.kinds[i.kind]
	var best = null
	var least: float = kind.see
	for h in w.s.heroes.values():
		if h.state == "up" and h.get("car", "") == "" and h.at.distance_to(i.at) < least:
			least = h.at.distance_to(i.at)
			best = h
	if best == null:
		_still(w, i)
		return
	if least > w.numbers.fight.grab_reach:
		i.state = "come"
		i.target = best.id
		i.reach = maxf(0.0, i.reach - dt)
		w.body.go(i.id, best.at, kind.walk * i.pace)
		w.act(i.id, "crawl")
		return
	w.body.stop(i.id)
	if best.rest > 0.0 or not w.body.sees(i.at, best.at) or best.held.size() >= int(w.lv("holders")):
		return
	if i.reach == 0.0:
		w.noise.only_players(w, "cloth", i.at, 5.0, i.id)      # a hand on the boot: a moment to react, always
	i.reach += dt
	if i.reach >= kind.aim:
		i.reach = 0.0
		i.state = "grab"
		i.target = best.id
		w.act(i.id, "grab")
		w.fight.held(w, best, i.id)
