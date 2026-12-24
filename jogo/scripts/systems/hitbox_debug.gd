extends MeshInstance3D
class_name HitboxDebug
## The capsules that decide the hits, drawn over the game (F3): the bodies in
## blue, the weapon or claw in grey while it does not cut, red while it cuts
## and dull yellow for the shaft, projectiles in green.

const KEY := KEY_F3
const NEAR := 14.0
const BODY := Color(0.35, 0.65, 1.0)
const RESTING := Color(0.65, 0.65, 0.65)
const CUTTING := Color(1.0, 0.25, 0.15)
const SHAFT := Color(0.75, 0.65, 0.25)
const SHOT := Color(0.35, 1.0, 0.45)

var game: DungeonGame
var _lines := ImmediateMesh.new()

func _init(owner_game: DungeonGame = null) -> void:
	game = owner_game
	name = "VisaoHitbox"

func _ready() -> void:
	mesh = _lines
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	material_override = mat
	# The lines move every frame: never culled by the bounds of the last one.
	custom_aabb = AABB(Vector3(-5000, -50, -5000), Vector3(10000, 100, 10000))

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY:
		visible = not visible

func _process(_delta: float) -> void:
	if not visible or game == null or game.player == null:
		return
	var list: Array = gather()
	_lines.clear_surfaces()
	if list.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for entry in list:
		_lines.surface_set_color(entry[1])
		_capsule(entry[0])
	_lines.surface_end()

## Every capsule near the adventurer now: [[capsule, colour], ...].
func gather() -> Array:
	var out: Array = []
	var player = game.player
	out.append([Hitbox.player_body(player), BODY])
	_weapon(out, player.swing, player)
	for enemy in game.enemies:
		if not enemy.alive or enemy.global_position.distance_to(player.global_position) > NEAR:
			continue
		for c in Hitbox.enemy_body(enemy):
			out.append([c, BODY])
		_weapon(out, enemy.get("swing"), enemy)
	for shot in get_tree().get_nodes_in_group("projeteis"):
		if shot.has_method("capsule"):
			out.append([shot.capsule(), SHOT])
		elif shot is EnemyShot:
			var p: Vector3 = shot.global_position
			out.append([[p - shot.direction * 0.1, p, 0.15], SHOT])
	return out

func _weapon(out: Array, swing, attacker) -> void:
	if swing == null or swing.over():
		return
	if not swing is Swing:
		# Blows made with the body itself keep their last capsules.
		for c in (swing.get("_last") if swing.get("_last") is Array else []):
			out.append([c, CUTTING if swing.active() else RESTING])
		return
	for c in swing.capsules_at(clampf(swing.elapsed, 0.0, swing.duration), attacker.global_position):
		out.append([c, SHAFT if c[3] else (CUTTING if swing.active() else RESTING)])

## Rings at both ends, lines along the side and half circles over the caps.
func _capsule(c: Array) -> void:
	const N := 10
	var a: Vector3 = c[0]
	var b: Vector3 = c[1]
	var r: float = c[2]
	var up: Vector3 = (b - a).normalized() if a.distance_to(b) > 0.001 else Vector3.UP
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var other: Vector3 = up.cross(side)
	for i in N:
		var p: Vector3 = (side * cos(TAU * i / N) + other * sin(TAU * i / N)) * r
		var q: Vector3 = (side * cos(TAU * (i + 1) / N) + other * sin(TAU * (i + 1) / N)) * r
		for end in [a, b]:
			_line(end + p, end + q)
		if i % 2 == 0:
			_line(a + p, b + p)
	for i in N / 2:
		var k: float = PI * i / (N / 2.0)
		var n: float = PI * (i + 1) / (N / 2.0)
		for across in [side, other]:
			_line(b + (across * cos(k) + up * sin(k)) * r, b + (across * cos(n) + up * sin(n)) * r)
			_line(a + (across * cos(k) - up * sin(k)) * r, a + (across * cos(n) - up * sin(n)) * r)

func _line(p: Vector3, q: Vector3) -> void:
	_lines.surface_add_vertex(p)
	_lines.surface_add_vertex(q)
