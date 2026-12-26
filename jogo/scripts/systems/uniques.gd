extends RefCounted
class_name Uniques
## Weapons with an effect of their own ("unico" of the item in itens.json): the
## ones the guards and the Ferreiro leave the first time they fall, and the special ones ("especial")
## of the merchant, chests and monsters. Combat calls before_hit and after_hit for each blow that lands;
## DungeonGame calls on_kill.
##   ferida: more damage on who is bleeding   tremor: every Nth blow sends a wave along the ground (Tremor)
##   sela: skeletons stay down   vida: health per kill   ceifa: the cut flies on to two others (Crescent)
##   queima: sets on fire        brasa: who dies burning bursts
##   lento: slows   execucao: more damage under 30% health   drena: health per hit   raio: chance of lightning

static var _blows: int = 0
## Share of the health under which "execucao" counts.
const LOW := 0.3

static func of(item: String) -> Dictionary:
	return Items.info(item).get("unico", {})

## What the item card says of the effect, a line for each thing it does.
static func lines(effect: Dictionary) -> Array:
	var out: Array = []
	if effect.has("ferida"):
		out.append("+%d%% de dano em quem está sangrando" % roundi(float(effect["ferida"]) * 100))
	if effect.has("tremor"):
		out.append("A cada %d acertos, treme o chão em volta" % int(effect["tremor"]))
	if effect.has("sela"):
		out.append("Esqueleto que cai não levanta")
	if effect.has("vida"):
		out.append("+%d de vida por morte" % int(effect["vida"]))
	if effect.has("ceifa"):
		out.append("O corte voa até mais 2 inimigos, com %d%% do dano" % roundi(float(effect["ceifa"]) * 100))
	if effect.has("lento"):
		out.append("Deixa %d%% mais lento por 2 s" % roundi(float(effect["lento"]) * 100))
	if effect.has("execucao"):
		out.append("+%d%% de dano em quem tem menos de %d%% da vida" % [roundi(float(effect["execucao"]) * 100), roundi(LOW * 100)])
	if effect.has("drena"):
		out.append("+%s de vida por acerto" % UiStyle.fmt(float(effect["drena"])))
	if effect.has("raio"):
		out.append("%d%% de chance de soltar um raio em outro inimigo" % roundi(float(effect["raio"]) * 100))
	if effect.has("queima"):
		out.append("Põe fogo: %d por segundo" % int(effect["queima"]))
	if effect.has("brasa"):
		out.append("Quem morre queimando explode: %d de dano" % int(effect["brasa"]))
	return out

static func before_hit(enemy, weapon: Dictionary, amount: float) -> float:
	var effect: Dictionary = weapon.get("unico", {})
	if effect.has("ferida") and enemy.bleed_time > 0.0:
		amount *= 1.0 + float(effect["ferida"])
	if effect.has("execucao") and enemy.health < enemy.maximum_health * LOW:
		amount *= 1.0 + float(effect["execucao"])
	return amount

