extends Node3D
class_name DungeonGame
## Game root: builds the current floor from its description, owns the
## expedition state and wires the systems in scripts/systems/.
##
## Two modes:
## - labyrinth (normal game): floors generated from a seed; stairs between
##   floors; the shelter on floor 1 saves; death restarts the same labyrinth
##   and keeps the explored map (decision of 13/10/2026).
## - fixed world (data/mundos/cisternas.json): used by the automated tests.

const KNOWLEDGE_PATH := "user://conhecimento.json"
const KNOWLEDGE_VERSION := 2

var sound: GameAudio
var aim_marker: AimMarker
var save_path: String = "user://expedicao_v1.json"
var knowledge_path: String = KNOWLEDGE_PATH
var inventory := InventoryData.new()
## The adventurer of this run: attributes and proficiencies.
var sheet := CharacterSheet.new()
## Habilidades set up by the player (objetos in slots, bar of 4, recharges).
var techniques := TechniqueBook.new()
## Quick bar, keys 1 to 9: any item in any slot.
var quick_bar := QuickBar.new()
## Keys of the habilidade bar, chosen by the player (user settings); never the number row.
var technique_keys: Array = []
var gamepad: Gamepad
## True while the "new adventurer" panel waits for the player.
var choosing_character: bool = false
var layout: DungeonLayout
var player: DungeonPlayer
var camera: Camera3D
var camera_rig: GameCamera
## Third person: whether the cursor should be captured right now (see update_cursor).
var cursor_captured: bool = false
var ui: DungeonUI
var world_root: Node3D
var stairs_sign: Label3D
var enemies: Array[DungeonEnemy] = []
var containers: Array[Dictionary] = []
var discovered: Dictionary = {}
var camp_position: Vector3
var kills: int = 0
var hits_received: int = 0
var won: bool = false
var ended: bool = false
var last_discover: Vector2i = Vector2i(-99, -99)
var message_text: String = "Mate o carcereiro. Ele está no fundo."
var message_time: float = 8.0
var test_mode: bool = false
# Labyrinth state
var generated: bool = false
var labyrinth_seed: int = 0
var current_floor: int = 1
var deepest: int = 1
var floor_states: Dictionary = {}
## Floor descriptions already generated in this session (floor -> description):
## going back up or down does not generate them again. Never changed after
## generation, so they are kept as they are.
var floor_descriptions: Dictionary = {}
var knowledge: Dictionary = {}
## Fractions of missed ammunition still owed to the floor (see Projectile._fall).
var ammo_recovery: Dictionary = {}
## Ammunition picked on the quick bar; used whenever the weapon fires it.
var chosen_ammo: String = ""
## The merchant of this floor (ShopSystem) and what he has to sell.
var merchant: Node3D
var shop_stock: Dictionary = {}
var _skip_load: bool = false
## Relics of this run, and the maximum life paid to blood altars.
var relics := Relics.new()
var blood_paid: int = 0
## What already happened on this floor: broken pieces, used altars, finished
## ambushes (id -> true). Kept with the floor's state.
var marks: Dictionary = {}
var breakables: Array[Dictionary] = []
var features: Array[Dictionary] = []
var encounters: Encounters
## Damage numbers over the monsters (pause menu).
var show_numbers: bool = true
## The title screen is up: the game waits behind it.
var title_open: bool = false
## Set before reloading the scene, to go straight to the new adventurer.
static var skip_title: bool = false
## Why the last save was set aside, told once the game is up again.
static var refused_note: String = ""
## PlayStation-style filter (pause menu); preference kept in settings_path.
var psx: PsxFilter
var settings_path: String = "user://configuracoes.cfg"

