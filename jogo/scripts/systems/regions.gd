extends RefCounted
class_name Regions
## The regions of the descent (data/regioes.json): which one a floor belongs
## to, its colours, pieces, monsters and guards. Three regions of three floors
## lead to the last boss; below it the "bottomless" floors repeat the regions,
## bigger each time, for whoever wants to keep going.

const PATH := "res://data/regioes.json"
static var DATA: Dictionary = DataFile.read(PATH)
static var LIST: Array = DATA.get("regioes", [])

static func last_floor() -> int:
	return int(DATA.get("ultimo_andar", 9))

static func bottomless(floor_number: int) -> bool:
	return floor_number > last_floor()

static func index_for(floor_number: int) -> int:
	if bottomless(floor_number):
		return (floor_number - last_floor() - 1) % LIST.size()
	for i in LIST.size():
		if floor_number <= int(LIST[i]["andares"][1]):
			return i
	return LIST.size() - 1

static func of(floor_number: int) -> Dictionary:
	return LIST[index_for(maxi(1, floor_number))]

## 0, 1 or 2: how deep the floor is inside its region (always 2 past the end).
static func step(floor_number: int) -> int:
	if bottomless(floor_number):
		return 2
	return clampi(floor_number - int(of(floor_number)["andares"][0]), 0, 2)

## First floor of a region: it is announced with its name.
static func opens(floor_number: int) -> bool:
	return not bottomless(floor_number) and int(of(floor_number)["andares"][0]) == floor_number

static func rooms(floor_number: int) -> int:
	var list: Array = DATA.get("salas", [10])
	if floor_number <= list.size():
		return int(list[floor_number - 1])
	var deep: Array = DATA.get("sem_fundo", [40])
	var i: int = floor_number - list.size() - 1
	if i < deep.size():
		return int(deep[i])
	return int(deep[-1]) * int(pow(2, i - deep.size() + 1))

static func monsters(floor_number: int) -> Dictionary:
	return of(floor_number)["monstros"][step(floor_number)]

## The strong monsters, one of each region.
static func elites() -> Array:
	return LIST.map(func(r): return str(r.get("elite", "guardiao")))

## Who holds the stairs of this floor.
static func guard(floor_number: int) -> String:
	return str(of(floor_number)["guardas"][step(floor_number)])

## Scene of a piece: the region's own, then the shared kit, then the first models.
static func piece_path(region_id: String, piece: String) -> String:
	for path in ["res://assets/regioes/%s/%s.glb" % [region_id, piece], "res://assets/regioes/%s.glb" % piece, "res://assets/originais/%s.glb" % piece]:
		if ResourceLoader.exists(path):
			return path
	return ""

## One of [[piece, weight], ...] chosen by the cell, always the same for a cell.
static func pick(list: Array, cell: Vector2i, salt: int = 0) -> String:
	var total: int = 0
	for entry in list:
		total += int(entry[1])
	var n: int = posmod(hash(Vector3i(cell.x, cell.y, salt)), maxi(1, total))
	for entry in list:
		n -= int(entry[1])
		if n < 0:
			return str(entry[0])
	return str(list[0][0])

static func color(value: Variant) -> Color:
	return Color(str(value))
