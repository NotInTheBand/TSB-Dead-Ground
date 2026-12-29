extends RefCounted
## Turns plain data into few bytes and back. Whoever reads trusts nothing: every length is checked against what is there,
## and depth, size and number of parts have an end. Broken bytes give null and `bad`, never an error of the engine.
##
## Words that both sides know (WORDS, then every text in the files of the scene) travel as their number. Numbers with at
## most two or three places after the point travel as whole numbers.

const DEEP := 12
const MOST_PARTS := 30000
const MOST_TEXT := 4000

const NOTHING := 0
const NO := 1
const YES := 2
const WHOLE := 3
const HUNDREDTHS := 4
const THOUSANDTHS := 5
const REAL := 6
const WORD := 7
const TEXT := 8
const LIST := 9
const TABLE := 10
const PLACE := 11			# two numbers in hundredths
const GONE := 12			# only in a difference: this key is no longer there
const DIG := 13				# only in a difference: look inside, only some of it changed
const STEP := 14			# only in a difference: a place this many hundredths from the old one
const LIKE := 15			# only in a difference: somebody new, who is like one that was there, but for this
const SMALL := 16			# 16 to 63: the whole numbers 0 to 47
const NEAR := 64			# 64 to 255: the first 192 words

const WORDS := ["at", "facing", "seen", "me", "time", "act", "state", "friends", "look", "from", "since", "kind", "type", "heard", "off", "age", "breath", "health", "most", "left",
	"walk", "stand", "wander", "come", "run", "creep", "awake", "lying", "rising", "dead", "grab", "infected", "hero", "person", "car", "stander", "stander_helmet", "up", "down", "grabbed", "crawl", "hit", "blow", "shoot", "search", "kneel", "rise", "fall", "lie", "sit",
	"weapon", "rounds", "spare", "clip", "reloading", "free", "held", "doing", "share", "what", "label", "target", "orders", "why", "id", "can", "on", "now", "at_hand", "verbs", "how", "seconds", "loud", "doors", "open", "locked", "broken", "barred",
	"spots", "searched", "things", "thing", "count", "goals", "text", "done", "offers", "choice", "answers", "mine", "sight", "wide", "far", "near", "bag", "conditions", "wounds", "stance", "ability", "other", "name", "role", "torch", "place", "over", "scene", "tag", "traits", "eyes", "hands", "legs", "nerve", "ways", "missing", "hint",
	"noise", "say", "who", "step", "groan", "voice", "call", "shot", "to", "blood", "by", "hard", "no", "typed", "found", "goal", "back", "safe", "throw", "break", "radio", "under", "shout", "shuffle", "door", "beat", "go", "use", "attack", "hold", "help", "do", "n", "pocket", "drop", "swap", "choose", "keep",
	"move", "take", "ride", "drive", "quiet", "off", "clothes", "sits", "sheet", "blanket", "tin", "model", "coat", "hat", "paint", "long", "mood", "carries", "speed", "engine", "alarm", "horn", "players", "brakes", "drives", "starting", "fuel", "seats", "limps",
	"driver", "medic", "scout", "signaller", "Nothing here", "Nobody is down", "Your bag is empty", "No car here", "You are down", "Something has hold of you", "You are dead", "tired", "wounded", "bandaged", "overshoes", "pistol", "spade", "stim", "dressing", "bottle",
	"ready", "fixed", "seat", "match", "mark", "game", "wire", "print", "round", "you", "again", "running",
	"tracks", "points", "all", "steps", "drag", "even", "snow", "x", "z", "width", "ear", "harm", "bags", "wrecked", "lamp"]

static var quick := true	# false: the old way, for whoever compares
var bad := false			# what was read last made no sense

var _words := []
var _at := {}				# word -> its number
var _b := PackedByteArray()
var _p := 0
var _parts := 0


func _init() -> void:
	know([])


## Both sides call this with the same files, in the same order, before anything of a scene travels.
func know(files: Array) -> void:
	_words = []
	_at = {}
	for w in WORDS:
		_learn(w)
	for f in files:
		_gather(f)


func _learn(w: String) -> void:
	if not _at.has(w) and w.length() <= 400:
		_at[w] = _words.size()
		_words.append(w)


func _gather(v) -> void:
	if v is String:
		_learn(v)
	elif v is Array:
		for x in v:
			_gather(x)
	elif v is Dictionary:
		for k in v:
			_learn(str(k))
			_gather(v[k])


