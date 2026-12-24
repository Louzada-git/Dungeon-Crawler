extends Node
class_name Encounters
## Rooms that close on the adventurer: the ambushes, with their waves, and the
## fight with the guard of the floor. Gates rise in every opening of the room
## and fall when it is over. It also says who may strike: at most CLOSE monsters
## hand to hand and FAR shooting at the same moment, the others circle and wait.

var game: DungeonGame
## Room rect closed now, and its gates: [{node, body}].
var closed := Rect2i()
var gates: Array = []
var _solid: Array = []
var ambush: Dictionary = {}
var _wave: int = 0
var _wait: float = 0.0
var _foes: Array = []

const CLOSE := 2
const FAR := 2
## Monsters with leave to strike now.
var _striking: Array = []
var _hunters: Array = []
var _hunters_at: int = -1000

## Leave to strike for `enemy`; it gives it back with end_turn (or it expires).
func ask_turn(enemy: DungeonEnemy) -> bool:
	_striking = _striking.filter(func(e): return is_instance_valid(e) and e.alive and not e.down and e.turn_time > 0)
	if _striking.has(enemy):
		return true
	var shooter: bool = _shoots(enemy)
	var busy: int = _striking.filter(func(e): return _shoots(e) == shooter).size()
	if busy >= (FAR if shooter else CLOSE) and not enemy.boss:
		return false
	enemy.turn_time = 3.0
	_striking.append(enemy)
	return true

## A blow that began without asking counts too.
func take_turn(enemy: DungeonEnemy) -> void:
	if not _striking.has(enemy):
		_striking.append(enemy)

func end_turn(enemy: DungeonEnemy) -> void:
	_striking.erase(enemy)

static func _shoots(enemy: DungeonEnemy) -> bool:
	return enemy.ia in ["atirador", "conjurador", "voador"]

## Monsters after the adventurer, looked up a few times per second.
func hunters() -> Array:
	if Engine.get_physics_frames() - _hunters_at > 12:
		_hunters_at = Engine.get_physics_frames()
		_hunters = game.enemies.filter(func(e): return e.alive and e.aggro and not e.down)
	return _hunters

func locked() -> bool:
	return closed.size != Vector2i.ZERO

## Forget everything (another floor).
func clear() -> void:
	open(false)
	ambush = {}
	_foes.clear()

func _physics_process(delta: float) -> void:
	if not game.generated or game.ended or game.choosing_character or game.player.health <= 0:
		return
	var here: Vector2i = game.layout.to_cell(game.player.position)
	if locked():
		if not closed.grow(1).has_point(here):
			clear()
			return
		if ambush.is_empty():
			if not game.boss_alive():
				open()
			return
		_run_ambush(delta)
		return
	var boss: DungeonEnemy = game.boss()
	if boss != null and boss.alive and boss.aggro:
		var room: Rect2i = _room_of(boss)
		if room.size != Vector2i.ZERO and room.grow(-1).has_point(here):
			close(room)
			game.announce_boss(boss)
			return
	for entry in game.layout.world.get("ambushes", []):
		if game.marks.has(entry["id"]):
			continue
		var rect: Rect2i = game.layout.rooms[int(entry["room"])]["rect"]
		if rect.grow(-2 if mini(rect.size.x, rect.size.y) >= 6 else -1).has_point(here):
			ambush = entry
			_wave = 0
			_wait = 0.9
			_foes.clear()
			close(rect)
			game.message("As grades sobem. Não é você que está caçando.", 3)
			return

func _room_of(boss: DungeonEnemy) -> Rect2i:
	for room in game.layout.rooms:
		if room["type"] == "chefe" and room["rect"].has_point(game.layout.to_cell(boss.home)):
			return room["rect"]
	return Rect2i()

func _run_ambush(delta: float) -> void:
	_foes = _foes.filter(func(e): return is_instance_valid(e) and e.alive)
	if not _foes.is_empty():
		# Nobody gives up behind closed gates.
		for enemy in _foes:
			if not enemy.down:
				enemy.aggro = true
				enemy.last_seen = game.player.global_position
				enemy.memory = maxf(enemy.memory, 1.0)
		return
	var waves: Array = ambush["waves"]
	if _wave >= waves.size():
		game.marks[ambush["id"]] = true
		ambush = {}
		open()
		game.message("Silêncio. As grades descem.", 3)
		return
	_wait -= delta
	if _wait > 0.0:
		return
	for kind in waves[_wave]:
		var cell: Vector2i = _free_cell()
		var enemy: DungeonEnemy = game.spawn_enemy(str(kind), game.layout.to_world(cell), int(ambush["level"]), true)
		enemy.rise()
		_foes.append(enemy)
	_wave += 1
	_wait = 1.0

func _free_cell() -> Vector2i:
	var best: Vector2i = closed.get_center()
	for attempt in 40:
		var c := Vector2i(randi_range(closed.position.x + 1, closed.end.x - 2), randi_range(closed.position.y + 1, closed.end.y - 2))
		if game.layout.is_floor(c) and not game.layout.pathfinder.is_point_solid(c) and game.layout.to_world(c).distance_to(game.player.position) > 3.0:
			return c
	return best

func close(room: Rect2i) -> void:
	closed = room
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		for run in LabyrinthGenerator.openings(room, d, game.layout.floors):
			for cell in run:
				var at: Vector3 = game.layout.to_world(cell) + Vector3(d.x, 0, d.y)
				var gate: Node3D = WorldBuilder.prop(game.world_root, "grade", at, PI / 2 if d.x != 0 else 0.0)
				gate.scale.y = 0.02
				gate.create_tween().tween_property(gate, "scale:y", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				var size := Vector3(0.25, 3, 2) if d.x != 0 else Vector3(2, 3, 0.25)
				gates.append({"node": gate, "body": Visuals.collider(game.world_root, size, at + Vector3(0, 1.5, 0))})
				if not game.layout.pathfinder.is_point_solid(cell + d):
					game.layout.pathfinder.set_point_solid(cell + d, true)
					_solid.append(cell + d)
	game.sound.play_at("grade", game.player.global_position, 0.9)
	game.camera_impact(0.08)

func open(show: bool = true) -> void:
	for g in gates:
		if is_instance_valid(g["body"]):
			g["body"].queue_free()
		if is_instance_valid(g["node"]):
			if show:
				var fall: Tween = g["node"].create_tween()
				fall.tween_property(g["node"], "scale:y", 0.02, 0.6)
				fall.tween_callback(g["node"].queue_free)
			else:
				g["node"].queue_free()
	if show and not gates.is_empty():
		game.sound.play_at("grade", game.player.global_position, 0.7)
	gates.clear()
	for cell in _solid:
		game.layout.pathfinder.set_point_solid(cell, false)
	_solid.clear()
	closed = Rect2i()
