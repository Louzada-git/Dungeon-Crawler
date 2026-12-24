extends SceneTree
# Pictures of every region in both cameras, the guards and the new screens.
#   godot --path . --rendering-driver opengl3 -s res://tests/regioes_capture.gd -- --seed=4242 --out=/tmp/regioes
var out: String = "/tmp/regioes"
var only: PackedStringArray = []
var game

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--so="):
			only = a.substr(5).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("SHOT " + name)

func wanted(tag: String) -> bool:
	return only.is_empty() or tag in only

func go(cell: Vector2i) -> void:
	while not game.layout.is_floor(cell) or game.layout.pathfinder.is_point_solid(cell):
		cell += Vector2i(1, 0) if randf() < 0.5 else Vector2i(0, 1)
		if cell.x > game.layout.size.x or cell.y > game.layout.size.y:
			cell = game.layout.spawn
	game.player.position = game.layout.to_world(cell)
	game.player.reset_transients()
	game.player.health = game.player.max_health
	game.camera_rig.snap()
	game.last_discover = Vector2i(-99, -99)
	game.discover()

func rooms(kind: String) -> Array:
	return game.layout.rooms.filter(func(r): return r["type"] == kind)

func freeze(on: bool) -> void:
	for e in game.enemies:
		e.set_physics_process(not on)

func visit(room: Dictionary) -> void:
	var r: Rect2i = room["rect"]
	var start: Vector2i = r.get_center() + Vector2i(1, 2)
	go(start)

func jump(n: int) -> void:
	game.current_floor = n - 1 if n > 1 else 1
	if n > 1:
		game.change_floor(n, true)
	await frames(6)

func run() -> void:
	await frames(20)
	if game.ui.title_screen: game.ui.title_screen.hide()
	game.player.invulnerable = 9999
	for n in [1, 2, 4, 5, 7, 8]:
		if not wanted(str(n)):
			continue
		await jump(n)
		game.player.invulnerable = 9999
		await frames(20)
		await shot("%d-entrada" % n)
		var k: int = 0
		var list: Array = rooms("combate") + rooms("covil") + rooms("santuario")
		for room in list.slice(0, 5):
			visit(room)
			await frames(25)
			freeze(true)
			await shot("%d-sala-%d-%s" % [n, k, room["type"]])
			if k < 3:
				game.set_camera_mode("terceira", false)
				game.camera_rig.yaw = PI * 0.2 + k
				game.camera_rig._apply_third()
				await frames(12)
				await shot("%d-sala-%d-terceira" % [n, k])
				game.set_camera_mode("iso", false)
			freeze(false)
			k += 1
	for n in [1, 3, 6, 7, 9]:
		if not wanted("g%d" % n):
			continue
		await jump(n)
		game.player.invulnerable = 9999
		var b: DungeonEnemy = game.boss()
		go(game.layout.to_cell(b.position) + Vector2i(1, 2))
		await frames(30)
		b.aggro = true
		for i in 9:
			await create_timer(0.75).timeout
			game.player.health = game.player.max_health
			game.player.invulnerable = 9999
			await shot("g%d-%d" % [n, i])
		b.enraged = true
		b.receive_damage(99999, Vector3.RIGHT)
		await create_timer(1.8).timeout
		go(Features.find(game, "relicario")["cell"] + Vector2i(1, 0))
		await create_timer(0.4).timeout
		await shot("g%d-relicario" % n)
	if wanted("telas"):
		game.interact()
		await frames(4)
		await shot("tela-reliquias")
		game.ui.close_all()
		game.ui.toggle_map()
		await frames(4)
		await shot("tela-mapa")
		game.ui.close_all()
		game.ui.toggle_pause()
		await frames(4)
		await shot("tela-pausa")
		game.ui.close_all()
		game.ui.show_final_choice()
		await frames(4)
		await shot("tela-escolha")
		game.ui.close_all()
		game.ui.show_title(true)
		await frames(4)
		await shot("tela-titulo")
	quit()
