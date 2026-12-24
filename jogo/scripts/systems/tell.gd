extends Node3D
class_name Tell
## The warning of a blow, on the monster itself: the claw or the weapon that
## will strike glows while it is raised and flashes just before it comes down.
## Pale for blows the guard holds, red for the ones it does not. Seen through
## the body, so it reads the same from above and from behind the adventurer.

const COMMON := Color("ffe2a0")
const STRONG := Color("ff4a24")
static var _spark: ImageTexture

var _star: MeshInstance3D
var _light: OmniLight3D
var _flash: float = 0.0
var _size: float = 1.0

static func make(size: float) -> Tell:
	var tell := Tell.new()
	tell._size = size
	tell._build()
	return tell

func _build() -> void:
	if _spark == null:
		# A soft disc with four thin rays, painted once.
		var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for y in 48:
			for x in 48:
				var at := (Vector2(x, y) + Vector2(0.5, 0.5)) / 24.0 - Vector2.ONE
				var fall: float = maxf(0.0, 1.0 - at.length())
				var ray: float = maxf(0.0, 1.0 - minf(absf(at.x), absf(at.y)) * 14.0) * fall
				image.set_pixel(x, y, Color(1, 1, 1, clampf(pow(fall, 3.0) * 1.3 + ray * 0.8, 0.0, 1.0)))
		_spark = ImageTexture.create_from_image(image)
	_star = MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.5
	_star.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.no_depth_test = true
	mat.albedo_texture = _spark
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_star.material_override = mat
	_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star.set_meta("efeito", true)
	add_child(_star)
	_light = OmniLight3D.new()
	_light.omni_range = 2.6 * _size
	_light.light_energy = 0.0
	add_child(_light)
	visible = false

## `raise` 0..1 while the blow is prepared; `now` the moment it comes down.
func show_blow(raise: float, now: bool, strong: bool, delta: float) -> void:
	visible = true
	_flash = 1.0 if now else maxf(0.0, _flash - delta * 5.0)
	var tint: Color = STRONG if strong else COMMON
	var glow: float = 0.18 + 0.30 * raise + 0.9 * _flash
	(_star.material_override as StandardMaterial3D).albedo_color = Color(tint.r, tint.g, tint.b, clampf(glow, 0.0, 1.0))
	_star.scale = Vector3.ONE * _size * _far() * (0.45 + 0.35 * raise + 1.1 * _flash)
	_light.light_color = tint
	_light.light_energy = 0.35 * raise + 2.0 * _flash

## Bigger the farther the camera is, to read as well from above as from behind.
func _far() -> float:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return 1.0
	var room: float = camera.size if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else camera.global_position.distance_to(global_position)
	return clampf(room / 6.0, 1.0, 2.2)

func off() -> void:
	visible = false
	_flash = 0.0
	_light.light_energy = 0.0
