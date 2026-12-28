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
	for part in [s.card, s.pockets, s.orders]:
		if part.p.hovered != "":
			id = part.p.hovered
	if id == "" and s.traits_open:
		id = "face"
	if s.pockets.is_dragged() or s.window.kind in ["chat", "ways", "choice"] and not id.begins_with("order."):
		id = ""
	var of = null
	if id.begins_with("pocket."):
		var bag: Array = look.list(s.me, "bag")
		var n := int(id.get_slice(".", 1)) - 1
		of = bag[n] if n < bag.size() else null
	elif id.begins_with("order."):
		of = [s.orders.states.get(id.trim_prefix("order.")), s.orders.word_of(id.trim_prefix("order."))]
	elif id != "":
		of = [s.me.get("weapon"), s.me.get("other"), s.me.get("role"), s.me.get("traits"), s.me.get("tag"), s.me.get("name"), s.me.get("ability")]
	var now := [id, of]
	if not fresh and now == _last:
		return
	_last = now.duplicate(true)
	above_card = not id.begins_with("order.")
	var m: Dictionary = look.m
	var x: int = s.x1 - 8
	var title := ""
	var note := ""
	var rows := []              # [text, colour]
	var keys := []              # [key, word]
	var wide := roundi(m.body * 21 / 4.0) * 4
	match id.get_slice(".", 0):
		"pocket":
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
				keys = [[id.get_slice(".", 1), look.say("thing_window.use")], [s.key_name("drop"), look.say("thing_window.drop")]]
		"order":
			x = s.ox
			title = look.say("orders.%s.name" % of[1])
			note = s.key_name(id.trim_prefix("order."))
			rows.append([look.say("orders.%s.more" % of[1]), look.TEXT])
			var why: String = look.tame(of[0].get("why") if of[0] is Dictionary else "", 160)
			if why != "" and look.text(of[0], "state") == "off":
				rows.append([why, look.WARN])
		"weapon", "other":
			var weapon: String = look.text(look.dict(s.me, id), "id")
			if weapon != "" and weapon != "hands":
				title = look.say("weapons.%s.name" % weapon)
				for k in ["gain", "same"]:
					if look.has("weapons.%s.%s" % [weapon, k]) and look.say("weapons.%s.%s" % [weapon, k]) != "":
						rows.append([look.say("weapons.%s.%s" % [weapon, k]), look.TEXT])
				if id == "other":
					keys = [[look.say("keys.tab"), look.say("thing_window.use")]]
				if rows.is_empty() and keys.is_empty():
					title = ""
		"tag":
			title = look.say("card.tag" if s.me.get("tag") is bool and s.me.tag else "card.no_tag", {"me": look.tame(s.me.get("name"))})
		"ability":
			var role: String = look.text(s.me, "role")
			title = look.say("roles.%s.line" % role)
			note = s.key_name("ability")
			rows.append([look.say("roles.%s.can" % role), look.TEXT])
			var why: String = look.tame(look.dict(s.me, "ability").get("why"), 160)
			if why != "":
				rows.append([why, look.WARN])
		"face": return _traits()
	if title == "":
		p.close()
		return
	var w := wide
	var nh: int = look.lh(m.name)
	var l: int = m.L + 2
	var high: int = m.pad * 2 + nh + (4 if not rows.is_empty() else 0)
	for r in rows:
		high += maxi(l, look.high(r[0], m.body, w - 2 * m.pad))
	if not keys.is_empty():
		high += 8 + m.LS + 4
	if rows.is_empty() and keys.is_empty():
		w = mini(wide, look.wide(title, m.name, true) + 2 * m.pad + 4)
	x = mini(x, m.w - w - 8)
	var y: int = s.top - high - 10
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


## Over the photo: who this is, what only they can do, and the four traits.
func _traits() -> void:
	var look = s.look
	var m: Dictionary = look.m
	var w := roundi(m.body * 25 / 4.0) * 4
	var role: String = look.text(s.me, "role")
	var who: String = look.tame(s.me.get("name"), 60)
	var can: String = look.say("roles.%s.can" % role) if role != "" else ""
	var inner: int = w - 2 * m.pad
	var nh: int = look.high(who, m.name, inner, 2)
	var ch: int = look.high(can, m.body, inner)
	var row: int = m.L + 4
	var traits: Dictionary = look.dict(s.me, "traits")
	var high: int = m.pad * 2 + nh + m.L + 4 + ch + 12 + (4 * row if not traits.is_empty() else 0)
	var x: int = s.cx + m.pad
	var y: int = s.top - m.up - high - 8
	p.begin(Rect2(x, y, w, high))
	p.plate(x, y, w, high, look.CARD, look.LAM_EDGE, {"line": 1, "tile": "metal"})
	x += m.pad
	y += m.pad
	p.lines("tip.name", x, y, inner, who, m.name, {"bold": true, "most": 2})
	y += nh
	p.text("tip.role", x, y, inner, m.L, look.say("roles.%s.name" % role) if role != "" else "", m.body, {"c": look.SOFT})
	y += m.L + 4
	p.lines("tip.can", x, y, inner, can, m.body)
	y += ch + 6
	if not traits.is_empty():
		p.block(x, y, inner, 1, look.SEAM)
		y += 6
		var names := ["eyes", "hands", "legs", "nerve"]
		var tw := 0
		for k in names:
			tw = maxi(tw, look.wide(look.say("traits." + k), m.body, true))
		var d: int = roundi(m.small * 0.7)
		for k in names:
			var n := clampi(roundi(look.num(traits, k)), 0, 5)
			p.text("trait." + k, x, y, tw, row, look.say("traits." + k), m.body, {"bold": true})
			for i in 5:
				if i < n:
					p.block(x + tw + 12 + i * (d + 3), y + roundi((row - d) / 2.0), d, d, look.TEXT)
				else:
					p.frame(x + tw + 12 + i * (d + 3), y + roundi((row - d) / 2.0), d, d, look.CARD_EDGE, 1)
			var fx: int = x + tw + 12 + 5 * (d + 3) + 10
			p.text("trait.%s.for" % k, fx, y, x + inner - fx, row, look.say("traits.%s_for" % k), m.small, {"c": look.SOFT})
			y += row
	p.done()
