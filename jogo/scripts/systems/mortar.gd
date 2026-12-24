extends Node3D
class_name Mortar
## The bomb of the Artilheiro: it climbs, falls on the circle drawn on the
## ground (Danger does the harm) and leaves a little fire.

var from: Vector3
var to: Vector3
var time: float = 1.2
var _t: float = 0.0

static func lob(game: DungeonGame, start: Vector3, target: Vector3, amount: float, seconds: float = 1.25) -> void:
	Danger.place(game, target, 1.6, seconds, amount, 1.8)
	var shell := Mortar.new()
	shell.from = start
	shell.to = target
	shell.time = seconds
	game.add_child(shell)
	shell.global_position = start
	Vfx.flash_light(game, start, Color("ffb060"), 2.2, 4.0)
	Vfx.burst(game, "fumaca_morte", start, 0.5)

func _ready() -> void:
	add_child(Visuals.scene("res://assets/regioes/bichos/brasa_caco.glb", 2.2))
	Vfx.flame(self, Vector3(0, -0.15, 0), 1.4)

func _physics_process(delta: float) -> void:
	_t += delta / time
	if _t >= 1.0:
		queue_free()
		return
	global_position = from.lerp(to, _t) + Vector3(0, 4.2 * 4.0 * _t * (1.0 - _t), 0)
	rotation += Vector3(6, 4, 0) * delta
