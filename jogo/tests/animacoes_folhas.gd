extends SceneTree
# A sheet per animation, for review: the body at evenly spaced moments from the
# front, in profile and from behind, with the weapon it really uses in hand.
# The moment of the impact is written in red.
#   godot --path . --rendering-driver opengl3 -s res://tests/animacoes_folhas.gd --
#     --quem=heroi|monstros|bichos|mercador [--so=idle,golpe_espada] [--glb=/other/hero.glb]
#     [--pasta=/dir with originais/ and regioes/bichos/ to see before importing]
#     [--out=/dir] [--colunas=10] [--vistas=25,90,205] [--de=0 --ate=1] [--arma=lanca_longa]
# Without a monitor: gamescope --backend headless -- godot ...
const Video := preload("res://tests/animacoes_video.gd")
var opt := {"quem": "heroi", "so": "", "glb": "", "pasta": "", "out": "", "colunas": "10", "vistas": "25,90,205", "de": "0", "ate": "1", "arma": "", "px": "270", "alto": "2.25", "largo": "0"}
var view: SubViewport
var stage: Node3D
var cam: Camera3D
var cells: Array = []
var angles: Array = []
var columns: int = 10

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	if opt["out"] == "":
		opt["out"] = ProjectSettings.globalize_path("res://../work/folhas/" + opt["quem"])
	DirAccess.make_dir_recursive_absolute(opt["out"])
	columns = int(opt["colunas"])
	for v in opt["vistas"].split(","):
		angles.append(float(v))
	if opt["glb"] != "":
		other_file(opt["glb"], "res://assets/originais/%s.glb" % DungeonPlayer.MODEL, 60.0)
	for sub in ["originais", "regioes/bichos"] if opt["pasta"] != "" else []:
		for f in DirAccess.get_files_at(opt["pasta"] + "/" + sub):
			other_file("%s/%s/%s" % [opt["pasta"], sub, f], "res://assets/%s/%s" % [sub, f], 30.0)
	run()

## Another file in place of a model of the game, without importing it.
static func other_file(path: String, instead_of: String, fps: float) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("Sem " + path)
		return
	var made: Node = doc.generate_scene(state, fps)
	for n in made.find_children("*", "", true, false):
		n.owner = made
	Visuals._set_loops(made)
	var packed := PackedScene.new()
	packed.pack(made)
	Visuals.cache[instead_of] = packed
	made.free()

func wanted(id: String) -> bool:
	return opt["so"] == "" or id in opt["so"].split(",")

func setup() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	stage = Node3D.new()
	view.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("33383f")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_energy = 1.1
	stage.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(cam)
	cam.current = true

## One row per view, one body per moment. `make` gives the body and `pose` puts
## it at a share of the animation.
func sheet(name: String, times: Array, impact: float, wide: float, make: Callable, pose: Callable, length: float) -> void:
	for c in cells:
		c.queue_free()
	cells.clear()
	var tall: float = float(opt["alto"])
	if float(opt["largo"]) > 0.0:
		wide = float(opt["largo"])
	var px: float = float(opt["px"])
	view.size = Vector2i(int(px * wide / tall * times.size()), int(px * angles.size()))
	cam.size = tall * angles.size()
	cam.position = Vector3(0, 0, 30)
	var bodies: Array = []
	for r in angles.size():
		for c in times.size():
			var cell := Node3D.new()
			stage.add_child(cell)
			cells.append(cell)
			cell.position = Vector3((c - (times.size() - 1) * 0.5) * wide, ((angles.size() - 1) * 0.5 - r) * tall - tall * 0.44, 0)
			# A little from above, as one looks at somebody; the ground is a thin plate.
			cell.rotation.x = deg_to_rad(9)
			var turned := Node3D.new()
			cell.add_child(turned)
			turned.rotation_degrees.y = angles[r]
			var plate := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(wide * 0.94, 0.01, 0.9)
			plate.mesh = box
			plate.position.y = -0.006
			plate.material_override = Visuals.material(Color("596069"))
			cell.add_child(plate)
			var body: Node3D = make.call()
			turned.add_child(body)
			bodies.append([body, times[c]])
			if r == 0:
				var label := Label3D.new()
				label.text = "%.2fs" % (times[c] * length) + ("  " + name if c == 0 else "")
				label.font_size = 34
				label.pixel_size = tall * 0.0014
				label.outline_size = 8
				label.no_depth_test = true
				label.modulate = Color("ff7058") if absf(times[c] - impact) < 0.001 else Color("ffe9a8")
				label.position = Vector3(-wide * 0.46, tall * 0.93, 3)
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
				label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
				cell.add_child(label)
	await process_frame
	for b in bodies:
		pose.call(b[0], b[1])
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_jpg("%s/%s.jpg" % [opt["out"], name], 0.86)
	print("FOLHA ", name)

