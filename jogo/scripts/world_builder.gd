extends RefCounted
class_name WorldBuilder
## Builds the 3D scene of a floor from its description: floor and wall tiles
## (as MultiMeshes, so floors with hundreds of rooms stay light), colliders,
## torches, furniture, shelter (with its campfire), stairs and containers.

## Tiles are batched per area of CHUNK × CHUNK cells. The compatibility renderer
## lights each object with at most 8 lights: one batch for the whole floor left
## most torches lighting nothing but themselves. Small batches also drop out of
## the camera's view when they are far.
const CHUNK := 4

const FURNITURE_SIZE := {
	"mesa": Vector3(1.4, 0.8, 0.75), "catre": Vector3(0.85, 0.55, 1.95), "banco": Vector3(1.03, 0.48, 0.38),
	"pilar": Vector3(0.7, 2.35, 0.7), "rochas": Vector3(0.9, 0.5, 0.9), "estatua": Vector3(0.8, 1.9, 0.8),
	"sarcofago": Vector3(0.95, 0.75, 1.95), "caixao": Vector3(0.7, 0.5, 1.8), "canos": Vector3(1.1, 0.6, 1.2),
	"caldeira": Vector3(1.0, 1.7, 1.0), "carrinho": Vector3(0.85, 0.9, 1.05), "carroca": Vector3(1.0, 0.8, 1.15),
	"velas": Vector3(0.4, 0.4, 0.4), "cogumelos": Vector3(0.6, 0.5, 0.5), "braseiro": Vector3(0.7, 0.9, 0.7),
}

## Pieces that break when a weapon hits them (Breakables).
const FRAGILE := ["barril", "caixote", "vaso", "urna", "saco"]

## Pieces that shine: colour, energy, range, height and flame ("" = none).
const LIGHTS := {
	"cogumelos": ["7fe8d6", 1.5, 5.5, 0.7, ""], "velas": ["ffb45e", 1.5, 5.0, 0.7, ""],
	"braseiro": ["ff8a3a", 2.0, 6.5, 1.2, "chama"], "caldeira": ["ff7a2e", 1.0, 3.6, 0.7, ""],
}

## Height of the ceiling, seen only in third person.
const CEILING := 4.4

static func prop(world: Node3D, id: String, pos: Vector3, rotation: float = 0.0, factor: float = 1.0) -> Node3D:
	var path: String = Regions.piece_path(str(world.get_meta("region", "cisternas")), id)
	var node = Visuals.scene(path, factor) if path != "" else Visuals.model(id, factor)
	world.add_child(node)
	node.position = pos
	node.rotation.y = rotation
	return node

static func environment(game: DungeonGame) -> void:
	var node := WorldEnvironment.new()
	node.name = "Ambiente"
	var env := Environment.new()
	# Depth fog, only in third person (main.set_camera_mode): it hides the far
	# end of long halls.
	env.fog_sky_affect = 0.0
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	# Embers, lava and flames bleed light around them.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.92
	node.environment = env
	game.add_child(node)
	# A weak light from above: enough to read the floor, too little to feel safe.
	var sun := DirectionalLight3D.new()
	sun.name = "LuzDeCima"
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70
	sun.directional_shadow_split_1 = 0.2
	game.add_child(sun)

## Slices of the shadow from above: each one draws the walls again. From above
## everything is at about the same distance, so one is enough; third person
## needs a fine one near the camera.
static func slice_shadow(game: DungeonGame, third: bool) -> void:
	var sun = game.get_node_or_null("LuzDeCima")
	if sun:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if third else DirectionalLight3D.SHADOW_ORTHOGONAL

## Colours of the region the floor belongs to.
static func apply_region(game: DungeonGame, region: Dictionary) -> void:
	var holder = game.get_node_or_null("Ambiente")
	if holder:
		var env: Environment = holder.environment
		backdrop(env, region, game.third_person())
		env.fog_light_color = Regions.color(region["neblina"])
		env.fog_density = float(region["densidade"])
		env.ambient_light_color = Regions.color(region["ambiente"][0])
		env.ambient_light_energy = float(region["ambiente"][1])
	var sun = game.get_node_or_null("LuzDeCima")
	if sun:
		sun.light_color = Regions.color(region["sol"][0])
		sun.light_energy = float(region["sol"][1])

