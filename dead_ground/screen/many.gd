extends RefCounted
## When there are many of them: one paper says about how many are in sight and where most of them are, and how many are at one
## already. Counted now and then from what this player sees, so it says nothing that nobody could count. It also knows how many
## are close to each of one's people, for their list (screen/own.gd).

const FROM := 15            # as many have to be in sight until it is said, and it goes when fewer than two thirds are left
const AGAIN := 0.5          # seconds from count to count
const CLOSE := 2.5          # metres
const OUT_OF_SIGHT := 3     # so many of them, and the paper says where
const FORGETS := 20.0       # seconds after which nobody knows where one is that isn't seen any more
const NEAR := 25.0
const WAYS := ["east", "south_east", "south", "south_west", "west", "north_west", "north", "north_east"]

var s
var p
var k
var close := {}             # who: how many are within arm's reach, only those with one or more
var _count := 0
var _known := {}            # infected: [where they were last seen, when], as long as that is worth anything
var _more := []             # [side, near or far] of those out of sight, [] for none
var _way := ""
var _next := -1.0
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k = s._lib.of("screen/kit").new(s)


func count() -> void:
	if s.real < _next and s.real > _next - 2.0 * AGAIN:
		return
	_next = s.real + AGAIN
	var look = s.look
	var here: Vector2 = look.place(s.me.get("at"))
	var men := []
	var round_ := Rect2()              # nobody outside of this can be close to one of them
	for m in s.men():
		if look.place(m.get("at")).is_finite() and look.text(m, "is") not in ["down", "dead"]:
			men.append([look.text(m, "id"), look.place(m.at)])
			round_ = Rect2(men[-1][1], Vector2.ZERO) if men.size() == 1 else round_.expand(men[-1][1])
	round_ = round_.grow(CLOSE)
	close = {}
	var n := 0
	var at_one := 0
	var sum := Vector2.ZERO
	for id in look.dict(s.view, "seen"):
		var one = s.view.seen[id]
		if not one is Dictionary or look.text(one, "kind") != "infected" or look.text(one, "state") == "dead":
			continue
		var at: Vector2 = look.place(one.get("at"))
		if not at.is_finite():
			continue
		n += 1
		sum += at
		_known[id] = [at, s.real]
		if here.is_finite() and at.distance_squared_to(here) < CLOSE * CLOSE:
			at_one += 1
		if men.is_empty() or not round_.has_point(at):
			continue
		for m in men:
			if at.distance_squared_to(m[1]) < CLOSE * CLOSE:
				close[m[0]] = close.get(m[0], 0) + 1
	if at_one > 0:
		close[""] = at_one
	_count = n if n >= FROM or _count > 0 and n * 3 >= FROM * 2 else 0
	_way = ""
	if _count > 0 and here.is_finite():
		var off := sum / n - here
		if off.length() > 4.0:          # all around: no side
			_way = _side(off)
	_look_back(here, look.dict(s.view, "seen"))


## A crowd is there: then a name stands only beside whoever is worst off.
func is_crowd() -> bool:
	return _count > 0


## Those who were just there and aren't seen now: where most of them are, as a player would remember it.
func _look_back(here: Vector2, now: Dictionary) -> void:
	_more = []
	var sum := Vector2.ZERO
	var n := 0
	for id in _known.keys():
		var gone: bool = s.real - _known[id][1] > FORGETS or s.real < _known[id][1]
		if gone or now.has(id):
			if gone or s.look.text(now[id], "state") == "dead":
				_known.erase(id)
			continue
		n += 1
		sum += _known[id][0]
	if _count == 0 or n < OUT_OF_SIGHT or not here.is_finite():
		return
	var off := sum / n - here
	if off.length() > 4.0:
		_more = [_side(off), "near" if off.length() < NEAR else "far"]


static func _side(off: Vector2) -> String:
	return WAYS[posmod(roundi(off.angle() / (PI / 4.0)), 8)]


## "About 50": nobody counts them one by one.
static func about(n: int) -> int:
	return roundi(n / 5.0) * 5 if n < 40 else roundi(n / 10.0) * 10 if n < 200 else roundi(n / 50.0) * 50


func show(fresh: bool) -> void:
	var now := [about(_count), _way, close.get("", 0), s.talk.under_goal(), s.camps.bottom, _more]
	if _count == 0:
		p.close()
		_last = []
		return
	if not fresh and now == _last:
		return
	_last = now
	var look = s.look
	k.begin(p, s.b)
	var said := [[look.say("many.from" if _way != "" else "many.around", {"n": now[0], "way": look.say("many.ways." + _way) if _way != "" else ""}), true, look.TEXT]]
	if now[2] > 0:
		said.append([look.say("many.close", {"n": now[2]}), true, look.DOWN])
	if not _more.is_empty():
		said.append([look.say("many.more_" + _more[1], {"way": look.say("many.ways." + _more[0])}), false, look.SOFT])
	var most: float = 2.0 * (s.size.x / s.b / 2.0 - s.friends.reach() / s.b - 10)
	var n: int = k.px(24.0, 40.0)
	var w := minf(k._parts_wide(said, n) + 40, most)
	var x: float = (s.size.x / s.b - w) / 2.0
	var y: float = k.north() + maxf(s.talk.under_goal(), s.camps.bottom) / s.b + 4.0
	k.dark(x, y, w, 44, {"slack": 1.0})
	k.parts("many", x + 16, y + 2, 40, said, 24.0, {"most": w - 28})
	k.done()


## Where the middle of the top is free again, 0 for nothing there.
func bottom() -> float:
	return (_last[3] if _last[4] == 0.0 else maxf(_last[3], _last[4])) + 56.0 * s.b if not _last.is_empty() else 0.0
