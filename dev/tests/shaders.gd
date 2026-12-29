extends SceneTree
## Every shader of the Yard as it is put together inside of Defilade: does it compile there?


func _init() -> void:
	var kit = load("res://dev/tests/kit.gd").new()
	var all = kit.lib.of("body_yard/shaders")
	all.in_game = true
	for name in all.FILES:
		kit.ok("%s compiles" % name, not all.of(name).get_shader_uniform_list().is_empty())
	for name in ["person", "glow", "glow_keep", "spot"]:
		kit.ok("%s for light bodies compiles" % name, not all.many(name).get_shader_uniform_list().is_empty())
	all.in_game = false
	all._all = {}
	kit.done(self)
