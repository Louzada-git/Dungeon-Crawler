extends SceneTree
# Start-up suite: opens the game the way a player does (its own files in
# user://) and checks what closing, reopening and a broken save lead to.
#   godot --headless --path . -s res://tests/inicio_test.gd -- --test-inicio

const SAVE := "user://teste_inicio.json"
const KNOWLEDGE := "user://teste_inicio_conhecimento.json"
var checks: int = 0
var failures: int = 0

func check(condition: bool, note: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + note)
	else:
		failures += 1
		push_error("TEST FAIL: " + note)

func _initialize() -> void:
	run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

## Opens the main scene again, as if the game had just been started.
func open() -> Node:
	paused = false
	change_scene_to_file("res://scenes/main.tscn")
	await frames(12)
	return current_scene

func begin(game) -> void:
	game.ui._on_creation_confirmed({"forca": 5, "vigor": 5, "agilidade": 5, "destreza": 5, "arma": "arco"})

func set_aside() -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(func(f): return f.begins_with("teste_inicio.json.recusado"))

func clean() -> void:
	for f in set_aside() + [SAVE.get_file(), KNOWLEDGE.get_file()]:
		if FileAccess.file_exists("user://" + f):
			DirAccess.remove_absolute("user://" + f)

func edit_save(change: Callable) -> void:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	change.call(raw)
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()

func run() -> void:
	if not "--test-inicio" in OS.get_cmdline_user_args():
		print("Rode com -- --test-inicio, para não mexer no save de verdade.")
		quit(2)
		return
	clean()
	# Closing during the creation of the adventurer
	var game = await open()
	check(game.save_path == SAVE and game.choosing_character, "Primeira abertura pede o aventureiro")
	check(not game.save_game(false) and not FileAccess.file_exists(SAVE), "Fechar durante a criação não grava save")
	game = await open()
	check(game.choosing_character, "Reabrir depois disso pede o aventureiro de novo")
	begin(game)
	# Blows and saving, in and out of the shelter
	game.player.stamina = game.player.max_stamina
	var arrows: int = game.inventory.count("flecha")
	check(arrows > 0 and game.is_safe() and not game.player.attack() and game.inventory.count("flecha") == arrows, "De dentro do abrigo não se ataca nem se gasta munição")
	check(game.save_in_shelter() and FileAccess.file_exists(SAVE), "Salvar por escolha funciona no abrigo")
	DirAccess.remove_absolute(SAVE)
	game.change_floor(2, true)
	await frames(3)
	check(not game.save_in_shelter() and not FileAccess.file_exists(SAVE), "Fora do abrigo, F5 e o menu não salvam")
	check(game.player.attack(), "Fora do abrigo o ataque sai")
	# Leaving saves anywhere, and an update that adds or removes monsters keeps the expedition
	game.enemies[0].receive_damage(9999)
	var dead: String = game.enemies[0].uid
	var total: int = game.enemies.size()
	var labyrinth: int = game.labyrinth_seed
	check(game.save_game(false), "Sair do jogo guarda a expedição em qualquer andar")
	edit_save(func(raw): raw["enemies"].pop_back())
	game = await open()
	check(not game.choosing_character and game.current_floor == 2 and game.inventory.equipped == "arco", "Save com um monstro a menos que o andar continua a expedição")
	check(game.enemies.size() == total and game.enemies.all(func(e): return e.alive == (e.uid != dead)), "Monstros voltam pelo id: o morto continua morto, o desconhecido fica como gerado")
	# A save that cannot be read
	edit_save(func(raw): raw["player"]["health"] = "x")
	var broken: String = FileAccess.get_file_as_string(SAVE)
	game = await open()
	check(game.choosing_character and game.current_floor == 1, "Save inválido leva a um aventureiro novo no 1º andar")
	check(game.labyrinth_seed == labyrinth and game.knowledge.has(2), "O labirinto e o mapa conhecido continuam")
	var kept: Array = set_aside()
	check(not FileAccess.file_exists(SAVE) and kept.size() == 1 and FileAccess.get_file_as_string("user://" + kept[0]) == broken, "O save inválido fica guardado à parte, inteiro")
	begin(game)
	check(game.message_text.contains("guardado à parte"), "O jogador é avisado do que aconteceu com o save")
	check(game.save_game(false), "A expedição nova salva")
	game = await open()
	check(not game.choosing_character and game.current_floor == 1, "E é retomada na abertura seguinte")
	clean()
	paused = false
	print("RESULT: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
