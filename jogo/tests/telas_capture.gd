extends SceneTree
# Every screen of the interface, for review.
#   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1440x900 -s res://tests/telas_capture.gd -- --seed=77 --only=hud,mochila
# Output: ../work/telas/*.png
var out: String
var game
var only: PackedStringArray = []

func _initialize() -> void:
	out = ProjectSettings.globalize_path("res://../work/telas")
	DirAccess.make_dir_recursive_absolute(out)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wants(id: String) -> bool:
	return only.is_empty() or only.has(id)

func shot(id: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + id + ".png")
	print("SHOT " + id)

func run() -> void:
	await frames(20)
	var ui = game.ui
	if wants("criacao"):
		ui.show_creation()
		await frames(5)
		await shot("criacao")
		ui.creation_panel.hide()
		ui.close_all()
	if game.choosing_character:
		ui.creation_panel.confirmed.emit(ui.creation_panel.choice())
	await frames(5)
	for e in game.enemies:
		e.set_physics_process(false)
	var p = game.player
	for id in ["coin", "gema", "ore", "flecha", "unguento", "ration", "gazua", "couro", "arco", "machado", "peixe"]:
		game.inventory.add(id, 3 if not Items.info(id).has("damage") else 1)
	for id in ["dente", "sino", "vela", "couro"]:
		game.relics.owned.append(id)
	ui.update_hud()
	if wants("descanso"):
		p.position = game.camp_position + Vector3(1.6, 0, 0.6)
		game.camera_rig.snap()
		await frames(20)
		await shot("descanso")
	var boss = game.boss()
	if wants("hud"):
		p.position = game.layout.to_world(game.layout.path(game.layout.cell(boss.position), game.layout.spawn)[4]) if game.layout.has_method("path") else boss.position + Vector3(2.4, 0, 1.6)
		p.health = p.max_health * 0.46
		p.stamina = p.max_stamina * 0.6
		p.food = 22
		p.bleeding = true
		boss.aggro = true
		boss.health = boss.maximum_health * 0.62
		game.camera_rig.snap()
		game.message("Guarda quebrada: sem fôlego para segurar o golpe.", 9)
		ui.level_banner.push("Lâminas nível 5", "")
		for i in 40:
			p.health = p.max_health * 0.46
			await process_frame
		await shot("hud")
		boss.aggro = false
		p.bleeding = false
		p.position = game.camp_position + Vector3(1.6, 0, 0.6)
		game.camera_rig.snap()
	if wants("terceira"):
		game.set_camera_mode(GameCamera.THIRD, false)
		await frames(20)
		await shot("terceira")
		game.set_camera_mode(GameCamera.ISO, false)
	await frames(5)
	if wants("mochila"):
		ui.open_inventory(game.containers[0])
		ui.select_item("machado")
		await frames(5)
		await shot("mochila")
		ui.close_all()
	if wants("condicao"):
		ui.toggle_health()
		await frames(5)
		await shot("condicao")
		ui.toggle_health()
	if wants("proficiencias"):
		ui.toggle_proficiencies()
		await frames(5)
		await shot("proficiencias")
		ui.toggle_proficiencies()
	if wants("habilidades"):
		ui.toggle_techniques()
		await frames(5)
		await shot("habilidades")
		ui.toggle_techniques()
	if wants("mapa"):
		ui.toggle_map()
		await frames(5)
		await shot("mapa")
		ui.close_all()
	if wants("pausa"):
		ui.toggle_pause()
		await frames(5)
		await shot("pausa")
		ui.close_all()
	if wants("loja"):
		game.ui.open_shop()
		game.ui.shop_window.stock_list.select("flecha")
		game.ui.shop_window.refresh()
		await frames(5)
		await shot("loja")
		ui.close_all()
	if wants("reliquia"):
		ui.open_relics({}, ["dente", "sanguinea", "pena"], 0)
		await frames(5)
		await shot("reliquia")
		ui.close_all()
	if wants("final"):
		ui.show_final_choice()
		await frames(5)
		await shot("final")
		ui.close_all()
	if wants("regiao"):
		ui.big_title(str(game.region()["nome"]), "Andar 1")
		await frames(12)
		await shot("regiao")
	if wants("dica"):
		ui.open_inventory(game.containers[0])
		var tip: Control = UiItemTooltip.build("machado", 1, false)
		var holder := PanelContainer.new()
		holder.theme = ui.root.theme
		holder.add_theme_stylebox_override("panel", UiStyle.recess("vao_claro", Vector4(16, 12, 16, 14)))
		holder.add_child(tip)
		ui.root.add_child(holder)
		holder.position = Vector2(1040, 120)
		await frames(5)
		await shot("dica")
		holder.queue_free()
		ui.close_all()
	if wants("morte"):
		ui.show_ending(false)
		await frames(5)
		await shot("morte")
		ui.close_all()
	if wants("titulo"):
		await create_timer(1.0).timeout
		ui.show_title(true)
		await frames(5)
		await shot("titulo")
	DirAccess.remove_absolute(game.save_path)
	quit()