# ---------------------------------------------------------------- the same on both sides

## Only what can travel, and rounded as it will arrive, so that both sides compare the same.
static func plain(v, deep := 0):
	if deep > DEEP:
		return null
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return v
		TYPE_FLOAT:
			return _round(v)
		TYPE_STRING_NAME:
			return str(v)
		TYPE_VECTOR2:
			return [_round(snappedf(v.x, 0.01)), _round(snappedf(v.y, 0.01))]
		TYPE_ARRAY:
			var out := []
			out.resize(v.size())
			for i in v.size():
				out[i] = plain(v[i], deep + 1)
			return out
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[str(k)] = plain(v[k], deep + 1)
			return out
	return null


static func _round(x: float) -> float:
	if not is_finite(x):
		return 0.0
	return roundf(x * 1000.0) / 1000.0 if absf(x) < 1e9 else x


static func same(a, b) -> bool:
	var t := typeof(a)
	if t != typeof(b):
		return false
	if quick:
		return a == b			# the engine looks inside of lists and tables, too, and takes 1 and 1.0 in them for two things
	if t == TYPE_DICTIONARY:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not same(a[k], b[k]):
				return false
		return true
	if t == TYPE_ARRAY:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not same(a[i], b[i]):
				return false
		return true
	return a == b


# ---------------------------------------------------------------- writing

func pack(v) -> PackedByteArray:
	_b = PackedByteArray()
	_put(v)
	return _b


## What turns `old` into `new`. Both have to be plain().
func pack_change(old, new) -> PackedByteArray:
	_b = PackedByteArray()
	_put_change(old, new)
	return _b


func _put_change(old, new) -> void:
	if old is Dictionary and new is Dictionary:
		var keys := []
		for k in new:
			if not old.has(k) or not same(old[k], new[k]):
				keys.append(k)
		var gone := []
		for k in old:
			if not new.has(k):
				gone.append(k)
		_b.append(DIG)
		_number(keys.size() + gone.size())
		var there := {}				# made only if a name needs it
		var like := {}
		for k in gone:
			_key_of(k, old, there)
			_b.append(GONE)
		for k in keys:
			_key_of(k, old, there)
			if old.has(k):
				_put_change(old[k], new[k])
				continue
			var twin := _twin(new[k], old, like)
			if twin == "":
				_put(new[k])
			else:
				_b.append(LIKE)
				_key_of(twin, old, there)
				_put_change(old[twin], new[k])
	elif _is_place(old) and _is_place(new) and absf(new[0] - old[0]) < 80.0 and absf(new[1] - old[1]) < 80.0:
		_b.append(STEP)
		for i in 2:
			_signed(roundi(new[i] * 100.0) - roundi(old[i] * 100.0))
	elif old is Array and new is Array and old.size() == new.size() and new.size() > 2:
		var which := []
		for i in new.size():
			if not same(old[i], new[i]):
				which.append(i)
		_b.append(DIG)
		_number(which.size())
		for i in which:
			_number(i)
			_put_change(old[i], new[i])
	else:
		_put(new)


func _number(n: int) -> void:
	while n > 127:
		_b.append((n & 127) | 128)
		n >>= 7
	_b.append(n)


func _signed(n: int) -> void:
	_number(n * 2 if n >= 0 else -n * 2 - 1)


func _key(k: String) -> void:
	if _at.has(k):
		_number(_at[k] + 1)
	else:
		_number(0)
		_letters(k)


## A name that isn't one of the words, but both sides have it in `old`: its number there is enough. In the order of the letters,
## because the two of them don't have their keys in the same order.
func _key_of(k: String, old: Dictionary, there: Dictionary) -> void:
	if _at.has(k) or not old.has(k):
		_key(k)
		return
	if there.is_empty():
		var names := _names_in(old)
		for i in names.size():
			there[names[i]] = i
	_number(_words.size() + 1 + there[k])


## Who in `old` looks the same as somebody new. What there is to say about them is then mostly where they are.
func _twin(e, old: Dictionary, like: Dictionary) -> String:
	if not e is Dictionary or not e.has("kind"):
		return ""
	if like.is_empty():
		like[""] = ""
		for k in _names_in(old):
			if old[k] is Dictionary and old[k].has("kind"):
				like[_looks(old[k])] = k
	return like.get(_looks(e), "")


