extends SceneTree
# The habilidades window (basic, sequence, locked) and weapon tips, for review.
#   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1600x1000 -s res://tests/tecnicas_ui_capture.gd -- --seed=4242 --out=/tmp/x
var out: String = "user://"
var game

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://foto_tecnicas.json"
	game.knowledge_path = "user://foto_tecnicas_c.json"
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("SHOT " + name)

func run() -> void:
	await frames(20)
	if game.choosing_character:
		game.ui.creation_panel.confirmed.emit(game.ui.creation_panel.choice())
	for e in game.enemies:
		e.set_physics_process(false)
	for branch in ProficiencyTree.DATA:
		game.sheet.xp[branch] = ProficiencyTree.xp_for_level(9)
	game.ui.level_banner.queue.clear()
	var book = game.techniques
	var tips := HBoxContainer.new()
	tips.position = Vector2(880, 60)
	tips.add_theme_constant_override("separation", 12)
	game.ui.add_child(tips)
	for view in [["corte", "sword", ["duplo", "alcance"]], ["puxao", "foice", ["gancho"]], ["golpe_salto", "martelo", ["tremor", "forca"]]]:
		game.inventory.restore({"stacks": {view[1]: 1}, "equipped": view[1]})
		book.clear()
		book.set_objects(view[0], view[2])
		book.assign(0, view[0])
		for c in tips.get_children():
			c.free()
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.09, 0.08, 0.07, 0.97), UiStyle.BORDER_SOFT, 1))
		panel.add_child(UiItemTooltip.build(view[1], 1, true))
		tips.add_child(panel)
		if not game.ui.tech_window.visible:
			game.ui.toggle_techniques()
		game.ui.tech_window.select(view[0])
		await shot(view[0])
	quit()
