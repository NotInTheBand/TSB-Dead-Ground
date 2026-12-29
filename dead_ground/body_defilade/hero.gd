extends RefCounted
## What is different for the person a player plays: always chosen, in a squad of his own, hurt only by our rules, and he
## can lie down and get up again as often as the rules want.

const BLOWS := ["smash", "backhand", "uppercut"]

var _swing := 0


func begin(m) -> void:
	var s = m.body_of()
	m.names.script("modes/sandbox_test.gd").set_guard(s, true)
	if m.names.can("squads") and is_instance_valid(s.brain) and m.body.is_new(s):
		m.names.script("core/squad_book.gd").form(m.body.game, s.team, [s.brain])
		s.brain.suspended = true


func act(m) -> void:
	var s = m.body_of()
	match m.act:
		"down", "lie", "fall":
			if not s.downed:
				_lay(m, s)
			elif s.crawling:
				s.stop_crawl()
		"crawl":
			m.again()
		_:
			m._get_up(s)
			s.set_stance(1.0 if m.act in ["creep", "kneel", "search", "sit"] else 0.0)
			if m.act == "blow":
				_swing += 1


func _lay(m, s) -> void:
	var guard = m.names.script("modes/sandbox_test.gd")
	guard.set_guard(s, false)
	m._lay(s)
	guard.set_guard(s, true)


func tick(m, _dt: float) -> void:
	var s = m.body_of()
	if s.dead:
		return
	if m.is_lying() and not s.downed:
		_lay(m, s)
	if not s.downed:
		s.hp = m._hp
		if s.limp_leg >= 0:              # the game lets whoever got up limp for a while. How fast he is say our rules
			s.heal_wound_limp()


func frame(m, _dt: float) -> void:
	if m.act_left > 0.0 and m.act_long > 0.0 and m.act in ["blow", "hit"]:
		var done: float = 1.0 - m.act_left / m.act_long
		m._arms(BLOWS[_swing % BLOWS.size()] if m.act == "blow" else "hit_a", done, minf(1.0, (1.0 - done) * 4.0))
		m.arms = true
	elif m.arms:
		m.arms = false
		m._arms_off()


func hand(m, weapon: String) -> void:
	if m.names.can("looks") and m.body_of() != null:
		m.body_of().set_weapon_hidden(not weapon.begins_with("pistol"))


func dress(_m) -> void:
	pass


func keep_dressed(_m, _dt: float) -> void:
	pass


func undress(m) -> void:
	if m.names.can("looks"):
		m.body_of().set_weapon_hidden(false)


func end(m) -> void:
	undress(m)
	m._get_up(m.body_of())
	m.names.script("modes/sandbox_test.gd").set_guard(m.body_of(), false)
