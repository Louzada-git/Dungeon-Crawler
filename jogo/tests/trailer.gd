extends SceneTree
# The scenes of the trailer: the real game (monsters, hitboxes, sound), with a
# film camera and someone at the keys. One scene per run, recorded by Godot:
#   godot --path . --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 30
#     --write-movie /tmp/cena.avi -s res://tests/trailer.gd -- --cena=combo --seed=5
var game: DungeonGame
var p: DungeonPlayer
var cam: Camera3D
var scene: String = "combo"
var t: float = 0.0
var center: Vector3
var boss_room: Rect2i
var foes: Array = []
var _click: float = 0.0
## The game as it is played: its own camera, its own interface, blows that hurt.
var played: bool = false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cena="):
			scene = a.substr(7)
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://trailer.json"
	game.knowledge_path = "user://trailer_c.json"
	game.settings_path = "user://trailer.cfg"
	root.add_child(game)
	run()

func setup(n: int, weapon: String, armor: String) -> void:
	seed(4242)
	for i in 3:
		await process_frame
	p = game.player
	game.choosing_character = false
	if game.ui.title_screen:
		game.ui.title_screen.queue_free()
		game.ui.title_screen = null
	game.ui.hide_panels()
	paused = false
	if n > 1:
		game.change_floor(n, true)
	for i in 2:
		await process_frame
	for e in game.enemies.duplicate():
		game.enemies.erase(e)
		e.queue_free()
	for x in get_nodes_in_group("armadilhas"):
		x.queue_free()
	game.marks["relicario"] = true
	game.ui.root.visible = false
	game.psx.overlay.visible = false
	game.show_numbers = false
	game.psx.set_strength(1)
	game.set_camera_mode("terceira", false)
	game.inventory.capacity = 200
	game.inventory.comfort = 190
	for id in [weapon, armor]:
		if id != "" and game.inventory.count(id) == 0:
			game.inventory.add(id)
	game.inventory.equip(weapon)
	if armor != "":
		game.inventory.wear(armor)
	for r in game.layout.rooms:
		if r["type"] == "chefe":
			boss_room = r["rect"]
	center = game.layout.to_world(boss_room.get_center())
	game.encounters.set_physics_process(false)
	cam = Camera3D.new()
	cam.fov = 50
	cam.near = 0.08
	cam.far = 60
	root.add_child(cam)
	cam.current = true
	# A little light of its own, so backs and faces are not black.
	var fill := OmniLight3D.new()
	fill.light_color = Color("ffd9b0")
	fill.light_energy = 0.55
	fill.omni_range = 9.0
	fill.position = Vector3(0.8, 0.9, 0.0)
	cam.add_child(fill)

func spawn(kind: String, pos: Vector3, life: float = 0.0, awake: bool = true) -> DungeonEnemy:
	var e: DungeonEnemy = game.spawn_enemy(kind, Vector3(pos.x, 0, pos.z), game.current_floor)
	if life > 0.0:
		e.health = life
		e.maximum_health = maxf(life, e.maximum_health)
	var to: Vector3 = p.position - e.position
	e.visual.rotation.y = atan2(to.x, to.z)
	if awake:
		wake(e)
	else:
		e.set_physics_process(false)
		if e.animator:
			e.animator.active = true
			Visuals.play(e.animator, "guard" if e.animator.has_animation("guard") else "idle")
	foes.append(e)
	return e

func wake(e: DungeonEnemy) -> void:
	e.set_physics_process(true)
	e.aggro = true
	e.last_seen = p.position
	e.memory = 60.0

func walk(way: Vector3) -> void:
	way.y = 0
	if way.length() < 0.01:
		p.test_direction = Vector2.ZERO
		return
	way = way.normalized()
	p.test_direction = Vector2(way.dot(game.camera_rig.right()), -way.dot(game.camera_rig.forward()))

func aim(at: Vector3) -> void:
	var d: Vector3 = at - p.position
	d.y = 0
	p.test_aim = d.normalized()

## Keeps clicking: the sequence goes on by itself.
func click(delta: float) -> void:
	_click -= delta
	if _click <= 0.0:
		_click = 0.12
		p.request_attack()