func _ready() -> void:
	TranslationServer.set_locale("pt_BR")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	test_mode = "--test" in args or "--capture" in args
	generated = not test_mode
	if test_mode:
		save_path = "user://teste_base_v1.json"
	if "--test-labirinto" in args:
		save_path = "user://teste_labirinto.json"
		knowledge_path = "user://teste_conhecimento.json"
	get_tree().auto_accept_quit = false
	InputSetup.configure()
	if test_mode or "--test-labirinto" in args:
		settings_path = "user://teste_configuracoes.cfg"
	psx = PsxFilter.new()
	psx.name = "FiltroPSX"
	psx.strength = int(load_setting("video", "psx_forca", 1 if load_setting("video", "psx", true) else 0))
	psx.enabled = psx.strength > 0
	add_child(psx)
	show_numbers = load_setting("jogo", "numeros", true)
	gamepad = Gamepad.new(self)
	# Progression is off in the fixed test world so its exact numbers stay put.
	sheet.enabled = generated
	if generated:
		message_text = start_tip()
		_choose_seed(args)
		layout = DungeonLayout.new(floor_description(current_floor))
	else:
		layout = DungeonLayout.new()
	camp_position = layout.to_world(layout.camp)
	sound = GameAudio.new()
	add_child(sound)
	sound.set_region(str(region()["id"]))
	WorldBuilder.environment(self)
	WorldBuilder.build(self)
	inventory.on_relic = take_relic
	inventory.add("sword")
	inventory.add("ration", 3)
	inventory.add("bandage", 3)
	inventory.equip("sword")
	quick_bar.defaults("sword")
	load_technique_keys()
	get_tree().node_added.connect(_on_node_added)
	player = DungeonPlayer.new()
	player.game = self
	add_child(player)
	player.position = layout.to_world(layout.spawn)
	apply_attributes(true)
	camera_rig = GameCamera.new()
	camera_rig.target = player
	add_child(camera_rig)
	camera = camera_rig.camera
	var light := OmniLight3D.new()
	player.add_child(light)
	light.name = "Lampiao"
	light.position = Vector3(0.25, 1.75, 0.2)
	light.shadow_enabled = true
	light.shadow_bias = 0.08
	lamp = light
	player.add_child(BlobShadow.new(0.42))
	refresh_lamp()
	aim_marker = AimMarker.new()
	add_child(aim_marker)
	encounters = Encounters.new()
	encounters.game = self
	add_child(encounters)
	setup_content()
	if generated:
		discovered = knowledge.get(current_floor, {})
		knowledge[current_floor] = discovered
	ui = DungeonUI.new()
	ui.game = self
	add_child(ui)
	add_child(UiPadNav.new(self, gamepad))
	add_child(gamepad)
	gamepad.changed.connect(ui.on_device_changed)
	add_child(HitboxDebug.new(self))
	inventory.changed.connect(on_inventory_changed)
	quick_bar.changed.connect(ui.update_hud)
	set_camera_mode(str(load_setting("video", "camera", GameCamera.ISO)), false)
	sheet.level_up.connect(ui.on_level_up)
	sheet.perk_unlocked.connect(ui.on_perk_unlocked)
	var loaded: bool = false
	if not test_mode and not _skip_load and FileAccess.file_exists(save_path):
		loaded = load_game()
		if not loaded:
			# Never play on top of a half-read save: set it aside and start over
			# from the backup or from what the player knows of the labyrinth.
			SaveSystem.set_aside(save_path)
			refused_note = "O save estava com defeito. Guardei uma cópia dele e comecei outro. O mapa continua o mesmo."
			get_tree().reload_current_scene.call_deferred()
			return
	if refused_note != "":
		message(refused_note, 9)
		refused_note = ""
	var playing: bool = generated and not _skip_load and not "--test-labirinto" in args
	if playing and not skip_title:
		title_open = true
		ui.show_title(loaded)
	elif playing and not loaded:
		choose_character()
	skip_title = false
	Warmup.run(self)
	discover()
	if test_mode:
		call_deferred("run_test_mode")
	elif "--test-labirinto" in args:
		call_deferred("run_labyrinth_tests")

## The region of the floor being played.
func region() -> Dictionary:
	return Regions.of(current_floor)

var lamp: OmniLight3D

## The lamp at the belt: the light the adventurer always has.
## Bodies stand on a round shadow of fixed size (BlobShadow). The lamp hangs
## from the adventurer, so a shadow cast by it is huge and changes at every step.
func _on_node_added(node: Node) -> void:
	if not node is GeometryInstance3D or node is BlobShadow:
		return
	var up: Node = node.get_parent()
	while up and up != self:
		if up is DungeonPlayer or up is DungeonEnemy:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return
		up = up.get_parent()

func refresh_lamp() -> void:
	if lamp == null:
		return
	lamp.light_color = Regions.color(region()["lampiao"])
	lamp.light_energy = 1.35 * (1.0 + relics.sum("luz") * 0.4)
	lamp.omni_range = 8.5 * (1.0 + relics.sum("luz"))

func choose_character() -> void:
	choosing_character = true
	ui.show_creation()

## From the title: go on with the run, or make an adventurer for a new one.
func start_tip(pad: bool = false) -> String:
	if pad:
		return "%s abre a mochila e as outras janelas, %s mostra os controles." % [gamepad.label("back"), gamepad.label("start")]
	return "I abre a mochila, T as habilidades, Esc mostra os controles."

func leave_title(loaded: bool) -> void:
	title_open = false
	get_tree().paused = false
	if loaded:
		announce_region()
	else:
		choose_character()

## The name of the region (or of the floor) across the screen.
func announce_region() -> void:
	if not generated or ui == null:
		return
	if Regions.bottomless(current_floor):
		ui.big_title("Sem fundo", "Andar %d" % current_floor)
	elif Regions.opens(current_floor):
		ui.big_title(str(region()["nome"]), "Andar %d" % current_floor)
	else:
		ui.big_title(str(region()["nome"]), "Andar %d" % current_floor)

func announce_boss(boss_enemy: DungeonEnemy) -> void:
	ui.big_title(boss_enemy.display_name(), "guarda do %dº andar" % current_floor if not boss_enemy.stats.get("final", false) else "quem alimenta o fogo")
	sound.play_at("rugido", boss_enemy.global_position, 1.0)

## A tip shown the first time something happens, once per player.
func hint(id: String, text: String) -> void:
	if test_mode or load_setting("dicas", id, false):
		return
	save_setting("dicas", id, true)
	message(text, 6)

## A monster that comes during play (ambush, guard, Carpideira).
func spawn_enemy(kind: String, pos: Vector3, level: int, with_loot: bool = false) -> DungeonEnemy:
	var enemy := DungeonEnemy.new()
	enemy.game = self
	enemy.enemy_id = enemies.size()
	enemy.uid = "chegou_%d_%d" % [Time.get_ticks_msec(), enemies.size()]
	enemy.kind = kind
	enemy.level = level
	enemy.summoned = true
	enemy.loot = with_loot
	enemy.position = pos
	add_child(enemy)
	enemies.append(enemy)
	return enemy

## Último suspiro: once per floor, the blow that would kill leaves a third of the life.
func spare_life() -> bool:
	if not relics.on("ultimo") or marks.has("ultimo_suspiro"):
		return false
	marks["ultimo_suspiro"] = true
	player.health = player.max_health / 3.0
	player.invulnerable = 1.5
	player.bleeding = false
	player.burning = 0
	Danger.burst(self, player.global_position, 2.5, 10.0, false)
	message("O Último suspiro te salvou.", 3)
	return true