## What shows where there is nothing: darkness from above; in third person the
## fog itself, or a gap at the end of a hall would be a black hole.
static func backdrop(env: Environment, region: Dictionary, third: bool) -> void:
	# The fog goes in as it is, to match the far walls: converted, it came out
	# pure black at the end of a hall.
	env.background_color = Regions.color(region["neblina"]) if third else Regions.color(region["fundo"]).srgb_to_linear()

## Removes the current floor: scene, containers and monsters.
static func clear(game: DungeonGame) -> void:
	if is_instance_valid(game.world_root):
		game.world_root.queue_free()
	for c in game.containers:
		if is_instance_valid(c.get("node")):
			c["node"].queue_free()
	for e in game.enemies:
		if is_instance_valid(e):
			e.queue_free()
	game.containers.clear()
	game.enemies.clear()
	game.breakables.clear()
	game.features.clear()
	for group in ["projeteis", "perigos"]:
		for node in game.get_tree().get_nodes_in_group(group):
			node.queue_free()

static var _tile_meshes: Dictionary = {}

## Mesh, placement and material of a tile piece (read once per file).
static func _tile_mesh(model: String) -> Dictionary:
	if not _tile_meshes.has(model):
		var scene: Node3D = Visuals.scene(model, 1.0)
		var found: Dictionary = {}
		for child in scene.get_children():
			if child is MeshInstance3D:
				found = {"mesh": child.mesh, "local": child.transform, "material": child.material_override}
				break
		scene.free()
		_tile_meshes[model] = found
	return _tile_meshes[model]

## Box an area's tiles can occupy: its cells, plus the walls on their edges
## (half a cell out, and their thickness), up to the ceiling.
static func area_box(area: Vector2i) -> AABB:
	var edge: float = DungeonLayout.CELL * 0.5 + 0.5
	var first := Vector3(area.x * CHUNK, 0, area.y * CHUNK) * DungeonLayout.CELL
	var span: float = (CHUNK - 1) * DungeonLayout.CELL + 2.0 * edge
	return AABB(first - Vector3(edge, 0, edge), Vector3(span, CEILING, span))

## Area of the floor a cell belongs to (see CHUNK).
static func chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(cell.x / float(CHUNK)), floori(cell.y / float(CHUNK)))

## Adds a tile transform to its area's list in `groups` (area -> transforms).
static func _add_tile(groups: Dictionary, cell: Vector2i, t: Transform3D) -> void:
	var key: Vector2i = chunk_of(cell)
	if not groups.has(key):
		groups[key] = []
	groups[key].append(t)

## One MultiMeshInstance3D for the tiles of one model in one area (`model` when
## the batch has its own name, like the two sets of front walls).
static func _batch(world: Node3D, id: String, transforms: Array, model: String = "", area: Vector2i = Vector2i.ZERO) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var tile: Dictionary = _tile_mesh(Regions.piece_path(str(world.get_meta("region", "cisternas")), model if model != "" else id))
	if tile.is_empty():
		return null
	var local: Transform3D = tile["local"]
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = tile["mesh"]
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i] * local)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.name = "Lote_%s_%d_%d" % [id, area.x, area.y]
	instance.set_meta("area", area)
	if tile["material"]:
		instance.material_override = tile["material"]
	# What casts the shadow of the walls is another batch (_shadows); floors and
	# ceilings have nothing under them to darken.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(instance)
	return instance

## The shadow of the walls comes from its own batches: the same walls, without
## paint, joined over larger areas. A light draws every caster again for each
## slice of its shadow, and wall by wall that was nine tenths of the frame.
const SHADOW_CHUNK := 8
static var _shadow_meshes: Dictionary = {}
static var _shadow_material: StandardMaterial3D

## The shape of a piece alone: one surface, positions only.
static func _shadow_mesh(path: String) -> Mesh:
	if not _shadow_meshes.has(path):
		var source: Mesh = _tile_mesh(path)["mesh"]
		var points := PackedVector3Array()
		var indices := PackedInt32Array()
		var known: Dictionary = {}
		for v in source.get_faces():
			if not known.has(v):
				known[v] = points.size()
				points.append(v)
			indices.append(known[v])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_INDEX] = indices
		var shape := ArrayMesh.new()
		shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if _shadow_material == null:
			_shadow_material = StandardMaterial3D.new()
		shape.surface_set_material(0, _shadow_material)
		_shadow_meshes[path] = shape
	return _shadow_meshes[path]

