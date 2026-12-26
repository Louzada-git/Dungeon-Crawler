extends SceneTree
# Suite of the descent: regions, monsters with their own ways, ambushes,
# guards, relics, altars, traps, pools, breakables, save backup and the end.
#   godot --headless --path . -s res://tests/descida_test.gd -- --seed=777

var checks: int = 0
var failures: Array[String] = []
var game: DungeonGame
var p: DungeonPlayer

func check(condition: bool, note: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + note)
	else:
		failures.append(note)
		print("TEST FAIL: " + note)

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://teste_descida.json"
	game.knowledge_path = "user://teste_descida_conhecimento.json"
	game.settings_path = "user://teste_descida.cfg"
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func calm() -> void:
	for e in game.enemies:
		e.set_physics_process(false)

func heal() -> void:
	p.health = p.max_health
	p.stamina = p.max_stamina
	p.burning = 0
	p.bleeding = false
	p.invulnerable = 0
	p.reset_transients()

## An open spot in the entrance room, away from everything.
func stage() -> Vector3:
	return game.layout.to_world(game.layout.spawn + Vector2i(1, 1))

## A monster alone in front of the adventurer, awake.
func summon(kind: String, gap: float = 1.5) -> DungeonEnemy:
	p.position = stage()
	heal()
	var spot: Vector3 = p.position + Vector3(gap, 0, 0)
	for turn in 4:  # not inside the furniture of this seed's room
		if game.layout.is_floor(game.layout.to_cell(spot)) and not game.layout.pathfinder.is_point_solid(game.layout.to_cell(spot)) and game.clear_line(spot, p.position):
			break
		spot = p.position + (spot - p.position).rotated(Vector3.UP, PI / 2)
	var e: DungeonEnemy = game.spawn_enemy(kind, spot, 1)
	e.aggro = true
	e.last_seen = p.position
	e.memory = 9.0
	return e

func strike(e: DungeonEnemy, amount: float, hit: Dictionary = {}) -> void:
	e.receive_damage(amount, Vector3.LEFT if e.position.x < p.position.x else Vector3.RIGHT, hit)

