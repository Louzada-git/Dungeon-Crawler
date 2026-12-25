extends SceneTree
# Renders inventory icons from the game's own 3D models.
# Needs a display (real or virtual) and the Compatibility renderer:
#   godot --path . --rendering-driver opengl3 -s res://tools/render_icons.gd [-- ids...]
# With ids, only those icons are rendered.
# Output: res://assets/ui/icones/<id>.png (transparent, 128 px, dark outline).

const SIZE: int = 128
const OUT: String = "res://assets/ui/icones"
# Framing per item or container: [rotation in degrees, framing margin, camera pitch,
# optional share of the length to show, from the tip: poles are too thin whole].
const FRAMING = {
	"coin": [Vector3(0, -8, 0), 1.14, 42.0],
	"mapa": [Vector3(0, 18, 0), 1.10, 62.0],
	"ration": [Vector3(0, 10, 0), 1.12, 42.0],
	"peixe": [Vector3(0, 0, 28), 1.10, 14.0],
	"chave_mestra": [Vector3(0, 0, -40), 1.10, 14.0],
	"cenoura": [Vector3(0, 0, -35), 1.10, 14.0],
	"anel_prata": [Vector3(0, 28, 0), 1.14, 30.0],
	"bandage": [Vector3(0, 24, 0), 1.14, 32.0],
	"spear": [Vector3(0, 0, -45), 1.06, 35.0, 0.36],
	"lanca_longa": [Vector3(0, 0, -45), 1.06, 35.0, 0.32],
	"alabarda": [Vector3(0, 0, -45), 1.06, 35.0, 0.34],
	"tridente": [Vector3(0, 0, -45), 1.06, 35.0, 0.45],
	"tridente_brasa": [Vector3(0, 0, -45), 1.06, 35.0, 0.45],
	"bau": [Vector3(0, 30, 0), 1.18, 30.0],
	"saco": [Vector3(0, 20, 0), 1.25, 30.0],
}

## Every catalog item plus the two container kinds: [id, model name, framing].
## Items use Visuals.item_model (made-for-it .glb, block model or shared model);
## "icon_view" in the item data overrides the framing.
func entries() -> Array:
	var out: Array = [["container_chest", "bau", FRAMING["bau"]], ["container_sack", "saco", FRAMING["saco"]]]
	for id in Items.DATA:
		var data: Dictionary = Items.DATA[id]
		var framing: Array = FRAMING.get(id, [Vector3(0, 0, -45), 1.06, 35.0] if data.get("tag", "") in ["ARMA", "MUNICAO"] else [Vector3.ZERO, 1.2, 30.0])
		if data.has("icon_view"):
			var v: Dictionary = data["icon_view"]
			framing = [Vector3(v["rot"][0], v["rot"][1], v["rot"][2]), float(v.get("margin", 1.06)), float(v.get("pitch", 35.0))]
		out.append([id, "", framing])
	return out

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	render_all()

## Tight bounds from the vertices: a mesh's own box can be much bigger once
## turned (Polyy models come posed at an angle and are turned upright).
func mesh_bounds(node: Node, acc: Array) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var t: Transform3D = node.global_transform
		for s in node.mesh.get_surface_count():
			var verts = node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			if verts == null or verts.is_empty():
				continue
			var box := AABB(t * verts[0], Vector3.ZERO)
			for v in verts:
				box = box.expand(t * v)
			acc.append(box)
	for child in node.get_children():
		mesh_bounds(child, acc)

func render_all() -> void:
	var only: PackedStringArray = OS.get_cmdline_user_args()
	for item in entries():
		var id: String = item[0]
		if not only.is_empty() and not id in only:
			continue
		if Items.relic_of(id) != "":
			await relic_icon(id)
			continue
		var framing: Array = item[2]
		var entry: Array = [item[1], framing[0], framing[1], framing[2]]
		var viewport := SubViewport.new()
		viewport.size = Vector2i(SIZE, SIZE)
		viewport.transparent_bg = true
		viewport.own_world_3d = true
		viewport.msaa_3d = Viewport.MSAA_4X
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var env := WorldEnvironment.new()
		var environment := Environment.new()
		environment.background_mode = Environment.BG_CLEAR_COLOR
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color("c9c4b6")
		environment.ambient_light_energy = 0.75
		environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.environment = environment
		viewport.add_child(env)
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-50, -35, 0)
		key.light_energy = 1.05
		key.light_color = Color("fff1d8")
		viewport.add_child(key)
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(-20, 150, 0)
		rim.light_energy = 0.45
		rim.light_color = Color("b8c8d8")
		viewport.add_child(rim)
		var holder := Node3D.new()
		viewport.add_child(holder)
		var model: Node3D = Visuals.item_model(id) if Items.DATA.has(id) else load("res://assets/regioes/%s.glb" % entry[0]).instantiate()
		holder.add_child(model)
		holder.rotation_degrees = entry[1]
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		viewport.add_child(camera)
		await process_frame
		var boxes: Array = []
		mesh_bounds(holder, boxes)
		var bounds: AABB = boxes[0]
		for box in boxes:
			bounds = bounds.merge(box)
		var center: Vector3 = bounds.get_center()
		var pitch: float = deg_to_rad(entry[3])
		var direction := Vector3(0, sin(pitch), cos(pitch)).normalized()
		camera.look_at_from_position(center + direction * 10.0, center, Vector3.UP)
		# Fit the projected bounds in the frame.
		var extent: float = 0.0
		var basis := camera.global_transform.basis
		for i in 8:
			var corner: Vector3 = bounds.get_endpoint(i) - center
			extent = maxf(extent, absf(corner.dot(basis.x)))
			extent = maxf(extent, absf(corner.dot(basis.y)))
		camera.size = extent * 2.0 * entry[2]
		if framing.size() > 3:
			var share: float = framing[3]
			var tip: Vector3 = holder.transform.basis.y * bounds.size.length() * 0.5
			var ahead: Vector3 = basis.x * tip.dot(basis.x) + basis.y * tip.dot(basis.y)
			camera.position += ahead * (1.0 - share)
			camera.size *= share
		camera.near = 0.05
		camera.far = 40.0
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		outline(image, 3, Color(0.04, 0.035, 0.03, 0.92))
		image.save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, id]))
		print("ICON ", id)
		viewport.queue_free()
	quit()

## Relics keep the cut stone of the strip and of the reliquary (UiRelicIcon).
func relic_icon(id: String) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.transparent_bg = true
	viewport.msaa_2d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stone := UiRelicIcon.new(Items.relic_of(id), SIZE)
	stone.size = Vector2(SIZE, SIZE)
	viewport.add_child(stone)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, id]))
	print("ICON ", id)
	viewport.queue_free()

func outline(image: Image, radius: int, color: Color) -> void:
	var w: int = image.get_width()
	var h: int = image.get_height()
	var source: Image = image.duplicate()
	for y in h:
		for x in w:
			var here: Color = source.get_pixel(x, y)
			if here.a >= 0.6:
				continue
			var best: float = 0.0
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					if dx * dx + dy * dy > radius * radius:
						continue
					var sx: int = x + dx
					var sy: int = y + dy
					if sx < 0 or sy < 0 or sx >= w or sy >= h:
						continue
					best = maxf(best, source.get_pixel(sx, sy).a)
			if best > 0.0:
				var edge := Color(color.r, color.g, color.b, color.a * best)
				image.set_pixel(x, y, edge.blend(here) if here.a > 0.0 else edge)
