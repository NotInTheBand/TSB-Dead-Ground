extends RefCounted
## The small window for whatever is under the pointer: a pocket, an order, the photo with the traits, the weapon.

var s
var p
var above_card := false     # it stands where the window above the card would
var _last := []


func setup(screen) -> void:
	s = screen
	p = s.new_sheet()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE


func show(fresh: bool) -> void:
	var look = s.look
	var id := ""
	for part in [s.card, s.pockets, s.pack, s.vest, s.boot, s.orders, s.hints]:
		if part.p.hovered != "":
			id = part.p.hovered
	if id == "" and s.traits_open:
		id = "traits"
	if id in ["ability", "name"] and s.who_shows() == s.my_id():
		id = "traits"
	elif id in ["now.torch", "now.swap", "men.follow", "men.fire", "fold", "face", "follow"] or id.begins_with("key.") or id.begins_with("help."):
		id = ""
	if s.pockets.is_dragged() or s.window.kind in ["chat", "ways", "choice"] and not id.begins_with("order."):
		id = ""
	var of = null
	if id.begins_with("pocket."):
		var bag: Array = look.list(s.me, "bag")
		var n := int(id.get_slice(".", 1)) - 1
		of = bag[n] if n < bag.size() else null
	elif id == "back":
		of = [s.pack.worn(), s.pack.open]
	elif id == "chest":
		of = [s.vest.worn(), s.vest.plates()]
	elif id in ["vest.front", "vest.back"]:
		of = [s.vest.plates()[int(id == "vest.back")], s.vest.has_spare()]
	elif id in ["vest.fit", "vest.drop"]:
		id = ""
	elif id.begins_with("vest."):
		of = s.vest.holds()[int(id.get_slice(".", 1))]
	elif id in ["pack.shut", "pack.drop"]:
		id = ""
	elif id.begins_with("pack."):
		var n := int(id.get_slice(".", 1))
		of = s.pack.holds()[n] if n < s.pack.holds().size() else null
	elif id in ["boot.shut", "boot.all", "boot.share"]:
		id = ""
	elif id.begins_with("boot."):
		var n := int(id.get_slice(".", 1))
		of = s.boot.holds()[n] if n < s.boot.holds().size() else null
	elif id.begins_with("order."):
		of = [s.orders.states.get(id.trim_prefix("order.")), s.orders.word_of(id.trim_prefix("order."))]
	elif id != "":
		of = [s.me.get("weapon"), s.me.get("role"), s.me.get("traits"), s.me.get("name"), s.me.get("ability")]
	var now := [id, of, s.roof, s.who_shows(), s.is_folded]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	above_card = not id.begins_with("order.")
	var up: int = s.roof - 10 if above_card else s.orders.top() - 8
	var m: Dictionary = look.m
	var x: int = s.x1 - 8
	var title := ""
	var note := ""
	var rows := []              # [text, colour]
	var keys := []              # [key, word]
	var wide := roundi(m.body * 21 / 4.0) * 4
	match id.get_slice(".", 0) if id not in ["vest.front", "vest.back"] else "plate":
		"plate":
			x = s.px
			title = look.say(id)
			note = look.say("vest." + of[0])
			rows.append([look.say("vest.stops"), look.TEXT])
			if of[0] != "whole":
				rows.append([look.say("vest.fit" if of[1] else "vest.none_spare"), look.CAN if of[1] else look.WARN])
		"chest":
			title = look.thing_name(of[0]) if of[0] != "" else look.say("vest.none")
			rows.append([look.thing_hint(of[0]) if of[0] != "" else look.say("vest.none_more"), look.TEXT])
			if of[0] != "":
				rows.append(["%s: %s. %s: %s." % [look.say("vest.front"), look.say("vest." + of[1][0]).to_lower(), look.say("vest.back"), look.say("vest." + of[1][1]).to_lower()], look.TEXT])
				keys = [[look.say("keys.click"), look.say("pack.shut" if s.vest.open else "pack.open")]]
		"back":
			x = s.px
			title = look.thing_name(of[0]) if of[0] != "" else look.say("pack.none")
			rows.append([look.thing_hint(of[0]) if of[0] != "" else look.say("pack.none_more"), look.TEXT])
			if of[0] != "":
				keys = [[s.key_name("pack"), look.say("pack.shut" if of[1] else "pack.open")]]
		"pocket", "pack", "boot", "vest":
			x = s.px
			var thing: String = look.text(of, "thing")
			if thing != "":
				title = look.thing_name(thing)
				note = look.say("thing_window.count", {"n": int(look.num(of, "count", 1))})
				for l in look.list(look.dict(look.dict(look.words, "things"), thing), "lines"):
					rows.append([str(l), look.TEXT])
				for k in ["gain", "same"]:
					if look.has("weapons.%s.%s" % [thing, k]) and look.say("weapons.%s.%s" % [thing, k]) != "":
						rows.append([look.say("weapons.%s.%s" % [thing, k]), look.TEXT])
				if look.has("things.%s.but" % thing):
					rows.append([look.say("things.%s.but" % thing), look.WARN])
				if rows.is_empty():
					rows.append([look.thing_hint(thing), look.TEXT])
				# always the same: left uses, right moves it to the other side
				var click: String = look.say("keys.click")
				var over: String = look.say("boot.put" if s.boot.kit().is_empty() else "gear.hand") if s.boot.is_open() else look.say("vest.fit") if thing == s.vest.SPARE and s.vest.wants(thing) else look.say("vest.put") if s.vest.wants(thing) else look.say("pack.put") if s.pack.worn() != "" else ""
				if id.begins_with("vest."):
					keys = [[click, look.say("vest.load")], [look.say("keys.right_click"), look.say("pack.take")]]
				elif id.begins_with("boot.") and s.boot.is_his(s.boot.id()):
					var place := int(id.get_slice(".", 1))
					keys = [[click, look.say("gear.swap" if place in [0, 1, 4] else "gear.fit" if place in [2, 3] else "gear.use")], [look.say("keys.right_click"), look.say("gear.hand")]]
				elif id.begins_with("boot.") and s.boot.is_dead():
					keys = [[click, look.say("boot.take")]]
				elif id.begins_with("boot."):
					keys = [[look.say("keys.right_click"), look.say("boot.take")]]
					if thing in ["dressing", "tin", "torch"] or look.WEAPONS.has(thing):
						keys.push_front([click, look.say("thing_window.use")])
				elif id.begins_with("pack."):
					keys = [["1 - 6", look.say("pack.take")]] if s.pack.swaps >= 0 else [[click, look.say("thing_window.use")], [look.say("keys.right_click"), over if s.boot.is_open() or s.vest.wants(thing) else look.say("pack.take")]]
				else:
					keys = [[click, look.say("thing_window.use")]]
					keys.append([look.say("keys.right_click"), over] if over != "" else [look.say("keys.drag"), look.say("thing_window.drop")])
		"order":
			x = s.ox if not s.is_folded else s.hx
			title = look.say("orders.%s.name" % of[1])
			note = s.key_name(id.trim_prefix("order."))
			rows.append([look.say("orders.%s.more" % of[1]), look.TEXT])
			var why: String = look.tame(of[0].get("why") if of[0] is Dictionary else "", 160)
			if why != "" and look.text(of[0], "state") == "off":
				rows.append([why, look.WARN])
		"weapon":
			x = roundi((s.bar.gun + 8) * s.b)
			var weapon: Dictionary = look.dict(s.me, "weapon")
			var called: String = look.text(weapon, "id")
			if called != "" and called != "hands":
				title = look.say("weapons.%s.name" % called)
				if look.thing_hint(called) != "":
					rows.append([look.thing_hint(called), look.TEXT])
				for k in ["gain", "same"]:
					if rows.is_empty() and look.has("weapons.%s.%s" % [called, k]) and look.say("weapons.%s.%s" % [called, k]) != "":
						rows.append([look.say("weapons.%s.%s" % [called, k]), look.TEXT])
				var ways: Array = look.list(weapon, "ways").filter(func(w) -> bool: return w is String).slice(0, 2)
				if not ways.is_empty():
					var into: Array = ways.map(func(w) -> String: return look.say("weapons.%s.%s" % [w, "short" if ways.size() > 1 and w != ways[-1] else "name"]))
					rows.append([look.say("card.can_become", {"what": look.say("card.or").join(into)}), look.TEXT])
					var missing: String = look.text(weapon, "missing")
					rows.append([look.say("card.needs_bench", {"what": look.thing_name(missing).to_lower()}), look.WARN] if missing != "" else [look.say("card.ready"), look.CAN])
				if rows.is_empty():
					title = ""
		"name":
			title = look.tame(s.man(s.who_shows()).get("name"), 60)
		"traits": return _traits()
	if title == "":
		p.close()
		return
	if rows.is_empty() and keys.is_empty():
		return _line(title, s.card.p.spots[id].position.x - 8 if s.card.p.spots.has(id) else x)
	# as wide as its keys need
	var row_wide: int = 2 * m.pad - 18
	for k in keys:
		row_wide += p.key("", 0, 0, k[0], {"measure": true}) + 8 + look.wide(k[1], m.small) + 22
	var w := maxi(wide, ceili(row_wide / 4.0) * 4)
	var nh: int = look.lh(m.name)
	var l: int = m.L + 2
	var high: int = m.pad * 2 + nh + (4 if not rows.is_empty() else 0)
	for r in rows:
		high += maxi(l, look.high(r[0], m.body, w - 2 * m.pad))
	if not keys.is_empty():
		high += 8 + m.LS + 4
	x = mini(x, m.w - w - 8)
	var y: int = up - high
	p.begin(Rect2(x, y, w, high))
	p.plate(x, y, w, high, look.CARD, look.LAM_EDGE, {"line": 1, "tile": "metal"})
	var nw: int = look.wide(note, m.small) if note != "" else 0
	p.text("tip.name", x + m.pad + 2, y + m.pad, w - 2 * m.pad - nw - 8, nh, title, m.name, {"bold": true})
	if note != "":
		p.text("tip.count", x + w - m.pad - nw - 6, y + m.pad, nw, nh, note, m.small, {"a": "right", "c": look.SOFT})
	var yy: int = y + m.pad + nh + 4
	for i in rows.size():
		var rh: int = look.high(rows[i][0], m.body, w - 2 * m.pad)
		p.lines("tip.line%d" % i, x + m.pad + 2, yy + maxi(0, roundi((l - rh) / 2.0)), w - 2 * m.pad, rows[i][0], m.body, {"c": rows[i][1]})
		yy += maxi(l, rh)
	if not keys.is_empty():
		yy += 8
		p.block(x + m.pad + 2, yy - 4, w - 2 * m.pad - 4, 1, look.SEAM)
		yy += 2
		var kx: int = x + m.pad + 2
		for i in keys.size():
			var k: int = p.key("tip.key%d" % i, kx, yy, keys[i][0], {"edge": look.CAN if i == 0 else look.CELL_EDGE, "c": look.CAN if i == 0 else look.TEXT})
			var kw: int = look.wide(keys[i][1], m.small)
			p.text("tip.do%d" % i, kx + k + 8, yy, kw, m.LS, keys[i][1], m.small)
			kx += k + 8 + kw + 22
	p.done()


