extends SceneTree
## Test players go through the street, all but the first over real packets with a made-up line of 80 ms there and back and 2 % lost.
##   godot --headless --path . --script dev/tests/together_bots.gd [-- players=3 seeds=4]
## Fails if nobody gets through or if a packet is refused.

const MOST_MINUTES := 14.0


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var only := 0
	var seeds := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("players="):
			only = int(a.get_slice("=", 1))
		elif a.begins_with("seeds="):
			seeds = int(a.get_slice("=", 1))
	var through := 0
	var all := 0
	for players in ([2, 4] if only == 0 else [only]):
		for s in seeds:
			all += 1
			var r := _play(kit, players, s + 1)
			through += int(r.how == "through")
			print("%d players, seed %d: %s after %.1f min, down %d, helped up %d, back %d, KB/s to each %s, largest packet %d, refused %d, wholes %s, set down anew %s" % [
				players, s + 1, r.how, r.minutes, r.down, r.ups, r.back, r.rates, r.largest, r.refused, r.wholes, r.snaps])
			kit.ok("nothing refused", r.refused == 0)
			kit.ok("under 4 KB/s for each", r.rates.max() < 4.0)
			kit.ok("nobody lost the thread for good", r.wholes.max() <= 6)
	kit.ok("somebody gets through (%d of %d)" % [through, all], through > 0)
	kit.done(self)


func _play(kit, players: int, seed_: int) -> Dictionary:
	var g = load("res://dev/tests/group.gd").new()
	var roles: Array = ["driver", "medic", "scout", "signaller"].slice(0, players)
	kit.ok("everybody gets in", g.setup(kit, kit.street(), roles, seed_, {"delay": 0.04, "jitter": 0.01, "loss": 0.02}))
	var w = g.w
	var bots := []
	for k in players:
		var b = load("res://dev/tests/bot.gd").new()
		b.setup(kit.lib, "p%d" % (k + 1), "careful" if k == 0 else "follower", seed_ * 10 + k, w.body.sees if k == 0 else g.grounds[k - 1].sees, "" if k == 0 else "p1")
		bots.append(b)
	var before: Array = g.back.map(func(l): return l.sent)
	while w.over.is_empty() and w.time < MOST_MINUTES * 60.0 and w.count.back < 3:
		g.step()
		if w.turn % 4 == 0:
			for k in players:
				var there = w if k == 0 else g.guests[k - 1]
				if k == 0 or there.has_view():
					bots[k].think(there)
	g.pass_time(1.0)
	var out := {"how": "through" if w.over.get("how", "") == "through" else "not through", "minutes": w.time / 60.0, "down": 0, "ups": 0, "back": w.count.back, "largest": 0,
		"refused": g.host.told.refused, "rates": [], "wholes": [], "snaps": []}
	for n in w.count.down.values():
		out.down += n
	for n in w.count.ups.values():
		out.ups += n
	for k in players - 1:
		out.rates.append(snappedf((g.back[k].sent - before[k]) / w.time / 1000.0, 0.01))
		out.largest = maxi(out.largest, g.back[k].most)
		out.refused += g.guests[k]._strange
		out.wholes.append(g.guests[k].told.wholes)
		out.snaps.append(g.guests[k].told.snaps)
	if out.how == "through":
		kit.ok("everybody hears that it is over", g.guests.all(func(q): return not q.over.is_empty()))
	g.let_go()
	return out
