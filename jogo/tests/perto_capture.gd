extends SceneTree
# Close pictures of models, lit like the game, with or without the filter.
#   godot --path . --rendering-driver opengl3 -s res://tests/perto_capture.gd -- --out=/tmp/perto --lista=res://a.glb,res://b.glb [--anim=idle] [--t=0.2] [--col=4] [--altura=2.0] [--giro=25] [--nome=x]
var opt := {"out": "/tmp/perto", "lista": "", "anim": "idle", "t": "0.2", "col": "4", "altura": "2.2", "giro": "25", "nome": "folha", "olha": "1.0"}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	DirAccess.make_dir_recursive_absolute(opt["out"])
	run()

func run() -> void:
	await process_frame
	var list: PackedStringArray = opt["lista"].split(",", false)
	var columns: int = mini(int(opt["col"]), list.size())
	var rows: int = ceili(list.size() / float(columns))
	var size: Vector2i = root.get_visible_rect().size
	var cell := Vector2i(size.x / columns, size.y / rows)
	for i in list.size():
		var holder := SubViewportContainer.new()
		holder.position = Vector2(cell.x * (i % columns), cell.y * (i / columns))
		holder.size = cell
		root.add_child(holder)
		var view := SubViewport.new()
		view.size = cell
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		holder.add_child(view)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color("22262b")
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("aab4c0")
		env.environment.ambient_light_energy = 0.55
		view.add_child(env)
		for l in [[Vector3(-38, 35, 0), Color("ffe2bd"), 1.0], [Vector3(-15, -130, 0), Color("7fa6d0"), 0.45]]:
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = l[0]
			sun.light_color = l[1]
			sun.light_energy = l[2]
			view.add_child(sun)
		var node: Node3D = load(list[i]).instantiate()
		view.add_child(node)
		Visuals.use_vertex_colors(node)
		node.rotation_degrees.y = float(opt["giro"])
		var player := Visuals.animation(node)
		if player and player.has_animation(opt["anim"]):
			player.play(opt["anim"])
			player.seek(player.get_animation(opt["anim"]).length * float(opt["t"]), true)
			player.pause()
		var camera := Camera3D.new()
		camera.fov = 30
		view.add_child(camera)
		var h: float = float(opt["altura"])
		var d: float = h / (2.0 * tan(deg_to_rad(15))) * maxf(1.0, float(cell.y) / cell.x)
		camera.look_at_from_position(Vector3(0, float(opt["olha"]) + d * 0.12, d), Vector3(0, float(opt["olha"]), 0))
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [opt["out"], opt["nome"]])
	quit()
