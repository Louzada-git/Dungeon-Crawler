extends RefCounted
class_name LabyrinthGenerator
## Builds one floor of the labyrinth from (seed, floor) as a world description,
## the same format as data/mundos/*.json. Same seed and floor -> same floor.
##
## The descent has nine floors in three regions (Regions, data/regioes.json);
## below the last boss the bottomless floors keep growing. Each floor has an
## entrance (the shelter on floor 1, stairs up below it), combat, supply,
## treasure, lair, ambush and shrine rooms, and a guard's chamber at the far end,
## reached by a single corridor, with the chest and the stairs down.
## Rooms are not plain boxes: corners are cut, halls get columns, and pools
## (water, bones or lava, by region) take part of the floor.

const GAP := 3
## Models that are longer on X (tables, benches) or on Z (cots).
const LONG_X := ["mesa", "banco", "canos"]
const LONG_Z := ["catre", "sarcofago", "caixao", "carrinho", "carroca"]

static var _loot: Dictionary = {}
static var _names: Dictionary = {}

static func room_target(floor_number: int) -> int:
	return Regions.rooms(floor_number)

## Monster strength by depth.
static func scaling(floor_number: int) -> Dictionary:
	return {"health": 1.0 + 0.12 * (floor_number - 1), "damage": 1.0 + 0.055 * (floor_number - 1)}

static func _data(path: String) -> Dictionary:
	return DataFile.read(path)

static func loot_tables() -> Dictionary:
	if _loot.is_empty():
		_loot = _data("res://data/saque.json").get("tabelas", {})
	return _loot

## Odds of what monsters leave, by size (saque.json "monstros").
static func monster_loot() -> Dictionary:
	return _data("res://data/saque.json").get("monstros", {})

static func room_names() -> Dictionary:
	if _names.is_empty():
		_names = _data("res://data/salas.json")
	return _names

static func floor_seed(labyrinth_seed: int, floor_number: int) -> int:
	return absi(labyrinth_seed * 1000003 + floor_number * 7919 + 17)

# --- public -----------------------------------------------------------------------

