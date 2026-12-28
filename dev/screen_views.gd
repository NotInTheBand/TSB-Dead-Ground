extends RefCounted
## Made-up views for trying the screen: the art team's six states and what else can happen.

const ALL := ["normal", "friend_down", "down", "car", "upgrade", "pocket", "order", "traits", "names", "weapon", "five", "man", "nobody", "nobody_five", "open", "down_men", "far", "new", "lamp", "hand", "doing", "held", "choice", "talk", "asking", "chat", "dead", "alone", "hostile"]
const NASTY := ["[color=red][url=http://x]Click me[/url][/color]", "\u202eevil\u202c Zoë\nsecond line", "Ḩ̷̢̛̥͕͈̝̞̟͖͇͑̓̿̏̋̽ḛ̶̈́̎͒̅l̵̝̿p̷̙̈́ Владимир Александрович Преображенский 指挥官 قائد"]


static func scene() -> Dictionary:
	var houses := []
	var walls := []
	var props := []
	var n := 0
	for r in [[4, 6, 14, 10], [4, 24, 14, 12], [2, 46, 16, 10], [5, 66, 13, 14], [4, 90, 14, 12], [3, 112, 15, 14], [34, 8, 16, 12], [34, 30, 13, 10], [34, 48, 17, 14], [35, 72, 13, 10], [34, 92, 18, 15],
			[34, 116, 14, 12], [60, 10, 12, 9], [62, 34, 12, 12], [60, 58, 12, 14], [62, 86, 14, 10], [60, 110, 14, 12]]:
		n += 1
		houses.append({"id": "h%d" % n, "name": "No. %d" % n, "rect": r, "enter": n == 7})
		var a := [r[0], r[1]]
		var b := [r[0] + r[2], r[1]]
		var c := [r[0] + r[2], r[1] + r[3]]
		var d := [r[0], r[1] + r[3]]
		for w in [[a, b], [b, c], [c, d], [d, a]]:
			walls.append({"from": w[0], "to": w[1], "height": 5, "kind": "house", "hides": true, "stops": true})
	for t in [[21, 30], [21, 60], [31, 44], [31, 88], [55, 70], [30, 118]]:
		props.append({"id": "t%d" % t[1], "kind": "tree", "at": t, "size": [1, 1], "height": 6, "blocks": "walk"})
	props.append({"id": "car", "kind": "car", "at": [24, 74], "size": [2, 4.5], "height": 1.5, "turn": 0.3, "blocks": "walk"})
	return {"id": "try", "size": [0, 0, 80, 140], "ground": [{"kind": "road", "rect": [22, 0, 7, 140]}, {"kind": "road", "rect": [0, 83, 80, 6]}, {"kind": "road", "rect": [54, 0, 5, 83]},
		{"kind": "pavement", "rect": [19, 0, 3, 140]}, {"kind": "pavement", "rect": [29, 0, 3, 140]}, {"kind": "grass", "rect": [30, 60, 24, 12]}],
		"buildings": houses, "walls": walls, "props": props, "windows": [], "doors": [{"id": "d1", "from": [34, 12], "to": [34, 14], "open": true}]}


static func _man(id: String, called: String, health: int, at: Array) -> Dictionary:
	return {"id": id, "name": called, "does": "come", "fire": true, "health": health, "is": "up", "left": 0.0, "rounds": 50, "most": 60, "at": at}


## Who is chosen in it, and whom the camera follows.
static func chosen(state: String) -> Array:
	match state:
		"five": return [["p1", "zakhar", "timur"], "p1"]
		"man": return [["zakhar"], "p1"]
		"nobody", "nobody_five": return [[], ""]
		"open": return [["p1"], ""]
	return [["p1"], "p1"]


