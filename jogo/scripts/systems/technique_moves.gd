extends RefCounted
class_name TechniqueMoves
## What the steps of a combo or habilidade do beyond the plain blow (fields in
## data/tecnicas.json and itens.json, numbers from Techniques.step):
##   janela: when the edge cuts    punho: strikes with the hand   corre: the step lasts the whole blow
##   salto: hop over the ground    forma: longer or wider weapon  contra: only after a parry
##   puxa, derruba, abre: what happens to whoever is touched
## Hooks, one line each:
##   refusal   DungeonPlayer.use_technique, before paying
##   parried   DungeonPlayer.receive_damage, when the guard holds a blow
##   begin     DungeonPlayer, once the blow has its duration
##   striker   Combat.begin, the item Swing.of_player strikes with
##   on_land   Combat.apply_hit, before its return (blades and projectiles alike)
## The player reads passo, corre and giro; the Swing reads giro, janela and forma.

## Friction of a stunned monster's slide (DungeonEnemy._physics_process), m/s².
const SLIDE := 16.0
## Seconds a monster resists being thrown again after it recovers.
const RESIST := 2.5

static var _parry_frame: int = -100000

static func reset() -> void:
	_parry_frame = -100000

# --- the adventurer --------------------------------------------------------------

## The guard has just held a blow.
static func parried() -> void:
	_parry_frame = Engine.get_physics_frames()

static func since_parry() -> float:
	return float(Engine.get_physics_frames() - _parry_frame) / Engine.physics_ticks_per_second

## Why this habilidade cannot come out right now; "" when it can.
static func refusal(stats: Dictionary) -> String:
	if stats.has("contra") and since_parry() > float(stats["contra"]):
		return "%s só sai logo depois de aparar um golpe." % str(stats.get("technique", "Esta habilidade"))
	return ""