## Shadow batches of one set of walls (piece -> area -> transforms). `front`
## says in which view they stand, as in apply_view ("" = both).
static func _shadows(world: Node3D, pieces: Dictionary, front: String = "") -> void:
	for id in pieces:
		if not id.begins_with("parede"):
			continue
		var path: String = Regions.piece_path(str(world.get_meta("region", "cisternas")), id)
		if _tile_mesh(path).is_empty():
			continue
		var areas: Dictionary = {}
		for area in pieces[id]:
			var wide := Vector2i(floori(area.x * CHUNK / float(SHADOW_CHUNK)), floori(area.y * CHUNK / float(SHADOW_CHUNK)))
			if not areas.has(wide):
				areas[wide] = []
			areas[wide].append_array(pieces[id][area])
		for area in areas:
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = _shadow_mesh(path)
			multimesh.instance_count = areas[area].size()
			for i in areas[area].size():
				multimesh.set_instance_transform(i, areas[area][i] * _tile_mesh(path)["local"])
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = multimesh
			instance.name = "Sombra_%s%s_%d_%d" % [front, id, area.x, area.y]
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			if front != "":
				instance.set_meta("frente", front)
			world.add_child(instance)

## Doorways grow in third person, where the camera passes under them. In the
## isometric view they keep the low size, so they do not hide the hero.
const ARCH_TALL: float = 1.45

## Front walls: cut low for the isometric camera (so the room shows), whole in
## third person (the camera is down among them).
static func apply_view(world: Node3D, third_person: bool) -> void:
	if not is_instance_valid(world):
		return
	world.set_meta("terceira", third_person)
	for node in world.get_children():
		if node.has_meta("arco"):
			node.scale.y = ARCH_TALL if third_person else 1.0
		if node.has_meta("frente"):
			node.visible = (node.get_meta("frente") == "alta") == third_person

## The front-wall batches: "baixa" (cut low) or "alta" (whole).
static func front_walls(world: Node3D, which: String) -> Array:
	return world.get_children().filter(func(n): return n.get_meta("frente", "") == which)

