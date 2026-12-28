extends RefCounted
## What makes a soldier one of those who got up again: no weapon, a drag in the step, skin and clothes as after days in
## the wet. He hurts nobody by himself, and what happens to him outside of our rules is handed to them in `struck`.

const TOUGH := 100000.0
const GETS_UP := 2.5                         # seconds before the end of "rise" in which he begins to stand up
const TINTS := [Color(0.62, 0.66, 0.58), Color(0.7, 0.66, 0.6), Color(0.55, 0.6, 0.62)]

static var _made := {}                       # so that all of one kind share their materials: [material, tint] -> ours

var struck := 0.0                            # harm since the last look
var _leg := 0
var _clock := 0.0
var _over := []                              # what was painted, to give it back: [mesh, surface, material before]
var _dies := false


func begin(m) -> void:
	var s = m.body_of()
	s.ammo = 0
	s.spare_mags = 0
	s.grenades = 0
	s.smokes = 0
	s.rockets = 0
	s.hp = TOUGH
	m._hp = TOUGH
	var n: int = absi(m.id.hash())
	_leg = n % 2
	_clock = float(n % 100) / 10.0
	if m.names.can("looks"):
		s.set_weapon_hidden(true)
		if is_instance_valid(s._pose):
			s._pose.no_weapon = true
		_paint(s, n % TINTS.size())


func _paint(s, tint: int) -> void:
	if not is_instance_valid(s._body) or s._body.mesh == null:
		return
	for i in s._body.mesh.get_surface_count():
		var had = s._body.get_active_material(i)
		if not had is BaseMaterial3D:
			continue
		var key := [had, tint]
		if not _made.has(key):
			var ours: BaseMaterial3D = had.duplicate()
			ours.albedo_color = had.albedo_color * TINTS[tint]
			ours.roughness = minf(had.roughness, 0.55)      # wet
			_made[key] = ours
		_over.append([s._body, i, s._body.get_surface_override_material(i)])
		s._body.set_surface_override_material(i, _made[key])


func act(m) -> void:
	var s = m.body_of()
	if s.dead:
		return
	match m.act:
		"lie":
			m._lay(s)
		"fall":
			_dies = true
			s.hp = 1.0
			s.take_damage(TOUGH, null)
		"rise", "sit":
			pass
		_:
			m._get_up(s)
			s.set_stance(0.0)


func tick(m, _dt: float) -> void:
	var s = m.body_of()
	if s.dead:
		if not _dies:                               # the battle around killed him
			_dies = true
			struck += TOUGH
		return
	if _dies:
		if m.names.can("looks"):
			s._die()                              # nobody stays wounded
		return
	if m.act == "rise" and m.act_left < GETS_UP:
		m._get_up(s)
	if m.act == "lie" and not s.downed:
		m._lay(s)
	if s.downed:
		return
	if s.hp < TOUGH:
		struck += TOUGH - s.hp
		s.hp = TOUGH


func frame(m, dt: float) -> void:
	var s = m.body_of()
	if s.dead or s.downed:
		return
	_clock += dt
	if m.names.can("looks"):
		s.hit_limp = 0.35 if m.act == "hurry" else 0.95
		s.hit_limp_leg = _leg
	match m.act:
		"grab":
			m._arms("backhand", 0.38 + 0.1 * sin(_clock * 5.0), 0.9)
			m.arms = true
		"hit":
			if m.act_long > 0.0:                    # was hit
				var done: float = 1.0 - m.act_left / m.act_long
				m._arms("hit_a" if _leg == 0 else "hit_b", minf(1.0, done * 1.4), 1.0 - done)
			else:                                   # beats at a door
				m._arms("smash", fposmod(_clock / 1.3, 1.0), 0.9)
			m.arms = true
		_:
			if m.arms:
				m.arms = false
				m._arms_off()


func hand(_m, _weapon: String) -> void:
	pass


func end(m) -> void:
	var s = m.body_of()
	for o in _over:
		if is_instance_valid(o[0]):
			o[0].set_surface_override_material(o[1], o[2])
	_over = []
	if s.dead:
		return
	m._get_up(s)
	if m.names.can("looks"):
		s.set_weapon_hidden(false)
		if is_instance_valid(s._pose):
			s._pose.no_weapon = false


static func forget() -> void:
	_made = {}