func run() -> void:
	await frames(5)
	p = game.player
	await go(2)  # no shelter: monsters do not fight in a safe room
	calm()
	await monsters()
	await newcomers()
	await uniques()
	await specials()
	rare_loot()
	await pools_and_traps()
	await breakables()
	relics()
	await ambush()
	await saves()
	await every_floor()
	await ending()
	for path in [game.save_path, game.knowledge_path, game.settings_path, SaveSystem.backup(game.save_path), game.save_path + ".recusado"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	paused = false
	print("RESULT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func go(n: int) -> void:
	game.change_floor(n, true)
	await frames(3)

func monsters() -> void:
	# Skeleton: comes apart, rises, and stays down when hit on the ground or crushed.
	var e: DungeonEnemy = summon("ossada")
	e.set_physics_process(false)
	strike(e, 999)
	check(e.alive and e.down, "Esqueleto derrotada por corte cai em pedaços, ainda viva")
	e.down_time = 0.05
	e.set_physics_process(true)
	await frames(8)
	check(not e.down and e.health > 20, "Esqueleto se levanta se ninguém a termina")
	e.set_physics_process(false)
	strike(e, 999)
	strike(e, 1)
	check(not e.alive, "Um golpe no chão acaba com a ossada")
	e = summon("ossada")
	strike(e, 999, {"crush": true})
	check(not e.alive, "Golpe de esmagar acaba com a ossada de uma vez")
	# Shield.
	e = summon("cavaleiro")
	e.set_physics_process(false)
	e.visual.rotation.y = -PI / 2  # looks at the adventurer, at its left
	var full: float = e.health
	e.receive_damage(20, Vector3.RIGHT)
	var held: float = full - e.health
	e.firm = 0
	e.stagger = 0
	e.receive_damage(20, Vector3.LEFT)
	check(is_equal_approx(held, 4.0) and is_equal_approx(full - e.health - held, 20.0), "Escudo segura a maior parte pela frente e nada pelas costas")
	e.stagger = 0
	e.receive_damage(20, Vector3.RIGHT, {"stagger": 1.2})
	check(e.guard_open > 0, "Golpe pesado abre o escudo")
	strike(e, 9999, {"crush": true})
	# Leech leaps from afar.
	e = summon("sanguessuga", 3.4)
	var leapt: bool = false
	for i in 180:
		await frames(1)
		leapt = leapt or e.leaping
	check(leapt and p.health < p.max_health and p.bleeding, "Sanguessuga salta, morde e deixa sangrando")
	strike(e, 9999)
	# Archer keeps away and shoots.
	e = summon("arqueiro", 4.6)
	for i in 110:
		await frames(1)
	check(p.health < p.max_health, "Flecha do arqueiro acerta quem fica parado")
	strike(e, 9999, {"crush": true})
	strike(e, 1)
	e = summon("arqueiro", 1.6)
	var before: float = e.position.distance_to(p.position)
	e.cooldown = 2.0
	await frames(35)
	check(e.position.distance_to(p.position) > before + 0.4, "Arqueiro recua quando você chega perto")
	strike(e, 9999, {"crush": true})
	strike(e, 1)
	# Mourner raises the fallen.
	e = summon("carpideira", 4.6)
	var fallen: DungeonEnemy = game.spawn_enemy("ossada", e.position + Vector3(0, 0, 1.5), 1)
	fallen.set_physics_process(false)
	fallen.receive_damage(999, Vector3.RIGHT)
	fallen.down_time = 60.0
	for i in 100:
		await frames(1)
		heal()
	check(not fallen.down and fallen.alive, "Ohrtis levanta o esqueleto caído")
	strike(fallen, 9999, {"crush": true})
	strike(e, 9999)
	for shot in get_nodes_in_group("projeteis"):
		shot.queue_free()
	# Soot bursts after it falls, and the burst hurts monsters too.
	e = summon("fuligem", 1.2)
	e.set_physics_process(false)
	var near: DungeonEnemy = game.spawn_enemy("corrompido", e.position + Vector3(1.0, 0, 0), 1)
	near.set_physics_process(false)
	var near_health: float = near.health
	strike(e, 999)
	check(p.health == p.max_health and get_nodes_in_group("perigos").size() == 1, "Fuligem morta avisa antes de estourar")
	await frames(70)
	check(p.health < p.max_health and near.health < near_health, "O estouro fere você e os outros monstros")
	near.receive_damage(9999, Vector3.RIGHT)
	# Ember flies and shoots fire.
	e = summon("brasa", 4.0)
	for i in 120:
		await frames(1)
	check(p.health < p.max_health, "Brasas acerta fogo de longe")
	strike(e, 9999)
	heal()
	await frames(5)

func all_of(wanted: Array, seen: Dictionary) -> bool:
	return wanted.all(func(m): return seen.has(m))

## Runs until `done` is true or `seconds` pass.
func until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60):
		if done.call():
			return true
		await physics_frame
	return done.call()

## The mimic, the crab, the weaver and the Artilheiro.
func newcomers() -> void:
	var m := summon("mimico", 2.2)
	m.aggro = false
	await frames(20)
	check(m.disguised and not m.aggro and not m.health_label.visible, "O baú faminto finge: parado, sem nome")
	check(str(game.interaction().get("action", "")) == "mimico" and game.interaction_text() == "E   Vasculhar " + str(game.tr("RECIPIENTE_BAU")).to_lower(), "Ele oferece o mesmo convite de um baú")
	game.interact()
	check(not m.disguised and m.aggro, "Mexer nele o acorda")
	p.position = m.position + Vector3(-3.6, 0, 0)
	heal()
	m.plan = m.blows["lingua"]
	m._plan_time = 9.0
	var start: float = m.position.distance_to(p.position)
	var pulled: bool = await until(func(): return p.impulse.length() > 3.0, 6.0)
	await frames(20)
	check(pulled and m.position.distance_to(p.position) < start - 0.8, "A língua puxa quem está longe")
	m._die()
	await frames(5)
	m = summon("mimico", 1.6)
	m.aggro = false
	await frames(3)
	strike(m, 20.0)
	check(not m.disguised and m.health < m.maximum_health - 30.0 and m.stagger > 1.0, "Desconfiar do baú e bater primeiro rende um golpe maior")
	m._die()
	var c := summon("caranguejo", 2.6)
	await frames(30)
	c.visual.rotation.y = atan2(p.position.x - c.position.x, p.position.z - c.position.z)
	c.cancel_blow(); c.attack_recovery = 0; c.stagger = 0; c.firm = 0; c.aggro = true
	var full: float = c.health
	c.receive_damage(20.0, c.position - p.position)
	var front: float = full - c.health
	c.stagger = 0; c.windup = 0; c.attack_recovery = 0
	full = c.health
	c.receive_damage(20.0, p.position - c.position)
	check(front < 6.0 and full - c.health > 15.0, "A casca segura de frente e não atrás")
	c.stagger = 0
	c.receive_damage(5.0, c.position - p.position, {"crush": true})
	check(c.guard_open > 0.0, "Arma de esmagar racha a casca")
	heal()
	c.guard_open = 0; c.stagger = 0; c.cooldown = 0
	check(await until(func(): return p.held_time > 0.0, 8.0), "A garra prende o aventureiro")
	p.hurt_timer = 0; p.stamina = p.max_stamina; p.cooldown = 0; p.dodge_lock = 0
	p.dodge()
	check(p.held_time <= 0.0, "Rolar solta da garra")
	c._die()
	var t := summon("tecela", 5.5)
	t.plan = t.blows["teia"]
	t._plan_time = 9.0
	heal()
	check(await until(func(): return p.held_time > 0.0, 8.0), "A teia da tecelã prende de longe")
	var gap: float = t.position.distance_to(p.position)
	check(await until(func(): return t.leaping, 6.0), "Com você preso, ela salta")
	check(gap > 1.5, "Ela não precisou encostar para jogar a teia")
	t._die()
	var a := summon("artilheiro", 6.0)
	heal()
	p.invulnerable = 60
	check(await until(func(): return get_nodes_in_group("perigos").any(func(x): return x is Danger), 6.0), "O artilheiro marca o chão antes da bomba cair")
	a._die()
	p.invulnerable = 0
	for x in get_nodes_in_group("perigos"):
		x.queue_free()
	await frames(3)

## The special weapons of the merchant, chests and monsters.
func specials() -> void:
	var ids: Array = Items.DATA.keys().filter(func(id): return Items.DATA[id].has("especial"))
	var tables: Dictionary = LabyrinthGenerator.loot_tables()
	check(ids.size() == 10 and tables["especiais"]["entries"].map(func(e): return e[0]) == ids and ids.all(func(id): return not Uniques.of(id).is_empty() and UiStyle.item_icon(id) != null), "Dez armas especiais, todas com efeito, ícone e lugar no saque")
	for table_id in tables:
		check(tables[table_id].get("entries", []).all(func(e): return Items.DATA.has(e[0])) and tables[table_id].get("mais", []).all(func(e): return e[0] == "reliquias" or tables.has(e[0])), "Tabela de saque usa itens e tabelas que existem: " + table_id)
	calm()
	game.relics.restore([])
	var a := summon("guardiao", 1.5)
	a.set_physics_process(false)
	Combat.apply_hit(game, a, CharacterSheet.base_stats("sabre_geada"), Vector3.RIGHT, 5.0)
	check(a.slow_time > 0.0 and is_equal_approx(a.slow_share, 0.4), "Sabre da geada deixa lento")
	var blade: Dictionary = CharacterSheet.base_stats("rapieira_duelista")
	a.health = a.maximum_health
	var whole: float = Uniques.before_hit(a, blade, 10.0)
	a.health = a.maximum_health * 0.2
	check(is_equal_approx(whole, 10.0) and is_equal_approx(Uniques.before_hit(a, blade, 10.0), 16.0), "Rapieira do duelista bate mais em quem está no fim")
	a.health = a.maximum_health
	p.health = 20.0
	Combat.apply_hit(game, a, CharacterSheet.base_stats("presas"), Vector3.RIGHT, 5.0)
	check(is_equal_approx(p.health, 21.0), "Presas gêmeas curam a cada acerto")
	Combat.apply_hit(game, a, CharacterSheet.base_stats("tridente_brasa"), Vector3.RIGHT, 5.0)
	check(a.burn_time > 0.0, "Tridente em brasa põe fogo")
	var b: DungeonEnemy = game.spawn_enemy("guardiao", a.position + Vector3(0, 0, 1.6), 1)
	b.set_physics_process(false)
	for i in 60:
		a.health = a.maximum_health
		Combat.apply_hit(game, a, CharacterSheet.base_stats("machado_trovao"), Vector3.RIGHT, 5.0)
	check(b.health < b.maximum_health, "Machado do trovão: o raio salta para o outro")
	calm()
	heal()

## Relics as items, and the draws of chests, monsters and merchant.
func rare_loot() -> void:
	var r: Relics = game.relics
	var bag = game.inventory
	r.restore([])
	bag.capacity = 90
	var top: float = p.max_health
	var chest: Dictionary = {"reliquia_pele": 1}
	bag.transfer_from(chest, "reliquia_pele", 1)
	check(r.has("pele") and chest.is_empty() and bag.count("reliquia_pele") == 0 and p.max_health == top + 30, "Relíquia do baú vale na hora e não ocupa a mochila")
	var coins: int = bag.count("coin")
	bag.add("reliquia_pele")
	check(r.owned.size() == 1 and bag.count("coin") == coins + 40, "Relíquia repetida vira vinténs")
	for n in [1, 5]:
		var stock: Dictionary = ShopSystem.roll_stock(777, n, r.owned)
		var found: Array = stock.keys().filter(func(id): return Items.relic_of(id) != "")
		check(found.size() == (1 if n == 1 else 2) and not "reliquia_pele" in found and stock == ShopSystem.roll_stock(777, n, r.owned), "Mercador do andar %d traz relíquia que você não tem" % n)
	var special: int = 0
	for seed_id in 40:
		special += ShopSystem.roll_stock(seed_id, 3).keys().filter(func(id): return Items.DATA[id].has("especial")).size()
	check(special > 15 and special < 40, "O mercador às vezes traz arma especial (%d de 40)" % special)
	var was: Dictionary = game.shop_stock
	game.shop_stock = {"reliquia_vela": 1, "reliquia_pele": 1}
	var price: int = ShopSystem.price(game, "reliquia_vela")
	bag.remove("coin", bag.count("coin"))
	check(ShopSystem.buy(game, "reliquia_vela") == 0 and not r.has("vela"), "Sem vinténs não leva a relíquia")
	bag.add("coin", 1000)
	check(ShopSystem.buy(game, "reliquia_pele") == 0 and bag.count("coin") == 1000, "Não vende a relíquia que você já tem")
	check(ShopSystem.buy(game, "reliquia_vela") == 1 and r.has("vela") and bag.count("coin") == 1000 - price and not game.shop_stock.has("reliquia_vela"), "Compra a relíquia do mercador")
	r.add("balanca")
	check(ShopSystem.price(game, "sword") == ceili(ShopSystem.buy_price(game.current_floor, "sword") * 0.75), "Balança viciada: 25% mais barato")
	bag.remove("coin", bag.count("coin"))
	game.shop_stock = was
	r.restore([])
	r.add("olho"); r.add("anzol"); r.add("carrasco"); r.add("trofeu")
	var e := summon("guardiao")
	e.set_physics_process(false)
	r._totals.erase("critico")
	check(is_equal_approx(r.before_hit(game, e, 100.0), 125.0), "Troféu de caça bate mais nos fortes")
	e.health = e.maximum_health * 0.2
	check(is_equal_approx(r.before_hit(game, e, 100.0), 175.0), "Capuz do carrasco soma quando ele está no fim")
	r.after_hit(game, e, 5.0)
	check(e.bleed_time > 0.0, "Anzol faz sangrar")
	r.restore([])
	# Many deaths: the strong leave more, and everything they leave exists.
	var totals: Dictionary = {}
	for kind in ["corrompido", "mimico"]:
		e = summon(kind)
		e.set_physics_process(false)
		var rare: int = 0
		var good: bool = true
		for i in 400:
			var items: Dictionary = {}
			Drops.monster(game, e, items)
			good = good and items.keys().all(func(id): return Items.DATA.has(id))
			rare += items.keys().filter(func(id): return Items.DATA[id].has("especial") or Items.relic_of(id) != "").size()
		totals[kind] = rare
		check(good, "O que %s deixa existe no catálogo" % kind)
	check(totals["mimico"] > totals["corrompido"] * 5 and totals["corrompido"] > 0, "Mímico guarda muito mais raridade que monstro comum")
	calm()
	game.apply_attributes(false)
	heal()

## The weapons the guards leave.
func uniques() -> void:
	var kinds: Array = EnemyTypes.DATA.keys().filter(func(k): return EnemyTypes.info(k).has("unico"))
	check(kinds.size() == 5 and kinds.all(func(k): return not Uniques.of(str(EnemyTypes.info(k)["unico"])).is_empty()), "Quatro guardas e o Ferreiro deixam uma arma com efeito próprio")
	check(EnemyTypes.info("ferreiro").get("unico", "") == "martelo_fornalha" and EnemyTypes.info("ferreiro")["arma"] == "martelo_fornalha", "O martelo do Ferreiro é o que ele tem na mão")
	for k in kinds:
		game.marks.erase("unico_" + str(EnemyTypes.info(k)["unico"]))
	var first: DungeonEnemy = game.spawn_enemy("chefe", stage() + Vector3(2, 0, 0), 1, true)
	first._die()
	var found: Array = game.containers.filter(func(x): return x["items"].has("malho_capataz"))
	var second: DungeonEnemy = game.spawn_enemy("chefe", stage() + Vector3(2, 0, 0), 1, true)
	second._die()
	var total: int = 0
	for x in game.containers:
		total += int(x["items"].get("malho_capataz", 0))
	check(found.size() == 1 and total == 1, "A arma do guarda cai uma vez só")
	calm()
	var weapon: Dictionary = CharacterSheet.base_stats("malho_capataz")
	var a := summon("guardiao", 1.5)
	var b: DungeonEnemy = game.spawn_enemy("guardiao", a.position + Vector3(0, 0, 1.6), 1)
	a.set_physics_process(false); b.set_physics_process(false)
	Uniques._blows = 0
	for i in 3:
		a.health = a.maximum_health
		Combat.apply_hit(game, a, weapon, Vector3.RIGHT, 20.0)
	var still: bool = b.health == b.maximum_health
	await frames(30)
	check(still and b.health < b.maximum_health, "Malho do Sargento: a terceira pancada solta uma onda, que fere quando chega")
	b.health = b.maximum_health
	Combat.apply_hit(game, a, CharacterSheet.base_stats("foice_prioresa"), Vector3.RIGHT, 20.0)
	still = b.health == b.maximum_health
	await frames(30)
	check(still and b.health < b.maximum_health, "Foice da Prioresa: o corte voa até o outro e fere quando encosta")
	a.health = a.maximum_health
	Combat.apply_hit(game, a, CharacterSheet.base_stats("martelo_fornalha"), Vector3.RIGHT, 5.0)
	check(a.burn_time > 0.0, "Martelo do Ferreiro põe fogo")
	b.health = b.maximum_health
	game.inventory.capacity = 90
	game.inventory.add("martelo_fornalha")
	game.inventory.equip("martelo_fornalha")
	a.armored = false
	Combat.apply_hit(game, a, CharacterSheet.base_stats("martelo_fornalha"), Vector3.RIGHT, 9999.0)
	check(not a.alive and b.health < b.maximum_health, "Quem morre queimando estoura")
	b._die()
	var bones := summon("ossada", 1.5)
	bones.set_physics_process(false)
	Combat.apply_hit(game, bones, CharacterSheet.base_stats("montante_abade"), Vector3.RIGHT, 9999.0)
	check(not bones.alive and not bones.down, "Montante do BleuBlou: o esqueleto não levanta")
	var hurt := summon("corrompido", 1.5)
	hurt.set_physics_process(false)
	Combat.apply_hit(game, hurt, CharacterSheet.base_stats("maca_carcereiro"), Vector3.RIGHT, 10.0)
	var before: float = hurt.health
	Combat.apply_hit(game, hurt, CharacterSheet.base_stats("maca_carcereiro"), Vector3.RIGHT, 10.0)
	check(before - hurt.health > 14.0, "Maça do Carcereiro-mor: mais dano em quem sangra")
	hurt._die()
	game.inventory.equip("sword")

func pools_and_traps() -> void:
	var cell: Vector2i = game.layout.spawn + Vector2i(1, 1)
	p.position = game.layout.to_world(cell)
	heal()
	game.layout.liquids[cell] = "agua"
	p.catch_fire(3.0)
	await frames(2)
	check(p.burning == 0.0, "Água apaga o fogo")
	game.layout.liquids[cell] = "lava"
	var before: float = p.health
	await frames(20)
	check(p.health < before - 3.0 and p.burning > 0, "Lava queima e põe fogo")
	game.layout.liquids.erase(cell)
	heal()
	check(Liquids.slow("agua") < 1.0 and Liquids.slow("ossos") < 1.0, "Água e ossos soltos atrasam o passo")
	for kind in ["espinhos", "fogo"]:
		var trap := Trap.new()
		trap.game = game
		trap.kind = kind
		game.world_root.add_child(trap)
		trap.position = p.position
		heal()
		await frames(75)
		check(p.health < p.max_health, "Armadilha de %s fere quem está em cima" % kind)
		trap.queue_free()
	heal()

func breakables() -> void:
	check(not game.breakables.is_empty(), "Andar tem peças que quebram")
	var piece: Dictionary = game.breakables[0]
	var count: int = game.breakables.size()
	var at: Vector3 = game.layout.to_world(piece["cell"])
	Breakables.swing(game, [[at + Vector3(0.5, 0.5, 0), at + Vector3(-0.2, 0.4, 0), 0.12]])
	check(game.breakables.size() == count - 1 and game.marks.has(piece["id"]) and not game.layout.pathfinder.is_point_solid(piece["cell"]), "Golpe quebra a peça e libera a passagem")
	await go(1)
	await go(2)
	calm()
	check(game.breakables.size() == count - 1, "O que quebrou continua quebrado ao voltar ao andar")

func relics() -> void:
	heal()
	var r: Relics = game.relics
	var base: float = p.max_health
	r.add("pele")
	game.apply_attributes(false)
	check(p.max_health == base + 30, "Pele de touro soma vida máxima")
	r.add("ultimo")
	p.health = 5
	p.invulnerable = 0
	p.receive_damage(500, Vector3.RIGHT)
	check(p.health > 5 and not game.ended, "Ankh quebrado segura o golpe fatal uma vez por andar")
	check(not game.spare_life(), "E só uma vez")
	var dummy: DungeonEnemy = summon("corrompido")
	dummy.set_physics_process(false)
	check(is_equal_approx(r.before_hit(game, dummy, 100.0), 100.0), "Sem relíquia de ataque o dano não muda")
	r.add("dente")
	check(is_equal_approx(r.before_hit(game, dummy, 100.0), 118.0), "Colar de dentes aumenta o dano")
	r.add("fole")
	r.after_hit(game, dummy, 10.0)
	check(dummy.burn_time > 0, "Em chamas põe fogo no monstro")
	strike(dummy, 9999)
	check(r.offer(3, 5) == r.offer(3, 5) and r.offer(3, 5).all(func(id): return not r.has(id)) and r.offer(99, 5).size() == Relics.ALL.size() - r.owned.size(), "Oferta é a mesma no mesmo lugar e nunca repete o que você tem")
	var altar := {"id": "altar_teste", "type": "altar", "cell": Vector2i.ZERO, "pos": p.position, "node": null}
	var cost: int = Features.price(game)
	var top: float = p.max_health
	check(Features.take(game, altar, "moeda", cost) and p.max_health == top - cost and not Features.take(game, altar, "vela", cost), "Altar cobra vida máxima e só atende uma vez")
	r.restore([])
	game.blood_paid = 0
	game.apply_attributes(false)
	heal()
	# Every relic can be carried through a fight without trouble.
	for id in Relics.ALL:
		r.add(id)
	game.apply_attributes(true)
	var victim: DungeonEnemy = summon("corrompido", 1.2)
	victim.set_physics_process(false)
	for i in 6:
		Combat.apply_hit(game, victim, CharacterSheet.base_stats("sword"), Vector3.RIGHT)
	check(not victim.alive or victim.health < victim.maximum_health, "Todas as relíquias juntas funcionam num combate")
	strike(victim, 9999)
	r.restore([])
	game.apply_attributes(true)

func ambush() -> void:
	var list: Array = game.layout.world["ambushes"]
	check(not list.is_empty(), "2º andar tem uma emboscada")
	if list.is_empty():
		return
	var entry: Dictionary = list[0]
	var room: Rect2i = game.layout.rooms[int(entry["room"])]["rect"]
	p.position = game.layout.to_world(room.get_center())
	heal()
	await frames(3)
	check(game.encounters.locked() and not game.encounters.gates.is_empty(), "Entrar na sala fecha as grades")
	var fought: int = 0
	for i in 900:
		await frames(1)
		heal()
		for e in game.enemies:
			if e.summoned and e.alive and e.born <= 0:
				fought += 1
				e.receive_damage(9999, Vector3.RIGHT, {"crush": true})
		if not game.encounters.locked():
			break
	var expected: int = entry["waves"][0].size() + entry["waves"][1].size()
	check(fought == expected and not game.encounters.locked() and game.marks.has(entry["id"]), "As ondas vêm (%d monstros), as grades descem e a sala não arma de novo" % fought)
	for danger in get_nodes_in_group("perigos"):
		danger.queue_free()

func saves() -> void:
	heal()
	calm()
	game.relics.add("dente")
	game.blood_paid = 7
	check(game.save_game(false) and game.save_game(false) and FileAccess.file_exists(SaveSystem.backup(game.save_path)), "Salvar guarda o save anterior como reserva")
	game.relics.restore([])
	game.blood_paid = 0
	check(game.load_game() and game.relics.has("dente") and game.blood_paid == 7, "Relíquias e o preço do altar voltam com o save")
	var file := FileAccess.open(game.save_path, FileAccess.WRITE)
	file.store_string("{ quebrado")
	file.close()
	check(not game.load_game(), "Save quebrado é recusado")
	SaveSystem.set_aside(game.save_path)
	check(FileAccess.file_exists(game.save_path + ".recusado") and game.load_game(), "O save recusado fica guardado à parte e a reserva assume")
	var hunter: DungeonEnemy = summon("corrompido", 2.0)
	hunter.set_physics_process(false)
	check(not game.save_game(), "Não salva a pedido com um monstro te caçando")
	strike(hunter, 9999)
	game.relics.restore([])
	game.blood_paid = 0
	game.apply_attributes(true)

func every_floor() -> void:
	for n in range(1, 13):
		await go(n)
		var region: Dictionary = game.region()
		var problems: Array = LabyrinthGenerator.validate(game.layout.world)
		var boss: DungeonEnemy = game.boss()
		check(problems.is_empty() and boss != null and boss.kind == Regions.guard(n), "%dº andar (%s): válido, com %s na descida" % [n, region["nome"], boss.display_name() if boss else "ninguém"])
		# Let every kind of monster of the floor fight for a moment.
		var seen: Dictionary = {}
		for e in game.enemies.duplicate():
			if seen.has(e.kind) or e.boss:
				continue
			seen[e.kind] = true
			p.position = e.position + Vector3(0.8, 0, 0)
			if not game.layout.is_floor(game.layout.to_cell(p.position)):
				p.position = e.position
			for i in 40:
				heal()
				await frames(1)
			e.receive_damage(9999, Vector3.RIGHT, {"crush": true})
		# The guard: gates close, every blow of its list comes out, gates open.
		var center: Vector3 = boss.home + Vector3(2.4, 0, 2.4)
		p.position = center
		boss.aggro = true
		boss.last_seen = center
		var moves: Dictionary = {}
		var closed: bool = false
		var fury: Dictionary = {}
		for i in 3600:
			if p.position.distance_to(boss.position) > 7.0 or boss.rush_time > 0:
				p.position = center
			heal()
			await frames(1)
			closed = closed or game.encounters.locked()
			if boss.windup > 0:
				(fury if boss.enraged else moves)[boss.move] = true
			if not boss.enraged and boss.attacks_done >= boss.stats["sequencia"].size():
				boss.receive_damage(boss.maximum_health * 0.6, Vector3.RIGHT)
			if boss.enraged and boss.attacks_done >= boss.stats["furia"].size():
				break
		check(closed and all_of(boss.stats["sequencia"], moves), "%s: as grades fecham e todos os golpes saem (%s)" % [boss.display_name(), ", ".join(moves.keys())])
		check(all_of(boss.stats["furia"], fury) and boss.stats["furia"].any(func(m): return not boss.stats["sequencia"].has(m)), "%s: furioso, muda de padrão (%s)" % [boss.display_name(), ", ".join(fury.keys())])
		boss.receive_damage(99999, Vector3.RIGHT)
		boss.receive_damage(99999, Vector3.RIGHT)
		p.position = Features.find(game, "relicario")["pos"] + Vector3(1.4, 0, 0)
		heal()
		await frames(4)
		check(not boss.alive and not game.encounters.locked() and Features.find(game, "relicario")["node"] != null, "%dº andar: guarda morto, grades abertas e relicário de pé" % n)

func ending() -> void:
	await go(Regions.last_floor())
	calm()
	if game.boss_alive():
		game.boss().receive_damage(99999, Vector3.RIGHT)
	p.position = game.layout.to_world(game._free_neighbour(game.stairs_down_cell()))
	heal()
	check(game.interaction().get("action", "") == "final", "Depois do Forneiro, a descida vira uma escolha")
	game.interact()
	check(game.ui.choice_panel.visible, "A escolha final aparece")
	game.go_past_the_furnace()
	await frames(3)
	check(game.current_floor == Regions.last_floor() + 1 and Regions.bottomless(game.current_floor), "Continuar leva aos andares sem fundo")
	await go(Regions.last_floor())
	game.finish_descent()
	check(game.ended and game.won and game.ui.ending_panel.visible, "Abrir as comportas encerra a descida com vitória")
