extends RefCounted
## What makes a soldier one of those who got up again: no weapon, a drag in the step, skin and clothes as after days in
## the wet. He hurts nobody by himself, and what happens to him outside of our rules is handed to them in `struck`.

const TOUGH := 100000.0
const NO_PACK := 2                           # the version of a uniform with nothing on the back
const GETS_UP := 2.5                         # seconds before the end of "rise" in which he begins to stand up
const TINTS := [Color(0.62, 0.66, 0.58), Color(0.7, 0.66, 0.6), Color(0.55, 0.6, 0.62)]

static var _made := {}                       # so that all of one kind share their materials: [material, tint] -> ours

var struck := 0.0                            # harm since the last look
var _leg := 0
var _clock := 0.0
var _over := []                              # what was painted, to give it back: [mesh, surface, material before]
var _painted := {}                           # mesh node -> the shape it had then: the game may give it another
var _dies := false
var _bare := {}                              # what he carried and wore on top, out of the picture: thing -> its layers before
var _bare_in := 0.0
var _tint := 0
var _wore := -1                              # which of the uniform's versions he wore before, -1: none was changed


func begin(m) -> void:
	var s = m.body_of()
	# He keeps his cartridges, which nobody sees and nobody fires: whoever has none gives himself up after a minute
	s.grenades = 0
	s.smokes = 0
	s.rockets = 0
	_dies = s.dead                       # dead since before the save
	if not s.dead:
		s.hp = TOUGH
	m._hp = TOUGH
	dress(m)


## Only how he looks, also on a friend's computer, where the game itself moves him.
func dress(m) -> void:
	var s = m.body_of()
	var n: int = absi(m.id.hash())
	_leg = n % 2
	_undress(m, s)
	_clock = float(n % 100) / 10.0
	if m.names.can("looks"):
		s.set_weapon_hidden(true)
		if is_instance_valid(s._pose):
			s._pose.no_weapon = true
		_tint = n % TINTS.size()
		_paint(s)
	_strip(m, s)


## No pack, no radio, no bands of any side: taken off the layers that are drawn, and given back in the end.
func _strip(m, s) -> void:
	if not m.names.can("kit"):
		return
	for list in [s._detail, s._pack_nodes]:
		for thing in list:
			if is_instance_valid(thing):
				_hide(thing)


func _hide(thing: Node) -> void:
	if thing is VisualInstance3D and thing.layers != 0:
		_bare[thing] = thing.layers
		thing.layers = 0
	for x in thing.get_children():
		_hide(x)


## Most uniforms come in several versions, and one has nothing on the back. The helmet comes off the way the game takes it
## off, a moment later. Uniforms without versions keep both, so a scenario should name one of the others for them.
func _undress(m, s) -> void:
	if not m.names.can("bare") or s._ladder.size() <= NO_PACK:
		return
	_wore = maxi(s._worn, 0)
	s.helmet_off = true
	if s._worn == NO_PACK:                       # it only looks at the helmet when the version changes
		s.wear_rank(0)
	s.wear_rank(NO_PACK)


## All of him that is drawn, also what the game puts on him later, such as cloth on the head.
func _paint(s) -> void:
	for mesh in s._skin:
		if is_instance_valid(mesh) and mesh is MeshInstance3D and mesh.mesh != null and not is_same(_painted.get(mesh), mesh.mesh):
			_painted[mesh] = mesh.mesh
			_paint_one(mesh)


func _paint_one(mesh: MeshInstance3D) -> void:
	for i in mesh.mesh.get_surface_count():
		var had = mesh.get_active_material(i)
		if not had is BaseMaterial3D or _made.values().has(had):
			continue
		var key := [had, _tint]
		if not _made.has(key):
			var ours: BaseMaterial3D = had.duplicate()
			ours.albedo_color = had.albedo_color * TINTS[_tint]
			ours.roughness = minf(had.roughness, 0.55)      # wet
			ours.detail_enabled = false                     # the coloured tape of a side
			_made[key] = ours
		_over.append([mesh, i, mesh.get_surface_override_material(i)])
		mesh.set_surface_override_material(i, _made[key])


func act(m) -> void:
	var s = m.body_of()
	if s.dead:
		return
	match m.act:
		"lie":
			m._lay(s)
		"fall" when m.for_dead:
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
	if (m.act == "lie" or m.for_dead) and not s.downed:
		m._lay(s)
	if s.downed:
		return
	if s.hp < TOUGH:
		struck += TOUGH - s.hp
		s.hp = TOUGH


## In every picture. The step isn't among what the game sends to the others, so everybody works it out here.
func keep_dressed(m, dt: float) -> void:
	var s = m.body_of()
	_bare_in -= dt
	if _bare_in <= 0.0:                         # the game may have given him something new
		_bare_in = 1.0
		if _wore >= 0:
			s.wear_rank(NO_PACK)                 # does nothing if he still wears it
		_strip(m, s)
		if m.names.can("looks"):
			_paint(s)
	_clock += dt
	if m.names.can("looks") and not s.dead and not s.downed:
		s.hit_limp = 0.35 if m.act == "hurry" else 0.95
		s.hit_limp_leg = _leg


func frame(m, dt: float) -> void:
	keep_dressed(m, dt)
	var s = m.body_of()
	if s.dead or s.downed:
		return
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
	undress(m)
	var s = m.body_of()
	if not s.dead:
		m._get_up(s)


func undress(m) -> void:
	var s = m.body_of()
	for o in _over:
		if is_instance_valid(o[0]):
			o[0].set_surface_override_material(o[1], o[2])
	_over = []
	_painted = {}
	if _wore >= 0:
		s.helmet_off = false
		s.wear_rank(_wore)
		_wore = -1
	for thing in _bare:
		if is_instance_valid(thing):
			thing.layers = _bare[thing]
	_bare = {}
	if m.names.can("looks") and not s.dead:
		s.set_weapon_hidden(false)
		if is_instance_valid(s._pose):
			s._pose.no_weapon = false


static func forget() -> void:
	_made = {}
