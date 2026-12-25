extends SceneTree
# Suite of the feel of the fight: presses kept, sequence of blows and its seam,
# finisher, cancels, the step that brakes, the parry, the same rhythm at any
# tick rate, and nothing left over when a blow is broken off.
#   godot --headless --path . -s res://tests/fluidez_test.gd -- --seed=777

var checks: int = 0
var failures: Array[String] = []
var game: DungeonGame
var p: DungeonPlayer
var spot: Vector3

func check(condition: bool, note: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + note)
	else:
		failures.append(note)
		print("TEST FAIL: " + note)

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://teste_fluidez.json"
	game.knowledge_path = "user://teste_fluidez_conhecimento.json"
	game.settings_path = "user://teste_fluidez.cfg"
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

## Everyone else away, the adventurer rested in the middle of a room.
func fresh(weapon: String = "sword") -> void:
	for e in game.enemies.duplicate():
		game.enemies.erase(e)
		e.queue_free()
	Input.action_release("aim")
	p.reset_transients()
	p._aim_was = false
	p._guard_rest = 9.0
	p.test_direction = Vector2.ZERO
	p.test_aim = Vector3.RIGHT
	p.facing = Vector3.RIGHT
	p.position = spot
	p.max_stamina = 1000
	p.stamina = 1000
	p.health = p.max_health
	p.bleeding = false
	p.food = 80
	if game.inventory.count(weapon) == 0 and weapon != "":
		game.inventory.add(weapon)
	if weapon == "":
		game.inventory.unequip()
	else:
		game.inventory.equip(weapon)
	await frames(3)

func foe(gap: float, awake: bool = false) -> DungeonEnemy:
	var e: DungeonEnemy = game.spawn_enemy("corrompido", spot + Vector3(gap, 0, 0), 1)
	e.maximum_health = 9000.0
	e.health = 9000.0
	e.stats = e.stats.duplicate()
	e.stats["knockback"] = 0.0
	e.set_physics_process(awake)
	return e

## Runs until `done` is true; false when it took longer than `limit` ticks.
func until(done: Callable, limit: int = 400) -> bool:
	for i in limit:
		if done.call():
			return true
		await physics_frame
	return done.call()

func phase_is(what: int) -> Callable:
	return func(): return p.blow_phase() == what

func run() -> void:
	await frames(5)
	p = game.player
	game.sheet.reset({"forca": 7, "vigor": 7, "agilidade": 5, "destreza": 6})
	game.inventory.capacity = 400
	game.inventory.comfort = 390
	game.choosing_character = false
	game.ui.hide_panels()
	paused = false
	spot = game.layout.to_world(game.layout.spawn + Vector2i(1, 1))
	for r in game.layout.rooms:
		if r["type"] != "entrada" and r["rect"].size.x >= 6 and r["rect"].size.y >= 6:
			var c: Vector2i = r["rect"].get_center()
			var clear: bool = true
			for x in range(-2, 3):
				for y in range(-1, 2):
					clear = clear and game.layout.is_floor(c + Vector2i(x, y)) and not game.layout.pathfinder.is_point_solid(c + Vector2i(x, y)) and game.layout.liquid_at(game.layout.to_world(c + Vector2i(x, y))) == ""
			if clear:
				spot = game.layout.to_world(c) - Vector3(1.5, 0, 0)
				break
	await sequence()
	await presses()
	await cancels()
	await steps()
	await guard()
	await techniques()
	await rhythm()
	await breaking()
	await weapons()
	print("FLUIDEZ: %d checagens, %d falhas" % [checks, failures.size()])
	for f in failures:
		print("  - " + f)
	quit(0 if failures.is_empty() else 1)

