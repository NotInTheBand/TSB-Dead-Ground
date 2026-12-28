extends SceneTree
## Every rule of screen/hand.gd: who is chosen, whom the camera follows, who gets an order.

var _n := 0
var _bad := 0


func _ok(what: String, yes: bool) -> void:
	_n += 1
	if not yes:
		_bad += 1
		print("wrong: ", what)


func _new():
	var h = load("res://dead_ground/screen/hand.gd").new()
	h.begin("p1")
	h.own(["p1", "timur", "yegor"])
	return h


func _initialize() -> void:
	var go := {"do": "go", "at": [1.0, 2.0], "run": false}
	var h = _new()
	_ok("the own person is chosen and followed at the start", h.chosen == ["p1"] and h.follows == "p1")
	_ok("alone, an order needs no `who`", h.order(go) == go)
	h.freed()
	_ok("WASD ends the following", h.follows == "")
	for w in [go, {"do": "attack", "target": "x"}, {"do": "use", "target": "x", "how": ""}, {"do": "hold"}, {"do": "pocket", "n": 0}]:
		h.order(w)
		_ok("no order brings the camera back: " + w.do, h.follows == "")
	h.click("timur")
	_ok("a click chooses one and moves no camera", h.chosen == ["timur"] and h.follows == "")
	_ok("the order goes to him", h.order(go).get("who") == "timur" and not go.has("who"))
	_ok("in words that get through to the rules", h.order(go).keys().all(func(k): return typeof(k) == TYPE_STRING))
	_ok("the gaze follows the pointer only for the own person", not h.looks())
	h.click("p1", true)
	_ok("Shift adds", h.chosen == ["timur", "p1"] and h.order(go).who == "timur,p1" and h.looks())
	h.click("timur", true)
	_ok("Shift takes out", h.chosen == ["p1"])
	h.click("", true)
	_ok("Shift on empty ground keeps the choice", h.chosen == ["p1"])
	h.click("zed")
	_ok("somebody else's is empty ground", h.chosen == [])
	_ok("nobody chosen, nobody ordered", h.order(go) == {} and h.order({"do": "use", "target": "x", "how": ""}) == {} and not h.looks())
	_ok("but one can still get free, and use a pocket", h.order({"do": "attack"}) == {"do": "attack"} and h.order({"do": "pocket", "n": 1}).n == 1)
	h.back()
	_ok("Space chooses and follows the own person again", h.chosen == ["p1"] and h.follows == "p1")
	h.click("")
	_ok("letting go doesn't end the following", h.follows == "p1" and h.chosen == [])
	h.box(["yegor", "p1", "zed"])
	_ok("a box chooses several of one's own, the own person first", h.chosen == ["p1", "yegor"] and h.follows == "p1")
	h.box(["timur"], true)
	_ok("Shift and a box add", h.chosen == ["p1", "yegor", "timur"])
	h.box([])
	_ok("an empty box lets go", h.chosen == [])
	_ok("a double click follows any of one's own", h.double("yegor") and h.follows == "yegor" and h.chosen == ["yegor"])
	_ok("and nobody else", not h.double("zed") and h.follows == "yegor")
	h.click("p1")
	_ok("one may follow one and order another", h.follows == "yegor" and h.chosen == ["p1"])
	h.click("timur")
	h.back()
	_ok("Space follows whoever is chosen", h.follows == "timur")
	h.own(["p1", "yegor"])
	_ok("whoever is gone is neither chosen nor followed", h.chosen == [] and h.follows == "")
	h.begin("p1")
	_ok("a new beginning begins with the own person", h.chosen == ["p1"] and h.follows == "p1")
	print("all %d ok" % _n if _bad == 0 else "%d of %d wrong" % [_bad, _n])
	quit(1 if _bad else 0)
