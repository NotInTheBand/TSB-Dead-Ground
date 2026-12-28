extends RefCounted
## Grey copies of those who were seen before, as they stood then. They stay until their place is looked at again, which
## rules/memory.gd decides. And whoever isn't seen isn't shown.

const FADES := 0.25          # seconds somebody is still shown after they went out of sight, or they would flicker at a corner

var names
var body
var host: Node3D
var _copies := {}            # id -> node
var _seen := {}              # id -> time it was last seen
var _paint: StandardMaterial3D


func setup(host_: Node3D, names_, body_) -> void:
	host = host_
	names = names_
	body = body_
	_paint = StandardMaterial3D.new()
	_paint.albedo_color = Color(0.55, 0.6, 0.64)
	_paint.roughness = 1.0
	_paint.emission_enabled = true               # the shade lies over them, too
	_paint.emission = Color(0.42, 0.46, 0.5)


func show_view(view: Dictionary, stale: Dictionary) -> void:
	var now: float = view.time
	for id in body.men:
		var m = body.men[id]
		if id == view.me.id or view.seen.has(id):
			_seen[id] = now
			m.show(true)
			_drop(id)
			continue
		var s = m.body_of()
		if _seen.has(id) and (now - _seen[id] < FADES or s != null and s.dead):
			continue
		if m.shown and stale.has(id) and not _copies.has(id):
			_copy(id, m)
		m.show(false)
	for id in _copies.keys():
		if not stale.has(id):
			_drop(id)


func _copy(id: String, m) -> void:
	var s = m.body_of()
	if s == null or not names.can("copies"):
		return
	var bones = s.skeleton()
	if not is_instance_valid(bones):
		return
	var copy: Node3D = bones.duplicate(0)
	host.add_child(copy)
	copy.global_transform = bones.global_transform
	for n in [copy] + copy.find_children("*", "", true, false):
		n.process_mode = Node.PROCESS_MODE_DISABLED
		if n is GeometryInstance3D:
			n.material_override = _paint
		elif n is CollisionObject3D or n is Light3D or n is GPUParticles3D:
			n.queue_free()
	_copies[id] = copy


func _drop(id: String) -> void:
	if _copies.has(id):
		if is_instance_valid(_copies[id]):
			_copies[id].queue_free()
		_copies.erase(id)


## A stretch begins again: nothing that was seen counts any more.
func forget() -> void:
	for id in _copies.keys():
		_drop(id)
	_seen = {}


func copies() -> int:
	return _copies.size()
