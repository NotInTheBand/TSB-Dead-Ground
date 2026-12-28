extends RefCounted
## The pages for playing together: host or join, then the room in which everybody chooses a role and says when they are
## ready. Drawn with what menu.gd is made of.

signal begin				# the host wants it to begin
signal back					# to the first page

var menu
var party
var shown := ""				# "" | "ask" | "room" | "lost"
var _last := ""
var _no := ""


func setup(menu_, party_) -> void:
	menu = menu_
	party = party_
	party.changed.connect(_changed)


func _changed() -> void:
	if party.kind == "guest" and party.stage() == "over":
		if shown != "":
			lost()
		return
	if shown == "room" or shown == "wait":
		room()


func shut() -> void:
	shown = ""


func _role_name(id: String) -> String:
	for r in menu.ROLES:
		if r[0] == id:
			return r[1]
	return id


func _field(label: String, text: String, hint: String, does: Callable) -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * menu._t()))
	menu._in.add_child(row)
	var l: Label = menu._say(label, 15, menu.SOFT, row)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = 190 * menu._t()
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.max_length = 60
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_size_override("font_size", int(16 * menu._t()))
	e.text_changed.connect(does)
	row.add_child(e)
	return e


# ---------------------------------------------------------------- host or join

func ask(no := "") -> void:
	shown = "ask"
	_no = no
	menu._again = ask
	menu._begin(760)
	menu._say("PLAY TOGETHER", 30)
	menu._say("One of you hosts, up to three join. Each leads one person and sees only what that person sees.", 15, menu.SOFT)
	_field("Your name", menu.set.name, "As the others see it", func(t: String): menu.set.name = t.strip_edges())
	_field("Port", str(party.port), "24610", func(t: String):
		if t.is_valid_int() and int(t) >= 1024 and int(t) <= 65535:
			party.port = int(t))
	menu._button("Host", true, func():
		menu.save()
		var wrong: String = party.open(_name("Host"), menu.set.role)
		if wrong == "":
			room()
		else:
			ask(wrong), menu._in)
	var e := _field("Address of the host", party.address, "192.168.1.20", func(t: String): party.address = t.strip_edges())
	var go := func(_t := ""):
		menu.save()
		var wrong: String = party.join(party.address, _name("Friend"), menu.set.role)
		if wrong == "":
			room()
		else:
			ask(wrong)
	e.text_submitted.connect(go)
	menu._button("Join", true, go, menu._in)
	if no != "":
		menu._say(no, 15, Color("#e0a060"))
	menu._say("It works within one house, or over the internet if the host's router sends this port (UDP) on to their computer. Nothing is encrypted, so only play with people you know.", 13, menu.SOFT)
	menu._button("Back", false, func():
		shown = ""
		back.emit(), menu._in)
	e.grab_focus.call_deferred()


func _name(otherwise: String) -> String:
	return menu.set.name if menu.set.name != "" else otherwise


# ---------------------------------------------------------------- the room

func room() -> void:
	var seats: Array = party.seats()
	var now := JSON.stringify([party.kind, party.stage(), party.mine(), menu.set.text, seats.map(func(s): return [s.name, s.role, s.ready, s.fixed])])
	if shown == "room" and now == _last:
		return
	_last = now
	shown = "room"
	menu._again = func():
		_last = ""
		room()
	menu._begin(760)
	menu._say("PLAY TOGETHER", 30)
	if seats.is_empty():
		menu._say("Calling %s, port %d ..." % [party.address if party.address != "" else "this computer", party.port], 16)
		menu._button("Stop", false, _leave, menu._in).grab_focus.call_deferred()
		return
	var host: bool = party.kind == "host"
	if host:
		var own: Array = party.lan.own_addresses()
		menu._say("Tell the others: %s, port %d" % [" or ".join(own.slice(0, 3)) if not own.is_empty() and not party.alone_here else "127.0.0.1", party.port], 16, menu.CAN)
	var grid := GridContainer.new()
	grid.columns = 4 if host else 3
	grid.add_theme_constant_override("h_separation", int(16 * menu._t()))
	grid.add_theme_constant_override("v_separation", int(6 * menu._t()))
	menu._in.add_child(grid)
	for i in 4:
		var s = seats[i] if i < seats.size() else null
		menu._say((s.name + (" (you)" if i == party.mine() else "")) if s != null else "Free place", 17, menu.INK if s != null else Color("#6d7270"), grid)
		menu._say(_role_name(s.role) if s != null else "", 15, menu.SOFT, grid)
		menu._say("" if s == null else ("hosts" if i == 0 else ("ready" if s.ready else "not ready yet")), 15, Color("#a5b36f") if s != null and s.ready else menu.SOFT, grid)
		if host:
			if s != null and i > 0:
				menu._button("Take out", false, party.side.remove.bind(i), grid)
			else:
				menu._say("", 15, menu.SOFT, grid)
	var me: Dictionary = seats[party.mine()]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * menu._t()))
	menu._in.add_child(row)
	var l: Label = menu._say("What you were", 15, menu.SOFT, row)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = 190 * menu._t()
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for r in menu.ROLES:
		var taken := seats.any(func(s): return s != me and s.role == r[0])
		var b: Button = menu._button(("> " if me.role == r[0] else "") + r[1], me.role == r[0], func():
			menu.set.role = r[0]
			menu.save()
			if host:
				party.side.set_me(r[0])
			else:
				party.side.seat(r[0], me.ready), row)
		var stays: bool = me.fixed and me.role != r[0]
		b.disabled = taken or stays
		if b.disabled:
			b.modulate.a = 0.45
			b.tooltip_text = "Somebody else is that already" if taken else "You go on as who you were"
	for r in menu.ROLES:
		if r[0] == me.role:
			menu._say(r[2], 15, menu.INK)
	var first: Button
	if host:
		var waits := seats.filter(func(s): return not s.ready).map(func(s): return s.name)
		first = menu._button("Begin" if waits.is_empty() else "Waiting for " + ", ".join(waits), waits.is_empty(), func():
			if party.side.all_ready():
				begin.emit(), menu._in)
		first.disabled = not waits.is_empty()
		if seats.size() == 1:
			menu._say("You can begin alone, too. Friends can also join while it runs.", 13, menu.SOFT)
	else:
		first = menu._button("I'm ready" if not me.ready else "Ready. The host begins. Press again to wait", not me.ready, func(): party.side.seat(me.role, not me.ready), menu._in)
	menu._button("Leave", false, _leave, menu._in)
	if not first.disabled:
		first.grab_focus.call_deferred()


func _leave() -> void:
	party.stop()
	ask()


# ---------------------------------------------------------------- the line is gone

func lost() -> void:
	shown = "lost"
	var why: String = party.why
	menu._again = lost
	menu._begin(620)
	menu._say("The line is gone" if why.contains("line") else "It has ended", 28)
	menu._say(why, 16)
	menu._button("Join again", true, func():
		var wrong: String = party.join(party.address, _name("Friend"), menu.set.role)
		if wrong == "":
			room()
		else:
			ask(wrong), menu._in).grab_focus.call_deferred()
	menu._button("Back", false, func():
		party.stop()
		ask(), menu._in)