func sequence() -> void:
	await fresh()
	var e: DungeonEnemy = foe(1.3)
	var stats: Dictionary = game.sheet.weapon_stats("sword")
	p.request_attack()
	check(p.combo_step == 0 and p.blow_phase() == DungeonPlayer.Blow.PREP, "Clique começa a sequência pelo preparo do primeiro golpe")
	var count: int = p.combo_steps.size()
	check(count >= 2 and p.combo_steps[-1]["ultimo"], "Espada tem sequência, e o último golpe é o finalizador")
	check(e.health == 9000.0, "O preparo não fere")
	await until(phase_is(DungeonPlayer.Blow.CUT))
	check(p.blow_phase() == DungeonPlayer.Blow.CUT, "Depois do preparo vem o corte")
	p.request_attack()
	check(p.combo_step == 0 and p.attack_buffer > 0, "Clique no corte fica guardado para a emenda")
	await until(phase_is(DungeonPlayer.Blow.RECOVER))
	check(p.blow_phase() == DungeonPlayer.Blow.RECOVER, "Depois do corte vem a recuperação")
	var first: float = 9000.0 - e.health
	check(is_equal_approx(first, float(stats["damage"])), "Primeiro golpe com o dano da arma")
	var serial: int = p.attack_serial
	await until(func(): return p.attack_serial > serial)
	check(p.combo_step == 1 and p.attack_serial == serial + 1 and p.attack_buffer == 0, "O golpe guardado entra na emenda, uma vez só")
	# Hold to the finisher.
	p.attack_held = true
	var before: float = e.health
	await until(func(): return p.combo_step == count - 1)
	var recovery: float = p.blow_recovery
	check(p.finishing(), "Segurar o botão leva a sequência até o finalizador")
	before = e.health
	await until(phase_is(DungeonPlayer.Blow.RECOVER))
	check(before - e.health > first * 1.1, "Finalizador bate mais (%.0f contra %.0f)" % [before - e.health, first])
	check(recovery > DungeonPlayer.recovery_of(stats) * 1.1, "Finalizador recupera mais devagar")
	check(float(p.attack_weapon.get("knockback", 3.0)) > 3.0, "Finalizador empurra mais")
	await until(func(): return p.combo_step == 0)
	check(p.combo_step == 0 and p.attack_held, "Segurando, depois do finalizador a sequência recomeça")
	p.attack_held = false
	# The pause that ends the sequence.
	await fresh()
	p.request_attack()
	await until(func(): return p.cooldown <= 0)
	await frames(6)
	p.request_attack()
	check(p.combo_step == 1, "Clique logo depois da recuperação ainda continua a sequência")
	await until(func(): return p.cooldown <= 0)
	await until(func(): return p.combo_left <= 0)
	p.request_attack()
	check(p.combo_step == 0, "Depois da pausa curta a sequência volta ao começo")
	await fresh()
	p.request_attack()
	await until(func(): return p.cooldown <= 0)
	game.inventory.add("adaga")
	game.inventory.equip("adaga")
	p.request_attack()
	check(p.combo_step == 0, "Trocar de arma recomeça a sequência")

func presses() -> void:
	await fresh()
	check(DungeonPlayer.INPUT_BUFFER >= 0.25 and DungeonPlayer.INPUT_BUFFER <= 0.35, "Entrada guardada por uns 0,3 s")
	# Without a seam ahead (finisher), an early press is forgotten; a late one is kept.
	p.request_attack()
	await until(phase_is(DungeonPlayer.Blow.CUT))
	p.request_dodge()
	check(p.dodge_timer == 0 and p.dodge_buffer > 0, "Rolagem no meio do corte espera")
	await until(func(): return p.dodge_timer > 0, 30)
	check(p.dodge_timer > 0 and p.dodge_buffer == 0, "Rolagem guardada sai assim que o corte solta")
	p.request_attack()
	check(p.blow_phase() == DungeonPlayer.Blow.NONE and p.attack_buffer > 0, "Clique durante a rolagem fica guardado")
	await until(func(): return p.dodge_timer <= 0)
	await until(func(): return p.combo_step == 0, 20)
	check(p.combo_step == 0 and p.blow_phase() == DungeonPlayer.Blow.PREP, "Golpe sai da rolagem sem esperar")
	check(p.attack_wait < float(game.sheet.weapon_stats("sword")["windup"]) * 0.9, "Golpe que sai da rolagem prepara mais rápido")
	await fresh()
	p.stamina = 1.0
	p.max_stamina = 1.0
	p.attack_held = true
	p.request_attack()
	await frames(3)
	check(not p.attack_held and p.attack_timer == 0, "Sem fôlego o botão segurado não insiste")