func moments(impact: float) -> Array:
	var out: Array = []
	var a: float = float(opt["de"])
	var z: float = float(opt["ate"])
	for i in columns:
		out.append(lerpf(a, z, i / float(maxi(1, columns - 1))))
	if impact > 0.0:
		# The nearest one becomes the impact itself.
		var best: int = 0
		for i in out.size():
			if absf(out[i] - impact) < absf(out[best] - impact):
				best = i
		if absf(out[best] - impact) < (z - a) / columns:
			out[best] = impact
	return out

func hero_body(weapon: String, pair: bool) -> Node3D:
	var body: Node3D = Visuals.model(DungeonPlayer.MODEL, 1.0)
	var sk: Skeleton3D = Visuals.skeleton(body)
	MirrorAnim.add(Visuals.animation(body), sk)
	Visuals.animation(body).active = false
	if weapon == "":
		return body
	var data: Dictionary = Items.info(weapon)
	var hands: Array = ["hand-left"] if str(data.get("mao", "direita")) == "esquerda" else ["hand-right"]
	if pair:
		hands.append("hand-left")
	for hand in hands:
		var held: Node3D = Visuals.item_model(weapon)
		DungeonPlayer.mount(sk, hand).add_child(held)
		held.position = Vector3(0, 0.035, 0)
	return body

func put(b: Node3D, t: float, id: String, length: float) -> void:
	Hitbox.pose_at(Visuals.animation(b), Visuals.skeleton(b), id, t * length)

func hero() -> void:
	var probe: Node3D = hero_body("", false)
	var player: AnimationPlayer = Visuals.animation(probe)
	var video = Video.new()
	for id in player.get_animation_list():
		if not wanted(id):
			continue
		var weapon: String = opt["arma"] if opt["arma"] != "" else video.weapon_of(id)
		var length: float = player.get_animation(id).length
		var impact: float = -1.0 if Visuals.loops(id) else Animacoes.impact(DungeonPlayer.MODEL, id, -1.0)
		var long: float = 0.0 if weapon == "" else Hitbox.extent(weapon).y
		var wide: float = 1.7 if long < 0.8 else (2.1 if long < 1.2 else 2.7)
		await sheet(id, moments(impact), impact, wide, hero_body.bind(weapon, "canhota" in id), put.bind(id, length), length)
	video.free()
	probe.free()

func monster_body(kind: String) -> Node3D:
	var stats: Dictionary = EnemyTypes.info(kind)
	var model: String = str(stats["model"])
	var body: Node3D = Visuals.scene("res://assets/regioes/%s/%s.glb" % [stats["pasta"], model]) if stats.has("pasta") else Visuals.model(model)
	var sk: Skeleton3D = Visuals.skeleton(body)
	var player: AnimationPlayer = Visuals.animation(body)
	MonsterAnims.prepare(player, sk, float(stats.get("scale", 1.0)))
	player.active = false
	var id: String = str(stats.get("arma", ""))
	if id != "":
		var weapon: Node3D = Visuals.item_model(id)
		DungeonPlayer.mount(sk, "hand-left" if str(Items.info(id).get("mao", "direita")) == "esquerda" else "hand-right").add_child(weapon)
		weapon.position = Vector3(0, 0.035, 0)
	return body

