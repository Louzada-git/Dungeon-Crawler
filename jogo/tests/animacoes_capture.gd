extends SceneTree
# New animations and characters in the game, for review: blows with several
# weapons at the moment they land, the monsters side by side, the boss slam.
#   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1440x900 -s res://tests/animacoes_capture.gd -- --seed=4242
# With --folha: a sheet of poses instead, one row per blow, one column per
# moment, the weapon in the hand and the path of its tip (red: while it cuts).
# A third name dresses an armor: idle:sword:placas.
#   ... -- --out=/tmp/x --folha=golpe_espada:sword,golpe_montante_2:montante --vista=frente|cima|lado|costas|iso [--colunas=9] [--nome=x]
const VIEWS := {"frente": Vector2(0, 0), "costas": Vector2(180, 0), "lado": Vector2(-90, 0), "cima": Vector2(180, 90), "iso": Vector2(-35, 45), "tres": Vector2(150, 14)}
var out: String
var game
var opt := {"out": "", "folha": "", "vista": "frente", "colunas": "9", "nome": "folha", "altura": "2.6"}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	out = opt["out"] if opt["out"] != "" else ProjectSettings.globalize_path("res://../work/animacoes")
	DirAccess.make_dir_recursive_absolute(out)
	if opt["folha"] != "":
		sheet()
		return
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	run()

## The weapon's grip in the skeleton's space at the current pose.
func grip(sk: Skeleton3D, data: Dictionary) -> Transform3D:
	var entry: Array = DungeonPlayer.MOUNTS["hand-left" if str(data.get("mao", "direita")) == "esquerda" else "hand-right"]
	return sk.get_bone_global_pose(sk.find_bone(entry[0])) * Transform3D(Basis(entry[1]), entry[2]) * Transform3D(Basis.IDENTITY, Vector3(0, 0.035, 0))

func sheet() -> void:
	await process_frame
	var rows: PackedStringArray = opt["folha"].split(",", false)
	var columns: int = int(opt["colunas"])
	var tall: float = float(opt["altura"])
	var size: Vector2 = root.get_visible_rect().size
	var wide: float = tall * rows.size() / size.y * size.x / columns
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("2a2e34")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("aab4c0")
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = tall * rows.size()
	camera.position = Vector3(0, 0, 50)
	root.add_child(camera)
	var angle: Vector2 = VIEWS[opt["vista"]]
	var turn := Basis(Vector3.RIGHT, deg_to_rad(angle.y)) * Basis(Vector3.UP, deg_to_rad(angle.x))
	for r in rows.size():
		var pair: PackedStringArray = rows[r].split(":")
		var item: String = pair[1] if pair.size() > 1 else ""
		var data: Dictionary = Items.info(item) if item != "" else {}
		for c in columns:
			var holder := Node3D.new()
			root.add_child(holder)
			holder.basis = turn
			var middle := Vector3((c - (columns - 1) * 0.5) * wide, ((rows.size() - 1) * 0.5 - r) * tall, 0)
			holder.position = middle - turn * Vector3(0, 0.95, 0.25)
			var body: Node3D = Visuals.model("aventureiro_psx", 1.0)
			holder.add_child(body)
			var player := Visuals.animation(body)
			var sk := Visuals.skeleton(body)
			var length: float = player.get_animation(pair[0]).length
			var hit: float = Animacoes.impact("aventureiro_psx", pair[0], 0.42)
			var tip: float = Hitbox.extent(item).y if item != "" else 0.1
			var trail := ImmediateMesh.new()
			trail.surface_begin(Mesh.PRIMITIVE_LINES)
			var before := Vector3.ZERO
			for k in 61:
				Hitbox.pose_at(player, sk, pair[0], length * k / 60.0)
				var t: Transform3D = body.global_transform.affine_inverse() * sk.global_transform * grip(sk, data)
				var at: Vector3 = t * Vector3(0, tip, 0)
				if k > 0:
					trail.surface_set_color(Color("ff5a3c") if absf((k - 0.5) / 60.0 - hit) < 0.13 else (Color("7896d2") if k / 60.0 < hit else Color("78be82")))
					trail.surface_add_vertex(before)
					trail.surface_add_vertex(at)
				before = at
			trail.surface_end()
			var line := MeshInstance3D.new()
			line.mesh = trail
			var paint := StandardMaterial3D.new()
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			paint.vertex_color_use_as_albedo = true
			line.material_override = paint
			body.add_child(line)
			# The middle column is the moment of the impact.
			var half: float = (columns - 1) * 0.5
			var moment: float = hit * c / half if c <= half else lerpf(hit, 1.0, (c - half) / half)
			Hitbox.pose_at(player, sk, pair[0], length * moment)
			player.active = false
			if pair.size() > 2:
				var worn: Node3D = Visuals.item_model(pair[2])
				DungeonPlayer.mount(sk, "spine").add_child(worn)
				var place: Dictionary = Items.info(pair[2]).get("corpo", {})
				var at: Array = place.get("pos", [0, 0, 0])
				var grown: Array = place.get("escala", [1, 1, 1])
				worn.position = Vector3(at[0], at[1], at[2])
				worn.scale = Vector3(grown[0], grown[1], grown[2])
			if item != "":
				var weapon: Node3D = Visuals.item_model(item)
				var hand := Node3D.new()
				body.add_child(hand)
				hand.transform = body.global_transform.affine_inverse() * sk.global_transform * grip(sk, data)
				hand.add_child(weapon)
	await shot(opt["nome"])
	quit()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	await frames(2)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("SHOT " + name)

