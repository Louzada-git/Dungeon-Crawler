extends SceneTree
# The capsules over the models, for review, in contact sheets: every melee
# weapon at the impact of its blow (green = what cuts, blue = shaft, faint red =
# the way of the edge), and every monster with its body and its blow.
#   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1600x1000 -s res://tests/hitbox_capture.gd -- --out=/tmp/hitbox [--so=martelo,foice] [--cima]
const COLUMNS := 7
const CELL := Vector2i(300, 300)
var out: String = "/tmp/hitbox"
var only: PackedStringArray = []
var above: bool = false
var game: DungeonGame
var cam: Camera3D
var marks: Array = []
var cells: Array = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--so="):
			only = a.trim_prefix("--so=").split(",", false)
		elif a == "--cima":
			above = true
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://teste_hitbox_foto.json"
	root.add_child(game)
	run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func clear_marks() -> void:
	for m in marks:
		m.queue_free()
	marks.clear()

func draw(cap: Array, color: Color) -> void:
	var a: Vector3 = cap[0]
	var b: Vector3 = cap[1]
	var mesh := CapsuleMesh.new()
	mesh.radius = float(cap[2])
	mesh.height = a.distance_to(b) + 2.0 * float(cap[2])
	mesh.radial_segments = 10
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	game.add_child(node)
	var up: Vector3 = (b - a).normalized() if a.distance_to(b) > 0.001 else Vector3.UP
	var side: Vector3 = up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	node.global_transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
	marks.append(node)

func show_swing(s: Swing) -> void:
	for i in 9:
		var edge: Array = s.capsule_at(lerpf(s.span.x, s.span.y, i / 8.0))
		draw([edge[0], edge[1], 0.012], Color(1, 0.25, 0.1, 0.6))
	for c in s.capsules_at(s.impact, s.attacker.global_position):
		draw(c, Color(0.3, 0.5, 1.0, 0.45) if c[3] else Color(0.2, 1.0, 0.3, 0.42))

func look(center: Vector3, size: float) -> void:
	cam.global_position = center + (Vector3(0.01, 4.6, 0.6) if above else Vector3(0.3, 0.5, 4.4)) * size
	cam.look_at(center)

func shot() -> void:
	await frames(2)
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_viewport().get_texture().get_image()
	var side: int = picture.get_height()
	@warning_ignore("integer_division")
	picture = picture.get_region(Rect2i((picture.get_width() - side) / 2, 0, side, side))
	picture.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	picture.convert(Image.FORMAT_RGB8)
	cells.append(picture)

func sheet(name: String) -> void:
	if cells.is_empty():
		return
	var rows: int = ceili(cells.size() / float(COLUMNS))
	var whole := Image.create(CELL.x * mini(COLUMNS, cells.size()), CELL.y * rows, false, Image.FORMAT_RGB8)
	for i in cells.size():
		@warning_ignore("integer_division")
		whole.blit_rect(cells[i], Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * (i % COLUMNS), CELL.y * (i / COLUMNS)))
	whole.save_png("%s/%s.png" % [out, name])
	print("FOLHA %s/%s.png" % [out, name])
	cells.clear()

func open_cell() -> Vector3:
	for c in game.layout.floors:
		var ok: bool = true
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				ok = ok and game.layout.is_floor(c + Vector2i(dx, dy)) and not game.layout.pathfinder.is_point_solid(c + Vector2i(dx, dy))
		if ok:
			return game.layout.to_world(c)
	return game.layout.to_world(game.layout.spawn)

func run() -> void:
	await frames(20)
	if game.choosing_character:
		game.ui.creation_panel.confirmed.emit(game.ui.creation_panel.choice())
	game.leave_title(false) if game.title_open else null
	await frames(4)
	for e in game.enemies:
		e.set_physics_process(false)
		e.visible = false
	game.ui.visible = false
	var p: DungeonPlayer = game.player
	p.set_physics_process(false)
	p.position = open_cell()
	p.facing = Vector3.RIGHT
	p.attack_facing = Vector3.RIGHT
	p.visual.rotation.y = PI / 2
	p.animator.active = false
	var light := OmniLight3D.new()
	light.omni_range = 9
	light.light_energy = 2.2
	game.add_child(light)
	light.global_position = p.position + Vector3(0.5, 2.4, 2.2)
	cam = Camera3D.new()
	game.add_child(cam)
	cam.fov = 38
	cam.current = true
	var sk: Skeleton3D = Visuals.skeleton(p.visual)
	var names: Array = []
	for id in [""] + Items.DATA.keys():
		if id != "" and not str(Items.DATA[id].get("style", "")) in ["slash", "thrust", "smash"] or not only.is_empty() and not id in only:
			continue
		if id != "":
			game.inventory.capacity = 999
			game.inventory.add(id)
		game.inventory.equipped = id
		p.refresh_weapon()
		p.attack_item = id
		var w: Dictionary = CharacterSheet.base_stats(id)
		p.attack_weapon = w
		p.attack_timer = 1.0
		var name: String = p.attack_animation(w)
		var s := Swing.of_player(game, w, id, name, 1.0)
		Hitbox.pose_at(p.animator, sk, name, s.impact * p.animator.get_animation(name).length)
		p._process(0.0)
		clear_marks()
		show_swing(s)
		look(p.position + Vector3(0.6, 1.0, 0), 0.85)
		await shot()
		names.append(id if id != "" else "punhos")
	print("ARMAS ", names)
	sheet("armas")
	clear_marks()
	p.visible = false
	names.clear()
	for kind in EnemyTypes.DATA:
		if not only.is_empty() and not kind in only:
			continue
		var e := DungeonEnemy.new()
		e.game = game
		e.kind = kind
		e.position = p.position
		game.add_child(e)
		e.set_physics_process(false)
		e.committed = Vector3.RIGHT
		e.disguised = false
		if kind == "mimico":
			e.creature.disguise(false)
		e.visual.rotation.y = PI / 2
		e.health_label.visible = false
		var s := Swing.of_monster(e, "attack", 1.0)
		if e.animator:
			e.animator.active = false
			Hitbox.pose_at(e.animator, Visuals.skeleton(e.visual), "attack", s.impact * e.animator.get_animation("attack").length)
			e.visual.position += Vector3.RIGHT * s.throw
		await frames(2)
		clear_marks()
		for c in Hitbox.enemy_body(e):
			draw(c, Color(0.35, 0.6, 1.0, 0.3))
		show_swing(s)
		var size: float = float(e.stats.get("scale", 1.0))
		look(e.position + Vector3(0.5, 0.95, 0) * size, 0.95 * maxf(0.8, size))
		await shot()
		names.append(kind)
		e.free()
	print("MONSTROS ", names)
	sheet("monstros")
	DirAccess.remove_absolute(game.save_path)
	quit()
