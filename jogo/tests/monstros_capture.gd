extends SceneTree
# Blows of the monsters frozen at three moments (flash, touch, follow-through),
# with the capsules swept so far drawn over them.
#   xvfb-run godot --path . --fixed-fps 60 --rendering-driver opengl3 --resolution 800x500 -s res://tests/monstros_capture.gd -- --out=/tmp/x [--lista=chefe/pancada,...] [--jogo] [--limpo]
var out: String = "/tmp/monstros"
var list: PackedStringArray = ["corrompido/duplo_garras", "ossada/duplo", "guardiao/forte", "chefe/pancada", "caranguejo/garra", "caranguejo/martelada", "tecela/patas", "mimico/lingua"]
var ingame: bool = false
var bare: bool = false
var game: DungeonGame
var marks: Array = []
var cam: Camera3D

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--lista="):
			list = a.substr(8).split(",")
		ingame = ingame or a == "--jogo"
		bare = bare or a == "--limpo"
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://foto_monstros.json"
	game.knowledge_path = "user://foto_monstros_c.json"
	game.settings_path = "user://foto_monstros.cfg"
	root.add_child(game)
	run()

func capsule(cap: Array, color: Color) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = float(cap[2])
	mesh.height = (cap[0] as Vector3).distance_to(cap[1]) + 2.0 * float(cap[2])
	mesh.radial_segments = 8
	mesh.rings = 2
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Visuals.material(color, true)
	game.add_child(node)
	var up: Vector3 = (cap[1] - cap[0]).normalized()
	var side: Vector3 = up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	node.global_transform = Transform3D(Basis(side, up, side.cross(up)), (cap[0] + cap[1]) * 0.5)
	marks.append(node)

func shot(name: String) -> void:
	paused = true
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	paused = false

func run() -> void:
	for i in 10:
		await physics_frame
	if game.choosing_character:
		game.ui.creation_panel.confirmed.emit(game.ui.creation_panel.choice())
	var p: DungeonPlayer = game.player
	game.change_floor(3, true)
	for i in 3:
		await physics_frame
	for e in game.enemies:
		e.receive_damage(99999, Vector3.RIGHT, {"crush": true})
	var center: Vector3 = game.layout.to_world(DungeonLayout.cell(Features.find(game, "relicario")["cell"]))
	game.marks["relicario"] = true
	game.ui.visible = false
	cam = Camera3D.new()
	cam.fov = 45
	game.add_child(cam)
	var light := OmniLight3D.new()
	light.omni_range = 9
	light.light_energy = 1.4
	game.add_child(light)
	light.global_position = center + Vector3(-1, 3.5, 2.5)
	for entry in list:
		var kind: String = entry.get_slice("/", 0)
		p.reset_transients()
		p.set_physics_process(false)
		p.health = p.max_health
		p.visual.rotation.y = PI / 2
		p.position = center + Vector3(-1.75, 0, 1.5)
		var e: DungeonEnemy = game.spawn_enemy(kind, center + Vector3(0, 0, 1.5), 1)
		if e.disguised:
			e.reveal()
		e.born = 0
		e.aggro = true
		e.memory = 60
		e.last_seen = p.position
		e.visual.rotation.y = -PI / 2
		var big: float = float(e.stats["scale"])
		if not ingame:
			cam.current = true
			cam.look_at_from_position(center + Vector3(-0.9 - 1.2 * big, 1.9 * big, 1.5 + 3.6 * big), center + Vector3(-0.8, 0.85 * big, 1.5))
		if e.boss:
			e.stats = e.stats.duplicate()
			e.stats["sequencia"] = [entry.get_slice("/", 1)]
		else:
			e.plan = e.blows[entry.get_slice("/", 1)]
		e._plan_time = 9.0
		await process_frame
		if e.blow.is_empty():
			e._begin_attack(p)
		var steps: int = e.blow["passos"].size()
		for s in steps:
			var taken: Array = [false, false, false]
			for i in 300:
				await physics_frame
				if e.blow.is_empty() or e.step_index != s:
					break
				if e.swing and not e.swing.has_meta("ver"):
					e.swing.set_meta("ver", true)
					e.swing.on_sweep = func(caps: Array):
						e._swept(caps)
						if not bare:
							for c in caps:
								capsule(c, Color(1, 0.3, 0.1, 0.16))
				var phase: int = -1
				if e.windup > 0 and e.windup <= e._strike_time + 0.07:
					phase = 0
				if e._after >= 0.0 or e.windup > 0 and e.windup < 0.02:
					phase = 1
				if e._after > 0.10:
					phase = 2
				if phase >= 0 and not taken[phase]:
					taken[phase] = true
					await shot("%s_%d_%d" % [entry.replace("/", "_"), s, phase])
			for m in marks:
				m.queue_free()
			marks.clear()
		e.queue_free()
		game.enemies.erase(e)
		for x in get_nodes_in_group("perigos"):
			x.queue_free()
	quit()
