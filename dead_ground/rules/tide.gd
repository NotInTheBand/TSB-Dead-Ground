extends RefCounted
## The Tide: one mind for all who come from elsewhere. A scene gives it a budget, and with 0 nobody ever comes.
##   "tide": {"budget": 40, "awake_most": 25, "from": [[x, z], ...], "to": [x, z], "group": [2, 4], "pause": [12, 25], "wave": 30, "rest": 20,
##            "flag": "begins once this flag is set", "each_player": 0.5}
## It sends groups while a wave lasts, then rests so that people can breathe, and never lets anybody appear where a player
## could see it.


static func setup(w) -> void:
	var t: Dictionary = w.numbers.tide.duplicate(true)
	t.merge(w.scene.get("tide", {}), true)
	t.left = roundi(t.get("budget", 0) * (1.0 + t.get("each_player", 0.5) * (w.players.size() - 1)))
	t.next = 0.0
	t.wave_left = float(t.wave)
	t.resting = false
	w.s.tide = t


## A story step can give it more: "do": [{"tide": 20}].
static func add(w, n: int) -> void:
	w.s.tide.left += n


static func tick(w, dt: float) -> void:
	var t: Dictionary = w.s.tide
	if t.left <= 0 or t.get("from", []).is_empty() or (t.has("flag") and not w.s.flags.has(t.flag)):
		return
	t.wave_left -= dt
	if t.wave_left <= 0.0:
		t.resting = not t.resting
		t.wave_left = float(t.rest if t.resting else t.wave)
	t.next -= dt
	if t.resting or t.next > 0.0:
		return
	var awake := 0
	for i in w.s.infected.values():
		if w.infected.is_awake(i):
			awake += 1
	if awake >= int(t.awake_most):
		t.next = 2.0
		return
	var from = _where(w, t)
	if from == null:
		t.next = 2.0
		return
	t.next = w.rng.randf_range(t.pause[0], t.pause[1])
	var many := mini(mini(w.rng.randi_range(int(t.group[0]), int(t.group[1])), int(t.left)), int(t.awake_most) - awake)
	for k in many:
		var at: Vector2 = w.body.nearest(from, from + Vector2.from_angle(k * 2.4) * 0.7 * sqrt(k)) if w.body.has_method("nearest") else from
		var i: Dictionary = w.infected.add(w, {"id": w.new_id("tide"), "kind": "stander", "at": at, "facing": 0.0, "look": {"clothes": ["coat_grey", "work_blue", "soldier", "coat_brown"][w.rng.randi() % 4]}})
		i.state = "come"
		i.place = _goal(w, t, at)
		i.strong = 12.0
		w.count.woken += 1
	t.left -= many


## Only from where nobody looks, and not right beside anybody.
static func _where(w, t: Dictionary):
	var fits := []
	for p in t.from:
		var at: Vector2 = w.from_plain(p)
		if w.on_their_feet().all(func(h): return h.at.distance_to(at) > 12.0 and (h.at.distance_to(at) > t.hidden_from or not w.body.sees(h.at, at)) and not w.sight.is_in_sight(w, h, at)):
			fits.append(at)
	return null if fits.is_empty() else fits[w.rng.randi() % fits.size()]


static func _goal(w, t: Dictionary, from: Vector2) -> Vector2:
	if t.has("to"):
		return w.from_plain(t.to)
	var up: Array = w.on_their_feet()
	if up.is_empty():
		return from
	# roughly to somebody, never exactly: they don't know more than their ears
	return up[w.rng.randi() % up.size()].at + Vector2.from_angle(w.rng.randf() * TAU) * 8.0
