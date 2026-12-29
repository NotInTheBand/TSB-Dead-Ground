extends RefCounted
## What data from another computer has to look like before anybody here uses it. The screen and the picture trust a view,
## so a view with one wrong part doesn't get to them.
##
## A shape is: "t" a short text, "l" a long one, "n" a number, "i" a whole one from 0 on, "b" yes or no, "p" a place, "f" a flat table of plain things, "track" a print in the snow, "*" anything,
## "?x" x or nothing, [x] a list of x, [x, most], {"key": x} a table with at least these, "key?" may be missing, {"*": x} any keys.
## "role", "weapon" and "thing" are names that our own files know, "seat" is p1 to p8.

const FAR := 100000.0
const HELLO := {"game": "t", "wire": "i", "print": "t"}
const ENTER := {"match": "t", "mark": "t", "name": "t", "role": "t"}
const MATCH := {"match": "t"}
const SEAT := {"role?": "t", "ready?": "b"}
const ROOM := {"seats": [{"id": "?seat", "name": "t", "role": "role", "ready": "b", "fixed": "b"}, 4], "seat": "i", "running": "b"}
const WELCOME := {"again": "b"}
const TEXT := {"text": "l"}
const BEGIN := {"scene": "t", "players": [{"id": "seat", "name": "t", "role": "role"}, 4], "you": "seat", "round": "i"}

const VERB := {"how": "t", "label": "l", "seconds": "n", "loud": "n", "can": "b", "why": "l"}
const VIEW := {
	"time": "n", "scene": "t", "level?": "t", "place": "l", "over": {"how?": "t", "card?": "l", "sub?": "l", "came?": "l", "next?": "t", "count?": {"down?": {"*": "n"}, "ups?": {"*": "n"}, "*": "*"}}, "done": "i",
	"me": {"id": "t", "name": "t", "role": "role", "at": "p", "facing": "n", "act": "t", "state": "t", "left": "n", "health": "n", "most": "n", "wounds": "n", "breath": "n", "stance": "t",
		"traits": {"*": "n"}, "conditions": ["t", 20], "weapon": {"id": "weapon", "rounds": "n", "spare": "n", "ways": ["t", 8], "missing": "t", "reloading?": "b", "clip?": "n"},
		"other": "?weapon_kept", "bag": ["?bag", 12], "pack?": "?pack", "boot?": "?boot", "vest?": "?vest", "watches?": "?p", "holds_fire?": "b", "tag": "b", "doing": "?doing", "sight": {"wide": "n", "far": "n", "near": "n"}, "held": "n", "free": "n",
		"ability": {"id": "t", "label": "l", "hint": "l", "state": "t"}, "car?": "?in_car", "snow?": "n", "lamp?": "t",
		"men?": ["man", 40], "counter?": "counter", "hands?": "t", "money?": "money", "squad?": "squad", "trade?": "?trade", "camps?": ["camp", 2], "cloth?": "b", "mood?": "?mood", "quarrel?": "?quarrel", "lamps_out?": ["t", 40]},
	"eyes?": [{"who": "t", "x": "n", "z": "n", "look": "n", "width": "n", "far": "n", "ear": "n"}, 8],
	"friends": [{"id": "t", "name": "t", "role": "role", "health": "n", "most": "n", "state": "t", "left": "n", "seen": "b", "heard": "?heard"}, 3],
	"seen": {"*": {"kind": "kind", "look": "f", "at": "p", "facing": "n", "act": "t", "since": "n", "state": "t", "type?": "t", "from": "n", "speed?": "n", "sits?": ["t", 60], "name?": "t", "by?": "t", "snow?": "n"}},
	"spots": {"*": {"kind": "t", "at": "p", "label": "l", "searched": "b"}},
	"things": {"*": {"thing": "thing", "count": "n", "at": "p", "mine?": "b", "full?": "b"}},
	"doors": {"*": {"open": "b", "locked": "b", "broken": "b", "barred?": "b", "harm?": "n", "bags?": "n", "wrecked?": "b"}},
	"at_hand": "?hand",
	"orders": [{"id": "t", "state": "t", "why": "l"}, 24],
	"goals": [{"id": "t", "text": "l", "done": "b", "at?": "p", "on?": "n"}, 60],
	"offers": [{"id": "t", "label": "l"}, 20],
	"choice": "?choice"}
