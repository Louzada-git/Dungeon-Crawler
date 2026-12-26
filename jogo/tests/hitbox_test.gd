extends SceneTree
# Suite of the hitboxes: who a blade, a head, a point, a claw or an arrow
# touches, in which order, and who it does not.
#   godot --headless --path . -s res://tests/hitbox_test.gd -- --seed=777

const FAR := Vector3(400, 0, 400)
var checks: int = 0
var failures: Array[String] = []
var game: DungeonGame
var p: DungeonPlayer
## The middle of an open stretch of floor.
var at: Vector3
## What the last blow did: [enemy, moment, part, point, direction, damage].
var told: Array = []

func check(condition: bool, note: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + note)
	else:
		failures.append(note)
		print("TEST FAIL: " + note)

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://teste_hitbox.json"
	game.knowledge_path = "user://teste_hitbox_conhecimento.json"
	game.settings_path = "user://teste_hitbox.cfg"
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func run() -> void:
	await frames(5)
	p = game.player
	game.change_floor(2, true)  # no shelter: nobody is hurt in a safe room
	await frames(3)
	for e in game.enemies:
		e.set_physics_process(false)
		e.position = FAR
	p.set_physics_process(false)
	at = open_place()
	p.position = at
	await frames(2)
	shapes()
	touches()
	order()
	spin()
	heads()
	poles()
	low_bodies()
	await walls()
	frame_rates()
	monsters()
	await shots()
	await uniques()
	await crowd()
	for path in [game.save_path, game.knowledge_path, game.settings_path, SaveSystem.backup(game.save_path)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("RESULT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

## Floor all around (3 cells each way when there is), and no furniture.
func open_place() -> Vector3:
	for ring in [3, 2]:
		for c in game.layout.floors:
			var free: bool = not game.layout.is_safe(game.layout.to_world(c))
			for dx in range(-ring, ring + 1):
				for dy in range(-ring, ring + 1):
					var cell: Vector2i = c + Vector2i(dx, dy)
					free = free and game.layout.is_floor(cell) and not game.layout.pathfinder.is_point_solid(cell)
			if free:
				return game.layout.to_world(c)
	return game.layout.to_world(game.layout.spawn)

## A still monster at an offset (x = ahead of the adventurer, z = to the right).
func put(offset: Vector3, kind: String = "corrompido") -> DungeonEnemy:
	var e: DungeonEnemy = game.spawn_enemy(kind, at + offset, 1)
	e.set_physics_process(false)
	e.aggro = true
	e.maximum_health = 9999.0
	e.health = 9999.0
	e.visual.rotation.y = -PI / 2
	return e

func clear() -> void:
	for e in game.enemies.duplicate():
		if e.summoned:
			game.enemies.erase(e)
			e.free()

## One blow toward +X with the weapon's own numbers (plus `more`), at `fps`.
## Returns the monsters touched, in order.
func blow(id: String, more: Dictionary = {}, fps: float = 60.0, anim: String = "") -> Array:
	var stats: Dictionary = CharacterSheet.base_stats(id).duplicate(true)
	stats.erase("golpes")
	stats.merge(more, true)
	if anim == "":
		anim = p.attack_animation(stats)
	p.attack_item = id
	p.attack_weapon = stats
	p.attack_facing = Vector3.RIGHT
	var seconds: float = float(stats.get("windup", 0.2)) / Animacoes.impact(DungeonPlayer.MODEL, anim, 0.39)
	var s: Swing = Combat.begin(game, anim, seconds)
	var land: Callable = s.on_touch
	told.clear()
	var me: WeakRef = weakref(s)
	s.on_touch = func(enemy, point: Vector3, direction: Vector3):
		var before: float = enemy.health
		land.call(enemy, point, direction)
		told.append([enemy, me.get_ref().elapsed, me.get_ref().part, point, direction, before - enemy.health])
	while not s.over():
		s.tick(1.0 / fps)
	return told.map(func(t): return t[0])

func shapes() -> void:
	var wrong: Array = []
	for id in Items.DATA:
		if not str(Items.DATA[id].get("style", "")) in ["slash", "thrust", "smash"]:
			continue
		var list: Array = Hitbox.shape(id)
		var edge: Array = list.filter(func(c): return not c[3])
		var bladed: bool = Hitbox.bladed(id)
		var box := AABB(edge[0][0], Vector3.ZERO)
		for c in edge:
			box = box.expand(c[0]).expand(c[1])
		# The tip of the shape is the tip of the model.
		var model: Node3D = Visuals.item_model(id)
		root.add_child(model)
		var top: float = 0.0
		for m in model.find_children("*", "MeshInstance3D", true, false):
			for surface in m.mesh.get_surface_count():
				for v in m.global_transform * (m.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					top = maxf(top, v.y)
		model.free()
		if absf(Hitbox.top(id) - top) > 0.09 or edge.any(func(c): return float(c[2]) > Hitbox.THICK) or bladed == list.any(func(c): return c[3]):
			wrong.append("%s (%.2f / %.2f)" % [id, Hitbox.top(id), top])
	check(wrong.is_empty(), "Formas de todas as armas vão até a ponta do modelo; cabo só em quem tem cabeça " + str(wrong))
	var across: Array = Hitbox.shape("martelo").filter(func(c): return not c[3])
	var wide: float = 0.0
	for c in across:
		wide = maxf(wide, maxf(absf(c[0].x), absf(c[1].x)) + float(c[2]))
	check(wide > 0.2 and across.all(func(c): return minf(c[0].y, c[1].y) > 0.5), "Cabeça da marreta é atravessada e fica no alto do cabo")
	var hook: Array = Hitbox.shape("foice").filter(func(c): return not c[3])
	check(hook.size() >= 4 and hook.any(func(c): return maxf(c[0].x, c[1].x) > 0.6), "Lâmina da foice segue o arco do modelo")
	var longer: Array = Hitbox.shape_with("sword", Vector2(0.5, 0.05))
	check(is_equal_approx(longer[-1][2], float(Hitbox.shape("sword")[-1][2]) + 0.05) and longer[-1][1].y > Hitbox.shape("sword")[-1][1].y + 0.4, "Objetos somam metros ao comprimento e à grossura da lâmina")

func touches() -> void:
	put(Vector3(1.2, 0, 0))
	var beside := put(Vector3(-0.2, 0, 1.3))
	var got: Array = blow("spear")
	check(got.size() == 1 and not beside in got, "Quem está ao lado, onde a arma não passa, não apanha")
	clear()
	put(Vector3(-1.0, 0, 0.2))
	check(blow("sword").is_empty(), "Preparo nas costas não fere quem está atrás")
	clear()
	put(Vector3(1.0, 0, 0))
	check(blow("").size() == 1, "Soco acerta quem o punho toca")
	clear()
	put(Vector3(1.5, 0, 0))
	check(blow("").is_empty(), "Soco não passa do braço")
	clear()

func order() -> void:
	# The sword crosses from one side to the other.
	var a := put(Vector3(0.95, 0, -0.8))
	var b := put(Vector3(0.95, 0, 0.8))
	var got: Array = blow("montante")
	check(got.size() == 2 and told[1][1] - told[0][1] > 1.0 / 60.0 - 0.0001, "Dois inimigos no arco apanham em quadros diferentes (%s s)" % [snappedf(told[-1][1] - told[0][1], 0.001) if told.size() > 1 else 0.0])
	check(got.size() == 2 and is_equal_approx(told[1][5], told[0][5] * Combat.cut_share(p.attack_weapon, 1)), "O segundo corpo leva o que sobra do golpe (corte)")
	# The push follows the blade: the first one is thrown to the side it was going.
	var flow: float = signf((b.position - a.position).z) * (1.0 if got[0] == a else -1.0)
	check(got.size() == 2 and (told[0][4] as Vector3).normalized().dot(Vector3(0, 0, flow)) > ((told[0][0].position - at) as Vector3).normalized().dot(Vector3(0, 0, flow)), "O empurrão segue o caminho da lâmina")
	check(told.all(func(t): return Hitbox.enemy_body(t[0]).any(func(c): return Hitbox.segment_distance(t[3], t[3], c[0], c[1]) < float(c[2]) + 0.02)), "O ponto do toque fica na pele do corpo")
	clear()

func spin() -> void:
	var front := put(Vector3(1.15, 0, 0))
	var back := put(Vector3(-1.15, 0, 0))
	check(not back in blow("sword"), "Sem giro, quem está atrás fica inteiro")
	var got: Array = blow("sword", {"giro": 360.0})
	print("giro: ", told.map(func(t): return ["frente" if t[0] == front else "atrás", snappedf(t[1], 0.001)]))
	check(got.has(front) and got.has(back) and got.find(back) > got.find(front) and told[got.find(back)][1] > told[got.find(front)][1], "Giro: o de trás apanha depois do da frente")
	clear()
	var turned := Swing.of_player(game, {"style": "slash", "giro": 360.0}, "sword", "golpe_espada", 0.6, Vector3.RIGHT)
	var before: float = turned.turn()
	turned.finish()
	check(before == 0.0 and is_equal_approx(absf(turned.turn()), TAU), "turn() vai de zero à volta inteira")

func heads() -> void:
	var under := put(Vector3(1.2, 0, 0))
	var neighbour := put(Vector3(1.2, 0, 1.0))
	var beyond := put(Vector3(1.2, 0, -1.25))
	var got: Array = blow("martelo")
	check(got == [under], "A cabeça da marreta acerta quem está embaixo; o vizinho a 1 m não sente")
	check(told[0][2] == "fio" and not neighbour in got and not beyond in got, "Sem círculo em volta da pancada")
	clear()

func poles() -> void:
	var first := put(Vector3(1.4, 0, 0))
	var second := put(Vector3(2.35, 0, 0))
	var off := put(Vector3(1.9, 0, 1.0))
	var got: Array = blow("spear")
	check(got == [first, second] and not off in got, "Lança atravessa só quem está na linha da ponta")
	clear()
	# Inside the reach of the head: only the shaft.
	put(Vector3(0.75, 0, 0), "espreitador")
	got = blow("lanca_longa")
	check(got.size() == 1 and told[0][2] == "cabo" and told[0][5] < float(Items.info("lanca_longa")["damage"]) * 0.5, "Colado no cabo da lança: empurrão com pouco dano")
	clear()

func low_bodies() -> void:
	var worm := put(Vector3(1.1, 0, 0), "sanguessuga")
	check(blow("sword") == [worm], "O golpe se abaixa até a sanguessuga")
	clear()
	var crab := put(Vector3(1.2, 0, 0), "caranguejo")
	var body: Array = Hitbox.enemy_body(crab)
	check(body.size() > 1 and maxf(body[0][0].y, body[0][1].y) + float(body[0][2]) < at.y + 0.9, "Caranguejo tem corpo largo e baixo")
	check(blow("sword") == [crab], "E a espada chega nele")
	clear()
	# Every step of every weapon reaches the low ones in front.
	for kind in ["sanguessuga", "caranguejo", "mimico", "tecela"]:
		var low := put(Vector3(1.0, 0, 0), kind)
		var over: Array = []
		for id in ["", "sword", "florete", "adaga", "martelo", "machado", "spear", "foice"]:
			var stats: Dictionary = CharacterSheet.base_stats(id)
			for i in Techniques.steps(stats).size():
				var step: Dictionary = Techniques.step(stats, i)
				var s := Swing.of_player(game, step, id, str(step["animacao"]), 0.6, Vector3.RIGHT)
				var got: Array = []
				s.on_touch = func(e, _point, _way): got.append(e)
				s.finish()
				if not low in got:
					over.append("%s %d" % [id, i + 1])
		check(over.is_empty(), "Todo golpe básico chega em %s (%s)" % [kind, ", ".join(over)])
		clear()

func walls() -> void:
	var shield: StaticBody3D = Visuals.collider(game.world_root, Vector3(0.2, 3, 2.0), at + Vector3(0.75, 1.5, 0))
	await frames(2)
	put(Vector3(1.3, 0, 0))
	check(blow("sword").is_empty(), "Parede protege quem está atrás dela")
	clear()
	var hits: Array = []
	var s := Swing.of_player(game, CharacterSheet.base_stats("sword"), "sword", "golpe_espada", 0.6, Vector3.RIGHT)
	s.on_wall = func(point: Vector3, _normal: Vector3): hits.append(point)
	s.finish()
	check(hits.size() == 1 and absf(hits[0].x - at.x - 0.65) < 0.05, "Lâmina que varre a pedra avisa uma vez, no ponto da batida")
	shield.free()
	await frames(2)

func frame_rates() -> void:
	var results: Dictionary = {}
	for id in ["sword", "montante", "martelo", "foice", "alabarda", "katana"]:
		for fps in [30.0, 60.0, 120.0]:
			var crowd_here: Array = []
			for spot in [Vector3(1.2, 0, 0), Vector3(0.9, 0, 1.0), Vector3(0.9, 0, -1.0), Vector3(1.9, 0, 0.2), Vector3(0.2, 0, 1.5), Vector3(-1.1, 0, 0.6), Vector3(2.5, 0, 0)]:
				crowd_here.append(put(spot))
			var got: Array = blow(id, {}, fps).map(func(e): return crowd_here.find(e))
			results["%s %d" % [id, fps]] = got
			clear()
	var same: Array = ["sword", "montante", "martelo", "foice", "alabarda", "katana"].filter(func(id): return results[id + " 30"] != results[id + " 60"] or results[id + " 60"] != results[id + " 120"])
	check(same.is_empty(), "Mesmos corpos na mesma ordem a 30, 60 e 120 fps " + str(same))

func monsters() -> void:
	var foe := put(Vector3(1.6, 0, 0))
	foe.committed = Vector3.LEFT
	var claw: float = Swing.of_monster(foe, "attack", 1.3).reach()
	foe.position = at + Vector3(claw + 0.15, 0, 0)
	check(Hitbox.monster_hits(game, foe), "Garra toca o aventureiro a %.2f m" % (claw + 0.15))
	foe.position = at + Vector3(claw + 0.5, 0, 0)
	check(not Hitbox.monster_hits(game, foe), "E não passa do comprimento dela")
	foe.position = at + Vector3(claw + 0.15, 0, 0)
	foe.committed = Vector3.RIGHT
	check(not Hitbox.monster_hits(game, foe), "Garra não toca quem está atrás dela")
	clear()
	var armed := put(Vector3(1.7, 0, 0), "ossada")
	armed.committed = Vector3.LEFT
	var long: float = Swing.of_monster(armed, "attack", 1.2).reach()
	armed.stats = armed.stats.duplicate()
	armed.stats.erase("arma")
	var bare: float = Swing.of_monster(armed, "attack", 1.2).reach()
	armed.stats["arma"] = "espada_curta"
	check(long >= bare - 0.01, "Monstro armado fere com a arma e com o punho que a segura (%.2f m; só a garra, %.2f m)" % [long, bare])
	# The model in its fist and the shape are in the same place.
	var s := Swing.of_monster(armed, "attack", 1.2)
	var sk: Skeleton3D = Visuals.skeleton(armed.visual)
	armed.animator.active = false
	Hitbox.pose_at(armed.animator, sk, "attack", armed.animator.get_animation("attack").length * s.impact / s.duration)
	var held: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_RightHand")) * Hitbox.grip("espada_curta")
	var tip: Vector3 = held * Vector3(0, Hitbox.top("espada_curta"), 0) + Vector3.LEFT * s.throw
	var blade: Array = s.capsules_at(s.impact, armed.global_position)
	var gap: float = blade.map(func(c): return minf(c[0].distance_to(tip), c[1].distance_to(tip))).min()
	check(gap < 0.12, "Forma da arma do monstro fica em cima do modelo (erro %.2f m)" % gap)
	clear()
	var beast := put(Vector3(0.9, 0, 0), "caranguejo")
	beast.committed = Vector3.LEFT
	check(Swing.of_monster(beast, "attack", 1.2).would_touch(p), "Criatura sem esqueleto também tem golpe com forma")
	clear()
	# On its own clock, once.
	foe = put(Vector3(claw, 0, 0))
	foe.committed = Vector3.LEFT
	var touched: Array = []
	s = Swing.of_monster(foe, "attack", 1.2)
	s.on_touch = func(who, _point: Vector3, _way: Vector3): touched.append(who)
	s.finish()
	check(touched == [p], "Golpe de monstro toca uma vez só")
	clear()

func shoot(more: Dictionary = {}) -> void:
	p.attack_item = "arco"
	p.attack_facing = Vector3.RIGHT
	game.inventory.add("flecha", 3)
	var stats: Dictionary = CharacterSheet.base_stats("arco").duplicate(true)
	stats.merge(more, true)
	Combat._shoot(game, stats)
	await frames(24)

func shots() -> void:
	var low := put(Vector3(3.0, 0, 0), "sanguessuga")
	await shoot()
	check(low.health < 9999.0, "Flecha se abaixa para a sanguessuga na linha de tiro")
	clear()
	var worm := put(Vector3(2.0, 0, 0.75), "sanguessuga")
	await shoot()
	check(worm.health == 9999.0, "Flecha não acerta quem está ao lado da linha")
	clear()
	# In three dimensions: a level shot passes over what crawls.
	worm = put(Vector3(3.0, 0, 0), "sanguessuga")
	var shot := Projectile.new()
	shot.game = game
	shot.weapon = {"damage": 5.0}
	shot.direction = Vector3.RIGHT
	game.add_child(shot)
	shot.global_position = at + Vector3(0.5, 1.15, 0)
	await frames(20)
	check(worm.health == 9999.0, "Tiro reto passa por cima do que rasteja: a altura conta")
	clear()
	var a := put(Vector3(2.0, 0, 0))
	var b := put(Vector3(3.2, 0, 0))
	await shoot({"pierce": 2})
	check(a.health < 9999.0 and b.health < 9999.0, "Flecha que atravessa fere os dois da linha")
	clear()
	for x in get_nodes_in_group("projeteis"):
		x.queue_free()

func uniques() -> void:
	var near := put(Vector3(1.0, 0, 0))
	var mid := put(Vector3(1.0, 0, 1.4))
	var far := put(Vector3(1.0, 0, -2.4))
	var flyer := put(Vector3(2.2, 0, 0.8), "brasa")
	var wave: Uniques.Tremor = Uniques.Tremor.send(game, near.global_position, 20.0, near)
	var when: Dictionary = {}
	for i in 40:
		await physics_frame
		for e in [near, mid, far, flyer]:
			if e.health < 9999.0 and not when.has(e):
				when[e] = i
	check(when.get(mid, 99) < when.get(far, 0) and when.get(mid, 0) > 0 and not when.has(near), "Tremor corre pelo chão: o de perto sente antes do de longe")
	check(not when.has(flyer) and not is_instance_valid(wave), "Tremor não alcança quem voa, e acaba")
	clear()
	near = put(Vector3(1.0, 0, 0))
	far = put(Vector3(1.0, 0, 2.6))
	Combat.apply_hit(game, near, CharacterSheet.base_stats("foice_prioresa"), Vector3.RIGHT, 20.0)
	var flying: int = get_nodes_in_group("projeteis").size()
	var whole: bool = far.health == 9999.0
	await frames(20)
	check(flying == 1 and whole and far.health < 9999.0, "Corte da foice voa e só fere quando encosta")
	clear()

## Thirty live monsters, all striking, and the adventurer in the middle.
func crowd() -> void:
	var list: Array = []
	for i in 30:
		list.append(put(Vector3(1.4 + 0.12 * i, 0, 0).rotated(Vector3.UP, i * 2.4)))
	var swings: Array = []
	for e in list:
		e.committed = (at - e.position).normalized()
		swings.append(Swing.of_monster(e, "attack", 1.2))
	var first: Swing = Swing.of_player(game, CharacterSheet.base_stats("montante"), "montante", "golpe_montante", 0.9, Vector3.RIGHT)
	swings.append(first)
	var worst: int = 0
	var total: int = 0
	var ticks: int = 0
	while not swings.all(func(s): return s.over()):
		var start: int = Time.get_ticks_usec()
		for s in swings:
			s.tick(1.0 / 60.0)
		var spent: int = Time.get_ticks_usec() - start
		worst = maxi(worst, spent)
		total += spent
		ticks += 1
	check(total / float(ticks) < 4000.0, "30 monstros batendo juntos: %.2f ms por quadro em média, pior %.2f ms" % [total / 1000.0 / ticks, worst / 1000.0])
	clear()
	await frames(1)
