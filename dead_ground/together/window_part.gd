extends RefCounted
## What a player's window hands in for the save and gets back: the map as they have seen it, and their own marks on it. The rules
## know nothing of it. The host only keeps it for them, for a save and for whoever comes back (docs/SAVING.md).
##   {"scene": id, "map": bytes, "sheet": bytes, "pins": places}      as screen.gd packs and unpacks it. {} is nothing
## It travels in pieces, because a friend may only send small packets.

const PIECE := 1900			# bytes. host.gd reads nothing longer than 2,048
const MOST := 48000			# and all of it. A land of 2.4 x 3.8 km takes about 10,000
const PINS := 12


## Only what belongs there, each in its own shape. {} if it isn't one: it may come from another computer or a damaged save.
static func clean(d) -> Dictionary:
	if not d is Dictionary or not d.get("scene") is String or d.scene == "" or d.scene.length() > 64:
		return {}
	var out := {"scene": d.scene, "map": PackedByteArray(), "sheet": PackedByteArray(), "pins": PackedVector2Array()}
	for k in ["map", "sheet"]:
		if d.get(k) is PackedByteArray:
			out[k] = d[k]
	if out.map.size() + out.sheet.size() > MOST - 1000:
		return {}
	if d.get("pins") is PackedVector2Array:
		for at in d.pins.slice(0, PINS):
			if at.is_finite() and absf(at.x) < 100000.0 and absf(at.y) < 100000.0:
				out.pins.append(at)
	return out


static func to_bytes(d: Dictionary) -> PackedByteArray:
	return PackedByteArray() if d.is_empty() else var_to_bytes(d)


static func from_bytes(bytes: PackedByteArray) -> Dictionary:
	return clean(bytes_to_var(bytes)) if bytes.size() >= 8 and bytes.size() <= MOST else {}


## Each begins with its number and how many there are.
static func pieces(bytes: PackedByteArray) -> Array:
	var out := []
	var of := ceili(bytes.size() / float(PIECE))
	for i in of if bytes.size() <= MOST else 0:
		out.append(PackedByteArray([i, of]) + bytes.slice(i * PIECE, (i + 1) * PIECE))
	return out


## `so_far` belongs to one sender. The whole once the last piece is here, else nothing.
static func put_together(so_far: Array, piece: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	if piece.size() < 3 or piece.size() > PIECE + 2 or piece[1] < 1 or piece[1] > ceili(MOST / float(PIECE)):
		so_far.clear()
		return out
	if piece[0] == 0:
		so_far.clear()
	elif piece[0] != so_far.size() or so_far[0][1] != piece[1]:
		so_far.clear()
		return out
	so_far.append(piece)
	if so_far.size() == piece[1]:
		for p in so_far:
			out.append_array(p.slice(2))
		so_far.clear()
	return out
