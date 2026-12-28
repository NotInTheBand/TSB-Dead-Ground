extends SceneTree
## What one person pays for a fight, in an open field: with the spade or the pistol, against one to four who come.
## Not a try that can fail: it prints a table for whoever changes numbers.


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	print("against          | won | health left | seconds | shots")
	for case in [["spade", 1, "stander"], ["spade", 2, "stander"], ["spade", 3, "stander"], ["spade", 4, "stander"], ["spade", 1, "stander_helmet"],
			["hands", 1, "stander"], ["crowbar", 1, "stander"], ["pistol", 1, "stander"], ["pistol", 2, "stander"], ["pistol", 3, "stander"], ["pistol_quiet", 2, "stander"], ["pistol_long", 2, "stander"], ["pistol", 1, "stander_helmet"]]:
		var won := 0
		var left := 0.0
		var time := 0.0
		var shots := 0
		for seed_ in 24:
			var f: Dictionary = kit.field({"infected": []})
			for k in case[1]:
				f.infected.append({"id": "z%d" % k, "kind": case[2], "at": [11.0 + k * 1.5, -2.0 + k * 2.0], "facing": PI, "players": 1})
			var w = kit.world(f, ["driver"], seed_)
			var h: Dictionary = w.s.heroes.p1
			if case[0] != "hands":
				w.things.give(w, h, case[0], 1, 8)
			for i in w.s.infected.values():
				w.infected.wake(w, i)
				i.state = "hunt"
				i.last = h.at
				i.sure = 1.0
			var t := 0.0
			while t < 60.0 and h.state != "down" and w.s.infected.values().any(func(i): return i.state != "dead"):
				if w.turn % 6 == 0:
					if h.state == "grabbed":
						w.wish("p1", {"do": "attack"})
					else:
						var near = null
						for id in h.seen:
							if w.s.infected[id].state != "dead" and (near == null or w.s.infected[id].at.distance_to(h.at) < near.at.distance_to(h.at)):
								near = w.s.infected[id]
						if near != null and (w.weapons[case[0]].kind == "shot" or near.at.distance_to(h.at) < 2.4):
							if h.want.get("target", "") != near.id:
								w.wish("p1", {"do": "attack", "target": near.id})
						elif near != null:
							w.wish("p1", {"do": "look", "at": w.plain(near.at)})
						else:
							w.wish("p1", {"do": "look", "at": w.plain(h.at + Vector2.from_angle(t * 3.0) * 3.0)})
				kit.run(w, 0.05)
				t += 0.05
			if h.state != "down":
				won += 1
				left += h.health
				time += t
			shots += w.count.shots
		print("%-12s %d %-7s| %3d%% | %3.0f | %4.1f | %.1f" % [case[0], case[1], "helmet" if case[2] != "stander" else "", won * 100 / 24, left / maxf(1, won), time / maxf(1, won), shots / 24.0])
	quit()
