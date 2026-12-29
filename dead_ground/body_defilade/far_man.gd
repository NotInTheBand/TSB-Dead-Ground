extends RefCounted
## One of our people on a friend's computer. The game itself brings where he is and how he moves, from the host. Here he is found by
## the number that he has on every computer, and only gets his looks and is shown or not. The same names as in man.gd, as far as the
## screen asks for them.

const ASKS := 0.2            # seconds until a soldier who isn't there yet is looked for again

var id := ""
var kind := ""
var number := 0
var look := {}
var body                     # body.gd
var names
var part
var soldier = null           # may be deleted at any moment: ask body_of()
var at := Vector2.ZERO
var facing := 0.0
var act := "stand"
var shown := true
var going := false
var _ask_in := 0.0
var _dressed = null          # who got our looks


func setup(body_, id_: String, kind_: String, number_: int, part_) -> void:
	body = body_
	names = body.names
	id = id_
	kind = kind_
	number = number_
	part = part_
	_look_for()
	show(kind == "hero")


func body_of():
	return soldier if is_instance_valid(soldier) else null


func is_lying() -> bool:
	var s = body_of()
	return s != null and (s.downed or s.dead)


func _look_for() -> void:
	soldier = body.find_man.call(number)
	var s = body_of()
	if s != null and not is_same(s, _dressed):
		_dressed = s
		at = body.flat(s.global_position)
		part.dress(self)
		show(shown)


## Every step of the game's own clock.
func hold() -> void:
	var s = body_of()
	if s != null:
		var now: Vector2 = body.flat(s.global_position)
		going = now.distance_to(at) > 0.005
		at = now
		return
	_ask_in -= 1.0 / Engine.physics_ticks_per_second
	if _ask_in <= 0.0:
		_ask_in = ASKS
		_look_for()


func frame(dt: float) -> void:
	part.keep_dressed(self, dt)


func show(on: bool) -> void:
	var s = body_of()
	shown = on
	if s == null:
		return
	if names.can("hiding"):
		names.script("ui/fog_of_war.gd")._show_man(s, on)
	else:
		s.visible = on


func give_back() -> void:
	show(true)
	if body_of() != null:
		part.undress(self)
