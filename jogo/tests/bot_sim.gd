extends SceneTree
# A simple fighter against every monster and guard, to see the balance: time to
# win, life lost and how often it dies. It dodges some blows and leaves circles.
#   godot --headless --fixed-fps 60 --path . -s res://tests/bot_sim.gd -- --seed=5 [--lutas=6]

## What an adventurer usually carries by region: weapon, armor, practice.
const GEAR := [["sword", "gibao", 250.0], ["espada_larga", "couro_fervido", 1100.0], ["espadao", "camisa_malha", 2600.0]]
var fights: int = 6
var game: DungeonGame
var p: DungeonPlayer

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lutas="):
			fights = int(a.substr(8))
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://bot.json"
	game.knowledge_path = "user://bot_c.json"
	game.settings_path = "user://bot.cfg"
	root.add_child(game)
	run()

func run() -> void:
	seed(12)
	for i in 5:
		await physics_frame
	p = game.player
	for n in range(1, 10):
		game.change_floor(n, true)
		for i in 3:
			await physics_frame
		equip(n)
		var center: Vector3 = game.layout.to_world(DungeonLayout.cell(Features.find(game, "relicario")["cell"]))
		var kinds: Array = Regions.monsters(n).keys() if Regions.step(n) == 2 else []
		if Regions.step(n) == 2:
			kinds.append(game.region()["elite"])
			kinds.append("mimico")
		for e in game.enemies:
			e.receive_damage(99999, Vector3.RIGHT, {"crush": true})
			e.receive_damage(99999, Vector3.RIGHT)
		for t in get_nodes_in_group("armadilhas"):
			t.queue_free()
		Features.find(game, "relicario")["body"].queue_free()
		await physics_frame
		game.marks["relicario"] = true
		kinds.append(Regions.guard(n))
		for kind in kinds:
			var wins: int = 0
			var time: float = 0.0
			var lost: float = 0.0
			var tries: int = fights if EnemyTypes.info(kind).get("boss", false) else mini(4, fights)
			for k in tries:
				var r: Array = await fight(kind, n, center)
				wins += int(r[0])
				time += r[1]
				lost += r[2]
			print("%dº  %-15s vitórias %d/%d   %5.1f s   vida perdida %3d%%" % [n, kind, wins, tries, time / tries, roundi(100 * lost / tries)])
	quit()

func equip(n: int) -> void:
	var g: Array = GEAR[Regions.index_for(n)]
	game.sheet.reset({"forca": 7, "vigor": 7, "agilidade": 5, "destreza": 6})
	for b in CharacterSheet.path_of(g[0]):
		game.sheet.xp[b] = g[2] * (0.6 + 0.4 * Regions.step(n)) / 3.0
	game.inventory.capacity = 90
	game.inventory.comfort = 80
	for id in [g[0], g[1]]:
		if game.inventory.count(id) == 0:
			game.inventory.add(id)
	game.inventory.equip(g[0])
	game.inventory.wear(g[1])
	game.relics.restore([])
	for id in game.relics.offer(n - 1, 40 + n):
		if id != "ultimo":
			game.relics.add(id)
	game.apply_attributes(true)

func fight(kind: String, level: int, center: Vector3) -> Array:
	for group in ["projeteis", "perigos"]:
		for x in get_nodes_in_group(group):
			x.queue_free()
	for e in game.enemies.duplicate():
		if e.summoned:
			game.enemies.erase(e)
			e.queue_free()
	p.position = center + Vector3(-2.5, 0, 1)
	p.reset_transients()
	p.health = p.max_health
	p.stamina = p.max_stamina
	p.bleeding = false
	p.burning = 0
	p.food = 80
	game.ended = false
	var foe: DungeonEnemy = game.spawn_enemy(kind, center + Vector3(2.5, 0, 1), level)
	if foe.disguised:
		foe.reveal()
	foe.aggro = true
	foe.last_seen = p.position
	foe.memory = 5
	var time: float = 0.0
	var careful: bool = true
	var last_windup: float = 0.0
	var bandages: int = 2
	while time < 120.0:
		await physics_frame
		if bandages > 0 and p.health < p.max_health * 0.4 and foe.position.distance_to(p.position) > 2.0:
			bandages -= 1
			p.health += 18.0 * game.sheet.heal_mult()
		time += 1.0 / 60.0
		if OS.get_environment("BOT_LOG") == kind and fmod(time, 2.0) < 0.017:
			print("   %.0fs p%s v%.0f f%.0f cd%.1f | %s v%.0f w%.1f %s ch%.1f cd%.1f d%.1f ver%s" % [time, p.position.round(), p.health, p.stamina, p.cooldown, foe.position.round(), foe.health, foe.windup, foe.move, foe.chase, foe.cooldown, foe.position.distance_to(p.position), game.clear_line(foe.position, p.position)])
		if p.health <= 15.0 or game.ended:
			# A death opens the ending screen, which pauses the game.
			game.ended = false
			game.ui.hide_panels()
			paused = false
			p.test_direction = Vector2.ZERO
			return [false, time, 1.0]
		var target: DungeonEnemy = null
		for e in game.enemies:
			if e.alive and e.summoned and (target == null or e.position.distance_to(p.position) < target.position.distance_to(p.position)):
				target = e
		if target == null:
			break
		if not foe.alive and foe.boss:
			break
		act(target)
	p.test_direction = Vector2.ZERO
	return [time < 120.0, time, 1.0 - p.health / p.max_health]

func act(target: DungeonEnemy) -> void:
	var to: Vector3 = target.position - p.position
	to.y = 0
	var gap: float = to.length()
	var way: Vector3 = to.normalized()
	p.facing = way
	var want: Vector3 = way if gap > 1.45 + float(target.stats.get("radius", 0.4)) * 0.6 else Vector3.ZERO
	var threat: bool = target.windup > 0 and target.windup < 0.2 and gap < 3.6 and target.ia != "bomba"
	for x in get_nodes_in_group("perigos"):
		var away: Vector3 = p.position - x.global_position
		away.y = 0
		if x is Danger and away.length() < x.radius + 0.4:
			want = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
		elif x is Danger.Fire and away.length() < 1.3:
			want = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
		elif x is EnemyShot.Wave and absf(away.length() - x.radius) < 0.9 and away.length() > x.radius:
			threat = true
			way = away.normalized() * -1.0
	for x in get_nodes_in_group("projeteis"):
		if x is EnemyShot and x.global_position.distance_to(p.position) < 1.7:
			threat = true
	if threat and randf() < 0.13:
		want = way.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
		steer(want)
		p.dodge()
		return
	steer(want)
	if gap < 2.0 + float(target.stats.get("radius", 0.4)) * 0.5 and ready(p) and p.stamina > 22 and (target.windup <= 0 or target.windup > 0.45):
		p.test_aim = to.normalized()
		p.request_attack()

## A new sequence, or the seam of the one under way: the bot clicks in time.
static func ready(who: DungeonPlayer) -> bool:
	return who.cooldown <= 0 or who.link_open()

## The isometric axes for a direction on the ground.
func steer(d: Vector3) -> void:
	p.test_direction = Vector2((d.x - d.z) * 0.5, (d.x + d.z) * 0.5)
