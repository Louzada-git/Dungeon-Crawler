extends "res://tests/bot_sim.gd"
# The fighter of bot_sim against every monster, a few seconds each, seen from the
# side: to look at the animations in a real fight, with their transitions.
#   godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30
#     --write-movie /tmp/luta.avi -s res://tests/luta_video.gd [-- --so=ossada,chefe] [--segundos=9] [--arma=arco]
const WEAPONS := ["sword", "machado", "adaga", "spear", "martelo", "espadao", "florete", "foice"]
var only: PackedStringArray = []
var seconds: float = 8.0
var held: String = ""
var cam: Camera3D
var clock: float = 0.0

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--so="):
			only = a.trim_prefix("--so=").split(",", false)
		if a.begins_with("--segundos="):
			seconds = float(a.trim_prefix("--segundos="))
		if a.begins_with("--arma="):
			held = a.trim_prefix("--arma=")
	seed(12)
	for i in 5:
		await physics_frame
	p = game.player
	var last: int = 0
	var turn: int = 0
	for kind in EnemyTypes.DATA:
		if not only.is_empty() and not kind in only:
			continue
		var n: int = 1
		while n < 9 and not (kind in Regions.monsters(n) or Regions.guard(n) == kind):
			n += 1
		if kind == "guardiao":
			n = 1
		if kind in ["mimico", "caranguejo", "tecela", "artilheiro"]:
			n = {"mimico": 2, "caranguejo": 2, "tecela": 5, "artilheiro": 8}[kind]
		if n != last:
			last = n
			game.change_floor(n, true)
			for i in 3:
				await physics_frame
			make_camera()
			for e in game.enemies:
				e.receive_damage(99999, Vector3.RIGHT, {"crush": true})
				e.receive_damage(99999, Vector3.RIGHT)
			for t in get_nodes_in_group("armadilhas"):
				t.queue_free()
			var altar: Dictionary = Features.find(game, "relicario")
			if altar.get("body"):
				altar["body"].queue_free()
			if altar.get("node"):
				altar["node"].visible = false
			game.ui.visible = false
			game.marks["relicario"] = true
			await physics_frame
		equip(n)
		var weapon: String = held if held != "" else WEAPONS[turn % WEAPONS.size()]
		turn += 1
		game.inventory.add(weapon)
		game.inventory.equip(weapon)
		if Items.info(weapon).has("ammo"):
			game.inventory.add(Items.info(weapon)["ammo"], 20)
		await show_fight(kind, n, game.layout.to_world(DungeonLayout.cell(Features.find(game, "relicario")["cell"])))
	quit()

## The floor takes the camera away with it.
func make_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 42
	var lamp := OmniLight3D.new()
	lamp.light_energy = 2.2
	lamp.omni_range = 16
	lamp.position = Vector3(0, 2.0, -1.5)
	cam.add_child(lamp)
	game.world_root.add_child(cam)

func show_fight(kind: String, level: int, center: Vector3) -> void:
	for e in game.enemies.duplicate():
		game.enemies.erase(e)
		e.queue_free()
	for x in get_nodes_in_group("projeteis") + get_nodes_in_group("perigos"):
		x.queue_free()
	p.position = center + Vector3(-2.0, 0, 0)
	p.reset_transients()
	var foe: DungeonEnemy = game.spawn_enemy(kind, center + Vector3(2.5, 0, 0), level)
	if foe.disguised:
		foe.reveal()
	foe.aggro = true
	foe.last_seen = p.position
	foe.memory = 5
	print("LUTA %s %.1f" % [kind, clock])
	var time: float = 0.0
	while time < seconds:
		await physics_frame
		time += 1.0 / 60.0
		clock += 1.0 / 60.0
		p.health = p.max_health
		p.stamina = p.max_stamina
		p.food = 80
		p.bleeding = false
		p.burning = 0
		if foe.alive:
			# It lives until the end, to show all it does; then it falls.
			foe.health = maxf(foe.health, float(foe.stats["health"]) * 0.8) if time < seconds - 1.8 else 1.0
			if time > 1.6:
				act(foe)
		else:
			p.test_direction = Vector2.ZERO
		var middle: Vector3 = (p.position + foe.position) * 0.5
		var size: float = float(foe.stats.get("scale", 1.0))
		var away: float = 3.6 + size * 1.0 + p.position.distance_to(foe.position) * 0.45
		var from: Vector3 = middle + Vector3(0.25, 0.30, 1.0).normalized() * away
		cam.global_position = cam.global_position.lerp(from, 0.12) if time > 0.05 else from
		cam.look_at(middle + Vector3(0, 0.75 * size, 0))
		cam.make_current()
	p.test_direction = Vector2.ZERO
