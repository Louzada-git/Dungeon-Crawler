extends SceneTree
# The creatures moved by code in a few moments: standing, moving, gathering, striking, dead.
#   godot --path . --rendering-driver opengl3 -s res://tests/criaturas_capture.gd -- --out=/tmp/perto
func _initialize() -> void:
	run()

func run() -> void:
	var out: String = "/tmp/perto"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("22262b")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("aab4c0")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.light_energy = 1.1
	world.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.2
	world.add_child(camera)
	camera.look_at_from_position(Vector3(4, 7, 14), Vector3(4, 0.2, 0))
	var row: int = 0
	for kind in ["mimico", "caranguejo", "tecela"]:
		var column: int = 0
		for pose in [[0.3, 0.0, 0.0, 0.0], [0.6, 1.0, 0.0, 0.0], [0.4, 0.0, 1.0, 0.0], [0.4, 0.0, 0.0, 1.0], [1.4, 0, 0, 0]]:
			var c := CreatureVisual.make(kind)
			world.add_child(c)
			c.position = Vector3(column * 2.0, 0, -4.0 + row * 3.2)
			c.rotation.y = 0.5
			c._time = 1.0
			if column == 4:
				c.die()
			if column == 3 and kind == "mimico":
				c.lash(2.0)
				c._tongue = 0.2
			for i in 10:
				c.animate(pose[0] * 0.1 if column != 3 else 0.0, pose[1], pose[2], pose[3])
			column += 1
		row += 1
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/criaturas.png")
	quit()
