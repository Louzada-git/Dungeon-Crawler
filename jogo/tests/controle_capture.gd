extends "res://tests/telas_capture.gd"
# The screens as the gamepad shows them.
#   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1440x900 -s res://tests/controle_capture.gd -- --seed=77 --marca=ps
# Output: ../work/telas/controle-*.png

func run() -> void:
	await frames(20)
	var ui = game.ui
	var pad: Gamepad = game.gamepad
	var brand: String = "xbox"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--marca="):
			brand = arg.trim_prefix("--marca=")
	pad.active = true
	pad.brand = brand
	pad.changed.emit()
	if wants("criacao"):
		game.choosing_character = true
		ui.show_creation()
		await frames(40)
		await shot("controle-criacao")
		ui.creation_panel.hide()
		ui.close_all()
		game.choosing_character = false
	for e in game.enemies:
		e.set_physics_process(false)
	var p = game.player
	for id in ["coin", "gema", "ore", "flecha", "unguento", "ration", "gazua", "couro", "arco", "machado", "peixe"]:
		game.inventory.add(id, 3 if not Items.info(id).has("damage") else 1)
	for branch in ProficiencyTree.DATA:
		game.sheet.xp[branch] = ProficiencyTree.xp_for_level(9)
	var forms: Array = Techniques.forms_for(game.inventory.equipped)
	for i in mini(4, forms.size()):
		game.techniques.assign(i, forms[i])
	ui.level_banner.queue.clear()
	p.position = game.camp_position + Vector3(1.6, 0, 0.6)
	game.camera_rig.snap()
	await frames(30)
	if wants("hud"):
		await shot("controle-hud")
	if wants("mochila"):
		ui.open_inventory(game.nearest_container())
		await frames(40)
		await shot("controle-mochila")
		pad.nav._other()
		await frames(5)
		await shot("controle-opcoes")
		ui.inventory.menu.hide()
		ui.close_windows()
	for entry in [["habilidades", ui.toggle_techniques], ["proficiencias", ui.toggle_proficiencies], ["saude", ui.toggle_health], ["mapa", ui.toggle_map], ["pausa", ui.toggle_pause]]:
		if not wants(entry[0]):
			continue
		entry[1].call()
		await frames(40)
		await shot("controle-" + entry[0])
		ui.close_windows()
		await frames(3)
	if wants("loja"):
		ui.open_shop()
		await frames(40)
		await shot("controle-loja")
		ui.close_windows()
	if wants("titulo"):
		game.title_open = true
		ui.show_title(true)
		await frames(20)
		await shot("controle-titulo")
	quit()