const PARTS := {
	"weapon_kept": {"id": "weapon", "rounds": "n"}, "bag": {"thing": "thing", "count": "n"}, "pack": {"thing": "thing", "holds": ["?bag", 12]}, "vest": {"thing": "thing", "plates": ["n", 2], "holds": ["?bag", 8]}, "boot": {"id": "t", "name": "l", "holds": ["?bag", 60], "kind?": "t", "kit?": {"bag": "n", "pack": "n", "vest": "n", "plates": ["n", 2], "rounds": "n"}, "body?": "b", "watched?": ["l", 20]}, "doing": {"what": "t", "label": "l", "share": "n", "target": "t"},
	"heard": {"at": "p", "off": "n", "age": "n"}, "hand": {"target": "t", "label": "l", "verbs": [VERB, 12]},
	"choice": {"id": "t", "text": "l", "answers": ["l", 12], "mine": "b", "left": "n", "things?": ["t", 12], "takes?": "n"},
	"in_car": {"id": "t", "kind": "t", "loud": "b", "name": "t", "drives": "b", "speed": "n", "health": "n", "state": "t", "engine": "b", "starting?": "b", "fuel?": "*", "seats": ["t", 60], "sits": ["t", 60]},
	"man": {"id": "t", "name": "t", "does": "t", "fire": "b", "health": "n", "is": "t", "left": "n", "rounds": "n", "most": "n", "at": "p", "gun?": "t", "needs?": "t", "bruised?": "b", "trust?": "trust"},
	"mood": {"is": "t", "why": [["*", 3], 8]}, "quarrel": {"who": ["t", 2], "names": ["t", 2], "step": "t", "at": "p"},
	"trust": {"is": "n", "band": "t", "leaves": "b", "why": [["*", 3], 8]}, "money": {"rub": "i", "usd": "i", "last": "?changes"}, "changes": [{"kind": "t", "more": "n", "why": "t", "from": "t", "at": "n"}, 20],
	"camp": {"id": "t", "name": "l", "at": "p", "is": "t", "why": "t", "would": "t", "would_why": "t", "warned": "b", "afar": "l", "shoots": "b", "speaker?": "t"},
	"trade": {"with": "t", "name": "t", "why": "l", "friend": "b", "mine": [{"thing": "thing", "count": "n", "lot": "n", "on": "n", "price?": {"*": "n"}}, 40], "rub?": "i", "usd?": "i", "yes?": "b",
		"theirs?": {"give": {"*": "n"}, "rub": "i", "usd": "i", "yes": "b"}, "line?": "l", "pay?": "t", "takes?": ["t", 2], "has?": {"*": "i"}, "cost?": "i", "worth?": "i", "due?": "n",
		"goods?": [{"thing": "thing", "lot": "n", "left": "n", "price": {"*": "n"}, "on": "n"}, 40]},
	"squad": {"people": [{"id": "t", "name": "t", "skill": "t", "side": "t", "to": "t", "is?": "t", "health?": "n", "at?": "p", "order?": "t", "bruised?": "b", "needs?": "t", "trust?": "trust"}, 20], "most": "i", "host": "t"},
	"counter": {"host": "t", "men": ["t", 40], "draft": {"*": "t"}, "price": {"*": "n"}, "has": {"*": "n"}, "pays": {"*": {"*": "n"}}, "room": "n", "ready": "b"}}
const NEWS := {
	"came": {"who": "seat"}, "left": {"who": "seat"},
	"say": {"who": "t", "name": "t", "how": "t", "text": "l", "seconds": "n", "at": "p", "off": "n", "under?": "l", "answers?": "b"}, "noise": {"what": "t", "at": "p", "off": "n", "loud": "n"},
	"hit": {"who": "t", "at": "p", "by": "t"}, "shot": {"from": "p", "to": "p", "who?": "t", "hit?": "b", "foe?": "b", "n?": "i"}, "flash": {"at": "p"}, "blood": {"at": "p"}, "found": {"thing": "thing", "count": "n", "pack?": "b"}, "no": {"text": "l"}, "plate": {"side": "i", "is": "t"},
	"lesson": {"id": "t", "at?": "?p", "gone?": "b"},
	"down": {"who": "t"}, "up": {"who": "t"}, "dead": {"who": "t"}, "goal": {"id": "t"}, "break": {"what": "t", "at": "p"}, "throw": {"thing": "thing", "from": "p", "to": "p"},
	"safe": {"what": "t", "at": "p"}, "back": {"text": "l"}, "tracks": {"points": ["track", 200], "all?": "b"}}
