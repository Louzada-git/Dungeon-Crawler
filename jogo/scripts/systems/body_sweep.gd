extends RefCounted
class_name BodySweep
## A blow made with the body itself: claws of the creatures, the left hand, both
## fists, a tongue, a leap, a rush. The same rule and calls as Swing: the
## capsules of the piece that strikes are asked every tick, the way they made
## since the last one is swept, and the adventurer is hit when one of them
## touches the body, once.

const STEP := 0.10

var game: DungeonGame
var attacker
## func(t: float) -> Array of [a, b, radius] in the world, at `t` seconds.
var shape: Callable
var span := Vector2(0.0, INF)
var elapsed: float = 0.0
var on_touch: Callable
var on_sweep: Callable
var hit: Dictionary = {}
var _last: Array = []
var _over: bool = false

static func of(enemy, shape_at: Callable, stretch: Vector2 = Vector2(0.0, INF)) -> BodySweep:
	var s := BodySweep.new()
	s.game = enemy.game
	s.attacker = enemy
	s.shape = shape_at
	s.span = stretch
	return s

## Does a capsule touch the adventurer? (The body is one capsule or a list.)
static func reaches(cap: Array, player) -> bool:
	var body: Array = Hitbox.player_body(player)
	for part in (body if body[0] is Array else [body]):
		if Hitbox.touches(cap, part):
			return true
	return false

func active() -> bool:
	return not _over and elapsed >= span.x and elapsed <= span.y

func over() -> bool:
	return _over

func cancel() -> void:
	_over = true

func tick(delta: float) -> void:
	if _over:
		return
	elapsed += delta
	if elapsed >= span.x:
		_sweep(shape.call(clampf(elapsed, span.x, span.y)))
	if elapsed > span.y:
		_over = true

func finish() -> void:
	while not _over and span.y != INF:
		tick(1.0 / 60.0)

func _sweep(now: Array) -> void:
	if _last.size() != now.size():
		_last = now
	var far: float = 0.0
	for i in now.size():
		far = maxf(far, maxf((_last[i][0] as Vector3).distance_to(now[i][0]), (_last[i][1] as Vector3).distance_to(now[i][1])))
	var steps: int = clampi(ceili(far / STEP), 1, 24)
	var swept: Array = []
	for k in range(1, steps + 1):
		for i in now.size():
			var f: float = float(k) / steps
			var cap: Array = [(_last[i][0] as Vector3).lerp(now[i][0], f), (_last[i][1] as Vector3).lerp(now[i][1], f), now[i][2]]
			swept.append(cap)
			_touch(cap)
	_last = now
	if on_sweep.is_valid():
		on_sweep.call(swept)

func _touch(cap: Array) -> void:
	var player = game.player
	if _over or hit.has(player.get_instance_id()) or game.is_safe() or not reaches(cap, player):
		return
	if not game.clear_line(attacker.global_position, player.global_position):
		return
	hit[player.get_instance_id()] = true
	var point: Vector3 = Geometry3D.get_closest_point_to_segment(player.global_position + Vector3(0, 1.0, 0), cap[0], cap[1])
	var way: Vector3 = player.global_position - attacker.global_position
	way.y = 0
	if on_touch.is_valid():
		on_touch.call(player, point, way.normalized() if way.length() > 0.05 else attacker.committed)
