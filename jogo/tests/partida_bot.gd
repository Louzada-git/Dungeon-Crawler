extends SceneTree
# Whole runs without anyone at the keys: the bot walks every room of every
# floor, fights what comes, opens the chests, uses what it finds, takes a relic
# and goes down until the furnace. It looks for what blocks a run: doors that
# never open, places where one gets stuck, monsters out of the map, errors.
#   godot --headless --fixed-fps 60 --path . -s res://tests/partida_bot.gd -- --seed=5 [--ate=9]
# It does not measure difficulty (bot_sim does): when it would die it gets up.
const Fighter := preload("res://tests/bot_sim.gd")
var game: DungeonGame
var p: DungeonPlayer
var last_floor: int = 9
var clock: float = 0.0
var falls: int = 0
var problems: Array = []
var seen: Dictionary = {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ate="):
			last_floor = int(a.substr(6))
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://partida.json"
	game.knowledge_path = "user://partida_c.json"
	game.settings_path = "user://partida.cfg"
	root.add_child(game)
	run()

func steer(d: Vector3) -> void:
	p.test_direction = Vector2((d.x - d.z) * 0.5, (d.x + d.z) * 0.5)

func equip(n: int) -> void:
	var g: Array = Fighter.GEAR[Regions.index_for(n)]
	game.inventory.capacity = 200
	game.inventory.comfort = 190
	for id in [g[0], g[1]]:
		if game.inventory.count(id) == 0:
			game.inventory.add(id)
	game.inventory.equip(g[0])
	game.inventory.wear(g[1])
	for b in CharacterSheet.path_of(g[0]):
		game.sheet.xp[b] = maxf(float(game.sheet.xp.get(b, 0.0)), g[2] / 3.0)

func run() -> void:
	for i in 5:
		await physics_frame
	p = game.player
	game.sheet.reset({"forca": 7, "vigor": 7, "agilidade": 5, "destreza": 6})
	game.apply_attributes(true)
	while game.current_floor <= last_floor:
		var n: int = game.current_floor
		equip(n)
		clock = 0.0
		falls = 0
		await walk_floor(n)
		var left: Array = game.enemies.filter(func(e): return e.alive and not e.summoned)
		for e in left:
			if not game.layout.is_floor(game.layout.to_cell(e.position)):
				problems.append("%dº: %s fora do mapa em %s" % [n, e.kind, e.position])
		print("ANDAR %d  %4.0f s  mortos %d  vivos %d %s  quedas %d  relíquias %d  vida %.0f" % [n, clock, game.kills, left.size(), left.map(func(e): return e.kind), falls, game.relics.owned.size(), p.health])
		if n == last_floor:
			break
		if not await go_to(stairs(), 200.0, 1.4):
			problems.append("%dº: não chegou na descida" % n)
			p.position = stairs()
			await physics_frame
		var before: int = game.current_floor
		game.interact()
		for i in 4:
			await physics_frame
		if game.current_floor == before:
			problems.append("%dº: a descida não abriu (%s)" % [n, game.interaction_text()])
			game.change_floor(n + 1, true)
			await physics_frame
	for x in problems:
		print("PROBLEMA " + x)
	print("PARTIDA semente %d: %d problemas" % [game.labyrinth_seed, problems.size()])
	quit(0 if problems.is_empty() else 1)

func stairs() -> Vector3:
	var cell: Vector2i = game.stairs_down_cell()
	return game.layout.to_world(cell)

func walk_floor(n: int) -> void:
	var rooms: Array = game.layout.rooms.duplicate()
	var boss_room: Dictionary = {}
	var order: Array = []
	for r in rooms:
		if r["type"] == "chefe":
			boss_room = r
		else:
			order.append(r)
	order.append(boss_room)
	for r in order:
		var goal: Vector3 = open_cell(r["rect"])
		if not await go_to(goal, 120.0, 1.2):
			problems.append("%dº: preso a caminho da sala %s (%s) em %s indo para %s, trancado=%s" % [n, r["id"], r["type"], p.position, goal, game.encounters.locked()])
			p.position = goal
			await physics_frame
		await clear_room(r["rect"])
		for c in game.containers.duplicate():
			if r["rect"].has_point(game.layout.to_cell(ContainerSystem.position_of(c))) and not seen.has(str(n) + c["id"]):
				seen[str(n) + c["id"]] = true
				if not await go_to(ContainerSystem.position_of(c), 25.0, 1.9):
					problems.append("%dº: não alcançou o recipiente %s em %s (parado em %s)" % [n, c["id"], ContainerSystem.position_of(c), p.position])
					continue
				var what: Dictionary = game.interaction()
				if str(what.get("action", "")) in ["abrir", "mimico", "arrombar", "sem_gazua"]:
					game.interact()
					game.ui.close_all()
				await clear_room(r["rect"])
	# The relic of the guard, and what else can be used on the way.
	for f in game.layout.world.get("features", []):
		var at: Vector3 = game.layout.to_world(DungeonLayout.cell(f["cell"]))
		if not await go_to(at, 150.0, 2.0):
			problems.append("%dº: não alcançou %s em %s (parado em %s)" % [n, f["type"], at, p.position])
			continue
		if str(game.interaction().get("action", "")) == "usar":
			game.interact()
			await physics_frame
			game.ui.close_all()
			if f["type"] == "relicario" and not Features.take(game, Features.find(game, "relicario"), game.relics.offer(1, n)[0], 0):
				problems.append("%dº: o relicário não entregou" % n)
			paused = false
	if game.boss_alive():
		problems.append("%dº: o guarda continua vivo" % n)
		game.boss().receive_damage(99999, Vector3.RIGHT, {"crush": true})
		await physics_frame

func open_cell(r: Rect2i) -> Vector3:
	var best: Vector2i = r.get_center()
	var far: float = 99.0
	for x in range(r.position.x + 1, r.end.x - 1):
		for y in range(r.position.y + 1, r.end.y - 1):
			var c := Vector2i(x, y)
			if game.layout.is_floor(c) and not game.layout.pathfinder.is_point_solid(c) and game.layout.liquid_at(game.layout.to_world(c)) != "lava" and Vector2(c - r.get_center()).length() < far:
				far = Vector2(c - r.get_center()).length()
				best = c
	return game.layout.to_world(best)

func foe() -> DungeonEnemy:
	var best: DungeonEnemy = null
	for e in game.enemies:
		if e.alive and not e.disguised and (e.aggro or e.boss and e.position.distance_to(p.position) < 6.0 or e.down) and e.position.distance_to(p.position) < 12.0:
			if best == null or e.position.distance_to(p.position) < best.position.distance_to(p.position):
				best = e
	return best

func clear_room(_rect: Rect2i) -> void:
	var start: float = clock
	var quiet: float = 0.0
	while clock - start < 150.0:
		var e := foe()
		if e == null and not game.encounters.locked():
			quiet += 1.0 / 60.0
			if quiet > 0.6:
				return
		else:
			quiet = 0.0
		await step(e, Vector3.ZERO)
	problems.append("%dº: luta sem fim em %s: %s trancado=%s sobra=%s" % [game.current_floor, p.position.round(), game.enemies.filter(func(x): return x.alive and x.aggro).map(func(x): return "%s %s v%.0f" % [x.kind, x.position.round(), x.health]), game.encounters.locked(), game.encounters._foes.filter(func(x): return is_instance_valid(x) and x.alive).map(func(x): return "%s %s y%.1f aggro=%s down=%s disf=%s sala=%s" % [x.kind, x.position.round(), x.position.y, x.aggro, x.down, x.disguised, game.encounters.closed])])
	for x in game.enemies:
		if x.alive and x.aggro:
			x.receive_damage(99999, Vector3.RIGHT, {"crush": true})
	await physics_frame

## One frame: fight `target` if there is one, else walk along `way`.
func step(target: DungeonEnemy, way: Vector3) -> void:
	if target:
		fight(target)
	else:
		p.facing = way if way != Vector3.ZERO else p.facing
		steer(way)
	await physics_frame
	clock += 1.0 / 60.0
	p.food = 80
	if p.health < p.max_health * 0.30 or game.ended:
		falls += 1
		game.ended = false
		game.ui.hide_panels()
		paused = false
		p.bleeding = false
		p.burning = 0
		p.health = p.max_health

func fight(target: DungeonEnemy) -> void:
	var to: Vector3 = target.position - p.position
	to.y = 0
	var gap: float = to.length()
	var sees: bool = game.clear_line(p.position, target.position)
	p.facing = to.normalized()
	if gap > 1.5 + float(target.stats.get("radius", 0.4)) * 0.6 or not sees:
		steer(along(target.position))
	else:
		steer(Vector3.ZERO)
	if gap < 2.1 + float(target.stats.get("radius", 0.4)) * 0.5 and Fighter.ready(p) and p.stamina > 20 and sees:
		p.test_aim = to.normalized()
		p.request_attack()

func along(goal: Vector3) -> Vector3:
	var path: Array[Vector2i] = game.layout.route(p.position, goal)
	var next: Vector3 = goal
	if path.size() > 1:
		next = game.layout.to_world(path[1])
		if path.size() > 2 and next.distance_to(p.position) < 0.5:
			next = game.layout.to_world(path[2])
	var d: Vector3 = next - p.position
	d.y = 0
	return d.normalized()

## Beside something solid: the free cell next to it closest to the bot.
func beside(at: Vector3) -> Vector3:
	var cell: Vector2i = game.layout.to_cell(at)
	if not game.layout.pathfinder.is_point_solid(cell):
		return at
	var best: Vector3 = at
	var far: int = 9999
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if game.layout.is_floor(cell + d) and not game.layout.pathfinder.is_point_solid(cell + d):
			var way: Array[Vector2i] = game.layout.route(p.position, game.layout.to_world(cell + d))
			if way.size() < far and (way.size() > 0):
				far = way.size()
				best = game.layout.to_world(cell + d)
	return best

func go_to(goal: Vector3, limit: float, near: float) -> bool:
	var solid: Vector3 = beside(goal)
	if solid != goal:
		goal = solid
		near = 0.3
	var start: float = clock
	var mark: Vector3 = p.position
	var still: float = 0.0
	while clock - start < limit:
		var gap: Vector3 = goal - p.position
		gap.y = 0
		if gap.length() < near:
			steer(Vector3.ZERO)
			return true
		var e := foe()
		await step(e, along(goal))
		if e == null:
			still += 1.0 / 60.0
			if p.position.distance_to(mark) > 0.6:
				mark = p.position
				still = 0.0
			if still > 6.0:
				print("   parado em %s rumo a %s: perto %s | caminho %s" % [p.position, goal, game.enemies.filter(func(x): return x.alive and x.position.distance_to(p.position) < 3.0).map(func(x): return "%s %s disf=%s" % [x.kind, x.position, x.disguised]), game.layout.route(p.position, goal).slice(0, 3)])
				print("      v %s mv %s dir %s | ataque %.2f preso %.2f dor %.2f rolagem %.2f golpe %s pausa %s mirando %s agachado %s fôlego %.0f peso %.1f | %s" % [p.velocity, p.motion_velocity, p.test_direction, p.attack_timer, p.held_time, p.hurt_timer, p.dodge_timer, p.swing != null, paused, p.aiming, p.sneaking, p.stamina, game.inventory.weight(), range(p.get_slide_collision_count()).map(func(i): return [p.get_slide_collision(i).get_collider(), p.get_slide_collision(i).get_collider().global_position, p.get_slide_collision(i).get_normal()])])
				return false
		else:
			still = 0.0
	return false