static func build(game: DungeonGame) -> void:
	var layout = game.layout
	var region: Dictionary = game.region()
	var world := Node3D.new()
	world.name = "Dungeon"
	world.set_meta("region", region["id"])
	game.add_child(world)
	game.world_root = world
	apply_region(game, region)
	var flicker := Vfx.Flicker.new()
	flicker.name = "LuzesTremulas"
	world.add_child(flicker)
	var extent := Vector3(layout.size.x * DungeonLayout.CELL + 8, 1, layout.size.y * DungeonLayout.CELL + 8)
	Visuals.collider(world, extent, Vector3(extent.x * 0.5 - 4, -0.48, extent.z * 0.5 - 4)).name = "Ground"
	# Stops the third-person camera under the ceiling.
	Visuals.collider(world, Vector3(extent.x, 0.5, extent.z), Vector3(extent.x * 0.5 - 4, CEILING + 0.25, extent.z * 0.5 - 4)).name = "Teto"
	# Tile transforms per piece, each split by area (see CHUNK).
	var tiles: Dictionary = {}
	# Front walls in two versions: low (isometric cutaway) and whole (third
	# person); upper walls and ceiling also belong to the third person only.
	var front_low: Dictionary = {}
	var front_tall: Dictionary = {}
	var walls: Dictionary = {}
	var room_cells: Dictionary = {}
	var torches: Array = []
	for room in layout.rooms:
		var r: Rect2i = room["rect"]
		for x in range(r.position.x, r.end.x):
			for y in range(r.position.y, r.end.y):
				room_cells[Vector2i(x, y)] = true
	var into := func(group: Dictionary, piece: String, cell: Vector2i, t: Transform3D) -> void:
		if not group.has(piece):
			group[piece] = {}
		_add_tile(group[piece], cell, t)
	var upside := Basis(Vector3.RIGHT, PI)
	for cell in layout.floors:
		var center: Vector3 = layout.to_world(cell)
		var liquid: String = str(layout.liquids.get(cell, ""))
		# Four one-metre slabs per cell.
		for k in 4:
			var at := center + Vector3(-0.5 if k % 2 == 0 else 0.5, 0, -0.5 if k < 2 else 0.5)
			if liquid != "lava":
				var slab := Vector2i(cell.x * 2 + k % 2, cell.y * 2 + (0 if k < 2 else 1))
				into.call(tiles, "piso_fundo" if liquid != "" else Regions.pick(region["pisos"], slab), cell, Transform3D(Basis(), at))
			into.call(front_tall, "piso_fundo", cell, Transform3D(upside, at + Vector3(0, CEILING, 0)))
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var adjacent: Vector2i = cell + offset
			if layout.is_floor(adjacent):
				continue
			walls[adjacent] = true
			var basis := Basis(Vector3.UP, wall_turn(offset))
			var at := center + Vector3(offset.x, 0, offset.y)
			var piece: String = Regions.pick(region["paredes"], cell, offset.x * 3 + offset.y)
			into.call(front_tall, "parede_alta", cell, Transform3D(basis, at))
			# Keep foreground cutaways while back walls retain human-scale height.
			if offset.x > 0 or offset.y > 0:
				into.call(front_low, "parede_a", cell, Transform3D(basis.scaled(Vector3(1, 0.17, 1)), at))
				into.call(front_tall, piece, cell, Transform3D(basis, at))
				continue
			if piece in ["parede_a", "parede_b"] and room_cells.has(cell):
				# Torches keep their distance: pools of light with dark between them.
				var spot := center + Vector3(offset.x * 0.72, 1.24, offset.y * 0.72)
				if piece == "parede_a" and torches.all(func(t): return t.distance_to(spot) > 8.5):
					torches.append(spot)
					torch(world, spot, region)
			into.call(tiles, piece, cell, Transform3D(basis, at))
	for id in tiles:
		for area in tiles[id]:
			_batch(world, id, tiles[id][area], "", area)
	for id in front_low:
		for area in front_low[id]:
			_batch(world, "frente_baixa_" + id, front_low[id][area], id, area).set_meta("frente", "baixa")
	for id in front_tall:
		for area in front_tall[id]:
			_batch(world, "frente_alta_" + id, front_tall[id][area], id, area).set_meta("frente", "alta")
	_shadows(world, tiles)
	_shadows(world, front_low, "baixa")
	_shadows(world, front_tall, "alta")
	apply_view(world, game.camera_rig != null and game.camera_rig.third_person())
	_wall_colliders(world, walls)
	Liquids.build(world, layout)
	for entry in layout.world.get("arches", []):
		_arch(world, layout, DungeonLayout.cell(entry["cell"]), DungeonLayout.cell(entry["dir"]))
	# Furniture is placed against room boundaries, outside the navigation lane.
	var index: int = -1
	for entry in layout.world["furniture"]:
		index += 1
		var cell: Vector2i = DungeonLayout.cell(entry["cell"])
		var at: Vector3 = layout.to_world(cell)
		var id: String = entry["model"]
		if game.marks.has("peca_%d" % index):
			continue
		var turn: float = deg_to_rad(float(entry.get("rotation", 0.0)))
		var node: Node3D = prop(world, id, at, turn)
		var size: Vector3 = FURNITURE_SIZE.get(id, Vector3(0.72, 0.8, 0.72))
		if absf(sin(turn)) > 0.5:
			size = Vector3(size.z, size.y, size.x)
		var body: StaticBody3D = Visuals.collider(world, size, at + Vector3(0, size.y / 2, 0))
		layout.pathfinder.set_point_solid(cell, true)
		if id in FRAGILE:
			game.breakables.append({"id": "peca_%d" % index, "model": id, "node": node, "body": body, "cell": cell})
		if LIGHTS.has(id):
			var shine: Array = LIGHTS[id]
			glow(world, at + Vector3(0, shine[3], 0), Color(shine[0]), shine[1], shine[2])
			if shine[4] != "":
				Vfx.flame(world, at + Vector3(0, 0.8, 0), 1.5, shine[4])
		if id == "mesa":
			prop(world, "vaso", at + Vector3(0.3, 0.81, 0))
			prop(world, "saco", at + Vector3(-0.3, 0.81, 0), 0, 0.6)
	if layout.world.get("has_shelter", true):
		var camp = _way_up(world, layout, layout.camp_exit)
		camp.name = "SaidaDoAbrigo"
		campfire(world, game.camp_position)
	if layout.world.get("stairs_up") != null:
		var up: Vector2i = DungeonLayout.cell(layout.world["stairs_up"])
		_way_up(world, layout, up).name = "EscadaSobe"
	if layout.world.has("stairs_down"):
		var down: Vector2i = DungeonLayout.cell(layout.world["stairs_down"])
		var turn: float = room_turn(layout, down)
		var gate = prop(world, "descida", layout.to_world(down), turn)
		gate.name = "EscadaDesce"
		glow(world, layout.to_world(down) + Vector3(0, 1.4, 0).rotated(Vector3.UP, turn) + Vector3(sin(turn), 0, cos(turn)) * 0.4, Color("8fe0d0"), 0.9, 4.0)
		game.stairs_sign = _sign(world, "Descida", layout.to_world(down) + Vector3(0, 2.7, 0), Color("d98a6a"))
	Features.build(game)

