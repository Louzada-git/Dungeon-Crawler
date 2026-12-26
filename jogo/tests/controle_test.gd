extends SceneTree
# The gamepad: walks, fights and goes through every window with simulated
# events, never touching the mouse.
#   godot --headless --fixed-fps 60 --path . -s res://tests/controle_test.gd -- --seed=777
var game: DungeonGame
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("TEST FAIL: ", text)

func frames(n: int = 3) -> void:
	for i in n:
		await process_frame

func button(code: JoyButton, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = code
	e.pressed = pressed
	e.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: JoyButton) -> void:
	button(code, true)
	await frames(2)
	button(code, false)
	await frames(2)

func axis(which: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = which
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func stick(side: String, v: Vector2) -> void:
	axis(JOY_AXIS_LEFT_X if side == "left" else JOY_AXIS_RIGHT_X, v.x)
	axis(JOY_AXIS_LEFT_Y if side == "left" else JOY_AXIS_RIGHT_Y, v.y)

func key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)

## Walks through a window until `wanted` says yes; every option must be reachable.
func reach(wanted: Callable, limit: int = 120) -> bool:
	var nav: UiPadNav = game.gamepad.nav
	var seen: Dictionary = {}
	var queue: Array = [nav.current]
	while not queue.is_empty() and seen.size() < limit * 4:
		var c: Control = queue.pop_front()
		if c == null or seen.has(c):
			continue
		seen[c] = true
		if wanted.call(c):
			nav._pick(c)
			return true
		for way in UiPadNav.WAYS.values():
			queue.append(nav.neighbour(c, way, nav.options()))
	return false

