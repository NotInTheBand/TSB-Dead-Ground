extends RefCounted
## Who plays which person, in a match and from a save (docs/TOGETHER.md). Plain rules: no network, no world, no names.
## A player is known by a mark that their own computer makes for this one match (together/mark.gd), so nothing here says who
## somebody is on Steam. It lies on the host's computer, and in the save.

const MOST := 4                 # playing at once
const MOST_KNOWN := 8
const ROLES := ["driver", "medic", "scout", "signaller"]

## seat ("p1") -> {"mark", "role", "last": when they were last there, by `_n`}
var known := {}
var here := []                  # seats of those who play now, the host first
var _n := 0


## Somebody wants to play. {"seat", "role", "how": "back"|"new"} or {"no": why}. The host asks for their own seat first, with `host`.
## `role`: what a new one would like. They get it if nobody who is there has it.
func enter(mark: String, role := "", host := false) -> Dictionary:
	if not is_mark(mark):
		return {"no": "This player's game didn't say who they are."}
	var seat := seat_of(mark)
	if seat == "" and host and known.has("p1") and here.is_empty():
		# their own save, on another computer or after a new installation: it can only be theirs
		seat = "p1"
		known.p1.mark = mark
	if seat in here:
		return {"seat": seat, "role": known[seat].role, "how": "back"}
	if here.size() >= MOST:
		return {"no": "Four are playing already."}
	var how := "back"
	if seat == "":
		how = "new"
		seat = _free_seat()
		known[seat] = {"mark": mark, "role": _role_for(role), "last": 0}
	if host:
		here.push_front(seat)
	else:
		here.append(seat)
	_note(seat)
	return {"seat": seat, "role": known[seat].role, "how": how}


## Their computer is gone. "" if nobody had this mark. Their seat stays theirs.
func leave(mark: String) -> String:
	var seat := seat_of(mark)
	if seat not in here:
		return ""
	_note(seat)
	here.erase(seat)
	return seat


## Before a match: they never were in it.
func forget(mark: String) -> void:
	known.erase(leave(mark))


## Somebody who is there would like to be something else, before a match. Whether nobody else is that already.
func choose(seat: String, role: String) -> bool:
	if seat not in here or role not in ROLES or here.any(func(o): return o != seat and known[o].role == role):
		return false
	known[seat].role = role
	return true


## The mark of somebody who is there already has come, or is another one now.
func know(seat: String, mark: String) -> bool:
	if not known.has(seat) or not is_mark(mark) or seat_of(mark) not in ["", seat]:
		return false
	known[seat].mark = mark
	return true


func seat_of(mark: String) -> String:
	for seat in known:
		if known[seat].mark == mark:
			return seat
	return ""


## For rules/coming.gd: who plays now, the host first. `names`: seat -> the name shown.
func players(names := {}) -> Array:
	return here.map(func(seat): return {"id": seat, "name": str(names.get(seat, "")), "role": known[seat].role})


# ---------------------------------------------------------------- a save

func save() -> Dictionary:
	return {"known": known.duplicate(true), "n": _n}


## From a save, before anybody enters. False, and nothing changed, if it makes no sense.
func load_state(from) -> bool:
	if not from is Dictionary or not from.get("known") is Dictionary or not from.get("n") is int or from.known.size() > MOST_KNOWN or from.n < 0:
		return false
	var marks := []
	var all := {}
	for seat in from.known:
		var x = from.known[seat]
		if not _is_seat(seat) or not x is Dictionary or not x.get("mark") is String or not is_mark(x.mark) or x.mark in marks or not x.get("role") in ROLES or not x.get("last") is int:
			return false
		marks.append(x.mark)
		all[seat] = {"mark": x.mark, "role": x.role, "last": x.last}
	known = all
	here = []
	_n = from.n
	return true


static func is_mark(x) -> bool:
	return x is String and x.length() == 32 and x.is_valid_hex_number() and not x.begins_with("-") and not x.begins_with("+")


static func _is_seat(x) -> bool:
	return x is String and x.length() == 2 and x[0] == "p" and x[1] >= "1" and x[1] <= str(MOST_KNOWN)


func _note(seat: String) -> void:
	_n += 1
	known[seat].last = _n


## A number nobody ever had. If eight were here, the one who has been away longest gives theirs up, but never the host's own.
func _free_seat() -> String:
	for i in MOST_KNOWN:
		if not known.has("p%d" % (i + 1)):
			return "p%d" % (i + 1)
	var oldest := ""
	for seat in known:
		if seat not in here and seat != "p1" and (oldest == "" or known[seat].last < known[oldest].last):
			oldest = seat
	known.erase(oldest)
	return oldest


func _role_for(wish: String) -> String:
	var taken: Array = here.map(func(seat): return known[seat].role)
	if wish in ROLES and wish not in taken:
		return wish
	for role in ROLES:
		if role not in taken:
			return role
	return ROLES[0]
