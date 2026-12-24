extends RefCounted
class_name BossMoves
## What the guards do beyond striking with the weapon. Each guard goes through
## its "sequencia" (and "furia" below half health) of blows, whose steps may be
## one of these ("acao" in inimigos.json): a warning (begin) and an effect
## (strike). The rush itself is in DungeonEnemy.charge.

const FAR := ["leque", "onda", "chuva", "invocar", "investida", "sumir"]
const WINDUP := {"investida": 0.85, "leque": 0.75, "onda": 0.95, "chuva": 0.8, "invocar": 1.0, "sumir": 0.5}

## Actions the guard of the adventurer does not hold (their warning is red).
const UNBLOCKABLE := ["onda", "chuva"]

static func windup(move: String, common: float) -> float:
	return float(WINDUP.get(move, common))

static func begin(boss: DungeonEnemy, move: String) -> void:
	var game: DungeonGame = boss.game
	match move:
		"investida":
			game.sound.play_at("rugido", boss.global_position, 0.8)
		"sumir":
			Vfx.burst(game, "fumaca_morte", boss.global_position + Vector3(0, 1.0, 0), 1.8)
		"onda", "invocar":
			game.sound.play_at("rugido", boss.global_position, 0.9)

static func strike(boss: DungeonEnemy, move: String) -> void:
	var game: DungeonGame = boss.game
	var player = game.player
	var fury: bool = boss.enraged
	match move:
		"leque":
			var count: int = 7 if fury else 5
			for i in count:
				var turn: float = deg_to_rad(14.0) * (i - (count - 1) * 0.5)
				EnemyShot.fire(game, boss.global_position + Vector3(0, 1.2, 0) + boss.committed * 0.8, boss.committed.rotated(Vector3.UP, turn), str(boss.stats.get("tiro", "osso")), float(boss.stats.get("tiro_vel", 9.0)), float(boss.stats.get("tiro_dano", 14.0)) * boss.damage_scale)
		"onda":
			boss.send_wave()
			if fury:
				game.get_tree().create_timer(0.7, false, true).timeout.connect(boss.send_wave)
			Vfx.dust_ring(game, boss.global_position, 1.4)
			game.camera_impact(0.16)
		"chuva":
			var linger: float = 3.0 if str(boss.stats.get("tiro", "fogo")) != "osso" else 0.0
			for i in (9 if fury else 6):
				var spot: Vector3 = player.global_position if i == 0 else player.global_position + Vector3(randf_range(-4.5, 4.5), 0, randf_range(-4.5, 4.5))
				if game.layout.is_floor(game.layout.to_cell(spot)):
					Danger.place(game, spot, 1.35, 0.9 + 0.16 * i, float(boss.stats.get("damage", 25.0)) * 0.75 * boss.damage_scale, linger if i % 3 == 0 else 0.0)
		"invocar":
			var live: int = game.enemies.filter(func(e): return e.alive and e.summoned).size()
			for i in mini(int(boss.stats.get("invoca_n", 2)), 5 - live):
				var at: Vector3 = boss.global_position + Vector3(2.2, 0, 0).rotated(Vector3.UP, TAU * i / 3.0 + randf())
				var cell: Vector2i = game.layout.to_cell(at)
				if not game.layout.is_floor(cell) or game.layout.pathfinder.is_point_solid(cell):
					cell = game.layout.to_cell(boss.global_position)
				var helper: DungeonEnemy = game.spawn_enemy(str(boss.stats.get("invoca", "ossada")), game.layout.to_world(cell), maxi(1, boss.level - 1))
				helper.rise()
		"sumir":
			# Out of the smoke behind the adventurer, already turning for the next blow.
			var behind: Vector3 = player.global_position - player.facing * 2.4
			var cell: Vector2i = game.layout.to_cell(behind)
			if game.layout.is_floor(cell) and not game.layout.pathfinder.is_point_solid(cell) and game.clear_line(player.global_position, behind):
				boss.global_position = Vector3(behind.x, boss.global_position.y, behind.z)
			Vfx.burst(game, "fumaca_morte", boss.global_position + Vector3(0, 1.0, 0), 1.8)
			game.sound.play_at("lamento", boss.global_position, 0.7)
