extends MeshInstance3D
class_name BlobShadow
## The round shadow under a body, as the first PlayStation did it: always the
## same size, always under the feet.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = 0.66 * (1.0 - smoothstep(0.35, 1.0, d));
}
"""
static var _shared: ShaderMaterial

func _init(radius: float = 0.4) -> void:
	if _shared == null:
		_shared = ShaderMaterial.new()
		_shared.shader = Shader.new()
		_shared.shader.code = SHADER
		_shared.render_priority = -1
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * radius * 2.6
	mesh = quad
	material_override = _shared
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position.y = 0.03
	name = "Sombra"

## A body that falls loses it: lying down there is nothing under the feet.
## The creatures without a skeleton die where they stand, and keep it.
func _process(delta: float) -> void:
	var body: Node = get_parent()
	if body is DungeonEnemy:
		var size: float = move_toward(scale.x, 1.0 if (body.alive and not body.down) or body.creature else 0.01, delta * 3.0)
		if size != scale.x:
			scale = Vector3.ONE * size
