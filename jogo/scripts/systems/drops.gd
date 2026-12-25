extends RefCounted
class_name Drops
## What comes on top of the plain tables of saque.json: finds, special weapons
## and relics, in chests ("mais" of each table) and on monsters ("monstros").

static func table(id: String) -> Dictionary:
	return LabyrinthGenerator.loot_tables().get(id, {})

## The part a monster plays: comum, elite, mimico or chefe.
static func size_of(enemy) -> String:
	if enemy.boss:
		return "chefe"
	if enemy.kind == "mimico":
		return "mimico"
	return "elite" if enemy.kind in Regions.elites() else "comum"

static func _put(items: Dictionary, more: Dictionary) -> void:
	for id in more:
		items[id] = int(items.get(id, 0)) + int(more[id])

## One draw: a table, or any relic outside `owned`.
static func draw(rng: RandomNumberGenerator, table_id: String, floor_number: int, owned: Array = []) -> Dictionary:
	if table_id != "reliquias":
		return LabyrinthGenerator.roll_loot(rng, table_id, floor_number)
	var pool: Array = Relics.ALL.keys().filter(func(id): return not id in owned)
	return {Items.RELIC + str(pool[rng.randi_range(0, pool.size() - 1)]): 1} if not pool.is_empty() else {}

## Extras of a chest. `chest_seed` is its own: the floor's generator is not
## touched, so the map of a seed stays the same.
static func chest(items: Dictionary, table_id: String, floor_number: int, chest_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = chest_seed
	for extra in table(table_id).get("mais", []):
		if rng.randf() < float(extra[1]) and floor_number >= int(extra[2]):
			_put(items, draw(rng, str(extra[0]), floor_number))

## Everything a monster leaves besides its "loot".
static func monster(game: DungeonGame, enemy, items: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rules: Dictionary = LabyrinthGenerator.monster_loot()
	var luck: float = 1.0 + game.relics.sum("achado")
	if items.has("coin"):
		items["coin"] = roundi(int(items["coin"]) * (1.0 + float(rules.get("vintens_por_andar", 0.0)) * (enemy.level - 1)))
	# The common weapons of its kind ("solta" in inimigos.json).
	var leaves: Dictionary = EnemyTypes.info(enemy.kind).get("solta", {})
	if not leaves.is_empty() and rng.randf() < float(leaves.get("chance", 0.0)) * luck:
		_put(items, {str(leaves["armas"][rng.randi_range(0, leaves["armas"].size() - 1)]): 1})
	var odds: Dictionary = rules.get(size_of(enemy), {})
	for table_id in odds:
		if rng.randf() < float(odds[table_id]) * luck:
			_put(items, draw(rng, table_id, enemy.level, game.relics.owned))

## What the merchant brings besides his stock: relics and maybe a special weapon.
static func shop(stock: Dictionary, floor_number: int, shop_seed: int, owned: Array) -> void:
	var rules: Dictionary = ShopSystem.DATA.get("raros", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = shop_seed
	var special: bool = rng.randf() < float(rules.get("especial", 0.0)) + float(rules.get("especial_por_andar", 0.0)) * (floor_number - 1)
	if special:
		_put(stock, draw(rng, "especiais", floor_number))
	var out: Array = owned.duplicate()
	for i in int(rules.get("reliquias", 0)) + (1 if floor_number >= int(rules.get("segunda_reliquia", 99)) else 0):
		var one: Dictionary = draw(rng, "reliquias", floor_number, out)
		for id in one:
			out.append(Items.relic_of(id))
		_put(stock, one)
