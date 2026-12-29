extends RefCounted
## Hands out our shaders. In the Yard they are what lies in body_yard/shaders. Inside of Defilade nothing of ours is at
## res://, sight and night lie over the finished picture (body_defilade/shade.gdshader), and the game's own sun gives the
## light. So there the same files are read as text, and body_defilade/bare.gdshaderinc stands in for what they would ask
## about sight.

const FILES := {             # in full, so that dev/pack_mod.py finds what a battle needs
	"person": "body_yard/shaders/person.gdshader", "vehicle": "body_yard/shaders/vehicle.gdshader", "solid": "body_yard/shaders/solid.gdshader",
	"spot": "body_yard/shaders/spot.gdshader", "glow": "body_yard/shaders/glow.gdshader", "glow_keep": "body_yard/shaders/glow_keep.gdshader", "halo": "body_yard/shaders/halo.gdshader", "lit": "body_yard/shaders/lit.gdshader", "behind": "body_yard/shaders/behind.gdshader",
	"ground": "body_yard/shaders/ground.gdshader", "smoke": "body_yard/shaders/smoke.gdshader", "light": "body_yard/shaders/light.gdshader"}

const MANY := "body_yard/shaders/many.gdshaderinc"		# how light bodies stand and walk, for `many` below

static var library				# lib.gd, which puts itself here
## The game's own ground lies at the same height as ours, and the two took turns while the camera moved. So ours counts as a
## little nearer to the camera, by the same share at every distance: 3 cm from 40 m away. Nothing is drawn anywhere else for it.
const LIFT := "POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));\n	POSITION.z += PROJECTION_MATRIX[3][2] * 0.0008;\n"

## Where our land ends the game's goes on. No straight line there: patches that get smaller.
const RAGGED := "if ((kind == 2 || frays) && edge < (kind == 2 ? 7.0 : kind == 0 ? 1.4 : 4.2) * smoothstep(0.25, 0.75, a.r * 0.65 + b.g * 0.35)) discard;\n"

static var in_game := false		# body_defilade/crowd.gd says so, before anything of ours is drawn
static var _all := {}
static var _rubble: ImageTexture


static func of(name: String) -> Shader:
	if _all.has(name):
		return _all[name]
	var file: String = library.folder.path_join(FILES[name])
	var s: Shader
	if in_game:
		s = Shader.new()
		s.code = FileAccess.get_file_as_string(file).replace("#include \"sight.gdshaderinc\"",
			FileAccess.get_file_as_string(library.folder.path_join("body_defilade/bare.gdshaderinc"))).replace("global uniform", "uniform")
		if name == "ground":
			s.code = s.code.replace("// lift\n", LIFT).replace("// ragged\n", RAGGED)
	else:
		s = load(file)
	_all[name] = s
	return s


## One of these for light bodies (many.gd): the same text, so that near and far never look different, but hundreds in one order.
static func many(name: String) -> Shader:
	var key := "many_" + name
	if _all.has(key):
		return _all[key]
	var code := of(name).code.replace("#include \"sight.gdshaderinc\"", "#include \"res://dead_ground/body_yard/shaders/sight.gdshaderinc\"")
	var lines := []
	for l in code.split("\n"):
		if not l.begins_with("instance uniform"):
			lines.append(l)
	code = "\n".join(lines)
	var from := code.find("void vertex()")
	if from >= 0:				# up to the brace that closes it, at the beginning of a line
		code = code.left(from) + code.substr(code.find("\n}", from) + 2)
	var bumps := code.find("\tif (has_bumps) {")
	if bumps >= 0:
		code = code.left(bumps) + code.substr(code.find("\n\t}", bumps) + 3)
	# A dyed coat goes by how yellow the cloth is, and from afar the card mixes that with what lies beside it. Here each body has
	# a smaller part of the sheet than its own picture has room, so it has to mix as much as there, or the coat would be brighter.
	code = code.replace("texture(colour, UV)", "texture(colour, UV, coat.a > 0.5 ? 0.74 : 0.0)")
	var kinds := {
		"person": ["const float found = 0.0;", "vec3 n = NORMAL;\n	own = VERTEX;\n	at = stands(MODEL_MATRIX, COLOR, INSTANCE_CUSTOM, CUSTOM0, true, VERTEX, n, size, looks, wears);\n	up = n.y;\n	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;\n	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;"],
		"glow_keep": ["", "vec3 n = NORMAL;\n	vec3 p = stands(MODEL_MATRIX, COLOR, INSTANCE_CUSTOM, CUSTOM0, true, VERTEX, n, size, looks, wears);\n	vec4 seen = VIEW_MATRIX * vec4(p, 1.0);\n	seen.z += room;\n	VERTEX = seen.xyz;\n	POSITION = much > 0.0 ? PROJECTION_MATRIX * seen : vec4(0.0, 0.0, -1.0, 0.0);"],
		"glow": ["", "vec3 n = NORMAL;\n	vec3 p = stands(MODEL_MATRIX, COLOR, INSTANCE_CUSTOM, CUSTOM0, true, VERTEX, n, size, looks, wears);\n	float far = PROJECTION_MATRIX[3][3] > 0.5 ? 1.0 : -(VIEW_MATRIX * vec4(p, 1.0)).z;\n	p += n * min(wide * 2.0 * far / abs(PROJECTION_MATRIX[1][1]), 0.3);\n	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;\n	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;\n	POSITION = much > 0.0 ? PROJECTION_MATRIX * vec4(VERTEX, 1.0) : vec4(0.0, 0.0, -1.0, 0.0);"],
		"spot": ["const float torn = 0.0;\nconst float seed = 0.0;", "vec3 n = NORMAL;\n	vec3 p = stands(MODEL_MATRIX, COLOR, INSTANCE_CUSTOM, vec4(0.0), false, VERTEX, n, size, looks, wears);\n	p.y += 0.035;\n	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;\n	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;"]}
	if name == "spot":
		code = code.replace("tint", "vec4(0.03, 0.036, 0.045, 0.62 * ghost)")
	if name == "glow":			# `share` is how far the step is here
		code = code.replace("uniform float share = 1.0;", "uniform float share_of = 1.0;").replace("ALPHA = share * strength", "ALPHA = share_of * much").replace("uniform float strength = 0.0;", "")
	var mode := code.find("render_mode ")
	code = code.insert(mode + 12, "skip_vertex_transform, ")
	var own: String = FileAccess.get_file_as_string(library.folder.path_join(MANY))
	var after := code.find("void fragment()")
	code = code.left(after) + own + kinds[name][0] + "\n\nvoid vertex() {\n	float size;\n	vec4 looks;\n	vec4 wears;\n	" + kinds[name][1].replace("looks, wears);", "looks, wears);\n	ghost = looks.x;\n	shade = looks.y;\n	snow = looks.z;\n	much = looks.w;\n	coat = wears;") + "\n}\n\n" + code.substr(after)
	var s := Shader.new()
	s.code = code
	_all[key] = s
	return s