static func _looks(e: Dictionary) -> String:
	return "%s|%s|%s" % [e.kind, e.get("type"), e.get("look")]


func _names_in(d: Dictionary) -> Array:
	var out := d.keys().filter(func(k): return not _at.has(k))
	out.sort()
	return out


func _letters(t: String) -> void:
	var u := clean(t.left(MOST_TEXT / 4)).to_utf8_buffer()
	_number(u.size())
	_b.append_array(u)


## Signs that steer instead of being read, among them those that turn the direction of a line round.
static func _is_trick(n: int) -> bool:
	return n < 32 and n != 10 or n == 127 or n >= 0x80 and n < 0xA0 or n >= 0x200B and n <= 0x200F or n >= 0x2028 and n <= 0x202E or n >= 0x2060 and n <= 0x206F or n == 0xFEFF


static func clean(t: String) -> String:
	for i in t.length():
		if _is_trick(t.unicode_at(i)) or t.unicode_at(i) >= 0xD800 and t.unicode_at(i) < 0xE000:
			var out := ""
			for k in t.length():
				var n := t.unicode_at(k)
				if not _is_trick(n) and (n < 0xD800 or n >= 0xE000):
					out += t[k]
			return out
	return t


func _put(v) -> void:
	match typeof(v):
		TYPE_BOOL:
			_b.append(YES if v else NO)
		TYPE_INT:
			if v >= 0 and v < NEAR - SMALL:
				_b.append(SMALL + v)
			elif absi(v) < 1 << 53:
				_b.append(WHOLE)
				_signed(v)
			else:
				_b.append(NOTHING)
		TYPE_FLOAT:
			_real(v)
		TYPE_STRING:
			var n: int = _at.get(v, -1)
			if n >= 0 and n < 256 - NEAR:
				_b.append(NEAR + n)
			elif n >= 0:
				_b.append(WORD)
				_number(n)
			else:
				_b.append(TEXT)
				_letters(v)
		TYPE_ARRAY:
			if _is_place(v):
				_b.append(PLACE)
				_signed(roundi(v[0] * 100.0))
				_signed(roundi(v[1] * 100.0))
				return
			_b.append(LIST)
			_number(v.size())
			for x in v:
				_put(x)
		TYPE_DICTIONARY:
			_b.append(TABLE)
			_number(v.size())
			for k in v:
				_key(k)
				_put(v[k])
		_:
			_b.append(NOTHING)


static func _is_place(v) -> bool:
	return v is Array and v.size() == 2 and v[0] is float and v[1] is float and _is_hundredths(v[0]) and _is_hundredths(v[1])


static func _is_hundredths(x: float) -> bool:
	return absf(x) < 1e7 and roundi(x * 1000.0) % 10 == 0


func _real(x: float) -> void:
	if absf(x) >= 1e7:
		_b.append(REAL)
		var at := _b.size()
		_b.resize(at + 8)
		_b.encode_double(at, x)
	elif _is_hundredths(x):
		_b.append(HUNDREDTHS)
		_signed(roundi(x * 100.0))
	else:
		_b.append(THOUSANDTHS)
		_signed(roundi(x * 1000.0))


# ---------------------------------------------------------------- reading

## What pack() was given, from the byte `from` on. null and `bad` if it makes no sense or something is left over.
func read(bytes: PackedByteArray, from := 0):
	_open(bytes, from)
	var v = _take(0)
	if _p != _b.size():
		bad = true
	return null if bad else v


func read_change(bytes: PackedByteArray, from: int, old):
	_open(bytes, from)
	var v = _take_change(old, 0)
	if _p != _b.size():
		bad = true
	return null if bad else v


func _open(bytes: PackedByteArray, from: int) -> void:
	bad = false
	_b = bytes
	_p = from
	_parts = 0


func _byte() -> int:
	if _p >= _b.size():
		bad = true
		return 0
	_p += 1
	return _b[_p - 1]


func _take_number() -> int:
	var n := 0
	for i in 8:
		var x := _byte()
		n |= (x & 127) << (7 * i)
		if x < 128:
			return n
	bad = true
	return 0


func _take_signed() -> int:
	var n := _take_number()
	return n / 2 if n % 2 == 0 else -(n / 2) - 1


## How many parts follow. Each needs a byte at least, so nobody can claim a million in five bytes.
func _many() -> int:
	var n := _take_number()
	_parts += n
	if n > _b.size() - _p or _parts > MOST_PARTS:
		bad = true
		return 0
	return n