func cancels() -> void:
	await fresh()
	var e: DungeonEnemy = foe(1.3)
	p.request_attack()
	await frames(2)
	check(p.dodge(), "Rolar cancela o começo do preparo")
	check(p.swing == null and p.attack_timer == 0 and p.combo_step == -1, "Preparo cancelado não deixa golpe pendente")
	await frames(40)
	check(e.health == 9000.0, "Golpe cancelado não fere ninguém")
	await fresh()
	p.request_attack()
	await until(func(): return p.attack_wait < 0.06)
	check(not p.dodge(), "Fim do preparo não se cancela")
	await until(phase_is(DungeonPlayer.Blow.CUT))
	check(not p.dodge(), "Corte não se cancela")
	await until(phase_is(DungeonPlayer.Blow.RECOVER))
	await until(func(): return p.dodge_lock <= 0)
	check(p.recovered() < 0.45, "Rolagem volta cedo na recuperação (%.0f%%)" % (p.recovered() * 100))
	check(p.dodge() and p.attack_timer == 0, "Rolar cancela a recuperação")
	# The guard.
	await fresh()
	p.request_attack()
	await until(phase_is(DungeonPlayer.Blow.CUT))
	Input.action_press("aim")
	await frames(1)
	check(not p.can_block(), "Guarda não corta o golpe")
	await until(func(): return p.can_block(), 40)
	check(p.can_block() and p.cooldown > 0.1, "Erguer a guarda cancela a recuperação")
	Input.action_release("aim")
	# A light and a heavy weapon keep their difference.
	var cycle: Dictionary = {}
	for id in ["adaga", "sword", "martelo"]:
		await fresh(id)
		p.request_attack()
		cycle[id] = [p.link_in, p.cooldown]
	check(cycle["adaga"][0] < cycle["sword"][0] and cycle["sword"][0] * 1.8 < cycle["martelo"][0], "Peso aparece na emenda: adaga %.2f, espada %.2f, martelo %.2f s" % [cycle["adaga"][0], cycle["sword"][0], cycle["martelo"][0]])
	check(is_equal_approx(p.attack_timer, p.cooldown), "Peso é recuperação do corpo, não espera escondida")

func steps() -> void:
	await fresh()
	var from: float = p.position.x
	p.request_attack()
	var stride: float = float(p.combo_steps[0].get("passo", 0.0))
	await until(phase_is(DungeonPlayer.Blow.RECOVER))
	await frames(3)
	check(absf(p.position.x - from - stride) < 0.06, "O corpo avança com o golpe (%.2f de %.2f m)" % [p.position.x - from, stride])
	await fresh()
	from = p.position.x
	var close: DungeonEnemy = foe(0.95)
	p.request_attack()
	await until(phase_is(DungeonPlayer.Blow.RECOVER))
	check(p.position.x - from < 0.05 and absf(close.position.x - spot.x - 0.95) < 0.01, "Perto do alvo o passo freia, sem atravessar nem empurrar (%.2f m)" % (p.position.x - from))
	await fresh()
	# Run and strike.
	await fresh()
	Input.action_press("sprint")
	p.test_direction = Vector2(0.5, 0.5)
	await frames(12)
	check(p.sprinting, "Corre")
	from = p.position.x
	p.request_attack()
	var rush: float = p._lunge
	await until(phase_is(DungeonPlayer.Blow.RECOVER))
	Input.action_release("sprint")
	check(rush > stride + 0.5 and p.position.x - from > stride + 0.5, "Correr e bater vira uma investida (%.2f m)" % (p.position.x - from))
	# Out of breath: walks until the breath is back, without swapping run and walk.
	await fresh()
	p.max_stamina = 100
	p.stamina = 12
	Input.action_press("sprint")
	p.test_direction = Vector2(0.5, 0.5)
	var swaps: int = 0
	var was_running: bool = false
	var tired: bool = false
	var again: bool = false
	for i in 240:
		p.position = spot
		await physics_frame
		swaps += int(p.sprinting != was_running)
		was_running = p.sprinting
		tired = tired or p.winded
		again = again or (tired and p.sprinting)
	Input.action_release("sprint")
	check(tired and again and swaps <= 12, "Sem fôlego, anda até recuperar e volta a correr (%d trocas)" % swaps)
	# The aim: open while preparing, less for heavy weapons, shut in the cut.
	var turned: Dictionary = {}
	for id in ["adaga", "martelo"]:
		await fresh(id)
		p.request_attack()
		p.test_aim = Vector3.BACK
		await until(phase_is(DungeonPlayer.Blow.CUT))
		var aim: Vector3 = p.attack_facing
		await until(phase_is(DungeonPlayer.Blow.RECOVER))
		turned[id] = rad_to_deg(Vector3.RIGHT.angle_to(aim))
		check(p.attack_facing.is_equal_approx(aim), "Mira trava no corte: " + id)
	check(turned["adaga"] > turned["martelo"] + 15.0 and turned["martelo"] > 5.0 and turned["adaga"] < 90.0, "Mira ainda gira no preparo, menos na arma pesada (%.0f° e %.0f°)" % [turned["adaga"], turned["martelo"]])
	# The assist only leans the direction.
	await fresh()
	foe(1.8).position = spot + Vector3(1.8, 0, 0.35)
	p.request_attack()
	var lean: float = rad_to_deg(Vector3.RIGHT.angle_to(p.attack_facing))
	check(lean > 1.0 and lean <= DungeonPlayer.ASSIST + 0.1, "Assistência inclina a mira poucos graus (%.1f°)" % lean)
	await fresh()
	foe(1.8).position = spot + Vector3(1.2, 0, 1.2)
	p.request_attack()
	check(p.attack_facing.is_equal_approx(Vector3.RIGHT), "Quem está longe da linha não puxa a mira")
	# The roll.
	await fresh()
	from = p.position.x
	p.dodge()
	await until(func(): return p.dodge_timer <= 0)
	check(absf(p.position.x - from - DungeonPlayer.DODGE_DISTANCE) < 0.1, "Rolagem percorre %.1f m" % (p.position.x - from))