func technique(form: String) -> bool:
	if p.cooldown > 0 or p.dodge_timer > 0:
		return false
	return p.attack(Techniques.stats(game.sheet, form, [], game.inventory.equipped))

func look(from: Vector3, to: Vector3, fov: float = 50.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, to, Vector3.UP)

## Slow at both ends.
func soft(k: float) -> float:
	return smoothstep(0.0, 1.0, clampf(k, 0.0, 1.0))

func film(seconds: float, each: Callable) -> void:
	t = 0.0
	while t < seconds:
		var delta: float = 1.0 / 30.0
		if not played:
			p.health = p.max_health
			p.stamina = p.max_stamina
			p.bleeding = false
		p.burning = 0
		p.food = 90
		each.call(t, delta)
		await process_frame
		t += delta

func nearest() -> DungeonEnemy:
	var best: DungeonEnemy = null
	for e in foes:
		if is_instance_valid(e) and e.alive and (best == null or e.position.distance_to(p.position) < best.position.distance_to(p.position)):
			best = e
	return best

var X := Vector3(1, 0, 0)
var Z := Vector3(0, 0, 1)
var Y := Vector3(0, 1, 0)

func run() -> void:
	await call("cena_" + scene)
	quit()

# --------------------------------------------------------------------- cenas

func cena_corredor() -> void:
	await setup(1, "sword", "")
	var goal: Vector3 = game.layout.to_world(game.layout.rooms[2]["rect"].get_center())
	for r in game.layout.rooms:
		if r["type"] in ["combate", "suprimentos"]:
			goal = game.layout.to_world(r["rect"].get_center())
			break
	p.position = game.layout.to_world(game.layout.spawn)
	var back := Vector3.ZERO
	await film(6.5, func(_t, d):
		var path: Array = game.layout.route(p.position, goal)
		var way: Vector3 = (game.layout.to_world(path[mini(2, path.size() - 1)]) - p.position) if path.size() > 1 else Vector3.ZERO
		walk(way)
		if back == Vector3.ZERO:
			back = -way.normalized()
		if way.length() > 0.1:
			back = back.slerp(-way.normalized(), minf(1.0, d * 1.6)).normalized()
		look(p.position + back * 2.9 + Y * 1.35 + Y.cross(back) * 0.75, p.position - back * 2.0 + Y * 1.25, 55))

func cena_afogado() -> void:
	await setup(2, "sword", "")
	p.position = center - Z * 5.0
	p.visual.visible = false
	var e := spawn("corrompido", center + Z * 2.4)
	await film(2.8, func(tt, _d):
		e.attack_recovery = 0.0
		e.cooldown = 9.0
		look(center - Z * (3.2 - 0.25 * tt) + Y * 0.55 + X * 0.35, e.position + Y * 1.25, 42))

func cena_combo() -> void:
	await setup(3, "espada_larga", "couro_fervido")
	p.position = center - X * 1.6
	var a := spawn("corrompido", center + X * 1.2, 900)
	var b := spawn("corrompido", center + X * 2.4 + Z * 1.6, 900)
	await film(7.0, func(tt, d):
		var foe := nearest()
		if foe:
			aim(foe.position)
			var gap: Vector3 = foe.position - p.position
			walk(gap if gap.length() > 1.5 else Vector3.ZERO)
			if gap.length() < 2.2 and tt > 0.5:
				click(d)
		if tt > 3.2 and a.maximum_health > 500: a.maximum_health = 113; a.health = 12
		if tt > 5.0 and b.maximum_health > 500: b.maximum_health = 113; b.health = 40
		var k: float = 0.5 + tt * 0.16
		var mid: Vector3 = p.position + p.facing * 0.7
		look(mid + Vector3(sin(k), 0, -cos(k)) * 3.3 + Y * 1.25, mid + Y * 1.0, 48))

