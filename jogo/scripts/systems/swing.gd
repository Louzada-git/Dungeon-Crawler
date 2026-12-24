extends RefCounted
class_name Swing
## A blow while it happens. The weapon (or fist, or claw) is a capsule that
## follows its attack animation; every physics tick the stretch it travelled
## since the last one is swept in small steps, and whoever it touches is hit at
## that moment, once per swing. Nothing is hit by being "near": no circles, no
## cones, no list of targets. Walls stop the blow.
##
## The pose comes from the clock of the swing (Hitbox.pose_at), not from what the
## AnimationPlayer shows, so a blow is the same at any frame rate.

## Longest step of the tip between two checks (m).
const STEP := 0.10

var game: DungeonGame
## DungeonPlayer or DungeonEnemy, and what it strikes with.
var attacker
var weapon: Dictionary = {}
var item: String = ""
var anim: String = ""
## Seconds the whole animation takes, and the seconds already gone.
var duration: float = 0.6
var elapsed: float = 0.0
## Stretch of the swing (seconds of its own clock) when the edge cuts.
var span := Vector2.ZERO
var facing := Vector3.FORWARD
## Called for each one touched: func(target, point: Vector3, direction: Vector3).
var on_touch: Callable
## Called with the capsules swept in a tick: func(capsules: Array).
var on_sweep: Callable
var hit: Dictionary = {}
var _last: Array = []
var _over: bool = false

## The adventurer's blow, with the weapon in hand.
static func of_player(owner_game: DungeonGame, stats: Dictionary, held: String, anim_name: String, seconds: float) -> Swing:
	var s := Swing.new()
	s.game = owner_game
	s.attacker = owner_game.player
	s.weapon = stats
	s.item = held
	s.anim = anim_name
	s.duration = seconds
	s.facing = owner_game.player.attack_facing
	s._time_span(DungeonPlayer.MODEL, float(stats.get("impacto", 0.39)))
	return s

## A monster's blow with its claw or the weapon in its fist.
static func of_monster(enemy, anim_name: String, seconds: float) -> Swing:
	var s := Swing.new()
	s.game = enemy.game
	s.attacker = enemy
	s.weapon = enemy.stats
	s.anim = anim_name
	s.duration = seconds
	s.facing = enemy.committed
	s._time_span(str(enemy.stats.get("model", "")), 0.5)
	return s

func by_player() -> bool:
	return attacker is DungeonPlayer

func _time_span(model: String, fallback: float) -> void:
	var player: AnimationPlayer = attacker.animator
	if player == null or not player.has_animation(anim):
		var hit_at: float = duration * fallback
		span = Vector2(hit_at - duration * Hitbox.BEFORE, hit_at + duration * Hitbox.AFTER)
		return
	var length: float = player.get_animation(anim).length
	span = Hitbox.window(model, player, anim, fallback) / length * duration

## Is the edge cutting now?
func active() -> bool:
	return not _over and elapsed >= span.x and elapsed <= span.y

func over() -> bool:
	return _over

func cancel() -> void:
	_over = true

func tick(delta: float) -> void:
	if _over:
		return
	var from: float = maxf(elapsed, span.x)
	elapsed += delta
	var to: float = minf(elapsed, span.y)
	if to > from or (_last.is_empty() and elapsed >= span.x):
		_sweep(from, to)
	if elapsed > span.y:
		_over = true

## The rest of the blow at once (tests, and blows that must resolve now).
func finish() -> void:
	while not _over:
		tick(1.0 / 60.0)

func _sweep(from: float, to: float) -> void:
	var first: Array = _last if not _last.is_empty() else capsule_at(from)
	var last: Array = capsule_at(to)
	var far: float = maxf((first[1] as Vector3).distance_to(last[1]), (first[0] as Vector3).distance_to(last[0]))
	var steps: int = clampi(ceili(far / STEP), 1, 24)
	var swept: Array = []
	for i in range(0 if _last.is_empty() else 1, steps + 1):
		var k: float = float(i) / steps
		var cap: Array = [(first[0] as Vector3).lerp(last[0], k), (first[1] as Vector3).lerp(last[1], k), last[2]]
		swept.append(cap)
		_touch(cap)
	_last = last
	if on_sweep.is_valid():
		on_sweep.call(swept)

func _touch(cap: Array) -> void:
	if not Hitbox.ahead(cap, attacker.global_position, facing):
		return
	if by_player():
		for enemy in game.enemies.duplicate():
			if is_instance_valid(enemy) and enemy.alive and not hit.has(enemy.get_instance_id()):
				_try(enemy, cap, Hitbox.enemy_body(enemy))
	elif not hit.has(game.player.get_instance_id()) and not game.is_safe():
		_try(game.player, cap, Hitbox.player_body(game.player))

func _try(target, cap: Array, body: Array) -> void:
	if not Hitbox.touches(cap, body) or not game.clear_line(attacker.global_position, target.global_position):
		return
	hit[target.get_instance_id()] = true
	var point: Vector3 = Geometry3D.get_closest_point_to_segment(target.global_position + Vector3(0, 1.0, 0), cap[0], cap[1])
	if on_touch.is_valid():
		on_touch.call(target, point, facing)

## The capsule [grip, tip, radius] at `t` seconds of the swing.
func capsule_at(t: float) -> Array:
	var player: AnimationPlayer = attacker.animator
	var sk: Skeleton3D = Visuals.skeleton(attacker.visual) if attacker.visual else null
	if player == null or sk == null or not player.has_animation(anim):
		var chest: Vector3 = attacker.global_position + Vector3(0, 1.1, 0)
		return [chest, chest + facing.normalized() * float(weapon.get("range", weapon.get("reach", 1.5))), 0.14]
	var view: Transform3D = Hitbox.facing_view(attacker, attacker.visual, sk, facing)
	var keep: Array = Hitbox.save_pose(sk)
	Hitbox.pose_at(player, sk, anim, t / duration * player.get_animation(anim).length)
	var cap: Array
	if by_player():
		cap = Hitbox.player_weapon(attacker, item, weapon, Hitbox.extras(CharacterSheet.base_stats(item), weapon), sk, view)
	else:
		cap = Hitbox.monster_claw(attacker, sk, view)
	Hitbox.load_pose(sk, keep)
	return cap