## Swings the weapon and takes the picture when the blow lands.
func blow(id: String, name: String) -> void:
	var p = game.player
	# Only the weapon being shown in the backpack, so it always fits.
	game.inventory.restore({"stacks": {}, "equipped": ""})
	game.inventory.add(id)
	if Items.info(id).has("ammo"):
		game.inventory.add(str(Items.info(id)["ammo"]), 5)
	game.inventory.equip(id)
	p.refresh_weapon()
	await frames(4)
	p.cooldown = 0
	p.attack_timer = 0
	p.attack_wait = 0
	p.stamina = 100
	p.attack()
	var t: float = 0.0
	while p.attack_wait > 0.02 and t < 3.0:
		await process_frame
		t += game.get_process_delta_time()
	await shot(name)
	await create_timer(1.2).timeout

func run() -> void:
	await frames(30)
	for e in game.enemies:
		e.set_physics_process(false)
	if game.choosing_character:
		game.ui.creation_panel.confirmed.emit(game.ui.creation_panel.choice())
	await frames(5)
	var p = game.player
	var center: Vector3 = game.layout.to_world(game.layout.rooms[1]["rect"].get_center())
	p.position = center
	p.facing = Vector3(1, 0, 1).normalized()
	game.set_camera_mode(GameCamera.THIRD, false)
	var rig = game.camera_rig
	rig.look_along(Vector3(1, 0, 0.45))
	rig.arm_length = 3.0
	rig.snap()
	game.ui.hud.visible = false
	await frames(20)
	p.facing = Vector3(0, 0, 1)
	await blow("sword", "01-espada")
	await blow("martelo", "02-martelo")
	await blow("machado", "03-machado")
	await blow("montante", "04-montante")
	await blow("spear", "05-lanca")
	await blow("arco", "06-arco")
	# Monsters side by side.
	var kinds: Array = ["corrompido", "espreitador", "brutamontes", "guardiao", "chefe"]
	var x: float = -3.6
	for i in kinds.size():
		var e: DungeonEnemy = null
		for candidate in game.enemies:
			if candidate.kind == kinds[i] and candidate.alive:
				e = candidate
				break
		if e == null:
			continue
		e.position = center + Vector3(x, 0, 3.4)
		e.visible = true
		e.visual.rotation.y = PI
		Visuals.play(e.animator, "guard" if i % 2 == 0 else "idle")
		x += 1.8
	p.position = center + Vector3(0, 0, -1.5)
	rig.look_along(Vector3(0, 0, 1))
	rig.arm_length = 5.5
	rig.snap()
	await frames(30)
	await shot("07-monstros")
	var boss: DungeonEnemy = game.boss()
	if boss:
		boss.position = center + Vector3(0, 0, 2.2)
		boss.visible = true
		boss.visual.rotation.y = PI
		boss.slamming = true
		boss.animator.play("pancada", 0.0, 1.0)
		await create_timer(boss.animator.get_animation("pancada").length * 0.72).timeout
		await shot("08-chefe-pancada")
	DirAccess.remove_absolute(game.save_path)
	quit()
