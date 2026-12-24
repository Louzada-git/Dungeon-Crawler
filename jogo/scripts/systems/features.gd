extends RefCounted
class_name Features
## Things of the floor that answer to E: the reliquary a guard leaves, blood
## altars, fountains and inscribed stones. Used ones are kept in game.marks.

const REACH := 2.3
static var STONES: Dictionary = DataFile.read("res://data/lapides.json")

static func build(game: DungeonGame) -> void:
	for entry in game.layout.world.get("features", []):
		var cell: Vector2i = DungeonLayout.cell(entry["cell"])
		var at: Vector3 = game.layout.to_world(cell)
		var data: Dictionary = {"id": str(entry["id"]), "type": str(entry["type"]), "cell": cell, "pos": at, "node": null}
		game.features.append(data)
		if data["type"] == "relicario":
			continue  # it rises when the guard falls (raise_reliquary)
		var turn: float = WorldBuilder.room_turn(game.layout, cell)
		data["node"] = WorldBuilder.prop(game.world_root, data["type"], at, turn)
		var size: Vector3 = {"altar": Vector3(1.5, 1.0, 1.0), "fonte": Vector3(1.4, 1.0, 1.4), "lapide": Vector3(0.9, 1.3, 0.5)}[data["type"]]
		if absf(sin(turn)) > 0.5:
			size = Vector3(size.z, size.y, size.x)
		Visuals.collider(game.world_root, size, at + Vector3(0, size.y / 2, 0))
		game.layout.pathfinder.set_point_solid(cell, true)
		var light: Array = {"altar": [Color("e0483a"), 1.4, 5.0], "fonte": [Color("7fd8f0"), 1.5, 5.5], "lapide": [Color("8fe0d0"), 0.9, 3.5]}[data["type"]]
		data["light"] = WorldBuilder.glow(game.world_root, at + Vector3(0, 1.4, 0), light[0], light[1], light[2])
		if data["type"] == "fonte" and not game.marks.has(data["id"]):
			data["water"] = WorldBuilder.prop(game.world_root, "fonte_agua", at, turn)
		if game.marks.has(data["id"]):
			_fade(data)

static func _fade(data: Dictionary) -> void:
	if data.get("light") != null and is_instance_valid(data["light"]):
		data["light"].set_meta("energia", 0.0)
		data["light"].light_energy = 0.0
	if data.get("water") != null and is_instance_valid(data["water"]):
		data["water"].queue_free()

static func find(game: DungeonGame, type: String) -> Dictionary:
	for f in game.features:
		if f["type"] == type:
			return f
	return {}

static func raise_reliquary(game: DungeonGame, show: bool = true) -> void:
	var data: Dictionary = find(game, "relicario")
	if data.is_empty() or data["node"] != null or game.marks.has(data["id"]):
		return
	var node: Node3D = WorldBuilder.prop(game.world_root, "relicario", data["pos"])
	data["node"] = node
	data["body"] = Visuals.collider(game.world_root, Vector3(1.1, 1.0, 1.1), data["pos"] + Vector3(0, 0.5, 0))
	game.layout.pathfinder.set_point_solid(data["cell"], true)
	data["light"] = WorldBuilder.glow(game.world_root, data["pos"] + Vector3(0, 1.7, 0), Color("ffe0a0"), 2.0, 6.0)
	if show:
		node.position.y = -1.3
		node.create_tween().tween_property(node, "position:y", 0.0, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		Vfx.dust_ring(game, data["pos"], 1.0)
		game.sound.play_at("pedra", data["pos"], 0.8)
		# Whoever is standing there steps aside.
		var gap: Vector3 = game.player.position - data["pos"]
		gap.y = 0
		if gap.length() < 1.2:
			game.player.position = data["pos"] + (gap.normalized() if gap.length() > 0.05 else Vector3.BACK) * 1.3

## The one within reach that still has something to say, or {}.
static func near(game: DungeonGame) -> Dictionary:
	for f in game.features:
		if f["node"] == null or (game.marks.has(f["id"]) and f["type"] != "lapide"):
			continue
		if game.player.position.distance_to(f["pos"]) < REACH:
			return f
	return {}

static func prompt(game: DungeonGame, data: Dictionary) -> String:
	match data["type"]:
		"relicario":
			return "E   RELICÁRIO  ·  escolha uma relíquia"
		"altar":
			return "E   ALTAR DE SANGUE  ·  %d de vida máxima por uma relíquia" % price(game)
		"fonte":
			return "E   BEBER DA FONTE  ·  cura tudo, uma vez só"
	return "E   LER A LÁPIDE"

static func price(game: DungeonGame) -> int:
	return roundi(game.player.max_health * float(Relics.DATA.get("altar", {}).get("custo", 0.18)))

static func use(game: DungeonGame, data: Dictionary) -> void:
	match data["type"]:
		"relicario":
			game.ui.open_relics(data, game.relics.offer(3, _seed(game, 7)), 0)
		"altar":
			game.ui.open_relics(data, game.relics.offer(int(Relics.DATA.get("altar", {}).get("ofertas", 2)), _seed(game, 31)), price(game))
		"fonte":
			var player = game.player
			player.health = player.max_health
			player.stamina = player.max_stamina
			player.bleeding = false
			player.burning = 0.0
			game.marks[data["id"]] = true
			_fade(data)
			game.sound.play_at("fonte", data["pos"], 0.8)
			game.message("A água é morna. As feridas fecham.", 3)
		"lapide":
			var region: String = str(game.region()["id"])
			var line: String = str(STONES.get("andares", {}).get(str(game.current_floor), STONES.get("sem_fundo", {}).get(region, "")))
			game.message("“%s”" % line, 9)
			game.sound.play_at("pedra", data["pos"], 0.3)

static func _seed(game: DungeonGame, salt: int) -> int:
	return LabyrinthGenerator.floor_seed(game.labyrinth_seed, game.current_floor) ^ (salt * 7919)

## The player chose `id` at this feature, paying `cost` of maximum health.
static func take(game: DungeonGame, data: Dictionary, id: String, cost: int) -> bool:
	if game.marks.has(data["id"]) or not game.relics.add(id):
		return false
	game.marks[data["id"]] = true
	game.blood_paid += cost
	var before: float = game.player.max_health
	game.apply_attributes(false)
	# More maximum life comes already healed.
	if game.player.max_health > before:
		game.player.health += game.player.max_health - before
	_fade(data)
	if data["type"] == "relicario":
		if is_instance_valid(data["node"]):
			data["node"].queue_free()
		if is_instance_valid(data.get("body")):
			data["body"].queue_free()
		game.layout.pathfinder.set_point_solid(data["cell"], false)
		data["node"] = null
		Vfx.dust_ring(game, data["pos"], 0.8)
	game.sound.play_at("reliquia", game.player.global_position, 0.8)
	game.message("%s. %s" % [Relics.title(id), Relics.text(id)], 5)
	return true