func cena_giro() -> void:
	await setup(3, "montante_abade", "cota")
	p.position = center
	for i in 4:
		spawn(["corrompido", "espreitador", "guardiao", "espreitador"][i], center + Vector3(sin(i * 1.57 + 0.5), 0, cos(i * 1.57 + 0.5)) * 2.6, 70)
	var done: Array = [false]
	await film(5.0, func(tt, d):
		var foe := nearest()
		if foe:
			aim(foe.position)
		if tt > 0.7 and not done[0]:
			done[0] = technique("moinho")
		elif done[0] and p.cooldown <= 0.05 and foe:
			walk(foe.position - p.position if foe.position.distance_to(p.position) > 1.8 else Vector3.ZERO)
			click(d)
		look(p.position + Vector3(1.6, 3.4 - tt * 0.25, -3.6), p.position + Y * 0.8, 50))

func cena_mimico() -> void:
	await setup(2, "machado", "couro")
	p.position = center - Z * 3.6
	var m := spawn("mimico", center + Z * 1.0)
	m.aggro = false
	var woke: Array = [false]
	await film(5.5, func(tt, d):
		aim(m.position)
		if tt < 1.7:
			walk(m.position - p.position if m.position.distance_to(p.position) > 1.9 else Vector3.ZERO)
		elif tt > 2.3 and not woke[0]:
			woke[0] = true
			m.reveal()
		if tt > 4.4:
			walk(m.position - p.position if m.position.distance_to(p.position) > 1.6 else Vector3.ZERO)
			click(d)
		var k: float = soft(tt / 2.3)
		if tt < 2.3:
			look(m.position + Vector3(1.9 - 0.4 * k, 0.75, 1.5 - 1.2 * k), m.position + Vector3(-0.1, 0.55 + 0.25 * (1.0 - k), -0.9 + 0.7 * k), 46)
		else:
			look(p.position + Vector3(1.5, 1.7, -2.4), m.position + Y * 0.6, 50))

func cena_capataz() -> void:
	await setup(3, "espada_larga", "couro_fervido")
	p.position = center - Z * 3.0
	var b := spawn("chefe", center + Z * 2.2, 2000)
	b.attacks_done = b.stats["sequencia"].find("pancada") if b.stats["sequencia"].has("pancada") else 0
	await film(7.4, func(tt, d):
		aim(b.position)
		var gap: Vector3 = b.position - p.position
		if b.windup > 0 and b.windup < 0.28 and p.dodge_timer <= 0 and gap.length() < 3.6:
			walk(Y.cross(gap))
			p.dodge()
		elif gap.length() > 2.0:
			walk(gap)
		elif tt > 2.0:
			walk(Vector3.ZERO)
			click(d)
		if tt < 2.0:
			look(b.position + Vector3(0.9, 0.5, -2.7), b.position + Y * (1.3 + 0.8 * soft(tt / 2.0)), 52)
		else:
			var mid: Vector3 = (p.position + b.position) * 0.5
			look(mid + X * 5.0 + Y * 1.5 - Z * 1.2, mid + Y * 1.3, 48))

func cena_ossadas() -> void:
	await setup(4, "espada_larga", "cota")
	p.position = center - Z * 2.6
	await film(1.0, func(_tt, _d): look(center + Vector3(2.2, 0.6, -4.8), center + Y * 1.0, 50))
	var spots: Array = [Vector3(-2.4, 0, 1.6), Vector3(0.2, 0, 2.6), Vector3(2.4, 0, 1.4), Vector3(-1.0, 0, 4.0), Vector3(1.8, 0, 4.2)]
	var out: Array = [0]
	await film(7.6, func(tt, d):
		while out[0] < spots.size() and tt > 0.35 * out[0]:
			var e := spawn("cavaleiro" if out[0] == 1 else "ossada", center + spots[out[0]], 60)
			e.rise()
			out[0] += 1
		var foe := nearest()
		if foe and tt > 2.6:
			aim(foe.position)
			var gap: Vector3 = foe.position - p.position
			walk(gap if gap.length() > 1.5 else Vector3.ZERO)
			if gap.length() < 2.2:
				click(d)
		else:
			aim(center + Z * 3.0)
		if tt < 2.8:
			look(p.position + Vector3(1.1, 1.3, -2.2 - 0.12 * tt), center + Vector3(0, 0.9, 2.0), 52)
		else:
			look(p.position + Vector3(3.0, 1.5, -1.9), p.position + p.facing * 0.8 + Y * 1.0, 50))

