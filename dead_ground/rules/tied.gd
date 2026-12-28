extends RefCounted
## Somebody who lies tied to a bed, already dead, and looks at the only lamp. Once it is out he calls, and everybody within
## earshot comes, until a blow ends it or somebody leaves him a torch.
##   var tied = lib.of("rules/tied").new();  tied.setup(w)          # if the scene has a part "tied". Puts itself into w.guests
##   "tied": {"who": id of an infected of the kind "tied", "house": the house that the lamp lights, "loud", "every": seconds,
##            "brings": how many the Tide gets by his calls, one with each}
## Course: `do` {"lamp_out": true}. `when` {"tied": "calls" | "torch" | "ended"}.

const KIND := "tied"

var d := {}

var _w


func setup(w) -> void:
	_w = w
	d = w.scene.tied
	w.s.tied = {"is": "looks", "next": 0.0, "brought": 0}
	w.saved.tied = w.s.tied.duplicate(true)      # the world made its first copy before we were there
	w.guests.append(self)


func save() -> Dictionary:
	return {}


func unfit(_from: Dictionary, s: Dictionary) -> String:
	var no: String = load("res://dead_ground/rules/shape.gd").wrong(s.get("tied"), _w.s.tied)
	return no if no != "" or s.tied.is in ["looks", "calls", "torch", "ended"] else "somebody tied who does something unknown"


func load(_from: Dictionary, _whole: bool) -> void:
	pass


func close() -> void:
	_w.guests.erase(self)
	_w = null


func tick(w, dt: float) -> void:
	var m: Dictionary = w.s.tied
	var i = w.s.infected.get(d.who)
	if m.is != "ended" and (i == null or i.state == "dead"):
		m.is = "ended"
	if m.is != "calls":
		return
	m.next -= dt
	if m.next <= 0.0:
		m.next = float(d.every)
		w.noise.make(w, "shout", i.at, float(d.loud), i.id)
		# whoever is too far away for our own land to have them comes with the Tide, one more for each call
		if m.brought < int(d.get("brings", 0)) * (1.0 + 0.5 * (w.players.size() - 1)):
			var more := 1 if w.players.size() < 3 else 2
			m.brought += more
			w.tide.add(w, more)


func at_hand(w, h: Dictionary):
	var i = w.s.infected.get(d.who)
	if h.state != "up" or w.s.tied.is != "calls" or i == null or not h.seen.has(d.who) or h.at.distance_to(i.at) > w.numbers.walk.reach + 0.5:
		return null
	var has: bool = w.things.has(h, "torch") > 0
	return {"target": d.who, "label": w.kinds[i.kind].name, "verbs": [
		{"how": "leave_torch", "label": "Leave him the torch", "seconds": 1.5, "loud": 0.0, "can": has, "why": "" if has else "You have no torch"}]}


func wish(w, h: Dictionary, what: Dictionary):
	if what.get("do", "") != "use" or what.get("target", "") != d.who or not what.get("how", "") in ["", "leave_torch"]:
		return null
	var hand = at_hand(w, h)
	if hand == null:
		return "Not here"
	if not hand.verbs[0].can:
		return hand.verbs[0].why
	h.want = {}
	w.body.stop(h.id)
	w.things._do(w, h, "leave_torch", hand.verbs[0].label, hand.verbs[0].seconds, KIND, h.at)
	return ""


func done(w, h: Dictionary, what: Dictionary) -> bool:
	if what.target != KIND:
		return false
	if w.s.tied.is == "calls" and w.things.has(h, "torch") > 0:
		w.things.spend(h, "torch", 1)
		h.torch = w.things.has(h, "torch") > 0 and h.torch
		w.s.tied.is = "torch"
		w.s.lit[d.house] = true
	return true


## The picture has to put the light out, too.
func me(w, _h: Dictionary) -> Dictionary:
	return {} if w.s.lit.has(d.house) else {"lamps_out": [d.house]}


func do(w, e: Dictionary, _who: String) -> bool:
	if not e.has("lamp_out"):
		return false
	w.s.lit.erase(d.house)
	if w.s.tied.is == "looks":
		w.s.tied.is = "calls"
		w.s.tied.next = 1.5
	return true


func when(w, k: String, v):
	return w.s.tied.is == v if k == "tied" else null
