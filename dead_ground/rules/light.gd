extends RefCounted
## What gives light at night, and what that means for eyes (docs/BODY.md, "Night"). Only for scenes with "light": {"night": true};
## everywhere else nothing here changes anything.
##   "lights": [{"id", "kind": "lamp|window|lantern|fire|candle|flood", "at": [x, z], "high": m, "reach": m, "from": "echo"}]
## `from`: what it hangs on, such as a generator or the town's own current. All of them go out and on together. A light without
## one always burns. `w.s.dark` has those that are off. Course: `do` {"lights_out": from}, {"lights_on": from}, `when` {"dark": from}.
## Torches and headlights are lights as well, and a friend's torch lights a place for everybody.

const NOTHING := [-1, null, null]


static func is_night(w) -> bool:
	return w.scene.get("light", {}).get("night", false) == true


## Every light that burns now: [{"id", "kind", "at": Vector2, "reach"}], those with a beam also "look" and "wide", in radians.
static func all(w) -> Array:
	var known: Array = w.get_meta("lights", [-1, []])
	if known[0] == w.turn:
		return known[1]
	var n: Dictionary = w.numbers.night
	var out := []
	for l in w.scene.get("lights", []):
		if not w.s.dark.has(l.get("from", "")):
			out.append({"id": l.id, "kind": l.kind, "at": w.from_plain(l.at), "reach": float(l.reach)})
	for h in w.s.heroes.values():
		if h.torch and h.state != "dead":
			out.append({"id": h.id, "kind": "torch", "at": h.at, "reach": float(n.torch), "look": h.facing, "wide": deg_to_rad(n.torch_wide)})
	for g in w.guests:
		if g.has_method("lights"):
			out.append_array(g.lights(n))
	w.set_meta("lights", [w.turn, out])
	return out


## Whether light falls on this place.
static func is_lit(w, at: Vector2) -> bool:
	for l in all(w):
		var d: Vector2 = at - l.at
		var far2 := d.length_squared()
		if far2 > l.reach * l.reach or l.has("wide") and far2 > 4.0 and absf(angle_difference(l.look, d.angle())) > l.wide / 2.0:
			continue
		if far2 < 1.0 or w.body.sees(l.at, at):
			return true
	return false


## How far away somebody at this place can be seen, by whoever has these eyes: `without` light, and `with` it.
static func far(w, at: Vector2, without: float, with: float) -> float:
	return with if with <= without or is_lit(w, at) else without


## How much farther or less far an infected notices this person at night. Whoever carries a light is seen from afar, most of all
## when it shines into its face.
static func shows(w, h: Dictionary, from: Vector2) -> float:
	var n: Dictionary = w.numbers.night
	if h.torch:
		return n.shows_beam if absf(angle_difference(h.facing, (from - h.at).angle())) < deg_to_rad(n.torch_wide) / 2.0 else n.shows_torch
	return n.shows_lit if is_lit(w, h.at) else n.shows_dark


static func switch(w, from: String, on: bool) -> void:
	if on == w.s.dark.has(from):
		if on:
			w.s.dark.erase(from)
		else:
			w.s.dark[from] = true
		w.remove_meta("lights")
		w.tell_all({"kind": "lights", "from": from, "on": on})


## `is_lit` for whoever asks about hundreds of places: each answer counts until the end of the turn, for everybody who asks. `forget` when
## something begins or ceases to be in the way, such as a door.
static func falls(w, at: Vector2) -> bool:
	var known: Array = w.get_meta("lit", NOTHING)
	if known[0] != w.turn or not is_same(known[1], all(w)) or not is_same(known[2], w.s):
		var lights := all(w)
		var places := PackedVector2Array()
		var reaches := PackedFloat64Array()
		for l in lights:
			places.append(l.at)
			reaches.append(l.reach * l.reach)
		known = [w.turn, lights, w.s, {}, places, reaches]
		w.set_meta("lit", known)
	var is_: Variant = known[3].get(at)
	if is_ != null:
		return is_
	var out := false
	var from: PackedVector2Array = known[4]
	var far2: PackedFloat64Array = known[5]
	for k in from.size():
		var off := at.distance_squared_to(from[k])
		if off > far2[k]:
			continue
		var l: Dictionary = known[1][k]
		if l.has("wide") and off > 4.0 and absf(angle_difference(l.look, (at - from[k]).angle())) > l.wide / 2.0:
			continue
		if off < 1.0 or w.body.sees(from[k], at):
			out = true
			break
	known[3][at] = out
	return out


static func forget(w) -> void:
	w.remove_meta("lit")
