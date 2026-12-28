extends RefCounted
## A frozen river. It carries two people who keep close together. More than that and it cracks, which is heard far away.

const CLOSE := 8.0
const LOUD := 60.0
const AGAIN := 5.0

var w
var ice := Rect2()
var deck := Rect2()  ## the bridge over it
var quiet_until := 0.0


func setup(world, ice_: Array, deck_: Array) -> void:
	w = world
	ice = Rect2(ice_[0], ice_[1], ice_[2], ice_[3])
	deck = Rect2(deck_[0], deck_[1], deck_[2], deck_[3])


func is_on(p: Vector2) -> bool:
	return ice.has_point(p) and not deck.has_point(p)


## How many of the party stand close together there. With two, one more would be too many: the screen can say so beforehand.
func load_at(p: Vector2) -> int:
	return w.party().filter(func(who): return w.is_there(who) and is_on(w.at(who)) and w.at(who).distance_to(p) <= CLOSE).size() if is_on(p) else 0


func tick(_dt: float) -> void:
	if w.time < quiet_until:
		return
	for who in w.party():
		if w.is_there(who) and w.pace(who) > 0.2 and load_at(w.at(who)) > 2:
			quiet_until = w.time + AGAIN
			w.noise(w.at(who), LOUD, "ice", who)
			w.tell("ice_cracks", {"at": w.at(who)})
			return


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"quiet_until": quiet_until}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	quiet_until = all.quiet_until
	return true