## A paint with this shader. In the game nobody hands the noise round, so each paint gets it.
static func paint(name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = of(name)
	if in_game:
		m.set_shader_parameter("rubble", rubble())
	return m


## A soft light to lay over a shape: a mark for the shape itself, then `steps` skins that fade outward. `wide` is a share of
## the window's height. `light` sets its colour and strength, `glows` says whether a paint is one of these.
static func glow(steps := 5, wide := 0.0085) -> ShaderMaterial:
	var first := ShaderMaterial.new()
	first.shader = of("glow_keep")
	first.render_priority = 2
	var last := first
	for i in steps:
		var m := ShaderMaterial.new()
		m.shader = of("glow")
		m.render_priority = 3 + i
		m.set_shader_parameter("wide", wide * (i + 1) / steps)
		m.set_shader_parameter("share", 0.6 * pow(1.0 - (i + 0.35) / steps, 1.5))
		last.next_pass = m
		last = m
	return first


static func light(glowing: ShaderMaterial, c: Color, strength: float) -> void:
	var m: ShaderMaterial = glowing.next_pass
	while m != null:
		m.set_shader_parameter("tint", c)
		m.set_shader_parameter("strength", strength)
		m = m.next_pass


## What shines through walls where the shape it lies on is covered (behind.gdshader): the shape, then two wider and fainter ones.
static func behind() -> ShaderMaterial:
	var first: ShaderMaterial
	var last: ShaderMaterial
	for i in 3:
		var m := ShaderMaterial.new()
		m.shader = of("behind")
		m.render_priority = 124 + i			# after the shade over what isn't seen, or a wall in the dark would swallow it
		m.set_shader_parameter("wide", i * 0.045)
		if first == null:
			first = m
		else:
			last.next_pass = m
		last = m
	return first


## Its colour, how strong it is, and where they stand or lie.
static func shine(m: ShaderMaterial, c: Color, much: float, foot: Vector3, lies: bool) -> void:
	var share := 1.0
	while m != null:
		m.set_shader_parameter("colour", c)
		m.set_shader_parameter("much", much * share)
		m.set_shader_parameter("foot", foot)
		m.set_shader_parameter("tall", 0.2 if lies else 1.0)
		m = m.next_pass
		share *= 0.5


## Four soft noises of different size in one picture, used by all surfaces.
static func rubble() -> ImageTexture:
	if _rubble != null:
		return _rubble
	var all := []
	for i in 4:
		var n := FastNoiseLite.new()
		n.seed = 7 + i
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = [0.012, 0.02, 0.03, 0.05][i]
		n.fractal_octaves = 4
		all.append(n.get_seamless_image(256, 256))
	var im := Image.create_empty(256, 256, true, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			im.set_pixel(x, y, Color(all[0].get_pixel(x, y).r, all[1].get_pixel(x, y).r, all[2].get_pixel(x, y).r, all[3].get_pixel(x, y).r))
	im.generate_mipmaps()
	_rubble = ImageTexture.create_from_image(im)
	return _rubble
