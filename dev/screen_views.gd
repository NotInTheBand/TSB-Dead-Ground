extends RefCounted
## Made-up views for trying the screen: the art team's six states and what else can happen.

const ALL := ["normal", "friend_down", "down", "car", "upgrade", "pocket", "order", "traits", "names", "weapon", "five", "man", "nobody", "nobody_five", "open", "down_men", "far", "new", "lamp", "hand", "doing", "held", "choice", "pick", "talk", "asking", "chat", "dead", "alone", "hostile", "squad", "squad_all", "squad_pick", "squad_sheet", "purse", "trade", "trade_friend", "trade_none", "trade_slip", "trade_much", "hire", "hire_two", "hire_guest", "camp", "camp_edge", "mood", "gear", "gear_bare", "gear_dead", "bag", "bag_bare", "boot", "store", "body", "crowd", "inside"]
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
		"crowd": return [["m0", "m1", "m2", "m3"], "p1"]
		"five": return [["p1", "zakhar", "timur"], "p1"]
		"man": return [["zakhar"], "p1"]
		"gear", "gear_bare": return [["timur"], "p1"]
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
			v.me.car = {"id": "van", "kind": "post_van", "health": 64, "most": 100, "loud": true, "engine": true, "speed": 10.5, "seats": ["p1", "p2", "p3", null]}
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
		"pick": v.choice = {"id": "pockets", "text": "Two things each", "answers": ["Torch", "Felt overshoes", "Dressing", "Empty bottle", "Tin of peaches"], "things": ["torch", "overshoes", "dressing", "bottle", "tin"], "takes": 2, "mine": true, "left": 0.0}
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
	if state in ["gear", "gear_bare", "gear_dead", "five", "man", "nobody_five", "down_men", "far"]:
		v.me.men = [_man("zakhar", "Захар", 90, [27, 80]), _man("timur", "Тимур", 100, [23, 80]), _man("lyosha", "Лёша", 38, [28, 86]), _man("kostya", "Костя", 0, [45, 60])]
		v.me.men[0].merge({"rounds": 5, "most": 20}, true)
		v.me.men[3].merge({"is": "down", "left": 41.0}, true)
	if state == "inside":                   # at the cupboard in No. 7, two places looked through
		v.me.at = [44.5, 10.4]
		v.me.facing = -2.2
		v.spots = {"cupboard_7": {"kind": "cupboard", "at": [43.8, 8.9], "label": "Cupboard", "searched": false},
			"sideboard_7": {"kind": "cupboard", "at": [48.6, 18.6], "label": "Sideboard", "searched": true}, "bed_7": {"kind": "bed", "at": [35.4, 9.2], "label": "Kit under the bed", "searched": true},
			"car_1": {"kind": "car", "at": [5, 62.4], "label": "Boot of the car", "searched": true}}
		v.at_hand = {"target": "cupboard_7", "label": "Cupboard", "verbs": [{"how": "search", "label": "Search", "seconds": 3.0, "loud": 0.1, "can": true, "why": ""}]}
	if state == "crowd":                    # fifty of them in the street, and five of one's own
		var names := ["Lyosha", "Zakhar", "Timur", "Hollis", "Kostya", "Nance", "Belova"]
		v.me.men = []
		for i in 7:
			v.me.men.append(_man("m%d" % i, names[i], 100 - i * 6, [20 + i * 2, 82]))
			v.me.men[-1].kind = ["rifleman", "sniper", "gunner"][i % 3]
		v.me.men[5].needs = "empty"
		for i in 52:
			v.seen["i%d" % i] = {"kind": "infected", "at": [18 + (i % 9) * 2, 44 + (i / 9) * 4], "state": "awake"}
		v.seen.i0.at = [28, 80.5]
		v.seen.i1.at = [25, 85]
	v.me.money = {"rub": 1240, "usd": 46, "last": null}
	if state == "purse":
		v.me.money.last = [{"kind": "rub", "more": -434, "why": "hire", "from": "Timur", "at": 90.0}, {"kind": "usd", "more": 4, "why": "found", "from": "A Western soldier", "at": 80.0}, {"kind": "rub", "more": 250, "why": "job", "from": "Get the generator running", "at": 70.0}]
	if state == "camp":
		v.me.camps = [{"id": "halt", "name": "The halt", "at": [0, -80], "is": "", "why": "", "would": "wary", "would_why": "some_others", "warned": false, "afar": "Lit train windows, and two of ours walking beside them", "shoots": true, "speaker": "p1"}]
	if state == "camp_edge":
		v.me.camps = [{"id": "lookout", "name": "The lookout", "at": [93, 20], "is": "on_edge", "why": "half_others", "would": "on_edge", "would_why": "half_others", "warned": true, "afar": "A red lamp", "shoots": true, "speaker": "p1"}]
	if state.begins_with("trade") and state != "trade_friend":
		v.me.trade = {"with": "lapin", "name": "Lapin", "why": "You are short of money", "friend": false, "line": "Dollars? What would I do with those here?", "pay": "rub", "takes": ["rub"], "has": {"rub": 600, "usd": 0}, "cost": 410, "worth": 50, "due": 360,
			"goods": [{"thing": "pistol_rounds", "lot": 8, "left": 4, "price": {"rub": 80}, "on": 0}, {"thing": "dressing", "lot": 1, "left": 3, "price": {"rub": 60}, "on": 1}, {"thing": "overshoes", "lot": 1, "left": 0, "price": {"rub": 90}, "on": 0}, {"thing": "rucksack", "lot": 1, "left": 1, "price": {"rub": 350}, "on": 1}],
			"mine": [{"thing": "tin", "count": 2, "lot": 1, "price": {"rub": 25}, "on": 2}, {"thing": "bottle", "count": 3, "lot": 1, "price": {}, "on": 0}, {"thing": "pistol_quiet", "count": 1, "lot": 1, "price": {}, "on": 0}]}
		v.me.at = [20, 80]
		v.me.men = [_man("timur", "Timur", 90, [22, 80]).merged({"trust": {"is": 31, "band": "low", "leaves": false, "why": []}})]
	if state in ["trade_none", "trade_slip"]:
		v.me.trade.why = "Nothing is on the counter"
		for g in v.me.trade.goods + v.me.trade.mine:
			g.on = 0
	if state == "trade_much":
		v.me.trade.why = ""
		v.me.trade.takes = ["rub", "usd"]
		v.me.trade.due = -40
		for thing in ["plate", "parts", "torch", "stim", "crowbar", "triage", "battery", "rifle_rounds"]:
			v.me.trade.goods.append({"thing": thing, "lot": 1, "left": 3, "price": {"usd": 12}, "on": 1})
			v.me.trade.mine.append({"thing": thing, "count": 4, "lot": 2, "price": {"rub": 125}, "on": int(thing == "stim")})
	if state.begins_with("hire"):
		v.me.counter = {"host": "p1", "men": ["zakhar", "timur", "lyosha", "kostya"], "draft": {}, "price": {"rub": 0, "usd": 0}, "has": {"rub": 1900, "usd": 60}, "pays": {}, "room": 20, "ready": false}
		if state != "hire":
			v.me.counter.merge({"draft": {"timur": "p1", "kostya": "p3"}, "price": {"rub": 1000}, "pays": {"rub": {"p1": 400, "p2": 200, "p3": 200, "p4": 200}}, "has": {"rub": 1400}, "ready": true, "host": "p1" if state == "hire_two" else "p2"}, true)
	if state == "trade_friend":
		v.me.trade = {"with": "p4", "name": "Friend three", "why": "", "friend": true, "rub": 120, "usd": 0, "yes": false, "theirs": {"give": {"pistol_quiet": 1, "stim": 1}, "rub": 0, "usd": 12, "yes": true},
			"mine": [{"thing": "tin", "count": 2, "lot": 1, "on": 1}, {"thing": "dressing", "count": 3, "lot": 1, "on": 0}]}
	if state == "mood":
		v.me.mood = {"is": "on_edge", "why": [["left_behind", "Kostya", -18.0], ["hungry", "", -8.0], ["held_on", "", 6.0]]}
	if state.begins_with("squad") or state == "mood":
		var names := ["Zakhar", "Timur", "Lyosha", "Kostya", "Amory", "Dacre", "Polina", "Anatoly", "Vera", "Ivan", "Zoya", "Miron", "Mayhew", "Lund", "Yefim", "Raisa", "Ives", "Remizov", "Kemp", "Nyura"]
		var skills := ["sniper", "machine gun", "rifleman", "rifleman", "rifleman", "rifleman, throws far", "speaks both languages", "driver", "reads lips", "knows every address", "hunter", "knows the water", "medic", "night watch", "lookout", "truck driver", "engineer", "mechanic", "rifleman", "baker"]
		var all := []
		for i in 20:
			var to: String = "p1" if state == "squad_all" else ["p1", "p1", "p2", "p3", "p4"][i % 5]
			var trust := {"is": [60, 82, 31, 12][i % 4], "band": ["fine", "high", "low", "gone"][i % 4], "leaves": false, "why": [["looted_town", "", -7.0], ["brought_back", "Kostya", 4.0]]}
			all.append({"id": "m%d" % i, "name": names[i], "skill": skills[i], "side": ["ru", "west", "town"][i % 3], "to": to, "is": "down" if i == 5 else "up", "health": 80, "at": [20, 80], "order": "come", "trust": trust}.merged({"needs": ["", "low", "", "plate", "empty"][i % 5]}))
			if to == "p1":
				v.me.get_or_add("men", []).append(_man("m%d" % i, names[i], 90, [27, 80]))
		v.me.squad = {"people": all, "most": 20, "host": "p1"}
		if state == "squad_all":
			v.friends = []
	if state.begins_with("gear"):
		var full := func(thing: String, n := 1) -> Dictionary: return {"thing": thing, "count": n}
		v.me.men[1].merge({"rounds": 100, "most": 180, "gun": "machine_gun"}, true)
		v.me.men[2].merge({"rounds": 0, "most": 0, "gun": "rifle", "needs": "empty"}, true)
		v.me.boot = {"id": "timur", "name": "Timur", "holds": [full.call("machine_gun", 100), full.call("carrier"), full.call("plate"), null, full.call("rucksack"),
			full.call("dressing"), null, full.call("tin", 2), null, full.call("belt", 100), null, full.call("rifle_rounds", 30), full.call("plate"), null, null, full.call("belt", 80), full.call("belt", 40), full.call("belt", 60), null],
			"kit": {"bag": 4, "pack": 6, "vest": 4, "plates": [1, 0], "rounds": 100}}
		if state == "gear_bare":
			v.me.boot.merge({"holds": [null, null, null, null, null, full.call("dressing"), null, null, null], "kit": {"bag": 4, "pack": 0, "vest": 0, "plates": [], "rounds": -1}}, true)
		if state == "gear_dead":
			v.me.boot.merge({"body": true, "watched": ["Zakhar", "Lyosha"]}, true)
	if state in ["bag", "boot", "store"]:
		v.me.pack = {"thing": "rucksack", "holds": [{"thing": "triage_kit", "count": 1}, {"thing": "battery", "count": 1}, {"thing": "tin", "count": 2}, {"thing": "white_cloth", "count": 1}, null, null]}
		v.me.vest = {"thing": "carrier", "plates": [3, 1], "holds": [{"thing": "pistol_rounds", "count": 32}, {"thing": "rifle_rounds", "count": 30}, {"thing": "pistol_rounds", "count": 6}, null]}
	if state == "boot":
		v.me.boot = {"id": "van", "name": "Boot, post van", "kind": "post_van", "holds": [{"thing": "plate", "count": 1}, {"thing": "parts", "count": 2}, {"thing": "dressing", "count": 2}, {"thing": "overshoes", "count": 1}, {"thing": "bottle", "count": 2}, {"thing": "rifle", "count": 1}, null, null, null, null, null, null]}
	if state == "store":
		var here := []
		for t in [["rifle", 5], ["rifle", 5], ["machine_gun", 40], ["pistol", 8], ["spade", 1], ["crowbar", 1], ["pistol_rounds", 32], ["pistol_rounds", 16], ["rifle_rounds", 30], ["rifle_rounds", 30], ["belt", 100], ["plate", 1], ["plate", 1], ["carrier", 1],
				["dressing", 2], ["dressing", 2], ["dressing", 2], ["stim", 1], ["triage_kit", 2], ["white_cloth", 1], ["tin", 2], ["tin", 2], ["parts", 2], ["battery", 1], ["torch", 1], ["bottle", 2], ["overshoes", 1], ["rucksack", 1], ["usd", 40]]:
			here.append({"thing": t[0], "count": t[1]})
		here.resize(54)
		v.me.boot = {"id": "store", "name": "Echo's store", "holds": here}
	if state == "body":
		v.me.men = [_man("timur", "Timur", 100, [23, 80])]
		v.me.boot = {"id": "b1", "name": "A man from Cooper Street", "body": true, "watched": ["Timur"], "holds": [{"thing": "rub", "count": 40}, {"thing": "tin", "count": 1}, {"thing": "dressing", "count": 2}]}
		v.at_hand = {"target": "b1", "label": "A man from Cooper Street", "verbs": [{"label": "Close the eyes", "how": "farewell", "can": true, "seconds": 3.0}]}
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
