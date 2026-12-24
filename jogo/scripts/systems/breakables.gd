extends RefCounted
class_name Breakables
## Barrels, crates, urns and pots break under a blow and sometimes hold
## something. What broke stays broken (game.marks).

## Chance of finding something, and what: [item, weight, amount].
const CHANCE := 0.4
const FINDS := [["coin", 7, 2], ["pao", 2, 1], ["cogumelo", 2, 1], ["bandage", 2, 1], ["erva", 2, 1], ["pedra", 2, 3], ["flecha", 2, 3], ["gazua", 1, 1], ["tonico", 1, 1]]

## The piece as a capsule in the world (all of them stand about knee to hip high).
static func body(game: DungeonGame, piece: Dictionary) -> Array:
	var at: Vector3 = game.layout.to_world(piece["cell"])
	return [at + Vector3(0, 0.3, 0), at + Vector3(0, 0.5, 0), 0.40]

## Breaks everything the swept weapon passes through.
static func swing(game: DungeonGame, samples: Array) -> int:
	var broken: int = 0
	if samples.is_empty():
		return broken
	var near: Vector3 = samples[0][0]
	for piece in game.breakables.duplicate():
		var form: Array = body(game, piece)
		if Vector2(form[0].x - near.x, form[0].z - near.z).length() > 5.0:
			continue
		for cap in samples:
			if Hitbox.touches(cap, form):
				smash(game, piece)
				broken += 1
				break
	return broken

## Is this collider one of the pieces that break?
static func owns(game: DungeonGame, collider) -> bool:
	return game.breakables.any(func(piece): return piece["body"] == collider)

## Breaks the piece a shot going from one point to the other runs into.
static func at_point(game: DungeonGame, from: Vector3, to: Vector3) -> bool:
	for piece in game.breakables.duplicate():
		if Hitbox.touches([from, to, 0.08], body(game, piece)):
			smash(game, piece)
			return true
	return false

static func smash(game: DungeonGame, piece: Dictionary) -> void:
	if not game.breakables.has(piece):
		return
	game.breakables.erase(piece)
	game.marks[piece["id"]] = true
	var at: Vector3 = game.layout.to_world(piece["cell"])
	if is_instance_valid(piece["node"]):
		piece["node"].queue_free()
	if is_instance_valid(piece["body"]):
		piece["body"].queue_free()
	game.layout.pathfinder.set_point_solid(piece["cell"], false)
	Vfx.dust(game, at, 3, 0.3, 1.2)
	Vfx.shards(game, at + Vector3(0, 0.4, 0), Color("6a4a2c") if piece["model"] in ["barril", "caixote", "saco"] else Color("9a6a48"), 9)
	game.sound.play_at("quebra", at, 0.7)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([game.labyrinth_seed, game.current_floor, piece["id"]])
	if rng.randf() > CHANCE:
		return
	var total: int = 0
	for f in FINDS:
		total += f[1]
	var pick: int = rng.randi_range(1, total)
	for f in FINDS:
		pick -= f[1]
		if pick <= 0:
			ContainerSystem.add_ground(game, at, f[0], rng.randi_range(1, f[2]))
			return