func _take_key(there := []) -> String:
	var n := _take_number()
	if n == 0:
		return _take_letters()
	if n > _words.size() + there.size():
		bad = true
		return ""
	return _words[n - 1] if n <= _words.size() else there[n - 1 - _words.size()]


func _take_letters() -> String:
	var n := _take_number()
	if n > _b.size() - _p or n > MOST_TEXT:
		bad = true
		return ""
	var u := _b.slice(_p, _p + n)
	_p += n
	if not _is_text(u):
		bad = true
		return ""
	return u.get_string_from_utf8()


## The engine complains aloud about letters that are none, so they never get there.
static func _is_text(u: PackedByteArray) -> bool:
	var i := 0
	while i < u.size():
		var c := u[i]
		var more := 0 if c < 0x80 else (1 if c >= 0xC2 and c < 0xE0 else (2 if c >= 0xE0 and c < 0xF0 else (3 if c >= 0xF0 and c < 0xF5 else -1)))
		if more < 0 or i + more >= u.size():
			return false
		var n := c if more == 0 else c & (0x3F >> more)
		for k in more:
			if u[i + 1 + k] & 0xC0 != 0x80:
				return false
			n = n << 6 | u[i + 1 + k] & 0x3F
		if _is_trick(n):
			return false
		if more == 2 and (n < 0x800 or n >= 0xD800 and n < 0xE000) or more == 3 and (n < 0x10000 or n > 0x10FFFF):
			return false
		i += 1 + more
	return true


func _take(deep: int):
	if deep > DEEP or bad:
		bad = true
		return null
	return _of(_byte(), deep)


func _of(what: int, deep: int):
	if what >= NEAR:
		if what - NEAR >= _words.size():
			bad = true
			return null
		return _words[what - NEAR]
	if what >= SMALL:
		return what - SMALL
	match what:
		NOTHING:
			return null
		NO:
			return false
		YES:
			return true
		WHOLE:
			return _take_signed()
		HUNDREDTHS:
			return _take_hundredths()
		THOUSANDTHS:
			return _take_signed() / 1000.0
		REAL:
			if _b.size() - _p < 8:
				bad = true
				return null
			_p += 8
			var x := _b.decode_double(_p - 8)
			if not is_finite(x):
				bad = true
				return null
			return x
		WORD:
			var n := _take_number()
			if n >= _words.size():
				bad = true
				return null
			return _words[n]
		TEXT:
			return _take_letters()
		PLACE:
			return [_take_hundredths(), _take_hundredths()]
		LIST:
			var out := []
			for i in _many():
				out.append(_take(deep + 1))
				if bad:
					return null
			return out
		TABLE:
			var out := {}
			for i in _many():
				var k := _take_key()
				out[k] = _take(deep + 1)
				if bad:
					return null
			return out
	bad = true
	return null


## Over 1000, because plain() rounds that way and both sides have to come to the very same number.
func _take_hundredths() -> float:
	return _take_signed() * 10 / 1000.0


func _take_change(old, deep: int):
	if deep > DEEP:
		bad = true
		return null
	var what := _byte()
	if what == STEP:
		if not _is_place(old):
			bad = true
			return null
		var to := []
		for i in 2:
			var by := _take_signed()
			if absi(by) > 8001:
				bad = true
				return null
			to.append((roundi(old[i] * 100.0) + by) * 10 / 1000.0)
		return to
	if what != DIG:
		return _of(what, deep)
	if old is Dictionary:
		var out: Dictionary = old.duplicate()
		var many := _many()
		var there := _names_in(old) if many > 0 else []
		for i in many:
			var k := _take_key(there)
			if _p < _b.size() and _b[_p] == GONE:
				_p += 1
				out.erase(k)
			elif _p < _b.size() and _b[_p] == LIKE:
				_p += 1
				var twin := _take_key(there)
				if not old.has(twin):
					bad = true
					return null
				out[k] = _take_change(old[twin], deep + 1)
			else:
				out[k] = _take_change(old.get(k), deep + 1)
			if bad:
				return null
		return out
	if old is Array:
		var out: Array = old.duplicate()
		for i in _many():
			var k := _take_number()
			if k >= out.size():
				bad = true
				return null
			out[k] = _take_change(old[k], deep + 1)
			if bad:
				return null
		return out
	bad = true
	return null