func monsters() -> void:
	for kind in EnemyTypes.DATA:
		var model: String = str(EnemyTypes.info(kind).get("model", ""))
		if CreatureVisual.handles(model):
			continue
		var probe: Node3D = monster_body(kind)
		var player: AnimationPlayer = Visuals.animation(probe)
		for id in player.get_animation_list():
			if not wanted(id) and not wanted(kind + "-" + id) and not wanted(kind):
				continue
			var length: float = player.get_animation(id).length
			var strikes: bool = id.begins_with("attack") or id.begins_with("golpe") or id in ["pancada", "disparo", "conjura"]
			var impact: float = MonsterAnims.impact(model, id) if strikes else -1.0
			await sheet(kind + "-" + id, moments(impact), impact, 2.1, monster_body.bind(kind), put.bind(id, length), length)
		probe.free()

func merchant() -> void:
	for path in ["res://assets/regioes/bichos/mercador.glb"]:
		var probe: Node3D = Visuals.scene(path)
		var player: AnimationPlayer = Visuals.animation(probe)
		for id in player.get_animation_list():
			if not wanted(id):
				continue
			var length: float = player.get_animation(id).length
			var name: String = "mercador-" + id
			await sheet(name, moments(-1.0), -1.0, 1.7, func() -> Node3D:
				var b: Node3D = Visuals.scene(path)
				Visuals.animation(b).active = false
				return b, put.bind(id, length), length)
		probe.free()

## The ones moved by code have no animation to sample: each body lives its own
## time from the start, tick by tick, as enemy.gd would drive it.
const CREATURE_BLOWS := {"sanguessuga": ["mordida", "bote"], "brasa": ["tiro", "bote"], "mimico": ["mordida", "bote", "lingua"], "caranguejo": ["garra", "martelada"], "tecela": ["patas", "bote", "teia"]}

func live(c: CreatureVisual, share: float, what: String, length: float) -> void:
	c._time = 0.0
	c.blow = what
	if what == "die":
		c.die()
	var now: float = 0.0
	var dt: float = 1.0 / 60.0
	while now < share * length:
		now += dt
		match what:
			"idle", "die":
				c.animate(dt, 0, 0, 0)
			"walk":
				c.animate(dt, 1, 0, 0)
			_:
				# 0.7 s raising, the blow in 0.12 s, held for a moment and back.
				var raise: float = clampf(now / 0.6, 0.0, 1.0)
				var out: float = clampf((now - 0.65) / 0.12, 0.0, 1.0) * (1.0 - clampf((now - 0.95) / 0.35, 0.0, 1.0))
				var gone: bool = now > 0.95
				if what == "bote":
					var air: float = clampf((now - 0.7) / 0.45, 0.0, 1.0)
					c.animate(dt, 0, raise if now < 0.7 else 0.0, sin(PI * air), 0)
				elif what == "lingua":
					c.tongue = 2.6 * out
					c.animate(dt, 0, raise * (1.0 - out) if not gone else 0.0, 0, 0)
				elif what in ["tiro", "teia"]:
					c.animate(dt, 0, raise if now < 0.7 else 0.0, 0, 0)
				else:
					c.animate(dt, 0, raise * (1.0 - out) if not gone else 0.0, 0, out)

func creatures() -> void:
	for kind in CREATURE_BLOWS:
		for what in ["idle", "walk"] + CREATURE_BLOWS[kind] + ["die"]:
			if not wanted(what) and not wanted(kind):
				continue
			var length: float = {"idle": 2.0, "walk": 0.9, "die": 1.2}.get(what, 1.4)
			await sheet(kind + "-" + what, moments(-1.0), -1.0, 2.2, CreatureVisual.make.bind(kind), live.bind(what, length), length)

func run() -> void:
	await process_frame
	setup()
	match opt["quem"]:
		"heroi":
			await hero()
		"monstros":
			await monsters()
		"mercador":
			await merchant()
		"bichos":
			await creatures()
	quit()
