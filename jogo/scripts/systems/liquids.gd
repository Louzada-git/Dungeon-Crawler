extends RefCounted
class_name Liquids
## The pools of a floor: water and loose bones slow the step, lava burns.
## Water and lava are flat meshes with a scrolling texture that moves in steps,
## like the rest of the picture.

const SLOW := {"agua": 0.72, "ossos": 0.68}
const LAVA_PER_SECOND := 16.0

const SHADER := """
shader_type spatial;
render_mode BLENDING, cull_disabled, depth_draw_opaque, shadows_disabled;
uniform sampler2D sheet : source_color, filter_nearest, repeat_enable;
uniform float alpha = 0.7;
uniform float glow = 0.0;
uniform float speed = 0.03;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float t = floor(TIME * 8.0) / 8.0;
	vec2 at = world.xz * 0.25;
	vec2 bend = vec2(sin(at.y * 6.0 + t * 0.9), cos(at.x * 6.0 + t * 0.7)) * 0.03;
	vec3 a = texture(sheet, at + bend + vec2(t * speed, t * speed * 0.6)).rgb;
	vec3 b = texture(sheet, at * 0.7 - bend - vec2(t * speed * 0.7, 0.0)).rgb;
	vec3 c = mix(a, max(a, b), 0.6);
	ALBEDO = c;
	EMISSION = c * glow;
	ROUGHNESS = 0.25;
	ALPHA_LINE
}
"""

static var _materials: Dictionary = {}

static func material(kind: String) -> ShaderMaterial:
	if not _materials.has(kind):
		var lava: bool = kind == "lava"
		var shader := Shader.new()
		shader.code = SHADER.replace("BLENDING", "unshaded" if lava else "blend_mix").replace("ALPHA_LINE", "" if lava else "ALPHA = alpha;")
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("sheet", load("res://assets/regioes/texturas/%s.png" % ("for_lava" if lava else "cis_agua")))
		mat.set_shader_parameter("glow", 0.0)
		mat.set_shader_parameter("speed", 0.012 if lava else 0.03)
		_materials[kind] = mat
	return _materials[kind]

static func build(world: Node3D, layout: DungeonLayout) -> void:
	if layout.liquids.is_empty():
		return
	var kind: String = str(layout.world.get("liquid_kind", "agua"))
	if kind == "ossos":
		for cell in layout.liquids:
			WorldBuilder.prop(world, "ossos_soltos", layout.to_world(cell), PI * 0.5 * posmod(cell.x * 7 + cell.y * 3, 4))
		return
	# One mesh per area, like the tiles.
	var areas: Dictionary = {}
	for cell in layout.liquids:
		var key: Vector2i = WorldBuilder.chunk_of(cell)
		if not areas.has(key):
			areas[key] = []
		areas[key].append(cell)
	var height: float = 0.03 if kind == "lava" else 0.13
	for key in areas:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for cell in areas[key]:
			var c: Vector3 = layout.to_world(cell) + Vector3(0, height, 0)
			for v in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
				tool.add_vertex(c + v)
		var node := MeshInstance3D.new()
		node.name = "Liquido_%d_%d" % [key.x, key.y]
		node.mesh = tool.commit()
		node.material_override = material(kind)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(node)
		if kind == "lava":
			var middle := Vector3.ZERO
			for cell in areas[key]:
				middle += layout.to_world(cell)
			WorldBuilder.glow(world, middle / areas[key].size() + Vector3(0, 0.9, 0), Color("ff6a22"), 1.7, 6.0)

## Share of the normal speed on this ground.
static func slow(kind: String) -> float:
	return float(SLOW.get(kind, 1.0))
