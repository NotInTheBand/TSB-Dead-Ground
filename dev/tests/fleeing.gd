extends SceneTree
## Two townspeople hide in the dead end beside the truck in the street. When the dead there get up, they run for a door.
##   godot --headless --script dev/tests/fleeing.gd [-- tell]

const PLAYS := 6


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var came := 0
	var inside := 0
	var lost := 0
	var left := 0
	for n in PLAYS:
		var w = kit.world(kit.street(), ["driver"], n + 1)
		var guests: Dictionary = kit.lib.of("rules/guests").add(w, n + 1)
		var people = guests.town.people
		kit.run(w, 0.5)
		came += people.all.size()                    # nobody before that
		w.body.put("p1", "hero", Vector2(1, 91.5), 1.5, {})
		w.s.flags.at_truck = true
		var first := []
		for k in 50:
			kit.run(w, 0.5)
			if k == 0:
				first = people.all.map(func(p): return p.at)
		if n == 0:
			kit.ok("nobody was there before", came == 0)
			kit.ok("two come out of the dead end", first.size() == 2 and first.all(func(at): return at.x < -8.0))
		var here: int = people._homes.no_8["in"].size()
		inside += here
		lost += 2 - here - people.all.filter(func(p): return p.state == "up").size()
		left += people.all.filter(func(p): return p.state == "up" and p.at.distance_to(first[0]) < 6.0).size()
		if "tell" in OS.get_cmdline_user_args():
			print("%d: %d behind the door, %s" % [n + 1, here, people.all.map(func(p): return [p.id, p.at.round(), p.state, p.plan])])
		kit.lib.of("rules/guests").close(guests)
	kit.ok("most reach the door (%d of %d)" % [inside, PLAYS * 2], inside >= PLAYS)
	kit.ok("few are caught (%d)" % lost, lost <= PLAYS / 2 + 1)
	kit.ok("nobody stays in the dead end (%d)" % left, left == 0)
	kit.done(self)