static func after_hit(game: DungeonGame, enemy, weapon: Dictionary, dealt: float, point: Variant = null) -> void:
	var effect: Dictionary = weapon.get("unico", {})
	if effect.is_empty() or dealt <= 0.0:
		return
	var at: Vector3 = enemy.global_position
	if effect.has("queima") and enemy.alive:
		enemy.apply_burn(float(effect["queima"]), 3.5)
	if effect.has("lento") and enemy.alive:
		enemy.slow_time = 2.0
		enemy.slow_share = float(effect["lento"])
	if effect.has("drena") and game.player.health > 0.0:
		game.player.health = minf(game.player.max_health, game.player.health + float(effect["drena"]))
	if effect.has("raio") and randf() < float(effect["raio"]):
		Relics.spark(game, enemy, dealt)
	if effect.has("tremor"):
		_blows += 1
		if _blows >= int(effect["tremor"]):
			_blows = 0
			Tremor.send(game, at, dealt * 0.5, enemy)
	if effect.has("ceifa"):
		var from: Vector3 = point if point != null else Vfx.body_point(enemy)
		var near: Array = game.enemies.filter(func(e): return e != enemy and e.alive and not e.down and e.global_position.distance_to(at) < Crescent.REACH - 0.5 and game.clear_line(at, e.global_position))
		near.sort_custom(func(a, b): return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
		for other in near.slice(0, 2):
			var body: Array = Hitbox.enemy_body(other)[0]
			Crescent.fly(game, from, ((body[0] as Vector3) + body[1]) * 0.5 - from, dealt * float(effect["ceifa"]), enemy)

static func on_kill(game: DungeonGame, enemy) -> void:
	var effect: Dictionary = of(game.inventory.equipped)
	if effect.is_empty():
		return
	if effect.has("vida") and game.player.health > 0.0:
		game.player.health = minf(game.player.max_health, game.player.health + float(effect["vida"]))
	if effect.has("brasa") and enemy.was_burning:
		Danger.burst(game, enemy.global_position, 2.3, float(effect["brasa"]), false)


## The ground shakes in a ring that runs out from the blow: it hurts whoever it
## passes under, when it gets there. Walls stop it; what flies is out of reach.
class Tremor extends Node3D:
	const REACH := 3.2
	const SPEED := 8.0
	const WIDE := 0.18
	var game: DungeonGame
	var damage: float = 30.0
	var radius: float = 0.4
	var _hit: Dictionary = {}
	var _ring: MeshInstance3D
	var _dust: float = 0.0

	static func send(owner_game: DungeonGame, pos: Vector3, amount: float, spared = null) -> Tremor:
		var wave := Tremor.new()
		wave.game = owner_game
		wave.damage = amount
		if spared != null:
			wave._hit[spared.get_instance_id()] = true
		wave._ring = Visuals.ring(1.0, Color(0.92, 0.78, 0.52, 0.8), 0.10)
		wave.add_child(wave._ring)
		wave._ring.scale = Vector3(wave.radius, 1, wave.radius)
		owner_game.add_child(wave)
		wave.global_position = Vector3(pos.x, 0.09, pos.z)
		owner_game.camera_impact(0.16)
		owner_game.sound.play_at("estouro", pos, 0.7)
		return wave

	func _ready() -> void:
		add_to_group("ondas")

	func _physics_process(delta: float) -> void:
		radius += SPEED * delta
		_ring.scale = Vector3(radius, 1, radius)
		_ring.material_override.albedo_color.a = 0.8 * (1.0 - radius / REACH * 0.7)
		_dust -= delta
		if _dust <= 0.0:
			_dust = 0.09
			Vfx.dust_ring(game, global_position, radius * 1.3)
		for other in game.enemies.duplicate():
			if not is_instance_valid(other) or not other.alive or _hit.has(other.get_instance_id()):
				continue
			var gap: Vector3 = other.global_position - global_position
			gap.y = 0
			var foot: float = Hitbox.body_reach(other)
			if absf(gap.length() - radius) > foot + WIDE or not grounded(other):
				continue
			_hit[other.get_instance_id()] = true
			if game.clear_line(global_position, other.global_position):
				other.receive_damage(damage, gap, {"stagger": 1.0, "knockback": 6.0, "crush": true, "eco": true})
		if radius > REACH or game.ended:
			queue_free()

	static func grounded(enemy) -> bool:
		return Hitbox.enemy_body(enemy).any(func(c): return minf(c[0].y, c[1].y) - float(c[2]) < 0.35)


## The cut of the Prioress's scythe that goes on through the air: a pale blade
## that flies straight and hurts the first body it touches.
class Crescent extends Node3D:
	const REACH := 5.5
	const SPEED := 13.0
	## Half of the blade's width, and its thickness.
	const HALF := 0.32
	const THICK := 0.07
	var game: DungeonGame
	var direction: Vector3 = Vector3.FORWARD
	var damage: float = 20.0
	var traveled: float = 0.0
	var _spared: int = 0

	static func fly(owner_game: DungeonGame, from: Vector3, toward: Vector3, amount: float, spared) -> Crescent:
		var cut := Crescent.new()
		cut.game = owner_game
		cut.direction = toward.normalized()
		cut.damage = amount
		cut._spared = spared.get_instance_id()
		var blade: MeshInstance3D = Visuals.attack_arc(0.42, Color(0.80, 0.97, 1.0, 0.9), 0.95, 0.13)
		blade.position.z = -0.30
		blade.rotation.z = 0.25
		cut.add_child(blade)
		owner_game.add_child(cut)
		cut.global_position = from
		cut.basis = Basis.looking_at(cut.direction, Vector3.UP, true)
		owner_game.sound.play_at("swing", from, 0.5)
		return cut

	func _ready() -> void:
		add_to_group("projeteis")

	func capsule() -> Array:
		var side: Vector3 = Vector3.UP.cross(direction).normalized() * HALF
		return [global_position - side, global_position + side, THICK]

	func _physics_process(delta: float) -> void:
		# Small steps: the blade is thin and fast.
		var left: float = SPEED * delta
		while left > 0.0:
			var step: float = minf(left, 0.12)
			left -= step
			var next: Vector3 = global_position + direction * step
			var wall: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, next, 1))
			traveled += step
			global_position = next
			if not wall.is_empty() or traveled > REACH or game.ended:
				if not wall.is_empty():
					Vfx.burst(game, "faisca", global_position, 0.6)
				queue_free()
				return
			var edge: Array = capsule()
			for other in game.enemies.duplicate():
				if not other.alive or other.down or other.get_instance_id() == _spared or other.global_position.distance_to(global_position) > 3.5:
					continue
				for c in Hitbox.enemy_body(other):
					var point: Variant = Hitbox.contact(edge, c)
					if point == null:
						continue
					Vfx.enemy_hit(game, other, false, true, point)
					game.sound.play_at("hit", other.global_position, 0.6)
					other.receive_damage(damage, Vector3(direction.x, 0, direction.z), {"stagger": 0.3, "eco": true})
					queue_free()
					return
