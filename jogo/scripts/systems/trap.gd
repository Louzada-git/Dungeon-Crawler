extends Node3D
class_name Trap
## Traps of the floor. Spikes: they peek out, rise and go back. Fire: a jet from
## the ground. They hurt whoever is on top, monsters too.

const CYCLE := {"espinhos": 3.4, "fogo": 4.2}
const WARN := {"espinhos": 0.55, "fogo": 0.7}
const OUT := {"espinhos": 0.7, "fogo": 1.3}
const DAMAGE := {"espinhos": 16.0, "fogo": 11.0}
const REACH := 0.95

var game: DungeonGame
var kind: String = "espinhos"
var time: float = 0.0
var stage: int = 0
var _spikes: Node3D
var _flames: Array = []
var _light: OmniLight3D
var _struck: Dictionary = {}

func _ready() -> void:
	add_to_group("armadilhas")
	if kind == "fogo":
		add_child(Visuals.scene("res://assets/regioes/jato.glb"))
		for i in 4:
			var flame: MeshInstance3D = Vfx.flame(self, Vector3(0, 0.1 + 0.42 * i, 0), 2.4 - 0.35 * i)
			if flame:
				flame.visible = false
				_flames.append(flame)
		_light = OmniLight3D.new()
		_light.light_color = Color("ff7a2e")
		_light.omni_range = 5.0
		_light.position.y = 1.0
		_light.light_energy = 0.0
		add_child(_light)
	else:
		add_child(Visuals.scene("res://assets/regioes/espinhos_base.glb"))
		_spikes = Visuals.scene("res://assets/regioes/espinhos.glb")
		add_child(_spikes)

func _physics_process(delta: float) -> void:
	time += delta
	var cycle: float = CYCLE[kind]
	if time >= cycle:
		time -= cycle
	var far: bool = game.player.global_position.distance_to(global_position) > 16.0
	visible = not far
	if far:
		return
	var warn: float = WARN[kind]
	var next: int = 1 if time < warn else (2 if time < warn + float(OUT[kind]) else 0)
	if next != stage:
		stage = next
		_struck.clear()
		if stage == 1:
			game.sound.play_at("clique", global_position, 0.5)
		elif stage == 2:
			game.sound.play_at("lamina" if kind == "espinhos" else "fogo", global_position, 0.6)
		for flame in _flames:
			flame.visible = stage == 2
	if _spikes:
		var height: float = [0.0, 0.14, 0.82][stage]
		# They grow from the plate: below it they would show under the floor's edge.
		var now: float = move_toward(_spikes.position.y, height, delta * (9.0 if stage == 2 else 2.0))
		_spikes.position.y = now
		_spikes.scale.y = maxf(0.01, now / 0.8)
		_spikes.visible = now > 0.02
	if _light:
		_light.light_energy = move_toward(_light.light_energy, [0.15, 0.7, 2.2][stage], delta * 8.0)
	if stage == 2:
		_strike()

func _strike() -> void:
	var amount: float = float(DAMAGE[kind]) * float(LabyrinthGenerator.scaling(game.current_floor)["damage"])
	var player = game.player
	if not _struck.has(player) and _over(player):
		_struck[player] = true
		player.receive_damage(amount, Vector3.ZERO, false)
		if kind == "fogo":
			player.catch_fire(1.5)
	for enemy in game.enemies.duplicate():
		if enemy.alive and not _struck.has(enemy) and _over(enemy):
			_struck[enemy] = true
			enemy.receive_damage(amount * 1.6, Vector3.ZERO, {"stagger": 0.5, "eco": true})

func _over(body: Node3D) -> bool:
	var gap: Vector3 = body.global_position - global_position
	return absf(gap.x) < REACH and absf(gap.z) < REACH
