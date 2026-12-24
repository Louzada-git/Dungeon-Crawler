extends SceneTree
# Suite of the monsters' blows: each one hurts when the claw, the weapon or the
# body arrives (not before), only who is in its way, and there is time to leave.
#   godot --headless --path . -s res://tests/monstros_test.gd -- --seed=777 [--so=kind]

var checks: int = 0
var failures: Array[String] = []
var game: DungeonGame
var p: DungeonPlayer
var only: String = ""

func check(condition: bool, note: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + note)
	else:
		failures.append(note)
		print("TEST FAIL: " + note)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--so="):
			only = a.substr(5)
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://teste_monstros.json"
	game.knowledge_path = "user://teste_monstros_c.json"
	game.settings_path = "user://teste_monstros.cfg"
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

var center: Vector3

func run() -> void:
	seed(7)
	await frames(5)
	p = game.player
	game.change_floor(9, true)
	await frames(3)
	for e in game.enemies:
		e.receive_damage(99999, Vector3.RIGHT, {"crush": true})
		e.receive_damage(99999, Vector3.RIGHT)
	await frames(2)
	for t in get_nodes_in_group("armadilhas"):
		t.queue_free()
	Features.find(game, "relicario")["body"].queue_free()
	center = game.layout.to_world(DungeonLayout.cell(Features.find(game, "relicario")["cell"]))
	game.marks["relicario"] = true
	await frames(2)
	for kind in EnemyTypes.DATA:
		if only == "" or only == kind:
			await blows_of(kind)
	if only == "":
		await waves()
		await projectiles()
		await zones()
		await parry()
		await turns()
		await shield()
	for path in [game.save_path, game.knowledge_path, game.settings_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("RESULT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func clean() -> void:
	for group in ["projeteis", "perigos"]:
		for x in get_nodes_in_group(group):
			x.set_physics_process(false)
			x.queue_free()
	for e in game.enemies.duplicate():
		e.set_physics_process(false)
		e.collision_layer = 0
		e.queue_free()
	game.enemies.clear()
	game.ended = false
	p.reset_transients()
	p.max_health = 1000
	p.health = 1000
	p.stamina = p.max_stamina
	p.bleeding = false
	p.burning = 0
	p.impulse = Vector3.ZERO
	p.test_direction = Vector2.ZERO
	p.set_physics_process(false)

## A monster at the centre of the great room, the adventurer `gap` metres to its
## left, and the blow `id` begun.
func stage(kind: String, id: String, gap: float) -> DungeonEnemy:
	clean()
	p.position = center + Vector3(-gap, 0, 0)
	var e: DungeonEnemy = game.spawn_enemy(kind, center, 1)
	if e.disguised:
		e.reveal()
	e.born = 0
	e.aggro = true
	e.memory = 60
	e.visual.rotation.y = -PI / 2
	start(e, id)
	return e

func start(e: DungeonEnemy, id: String) -> void:
	e.last_seen = p.position
	if e.boss:
		e.stats = e.stats.duplicate()
		e.stats["sequencia"] = [id]
	else:
		e.plan = e.blows[id]
	e.cooldown = 0
	e._begin_attack(p)

## Runs until the blow is over. Returns the ticks when the adventurer was hurt:
## [seconds to the impact then (negative after it), step].
func follow(e: DungeonEnemy, each: Callable = Callable()) -> Array:
	var out: Array = []
	var health: float = p.health
	for i in 420:
		if each.is_valid():
			each.call(e)
		await physics_frame
		if p.health < health - 0.5:
			out.append([e.windup if e._after < 0.0 else -e._after, e.step_index])
			health = p.health
		p.burning = 0
		p.bleeding = false
		if e.blow.is_empty():
			break
	return out

func close(blow: Dictionary) -> bool:
	return str(blow["passos"][0].get("acao", "golpe")) == "golpe"

func blows_of(kind: String) -> void:
	var known: Dictionary = EnemyTypes.blows(kind)
	var short_ones: Array = known.values().filter(func(b): return str(b.get("tipo", "")) == "curto")
	check(known.size() >= 2 and not short_ones.is_empty(), "%s sabe %d golpes (%s)" % [kind, known.size(), ", ".join(known.keys())])
	for blow in known.values():
		var id: String = blow["id"]
		if close(blow):
			await claws(kind, blow)
		elif str(blow["passos"][0]["acao"]) in ["bote", "investida", "lingua"]:
			await bodies(kind, blow)
	# Stunned with the arm up: the blow does not come out.
	var e := stage(kind, short_ones[0]["id"], 1.3)
	await frames(12)
	var raised: bool = e.windup > 0
	e.boss = false
	e.firm = 0
	e.receive_damage(1.0, Vector3.RIGHT, {"stagger": 1.0})
	e.boss = EnemyTypes.info(kind).get("boss", false)
	var health: float = p.health
	await frames(45)
	check(raised and p.health == health and e.blow.is_empty() and not e.telegraph.visible, "%s: atordoar cancela o golpe" % kind)

func claws(kind: String, blow: Dictionary) -> void:
	var id: String = blow["id"]
	var note: String = "%s/%s" % [kind, id]
	var trial := stage(kind, id, 1.5)
	var far: float = MonsterMoves.start_at(trial, blow)
	trial.cancel_blow()
	# In front, at the distance where it starts: hurt, and only by the way down.
	var e := stage(kind, id, far - 0.1)
	var lights: bool = false
	var hits: Array = []
	var clean_until: bool = true
	var health: float = p.health
	for i in 420:
		await physics_frame
		lights = lights or e.telegraph.visible
		if p.health < health:
			hits.append(e.windup)
			if hits.size() == 1:
				clean_until = e.step_index > 0 or e._after >= 0.0 or e.windup <= e._strike_time + 0.02
			health = p.health
		# A slam ends in a wave that runs for a moment after it.
		if e.blow.is_empty() and get_nodes_in_group("perigos").is_empty():
			break
		if e.blow.is_empty():
			e.set_physics_process(false)
	check(not hits.is_empty() and clean_until and lights, "%s: avisa e fere na frente quando a garra chega (começa a %.2f m%s)" % [note, far, "" if clean_until and lights else "; antes da hora %s %s" % [hits, lights]])
	# Out of the way when it comes down: beside and behind.
	for spot in [["ao lado", Vector3(0.2, 0, 1.25)], ["atrás", Vector3(1.25, 0, 0)]]:
		e = stage(kind, id, minf(far - 0.1, 1.6))
		if e.slamming:
			# Beside a slam there is the wave: only the weapon is tried here.
			e.stats = e.stats.duplicate()
			e.stats["slam_radius"] = 0.36
		var moved: Array = [false]
		var hurt: Array = await follow(e, func(m):
			if m.windup > 0 and m.windup <= m._strike_time and m.step_index == 0:
				moved[0] = true
				p.position = m.position + spot[1] * maxf(1.0, float(m.stats["scale"]) * 0.95)
			elif m.step_index > 0:
				p.position = m.position + Vector3(0, 0, 6))
		check(moved[0] and hurt.is_empty(), "%s: não fere quem está %s" % [note, spot[0]])
	# Rolling when it flashes.
	e = stage(kind, id, minf(far - 0.1, 1.9))
	p.set_physics_process(true)
	var rolled: Array = [false]
	var hurt: Array = await follow(e, func(m):
		if not rolled[0] and m.windup > 0 and m.windup <= m._strike_time + 0.06:
			rolled[0] = true
			p.dodge_lock = 0
			steer(Vector3(-0.4, 0, 1))
			p.dodge())
	hurt = hurt.filter(func(h): return h[1] == 0)
	check(rolled[0] and hurt.is_empty(), "%s: rolar no clarão escapa %s" % [note, hurt if not hurt.is_empty() else ""])
	# Walking back from the start: simple blows do not catch it.
	if str(blow.get("tipo", "")) == "curto":
		e = stage(kind, id, far - 0.1)
		p.set_physics_process(true)
		steer(Vector3.LEFT)
		hurt = await follow(e)
		check(hurt.is_empty(), "%s: recuar andando escapa" % note)

func bodies(kind: String, blow: Dictionary) -> void:
	var id: String = blow["id"]
	var note: String = "%s/%s" % [kind, id]
	var gap: float = clampf(float(blow.get("ate", 4.0)) - 0.4, 1.8, 4.0)
	var e := stage(kind, id, gap)
	var touched: Array = []
	var health: float = p.health
	for i in 300:
		await physics_frame
		if p.health < health and touched.is_empty():
			var caps: Array = e.body_capsules(DungeonEnemy.RUSH_SKIN + 0.3) if e.creature == null else e.creature.strike_capsules()
			var nearest: float = INF
			var body: Array = Hitbox.player_body(p)
			if body[0] is Array:
				body = body[0]
			for cap in caps:
				nearest = minf(nearest, Hitbox.segment_distance(cap[0], cap[1], body[0], body[1]) - cap[2] - body[2])
			touched.append(nearest)
		if e.blow.is_empty():
			break
	check(not touched.is_empty() and touched[0] < 0.35, "%s: o corpo fere quando encosta (folga %.2f m)" % [note, touched[0] if not touched.is_empty() else 9.0])
	e = stage(kind, id, gap)
	var hurt: Array = await follow(e, func(m):
		if m.windup > 0 and m.windup <= 0.12 or m._after >= 0.0 or m.rush_time > 0 or m._lash > 0.0:
			p.position = center + Vector3(-gap, 0, 1.5 if float(m.stats["scale"]) < 1.3 else 1.9))
	check(hurt.is_empty(), "%s: um passo para o lado e ele passa" % note)

func steer(d: Vector3) -> void:
	p.test_direction = Vector2((d.x - d.z) * 0.5, (d.x + d.z) * 0.5)

func waves() -> void:
	# The slam: at arm's length the weapon itself; farther, only the wave it lets go.
	var boss := stage("chefe", "pancada", MonsterMoves.start_at(stage("chefe", "pancada", 2.0), EnemyTypes.blows("chefe")["pancada"]) + 0.9)
	var hurt: Array = await follow(boss)
	var early: bool = not hurt.is_empty() and hurt[0][0] >= 0.0
	for i in 40:
		await physics_frame
	check(not early and p.health < 1000, "Longe da arma, a pancada só fere quando a onda chega")
	clean()
	p.position = center + Vector3(-3.0, 0, 0)
	var wave = EnemyShot.Wave.send(game, center, 20.0, Color.WHITE, 6.0, 6.5)
	var at: float = -1.0
	for i in 90:
		await physics_frame
		if p.health < 1000 and at < 0.0:
			at = wave.radius
	check(absf(at - 2.65) < 0.2, "A onda só fere quando a frente encosta (raio %.2f, você a 3 m)" % at)
	clean()
	p.position = center + Vector3(-3.0, 0, 0)
	wave = EnemyShot.Wave.send(game, center, 20.0, Color.WHITE, 6.0, 6.5)
	while is_instance_valid(wave) and wave.radius < 2.0:
		await physics_frame
	p.position = center + Vector3(-1.0, 0, 0)
	await frames(60)
	check(p.health == 1000, "Quem está onde a onda já passou não apanha")
	clean()
	p.position = center + Vector3(-3.0, 0, 0)
	p.set_physics_process(true)
	wave = EnemyShot.Wave.send(game, center, 20.0, Color.WHITE, 6.0, 6.5)
	while is_instance_valid(wave) and wave.radius < 2.3:
		await physics_frame
	steer(Vector3.RIGHT)
	p.dodge()
	await frames(50)
	check(p.health == 1000, "Rolar por dentro da onda escapa")
	clean()
	p.position = center + Vector3(-3.0, 0, 0)
	EnemyShot.Wave.send(game, center, 20.0, Color.WHITE, 2.4, 6.5)
	await frames(60)
	check(p.health == 1000, "A onda não passa do alcance dela")

func projectiles() -> void:
	for side in [0.0, 0.62]:
		clean()
		p.position = center + Vector3(-3.0, 0, side)
		EnemyShot.fire(game, center + Vector3(0, 1.2, 0), Vector3.LEFT, "flecha", 13.0, 10.0)
		await frames(60)
		check((p.health < 1000) == (side == 0.0), "Flecha %s" % ("acerta o corpo" if side == 0.0 else "passa ao lado do corpo sem ferir"))
	clean()
	p.position = center + Vector3(-3.0, 0, 0)
	EnemyShot.fire(game, center + Vector3(0, 2.6, 0), Vector3.LEFT, "flecha", 13.0, 10.0)
	await frames(60)
	check(p.health == 1000, "Flecha por cima da cabeça não fere")

func zones() -> void:
	for gap in [1.4, 1.65]:
		clean()
		p.position = center + Vector3(-gap, 0, 0)
		Danger.place(game, center, 1.5, 0.2, 20.0)
		await frames(30)
		check((p.health < 1000) == (gap < 1.5), "Círculo de 1,5 m: quem está a %.2f m %s" % [gap, "apanha" if gap < 1.5 else "não"])

## The adventurer's perfect guard answers a blow with a stun (from inside
## receive_damage): the blow is lost and the monster open, even a guard.
func parry() -> void:
	for kind in ["corrompido", "cavaleiro", "chefe"]:
		var e := stage(kind, EnemyTypes.blows(kind).keys()[0], 1.4)
		e.firm = 5.0
		await frames(10)
		e._landing = true
		e.receive_damage(1.0, Vector3.RIGHT, {"stagger": 1.2})
		e._landing = false
		check(e.blow.is_empty() and e.stagger > 0.8 and e.guard_open > e.stagger, "%s aparado perde o golpe e fica aberto" % kind)

func turns() -> void:
	clean()
	p.position = center
	var pack: Array = []
	for i in 5:
		var e: DungeonEnemy = game.spawn_enemy("corrompido", center + Vector3(3, 0, 0).rotated(Vector3.UP, TAU * i / 5.0), 1)
		e.aggro = true
		e.memory = 60
		e.last_seen = p.position
		pack.append(e)
	var most: int = 0
	var struck: Dictionary = {}
	var closest: float = 9.0
	for i in 1200:
		await physics_frame
		p.invulnerable = 1
		var busy: int = 0
		for e in pack:
			if not e.blow.is_empty():
				busy += 1
				struck[e.enemy_id] = true
			for other in pack:
				if other != e:
					closest = minf(closest, e.position.distance_to(other.position))
		most = maxi(most, busy)
	check(most >= 1 and most <= Encounters.CLOSE, "Cinco em volta: no máximo %d batem ao mesmo tempo (visto %d)" % [Encounters.CLOSE, most])
	check(struck.size() == 5, "Todos têm a sua vez (%d de 5 em 20 s)" % struck.size())
	check(closest > 0.6, "Eles se espalham em volta (menor distância %.2f m)" % closest)

func shield() -> void:
	var e := stage("cavaleiro", "curto", 1.5)
	e.set_physics_process(false)
	e.cancel_blow()
	e.stagger = 0
	for shot in [["de frente", Vector3(-1, 1, 0), true], ["do lado do escudo", Vector3(-0.6, 1, 0.8), true], ["do lado da espada", Vector3(-0.35, 1, -0.95), false], ["pelas costas", Vector3(1, 1, 0), false]]:
		e.health = e.maximum_health
		e.stagger = 0
		e.firm = 9
		# The direction says "from the front" in all four: the touch decides.
		e.receive_damage(20.0, Vector3.RIGHT, {"ponto": e.global_position + shot[1] * 0.45})
		check((e.maximum_health - e.health < 10.0) == shot[2], "Escudo do cavaleiro: golpe %s %s" % [shot[0], "para nele" if shot[2] else "passa"])
	clean()