static func generate(labyrinth_seed: int, floor_number: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = floor_seed(labyrinth_seed, floor_number)
	var target: int = room_target(floor_number)
	var region: Dictionary = Regions.of(floor_number)
	var placed: Dictionary = _place_rooms(rng, target)
	var rects: Array = placed["rects"]
	var edges: Array = _connect(rng, rects, floor_number)
	var corridors: Array = _corridors(rng, rects, edges)
	var floors: Dictionary = {}
	for r in rects:
		_carve(floors, r)
	# Corridors run from centre to centre: their cells are never blocked, so the
	# shapes, columns and pools of a room cannot cut a way through it.
	var ways: Dictionary = {}
	for c in corridors:
		_carve(floors, c)
		_carve(ways, c)
	var graph: Array = _graph(rects.size(), edges)
	var depth: Array = _bfs(graph, 0)
	var types: Array = _assign_types(rng, rects, graph, depth, floor_number)
	var boss_index: int = types.find("chefe")
	var desc := {
		"versao": 2, "id": "labirinto_%d_%d" % [labyrinth_seed, floor_number], "name": "MUNDO_LABIRINTO_NOME",
		"mode": "labirinto", "seed": labyrinth_seed, "floor": floor_number, "cell_size": 2.0, "region": region["id"],
		"size": [placed["size"].x, placed["size"].y],
		"rooms": [], "corridors": [], "blocked": [], "furniture": [], "containers": [], "enemies": [],
		"liquid": [], "liquid_kind": region.get("liquido", ""), "traps": [], "features": [], "ambushes": [], "arches": [],
	}
	for c in corridors:
		desc["corridors"].append([c.position.x, c.position.y, c.size.x, c.size.y])
	var used_names: Dictionary = {}
	var occupied: Dictionary = {}
	var entrance: Rect2i = rects[0]
	# Entrance points: shelter on floor 1, stairs up on deeper floors.
	var exit_cell := Vector2i(entrance.position.x, entrance.position.y + 2)
	var camp_cell := Vector2i(entrance.position.x + 2, entrance.position.y + 2)
	var spawn_cell := Vector2i(entrance.position.x + 2, entrance.position.y + 3)
	desc["spawn"] = [spawn_cell.x, spawn_cell.y]
	desc["camp"] = [camp_cell.x, camp_cell.y]
	desc["camp_exit"] = [exit_cell.x, exit_cell.y]
	desc["has_shelter"] = floor_number == 1
	desc["stairs_up"] = null
	if floor_number > 1:
		desc["stairs_up"] = [exit_cell.x, exit_cell.y]
	for cell in [exit_cell, camp_cell, spawn_cell, spawn_cell + Vector2i(0, 1), camp_cell + Vector2i(1, 0)]:
		occupied[cell] = true
	# The way down leans on a wall of the guard's chamber; the reliquary rises near the middle.
	var boss_rect: Rect2i = rects[boss_index]
	var down: Vector2i = _free_edge(rng, boss_rect, floors, occupied, true)
	occupied[down] = true
	desc["stairs_down"] = [down.x, down.y]
	var altar_cell: Vector2i = _center(boss_rect) + Vector2i(0, -1)
	occupied[altar_cell] = true
	desc["features"].append({"id": "relicario", "type": "relicario", "cell": [altar_cell.x, altar_cell.y]})
	for i in rects.size():
		var r: Rect2i = rects[i]
		var kind: String = types[i]
		var room := {"id": "sala_%d" % i, "name": _room_name(rng, kind, used_names, region), "rect": [r.position.x, r.position.y, r.size.x, r.size.y], "type": kind, "safe": kind == "abrigo", "depth": depth[i]}
		desc["rooms"].append(room)
		_shape_room(rng, desc, r, kind, ways, occupied, region)
		_fill_room(rng, desc, i, r, kind, floors, occupied, floor_number, region)
	_place_stone(rng, desc, rects, types, floors, occupied)
	_place_traps(rng, desc, rects, types, ways, occupied, floor_number, region)
	_ensure_reachable(desc, floors)
	desc["arches"] = _arches(desc, rects, floors)
	return desc

## Problems with a description, empty when it is sound. Used by the tests.
static func validate(desc: Dictionary) -> Array:
	var problems: Array = []
	var layout := DungeonLayout.new(desc)
	var solid: Dictionary = {}
	for f in desc["furniture"]:
		solid[DungeonLayout.cell(f["cell"])] = true
	for c in layout.liquids:
		if layout.liquids[c] == "lava":
			solid[c] = true
	var reach: Dictionary = _flood(layout.floors, solid, layout.spawn)
	for f in desc.get("features", []):
		if not reach.has(DungeonLayout.cell(f["cell"])):
			problems.append("ponto inalcançável: " + str(f["id"]))
	for t in desc.get("traps", []):
		if not layout.floors.has(DungeonLayout.cell(t["cell"])):
			problems.append("armadilha fora do chão: " + str(t["id"]))
	var bosses: int = 0
	var objectives: int = 0
	var ids: Dictionary = {}
	for room in desc["rooms"]:
		var r: Rect2i = DungeonLayout.rect(room["rect"])
		var any: bool = false
		for x in range(r.position.x, r.end.x):
			for y in range(r.position.y, r.end.y):
				if reach.has(Vector2i(x, y)):
					any = true
		if not any:
			problems.append("sala inalcançável: " + room["id"])
	for c in desc["containers"]:
		var cell := DungeonLayout.cell(c["cell"])
		if not reach.has(cell):
			problems.append("recipiente inalcançável: " + c["id"])
		if ids.has(c["id"]):
			problems.append("id repetido: " + c["id"])
		ids[c["id"]] = true
		if c.get("objective", false):
			objectives += 1
		for item in c["items"]:
			if not Items.DATA.has(item):
				problems.append("item desconhecido: " + item)
	for e in desc["enemies"]:
		var cell := DungeonLayout.cell(e["cell"])
		if not reach.has(cell):
			problems.append("monstro inalcançável: " + e["id"])
		if not EnemyTypes.DATA.has(e["type"]):
			problems.append("tipo desconhecido: " + e["type"])
		if ids.has(e["id"]):
			problems.append("id repetido: " + e["id"])
		ids[e["id"]] = true
		if EnemyTypes.info(e["type"]).get("boss", false):
			bosses += 1
		if layout.is_safe(layout.to_world(cell)):
			problems.append("monstro na sala segura: " + e["id"])
		var entrance: Rect2i = DungeonLayout.rect(desc["rooms"][0]["rect"])
		if entrance.has_point(cell):
			problems.append("monstro na entrada: " + e["id"])
	for key in ["spawn", "camp", "camp_exit", "stairs_down"]:
		if not reach.has(DungeonLayout.cell(desc[key])):
			problems.append("ponto inalcançável: " + key)
	if bosses != 1:
		problems.append("chefes: %d" % bosses)
	if objectives != 1:
		problems.append("relicários: %d" % objectives)
	if desc["rooms"].size() != room_target(int(desc["floor"])):
		problems.append("salas: %d" % desc["rooms"].size())
	return problems

# --- layout -----------------------------------------------------------------------

static func _place_rooms(rng: RandomNumberGenerator, target: int) -> Dictionary:
	var area: float = target * 49.0 * 2.8 + 160.0
	var w: int = int(sqrt(area * 1.35))
	var h: int = int(area / w)
	while true:
		var rects: Array = []
		var ok: bool = true
		# The entrance first, then the guard's chamber, while there is room for both.
		for k in target:
			var i: int = 0 if k == 0 else (target - 1 if k == 1 else k - 1)
			var size := Vector2i(7, 7)
			if i == target - 1:
				# The guard's chamber: big, far from the entrance.
				size = Vector2i(rng.randi_range(10, 12), rng.randi_range(9, 11))
			elif i > 0:
				size = Vector2i(rng.randi_range(5, 9), rng.randi_range(5, 8))
				if i % 7 == 3:
					size = Vector2i(rng.randi_range(9, 11), rng.randi_range(8, 10))
			var done: bool = false
			for attempt in 400:
				var pos := Vector2i(rng.randi_range(2, w - size.x - 2), rng.randi_range(2, h - size.y - 2))
				if i == 0:
					# Entrance near the bottom-left, so the floor unfolds away from it.
					@warning_ignore("integer_division")
					pos = Vector2i(rng.randi_range(2, maxi(2, w / 5)), rng.randi_range(maxi(2, h - h / 4), h - size.y - 2))
				elif i == target - 1:
					@warning_ignore("integer_division")
					pos = Vector2i(rng.randi_range(mini(w / 2, w - size.x - 2), w - size.x - 2), rng.randi_range(2, maxi(2, h / 3)))
				var candidate := Rect2i(pos, size)
				var free: bool = true
				for other in rects:
					if candidate.grow(GAP).intersects(other):
						free = false
						break
				if free:
					rects.append(candidate)
					done = true
					break
			if not done:
				ok = false
				break
		if ok:
			var chamber: Rect2i = rects[1]
			rects.remove_at(1)
			rects.append(chamber)
			return {"rects": rects, "size": Vector2i(w, h)}
		w = int(w * 1.12) + 2
		h = int(h * 1.12) + 2
	return {}

static func _center(r: Rect2i) -> Vector2i:
	@warning_ignore("integer_division")
	return r.position + r.size / 2

## Minimum spanning tree over room centers plus a few loops for shortcuts.
## Prim's tree in O(n²): every room outside the tree keeps its nearest room in
## the tree. Ties go the way the first version (an O(n³) search) went, to the
## room that joined the tree first and then the lowest index, so a seed always
## gives the same labyrinth (saves and the explored map depend on it).
static func _connect(rng: RandomNumberGenerator, rects: Array, floor_number: int) -> Array:
	# The last room is the guard's chamber: it hangs from its nearest room, a dead end.
	var n: int = rects.size() - 1
	var centers: Array = []
	for i in n:
		centers.append(Vector2(_center(rects[i])))
	var edges: Array = []
	var linked: Dictionary = {}
	var joined_at := PackedInt32Array()
	joined_at.resize(n)
	joined_at.fill(-1)
	var best := PackedFloat64Array()
	best.resize(n)
	var nearest := PackedInt32Array()
	nearest.resize(n)
	joined_at[0] = 0
	for b in n:
		best[b] = centers[0].distance_to(centers[b])
		nearest[b] = 0
	for joined in range(1, n):
		var pick: int = -1
		for b in n:
			if joined_at[b] >= 0:
				continue
			if pick < 0 or best[b] < best[pick] or (best[b] == best[pick] and joined_at[nearest[b]] < joined_at[nearest[pick]]):
				pick = b
		var a: int = nearest[pick]
		edges.append([a, pick])
		linked["%d-%d" % [mini(a, pick), maxi(a, pick)]] = true
		joined_at[pick] = joined
		for b in n:
			if joined_at[b] < 0:
				var d: float = centers[pick].distance_to(centers[b])
				if d < best[b]:
					best[b] = d
					nearest[b] = pick
	var loop_chance: float = 0.14 + 0.03 * mini(floor_number - 1, 4)
	for a in n:
		var near: Array = _two_nearest(centers, a)
		for k in mini(2, near.size()):
			var b: int = near[k][1]
			var key := "%d-%d" % [mini(a, b), maxi(a, b)]
			if not linked.has(key) and rng.randf() < loop_chance:
				linked[key] = true
				edges.append([a, b])
	var chamber := Vector2(_center(rects[n]))
	var door: int = n - 1
	for i in range(1, n):
		if centers[i].distance_to(chamber) < centers[door].distance_to(chamber):
			door = i
	edges.append([door, n])
	return edges

## The two rooms nearest to room `a`, nearest first, as [distance, index]. A
## linear pass; only when distances tie around the first two places does it
## sort the whole list as the first version did, so the result never changes.
static func _two_nearest(centers: Array, a: int) -> Array:
	var d1: float = INF
	var d2: float = INF
	var d3: float = INF
	var i1: int = -1
	var i2: int = -1
	for b in centers.size():
		if b == a:
			continue
		var d: float = centers[a].distance_to(centers[b])
		if d < d1:
			d3 = d2
			d2 = d1
			i2 = i1
			d1 = d
			i1 = b
		elif d < d2:
			d3 = d2
			d2 = d
			i2 = b
		elif d < d3:
			d3 = d
	if i2 < 0:
		return [] if i1 < 0 else [[d1, i1]]
	if d1 < d2 and d2 < d3:
		return [[d1, i1], [d2, i2]]
	var near: Array = []
	for b in centers.size():
		if b != a:
			near.append([centers[a].distance_to(centers[b]), b])
	near.sort_custom(func(x, y): return x[0] < y[0])
	return near

## Two-cell wide L-shaped corridors between connected rooms. Of the two ways to
## bend, one that stays out of the guard's chamber wins.
static func _corridors(rng: RandomNumberGenerator, rects: Array, edges: Array) -> Array:
	var out: Array = []
	var chamber: Rect2i = rects[-1]
	for e in edges:
		var a: Vector2i = _center(rects[e[0]])
		var b: Vector2i = _center(rects[e[1]])
		var bends: Array = [[_hseg(a.x, b.x, a.y), _vseg(a.y, b.y, b.x)], [_vseg(a.y, b.y, a.x), _hseg(a.x, b.x, b.y)]]
		if rng.randf() < 0.5:
			bends.reverse()
		var way: Array = bends[0]
		if e[1] != rects.size() - 1 and (way[0].intersects(chamber.grow(1)) or way[1].intersects(chamber.grow(1))):
			way = bends[1]
		out.append_array(way)
	return out

static func _hseg(x0: int, x1: int, y: int) -> Rect2i:
	return Rect2i(mini(x0, x1), y, absi(x1 - x0) + 2, 2)

static func _vseg(y0: int, y1: int, x: int) -> Rect2i:
	return Rect2i(x, mini(y0, y1), 2, absi(y1 - y0) + 2)

static func _carve(floors: Dictionary, r: Rect2i) -> void:
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			floors[Vector2i(x, y)] = true

static func _graph(n: int, edges: Array) -> Array:
	var g: Array = []
	for i in n:
		g.append([])
	for e in edges:
		g[e[0]].append(e[1])
		g[e[1]].append(e[0])
	return g

static func _bfs(graph: Array, start: int) -> Array:
	var dist: Array = []
	dist.resize(graph.size())
	dist.fill(-1)
	dist[start] = 0
	var queue: Array = [start]
	while not queue.is_empty():
		var a: int = queue.pop_front()
		for b in graph[a]:
			if dist[b] < 0:
				dist[b] = dist[a] + 1
				queue.append(b)
	return dist

# --- rooms --------------------------------------------------------------------------

static func _assign_types(rng: RandomNumberGenerator, rects: Array, graph: Array, depth: Array, floor_number: int) -> Array:
	var n: int = rects.size()
	var types: Array = []
	types.resize(n)
	types.fill("")
	types[0] = "abrigo" if floor_number == 1 else "entrada"
	types[n - 1] = "chefe"
	# Seeded shuffle (Array.shuffle() would use the global generator).
	var order: Array = range(1, n - 1)
	for i in range(order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	@warning_ignore("integer_division")
	var wanted: Array = [["tesouro", maxi(1, n / 8)], ["santuario", 1 if n < 14 else maxi(2, n / 16)], ["emboscada", maxi(1, n / 9)], ["covil", maxi(1, n / 10)]]
	for entry in wanted:
		var left: int = entry[1]
		# Treasure and shrines like dead ends; ambushes and lairs need room to fight.
		for strict in [true, false]:
			for i in order:
				if left <= 0:
					break
				if types[i] != "" or depth[i] < 2 and strict:
					continue
				var dead_end: bool = graph[i].size() == 1
				var area: int = rects[i].get_area()
				if entry[0] in ["tesouro", "santuario"] and strict and not dead_end:
					continue
				if entry[0] in ["emboscada", "covil"] and area < (42 if strict else 30):
					continue
				types[i] = entry[0]
				left -= 1
	for i in order:
		if types[i] == "":
			types[i] = "suprimentos" if rng.randf() < 0.2 else "combate"
	return types

## The names no longer show anywhere (the owner took them out). They are still drawn
## because each draw moves the seed on: without them every saved labyrinth would change.
static func _room_name(rng: RandomNumberGenerator, kind: String, used: Dictionary, region: Dictionary) -> String:
	var data: Dictionary = room_names()
	var bases: Array = data.get("nomes", {}).get(kind, [["Sala", "f"]])
	if kind == "combate":
		bases = bases + region.get("nomes_combate", [])
	var base: Array = bases[rng.randi_range(0, bases.size() - 1)]
	if kind == "abrigo":
		return bases[0][0]
	if kind == "entrada":
		return base[0]
	if kind == "chefe":
		var own: Array = region.get("nomes_chefe", ["Câmara do guarda"])
		return str(own[rng.randi_range(0, own.size() - 1)])
	var extras: Array = region.get("complementos", [["antigo", "antiga"]])
	for attempt in 30:
		base = bases[rng.randi_range(0, bases.size() - 1)]
		var extra: Array = extras[rng.randi_range(0, extras.size() - 1)]
		var name: String = "%s %s" % [base[0], extra[1] if base[1] == "f" else extra[0]]
		if not used.has(name):
			used[name] = true
			return name
	return "%s %d" % [bases[0][0], used.size() + 1]

## Gives a room its shape: cut corners, columns, a pool or a channel. Cells of
## corridors (ways) and taken cells stay as they are.
static func _shape_room(rng: RandomNumberGenerator, desc: Dictionary, r: Rect2i, kind: String, ways: Dictionary, occupied: Dictionary, region: Dictionary) -> void:
	var block := func(c: Vector2i) -> void:
		if not ways.has(c) and not occupied.has(c):
			occupied[c] = true
			desc["blocked"].append([c.x, c.y])
	var column := func(c: Vector2i) -> void:
		if r.has_point(c) and not ways.has(c) and not occupied.has(c):
			occupied[c] = true
			desc["furniture"].append({"cell": [c.x, c.y], "model": "pilar", "rotation": 0.0})
	var wet := func(c: Vector2i) -> void:
		if not ways.has(c) and not occupied.has(c):
			occupied[c] = true
			desc["liquid"].append([c.x, c.y])
	var last := r.end - Vector2i.ONE
	if kind == "chefe":
		for c in [r.position + Vector2i(2, 2), Vector2i(last.x - 2, r.position.y + 2), Vector2i(r.position.x + 2, last.y - 2), last - Vector2i(2, 2)]:
			column.call(c)
		for corner in [r.position, Vector2i(last.x, r.position.y), Vector2i(r.position.x, last.y), last]:
			block.call(corner)
		if rng.randf() < 0.6:
			# Two pools along the side walls narrow the arena.
			for y in range(r.position.y + 3, last.y - 2):
				wet.call(Vector2i(r.position.x, y))
				wet.call(Vector2i(last.x, y))
		return
	if not kind in ["combate", "covil", "emboscada", "santuario"] or r.get_area() < 35:
		return
	# Corners: a small or a big cut, on all four or on two of them.
	if rng.randf() < 0.6:
		var cut: int = 2 if mini(r.size.x, r.size.y) >= 8 and rng.randf() < 0.6 else 1
		var some: bool = rng.randf() < 0.35
		for k in 4:
			if some and k % 2 == 0:
				continue
			for a in cut:
				for b in cut - a:
					block.call(Vector2i(r.position.x + a if k % 2 == 0 else last.x - a, r.position.y + b if k < 2 else last.y - b))
	if kind == "santuario":
		return
	var wide: bool = r.size.x >= 7 and r.size.y >= 6
	var roll: float = rng.randf()
	if wide and roll < float(region.get("liquido_chance", 0.4)):
		if rng.randf() < 0.5:
			# A pool in the middle, with a walk around it.
			for x in range(r.position.x + 2, last.x - 1):
				for y in range(r.position.y + 2, last.y - 1):
					wet.call(Vector2i(x, y))
		else:
			# A channel from side to side; the corridor cells make the bridge.
			var across: bool = rng.randf() < 0.5
			var at: int = rng.randi_range(2, (r.size.y if across else r.size.x) - 4)
			for k in (r.size.x if across else r.size.y):
				for w in 2:
					wet.call(r.position + (Vector2i(k, at + w) if across else Vector2i(at + w, k)))
	elif wide and roll < 0.85:
		if rng.randf() < 0.6:
			for x in range(r.position.x + 2, last.x - 1, 3):
				for y in [r.position.y + 2, last.y - 2]:
					column.call(Vector2i(x, y))
		else:
			var c: Vector2i = _center(r) + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
			for d in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
				block.call(c + d)

static func _is_opening(cell: Vector2i, r: Rect2i, floors: Dictionary) -> bool:
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var out: Vector2i = cell + d
		if not r.has_point(out) and floors.has(out):
			return true
	return false

## A border cell of the room that does not block a doorway.
static func _free_edge(rng: RandomNumberGenerator, r: Rect2i, floors: Dictionary, occupied: Dictionary, prefer_top: bool = false) -> Vector2i:
	var cells: Array = []
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			var border: bool = x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1
			if not border:
				continue
			var c := Vector2i(x, y)
			if occupied.has(c) or _is_opening(c, r, floors):
				continue
			var near_door: bool = false
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if r.has_point(c + d) and _is_opening(c + d, r, floors):
					near_door = true
			if near_door:
				continue
			if prefer_top and y != r.position.y:
				continue
			cells.append(c)
	if cells.is_empty() and prefer_top:
		return _free_edge(rng, r, floors, occupied, false)
	if cells.is_empty():
		return r.position + Vector2i(1, 1)
	return cells[rng.randi_range(0, cells.size() - 1)]

static func _free_inside(rng: RandomNumberGenerator, r: Rect2i, occupied: Dictionary, margin: int = 1) -> Vector2i:
	for attempt in 40:
		var c := Vector2i(rng.randi_range(r.position.x + margin, r.end.x - 1 - margin), rng.randi_range(r.position.y + margin, r.end.y - 1 - margin))
		if not occupied.has(c):
			return c
	return Vector2i(-1, -1)

static func roll_loot(rng: RandomNumberGenerator, table_id: String, floor_number: int) -> Dictionary:
	var table: Dictionary = loot_tables().get(table_id, {})
	var items: Dictionary = {}
	for key in table.get("fixed", {}):
		items[key] = int(table["fixed"][key])
	var rolls: Array = table.get("rolls", [0, 0])
	var entries: Array = []
	var total: float = 0.0
	for e in table.get("entries", []):
		if floor_number >= int(e[4]):
			entries.append(e)
			total += float(e[1])
	for i in rng.randi_range(int(rolls[0]), int(rolls[1])):
		if total <= 0:
			break
		var pick: float = rng.randf() * total
		for e in entries:
			pick -= float(e[1])
			if pick <= 0:
				items[e[0]] = int(items.get(e[0], 0)) + rng.randi_range(int(e[2]), int(e[3]))
				break
	return items

static func _pick_enemy(rng: RandomNumberGenerator, floor_number: int) -> String:
	var weights: Dictionary = Regions.monsters(floor_number)
	var total: int = 0
	for k in weights:
		total += int(weights[k])
	var pick: int = rng.randi_range(1, total)
	for k in weights:
		pick -= int(weights[k])
		if pick <= 0:
			return k
	return weights.keys()[0]

static func _fill_room(rng: RandomNumberGenerator, desc: Dictionary, index: int, r: Rect2i, kind: String, floors: Dictionary, occupied: Dictionary, floor_number: int, region: Dictionary) -> void:
	var tag := "s%d" % index
	if kind == "santuario":
		var at: Vector2i = _free_edge(rng, r, floors, occupied, true)
		occupied[at] = true
		var what: String = "altar" if rng.randf() < 0.55 else "fonte"
		desc["features"].append({"id": tag + "_" + what, "type": what, "cell": [at.x, at.y]})
	# Furniture along the walls, away from doorways.
	var pieces: Array = region["moveis"].get("combate" if kind in ["emboscada", "santuario"] else kind, [])
	var count: int = pieces.size()
	if kind in ["combate", "emboscada"] and count > 0:
		count = clampi(roundi(r.get_area() / 11.0), 2, 7)
	elif kind == "santuario":
		count = 2
	var lights: int = 0
	for k in count:
		var model: String = str(pieces[k]) if not kind in ["combate", "emboscada", "santuario"] else str(pieces[rng.randi_range(0, pieces.size() - 1)])
		if kind == "santuario" or (k == 0 and kind in ["combate", "emboscada", "covil"]):
			# Every room has at least one light of its own.
			model = str(region.get("luz", model))
		if model == str(region.get("luz", "")):
			lights += 1
			if lights > 2 and kind != "chefe":
				continue
		var cell: Vector2i = _free_edge(rng, r, floors, occupied)
		if occupied.has(cell):
			continue
		occupied[cell] = true
		var vertical_edge: bool = cell.x == r.position.x or cell.x == r.end.x - 1
		var rotation: float = 0.0
		if model in LONG_X and vertical_edge:
			rotation = 90.0
		elif model in LONG_Z and not vertical_edge:
			rotation = 90.0
		elif not (model in LONG_X or model in LONG_Z):
			# Faces the room.
			if cell.y == r.position.y:
				rotation = 0.0
			elif cell.y == r.end.y - 1:
				rotation = 180.0
			else:
				rotation = 90.0 if cell.x == r.position.x else -90.0
		desc["furniture"].append({"cell": [cell.x, cell.y], "model": model, "rotation": rotation})
	# Containers
	var chests: Array = []
	match kind:
		"abrigo":
			chests = [["abrigo", "RECIPIENTE_RESERVA"]]
		"suprimentos":
			chests = [["suprimentos", "RECIPIENTE_BAU"]]
			if r.get_area() >= 48:
				chests.append(["suprimentos", "RECIPIENTE_BAU"])
		"tesouro":
			chests = [["tesouro", "RECIPIENTE_BAU"]]
		"covil":
			if rng.randf() < 0.6:
				chests = [["covil", "RECIPIENTE_BAU"]]
		"emboscada":
			chests = [["covil", "RECIPIENTE_BAU"]]
		"combate":
			if rng.randf() < 0.35:
				chests = [["combate", "RECIPIENTE_BAU"]]
		"chefe":
			chests = [["chefe", "RECIPIENTE_BAU_CHEFE"]]
	var n: int = 0
	for chest in chests:
		var cell: Vector2i = _free_edge(rng, r, floors, occupied)
		if occupied.has(cell):
			continue
		occupied[cell] = true
		var entry := {"id": "%s_bau_%d" % [tag, n], "name": chest[1], "cell": [cell.x, cell.y], "items": roll_loot(rng, chest[0], floor_number), "chest": true}
		Drops.chest(entry["items"], chest[0], floor_number, floor_seed(int(desc["seed"]), floor_number) ^ (index * 6700417 + n * 15487469 + 71))
		var lock: int = _roll_lock(int(desc["seed"]), floor_number, index, n, kind)
		if lock > 0:
			entry["lock"] = lock
		if kind == "chefe":
			entry["objective"] = true  # the relic chest, guarded by the boss
		desc["containers"].append(entry)
		n += 1
	# Another chest, this one with teeth.
	if _has_mimic(int(desc["seed"]), floor_number, index, kind):
		var cell: Vector2i = _free_edge(rng, r, floors, occupied)
		if not occupied.has(cell):
			occupied[cell] = true
			desc["enemies"].append({"id": tag + "_mimico", "type": "mimico", "cell": [cell.x, cell.y], "level": floor_number})
	# Monsters
	var foes: Array = []
	var area: int = r.get_area()
	match kind:
		"combate":
			for i in clampi(roundi(area / 26.0 * (1.0 + 0.1 * (floor_number - 1))), 1, 4):
				foes.append(_pick_enemy(rng, floor_number))
		"suprimentos":
			if rng.randf() < 0.5:
				foes.append(_pick_enemy(rng, floor_number))
		"tesouro":
			for i in rng.randi_range(1, 2):
				foes.append(_pick_enemy(rng, floor_number))
		"covil":
			foes.append(str(region.get("elite", "guardiao")))
			for i in rng.randi_range(1, 2):
				foes.append(_pick_enemy(rng, floor_number))
		"emboscada":
			# Empty at first: the gates fall and the waves come when you walk in.
			var waves: Array = []
			for w in 2:
				var wave: Array = []
				for i in clampi(2 + (Regions.step(floor_number) + w) / 2 + (1 if area >= 60 else 0), 2, 4):
					wave.append(_pick_enemy(rng, floor_number))
				waves.append(wave)
			desc["ambushes"].append({"id": tag + "_emboscada", "room": index, "waves": waves, "level": floor_number})
		"chefe":
			foes.append(Regions.guard(floor_number))
	var m: int = 0
	for foe in foes:
		var cell: Vector2i = _free_inside(rng, r, occupied, 1)
		if kind == "chefe" and not occupied.has(_center(r) + Vector2i(0, 1)):
			cell = _center(r) + Vector2i(0, 1)
		if cell.x < 0:
			continue
		occupied[cell] = true
		desc["enemies"].append({"id": "%s_m%d" % [tag, m], "type": foe, "cell": [cell.x, cell.y], "level": floor_number})
		m += 1

## Locks use their own generator so the rest of the floor stays the same for a seed.
## Treasure is usually locked; supplies, lairs and combat rooms sometimes.
static func _roll_lock(labyrinth_seed: int, floor_number: int, room: int, chest: int, kind: String) -> int:
	var odds: float = {"tesouro": 0.7, "covil": 0.3, "suprimentos": 0.2, "combate": 0.15}.get(kind, 0.0)
	if odds <= 0.0:
		return 0
	var lr := RandomNumberGenerator.new()
	lr.seed = floor_seed(labyrinth_seed, floor_number) ^ (room * 7919 + chest * 104729 + 31)
	if lr.randf() >= odds:
		return 0
	@warning_ignore("integer_division")
	var base: int = 1 + (floor_number - 1) / 3 + (1 if kind == "tesouro" else 0)
	return clampi(base + lr.randi_range(-1, 1), 1, 4)

## From the second floor on, some rooms have one chest too many.
static func _has_mimic(labyrinth_seed: int, floor_number: int, room: int, kind: String) -> bool:
	var odds: float = {"tesouro": 0.35, "covil": 0.12, "suprimentos": 0.22, "combate": 0.10}.get(kind, 0.0)
	if floor_number < 2 or odds <= 0.0:
		return false
	var mr := RandomNumberGenerator.new()
	mr.seed = floor_seed(labyrinth_seed, floor_number) ^ (room * 15485863 + 977)
	return mr.randf() < odds

static func _flood(floors: Dictionary, solid: Dictionary, start: Vector2i) -> Dictionary:
	var seen: Dictionary = {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var nb: Vector2i = c + d
			if floors.has(nb) and not solid.has(nb) and not seen.has(nb):
				seen[nb] = true
				queue.append(nb)
	return seen

## The tombstone of the floor, only scenery, in an ordinary room.
static func _place_stone(rng: RandomNumberGenerator, desc: Dictionary, rects: Array, types: Array, floors: Dictionary, occupied: Dictionary) -> void:
	for wanted in [["combate", "suprimentos"], ["entrada", "abrigo", "covil"]]:
		for i in rects.size():
			if not types[i] in wanted:
				continue
			var cell: Vector2i = _free_edge(rng, rects[i], floors, occupied, true)
			if occupied.has(cell):
				continue
			occupied[cell] = true
			desc["features"].append({"id": "lapide", "type": "lapide", "cell": [cell.x, cell.y]})
			return

## Traps: in the corridors, away from rooms, and beside the treasure.
static func _place_traps(rng: RandomNumberGenerator, desc: Dictionary, rects: Array, types: Array, ways: Dictionary, occupied: Dictionary, floor_number: int, region: Dictionary) -> void:
	var kinds: Array = region.get("armadilhas", [])
	if kinds.is_empty():
		return
	var open: Array = []
	for c in ways:
		var inside: bool = false
		for r in rects:
			if r.grow(1).has_point(c):
				inside = true
				break
		if not inside:
			open.append(c)
	@warning_ignore("integer_division")
	var amount: int = mini(open.size() / 6, 1 + rects.size() / 5 + mini(floor_number, 9) / 3)
	var spots: Array = []
	for k in amount:
		spots.append(open[rng.randi_range(0, open.size() - 1)])
	for i in rects.size():
		if types[i] == "tesouro" and floor_number > 1:
			spots.append(_free_inside(rng, rects[i], occupied, 1))
	var n: int = 0
	for c in spots:
		if c.x < 0 or occupied.has(c):
			continue
		occupied[c] = true
		desc["traps"].append({"id": "armadilha_%d" % n, "type": kinds[rng.randi_range(0, kinds.size() - 1)], "cell": [c.x, c.y], "phase": snappedf(rng.randf(), 0.01)})
		n += 1

## Openings of the rooms two cells wide, where an arch fits:
## {cell (the first of the two, inside the room), dir (outward)}.
static func _arches(desc: Dictionary, rects: Array, floors: Dictionary) -> Array:
	var closed: Dictionary = {}
	for b in desc["blocked"]:
		closed[DungeonLayout.cell(b)] = true
	var out: Array = []
	for r in rects:
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			for run in openings(r, d, floors, closed):
				if run.size() == 2:
					out.append({"cell": [run[0].x, run[0].y], "dir": [d.x, d.y]})
	return out

## Runs of border cells of a room that lead outside in direction `d`.
static func openings(r: Rect2i, d: Vector2i, floors: Dictionary, closed: Dictionary = {}) -> Array:
	var runs: Array = []
	var run: Array = []
	var along := Vector2i(absi(d.y), absi(d.x))
	var start := Vector2i(r.end.x - 1 if d.x > 0 else r.position.x, r.end.y - 1 if d.y > 0 else r.position.y)
	for k in (r.size.x if along.x == 1 else r.size.y):
		var c: Vector2i = start + along * k
		if floors.has(c) and not closed.has(c) and floors.has(c + d) and not closed.has(c + d):
			run.append(c)
		elif not run.is_empty():
			runs.append(run)
			run = []
	if not run.is_empty():
		runs.append(run)
	return runs

## Opens the way to every place that matters. For each one cut off, it takes
## out one piece at a time, the one between it and the rest of the floor: a
## piece of furniture, a cell of lava or a block of stone.
static func _ensure_reachable(desc: Dictionary, floors: Dictionary) -> void:
	var open: Dictionary = floors.duplicate()
	for b in desc["blocked"]:
		open.erase(DungeonLayout.cell(b))
	var needed: Array = []
	for c in desc["containers"]:
		needed.append(DungeonLayout.cell(c["cell"]))
	for e in desc["enemies"]:
		needed.append(DungeonLayout.cell(e["cell"]))
	for f in desc["features"]:
		needed.append(DungeonLayout.cell(f["cell"]))
	for key in ["stairs_down", "camp", "camp_exit"]:
		needed.append(DungeonLayout.cell(desc[key]))
	for room in desc["rooms"]:
		var r: Rect2i = DungeonLayout.rect(room["rect"])
		needed.append(_center(r))
	var spawn: Vector2i = DungeonLayout.cell(desc["spawn"])
	var solid: Dictionary = {}
	for f in desc["furniture"]:
		solid[DungeonLayout.cell(f["cell"])] = true
	if desc["liquid_kind"] == "lava":
		for c in desc["liquid"]:
			solid[DungeonLayout.cell(c)] = true
	var removed: Dictionary = {}
	for attempt in 200:
		var reach: Dictionary = _flood(open, solid, spawn)
		var lost := Vector2i(-1, -1)
		for c in needed:
			if not reach.has(c) and floors.has(c) and (open.has(c) or not removed.has(c)):
				lost = c
				break
		if lost.x < 0:
			break
		# What stands around the cut-off part, better if it also touches the rest.
		var island: Dictionary = {lost: true} if solid.has(lost) or not open.has(lost) else _flood(open, solid, lost)
		var best := Vector2i(-1, -1)
		var best_score: int = 0
		for c in island:
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.ZERO]:
				var wall: Vector2i = c + d
				if not floors.has(wall) or (open.has(wall) and not solid.has(wall)):
					continue
				var score: int = 1 + (2 if solid.has(wall) else 0)
				for e in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if reach.has(wall + e):
						score += 4
				if score > best_score:
					best_score = score
					best = wall
		if best.x < 0:
			break
		removed[best] = true
		solid.erase(best)
		open[best] = true
	if removed.is_empty():
		return
	for key in ["blocked", "liquid"]:
		if key == "blocked" or desc["liquid_kind"] == "lava":
			desc[key] = desc[key].filter(func(c): return not removed.has(DungeonLayout.cell(c)))
	desc["furniture"] = desc["furniture"].filter(func(f): return not removed.has(DungeonLayout.cell(f["cell"])))