## Options of the open window the directions never get to.
func lost() -> Array:
	var nav: UiPadNav = game.gamepad.nav
	var seen: Dictionary = {}
	var queue: Array = [nav.current]
	var all: Array[Control] = nav.options()
	while not queue.is_empty():
		var c: Control = queue.pop_front()
		if c == null or seen.has(c):
			continue
		seen[c] = true
		var list: ScrollContainer = UiPadNav.scroll_of(c)
		if list:
			list.ensure_control_visible(c)
			await process_frame
		for way in UiPadNav.WAYS.values():
			queue.append(nav.neighbour(c, way, all))
	return all.filter(func(c): return not seen.has(c)).map(func(c): return c.text if c is Button else str(c))

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://teste_controle.json"
	game.knowledge_path = "user://teste_controle_mapa.json"
	game.settings_path = "user://teste_controle.cfg"
	for path in [game.save_path, game.knowledge_path, game.settings_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	root.add_child(game)
	await frames(10)
	var ui: DungeonUI = game.ui
	var pad: Gamepad = game.gamepad
	var nav: UiPadNav = pad.nav
	var p: DungeonPlayer = game.player

	# --- device and new adventurer
	check(not pad.active, "Começa com teclado e mouse")
	# --seed goes straight to the game: open the title and what follows it here.
	game.title_open = true
	ui.show_title(false)
	await frames()
	button(JOY_BUTTON_A, true)
	button(JOY_BUTTON_A, false)
	await frames()
	check(pad.active and nav.current != null, "O primeiro botão acorda o controle e mostra a escolha")
	check(game.title_open, "O primeiro botão não aperta nada")
	check(nav.current is Button and nav.current.name == "Botao_continuar", "Título: a escolha está em Começar")
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(nav.current.name == "Botao_sair", "Título: desce para Sair")
	await tap(JOY_BUTTON_B)
	check(game.title_open, "Título: B não faz nada")
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_A)
	await frames()
	check(not game.title_open and ui.creation_panel.visible, "A começa e abre a criação de personagem")
	check((await lost()).is_empty(), "Criação: dá para chegar em tudo: %s" % str(await lost()))
	var left: int = ui.creation_panel.total - ui.creation_panel.spent()
	for i in left:
		check(await reach(func(c): return c in ui.creation_panel.plus_buttons.values()), "Chega num botão de mais")
		await tap(JOY_BUTTON_A)
	check(ui.creation_panel.spent() == ui.creation_panel.total, "A distribui os pontos")
	check(await reach(func(c): return c == ui.creation_panel.weapon_buttons["machado"]), "Chega no machado")
	await tap(JOY_BUTTON_A)
	check(ui.creation_panel.weapon == "machado", "A escolhe a arma")
	await tap(JOY_BUTTON_START)
	check(not game.choosing_character and game.inventory.equipped == "machado", "Menu começa a partida")
	check(not paused, "Começou sem pausa")

	# --- walking
	for e in game.enemies:
		e.set_physics_process(false)
	var from: Vector3 = p.position
	for way in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
		stick("left", way)
		await frames(20)
	check(p.position.distance_to(from) > 0.05 or p.velocity.length() > 0.5, "O analógico anda")
	stick("left", Vector2(0.45, 0))
	await frames(20)
	var slow: float = pad.pace()
	stick("left", Vector2(1, 0))
	await frames(5)
	check(slow < 0.6 and pad.pace() == 1.0, "Analógico pela metade anda devagar")
	await tap(JOY_BUTTON_LEFT_STICK)
	check(pad.running, "L3 corre")
	stick("left", Vector2.ZERO)
	await frames()
	check(not pad.running, "Soltar o analógico para de correr")
	await tap(JOY_BUTTON_RIGHT_STICK)
	check(p.sneaking, "R3 agacha")
	await tap(JOY_BUTTON_RIGHT_STICK)
	check(not p.sneaking, "R3 levanta")

	# --- fighting
	var foe: DungeonEnemy = game.enemies.filter(func(e): return e.alive and not e.boss and not e.disguised)[0]
	var weapon_reach: float = float(game.sheet.weapon_stats("machado").get("range", 1.5))
	var way3: Vector3 = Vector3.ZERO
	for angle in 16:
		var d: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * angle / 16)
		if game.clear_line(foe.position, foe.position + d * 2.4) and game.layout.is_floor(game.layout.to_cell(foe.position + d * 2.4)):
			way3 = d
			break
	p.position = foe.position + way3 * (weapon_reach * 0.8 + 0.3)
	p.facing = way3.rotated(Vector3.UP, 0.3) * -1.0
	game.camera_rig.snap()
	await frames(5)
	foe.visible = true  # its own step, turned off here, shows it when near
	var life: float = foe.health
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(2)
	check(p.attack_held, "RT segura o golpe")
	check(p.facing.angle_to(-way3) < 0.15, "O golpe vira para o monstro perto da linha")
	await frames(70)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(2)
	check(not p.attack_held, "Soltar RT para de bater")
	check(foe.health < life, "O golpe do controle acerta")
	await frames(60)
	# The stick points where it wants, away from the monster.
	stick("right", Vector2(0, -1))
	await frames()
	var up: Vector3 = game.camera_rig.move_direction(Vector2(0, -1))
	foe.position = p.position - up * 3.0
	check(pad.aim(p.facing).angle_to(up) < 0.05, "Analógico direito aponta o golpe")
	stick("right", Vector2.ZERO)
	foe.position = p.position + up.rotated(Vector3.UP, 0.9) * 2.0
	p.facing = up
	axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await frames(4)
	check(p.aiming, "LT levanta a guarda")
	check(p.facing.angle_to((foe.position - p.position).normalized()) < 0.2, "Na guarda, encara o monstro perto")
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await frames(30)
	p.stamina = p.max_stamina
	p.cooldown = 0
	button(JOY_BUTTON_A, true)
	await frames(1)
	button(JOY_BUTTON_A, false)
	await frames(2)
	check(p.dodge_timer > 0, "A esquiva")
	await frames(50)

	# --- third person
	game.set_camera_mode(GameCamera.THIRD, false)
	var yaw: float = game.camera_rig.yaw
	stick("right", Vector2(1, 0))
	await frames(20)
	check(game.camera_rig.yaw < yaw - 0.3, "Em terceira pessoa o analógico direito vira a câmera")
	var pitch: float = game.camera_rig.pitch
	stick("right", Vector2(0, -1))
	await frames(8)
	check(game.camera_rig.pitch > pitch, "Analógico para cima olha para cima")
	stick("right", Vector2.ZERO)
	game.set_camera_mode(GameCamera.ISO, false)

	# --- habilidades and items on the bar
	for branch in ProficiencyTree.DATA:
		game.sheet.xp[branch] = ProficiencyTree.xp_for_level(12)
	var form: String = Techniques.forms_for("machado")[0]
	game.techniques.assign(0, form)
	p.stamina = p.max_stamina
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(game.techniques.remaining(form) > 0 or p.technique_buffer > 0, "RB usa a primeira habilidade")
	await frames(90)
	game.quick_bar.clear()
	game.quick_bar.assign(1, "bandage")
	game.quick_bar.assign(5, "ration")
	check(pad.quick_slot() == 1, "Barra: pula os espaços vazios")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(pad.quick_slot() == 5, "Direcional escolhe o próximo item")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(pad.quick_slot() == 1, "Dá a volta na barra")
	await tap(JOY_BUTTON_DPAD_LEFT)
	p.food = 30.0
	var rations: int = game.inventory.count("ration")
	await tap(JOY_BUTTON_DPAD_UP)
	check(game.inventory.count("ration") == rations - 1 and p.food > 30.0, "Direcional para cima come a ração")

	# --- backpack and a chest
	for e in game.enemies:
		e.aggro = false
	for id in ["arco", "couro", "gema", "unguento", "flecha", "peixe", "coin", "ore"]:
		game.inventory.add(id, 1)
	var chest: Dictionary = game.add_loot("Baú de teste", game.layout.to_cell(p.position), {"ore": 3, "gema": 2}, true, "teste_controle")
	ui.open_inventory(chest)
	await frames()
	check(nav.current is UiItemRow and nav.current.list == ui.inventory.loot_list, "Baú aberto: a escolha começa nele")
	check((await lost()).is_empty(), "Mochila: dá para chegar em tudo: %s" % str(await lost()))
	var id0: String = nav.current.item_id
	var had: int = game.inventory.count(id0)
	await tap(JOY_BUTTON_A)
	check(game.inventory.count(id0) > had and not chest["items"].has(id0), "A pega a pilha")
	check(nav.current != null and nav._alive(nav.current), "A escolha continua num lugar que existe")
	await tap(JOY_BUTTON_Y)
	check(chest["items"].is_empty(), "Y pega tudo")
	check(await reach(func(c): return c is UiItemRow and c.item_id == "couro"), "Chega na armadura")
	await tap(JOY_BUTTON_A)
	check(game.inventory.armor == "couro", "A veste a armadura")
	check(await reach(func(c): return c is UiItemRow and c.item_id == "gema"), "Chega na gema")
	await tap(JOY_BUTTON_X)
	check(ui.inventory.menu.visible, "X abre as opções do item")
	var menu: PopupMenu = ui.inventory.menu
	check(menu.get_focused_item() >= 0, "As opções já abrem com uma escolhida")
	await tap(JOY_BUTTON_A)
	check(not menu.visible and game.quick_bar.slot_of("gema") >= 0, "A escolhe a opção (pôr na barra)")
	check(await reach(func(c): return c is UiHotbar.SlotButton and c.index == game.quick_bar.slot_of("gema")), "Chega na barra pela mochila")
	await tap(JOY_BUTTON_X)
	check(game.quick_bar.slot_of("gema") < 0, "X tira da barra")
	check(await reach(func(c): return c is UiItemRow and c.item_id == "gema"), "Volta para a gema")
	await tap(JOY_BUTTON_X)
	await tap(JOY_BUTTON_B)
	check(not menu.visible and ui.inventory.is_open, "B fecha só as opções")

	# --- the other windows
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(ui.tech_window.visible and not ui.inventory.is_open and paused, "RB passa para as habilidades, com o jogo parado")
	check((await lost()).is_empty(), "Habilidades: dá para chegar em tudo: %s" % str(await lost()))
	check(await reach(func(c): return c is Button and c.get_parent() == ui.tech_window.object_box), "Chega nos objetos")
	var objects: int = game.techniques.objects(ui.tech_window.selected).size()
	await tap(JOY_BUTTON_A)
	check(game.techniques.objects(ui.tech_window.selected).size() == objects + 1, "A põe o objeto na habilidade")
	check(await reach(func(c): return c is Button and c.get_parent() == ui.tech_window.assign_box), "Chega nos botões da barra")
	await tap(JOY_BUTTON_A)
	check(ui.tech_window.selected in game.techniques.bar, "A põe a habilidade na barra")
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(ui.prof_window.visible and not ui.tech_window.visible and paused, "RB passa para as proficiências")
	var first: Control = nav.current
	stick("left", Vector2(0, 1))
	await frames(150)
	stick("left", Vector2.ZERO)
	check(nav.current != first and UiPadNav.scroll_of(nav.current).scroll_vertical > 100, "Segurar o analógico desce e rola a lista")
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(ui.health_panel.visible, "RB passa para a saúde")
	check((await lost()).is_empty(), "Saúde: dá para chegar em tudo: %s" % str(await lost()))
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(ui.map_panel.visible and not ui.health_panel.visible, "RB passa para o mapa")
	var zoom: float = ui.full_map.zoom
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames()
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	check(ui.full_map.zoom > zoom, "RT aproxima o mapa")
	stick("left", Vector2(1, 0))
	await frames(10)
	stick("left", Vector2.ZERO)
	check(ui.full_map.pan != Vector2.ZERO, "O analógico move o mapa")
	await tap(JOY_BUTTON_A)
	check(ui.full_map.pan == Vector2.ZERO, "A centraliza o mapa")
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(ui.inventory.is_open, "RB dá a volta e chega na mochila")
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	check(ui.health_panel.visible, "LB volta")
	await tap(JOY_BUTTON_B)
	await frames()
	check(nav.scope() == null and not paused, "B fecha e o jogo continua")
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(ui.map_panel.visible, "Direcional para baixo abre o mapa")
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(not ui.map_panel.visible and not paused, "E fecha")

	# --- merchant, relic, pause
	game.inventory.add("coin", 400)
	# A relic is used at once and never gets to the backpack.
	for id in game.shop_stock.keys():
		if Items.relic_of(id) != "":
			game.shop_stock.erase(id)
	ui.open_shop()
	await frames()
	check((await lost()).is_empty(), "Loja: dá para chegar em tudo: %s" % str(await lost()))
	check(await reach(func(c): return c is UiItemRow and c.list == ui.shop_window.stock_list), "Chega no que está à venda")
	var good: String = nav.current.item_id
	had = game.inventory.count(good)
	await tap(JOY_BUTTON_A)
	check(game.inventory.count(good) == had + 1, "A compra um")
	await tap(JOY_BUTTON_B)
	check(not ui.shop_window.visible and not paused, "B fecha a loja")
	ui.open_relics({"id": "teste", "type": "relicario", "node": null, "cell": Vector2i.ZERO}, ["sino", "vela", "dente"], 0)
	await frames(2)
	await tap(JOY_BUTTON_A)
	check(ui.relic_window.visible, "Relíquia: um botão apertado na luta não escolhe")
	await frames(50)
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(nav.current.name == "Pegar_vela", "Direcional anda nas relíquias")
	await tap(JOY_BUTTON_B)
	await tap(JOY_BUTTON_START)
	check(ui.pause_panel.visible and paused, "Menu pausa")
	check((await lost()).is_empty(), "Pausa: dá para chegar em tudo: %s" % str(await lost()))
	check(ui.vibration_button.visible, "Pausa mostra a opção de vibração")
	check(await reach(func(c): return c == ui.vibration_button), "Chega na vibração")
	await tap(JOY_BUTTON_A)
	check(not pad.vibration and ui.vibration_button.text.contains("desligada") and game.load_setting("controle", "vibracao", true) == false, "A vibração desliga e fica guardada")
	await tap(JOY_BUTTON_START)
	check(not ui.pause_panel.visible and not paused, "Menu de novo continua")

	# --- names of the buttons
	check(Gamepad.brand_of("Sony Interactive Entertainment DualSense Wireless Controller") == "ps" and Gamepad.brand_of("Nintendo Switch Pro Controller") == "nintendo" and Gamepad.brand_of("Xbox Series X Controller") == "xbox", "Reconhece a marca do controle")
	check(game.technique_key_name(0) == "RB", "A habilidade mostra o botão")
	check(ui.controls_box.find_children("*", "UiPadGlyph", true, false).size() > 15 or ui.controls_box.get_child_count() == DungeonUI.PAD_ROWS.size() * 2, "A lista de controles é a do controle")
	await key(KEY_X)
	check(not pad.active and game.technique_key_name(0) == "Q" and ui.controls_box.get_child_count() == DungeonUI.HELP_ROWS.size() * 2, "Uma tecla volta tudo para o teclado")
	check(Input.mouse_mode != Input.MOUSE_MODE_HIDDEN, "O cursor volta")

	# --- pad let go of in the middle, and death
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(2)
	pad._on_connection(0, false)
	await frames()
	check(ui.pause_panel.visible and not p.attack_held, "Controle desligado no meio da luta pausa o jogo")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await tap(JOY_BUTTON_B)
	await frames()
	check(not paused, "Ligou de novo e continuou")
	game.end_run(false)
	await frames(2)
	await tap(JOY_BUTTON_A)
	check(is_instance_valid(game) and ui.ending_panel.visible, "Na morte, o botão da esquiva não recomeça sem querer")
	await tap(JOY_BUTTON_B)
	check(ui.ending_panel.visible, "B não fecha a tela de morte")

	print("RESULT CONTROLE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
