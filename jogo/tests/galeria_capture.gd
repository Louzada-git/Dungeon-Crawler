extends SceneTree
# Turntable-free gallery of the region kit and the new creatures.
#   godot --path . --rendering-driver opengl3 -s res://tests/galeria_capture.gd -- --out=/tmp/galeria
var out: String = "/tmp/galeria"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	run()

func models(folder: String) -> Array:
	var list: Array = []
	for f in DirAccess.get_files_at("res://assets/regioes/" + folder):
		if f.ends_with(".glb"):
			list.append("res://assets/regioes/%s/%s" % [folder, f] if folder != "" else "res://assets/regioes/" + f)
	return list

func run() -> void:
	await sheet("bichos", models("bichos"), 5, 2.4, 1.0, "attack", 0.42)
	await sheet("bichos_parados", models("bichos"), 5, 2.4, 1.0, "idle", 0.2)
	for r in ["cisternas", "ossario", "fornalhas"]:
		await sheet(r, models(r), 6, 2.6, 1.1, "", 0.0)
	await sheet("comuns", models(""), 6, 2.6, 0.8, "", 0.0)
	quit()

func sheet(name: String, list: Array, columns: int, step: float, height: float, anim: String, at: float) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("30343a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	stage.add_child(sun)
	var rows: int = ceili(list.size() / float(columns))
	for i in list.size():
		var node: Node3D = load(list[i]).instantiate()
		stage.add_child(node)
		Visuals.use_vertex_colors(node)
		node.position = Vector3((i % columns - (columns - 1) * 0.5) * step, -(i / columns) * (step + 0.3), 0)
		var player := Visuals.animation(node)
		if player and anim != "":
			player.play(anim)
			player.seek(player.get_animation(anim).length * at, true)
			player.pause()
		var label := Label3D.new()
		label.text = list[i].get_file().get_basename()
		label.position = node.position + Vector3(0, -0.2, 0.6)
		label.pixel_size = 0.006
		stage.add_child(label)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = rows * (step + 0.3) + 0.6
	stage.add_child(camera)
	var middle := Vector3(0, -(rows - 1) * (step + 0.3) * 0.5 + height, 0)
	camera.look_at_from_position(middle + Vector3(3.5, 4, 12), middle)
	camera.current = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	stage.free()