func cena_prioresa() -> void:
	await setup(6, "foice", "camisa_malha")
	p.position = center - Z * 4.5
	var b := spawn("prioresa", center + Z * 2.0, 3000, false)
	await film(9.0, func(tt, d):
		if tt > 2.6 and not b.is_physics_processing():
			wake(b)
		aim(b.position)
		var gap: Vector3 = b.position - p.position
		var danger: bool = get_nodes_in_group("projeteis").any(func(x): return x is EnemyShot and x.global_position.distance_to(p.position) < 1.8)
		if tt > 2.6:
			if (danger or b.windup > 0 and b.windup < 0.25 and gap.length() < 3.2) and p.dodge_timer <= 0:
				walk(Y.cross(gap))
				p.dodge()
			elif gap.length() > 1.9:
				walk(gap)
			else:
				walk(Vector3.ZERO)
				click(d)
		if tt < 2.8:
			look(b.position + Vector3(0.9 - 0.3 * tt, 1.0 + 0.25 * tt, -4.0 + 0.4 * tt), b.position + Y * 1.95, 46)
		else:
			var mid: Vector3 = (p.position + b.position) * 0.5
			look(mid + X * (4.4 + 0.25 * gap.length()) + Y * 1.6, mid + Y * 1.2, 50))

func cena_tecela() -> void:
	await setup(5, "sword", "")
	p.position = center - Z * 4.2
	p.visual.visible = false
	var e := spawn("tecela", center + Z * 2.6)
	await film(3.6, func(tt, _d):
		if tt < 1.2: e.cooldown = 1.0
		p.held_time = 1.0
		look(p.position + Vector3(0.2, 0.75, 0.3), e.position + Y * 0.7, 48))

func cena_forja() -> void:
	await setup(7, "martelo_guerra", "brigantina")
	var goal: Vector3 = center
	var best: Dictionary = {}
	for r in game.layout.rooms:
		var here: int = 0
		for c in game.layout.liquids:
			if r["rect"].has_point(c): here += 1
		if best.is_empty() or here > int(best["n"]):
			best = {"n": here, "rect": r["rect"]}
	goal = game.layout.to_world(best["rect"].get_center())
	print("lava ", best)
	var from: Vector3 = game.layout.to_world(best["rect"].position + Vector2i(1, 1))
	p.position = from
	await film(3.2, func(tt, _d):
		walk(goal - p.position if goal.distance_to(p.position) > 2.5 else Vector3.ZERO)
		var way: Vector3 = (goal - from).normalized()
		look(from - way * 0.6 + Y * (2.9 - 0.15 * tt) + way * tt * 0.45, goal + Y * 0.3, 58))

func cena_artilheiro() -> void:
	await setup(8, "espadao", "peitoral")
	p.position = center - Z * 3.0 - X * 3.0
	spawn("artilheiro", center + Z * 3.6, 300)
	spawn("artilheiro", center + Z * 3.2 + X * 3.0, 300)
	await film(3.6, func(tt, d):
		var foe := nearest()
		aim(foe.position)
		var gap: Vector3 = foe.position - p.position
		var hot: bool = get_nodes_in_group("perigos").any(func(x): return x is Danger and x._time > x.delay - 0.35 and x.global_position.distance_to(p.position) < x.radius + 0.4)
		if hot and p.dodge_timer <= 0:
			walk(Y.cross(gap) + gap.normalized())
			p.dodge()
		elif gap.length() > 1.8:
			walk(gap.normalized() + Y.cross(gap.normalized()) * 0.9 * sin(tt * 2.2))
		else:
			walk(Vector3.ZERO)
			click(d)
		look(p.position + Vector3(-0.8, 1.7, -3.4), p.position + Vector3(0.6, 1.0, 2.0), 58))

func cena_brasas() -> void:
	await setup(8, "martelo_fornalha", "brigantina")
	p.position = center
	for i in 3:
		spawn(["fuligem", "ferreiro", "fuligem"][i], center + Vector3(sin(i * 1.1 - 1.1), 0, cos(i * 1.1 - 1.1)) * 3.2, 90)
	await film(6.5, func(tt, d):
		var foe := nearest()
		if foe:
			aim(foe.position)
			var gap: Vector3 = foe.position - p.position
			walk(gap if gap.length() > 1.6 else Vector3.ZERO)
			if gap.length() < 2.3 and tt > 0.4:
				click(d)
		look(p.position + Vector3(-2.6, 1.3, -2.4), p.position + Vector3(0.3, 1.0, 0.6), 50))