static func of(state: String) -> Dictionary:
	var v := {"time": 100.0, "scene": "try", "place": "Bondarnaya Street", "over": {},
		"me": {"id": "p1", "name": "Your name", "role": "driver", "at": [25, 84], "facing": 1.25, "state": "up", "left": 0.0, "health": 72, "most": 100, "wounds": 1, "breath": 0.22, "stance": "creep",
			"traits": {"eyes": 2, "hands": 4, "legs": 3, "nerve": 2}, "conditions": ["wounded", "tired"], "weapon": {"id": "pistol", "rounds": 9, "spare": 27, "ways": ["pistol_quiet", "pistol_long"], "missing": "parts"},
			"other": {"id": "spade"}, "bag": [{"thing": "dressing", "count": 2}, {"thing": "stim", "count": 1}, {"thing": "tin", "count": 1}, {"thing": "bottle", "count": 3}, {"thing": "pistol_rounds", "count": 27}, {"thing": "torch", "count": 1}],
			"tag": true, "doing": null, "sight": {"wide": 1.75, "far": 32.0, "near": 3.0}},
		"friends": [{"id": "p2", "name": "Friend one", "role": "signaller", "health": 88, "state": "up", "seen": false, "heard": {"at": [25, 50], "off": 6.0, "age": 3.0}},
			{"id": "p3", "name": "Friend two", "role": "scout", "health": 46, "state": "up", "seen": false, "heard": {"at": [8, 84], "off": 7.0, "age": 9.0}},
			{"id": "p4", "name": "Friend three", "role": "medic", "health": 100, "state": "up", "seen": true, "heard": null}],
		"seen": {"p4": {"kind": "hero", "at": [29, 98]}}, "spots": {}, "things": {}, "doors": {}, "at_hand": null,
		"orders": [], "goals": [{"id": "a", "text": "Get to the post office", "done": false}, {"id": "b", "text": "Find something to hold", "done": true}], "offers": [], "choice": null}
	var off := ["help", "ride", "drive"]
	var on := ["quiet"]
	var must := []
	match state:
		"names":
			v.me.name = "Maximiliana v. Hohenberg"
			v.me.weapon = {"id": "pistol_quiet", "rounds": 9, "spare": 27, "ways": []}
			for i in 3:
				v.friends[i].name = ["Севастьян Благовещенский", "Александра Добровольская", "Winterwanderer of Norrby"][i]
		"friend_down":
			v.friends[0].merge({"state": "down", "left": 41.0, "health": 0}, true)
			on = []
			off = ["ride", "drive"]
			must = ["help"]
		"down", "hostile":
			v.me.merge({"state": "down", "left": 47.0, "health": 0, "wounds": 1}, true)
			off = ["attack", "hold", "take", "use", "help", "drop", "ride", "drive", "quiet"]
			on = []
			must = ["call"]
		"car":
			v.me.car = {"id": "van", "kind": "post_van", "health": 64, "most": 100, "loud": true, "seats": ["p1", "p2", "p3", null]}
			off = ["attack", "take", "use", "help", "drop"]
			on = ["drive"]
		"upgrade":
			v.me.weapon.missing = ""
			v.me.bag[5] = {"thing": "parts", "count": 1}
			v.at_hand = {"target": "bench", "label": "Workbench", "verbs": [{"how": "pistol_quiet", "label": "Make it the muffled pistol", "seconds": 8, "loud": 6, "can": true},
				{"how": "pistol_long", "label": "Make it the long pistol", "seconds": 8, "loud": 6, "can": true}]}
		"hand": v.at_hand = {"target": "s1", "label": "Kitchen cupboard", "verbs": [{"how": "search", "label": "Search it", "seconds": 3, "loud": 4, "can": true},
			{"how": "force", "label": "Break it open", "seconds": 1.5, "loud": 25, "can": true}, {"how": "lift", "label": "Push it before the door", "seconds": 0, "loud": 0, "can": false, "why": "Two people have to push."}]}
		"doing": v.me.doing = {"what": "search", "label": "Searching the cupboard", "share": 0.4, "target": "s1"}
		"held": v.me.merge({"state": "grabbed", "free": 0.55, "health": 41, "conditions": ["wounded", "bandaged", "tired"]}, true)
		"choice": v.choice = {"id": "roll", "text": "The handset is in your hand.", "answers": ["Say your name", "Say Lidia's name", "Say nothing"], "left": 18.0}
		"dead": v.me.merge({"state": "dead", "health": 0, "wounds": 2}, true)
		"alone":
			v.friends = []
			v.me.weapon = {"id": "crowbar", "ways": []}
			v.me.other = null
			v.me.role = "medic"
			v.me.tag = true
			v.me.breath = 0.18
			v.me.conditions = ["torch", "overshoes"]
			v.me.bag = [{"thing": "battery", "count": 1}, {"thing": "chemist_key", "count": 1}, {"thing": "overshoes", "count": 1}, {"thing": "spade", "count": 1}, {"thing": "parts", "count": 2}, {"thing": "something_new", "count": 1}]
	if state in ["five", "man", "nobody_five", "down_men", "far"]:
		v.me.men = [_man("zakhar", "Захар", 90, [27, 80]), _man("timur", "Тимур", 100, [23, 80]), _man("lyosha", "Лёша", 38, [28, 86]), _man("kostya", "Костя", 0, [45, 60])]
		v.me.men[0].merge({"rounds": 5, "most": 20}, true)
		v.me.men[3].merge({"is": "down", "left": 41.0}, true)
	if state == "man":
		v.me.men[3].merge({"is": "grabbed", "health": 64}, true)
	if state == "down_men":
		v.me.merge({"state": "down", "left": 47.0, "health": 0, "wounds": 1}, true)
	if state in ["lamp", "five", "open", "down_men"]:
		v.me.conditions.append("torch")
	if state in ["talk", "hostile"]:
		v.offers = [{"id": "jar", "label": "Say when, and she drops a jar"}]
	if state == "hostile":
		v.me.name = NASTY[0] + "x".repeat(200)
		v.place = NASTY[1]
		v.me.role = "medic"
		v.goals[0].text = "Get [img]res://x.png[/img] to {p2}'s post office before the evening roll is over, all of you together"
		for i in 3:
			v.friends[i].name = [NASTY[2], NASTY[1], "W".repeat(200)][i]
		v.friends[1].merge({"state": "down", "left": 12.0}, true)
		v.friends[2].state = "dead"
	if state != "alone":
		for id in ["move", "attack", "hold", "look", "take", "use", "help", "drop", "ride", "drive", "call", "quiet"]:
			v.orders.append({"id": id, "state": "now" if id in must else "on" if id in on else "off" if id in off else "can", "why": "Nobody is down." if id == "help" else "There is no car here." if id in off else ""})
	else:
		for id in ["move", "attack", "hold", "look", "take", "use", "help", "drop", "ride", "drive", "call", "quiet"]:
			v.orders.append({"id": id, "state": "can", "why": ""})
	return v
