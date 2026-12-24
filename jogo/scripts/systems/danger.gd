extends Node3D
class_name Danger
## A circle on the ground that warns and then strikes: boss blows from above,
## the burst of a dying Fuligem. `linger` leaves fire on the spot. The circle is
## honest: whoever has the feet outside it when it closes is not hurt.

var game: DungeonGame
var radius: float = 1.5
var delay: float = 1.0
var damage: float = 20.0
var hurts_monsters: bool = false
var linger: float = 0.0
var _time: float = 0.0
var _disc: MeshInstance3D
var _ring: MeshInstance3D

static func place(owner_game: DungeonGame, pos: Vector3, size: float, wait: float, amount: float, fire: float = 0.0, monsters: bool = false) -> Danger:
	var zone := Danger.new()
	zone.game = owner_game
	zone.radius = size
	zone.delay = wait
	zone.damage = amount
	zone.linger = fire
	zone.hurts_monsters = monsters
	owner_game.add_child(zone)
	zone.global_position = Vector3(pos.x, 0.07, pos.z)
	return zone

func _ready() -> void:
	add_to_group("perigos")
	_ring = Visuals.ring(radius, Color(0.96, 0.32, 0.16, 0.85), 0.12)
	add_child(_ring)
	_disc = MeshInstance3D.new()
	var plate := CylinderMesh.new()
	plate.top_radius = radius
	plate.bottom_radius = radius
	plate.height = 0.01
	plate.radial_segments = 24
	_disc.mesh = plate
	_disc.material_override = Visuals.material(Color(0.95, 0.25, 0.12, 0.30), true)
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc.scale = Vector3(0.05, 1, 0.05)
	add_child(_disc)

func _physics_process(delta: float) -> void:
	_time += delta
	var k: float = clampf(_time / delay, 0.05, 1.0)
	_disc.scale = Vector3(k, 1, k)
	if _time < delay:
		return
	burst(game, global_position, radius, damage, true, hurts_monsters)
	if linger > 0.0:
		Fire.place(game, global_position, radius * 0.7, linger)
	queue_free()

## An explosion now: hurts the adventurer (to_player) and, when asked, monsters.
static func burst(owner_game: DungeonGame, pos: Vector3, size: float, amount: float, to_player: bool = true, monsters: bool = true) -> void:
	Vfx.burst(owner_game, "golpe_forte", pos + Vector3(0, 0.6, 0), size * 1.1, Color("ffb060"))
	Vfx.burst(owner_game, "fumaca_morte", pos + Vector3(0, 0.5, 0), size * 0.6)
	Vfx.dust_ring(owner_game, pos, size)
	Vfx.flash_light(owner_game, pos + Vector3(0, 0.8, 0), Color("ff9040"), 3.0, size * 3.0)
	owner_game.sound.play_at("estouro", pos, 0.8)
	var player = owner_game.player
	var away: Vector3 = player.global_position - pos
	away.y = 0
	if away.length() < 14.0:
		owner_game.camera_impact(0.12)
	if to_player and away.length() < size and not owner_game.is_safe() and owner_game.clear_line(pos, player.global_position):
		player.receive_damage(amount, away.normalized(), false)
	if monsters:
		for enemy in owner_game.enemies.duplicate():
			if is_instance_valid(enemy) and enemy.alive and enemy.global_position.distance_to(pos) < size + float(enemy.stats.get("radius", 0.4)) * 0.5 and owner_game.clear_line(pos, enemy.global_position):
				enemy.receive_damage(amount, enemy.global_position - pos, {"stagger": 0.5, "knockback": 5.0, "crush": true, "eco": true})


## Fire left on the ground for a while.
class Fire extends Node3D:
	var game: DungeonGame
	var radius: float = 0.9
	var life: float = 4.0
	var _tick: float = 0.0

	static func place(owner_game: DungeonGame, pos: Vector3, size: float, seconds: float) -> void:
		var fire := Fire.new()
		fire.game = owner_game
		fire.radius = size
		fire.life = seconds
		owner_game.add_child(fire)
		fire.global_position = Vector3(pos.x, 0.0, pos.z)

	func _ready() -> void:
		add_to_group("perigos")
		for i in 5:
			var a: float = TAU * i / 5.0
			Vfx.flame(self, Vector3(sin(a), 0, cos(a)) * radius * (0.75 if i % 2 == 0 else 0.3), 1.4)
		var light := OmniLight3D.new()
		light.light_color = Color("ff7a2e")
		light.light_energy = 1.1
		light.omni_range = 4.0
		light.position.y = 0.6
		add_child(light)

	func _physics_process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		if game.player.global_position.distance_to(global_position) < radius:
			game.player.catch_fire(1.2)