## The way back up: a doorway in the wall, or loose steps away from one.
static func _way_up(world: Node3D, layout, cell: Vector2i) -> Node3D:
	var at: Vector3 = layout.to_world(cell)
	for d in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]:
		if not layout.is_floor(cell + d):
			return prop(world, "descida", at, wall_turn(d))
	return prop(world, "escada", at, PI)

## Turn of a wall piece (its front is +Z) so that it faces the cell it borders.
static func wall_turn(offset: Vector2i) -> float:
	if offset == Vector2i.LEFT:
		return PI / 2
	if offset == Vector2i.RIGHT:
		return -PI / 2
	return 0.0 if offset == Vector2i.UP else PI

## Turn of a piece that leans on a wall and faces the room.
static func room_turn(layout, cell: Vector2i) -> float:
	for d in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		if not layout.is_floor(cell + d):
			return wall_turn(d)
	return 0.0

## Arch over a two-cell opening, with solid posts.
static func _arch(world: Node3D, layout, cell: Vector2i, dir: Vector2i) -> void:
	var along := Vector3(absi(dir.y), 0, absi(dir.x))
	var at: Vector3 = layout.to_world(cell) + along + Vector3(dir.x, 0, dir.y)
	var arch := prop(world, "arco", at, PI / 2 if dir.x != 0 else 0.0)
	arch.set_meta("arco", true)
	arch.scale.y = ARCH_TALL if world.get_meta("terceira", false) else 1.0
	for side in [-1.0, 1.0]:
		Visuals.post(world, 0.2, 2.2, at + along * 1.86 * side + Vector3(0, 1.1, 0))

