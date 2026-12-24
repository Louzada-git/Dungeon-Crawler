extends RefCounted
class_name MonsterMoves
## Which blow a monster uses: how far its claw really gets with each one
## (measured on the blow itself), the distance now and what the adventurer does.

const MARGIN := 0.12
static var _reach: Dictionary = {}

## Farthest distance between centres at which the blow still touches a body
## standing in front, without the step forward. Measured once per type and
## animation, by letting the blow go through the air.
static func reach(enemy, anim: String) -> float:
	var key: String = enemy.kind + ":" + anim
	if _reach.has(key):
		return _reach[key]
	var caps: Array = []
	var trial = enemy.make_sweep(anim)
	trial.on_sweep = func(list: Array): caps.append_array(list)
	trial.finish()
	var far: float = 0.6
	var way: Vector3 = enemy.committed.normalized()
	for cap in caps:
		var d: float = 4.5
		while d > far:
			var at: Vector3 = enemy.global_position + way * d
			if Hitbox.touches(cap, [at + Vector3(0, Hitbox.PLAYER_RADIUS, 0), at + Vector3(0, Hitbox.PLAYER_HEIGHT - Hitbox.PLAYER_RADIUS, 0), Hitbox.PLAYER_RADIUS]):
				far = d
				break
			d -= 0.05
	_reach[key] = far
	return far

## Distance at which a blow may start: the reach of its first claw plus the step.
static func start_at(enemy, blow: Dictionary) -> float:
	if blow.has("ate"):
		return float(blow["ate"])
	var first: Dictionary = blow["passos"][0]
	if str(first.get("acao", "golpe")) != "golpe":
		return enemy.reach
	return reach(enemy, MonsterAnims.own(enemy.animator, str(first.get("animacao", "attack")), float(enemy.stats.get("scale", 1.0)))) + float(first.get("passo", 0.0)) * 0.9 - MARGIN

## Longest distance at which any of the blows for close fighting may start.
static func closest(enemy) -> float:
	var out: float = 0.0
	for blow in enemy.blows.values():
		if str(blow.get("tipo", "")) == "curto":
			out = maxf(out, start_at(enemy, blow))
	return out if out > 0.0 else 1.6

static func pick(enemy, player, distance: float) -> Dictionary:
	var list: Array = enemy.blows.values()
	var weights: Array = []
	var total: float = 0.0
	var guarding: bool = player.can_block()
	var open: bool = player.attack_timer > 0.0 or player.cooldown > 0.25
	var away: Vector3 = player.global_position - enemy.global_position
	away.y = 0
	var leaving: bool = player.motion_velocity.dot(away.normalized()) > 1.5
	for blow in list:
		var w: float = float(blow.get("peso", 1.0))
		var from: float = float(blow.get("de", 0.0))
		var to: float = start_at(enemy, blow)
		if distance < from or (blow.get("preso", null) == false and player.held_time > 0.0):
			w = 0.0
		elif distance > to:
			w /= 1.0 + 3.0 * (distance - to)
		match str(blow.get("tipo", "")):
			"forte":
				w *= 2.4 if guarding else (0.6 if leaving else 1.0)
			"curto":
				w *= 1.7 if open else 1.0
			"avanco":
				w *= 2.2 if leaving else 1.0
		if str(blow["id"]) == enemy.last_blow:
			w *= 0.45
		weights.append(w)
		total += w
	if total <= 0.0:
		return {}
	var n: float = randf() * total
	var chosen: Dictionary = {}
	for i in list.size():
		if weights[i] <= 0.0:
			continue
		chosen = list[i]
		n -= weights[i]
		if n <= 0.0:
			break
	return chosen