func load_setting(section: String, key: String, fallback: Variant) -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return fallback
	return cfg.get_value(section, key, fallback)

func save_setting(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value(section, key, value)
	cfg.save(settings_path)

## "iso" (isometric, the default) or "terceira" (third person behind the
## character, turned by the mouse). Switches the camera, the front walls (whole
## in third person), the fog and the cursor, and remembers the choice.
func set_camera_mode(value: String, remember: bool = true) -> void:
	var third: bool = value == GameCamera.THIRD
	if third and not camera_rig.third_person():
		camera_rig.look_along(player.facing if player else Vector3.FORWARD)
	camera_rig.set_mode(value)
	camera = camera_rig.camera
	WorldBuilder.apply_view(world_root, third)
	WorldBuilder.slice_shadow(self, third)
	var env_node = get_node_or_null("Ambiente")
	if env_node and env_node.environment:
		env_node.environment.fog_enabled = third
		WorldBuilder.backdrop(env_node.environment, region(), third)
	if remember:
		save_setting("video", "camera", camera_rig.mode)
	update_cursor()
	if ui:
		ui.on_camera_mode()

func third_person() -> bool:
	return camera_rig != null and camera_rig.third_person()

## Third person: the mouse turns the camera (cursor captured) unless a window,
## a menu or Alt needs the cursor. Called every frame by the HUD, which keeps
## running while the game is paused (inventory, map, pause menu).
func update_cursor() -> void:
	cursor_captured = third_person() and not ended and not choosing_character and not title_open and ui != null and not ui.cursor_needed()
	var wanted: Input.MouseMode = Input.MOUSE_MODE_CAPTURED if cursor_captured else (Input.MOUSE_MODE_HIDDEN if gamepad.active else Input.MOUSE_MODE_VISIBLE)
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and third_person() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_rig.look(event.relative)

## Turns the PlayStation-style filter on or off and remembers the choice.
func set_psx(on: bool) -> void:
	set_psx_strength(maxi(1, psx.strength) if on else 0)

## 0 off, 1 soft, 2 strong.
func set_psx_strength(value: int) -> void:
	psx.set_strength(value)
	save_setting("video", "psx", value > 0)
	save_setting("video", "psx_forca", value)

## Seed and floor: from --seed=N, from the expedition save, from the knowledge
## kept after a death, or a new random labyrinth.
func _choose_seed(args: PackedStringArray) -> void:
	for arg in args:
		if arg.begins_with("--seed="):
			labyrinth_seed = int(arg.substr(7))
			_skip_load = true
			return
	if FileAccess.file_exists(save_path):
		var raw = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if raw is Dictionary and raw.get("version") == SaveSystem.VERSION and raw.get("mode") == "labirinto":
			labyrinth_seed = int(raw.get("seed", 0))
			current_floor = maxi(1, int(raw.get("floor", 1)))
			# Broken pieces and used altars change what is built.
			marks = SaveSystem.parse_marks(raw.get("marks"))
			return
	if FileAccess.file_exists(knowledge_path):
		var known = JSON.parse_string(FileAccess.get_file_as_string(knowledge_path))
		if known is Dictionary and int(known.get("version", 1)) < KNOWLEDGE_VERSION:
			# The labyrinth of older versions was another one: only the
			# habilidades the player had set up still mean something.
			techniques.restore(known.get("tecnicas", {}), false)
		elif known is Dictionary and known.has("seed"):
			labyrinth_seed = int(known["seed"])
			knowledge = SaveSystem.parse_knowledge(known.get("knowledge", {}))
			deepest = int(known.get("deepest", 1))
			# How the habilidades were set up is knowledge: the next adventurer remembers it (the bar starts empty).
			techniques.restore(known.get("tecnicas", {}), false)
			message_text = "Mesmo labirinto, do começo."
			return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	labyrinth_seed = rng.randi_range(1, 999999999)

## Limits that come from the attributes. fill = start at full health and stamina.
func apply_attributes(fill: bool) -> void:
	inventory.capacity = sheet.capacity()
	inventory.comfort = sheet.comfort()
	if player:
		player.max_health = maxf(20.0, sheet.max_health() + relics.sum("vida") - blood_paid)
		player.max_stamina = sheet.max_stamina() + relics.sum("folego")
		if fill:
			player.health = player.max_health
			player.stamina = player.max_stamina
		else:
			player.health = minf(player.health, player.max_health)
			player.stamina = minf(player.stamina, player.max_stamina)
	refresh_lamp()
	if ui:
		ui.update_hud()

## Called by the "new adventurer" panel: attributes and, in "arma", the
## starting weapon (any weapon id, "" for bare fists) instead of the sword.
func start_character(values: Dictionary) -> void:
	sheet.reset(values)
	if values.has("arma"):
		choose_weapon(str(values["arma"]))
	apply_attributes(true)
	choosing_character = false
	announce_region()
	message("I abre a mochila, T as habilidades, Esc mostra os controles.", 7)

## Swaps the starting sword for the chosen weapon (bows and crossbows come with
## ammunition); the weapon takes the sword's place in the quick bar.
func choose_weapon(id: String) -> void:
	if id != "" and not Items.DATA.get(id, {}).has("style"):
		return
	var slot: int = quick_bar.slot_of("sword")
	if slot >= 0 and id != "sword":
		quick_bar.remove(slot)
		if id != "":
			quick_bar.assign(slot, id)
	if inventory.count("sword") > 0 and id != "sword":
		inventory.remove("sword", inventory.count("sword"))
	if id == "":
		inventory.unequip()
	else:
		if inventory.count(id) == 0:
			inventory.add(id)
		var ammo: String = str(Items.DATA[id].get("ammo", ""))
		if ammo != "" and inventory.count(ammo) == 0:
			inventory.add(ammo, UiCreationPanel.starting_ammo())
		inventory.equip(id)
	if player:
		player.refresh_weapon()

# --- habilidade keys ---------------------------------------------------------------

func load_technique_keys() -> void:
	technique_keys = InputSetup.TECHNIQUE_KEYS.duplicate()
	var saved = load_setting("teclas", "habilidades", [])
	if saved is Array:
		for i in mini(saved.size(), technique_keys.size()):
			var code = saved[i]
			if (code is int or code is float) and InputSetup.reserved(int(code)) == "" and not int(code) in technique_keys.slice(0, i):
				technique_keys[i] = int(code)

## Bar position used by a key, or -1.
func technique_slot_for_key(code: int) -> int:
	return technique_keys.find(code)

## Binds a key to bar position `slot`. Returns "" when done, else why not.
## A key already on another position swaps with it.
func set_technique_key(slot: int, code: int) -> String:
	if slot < 0 or slot >= technique_keys.size():
		return "Posição inválida."
	var why: String = InputSetup.reserved(code)
	if why != "":
		return "%s já é usada: %s." % [InputSetup.key_name(code), why]
	var other: int = technique_slot_for_key(code)
	if other >= 0 and other != slot:
		technique_keys[other] = technique_keys[slot]
	technique_keys[slot] = code
	save_setting("teclas", "habilidades", technique_keys.duplicate())
	if ui:
		ui.refresh_technique_keys()
	return ""

func technique_key_name(slot: int) -> String:
	if gamepad != null and gamepad.active and slot >= 0 and slot < Gamepad.TECHNIQUES.size():
		return gamepad.label(Gamepad.TECHNIQUES[slot])
	return InputSetup.key_name(int(technique_keys[slot])) if slot >= 0 and slot < technique_keys.size() else "?"

func on_dodged(amount: float) -> void:
	sheet.award("acrobacia", amount * 0.8, current_floor)

## A blow on the adventurer: what the guard held trains Bloqueio, what the armor absorbed trains its branch.
func on_hit_taken(blocked: float, absorbed: float) -> void:
	if blocked > 0:
		sheet.award("bloqueio", blocked * 0.8, current_floor)
	var branch: String = CharacterSheet.armor_branch(inventory.armor)
	if absorbed > 0 and branch != "":
		sheet.award(branch, absorbed, current_floor)

## A monster is hunting the adventurer: techniques cannot be changed now.
func in_combat() -> bool:
	if is_safe():
		return false
	for e in enemies:
		if e.alive and e.aggro:
			return true
	return false

## Each objeto in a habilidade trains the branch that gives it.
func on_technique_used(form_id: String) -> void:
	for id in techniques.objects(form_id):
		var branch: String = Techniques.object_branch(id)
		if branch != "":
			sheet.award(branch, Techniques.rule("xp_por_objeto", 1.5), current_floor)

## Running trains Atletismo, mostly when something is chasing.
func on_sprint(distance: float) -> void:
	if not sheet.enabled:
		return
	var chased: bool = false
	for e in enemies:
		if e.alive and e.aggro:
			chased = true
			break
	sheet.award("atletismo", distance * (0.15 if chased else 0.03), current_floor)

## Sneaking close to a monster that has not noticed you trains Furtividade (limited per monster).
func on_sneak_near(enemy, delta: float) -> void:
	if not sheet.enabled or enemy.sneak_budget <= 0:
		return
	var gain: float = minf(enemy.sneak_budget, 2.0 * delta * (1.0 + 0.25 * (enemy.level - 1)))
	enemy.sneak_budget -= gain
	sheet.award("furtividade", gain, enemy.level)

const LOCK_NAMES := ["", "simples", "média", "difícil", "de mestre"]

## Tries to open a locked chest with a lockpick. roll and break_roll: 0..1 to
## fix the dice (tests), -1 for random.
func attempt_lockpick(container: Dictionary, roll: float = -1.0, break_roll: float = -1.0) -> bool:
	var difficulty: int = int(container.get("lock", 0))
	if difficulty <= 0:
		return true
	var tool: String = lockpick_tool()
	if tool == "" and not relics.on("ladrao"):
		message("Fechadura %s. Falta uma gazua." % LOCK_NAMES[difficulty], 3)
		return false
	if relics.on("ladrao"):
		container.erase("lock")
		sheet.award("arrombamento", 6.0 * difficulty, current_floor)
		sound.play_at("clique", player.global_position, 0.8)
		message("Abriu.", 2)
		if ui:
			ui.open_inventory(container)
		return true
	var spec: Dictionary = Items.DATA[tool]["arrombar"]
	var tool_name: String = str(Items.info(tool).get("name", tool))
	var value: float = randf() if roll < 0 else roll
	var depth_scale: float = 1.0 + 0.25 * (current_floor - 1)
	if value < pick_chance_with(tool, difficulty):
		container.erase("lock")
		sheet.award("arrombamento", 12.0 * difficulty * depth_scale, current_floor)
		sound.play_at("loot", player.global_position, 0.7)
		if spec.get("sempre", false):
			inventory.remove(tool)
			message("Abriu. %s ficou presa na fechadura." % tool_name, 2.5)
		else:
			message("Abriu.", 2)
		if ui:
			ui.open_inventory(container)
		return true
	sheet.award("arrombamento", 3.0 * difficulty * depth_scale, current_floor)
	var snap: float = randf() if break_roll < 0 else break_roll
	if snap < sheet.pick_break_chance() * float(spec.get("quebra", 1.0)):
		inventory.remove(tool)
		message("%s quebrou. Restam %d." % [tool_name, inventory.count(tool)], 2.5)
	else:
		message("Não abriu. Tente de novo.", 2)
	if ui:
		ui.refresh_inventory()
	return false

## Containers and monsters from the floor description.
func setup_content() -> void:
	for entry in layout.world["containers"]:
		add_loot(str(tr(entry["name"])), DungeonLayout.cell(entry["cell"]), entry["items"], entry.get("chest", true), entry["id"], int(entry.get("lock", 0)))
	var index: int = 0
	for entry in layout.world["enemies"]:
		var enemy := DungeonEnemy.new()
		enemy.game = self
		enemy.enemy_id = index
		enemy.loot = true
		enemy.uid = entry["id"]
		enemy.kind = entry["type"]
		enemy.level = int(entry.get("level", 1))
		enemy.position = layout.to_world(DungeonLayout.cell(entry["cell"]))
		add_child(enemy)
		enemies.append(enemy)
		index += 1
	for entry in layout.world.get("traps", []):
		var trap := Trap.new()
		trap.game = self
		trap.kind = str(entry["type"])
		trap.time = float(entry.get("phase", 0.0)) * float(Trap.CYCLE[trap.kind])
		world_root.add_child(trap)
		trap.position = layout.to_world(DungeonLayout.cell(entry["cell"]))
	place_merchant()

## The merchant goes in the entrance room with a fresh stock for this floor
## (a saved stock replaces it afterwards, in apply_floor_state or the save).
func place_merchant() -> void:
	merchant = null
	shop_stock = ShopSystem.roll_stock(labyrinth_seed, current_floor, relics.owned)
	var cell: Vector2i = ShopSystem.merchant_cell(self)
	if cell.x < 0:
		return
	layout.pathfinder.set_point_solid(cell, true)
	merchant = WorldBuilder.merchant(self, layout.to_world(cell), ShopSystem.room_center(self))

func near_merchant() -> bool:
	return merchant != null and is_instance_valid(merchant) and player.position.distance_to(merchant.position) < ShopSystem.REACH

func add_loot(title: String, cell: Vector2i, items: Dictionary, chest: bool = true, id: String = "", lock: int = 0) -> Dictionary:
	return ContainerSystem.add(self, title, cell, items, chest, id, lock)

func _process(delta: float) -> void:
	if player == null or ui == null:
		return
	message_time = maxf(0, message_time - delta)
	if _mouse_attack and (not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or ui.any_panel()):
		_mouse_attack = false
		player.attack_held = false
	discover()
	for loot in containers:
		loot["ring"].visible = not loot["items"].is_empty()
	if merchant and is_instance_valid(merchant):
		# He talks with his hands to whoever stops by.
		var anim: AnimationPlayer = Visuals.animation(merchant.get_node("Corpo"))
		var doing: String = "falar" if near_merchant() else "idle"
		if anim and anim.current_animation != doing:
			anim.play(doing, 0.5)
	aim_marker.refresh(self)
	ui.update_hud(true)

## The held attack came from the mouse: letting go anywhere ends it.
var _mouse_attack: bool = false

func _unhandled_input(event: InputEvent) -> void:
	if ui == null or ended or choosing_character or title_open:
		return
	if event.is_action_pressed("inventory"):
		ui.toggle_inventory()
	elif event.is_action_pressed("map"):
		ui.toggle_map()
	elif event.is_action_pressed("escape"):
		ui.toggle_pause()
	elif event.is_action_pressed("save"):
		save_game()
	elif event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("sneak"):
		player.toggle_sneak()
	elif event.is_action_pressed("dodge"):
		player.request_dodge()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			player.request_attack()
			player.attack_held = true
			_mouse_attack = true
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_rig.zoom_by(-1.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_rig.zoom_by(1.5)

# --- exploration ---------------------------------------------------------------

func discover() -> void:
	var cell = layout.to_cell(player.position)
	if cell == last_discover:
		return
	last_discover = cell
	for x in range(cell.x - 5, cell.x + 6):
		for y in range(cell.y - 5, cell.y + 6):
			var p := Vector2i(x, y)
			if layout.is_floor(p) and p.distance_to(cell) <= 5.5 and clear_line(player.position, layout.to_world(p)):
				discovered[p] = true

## Marks every floor cell of this floor as explored (the sketched map item).
## Returns how many cells were new.
func reveal_floor() -> int:
	var added: int = 0
	for cell in layout.floors:
		if not discovered.has(cell):
			discovered[cell] = true
			added += 1
	return added

func clear_line(a: Vector3, b: Vector3) -> bool:
	if a.distance_squared_to(b) < 0.001:
		return true
	var query := PhysicsRayQueryParameters3D.create(a + Vector3(0, 0.8, 0), b + Vector3(0, 0.8, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func is_safe() -> bool:
	return layout.is_safe(player.position)

func has_shelter() -> bool:
	return layout.world.get("has_shelter", true)

## The boss of this floor (found once per floor: big floors have hundreds of
## monsters and the HUD asks every frame).
var _boss: DungeonEnemy

func boss() -> DungeonEnemy:
	if is_instance_valid(_boss) and not _boss.is_queued_for_deletion() and _boss.boss:
		return _boss
	_boss = null
	for e in enemies:
		if e.boss:
			_boss = e
			break
	return _boss

func boss_alive() -> bool:
	var b := boss()
	return b != null and b.alive

## Cell of the stairs down (null on a floor without them).
func stairs_down_cell() -> Variant:
	if layout.world.has("stairs_down"):
		return DungeonLayout.cell(layout.world["stairs_down"])
	return null

## Cell of the stairs up (null on the 1st floor).
func stairs_up_cell() -> Variant:
	if layout.world.get("stairs_up") != null:
		return DungeonLayout.cell(layout.world["stairs_up"])
	return null

func _near(cell: Variant, distance: float = 2.3) -> bool:
	return cell != null and player.position.distance_to(layout.to_world(cell)) < distance

## Fixed world only: the monster whose death is the goal ("guardian" in the world file).
func fixed_guardian() -> DungeonEnemy:
	var id: String = str(layout.world.get("guardian", ""))
	for e in enemies:
		if e.uid == id:
			return e
	return null

## Fixed world only: the guardian is dead, so going back to the shelter ends the run.
func fixed_goal_done() -> bool:
	var g := fixed_guardian()
	return not generated and g != null and not g.alive

func objective_text() -> String:
	if not generated:
		return "Volte ao abrigo" if fixed_goal_done() else "Mate o carcereiro"
	if boss_alive():
		return "Mate o guarda: %s" % boss().display_name()
	var reward: Dictionary = Features.find(self, "relicario")
	if not reward.is_empty() and reward["node"] != null:
		return "Escolha uma relíquia"
	if current_floor == Regions.last_floor() and not marks.has("final"):
		return "Passe por trás do forno"
	return "Desça ao %dº andar" % (current_floor + 1)

# --- floors ------------------------------------------------------------------------

func snapshot_floor() -> Dictionary:
	var cs: Array = []
	for c in containers:
		cs.append({"id": c["id"], "name": c["name"], "pos": c["pos"], "items": c["items"].duplicate(), "chest": c["chest"], "lock": int(c.get("lock", 0))})
	var es: Dictionary = {}
	for e in enemies:
		if e.summoned:
			continue
		es[e.uid] = {"health": e.health, "alive": e.alive, "pos": [e.position.x, e.position.z], "stuck": e.stuck.duplicate()}
	return {"containers": cs, "enemies": es, "shop": shop_stock.duplicate(), "marks": marks.duplicate()}

func apply_floor_state(state: Dictionary) -> void:
	for c in containers:
		c["node"].queue_free()
	containers.clear()
	for data in state.get("containers", []):
		var copy: Dictionary = data.duplicate(true)
		containers.append(copy)
		WorldBuilder.add_container(self, copy)
	if state.get("shop") is Dictionary:
		shop_stock = ShopSystem.clean_stock(state["shop"])
	var saved: Dictionary = state.get("enemies", {})
	for e in enemies:
		if saved.has(e.uid):
			SaveSystem.restore_enemy(e, saved[e.uid])
	refresh_reliquary()

## A guard already fallen leaves the reliquary standing until it is used.
func refresh_reliquary() -> void:
	if generated and boss() != null and not boss_alive():
		Features.raise_reliquary(self, false)

## Leaves the current floor for floor n. Going down arrives at the entrance of
## the new floor; going up arrives next to its stairs down.
func change_floor(n: int, going_down: bool) -> void:
	if not generated or n < 1:
		return
	if ui:
		ui.close_all()
	encounters.clear()
	floor_states[current_floor] = snapshot_floor()
	WorldBuilder.clear(self)
	current_floor = n
	deepest = maxi(deepest, n)
	marks = floor_states.get(n, {}).get("marks", {}).duplicate()
	layout = DungeonLayout.new(floor_description(n))
	camp_position = layout.to_world(layout.camp)
	WorldBuilder.build(self)
	setup_content()
	if floor_states.has(n):
		apply_floor_state(floor_states[n])
	discovered = knowledge.get(n, {})
	knowledge[n] = discovered
	if going_down:
		player.position = layout.to_world(layout.spawn)
	else:
		player.position = layout.to_world(_free_neighbour(stairs_down_cell()))
	player.reset_transients()
	camera_rig.snap()
	last_discover = Vector2i(-99, -99)
	discover()
	sound.play_at("step", player.global_position, 0.6)
	if going_down:
		message("%dº andar. %s" % [n, "%s está com a chave da descida." % boss().display_name() if boss_alive() else "O guarda deste andar já morreu."], 5)
		announce_region()
		if sound:
			sound.set_region(str(region()["id"]))
	else:
		if sound:
			sound.set_region(str(region()["id"]))
		message("%dº andar." % n, 3)
	refresh_lamp()
	# Every staircase is a safe point: the run is written on arrival.
	if generated and not _skip_load:
		save_game(false)

## Description of floor n of this labyrinth, generated once per session.
func floor_description(n: int) -> Dictionary:
	if not floor_descriptions.has(n):
		floor_descriptions[n] = LabyrinthGenerator.generate(labyrinth_seed, n)
	return floor_descriptions[n]

func _free_neighbour(cell: Vector2i) -> Vector2i:
	for d in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		var c: Vector2i = cell + d
		if layout.is_floor(c) and not layout.pathfinder.is_point_solid(c):
			return c
	return cell

# --- containers and items --------------------------------------------------------

func nearby_containers(reach: float = ContainerSystem.REACH) -> Array:
	return ContainerSystem.nearby(self, reach)

func nearest_container() -> Dictionary:
	return ContainerSystem.nearest(self)

func nearest_loot() -> Dictionary:
	return ContainerSystem.nearest_with_items(self)

func store_item(id: String, amount: int, container: Dictionary) -> int:
	return ContainerSystem.store(self, id, amount, container)

func drop_item(id: String, amount: int = 1) -> bool:
	return ContainerSystem.drop(self, id, amount)

func use_item(id: String) -> bool:
	return ItemUse.use(self, id)

## What the weapon fires now: the chosen ammunition if it fits and is in the
## backpack, else the first it takes that is in the backpack, else its main one
## ("" for weapons without ammunition).
func ammo_for(weapon: Dictionary) -> String:
	var list: Array = Items.ammo_list(weapon)
	if list.is_empty():
		return ""
	if chosen_ammo in list and inventory.count(chosen_ammo) > 0:
		return chosen_ammo
	for id in list:
		if inventory.count(id) > 0:
			return id
	return list[0]

## The lockpicking tool used next (Items.lockpicks order), "" when there is none.
func lockpick_tool() -> String:
	for id in Items.lockpicks():
		if inventory.count(id) > 0:
			return id
	return ""

## Chance of opening a lock of this difficulty with this tool.
func pick_chance_with(tool: String, difficulty: int) -> float:
	var spec: Dictionary = Items.DATA.get(tool, {}).get("arrombar", {})
	if spec.get("sempre", false):
		return 1.0
	return minf(0.98, sheet.pick_chance(difficulty) + float(spec.get("bonus", 0.0)))

## What E does here, decided in one place for the prompt and for the key:
## {"action": ..., "text": prompt, "container": ...}; {} when nothing.
## Actions: casa (fixed world, goal done), descansar, loja, subir, descer,
## descida_trancada, arrombar, sem_gazua, abrir, usar (altars, fountains...).
func interaction() -> Dictionary:
	if has_shelter() and player.position.distance_to(camp_position) < 1.6:
		if fixed_goal_done():
			return {"action": "casa", "text": "E   Ir embora"}
		return {"action": "descansar", "text": "E   Descansar e salvar"}
	if near_merchant():
		return {"action": "loja", "text": "E   Falar com o mercador"}
	var special: Dictionary = Features.near(self)
	if not special.is_empty():
		return {"action": "usar", "feature": special, "text": Features.prompt(self, special)}
	if generated:
		if _near(stairs_up_cell()):
			return {"action": "subir", "text": "E   Subir para o %dº andar" % (current_floor - 1)}
		if _near(stairs_down_cell()):
			if boss_alive():
				return {"action": "descida_trancada", "text": "E   Descida trancada. O guarda está com a chave"}
			if current_floor == Regions.last_floor() and not marks.has("final"):
				return {"action": "final", "text": "E   Passagem atrás do forno"}
			return {"action": "descer", "text": "E   Descer para o %dº andar" % (current_floor + 1)}
	var bait: DungeonEnemy = near_mimic()
	if bait != null:
		return {"action": "mimico", "enemy": bait, "text": "E   Vasculhar %s" % str(tr("RECIPIENTE_BAU")).to_lower()}
	var loot: Dictionary = nearest_container()
	if loot.is_empty():
		return {}
	var difficulty: int = int(loot.get("lock", 0))
	if difficulty > 0:
		var tool: String = lockpick_tool()
		if relics.on("ladrao"):
			return {"action": "arrombar", "container": loot, "text": "E   Abrir %s" % str(loot["name"]).to_lower()}
		if tool == "":
			return {"action": "sem_gazua", "container": loot, "text": "E   %s, trancado (fechadura %s). Falta uma gazua" % [loot["name"], LOCK_NAMES[difficulty]]}
		return {"action": "arrombar", "container": loot, "text": "E   Arrombar %s (fechadura %s, %d%% de chance)" % [str(loot["name"]).to_lower(), LOCK_NAMES[difficulty], roundi(pick_chance_with(tool, difficulty) * 100)]}
	var empty: bool = loot["items"].is_empty()
	return {"action": "abrir", "container": loot, "text": ("E   Abrir %s (vazio)" if empty else "E   Vasculhar %s") % str(loot["name"]).to_lower()}

## A mimic within reach that still passes for a chest.
func near_mimic() -> DungeonEnemy:
	for enemy in enemies:
		if enemy.disguised and enemy.alive and enemy.position.distance_to(player.position) < ContainerSystem.REACH and clear_line(player.position, enemy.position):
			return enemy
	return null

func interaction_text() -> String:
	return str(interaction().get("text", ""))

func interact() -> void:
	var what: Dictionary = interaction()
	match str(what.get("action", "")):
		"casa":
			won = true
			save_game(false)
			end_run(true)
		"descansar":
			player.stamina = player.max_stamina
			save_game(false)
			message("Jogo salvo.")
		"loja":
			if ui:
				ui.open_shop()
		"subir":
			change_floor(current_floor - 1, false)
		"descer":
			change_floor(current_floor + 1, true)
		"descida_trancada":
			message("Trancada. O guarda do andar está com a chave.", 3)
		"usar":
			Features.use(self, what["feature"])
		"final":
			ui.show_final_choice()
		"arrombar", "sem_gazua":
			attempt_lockpick(what["container"])
		"mimico":
			what["enemy"].reveal()
		"abrir":
			var loot: Dictionary = what["container"]
			sound.play_at("loot", player.global_position, 0.6)
			ui.open_inventory(loot)
			Visuals.play(Visuals.animation(loot["node"]), "open")

func on_inventory_changed() -> void:
	if player:
		player.refresh_weapon()

# --- combat ------------------------------------------------------------------

## Ends the blow under way at once, with every step of a habilidade (tests, shots).
func resolve_player_attack() -> void:
	Combat.resolve_player_attack(self)
	while player.auto_next(true) and player.next_step_now():
		Combat.resolve_player_attack(self)

## A shake; with a direction, the picture is pushed that way and swings back.
func camera_impact(strength: float, direction: Vector3 = Vector3.ZERO) -> void:
	camera_rig.impact(strength, direction)
	gamepad.rumble(strength * 3.0, strength * 4.0, 0.09 + strength * 0.4)

## A relic taken from a chest, a monster or the merchant works at once; one
## already carried turns into coins.
func take_relic(id: String, amount: int = 1) -> void:
	var extra: int = amount
	if relics.add(id):
		extra -= 1
		var before: float = player.max_health
		apply_attributes(false)
		# More maximum life comes already healed.
		if player.max_health > before:
			player.health += player.max_health - before
		sound.play_at("reliquia", player.global_position, 0.8)
		message("%s. %s" % [Relics.title(id), Relics.text(id)], 5)
	if extra > 0:
		var coins: int = extra * int(Relics.DATA.get("item", {}).get("repetida", 40))
		inventory.add("coin", coins)
		message("Você já tem %s. Virou %d vinténs." % [Relics.title(id), coins], 4)

func enemy_defeated(enemy: DungeonEnemy) -> void:
	kills += 1
	relics.on_kill(self, enemy)
	Uniques.on_kill(self, enemy)
	if not enemy.loot:
		return
	var title: String = str(tr("RECIPIENTE_DESPOJOS" if enemy.boss else "RECIPIENTE_PERTENCES"))
	var items: Dictionary = EnemyTypes.info(enemy.kind).get("loot", {}).duplicate()
	# The weapon of a guard comes only once per run.
	var prize: String = str(EnemyTypes.info(enemy.kind).get("unico", ""))
	if prize != "" and not marks.has("unico_" + prize):
		marks["unico_" + prize] = true
		items[prize] = 1
	if generated:
		Drops.monster(self, enemy, items)
	for ammo in enemy.stuck:
		items[ammo] = int(items.get(ammo, 0)) + int(enemy.stuck[ammo])
	enemy.stuck.clear()
	if relics.on("moedas") and items.has("coin"):
		items["coin"] = int(items["coin"]) * 2
	if not items.is_empty():
		add_loot(title, layout.to_cell(enemy.position), items, false)
	if enemy.boss:
		if is_instance_valid(stairs_sign):
			stairs_sign.modulate = Color("9fdc8f")
		camera_impact(0.2)
		message("%s morreu. Pegue sua relíquia." % enemy.display_name(), 6)
		if generated:
			Features.raise_reliquary(self)
	elif not items.is_empty():
		message("%s para pegar o que ele deixou." % gamepad.say("E", "x"), 2)

func flash_damage() -> void:
	ui.damage_flash()
	gamepad.rumble(0.5, 0.9, 0.22)

# --- flow ----------------------------------------------------------------------

func message(text: String, duration: float = 4.0) -> void:
	message_text = text
	message_time = duration
	if ui:
		ui.update_hud()

func end_run(success: bool) -> void:
	if ended:
		return
	ended = true
	if not success:
		# Death ends the run: its save goes, what the player learned stays.
		SaveSystem.erase(save_path)
		write_knowledge()
	ui.show_ending(success)

func save_game(notify_user: bool = true) -> bool:
	if notify_user and generated and in_combat():
		message("Não dá para salvar com monstro por perto.", 2.5)
		return false
	var ok: bool = SaveSystem.write(self, notify_user)
	if ok:
		write_knowledge()
	return ok

func load_game() -> bool:
	return SaveSystem.read(self)

func valid_save(raw) -> bool:
	return SaveSystem.valid(self, raw)

## Knowledge kept across deaths: seed, explored map per floor, deepest floor.
func write_knowledge() -> void:
	if not generated:
		return
	var file := FileAccess.open(knowledge_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"version": KNOWLEDGE_VERSION, "seed": labyrinth_seed, "deepest": deepest, "knowledge": SaveSystem.pack_knowledge(knowledge), "tecnicas": {"configs": techniques.configs.duplicate(true)}}))
		file.close()

## After a death: same labyrinth from the start, knowledge kept.
func restart_same() -> void:
	get_tree().paused = false
	skip_title = true
	SaveSystem.erase(save_path)
	write_knowledge()
	get_tree().reload_current_scene()

## New expedition: a new labyrinth, nothing kept.
func restart() -> void:
	get_tree().paused = false
	skip_title = true
	SaveSystem.erase(save_path)
	if generated and FileAccess.file_exists(knowledge_path):
		DirAccess.remove_absolute(knowledge_path)
	get_tree().reload_current_scene()

## The end of the descent: open the floodgates and leave.
func finish_descent() -> void:
	won = true
	marks["final"] = true
	SaveSystem.erase(save_path)
	if FileAccess.file_exists(knowledge_path):
		DirAccess.remove_absolute(knowledge_path)
	ended = true
	ui.show_ending(true)

## Or go past the furnace: the bottomless floors.
func go_past_the_furnace() -> void:
	marks["final"] = true
	ui.close_all()
	change_floor(current_floor + 1, true)

func run_test_mode() -> void:
	# The exported game does not carry the tests.
	if not ResourceLoader.exists("res://tests/runtime_test.gd"):
		print("Os testes não vão no jogo exportado; rode-os pelo projeto.")
		get_tree().quit(2)
		return
	var harness = load("res://tests/runtime_test.gd").new()
	add_child(harness)
	harness.run(self, "--capture" in OS.get_cmdline_user_args())

func run_labyrinth_tests() -> void:
	if not ResourceLoader.exists("res://tests/labyrinth_test.gd"):
		print("Os testes não vão no jogo exportado; rode-os pelo projeto.")
		get_tree().quit(2)
		return
	var harness = load("res://tests/labyrinth_test.gd").new()
	add_child(harness)
	harness.run(self)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(player):
		if not test_mode and player.health > 0 and not ended:
			save_game(false)
		get_tree().quit()
