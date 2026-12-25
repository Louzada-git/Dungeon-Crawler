extends Node3D
class_name Projectile
## Arrow, bolt or stone in flight. Moves in straight steps in three dimensions,
## stops at walls and at the ground, and hurts the monsters whose body it
## touches on the way (pierce = how many it can go through): it can pass over a
## leech or under what flies. Ammunition stuck in a monster drops with its
## belongings; part of what misses can be picked up from the floor ("recover"
## in the item data).

## Height the shot leaves from, and how thick it is (m).
const HEIGHT := 1.15
const THICK := 0.05
## Steepest the archer aims up or down at what is in front (radians).
const STEEP := 0.6

var game: DungeonGame
var weapon: Dictionary = {}
var ammo: String = ""
var direction: Vector3 = Vector3.FORWARD
var speed: float = 22.0
var max_distance: float = 14.0
var pierce: int = 1
var traveled: float = 0.0
var _hit: Dictionary = {}
## The picture leaves from the bow, at the height of the jaw, and joins the real
## line of the shot within SETTLE metres. What hurts is always the real line.
var lift: float = 0.0
const SETTLE := 3.0
var _model: Node3D

## The line of the shot raised or lowered to the first thing standing in it:
## the archer looks at the leech on the ground. The side is still the player's:
## a shot aimed beside a monster misses it.
static func aimed(owner_game: DungeonGame, from: Vector3, flat: Vector3, reach: float) -> Vector3:
	var best: float = reach
	var drop: float = 0.0
	var things: Array = []
	for enemy in owner_game.enemies:
		if enemy.alive and Vector2(enemy.global_position.x - from.x, enemy.global_position.z - from.z).length() < reach + 1.0:
			things.append(Hitbox.enemy_body(enemy))
	for piece in owner_game.breakables:
		things.append([Breakables.body(owner_game, piece)])
	for body in things:
		for c in body:
			var middle: Vector3 = ((c[0] as Vector3) + c[1]) * 0.5 - from
			var along: float = middle.dot(flat)
			if along < 0.6 or along - float(c[2]) > best:
				continue
			var at: Vector3 = from + flat * along
			var side: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), Vector2(c[0].x, c[0].z), Vector2(c[1].x, c[1].z))
			if side.distance_to(Vector2(at.x, at.z)) > float(c[2]) or not owner_game.clear_line(from - Vector3(0, HEIGHT, 0), Vector3(at.x, 0, at.z) - flat * minf(along * 0.5, 0.5)):
				continue
			best = along - float(c[2])
			var low: float = minf(c[0].y, c[1].y) - float(c[2]) * 0.4
			var high: float = maxf(c[0].y, c[1].y) + float(c[2]) * 0.4
			drop = (clampf(from.y, low, high) - from.y) / along
	return (flat + Vector3.UP * clampf(drop, -STEEP, STEEP)).normalized()

func _ready() -> void:
	add_to_group("projeteis")
	var model: Node3D = Visuals.item_model(ammo) if ammo != "" else Visuals.blocks([{"size": [0.02, 0.6, 0.02], "pos": [0, 0, 0], "color": "d9d0b8"}])
	add_child(model)
	var side: Vector3 = Vector3.UP.cross(direction).normalized()
	if side.length() < 0.5:
		side = Vector3.RIGHT
	model.basis = Basis(side, direction, side.cross(direction))
	_model = model
	_place_model()

func _place_model() -> void:
	_model.position = -direction * 0.55 + Vector3.UP * lift * (1.0 - smoothstep(0.0, SETTLE, traveled))

## The shot as a capsule: its point and the stretch of shaft behind it.
func capsule() -> Array:
	return [global_position - direction * 0.25, global_position, THICK]

func _physics_process(delta: float) -> void:
	if game == null or game.ended:
		queue_free()
		return
	var step: float = speed * delta
	var from: Vector3 = global_position
	var to: Vector3 = from + direction * step
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var wall: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = wall["position"] if not wall.is_empty() else to
	var touched: Array = []
	for enemy in game.enemies:
		if not enemy.alive or _hit.has(enemy.get_instance_id()):
			continue
		var gap := Vector2(enemy.global_position.x - from.x, enemy.global_position.z - from.z)
		if gap.length() > step + THICK + Hitbox.body_reach(enemy):
			continue
		var first: Variant = null
		for c in Hitbox.enemy_body(enemy):
			var point: Variant = _entry(from, end, c)
			if point != null and (first == null or from.distance_squared_to(point) < from.distance_squared_to(first)):
				first = point
		if first != null:
			touched.append([from.distance_squared_to(first), enemy, first])
	touched.sort_custom(func(x, y): return x[0] < y[0])
	for entry in touched:
		var enemy = entry[1]
		_hit[enemy.get_instance_id()] = true
		var note: String = Combat.apply_hit(game, enemy, weapon, Vector3(direction.x, 0, direction.z).normalized(), -1.0, entry[2])
		game.sound.play_at("hit", enemy.global_position, 0.7)
		game.camera_impact(0.04)
		game.message(note if note != "" else "Acerto à distância.", 1.2)
		pierce -= 1
		if pierce <= 0:
			if ammo != "":
				if enemy.alive:
					enemy.stuck[ammo] = int(enemy.stuck.get(ammo, 0)) + 1
				else:
					ContainerSystem.add_ground(game, enemy.global_position, ammo, 1)
			queue_free()
			return
	if Breakables.at_point(game, from, end):
		_fall()
		queue_free()
		return
	global_position = end
	traveled += step
	_place_model()
	if not wall.is_empty() or traveled >= max_distance:
		if not wall.is_empty():
			Vfx.burst(game, "impacto", end, 0.5)
			Vfx.burst(game, "poeira", end - direction * 0.1, 0.6)
		_fall()
		queue_free()

## Where the shot enters a body between `from` and `to` (null when it misses).
static func _entry(from: Vector3, to: Vector3, body: Array) -> Variant:
	var at: Vector2 = Hitbox.closest(from, to, body[0], body[1])
	var mine: Vector3 = from.lerp(to, at.x)
	var its: Vector3 = (body[0] as Vector3).lerp(body[1], at.y)
	var wide: float = THICK + float(body[2])
	var gap: float = mine.distance_to(its)
	if gap > wide:
		return null
	# Back along the flight from the closest point to the skin.
	return mine - (to - from).normalized() * minf(sqrt(wide * wide - gap * gap), from.distance_to(mine))

## A miss: a share of the ammunition can be picked up where it fell.
func _fall() -> void:
	if ammo == "":
		return
	var share: float = float(Items.info(ammo).get("recover", 0.0)) + float(weapon.get("recover_bonus", 0.0))
	game.ammo_recovery[ammo] = float(game.ammo_recovery.get(ammo, 0.0)) + share
	if game.ammo_recovery[ammo] >= 1.0:
		game.ammo_recovery[ammo] -= 1.0
		var back: Vector3 = global_position - direction * 0.4
		ContainerSystem.add_ground(game, Vector3(back.x, 0, back.z), ammo, 1)
