extends Node3D
class_name EnemyShot
## What monsters throw: arrows, bones, webs, fire and the Carpideira's lament, which
## turns after the adventurer. The guard holds them, the dodge goes through.

const LOOK := {
	"flecha": {"giro": 0.0, "luz": "", "raio": 0.42},
	"osso": {"giro": 16.0, "luz": "", "raio": 0.45},
	"teia": {"giro": 9.0, "luz": "", "raio": 0.55},
	"fogo": {"giro": 5.0, "luz": "ff7a2e", "raio": 0.5},
	"lamento": {"giro": 0.0, "luz": "7fe8d6", "raio": 0.5, "persegue": 1.5},
}

var game: DungeonGame
var kind: String = "flecha"
var direction: Vector3 = Vector3.FORWARD
var speed: float = 10.0
var damage: float = 12.0
var life: float = 5.0
var _model: Node3D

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
	var gap: Vector3 = player.global_position - to
	gap.y = 0
	if gap.length() < float(look["raio"]) and player.health > 0 and player.dodge_timer <= 0:
		player.receive_damage(damage, direction)
		if kind == "fogo":
			player.catch_fire(1.5)
		elif kind == "teia":
			player.hold(2.6, 0.6, "A teia gruda nas pernas.")
		_end()

func _end() -> void:
	Vfx.burst(game, "faisca" if kind in ["fogo", "flecha"] else "poeira", global_position, 0.9)
	game.sound.play_at("hit", global_position, 0.25)
	queue_free()


## A ring that runs along the ground from a boss: dodge through it.
class Wave extends Node3D:
	var game: DungeonGame
	var damage: float = 24.0
	var reach: float = 11.0
	var speed: float = 7.5
	var radius: float = 0.8
	var _hit: bool = false
	var _ring: MeshInstance3D

	static func send(owner_game: DungeonGame, pos: Vector3, amount: float, tint: Color) -> void:
		var wave := Wave.new()
		wave.game = owner_game
		wave.damage = amount
		wave._ring = Visuals.ring(1.0, tint, 0.09)
		wave.add_child(wave._ring)
		owner_game.add_child(wave)
		wave.global_position = Vector3(pos.x, 0.12, pos.z)

	func _ready() -> void:
		add_to_group("perigos")

	func _physics_process(delta: float) -> void:
		radius += speed * delta
		_ring.scale = Vector3(radius, 1, radius)
		if radius > reach or game.ended:
			queue_free()
			return
		var gap: Vector3 = game.player.global_position - global_position
		gap.y = 0
		if not _hit and absf(gap.length() - radius) < 0.45 and game.clear_line(global_position, game.player.global_position):
			_hit = true
			game.player.receive_damage(damage, gap.normalized(), false)
