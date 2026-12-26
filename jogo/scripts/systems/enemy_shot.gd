extends Node3D
class_name EnemyShot
## What monsters throw: arrows, bones, webs, fire and the Carpideira's lament, which
## turns after the adventurer. It hurts when its body ("raio" thick) touches the
## adventurer's on the way. The guard holds it; it flies past a roll.

const LOOK := {
	"flecha": {"giro": 0.0, "luz": "", "raio": 0.07},
	"osso": {"giro": 16.0, "luz": "", "raio": 0.16},
	"teia": {"giro": 9.0, "luz": "", "raio": 0.24},
	"fogo": {"giro": 5.0, "luz": "ff7a2e", "raio": 0.22},
	"lamento": {"giro": 0.0, "luz": "7fe8d6", "raio": 0.24, "persegue": 1.5},
}

var game: DungeonGame
var kind: String = "flecha"
var direction: Vector3 = Vector3.FORWARD
var speed: float = 10.0
var damage: float = 12.0
var life: float = 5.0
var _model: Node3D
## It already went past a roll: the same shot does not turn back.
var _spent: bool = false

static func fire(owner_game: DungeonGame, from: Vector3, toward: Vector3, what: String, pace: float, amount: float) -> EnemyShot:
	var shot := EnemyShot.new()
	shot.game = owner_game
	shot.kind = what
	shot.direction = Vector3(toward.x, 0, toward.z).normalized()
	shot.speed = pace
	shot.damage = amount
	owner_game.add_child(shot)
	shot.global_position = from
	shot._turn()
	return shot

func _ready() -> void:
	add_to_group("projeteis")
	var look: Dictionary = LOOK.get(kind, LOOK["flecha"])
	match kind:
		"flecha":
			_model = Visuals.item_model("flecha")
			_model.rotation_degrees.x = 90
			_model.position.z = -0.4
		"osso":
			_model = Visuals.scene("res://assets/regioes/bichos/osso_voador.glb", 1.5)
		"teia":
			_model = Visuals.scene("res://assets/regioes/bichos/teia_bola.glb", 1.5)
		"fogo":
			_model = Visuals.scene("res://assets/regioes/bichos/brasa_caco.glb", 2.0)
			Vfx.flame(self, Vector3(0, -0.2, 0), 1.6)
		_:
			_model = Visuals.scene("res://assets/regioes/bichos/brasa_nucleo.glb", 0.85)
			Visuals.tint(_model, Color(0.4, 1.0, 0.95))
	add_child(_model)
	if look["luz"] != "":
		var light := OmniLight3D.new()
		light.light_color = Color(look["luz"])
		light.light_energy = 1.4
		light.omni_range = 4.0
		add_child(light)

func _turn() -> void:
	rotation.y = atan2(direction.x, direction.z)