## One sentence, such as a name that was cut.
func _line(said: String, x: float) -> void:
	var look = s.look
	var m: Dictionary = look.m
	var w: int = mini(look.wide(said, m.body) + 2 * m.pad, m.w - 16)
	var h: int = m.L + 16
	x = minf(x, m.w - w - 8)
	p.begin(Rect2(x, s.roof - 10 - h, w, h))
	p.plate(x, s.roof - 10 - h, w, h, look.CARD, look.LAM_EDGE, {"line": 1, "tile": "metal"})
	p.text("tip.name", x + m.pad, s.roof - 2 - h, w - 2 * m.pad, m.L, said, m.body)
	p.done()


## Over the photo: the role, what only it can do and with which key, and the four traits by name.
func _traits() -> void:
	var look = s.look
	var m: Dictionary = look.m
	var role: String = look.text(s.me, "role")
	var can: String = look.say("roles.%s.can" % role) if role != "" else ""
	var traits: Dictionary = look.dict(s.me, "traits")
	var row: int = maxi(m.L, m.sign) + 4
	var names := 0
	var fors := 0
	for k in look.TRAITS:
		names = maxi(names, look.wide(look.say("traits." + k), m.body, true))
		fors = maxi(fors, look.wide(look.say("traits.%s_for" % k), m.body))
	var tw: int = floori((m.sign - 2 * m.one) / 4.0) + 3 * m.one
	var steps: int = 4 * tw + 3 * m.one
	var inner: int = ceili((m.sign + 10 + names + 14 + steps + 16 + fors) / 4.0) * 4
	var w: int = inner + 2 * m.pad + 4
	var nh: int = look.lh(m.name)
	var ch: int = maxi(m.L, look.high(can, m.body, inner))
	var whole: String = look.tame(s.me.get("name"), 60)
	if s.card.name_fits():
		whole = ""                      # it stands on the card
	var why: String = look.tame(look.dict(s.me, "ability").get("why"), 120)
	var high: int = 2 * m.pad + nh + (m.L if whole != "" else 0) + (m.L if why != "" else 0) + ch + 10 + (4 * row if not traits.is_empty() else 0)
	var x: int = s.cx + m.pad
	var y: int = mini(s.fy, s.roof) - 10 - high
	p.begin(Rect2(x, y, w, high))
	p.plate(x, y, w, high, look.CARD, look.LAM_EDGE, {"line": 1, "tile": "metal"})
	x += m.pad + 2
	y += m.pad - 2
	var k_w := 0
	if role != "":
		k_w = p.key("tip.key", 0, 0, s.key_name("ability"), {"measure": true})
		p.key("tip.key", x + inner - k_w, y + roundi((nh - look.lh(m.key)) / 2.0), s.key_name("ability"), {"edge": look.CAN, "c": look.CAN})
	p.text("tip.role", x, y, inner - k_w - 8, nh, look.say("roles.%s.name" % role) if role != "" else "", m.name, {"bold": true})
	y += nh
	if whole != "":
		p.text("tip.whole", x, y, inner, m.L, whole, m.body)
		y += m.L
	p.lines("tip.can", x, y, inner, can, m.body, {"c": look.SOFT})
	y += ch + 6
	if why != "":
		p.text("tip.why", x, y - 4, inner, m.L, why, m.body, {"c": look.WARN})
		y += m.L
	if not traits.is_empty():
		p.block(x, y, inner, 1, look.SEAM)
		y += 6
		for k in look.TRAITS:
			var at := x
			p.icon("sign-" + k, at, y + roundi((row - m.sign) / 2.0), m.sign, look.TEXT)
			at += m.sign + 10
			p.text("trait." + k, at, y, names, row, look.say("traits." + k), m.body, {"bold": true})
			at += names + 14
			p.steps(at, y + roundi((row - m.bar) / 2.0), tw, m.bar, roundi(look.num(traits, k)))
			at += steps + 16
			p.text("trait.%s.for" % k, at, y, x + inner - at, row, look.say("traits.%s_for" % k), m.body, {"c": look.SOFT})
			y += row
	p.done()