func guard() -> void:
	await fresh()
	var e: DungeonEnemy = foe(1.3)
	e.attack_recovery = 0.3
	p.stamina = 500
	Input.action_press("aim")
	await frames(2)
	check(p.can_block() and p.parry_left > 0, "Guarda recém-erguida apara")
	var life: float = p.health
	var breath: float = p.stamina
	p.receive_damage(17, Vector3.LEFT)
	check(p.health == life and p.stamina > breath, "Aparo perfeito: nenhum dano, e devolve fôlego")
	check(e.stagger > 1.0 and e.windup == 0, "Aparo perfeito desequilibra o monstro")
	check(p.cooldown == 0 and p.hurt_timer == 0, "Depois do aparo o contragolpe está livre")
	p.invulnerable = 0
	await frames(15)
	breath = p.stamina
	check(p.parry_left == 0 and p.can_block(), "O instante do aparo passa, a guarda fica")
	p.receive_damage(17, Vector3.LEFT)
	check(p.health < life and p.health > life - 17 and p.stamina < breath, "Guarda normal segura parte e gasta fôlego, como antes")
	# Tapping the button does not parry.
	p.invulnerable = 0
	Input.action_release("aim")
	await frames(20)
	Input.action_press("aim")
	await frames(2)
	check(p.parry_left > 0, "Guarda erguida de novo, com calma, apara")
	Input.action_release("aim")
	await frames(2)
	Input.action_press("aim")
	await frames(3)
	Input.action_release("aim")
	await frames(2)
	Input.action_press("aim")
	await frames(2)
	p.parry_left = 0
	Input.action_release("aim")
	await frames(2)
	Input.action_press("aim")
	await frames(2)
	check(p.parry_left == 0, "Apertar a guarda sem parar não apara")
	p.invulnerable = 0
	life = p.health
	p.parry_left = 0.1
	p.receive_damage(17, Vector3.RIGHT)
	check(p.health < life, "Aparo não cobre as costas")
	Input.action_release("aim")

func techniques() -> void:
	await fresh()
	var book: TechniqueBook = game.techniques
	book.recharge.clear()
	book.assign(0, "corte")
	p.request_attack()
	await until(phase_is(DungeonPlayer.Blow.CUT))
	check(not p.request_technique(0) and p.technique_buffer > 0, "Habilidade apertada no corte espera")
	await until(func(): return not p._technique.is_empty(), 60)
	check(not p._technique.is_empty() and p.technique_buffer == 0 and book.remaining("corte") > 0, "Habilidade emenda no golpe normal")
	# A habilidade of several steps plays them by itself, once each.
	await fresh()
	var e: DungeonEnemy = foe(1.3)
	var stats: Dictionary = game.sheet.weapon_stats("sword")
	stats["technique"] = "Teste"
	stats["cost"] = 10.0
	stats["sequencia"] = true
	stats["golpes"] = [{"dano": 0.5}, {"dano": 0.5, "tempo": 0.8}, {"dano": 2.0, "passo": 0.2}]
	p.stamina = 1000
	var serial: int = p.attack_serial
	check(p.attack(stats), "Habilidade de três golpes começa")
	await until(func(): return p.attack_timer <= 0)
	check(p.attack_serial == serial + 3 and is_equal_approx(9000.0 - e.health, float(stats["damage"]) * 3.0), "Os três golpes saem em sequência e cada um acerta uma vez (%.0f)" % (9000.0 - e.health))
	check(p.stamina >= 989.0, "Habilidade cobra o fôlego uma vez só")
	await fresh()
	e = foe(1.3)
	p.attack(stats)
	game.resolve_player_attack()
	check(is_equal_approx(9000.0 - e.health, float(stats["damage"]) * 3.0), "Resolver na hora termina todos os golpes da habilidade")
	await fresh()
	e = foe(1.3)
	p.attack(stats)
	await until(func(): return p.combo_step == 0 and p.blow_phase() == DungeonPlayer.Blow.RECOVER)
	await until(func(): return p.dodge_lock <= 0)
	serial = p.attack_serial
	check(p.dodge(), "Rolar entre os golpes da habilidade")
	await frames(60)
	check(p.attack_serial == serial, "Rolar larga o resto da habilidade")

