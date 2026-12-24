extends RefCounted
class_name Vfx
## Short visual effects (blood, impacts, sparks, dust, smoke) and the torch
## flames. Each effect is a quad facing the camera whose shader picks the frame
## of a sheet in assets/vfx (cut from the Brackeys VFX Bundle, CC0, by
## arte/fontes/vfx/preparar_vfx.py). Sheets are small and read without
## smoothing, so they match the PSX filter; data/efeitos.json sets size, speed,
## colour and blending. One-shot effects free themselves when the sheet ends.

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, BLEND, fog_disabled;
uniform sampler2D sheet : source_color, filter_nearest;
uniform vec2 grid = vec2(1.0);
uniform float frames = 1.0;
uniform float frame = 0.0;
uniform float fps = 0.0;
uniform bool vertical = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float fade = 1.0;
void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	if (vertical) {
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
		vec3 back = normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0)));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * s.x, 0.0), vec4(0.0, s.y, 0.0, 0.0), vec4(back * s.z, 0.0), MODEL_MATRIX[3]);
	} else {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s.x, INV_VIEW_MATRIX[1] * s.y, INV_VIEW_MATRIX[2] * s.z, MODEL_MATRIX[3]);
	}
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	float f;
	if (fps > 0.0) {
		// Looping (torches): each one starts at its own frame, from its position.
		float phase = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453) * frames;
		f = mod(floor(TIME * fps + phase), frames);
	} else {
		f = clamp(floor(frame), 0.0, frames - 1.0);
	}
	UV = (UV + vec2(mod(f, grid.x), floor(f / grid.x))) / grid;
}
void fragment() {
	vec4 c = texture(sheet, UV) * tint;
	ALPHA = c.a * fade;
	ALBEDO = c.rgb;
	LIGHT_ADDED
}
"""
## Light added over the scene. Not "blend_add": the Compatibility renderer
## sometimes draws the first additive object of a frame opaque (white boxes),
## because the light passes leave its blend state behind. Premultiplied colour
## with hardly any alpha gives the same picture and never fails.
const ADDED := "ALBEDO = c.rgb * ALPHA; ALPHA *= 0.12;"
const TRAIL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha, fog_disabled;
void fragment() {
	ALBEDO = COLOR.rgb * COLOR.a;
	ALPHA = COLOR.a * 0.35;
}
"""

static var SHEETS: Dictionary = _read("res://assets/vfx/folhas.json").get("folhas", {})
static var EFFECTS: Dictionary = _read("res://data/efeitos.json").get("efeitos", {})
static var _shaders: Dictionary = {}
static var _materials: Dictionary = {}
static var _quads: Dictionary = {}
static var _rng := RandomNumberGenerator.new()

static func _read(path: String) -> Dictionary:
	return DataFile.read(path, "", true)

static func info(id: String) -> Dictionary:
	return EFFECTS.get(id, {})

static func sheet_of(id: String) -> Dictionary:
	return SHEETS.get(str(info(id).get("folha", "")), {})

## Seconds a one-shot effect lasts (its frames at its speed).
static func duration(id: String) -> float:
	return float(sheet_of(id).get("quadros", 1)) / maxf(1.0, float(info(id).get("fps", 24)))

static func _shader(additive: bool) -> Shader:
	if not _shaders.has(additive):
		var shader := Shader.new()
		shader.code = SHADER.replace("BLEND", "blend_premul_alpha" if additive else "blend_mix").replace("LIGHT_ADDED", ADDED if additive else "")
		_shaders[additive] = shader
	return _shaders[additive]

## The effect's material (shared by looping effects; one-shot ones copy it).
static func material(id: String) -> ShaderMaterial:
	if _materials.has(id):
		return _materials[id]
	var e: Dictionary = info(id)
	var sheet: Dictionary = sheet_of(id)
	var mat := ShaderMaterial.new()
	mat.shader = _shader(bool(e.get("aditivo", false)))
	mat.set_shader_parameter("sheet", load("res://assets/vfx/%s.png" % str(e.get("folha", ""))))
	mat.set_shader_parameter("grid", Vector2(float(sheet.get("colunas", 1)), float(sheet.get("linhas", 1))))
	mat.set_shader_parameter("frames", float(sheet.get("quadros", 1)))
	mat.set_shader_parameter("fps", float(e.get("fps", 24)) if bool(e.get("repete", false)) else 0.0)
	mat.set_shader_parameter("vertical", bool(e.get("vertical", false)))
	var tint := Color(str(e.get("cor", "ffffff")))
	var light: float = float(e.get("brilho", 1.0))
	tint = Color(tint.r * light, tint.g * light, tint.b * light, float(e.get("alfa", 1.0)))
	mat.set_shader_parameter("tint", tint)
	_materials[id] = mat
	return mat