func cena_forneiro() -> void:
	await setup(9, "malho_capataz", "placas")
	p.position = center - Z * 4.8
	var b := spawn("forneiro", center + Z * 2.4, 4000, false)
	await film(12.0, func(tt, d):
		if tt > 3.4 and not b.is_physics_processing():
			wake(b)
		aim(b.position)
		var gap: Vector3 = b.position - p.position
		var wave: bool = get_nodes_in_group("perigos").any(func(x): return x is EnemyShot.Wave and absf(x.global_position.distance_to(p.position) - x.radius) < 1.0)
		if tt > 3.4:
			if (wave or b.windup > 0 and b.windup < 0.25 and gap.length() < 3.8) and p.dodge_timer <= 0:
				walk(gap if wave else Y.cross(gap))
				p.dodge()
			elif gap.length() > 2.5:
				walk(gap)
			else:
				walk(Vector3.ZERO)
				click(d)
		else:
			walk(gap if tt > 1.4 and tt < 2.6 else Vector3.ZERO)
		if tt < 3.4:
			look(p.position + Vector3(0.75, 0.75 + 0.1 * tt, -2.1), b.position + Y * (1.6 + 0.15 * tt), 46)
		else:
			var mid: Vector3 = (p.position + b.position) * 0.5
			look(mid - X * (5.2 + 0.25 * gap.length()) + Y * 1.5 - Z * 1.4, mid + Y * 1.6, 52))

## The last picture, behind the title: the campfire of the first floor.
func _as_played(view: String) -> void:
	played = true
	game.set_camera_mode(view, false)
	game.camera.current = true
	game.ui.root.visible = true
	game.show_numbers = true
	game.ui.title_card.visible = false
	game.ui._tracker_time = 0.0
	game.quick_bar.assign(0, game.inventory.equipped)
	for id in ["unguento", "ration", "tonico"]:
		game.inventory.add(id, 3)
		game.quick_bar.assign(game.quick_bar.first_free() if game.quick_bar.has_method("first_free") else 3, id)
	for id in ["dente", "sino", "vela"]:
		game.relics.owned.append(id)

## Seen from above, against three of the ossuary.
func cena_isometrica() -> void:
	await setup(5, "espada_larga", "cota")
	_as_played("iso")
	p.position = center
	game.camera_rig.snap()
	for i in 3:
		spawn(["ossada", "ossada", "cavaleiro"][i], center + Vector3(sin(i * 2.1), 0, cos(i * 2.1)) * 3.4, 70)
	await film(6.0, func(_t, d):
		var foe := nearest()
		if foe:
			aim(foe.position)
			var gap: Vector3 = foe.position - p.position
			walk(gap if gap.length() > 1.6 else Vector3.ZERO)
			if gap.length() < 2.1:
				click(d))

## Over the shoulder, against the abbot.
func cena_ombro() -> void:
	await setup(4, "machado_duplo", "brigantina")
	_as_played("terceira")
	p.position = center - Z * 2.6
	var e := spawn("abade", center + Z * 1.4, 520)
	e.boss = true
	await film(6.0, func(tt, d):
		var gap: Vector3 = e.position - p.position
		aim(e.position)
		game.camera_rig.look_along(gap)
		if tt < 0.05:
			game.camera_rig.snap()
		walk(gap if gap.length() > 1.9 else Vector3.ZERO)
		if gap.length() < 2.4:
			click(d))

func cena_fim() -> void:
	await setup(1, "sword", "")
	p.position = game.camp_position + Vector3(1.1, 0, 0.9)
	aim(game.camp_position)
	await film(9.0, func(tt, _d):
		look(game.camp_position + Vector3(3.4, 1.5 + 0.05 * tt, 3.6 + 0.05 * tt), game.camp_position + Vector3(-1.75, 0.95, 0.25), 46))