const KINDS := ["hero", "infected", "person", "car"]
const MOST := 600

static var _names := {}		# "role" and so on -> what there is

static func learn(lib) -> void:
	_names = {"role": lib.json("data/roles"), "weapon": lib.json("data/weapons")}
	_names.thing = lib.json("data/things").merged(_names.weapon)
	_names.thing["set"] = true


static func _is_flat(x) -> bool:
	return x == null or x is bool or fits(x, "n") or fits(x, "t")


static func fits(v, shape, deep := 0) -> bool:
	if deep > 10:
		return false
	if shape is String:
		if shape.begins_with("?"):
			return v == null or fits(v, shape.substr(1), deep)
		match shape:
			"t":
				return v is String and v.length() <= 80
			"l":
				return v is String and v.length() <= 1000
			"n":
				return (v is float or v is int) and is_finite(v) and absf(v) < 1e9
			"i":
				return v is int and v >= 0 and v < 1 << 31
			"b":
				return v is bool
			"p":
				return v is Array and v.size() == 2 and fits(v[0], "n") and fits(v[1], "n") and absf(v[0]) < FAR and absf(v[1]) < FAR
			"f":
				return v is Dictionary and v.size() <= 40 and v.values().all(func(x): return _is_flat(x) or x is Array and x.size() <= 8 and x.all(_is_flat))
			"*":
				return true
			"track":		# [number, x, z, way, what, left, lasts, gait, age]
				return v is Array and v.size() == 9 and range(9).all(func(i): return fits(v[i], "t" if i in [4, 7] else "n"))
			"seat":			# p1 to p8
				return v is String and v.length() == 2 and v[0] == "p" and v[1] >= "1" and v[1] <= "8"
			"kind":
				return v is String and v in KINDS
			"role", "weapon", "thing":
				return v is String and (_names.is_empty() or _names[shape].has(v))
		return PARTS.has(shape) and fits(v, PARTS[shape], deep)
	if shape is Array:
		if not v is Array or v.size() > (shape[1] if shape.size() > 1 else MOST):
			return false
		for x in v:
			if not fits(x, shape[0], deep + 1):
				return false
		return true
	if not v is Dictionary or v.size() > MOST:
		return false
	for k: String in shape:
		if k == "*":
			for x in v:
				if not shape.has(x) and not shape.has(x + "?") and not fits(v[x], shape[k], deep + 1):
					return false
		elif k.ends_with("?"):
			if v.has(k.left(-1)) and not fits(v[k.left(-1)], shape[k], deep + 1):
				return false
		elif not v.has(k) or not fits(v[k], shape[k], deep + 1):
			return false
	return true


## An answer to a view: [round, number of the view, number of the look, place or nothing]
static func fits_answer(v) -> bool:
	return v is Array and v.size() == 4 and fits(v[0], "i") and fits(v[1], "i") and fits(v[2], "i") and fits(v[3], "?p")


static func fits_news(v) -> bool:
	if not v is Dictionary or not v.get("kind") is String:
		return false
	# a kind that nobody has written down here yet: plain things only
	return fits(v, NEWS[v.kind]) if NEWS.has(v.kind) else fits(v, "f")


## An id as our own files write them.
static func is_name(t: String, may_be_empty := false, most := 64) -> bool:
	if t == "":
		return may_be_empty
	if t.length() > most:
		return false
	for i in t.length():
		var c := t.unicode_at(i)
		if not (c >= 48 and c <= 57 or c >= 65 and c <= 90 or c >= 97 and c <= 122 or c in [95, 45, 46, 58]):
			return false
	return true


## One line, without signs that steer.
static func line_of(t: String, most: int) -> String:
	t = t.left(most * 4).replace("\n", " ").replace("\t", " ")
	var out := ""
	for i in t.length():
		var n := t.unicode_at(i)
		if not (n < 32 or n >= 0x7F and n < 0xA0 or n >= 0x200B and n <= 0x200F or n >= 0x2028 and n <= 0x202E or n >= 0x2060 and n <= 0x206F or n >= 0xD800 and n < 0xE000 or n == 0xFEFF):
			out += t[i]
	return out.strip_edges().left(most)


static func name_of(t: String, otherwise: String) -> String:
	var out := line_of(t, 24).replace("{", "").replace("}", "")
	return out if out != "" else otherwise