## Quad with the frame's proportions, `tamanho` metres wide.
static func quad(id: String) -> QuadMesh:
	if not _quads.has(id):
		var sheet: Dictionary = sheet_of(id)
		var width: float = float(info(id).get("tamanho", 1.0))
		var mesh := QuadMesh.new()
		mesh.size = Vector2(width, width * float(sheet.get("altura", 1)) / maxf(1.0, float(sheet.get("largura", 1))))
		_quads[id] = mesh
	return _quads[id]

static func _node(id: String, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Efeito_" + id
	node.mesh = quad(id)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("efeito", id)
	return node

## Plays effect `id` once at `pos` (world) under `parent` (the game).
## `size` scales it; `tint` multiplies its colour.
static func burst(parent: Node, id: String, pos: Vector3, size: float = 1.0, tint: Color = Color.WHITE) -> MeshInstance3D:
	if parent == null or not parent.is_inside_tree() or not EFFECTS.has(id) or sheet_of(id).is_empty():
		return null
	var e: Dictionary = info(id)
	var mat: ShaderMaterial = material(id).duplicate()
	mat.set_shader_parameter("tint", mat.get_shader_parameter("tint") * tint)
	var node := _node(id, mat)
	node.add_to_group("efeitos")
	node.scale = Vector3.ONE * size
	parent.add_child(node)
	# Toward the camera, so the effect is not swallowed by the body it hits.
	var camera: Camera3D = parent.get_viewport().get_camera_3d()
	var toward: Vector3 = camera.global_transform.basis.z if camera else Vector3.UP
	node.global_position = pos + toward * float(e.get("frente", 0.3))
	var frames: float = float(sheet_of(id).get("quadros", 1))
	var life: float = duration(id)
	var tween := node.create_tween()
	tween.tween_method(func(f: float): mat.set_shader_parameter("frame", f), 0.0, frames, life)
	if float(e.get("sobe", 0.0)) != 0.0:
		tween.parallel().tween_property(node, "position:y", node.position.y + float(e["sobe"]) * size, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	if bool(e.get("desvanece", false)):
		tween.parallel().tween_method(func(a: float): mat.set_shader_parameter("fade", a), 1.0, 0.0, life).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(node.queue_free)
	return node

## A looping effect that stays (torch and campfire flames); its base sits at `pos`.
static func flame(parent: Node, pos: Vector3, size: float = 1.0, id: String = "chama") -> MeshInstance3D:
	if not EFFECTS.has(id) or sheet_of(id).is_empty():
		return null
	var node := _node(id, material(id))
	node.add_to_group("chamas")
	node.scale = Vector3.ONE * size
	parent.add_child(node)
	# The flame in the sheet starts a little above the bottom of the frame.
	node.position = pos + Vector3(0, quad(id).size.y * size * 0.38, 0)
	return node

static func jitter(amount: float) -> Vector3:
	return Vector3(_rng.randf_range(-amount, amount), _rng.randf_range(-amount, amount) * 0.6, _rng.randf_range(-amount, amount))

## Chest height of a monster or the adventurer.
static func body_point(body: Node3D, height: float = 1.15) -> Vector3:
	var factor: float = 1.0
	if body is DungeonEnemy:
		factor = float(body.stats.get("scale", 1.0))
		if body.stats.has("altura"):
			return body.global_position + Vector3(0, float(body.stats["altura"]) * 0.9, 0)
	return body.global_position + Vector3(0, height * factor, 0)

## A blow landing on a monster: blood (sparks off armour the weapon does not
## crush), the flash of the hit and, for strong blows, a bigger burst.
## `point`: where the weapon touched the body (null = the chest).
static func enemy_hit(game: Node, enemy, strong: bool, through_armor: bool, point: Variant = null) -> void:
	var at: Vector3 = (body_point(enemy) if point == null else point) + jitter(0.12 if point == null else 0.04)
	var fluid: String = str(enemy.stats.get("sangue", "x"))
	if fluid != "x":
		# Bones chip, embers spark.
		shards(game, at, Color(fluid), 9 if strong else 5)
		if fluid == "ff8a2e":
			burst(game, "faisca", at)
	elif enemy.armored and not through_armor:
		burst(game, "faisca", at)
		burst(game, "gota", at)
	else:
		burst(game, "sangue", at)
	burst(game, "impacto", at, 0.8)
	if strong:
		burst(game, "golpe_forte", at)

## Little solid pieces that jump and fall (wood, clay, bone).
static func shards(game: Node, pos: Vector3, color: Color, count: int) -> void:
	if game == null or not game.is_inside_tree():
		return
	var node := CPUParticles3D.new()
	var bit := BoxMesh.new()
	bit.size = Vector3(0.07, 0.05, 0.12)
	node.mesh = bit
	node.material_override = _shard_material(color)
	node.one_shot = true
	node.explosiveness = 1.0
	node.amount = count
	node.lifetime = 0.6
	node.direction = Vector3.UP
	node.spread = 70.0
	node.initial_velocity_min = 1.8
	node.initial_velocity_max = 4.0
	node.gravity = Vector3(0, -12, 0)
	node.angular_velocity_min = -500
	node.angular_velocity_max = 500
	node.add_to_group("efeitos")
	game.add_child(node)
	node.global_position = pos
	node.emitting = true
	node.create_tween().tween_callback(node.queue_free).set_delay(0.8)

static var _shard_materials: Dictionary = {}
static func _shard_material(color: Color) -> StandardMaterial3D:
	if not _shard_materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		if color.r > 0.95:
			mat.emission_enabled = true
			mat.emission = color
		_shard_materials[color] = mat
	return _shard_materials[color]

## A short light (explosions).
static func flash_light(game: Node, pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	game.add_child(light)
	light.global_position = pos
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.3)
	fade.tween_callback(light.queue_free)

## The spark of the lightning nail, from one monster to the next.
static func bolt(game: Node, from: Vector3, to: Vector3) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 9:
		var p: Vector3 = from.lerp(to, i / 8.0)
		if i > 0 and i < 8:
			p += jitter(0.22)
		mesh.surface_add_vertex(p + Vector3(0, 0.05, 0))
		mesh.surface_add_vertex(p - Vector3(0, 0.05, 0))
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Visuals.material(Color(0.75, 0.95, 1.0, 0.95), true)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(node)
	flash_light(game, to, Color("bfeaff"), 2.0, 5.0)
	node.create_tween().tween_callback(node.queue_free).set_delay(0.12)

## The damage of a blow, rising from the monster.
static func number(game, enemy, amount: float, strong: bool) -> void:
	if game.test_mode or not game.show_numbers or amount < 0.5 or not enemy.visible:
		return
	var label := Label3D.new()
	label.text = str(roundi(amount))
	label.font = UiStyle.font("bold")
	label.font_size = 44 if strong else 32
	label.pixel_size = 0.0085
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.outline_size = 10
	label.modulate = Color("ffd27a") if strong else Color("f2ead8")
	label.outline_modulate = Color(0, 0, 0, 0.9)
	game.add_child(label)
	label.global_position = body_point(enemy, 1.75) + Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-0.3, 0.3))
	var rise := label.create_tween()
	rise.tween_property(label, "position:y", label.position.y + 0.8, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	rise.tween_callback(label.queue_free)

## Dust kicked up at the feet (dodge, dash, a blow on the ground).
static func dust(game: Node, pos: Vector3, count: int = 1, spread: float = 0.25, size: float = 1.0) -> void:
	for i in count:
		var offset := jitter(spread)
		offset.y = 0.0
		burst(game, "poeira", pos + offset + Vector3(0, 0.25, 0), size * _rng.randf_range(0.8, 1.15))

## Dust all around a circle (Pancada, Golpe esmagador).
static func dust_ring(game: Node, center: Vector3, radius: float) -> void:
	for i in 7:
		var a: float = TAU * i / 7.0 + _rng.randf_range(-0.2, 0.2)
		burst(game, "poeira", center + Vector3(sin(a), 0, cos(a)) * radius * 0.75 + Vector3(0, 0.25, 0), _rng.randf_range(0.8, 1.2))


## Seconds the blade trail takes to fade (captures hold it longer).
static var trail_time: float = 0.22

## The trail still growing (one blow at a time) and the colour of the next one.
static var _trail: Trail
static var _trail_material: ShaderMaterial
static var _trail_tint := Color(0.95, 0.93, 0.86)

## The next capsules begin another trail, in this colour (a new blow).
static func cut_trail(tint: Color = Color(0.95, 0.93, 0.86)) -> void:
	_trail = null
	_trail_tint = tint

## Trail of the blade: each call brings the capsules swept in one tick (the same
## the hitbox used) and they join one ribbon that is born at the edge, narrows
## toward the tip and fades from its oldest end.
static func swing_trail(game: Node, samples: Array) -> void:
	if samples.is_empty() or game == null or not game.is_inside_tree():
		return
	if not is_instance_valid(_trail) or _trail.is_queued_for_deletion() or not _trail.goes_on(samples[0]):
		_trail = Trail.new()
		_trail.tint = _trail_tint
		game.add_child(_trail)
	_trail.feed(samples)

class Trail extends MeshInstance3D:
	## Along the blade: where the ribbon begins, and the longest gap it joins (m).
	const ROOT := 0.42
	const GAP := 1.3
	var tint := Color.WHITE
	## [inner point, tip, seconds when the blade passed].
	var points: Array = []
	var clock: float = 0.0
	var _ribbon := ImmediateMesh.new()

	func _init() -> void:
		mesh = _ribbon
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if Vfx._trail_material == null:
			var shader := Shader.new()
			shader.code = Vfx.TRAIL_SHADER
			Vfx._trail_material = ShaderMaterial.new()
			Vfx._trail_material.shader = shader
		material_override = Vfx._trail_material

	func goes_on(cap: Array) -> bool:
		return points.is_empty() or clock - float(points[-1][2]) < 0.12 and (points[-1][1] as Vector3).distance_to(cap[1]) < GAP

	func feed(samples: Array) -> void:
		var before: float = float(points[-1][2]) if not points.is_empty() else clock
		for i in samples.size():
			var cap: Array = samples[i]
			var tip: Vector3 = cap[1]
			if not points.is_empty() and (points[-1][1] as Vector3).distance_to(tip) < 0.015:
				continue
			points.append([(cap[0] as Vector3).lerp(tip, ROOT), tip, lerpf(before, clock, float(i + 1) / samples.size())])
		_draw()

	func _process(delta: float) -> void:
		clock += delta
		while not points.is_empty() and clock - float(points[0][2]) > Vfx.trail_time:
			points.pop_front()
		if points.is_empty():
			if clock > Vfx.trail_time:
				queue_free()
			return
		_draw()

	func _draw() -> void:
		_ribbon.clear_surfaces()
		if points.size() < 2:
			return
		_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in points.size() - 1:
			var a: Array = _edge(points[i])
			var b: Array = _edge(points[i + 1])
			# Three strips: nothing at the root, the glow, the bright line of the edge.
			for k in 2:
				for v in [a[k], a[k + 1], b[k + 1], a[k], b[k + 1], b[k]]:
					_ribbon.surface_set_color(v[1])
					_ribbon.surface_add_vertex(v[0])
		_ribbon.surface_end()

	## The ribbon at one instant of the blade: [root, near the edge, edge], each
	## [point, colour], fainter and narrower the older it is.
	func _edge(p: Array) -> Array:
		var life: float = clampf(1.0 - (clock - float(p[2])) / Vfx.trail_time, 0.0, 1.0)
		var tip: Vector3 = p[1]
		var root: Vector3 = (p[0] as Vector3).lerp(tip, (1.0 - life) * 0.75)
		var glow: float = pow(life, 1.5)
		return [[root, Color(tint, 0.0)], [root.lerp(tip, 0.72), Color(tint, 0.34 * glow)], [tip, Color(tint, 0.95 * glow)]]

## Makes the torch and campfire lights tremble. One per floor; only lights
## near the camera are updated, a few times per second.
class Flicker extends Node:
	const RATE := 1.0 / 15.0
	const NEAR := 26.0
	var lights: Array = []
	var time: float = 0.0
	var wait: float = 0.0

	func add(light: OmniLight3D) -> void:
		light.set_meta("energia", light.light_energy)
		lights.append(light)

	func _process(delta: float) -> void:
		time += delta
		wait -= delta
		if wait > 0.0:
			return
		wait = RATE
		# The camera rig (the camera's parent) sits on the point being looked at.
		var camera: Camera3D = get_viewport().get_camera_3d()
		var rig: Node = camera.get_parent() if camera else null
		var focus: Vector3 = rig.global_position if rig is Node3D else Vector3.ZERO
		for i in lights.size():
			var light: OmniLight3D = lights[i]
			if not is_instance_valid(light):
				continue
			var d: Vector3 = light.global_position - focus
			d.y = 0.0
			if rig is Node3D and d.length() > NEAR:
				continue
			var k: float = 0.86 + 0.09 * sin(time * 7.3 + i * 1.7) + 0.05 * sin(time * 17.9 + i * 3.1)
			light.light_energy = float(light.get_meta("energia")) * k
