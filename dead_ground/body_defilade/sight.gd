extends RefCounted
## The dark over everything the person doesn't see now. Rays go out from the eyes all around, a part of them in each
## step of the game's clock, and a picture over the whole window shades what lies behind the first hit or outside of the
## cone. The rules decide by themselves who is seen. This only draws.

const ROUND := 480           # directions
const EACH := 120            # of them in one step
const MOST := 48.0           # metres
const HAZE := 0.0

var names
var body
var on := true               # false: everything is shown, for tries and for the closing screen

var _rays := PackedFloat32Array()
var _next := 0
var _image: Image
var _texture: ImageTexture
var _paint: ShaderMaterial
var _sheet: MeshInstance3D
var _wide := 1.75
var _far := 32.0
var _near := 3.0


func setup(host: Node, lib, names_, body_) -> void:
	names = names_
	body = body_
	_rays.resize(ROUND)
	_rays.fill(1.0 / MOST)
	_image = Image.create_from_data(ROUND, 1, false, Image.FORMAT_RF, _rays.to_byte_array())
	_texture = ImageTexture.create_from_image(_image)
	var shader := Shader.new()
	shader.code = FileAccess.get_file_as_string(lib.folder.path_join("body_defilade/shade.gdshader"))
	_paint = ShaderMaterial.new()
	_paint.shader = shader
	_paint.render_priority = Material.RENDER_PRIORITY_MIN      # smoke and marks come after it
	_paint.set_shader_parameter("rays", _texture)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = quad
	_sheet.material_override = _paint
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.extra_cull_margin = 16384.0
	_sheet.custom_aabb = AABB(Vector3.ONE * -8000.0, Vector3.ONE * 16000.0)
	host.add_child(_sheet)


## In a step of the game's clock.
func cast(from: Vector2) -> void:
	var space: PhysicsDirectSpaceState3D = body.game.get_world_3d().direct_space_state
	var eye: Vector3 = body.ground(from, body.EYES)
	var ask := PhysicsRayQueryParameters3D.create(eye, eye, body.WALLS)
	var shut := []
	for d in body.doors.values():
		if not d.open and Geometry2D.get_closest_point_to_segment(from, d.from, d.to).distance_to(from) < MOST:
			shut.append(d)
	for i in EACH:
		var k := (_next + i * 4) % ROUND         # every fourth, so that all sides are up to date alike
		var way := Vector2.from_angle((k + 0.5) * TAU / ROUND)
		ask.to = eye + Vector3(way.x, 0, way.y) * MOST
		var hit := space.intersect_ray(ask)
		var far: float = MOST if hit.is_empty() else eye.distance_to(hit.position)
		for d in shut:
			var at = Geometry2D.segment_intersects_segment(from, from + way * far, d.from, d.to)
			if at != null:
				far = from.distance_to(at)
		_rays[k] = 1.0 / maxf(far, 0.05)
	_next = (_next + 1) % 4
	_image.set_data(ROUND, 1, false, Image.FORMAT_RF, _rays.to_byte_array())
	_texture.update(_image)


## In every picture. `sight` as in a view.
func frame(dt: float, from: Vector2, facing: float, sight: Dictionary) -> void:
	_sheet.visible = on
	var soft := 1.0 - exp(-dt * 7.0)
	_wide = lerpf(_wide, sight.get("wide", _wide), soft)
	_far = lerpf(_far, sight.get("far", _far), soft)
	_near = lerpf(_near, sight.get("near", _near), soft)
	_paint.set_shader_parameter("me", Vector4(from.x + body.offset.x, from.y + body.offset.y, facing, _wide))
	_paint.set_shader_parameter("how", Vector4(_far, _near, body.ground(from).y, 1.0))


func let_go() -> void:
	if is_instance_valid(_sheet):
		_sheet.queue_free()
