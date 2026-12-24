extends Node3D
class_name Tell
## The warning of a blow, on the monster itself: the claw or the weapon that
## will strike glows while it is raised and flashes just before it comes down.
## Pale for blows the guard holds, red for the ones it does not. Seen through
## the body, so it reads the same from above and from behind the adventurer.

const COMMON := Color("ffe2a0")
const STRONG := Color("ff4a24")
static var _spark: GradientTexture2D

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
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
		fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0)])
		_spark = GradientTexture2D.new()
		_spark.gradient = fade
		_spark.width = 64
		_spark.height = 64
		_spark.fill = GradientTexture2D.FILL_RADIAL
		_spark.fill_from = Vector2(0.5, 0.5)
		_spark.fill_to = Vector2(1.0, 0.5)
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
	_star.scale = Vector3.ONE * _size * (0.45 + 0.35 * raise + 1.1 * _flash)
	_light.light_color = tint
	_light.light_energy = 0.35 * raise + 2.0 * _flash

func off() -> void:
	visible = false
	_flash = 0.0
	_light.light_energy = 0.0
