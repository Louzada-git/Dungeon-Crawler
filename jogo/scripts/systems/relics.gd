extends RefCounted
class_name Relics
## The relics of this run (data/reliquias.json). They last until death and add
## up: sum("dano") is the total of that effect over every relic carried.
## Guards leave three to choose one from; blood altars offer two for a price.
## The merchant, chests and monsters have them too, as items (Items.RELIC).

const PATH := "res://data/reliquias.json"
static var DATA: Dictionary = DataFile.read(PATH)
static var ALL: Dictionary = DATA.get("reliquias", {})
const GROUPS := {"ataque": Color("e07a5a"), "corpo": Color("8fc97a"), "passo": Color("7fb8e0"), "sorte": Color("e2c06a")}

var owned: Array = []
var _totals: Dictionary = {}

func add(id: String) -> bool:
	if not ALL.has(id) or id in owned:
		return false
	owned.append(id)
	_count()
	return true

func has(id: String) -> bool:
	return id in owned

func sum(key: String) -> float:
	return float(_totals.get(key, 0.0))

func on(key: String) -> bool:
	return sum(key) > 0.0

func _count() -> void:
	_totals = {}
	for id in owned:
		var effect: Dictionary = ALL[id].get("efeito", {})
		for key in effect:
			_totals[key] = float(_totals.get(key, 0.0)) + float(effect[key])

func snapshot() -> Array:
	return owned.duplicate()

func restore(raw) -> void:
	owned = []
	if raw is Array:
		for id in raw:
			if id is String and ALL.has(id) and not id in owned:
				owned.append(id)
	_count()

## `count` relics not carried yet; the same place always offers the same ones.
func offer(count: int, offer_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = offer_seed
	var pool: Array = ALL.keys().filter(func(id): return not id in owned)
	var out: Array = []
	while out.size() < count and not pool.is_empty():
		var i: int = rng.randi_range(0, pool.size() - 1)
		out.append(pool[i])
		pool.remove_at(i)
	return out

static func title(id: String) -> String:
	return str(ALL.get(id, {}).get("nome", id))

static func text(id: String) -> String:
	return str(ALL.get(id, {}).get("texto", ""))

static func color(id: String) -> Color:
	return GROUPS.get(str(ALL.get(id, {}).get("grupo", "")), Color.WHITE)

## Effects that need more than a number, called from Combat for each blow that
## lands. Returns the damage after the relics that change it.
var _blows: int = 0

func before_hit(game: DungeonGame, enemy, amount: float) -> float:
	amount *= 1.0 + sum("dano")
	if on("furia") and game.player.health < game.player.max_health * 0.5:
		amount *= 1.0 + sum("furia")
	if on("furtivo") and not enemy.aggro:
		amount *= 1.0 + sum("furtivo")
	if on("execucao") and enemy.health < enemy.maximum_health * Uniques.LOW:
		amount *= 1.0 + sum("execucao")
	if on("grandes") and Drops.size_of(enemy) != "comum":
		amount *= 1.0 + sum("grandes")
	if on("critico") and randf() < sum("critico"):
		amount *= 2.0
		Vfx.burst(game, "golpe_forte", Vfx.body_point(enemy), 0.8)
	if on("quarto_golpe"):
		_blows += 1
		if _blows >= 5:
			_blows = 0
			amount *= 2.0
			game.sound.play_at("sino", enemy.global_position, 0.6)
	return amount

func after_hit(game: DungeonGame, enemy, dealt: float) -> void:
	if on("queima") and enemy.alive:
		enemy.apply_burn(sum("queima"), 3.0)
	if on("lento") and enemy.alive:
		enemy.slow_time = 2.0
		enemy.slow_share = sum("lento")
	if on("sangra") and enemy.alive:
		enemy.apply_bleed(sum("sangra"), 3.0, Items.info(game.inventory.equipped).get("proficiencias", []))
	if on("raio") and randf() < sum("raio"):
		spark(game, enemy, dealt)

## Lightning from a monster to the nearest other one, with 60% of the damage.
static func spark(game: DungeonGame, enemy, dealt: float) -> void:
	var best = null
	for other in game.enemies:
		if other != enemy and other.alive and not other.down and other.global_position.distance_to(enemy.global_position) < 6.0:
			if best == null or other.global_position.distance_squared_to(enemy.global_position) < best.global_position.distance_squared_to(enemy.global_position):
				best = other
	if best != null:
		Vfx.bolt(game, Vfx.body_point(enemy), Vfx.body_point(best))
		best.receive_damage(dealt * 0.6, best.global_position - enemy.global_position, {"stagger": 0.2, "eco": true})

func on_kill(game: DungeonGame, enemy) -> void:
	if on("vida_por_morte") and game.player.health > 0:
		game.player.health = minf(game.player.max_health, game.player.health + sum("vida_por_morte"))
	if on("estouro"):
		Danger.burst(game, enemy.global_position, 2.4, sum("estouro"), false)