## A steady light that trembles like fire.
static func glow(world: Node3D, pos: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	world.add_child(light)
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	_tremble(world, light)
	return light

## Colliders of the wall cells: runs of neighbouring cells along each row, and
## runs that repeat on the rows below joined into one box, instead of one box
## per cell (thousands on big floors). The same space is covered.
static func _wall_colliders(world: Node3D, walls: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Paredes"
	world.add_child(body)
	var rows: Dictionary = {}
	for cell in walls:
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)
	# Runs along the rows: (first x, last x) -> the rows that have that run.
	var runs: Dictionary = {}
	for y in rows:
		var xs: Array = rows[y]
		xs.sort()
		var first: int = xs[0]
		for i in xs.size():
			if i < xs.size() - 1 and xs[i + 1] == xs[i] + 1:
				continue
			var key := Vector2i(first, xs[i])
			if not runs.has(key):
				runs[key] = []
			runs[key].append(y)
			if i < xs.size() - 1:
				first = xs[i + 1]
	var boxes: Dictionary = {}
	for key in runs:
		var ys: Array = runs[key]
		ys.sort()
		var top: int = ys[0]
		for i in ys.size():
			if i < ys.size() - 1 and ys[i + 1] == ys[i] + 1:
				continue
			var cells := Vector2i(key.y - key.x + 1, ys[i] - top + 1)
			if not boxes.has(cells):
				var box := BoxShape3D.new()
				box.size = Vector3(cells.x * DungeonLayout.CELL, 5, cells.y * DungeonLayout.CELL)
				boxes[cells] = box
			var shape := CollisionShape3D.new()
			shape.shape = boxes[cells]
			shape.position = Vector3((key.x + key.y) * 0.5 * DungeonLayout.CELL, 1.5, (top + ys[i]) * 0.5 * DungeonLayout.CELL)
			body.add_child(shape)
			if i < ys.size() - 1:
				top = ys[i + 1]
	return body

static func _sign(world: Node3D, text: String, pos: Vector3, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = pos
	label.font_size = 30
	label.pixel_size = 0.006
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font = UiStyle.caps_font()
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.8)
	world.add_child(label)
	return label

static func torch(world: Node3D, pos: Vector3, region: Dictionary) -> void:
	prop(world, "tocha", pos)
	glow(world, pos + Vector3(0, 0.65, 0), Regions.color(region["tocha"][0]), float(region["tocha"][1]), 6.5)
	Vfx.flame(world, pos + Vector3(0, 0.64, 0))

## Lights registered here tremble like fire (Vfx.Flicker, one per floor).
static func _tremble(world: Node3D, light: OmniLight3D) -> void:
	var flicker = world.get_node_or_null("LuzesTremulas")
	if flicker:
		flicker.add(light)

const LOG_COLOR := Color("4a3322")

## Campfire in the shelter, in the middle of the resting ring: three crossed
## logs, embers, flames and a warm light. A small collider keeps the adventurer
## beside the fire instead of in it (resting works up to 1,6 m away).
static func campfire(world: Node3D, pos: Vector3) -> Node3D:
	var fire := Node3D.new()
	fire.name = "Fogueira"
	world.add_child(fire)
	fire.position = pos
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.3
	cylinder.height = 0.5
	shape.shape = cylinder
	shape.position.y = 0.25
	body.add_child(shape)
	fire.add_child(body)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = LOG_COLOR
	wood.roughness = 0.95
	var piece := CylinderMesh.new()
	piece.top_radius = 0.065
	piece.bottom_radius = 0.075
	piece.height = 0.78
	piece.radial_segments = 6
	piece.rings = 1
	for i in 3:
		var part := MeshInstance3D.new()
		part.mesh = piece
		part.material_override = wood
		fire.add_child(part)
		# Lying down, crossed at the centre and a little raised there.
		part.basis = Basis(Vector3.UP, TAU * i / 3.0 + 0.3) * Basis(Vector3.RIGHT, PI / 2 - 0.22)
		part.position = Vector3(0, 0.09, 0)
	var embers := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.26
	disc.bottom_radius = 0.30
	disc.height = 0.04
	disc.radial_segments = 8
	embers.mesh = disc
	embers.material_override = Visuals.material(Color("8a2f12"), true)
	embers.position.y = 0.02
	fire.add_child(embers)
	Vfx.flame(fire, Vector3(0, 0.05, 0), 1.6)
	Vfx.flame(fire, Vector3(0.09, 0.04, 0.06), 1.15)
	Vfx.flame(fire, Vector3(-0.08, 0.04, -0.05), 1.25)
	var light := OmniLight3D.new()
	fire.add_child(light)
	light.position = Vector3(0, 0.7, 0)
	light.light_color = Color("ffb067")
	light.light_energy = 1.7
	light.omni_range = 6.0
	_tremble(world, light)
	return fire

## The merchant of the floor, with a crate, a barrel and a sack beside him.
const MERCHANT_MODEL := "res://assets/regioes/bichos/mercador.glb"
static func merchant(game: DungeonGame, pos: Vector3, facing_point: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Mercador"
	game.world_root.add_child(holder)
	holder.position = pos
	var dir: Vector3 = facing_point - pos
	dir.y = 0
	if dir.length() > 0.05:
		holder.rotation.y = atan2(dir.x, dir.z)
	var body: Node3D = Visuals.scene(MERCHANT_MODEL)
	body.name = "Corpo"
	holder.add_child(body)
	Visuals.play(Visuals.animation(body), "idle")
	var solid := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	solid.add_child(shape)
	holder.add_child(solid)
	prop(holder, "caixote", Vector3(0.78, 0, -0.4), 0.3, 0.8)
	prop(holder, "barril", Vector3(-0.78, 0, -0.4), 0.0, 0.8)
	prop(holder, "saco", Vector3(0.78, 0.53, -0.4), 0.0, 0.6)
	return holder

static func add_container(game: DungeonGame, data: Dictionary) -> Node3D:
	var holder := Node3D.new()
	game.add_child(holder)
	holder.position = Vector3(data["pos"][0], 0, data["pos"][1])
	prop(holder, "bau" if data.get("chest", true) else "saco", Vector3.ZERO)
	var ring = Visuals.ring(0.63, Color("b6a274"), 0.025)
	holder.add_child(ring)
	ring.position.y = 0.06
	data["node"] = holder
	data["ring"] = ring
	return holder
