extends SceneTree
# A sequence of blows frame by frame, in one sheet: the trail, the step and the
# marks of the sequence, from above and in third person.
#   xvfb-run -a godot --fixed-fps 60 --path . --rendering-driver opengl3 --resolution 960x600 -s res://tests/fluidez_capture.gd -- --seed=777 --out=/tmp/x [--arma=sword] [--camera=terceira]
var game: DungeonGame
var out: String = "/tmp"
var weapon: String = "sword"
var view: String = "iso"
## Ticks between two pictures.
var every: int = 5

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--arma="):
			weapon = a.substr(7)
		elif a.begins_with("--cada="):
			every = int(a.substr(7))
		elif a.begins_with("--camera="):
			view = a.substr(9)
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://captura_fluidez.json"
	game.knowledge_path = "user://captura_fluidez_c.json"
	game.settings_path = "user://captura_fluidez.cfg"
	root.add_child(game)
	run()

func run() -> void:
	for i in 10:
		await process_frame
	var p: DungeonPlayer = game.player
	game.choosing_character = false
	game.ui.hide_panels()
	paused = false
	for e in game.enemies.duplicate():
		game.enemies.erase(e)
		e.queue_free()
	p.position = game.layout.to_world(game.layout.rooms[1]["rect"].get_center()) - Vector3(1, 0, 0)
	if game.inventory.count(weapon) == 0:
		game.inventory.add(weapon)
	game.inventory.equip(weapon)
	p.test_aim = Vector3(1, 0, 0.3).normalized()
	p.facing = p.test_aim
	game.set_camera_mode(view, false)
	if view == GameCamera.THIRD:
		game.camera_rig.look_along(Vector3(1, 0, -0.5))
	else:
		game.camera_rig.zoom = 6.0
		game.camera_rig.iso_camera.size = 6.0
	game.camera_rig.snap()
	if "--sem-filtro" in OS.get_cmdline_user_args():
		game.psx.set_strength(0)
	var foe: DungeonEnemy = game.spawn_enemy("corrompido", p.position + p.test_aim * 1.7, 1)
	foe.maximum_health = 900
	foe.health = 900
	foe.set_physics_process(false)
	# With --fixed-fps 60 each frame is one tick, however slow the machine is.
	for i in 6:
		await process_frame
	p.max_stamina = 500
	p.stamina = 500
	p.attack_held = true
	p.request_attack()
	var shots: Array[Image] = []
	var tick: int = 0
	while shots.size() < 15 and tick < 400:
		await process_frame
		tick += 1
		if tick % every == 0:
			await RenderingServer.frame_post_draw
			var img: Image = root.get_viewport().get_texture().get_image()
			@warning_ignore("integer_division")
			var side := Vector2i(img.get_width() / 2, img.get_height() * 2 / 3)
			shots.append(img.get_region(Rect2i((img.get_size() - side) / 2, side)))
			print("QUADRO %d passo %d fase %d giro %.0f" % [tick, p.combo_step, p.blow_phase(), rad_to_deg(p.visual.rotation.y)])
	var cell: Vector2i = shots[0].get_size()
	var sheet := Image.create_empty(cell.x * 5, cell.y * 3, false, shots[0].get_format())
	for i in shots.size():
		@warning_ignore("integer_division")
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * (i % 5), cell.y * (i / 5)))
	sheet.save_png("%s/%s_%s.png" % [out, weapon if weapon != "" else "punhos", view])
	quit()