## The hop and the grown weapon of a step that lasts `length` seconds.
static func begin(player, step: Dictionary, length: float) -> void:
	_grow(player, step, length)
	if step.has("salto") and player.visual:
		# Up and down again just before the blow lands, so it lands on the ground.
		var air: float = maxf(0.1, float(step.get("windup", 0.4)) * 0.92)
		var hop: Tween = player.create_tween()
		hop.tween_property(player.visual, "position:y", float(step["salto"]), air * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(player.visual, "position:y", 0.0, air * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## The model in the hand grows as much as its hitbox: what is seen is what hits.
static func _grow(player, step: Dictionary, length: float) -> void:
	var shape: Dictionary = step.get("forma", {})
	if shape.is_empty() or not is_instance_valid(player.held_weapon):
		return
	var size: AABB = _size(player.held_weapon)
	var wide: float = 1.0 + float(shape.get("largura", 0.0)) / maxf(0.03, size.size.x * 0.5)
	var by := Vector3(wide, 1.0 + float(shape.get("comprimento", 0.0)) / maxf(0.2, size.end.y), wide)
	# The parts, not the mount: the player rewrites the mount's scale every frame.
	var parts: Array = player.held_weapon.get_children()
	if is_instance_valid(player.second_weapon):
		parts.append_array(player.second_weapon.get_children())
	for part in parts:
		if not part is Node3D:
			continue
		var rest: Transform3D = part.get_meta("repouso", part.transform)
		part.set_meta("repouso", rest)
		part.transform = Transform3D(Basis.from_scale(by), Vector3.ZERO) * rest
		var back: Tween = part.create_tween()
		back.tween_interval(length)
		back.tween_property(part, "transform", rest, 0.12)

## Box of the weapon's meshes at rest, in the hand's space (metres).
static func _size(weapon: Node3D) -> AABB:
	if weapon.has_meta("tamanho"):
		return weapon.get_meta("tamanho")
	var box := AABB()
	for mesh in weapon.find_children("*", "MeshInstance3D", true, false):
		var at := Transform3D.IDENTITY
		var walk: Node = mesh
		while walk != weapon:
			at = (walk as Node3D).transform * at if walk is Node3D else at
			walk = walk.get_parent()
		var one: AABB = at * mesh.get_aabb()
		box = one if box.size == Vector3.ZERO else box.merge(one)
	box = AABB(box.position * weapon.scale, box.size * weapon.scale)
	weapon.set_meta("tamanho", box)
	return box

## What the blow strikes with: the hand that holds the weapon ("punho", the
## pommel) or the weapon itself.
static func striker(step: Dictionary, item: String) -> String:
	return "" if step.get("punho", false) else item

# --- whoever is touched ----------------------------------------------------------

## The blow landed on `enemy` (after its damage). The end of a combo throws even
## a monster that stands firm against stuns, but not twice in a row: once thrown
## it resists for RESIST seconds. Guards of the depths are only opened.
static func on_land(game: DungeonGame, enemy, step: Dictionary, _direction: Vector3 = Vector3.ZERO) -> void:
	if not is_instance_valid(enemy) or not enemy.alive:
		return
	if float(step.get("abre", 0.0)) > 0.0 and float(enemy.stats.get("escudo", 0.0)) > 0.0:
		enemy.guard_open = maxf(enemy.guard_open, float(step["abre"]))
	var falls: float = float(step.get("derruba", 0.0))
	var pulled: float = float(step.get("puxa", 0.0))
	if (falls <= 0.0 and pulled <= 0.0) or enemy.boss or enemy.down or resists(enemy):
		return
	if enemy.stats.get("casca", false) and enemy.guard_open <= 0.0:
		return
	enemy.windup = 0.0
	enemy.rush_time = 0.0
	enemy.leaping = false
	enemy.telegraph.visible = false
	if falls > 0.0:
		_knock_down(enemy, falls)
	if pulled > 0.0:
		_pull(game.player.global_position, enemy, pulled)
	enemy.set_meta("resiste_ate", Engine.get_physics_frames() + int((enemy.stagger + RESIST) * Engine.physics_ticks_per_second))

## Was thrown a moment ago and will not be thrown again yet.
static func resists(enemy) -> bool:
	return int(enemy.get_meta("resiste_ate", -1)) > Engine.get_physics_frames()

## Slides the monster toward the adventurer, stopping an arm away. Heavy ones
## come less ("knockback" in inimigos.json, 3 is the common one).
static func _pull(to: Vector3, enemy, metres: float) -> void:
	var gap: Vector3 = to - enemy.global_position
	gap.y = 0.0
	metres *= clampf(float(enemy.stats.get("knockback", 3.0)) / 3.0, 0.3, 1.0)
	metres = minf(metres, gap.length() - float(enemy.stats.get("radius", 0.4)) - 0.55)
	if metres <= 0.02:
		return
	var speed: float = sqrt(2.0 * SLIDE * metres)
	enemy.impulse = gap.normalized() * speed
	enemy.stagger = maxf(enemy.stagger, speed / SLIDE)

## On the floor for `seconds`: stunned, and lying down until it gets up.
static func _knock_down(enemy, seconds: float) -> void:
	enemy.stagger = maxf(enemy.stagger, seconds)
	enemy.firm = maxf(enemy.firm, enemy.stagger + float(enemy.stats.get("firmeza", 1.0)))
	enemy.set_meta("caido_ate", Engine.get_physics_frames() + int(seconds * Engine.physics_ticks_per_second))
	if enemy.visual == null:
		return
	var fall: Tween = enemy.create_tween()
	fall.tween_property(enemy.visual, "rotation:x", deg_to_rad(-82.0), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_interval(maxf(0.05, seconds - 0.46))
	fall.tween_property(enemy.visual, "rotation:x", 0.0, 0.3).set_trans(Tween.TRANS_SINE)

## Lying on the floor now (its body is low: blows over it miss).
static func fallen(enemy) -> bool:
	return int(enemy.get_meta("caido_ate", -1)) > Engine.get_physics_frames()
