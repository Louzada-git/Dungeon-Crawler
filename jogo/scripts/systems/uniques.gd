extends RefCounted
class_name Uniques
## The weapons the guards leave the first time they fall ("unico" of the item in
## itens.json). Combat calls before_hit and after_hit for each blow that lands;
## DungeonGame calls on_kill.
##   ferida: more damage on who is bleeding       tremor: every Nth blow shakes the ground
##   sela: skeletons stay down   vida: health per kill   ceifa: the cut leaps to two others
##   queima: sets on fire        brasa: who dies burning bursts

static var _blows: int = 0

static func of(item: String) -> Dictionary:
	return Items.info(item).get("unico", {})

static func before_hit(enemy, weapon: Dictionary, amount: float) -> float:
	var effect: Dictionary = weapon.get("unico", {})
	if effect.has("ferida") and enemy.bleed_time > 0.0:
		amount *= 1.0 + float(effect["ferida"])
	return amount

static func after_hit(game: DungeonGame, enemy, weapon: Dictionary, dealt: float) -> void:
	var effect: Dictionary = weapon.get("unico", {})
	if effect.is_empty() or dealt <= 0.0:
		return
	var at: Vector3 = enemy.global_position
	if effect.has("queima") and enemy.alive:
		enemy.apply_burn(float(effect["queima"]), 3.5)
	if effect.has("tremor"):
		_blows += 1
		if _blows >= int(effect["tremor"]):
			_blows = 0
			Vfx.dust_ring(game, at, 2.6)
			game.camera_impact(0.16)
			game.sound.play_at("estouro", at, 0.7)
			for other in game.enemies.duplicate():
				if other != enemy and other.alive and other.global_position.distance_to(at) < 2.9:
					other.receive_damage(dealt * 0.5, other.global_position - at, {"stagger": 1.0, "knockback": 6.0, "crush": true, "eco": true})
	if effect.has("ceifa"):
		var near: Array = game.enemies.filter(func(e): return e != enemy and e.alive and not e.down and e.global_position.distance_to(at) < 5.0 and game.clear_line(at, e.global_position))
		near.sort_custom(func(a, b): return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
		for other in near.slice(0, 2):
			Vfx.bolt(game, Vfx.body_point(enemy), Vfx.body_point(other))
			other.receive_damage(dealt * float(effect["ceifa"]), other.global_position - at, {"stagger": 0.3, "eco": true})

static func on_kill(game: DungeonGame, enemy) -> void:
	var effect: Dictionary = of(game.inventory.equipped)
	if effect.is_empty():
		return
	if effect.has("vida") and game.player.health > 0.0:
		game.player.health = minf(game.player.max_health, game.player.health + float(effect["vida"]))
	if effect.has("brasa") and enemy.was_burning:
		Danger.burst(game, enemy.global_position, 2.3, float(effect["brasa"]), false)