func _physics_process(delta: float) -> void:
	life -= delta
	if game == null or game.ended or life <= 0.0:
		queue_free()
		return
	var look: Dictionary = LOOK.get(kind, LOOK["flecha"])
	_model.rotate_y(float(look["giro"]) * delta)
	var player = game.player
	if look.has("persegue"):
		var want: Vector3 = player.global_position - global_position
		want.y = 0
		direction = direction.slerp(want.normalized(), minf(1.0, float(look["persegue"]) * delta)).normalized()
		_turn()
	var from: Vector3 = global_position
	var to: Vector3 = from + direction * speed * delta
	var query := PhysicsRayQueryParameters3D.create(from, to + direction * 0.15, 1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		_end()
		return
	global_position = to
	if not _spent and player.health > 0 and not game.is_safe() and BodySweep.reaches([from, to, float(look["raio"])], player):
		var rolling: bool = player.dodge_timer > 0
		if not rolling or player.invulnerable > 0:
			player.receive_damage(damage, direction)
		if rolling:
			_spent = true
			return
		if kind == "fogo":
			player.catch_fire(1.5)
		elif kind == "teia":
			player.hold(2.6, 0.6, "A teia gruda nas pernas.")
		_end()

func _end() -> void:
	Vfx.burst(game, "faisca" if kind in ["fogo", "flecha"] else "poeira", global_position, 0.9)
	game.sound.play_at("hit", global_position, 0.25)
	queue_free()


## A ring that runs along the ground from a guard's blow. Only its front hurts,
## when it reaches the feet: roll through it, or be where it already passed. It
## dies where it meets a wall.
class Wave extends Node3D:
	const SEGMENTS := 48
	## Height of the crest and how far it trails behind the front.
	const CREST := 0.34
	const TAIL := 0.42
	var game: DungeonGame
	var damage: float = 24.0
	var reach: float = 11.0
	var speed: float = 7.5
	var radius: float = 0.35
	var tint: Color = Color.WHITE
	var _hit: bool = false
	var _mesh := ImmediateMesh.new()
	## Stretches of the ring that still run (the others met a wall).
	var _alive: Array = []

	static func send(owner_game: DungeonGame, pos: Vector3, amount: float, color: Color, farthest: float = 11.0, pace: float = 7.5, spent: bool = false) -> Wave:
		var wave := Wave.new()
		wave.game = owner_game
		wave.damage = amount
		wave.tint = color
		wave.reach = farthest
		wave.speed = pace
		wave._hit = spent
		owner_game.add_child(wave)
		wave.global_position = Vector3(pos.x, 0.03, pos.z)
		return wave

	static func material() -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		return mat

	func _ready() -> void:
		add_to_group("perigos")
		_alive.resize(SEGMENTS)
		_alive.fill(true)
		var ring := MeshInstance3D.new()
		ring.mesh = _mesh
		ring.material_override = material()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)

	func _physics_process(delta: float) -> void:
		var before: float = radius
		radius += speed * delta
		if radius > reach or game.ended:
			queue_free()
			return
		for i in SEGMENTS:
			if _alive[i] and not game.layout.is_floor(game.layout.to_cell(global_position + _way(i + 0.5) * radius)):
				_alive[i] = false
		_draw()
		if _hit:
			return
		var gap: Vector3 = game.player.global_position - global_position
		gap.y = 0
		var d: float = gap.length()
		if radius < d - Hitbox.PLAYER_RADIUS or before > d + Hitbox.PLAYER_RADIUS:
			return
		var way: int = int(fposmod(atan2(gap.x, gap.z), TAU) / TAU * SEGMENTS) % SEGMENTS
		if _alive[way] and not game.is_safe():
			# A roll at this moment spends it: the wave went under.
			_hit = true
			game.player.receive_damage(damage, gap.normalized() if d > 0.05 else Vector3.FORWARD, false)

	static func _way(i: float) -> Vector3:
		var a: float = TAU * i / SEGMENTS
		return Vector3(sin(a), 0, cos(a))

	func _draw() -> void:
		_mesh.clear_surfaces()
		if not _alive.has(true):
			queue_free()
			return
		var left: float = clampf((reach - radius) / (reach * 0.3), 0.0, 1.0)
		var top := Color(tint.r, tint.g, tint.b, tint.a * left)
		var back := Color(tint.r, tint.g, tint.b, 0.0)
		var up := Vector3(0, CREST * (0.4 + 0.6 * left), 0)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in SEGMENTS:
			if not _alive[i]:
				continue
			var a: Vector3 = _way(i)
			var b: Vector3 = _way(i + 1)
			var crest: float = maxf(0.0, radius - 0.08)
			var tail: float = maxf(0.0, radius - TAIL)
			for quad in [[a * tail, b * tail, a * crest + up, b * crest + up, back, top], [a * crest + up, b * crest + up, a * radius, b * radius, top, top]]:
				for v in [[0, 4], [1, 4], [2, 5], [1, 4], [3, 5], [2, 5]]:
					_mesh.surface_set_color(quad[v[1]])
					_mesh.surface_add_vertex(quad[v[0]])
		_mesh.surface_end()