## Holding the button for the same time gives the same blows and the same hits.
func rhythm() -> void:
	var results: Dictionary = {}
	for rate in [30, 60, 120]:
		Engine.physics_ticks_per_second = rate
		Engine.max_physics_steps_per_frame = 16
		for id in ["adaga", "sword", "martelo"]:
			await fresh(id)
			var e: DungeonEnemy = foe(1.2)
			var starts: Array = []
			var hits: int = 0
			var serial: int = p.attack_serial
			var life: float = e.health
			var time: float = 0.0
			p.attack_held = true
			p.request_attack()
			while time < 6.0:
				if p.attack_serial != serial:
					serial = p.attack_serial
					starts.append(time - p.blow_clock)
				await physics_frame
				time += 1.0 / rate
				if e.health < life:
					hits += 1
					life = e.health
			p.attack_held = false
			results["%s %d" % [id, rate]] = [starts.size(), hits, 9000.0 - e.health, starts[-1] if not starts.is_empty() else 0.0]
	Engine.physics_ticks_per_second = 60
	for id in ["adaga", "sword", "martelo"]:
		var a: Array = results[id + " 30"]
		var b: Array = results[id + " 60"]
		var c: Array = results[id + " 120"]
		check(absi(a[0] - b[0]) <= 1 and absi(c[0] - b[0]) <= 1, "Mesmo ritmo a 30, 60 e 120 passos por segundo: %s dá %d, %d e %d golpes em 6 s" % [id, a[0], b[0], c[0]])
		if a[0] == b[0] and b[0] == c[0]:
			check(absf(a[3] - b[3]) < 0.06 and absf(c[3] - b[3]) < 0.06, "%s: o último golpe começa no mesmo instante (%.3f, %.3f, %.3f s)" % [id, a[3], b[3], c[3]])
		for r in [a, b, c]:
			check(r[1] == r[0] or r[1] == r[0] - 1, "%s: nenhum golpe perdido nem dobrado (%d golpes, %d acertos)" % [id, r[0], r[1]])

func breaking() -> void:
	await fresh()
	var e: DungeonEnemy = foe(1.3)
	p.request_attack()
	await until(phase_is(DungeonPlayer.Blow.CUT))
	p.request_attack()
	p.attack_held = true
	p.invulnerable = 0
	p.receive_damage(5, Vector3.LEFT)
	check(p.swing == null and p.attack_timer == 0 and p.attack_wait == 0 and p.attack_buffer == 0 and not p.attack_held and p.combo_step == -1, "Tomar um golpe limpa o que estava em curso")
	var life: float = e.health
	await frames(40)
	check(e.health == life and p.attack_timer == 0, "Golpe interrompido não acerta depois")
	p.request_attack()
	check(p.combo_step == 0, "Depois do tombo a sequência recomeça do primeiro")
	await until(phase_is(DungeonPlayer.Blow.CUT))
	p.request_technique(0)
	p.health = 1
	p.invulnerable = 0
	p.bleeding = false
	p.die()
	check(p.swing == null and p.attack_timer == 0 and p.technique_buffer == 0 and p.combo_step == -1 and p.combo_state().is_empty(), "Morrer no meio do golpe limpa tudo")
	life = e.health
	await frames(20)
	check(e.health == life, "Morto não acerta ninguém")
	game.ended = false
	game.ui.hide_panels()
	paused = false
	p.health = p.max_health

## Every weapon goes through its whole sequence, in the breath of a new adventurer.
func weapons() -> void:
	var wrong: Array = []
	var tired: Array = []
	for id in [""] + Items.DATA.keys().filter(func(k): return Items.DATA[k].has("style") and str(Items.DATA[k]["style"]) != "shoot"):
		await fresh(id)
		game.apply_attributes(true)
		p.request_attack()
		p.attack_held = true
		var count: int = p.combo_steps.size()
		for s in p.combo_steps:
			if not p.animator.has_animation(s["animacao"]):
				wrong.append(id + ": " + str(s["animacao"]))
		if not await until(func(): return p.combo_step == count - 1, 600) or not await until(func(): return p.attack_timer <= 0 or p.combo_step == 0 and count > 1, 600):
			tired.append(id)
		p.attack_held = false
	check(wrong.is_empty(), "Toda sequência usa animações que existem " + str(wrong))
	check(tired.is_empty(), "Toda arma completa a sequência no fôlego de um aventureiro novo " + str(tired))
