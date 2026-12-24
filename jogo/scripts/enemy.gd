extends CharacterBody3D
class_name DungeonEnemy
## Monster driven by its type in data/inimigos.json, scaled by the floor level.
## "ia" in the data picks how it fights: most walk up and strike; others leap,
## shoot, cast, fly or burst when they fall. Guards (boss) go through a list of
## blows (BossMoves) and get furious below half health. Skeletons ("remonta")
## put themselves together again unless they are finished on the ground.
## Monsters far from the player sleep to keep big floors cheap.

const SLEEP_DISTANCE := 26.0
## How far a monster sees when its type does not say ("sight" in inimigos.json).
const SIGHT := 7.5

var game: DungeonGame
var enemy_id: int
var uid: String = ""
var kind: String = "corrompido"
var level: int = 1
var stats: Dictionary = {}
var home: Vector3
var health: float = 65.0
var maximum_health: float = 65.0
var heavy: bool = false
var boss: bool = false
var enraged: bool = false
var damage_scale: float = 1.0
var speed: float = 2.6
var reach: float = 1.8
var attacks_done: int = 0
var slamming: bool = false
var animator: AnimationPlayer
var visual: Node3D
var telegraph: MeshInstance3D
var slam_ring: MeshInstance3D
var health_label: Label3D
var windup: float = 0.0
var cooldown: float = 0.0
var stagger: float = 0.0
## Seconds it stays steady after a stun: blows still hurt but no longer stop it
## (the stun plus "firmeza" from inimigos.json). Stops endless stun-locks.
var firm: float = 0.0
var committed: Vector3 = Vector3.FORWARD
var path: Array[Vector2i] = []
var repath: float = 0
var last_seen: Vector3
var memory: float = 0.0
var impulse: Vector3 = Vector3.ZERO
var attack_recovery: float = 0.0
var step_time: float = 0.0
var aggro: bool = false
var alive: bool = true
var armored: bool = false
var bleed_time: float = 0.0
var bleed_dps: float = 0.0
## Seconds to the next drop of blood shown while bleeding.
var bleed_fx: float = 0.0
## Proficiency path of the weapon that opened the wound (bleeding damage teaches it).
var bleed_path: Array = []
## Ammunition stuck in this monster; it drops with its belongings.
var stuck: Dictionary = {}
## What sneaking near this monster can still teach (Furtividade).
var sneak_budget: float = 0.0
## Far from the adventurer and not hunting: hidden, and its animation stopped.
var asleep: bool = false
## Way of fighting ("corpo", "saltador", "atirador", "conjurador", "voador",
## "bomba", "mimico", "caranguejo", "tecela").
var ia: String = "corpo"
## A mimic that still passes for a chest.
var disguised: bool = false
## It was on fire when it fell (the hammer of the first furnace).
var was_burning: bool = false
## Came during play (ambush, boss, Carpideira): it is not in the floor's
## description, so saves and floor states leave it out.
var summoned: bool = false
## Leaves something behind when it dies.
var loot: bool = true
## Fallen skeleton waiting to rise: seconds left. Any blow now ends it.
var down: bool = false
var down_time: float = 0.0
var burn_time: float = 0.0
var burn_dps: float = 0.0
var _burn_fx: float = 0.0
var slow_time: float = 0.0
var slow_share: float = 0.0
## Shield knocked aside: seconds without it.
var guard_open: float = 0.0
## The last blow stopped on the shell: it does not daze.
var _held: bool = false
## A rush or a leap: seconds left, its velocity and whether it already hit.
var rush_time: float = 0.0
var rush_velocity: Vector3 = Vector3.ZERO
var rush_hit: bool = false
var leaping: bool = false
## Blow a guard is preparing ("golpe", "pancada", "investida"...).
var move: String = "golpe"
## Seconds hunting without reaching the adventurer (guards change blow).
var chase: float = 0.0
## Warning lane of a rush.
var lane: MeshInstance3D
var creature: CreatureVisual
var casts: int = 0
var born: float = 0.0

func _ready() -> void:
	stats = EnemyTypes.info(kind)
	heavy = kind == "guardiao"
	boss = stats.get("boss", false)
	armored = stats.get("armored", false)
	var scaling: Dictionary = LabyrinthGenerator.scaling(level)
	damage_scale = scaling["damage"]
	speed = float(stats.get("speed", 2.6))
	reach = float(stats.get("reach", 1.8))
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	home = position
	last_seen = home
	var scale_factor: float = float(stats.get("scale", 1.0))
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = float(stats.get("radius", 0.4))
	capsule.height = maxf(1.5 * scale_factor, capsule.radius * 2.0 + 0.1)
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5 + 0.01
	add_child(shape)
	ia = str(stats.get("ia", "corpo"))
	var model: String = str(stats.get("model", "afogado"))
	if CreatureVisual.handles(model):
		creature = CreatureVisual.make(model)
		creature.scale = Vector3.ONE * scale_factor
		visual = creature
	elif stats.has("pasta"):
		visual = Visuals.scene("res://assets/regioes/%s/%s.glb" % [stats["pasta"], model], scale_factor)
	else:
		visual = Visuals.model(model, scale_factor)
	add_child(visual)
	if ia == "mimico" and creature:
		disguised = true
		creature.disguise(true)
	_arm()
	if stats.has("luz"):
		# What burns inside lights the room.
		var shine := OmniLight3D.new()
		shine.light_color = Color(str(stats["luz"]))
		shine.light_energy = 1.6 if boss else 1.0
		shine.omni_range = 4.0 * scale_factor
		shine.position = Vector3(0, 1.3 * scale_factor, 0)
		add_child(shine)
	var tint: String = str(stats.get("tint", ""))
	if tint != "":
		Visuals.tint(visual, Color(tint))
	animator = Visuals.animation(visual)
	telegraph = Visuals.attack_arc(reach * 1.03, Color(0.91, 0.39, 0.24, 0.65), 0.95, 0.10)
	add_child(telegraph)
	telegraph.position.y = 0.07
	telegraph.visible = false
	if boss:
		slam_ring = Visuals.ring(float(stats.get("slam_radius", 3.0)), Color(0.95, 0.30, 0.18, 0.75), 0.22)
		add_child(slam_ring)
		slam_ring.position.y = 0.08
		slam_ring.visible = false
		lane = MeshInstance3D.new()
		var strip := BoxMesh.new()
		strip.size = Vector3(1.5 * scale_factor * 0.7, 0.01, 9.0)
		lane.mesh = strip
		lane.material_override = Visuals.material(Color(0.95, 0.30, 0.18, 0.4), true)
		lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lane.visible = false
		add_child(lane)
	health_label = Label3D.new()
	health_label.position.y = 2.05 * scale_factor
	health_label.font_size = 32
	health_label.pixel_size = 0.007
	health_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	health_label.modulate = Color("ecb9a7")
	health_label.no_depth_test = true
	health_label.font = UiStyle.font("semibold")
	health_label.outline_size = 8
	health_label.outline_modulate = Color(0, 0, 0, 0.85)
	add_child(health_label)
	maximum_health = float(stats.get("health", 65.0)) * scaling["health"]
	sneak_budget = float(stats.get("xp", 20)) * (1.0 + 0.25 * (level - 1)) * 0.5
	health = maximum_health

## The weapon in the monster's fist ("arma": an item id).
func _arm() -> void:
	var id: String = str(stats.get("arma", ""))
	var skel: Skeleton3D = Visuals.skeleton(visual)
	if id == "" or skel == null:
		return
	var hand: Node3D = DungeonPlayer.mount(skel, "hand-left" if str(Items.info(id).get("mao", "direita")) == "esquerda" else "hand-right")
	var weapon: Node3D = Visuals.item_model(id)
	hand.add_child(weapon)
	weapon.position = Vector3(0, 0.035, 0)

## The chest shows its teeth.
func reveal() -> void:
	if not disguised:
		return
	disguised = false
	creature.disguise(false)
	born = 0.35
	aggro = true
	last_seen = game.player.global_position
	memory = 6.0
	Vfx.dust_ring(game, global_position, 0.8)
	game.sound.play_at("rugido", global_position, 0.7)
	game.camera_impact(0.08)
	game.message("O baú tem dentes!", 2)

## Comes out of the ground: a moment of dust before it acts.
func rise() -> void:
	if disguised:
		disguised = false
		creature.disguise(false)
	born = 0.7
	aggro = true
	last_seen = game.player.global_position
	memory = 6.0
	Vfx.dust_ring(game, global_position, 0.8)
	Vfx.burst(game, "fumaca_morte", global_position + Vector3(0, 0.6, 0), 0.9)
	game.sound.play_at("pedra", global_position, 0.4)
	visual.position.y = -1.6
	visual.create_tween().tween_property(visual, "position:y", 0.0, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

func display_name() -> String:
	return EnemyTypes.display_name(kind)

func _physics_process(delta: float) -> void:
	if not alive and creature:
		creature.animate(delta, 0, 0, 0)
		return
	if not alive or game.player.health <= 0:
		return
	tick_bleed(delta)
	if alive:
		tick_burn(delta)
	if not alive:
		return
	if down:
		_tick_down(delta)
		return
	slow_time = maxf(0, slow_time - delta)
	guard_open = maxf(0, guard_open - delta)
	if born > 0:
		born -= delta
		return
	var player = game.player
	var distance: float = global_position.distance_to(player.global_position)
	if distance > SLEEP_DISTANCE and not aggro:
		_sleep(true)
		return
	_sleep(false)
	# One ray a frame: it decides whether the monster is drawn and whether it sees you.
	var can_see: bool = game.clear_line(global_position, player.global_position)
	visible = distance < 20 and (can_see or aggro)
	if disguised:
		health_label.visible = false
		creature.breathe(delta)
		if can_see and distance < 1.35 and not game.is_safe():
			reveal()
		return
	health_label.visible = not boss and (aggro or health < maximum_health)
	health_label.text = "%s  %d%s" % [display_name(), ceil(health), "  · sangrando" if bleed_time > 0 else ""]
	health_label.modulate = Color("ff8f7a") if bleed_time > 0 else Color("ecb9a7")
	cooldown = maxf(0, cooldown - delta)
	stagger = maxf(0, stagger - delta)
	firm = maxf(0, firm - delta)
	memory = maxf(0, memory - delta)
	attack_recovery = maxf(0, attack_recovery - delta)
	if creature:
		creature.animate(delta, clampf(Vector2(velocity.x, velocity.z).length() / maxf(speed, 0.1), 0.0, 1.0), clampf(1.0 - windup / maxf(0.1, float(stats.get("windup", 0.6))), 0.0, 1.0) if windup > 0 else 0.0, sin(PI * clampf(rush_time / 0.4, 0.0, 1.0)) if leaping else 0.0)
	if rush_time > 0:
		_rush(delta, player)
		return
	if stagger > 0:
		velocity = impulse
		velocity.y = -2
		move_and_slide()
		impulse = impulse.move_toward(Vector3.ZERO, 16 * delta)
		return
	if windup > 0:
		windup -= delta
		if slamming:
			slam_ring.visible = true
			slam_ring.scale = Vector3.ONE * (0.92 + 0.08 * sin(windup * 30))
		elif boss and move != "golpe":
			if lane.visible:
				lane.position = committed * 4.5 + Vector3(0, 0.06, 0)
				lane.rotation.y = atan2(committed.x, committed.z)
		elif ia in ["atirador", "conjurador", "voador"] or move in ["teia", "lingua"]:
			# Keeps aiming until just before the shot.
			if windup > 0.25 and can_see:
				committed = (player.global_position - global_position)
				committed.y = 0
				committed = committed.normalized()
				visual.rotation.y = atan2(committed.x, committed.z)
		elif _leaps():
			pass
		else:
			telegraph.visible = true
			telegraph.scale = Vector3.ONE * (1.0 + sin(windup * 24) * 0.035)
			_lean(1.0 - clampf((windup - 0.15) / 0.2, 0.0, 1.0))
		if windup <= 0:
			_strike(player)
		return
	if attack_recovery > 0:
		_lean(attack_recovery / 0.30)
	elif visual.position.x != 0.0 or visual.position.z != 0.0:
		_lean(0.0)
	var sight: float = float(stats.get("sight", SIGHT))
	if not game.is_safe() and distance < sight * player.detection_mult(self) and can_see:
		aggro = true
		last_seen = player.global_position
		memory = 3.0
	elif player.sneaking and not aggro and can_see and distance < sight and not game.is_safe():
		game.on_sneak_near(self, delta)
	if aggro and can_see and not game.is_safe():
		last_seen = player.global_position
		memory = 3.0
	if game.is_safe() or distance > 16:
		aggro = false
	if memory <= 0 and not (boss and aggro and distance < 12):
		aggro = false
	if attack_recovery > 0:
		return
	if boss and aggro and cooldown <= 0 and can_see:
		chase += delta
		var next: String = _next_move()
		if next in BossMoves.FAR and distance < 12.0 and (next != "investida" or distance > 2.5) or distance < reach:
			_begin_attack(player)
			return
		if chase > 2.6:
			# The adventurer keeps away: go on to a blow that reaches.
			chase = 0.0
			attacks_done += 1
	elif aggro and distance < reach and can_see and cooldown <= 0:
		_begin_attack(player)
		return
	if aggro and can_see and ia in ["atirador", "conjurador", "voador"] and distance < reach:
		_keep_away(delta, player, distance)
		return
	var target: Vector3 = last_seen if aggro else home
	var direction := Vector3.ZERO
	if global_position.distance_to(target) > (1.4 if aggro else 0.25):
		repath -= delta
		if repath <= 0:
			path = game.layout.route(global_position, target)
			repath = 0.4
		if path.size() > 1:
			var next = game.layout.to_world(path[1])
			if global_position.distance_to(next) < 0.24:
				path.pop_front()
			direction = (next - global_position).normalized()
		elif can_see and aggro:
			direction = (target - global_position).normalized()
	direction.y = 0
	if ia == "caranguejo" and aggro:
		_sidle(delta, player, direction, distance)
		return
	velocity = direction * speed * pace()
	velocity.y = -2
	move_and_slide()
	if direction.length() > 0.1:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(direction.x, direction.z), minf(1, delta * 10))
	if cooldown < 0.75:
		Visuals.play(animator, "walk" if direction.length() > 0.1 else "guard" if aggro else "idle")
	step_time -= delta
	if direction.length() > 0.1 and step_time <= 0:
		game.sound.play_at("step", global_position, 0.22 if not boss else 0.5)
		step_time = 0.55

## Big floors hold hundreds of monsters: the far ones stop drawing and animating.
func _sleep(on: bool) -> void:
	if on == asleep:
		return
	asleep = on
	if on:
		visible = false
	if animator and not down:
		animator.active = not on

## Speed share now: pools, chills.
func pace() -> float:
	var share: float = 1.0 - (slow_share if slow_time > 0 else 0.0)
	var ground: String = game.layout.liquid_at(global_position)
	if ground != "" and ia != "voador":
		share *= 1.25 if ia in ["saltador", "caranguejo"] else (1.0 if stats.get("pasta", "") == "bichos" and ground == "ossos" else Liquids.slow(ground))
	return share

## Shooters step back when the adventurer is close and circle when he is not.
func _keep_away(delta: float, player, distance: float) -> void:
	var toward: Vector3 = player.global_position - global_position
	toward.y = 0
	toward = toward.normalized()
	var side: float = 1.0 if (get_instance_id() / 3) % 2 == 0 else -1.0
	var want: Vector3 = Vector3.UP.cross(toward) * side * (0.75 if ia == "voador" else 0.35)
	if distance < 4.5:
		want -= toward
	elif distance > 7.5:
		want += toward * 0.6
	if ia != "voador":
		var next: Vector2i = game.layout.to_cell(global_position + want.normalized() * 1.2)
		if not game.layout.is_floor(next) or game.layout.pathfinder.is_point_solid(next):
			want = Vector3.ZERO
	velocity = velocity.move_toward(want.normalized() * speed * pace() * (0.8 if want != Vector3.ZERO else 0.0), delta * 14.0)
	velocity.y = -2
	move_and_slide()
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(toward.x, toward.z), minf(1, delta * 8))
	if cooldown < 0.75:
		Visuals.play(animator, "walk" if want != Vector3.ZERO else "guard")

func _leaps() -> bool:
	return ia in ["saltador", "mimico", "tecela"]

## The crab comes in zigzag and always shows you the shell; it turns slowly, so
## whoever runs around it finds its back.
func _sidle(delta: float, player, direction: Vector3, distance: float) -> void:
	var toward: Vector3 = player.global_position - global_position
	toward.y = 0
	var side: float = 1.0 if fmod(Time.get_ticks_msec() * 0.001 + get_instance_id() % 7, 3.2) < 1.6 else -1.0
	var way: Vector3 = direction
	if distance > 1.6 and direction.length() > 0.1:
		var across: Vector3 = Vector3.UP.cross(direction) * side
		var next: Vector2i = game.layout.to_cell(global_position + (direction + across).normalized())
		if game.layout.is_floor(next) and not game.layout.pathfinder.is_point_solid(next):
			way = (direction + across * 0.9).normalized()
	velocity = way * speed * pace()
	velocity.y = -2
	move_and_slide()
	visual.rotation.y = rotate_toward(visual.rotation.y, atan2(toward.x, toward.z), delta * 1.9)
	step_time -= delta
	if way.length() > 0.1 and step_time <= 0:
		game.sound.play_at("ossos", global_position, 0.18)
		step_time = 0.35

## Blows some monsters choose by distance.
func _pick_move(player) -> String:
	var gap: float = global_position.distance_to(player.global_position)
	if stats.has("lingua") and gap > 2.5:
		return "lingua"
	if ia == "tecela" and gap > 2.8 and player.held_time <= 0.0:
		return "teia"
	return "golpe"

func _next_move() -> String:
	var list: Array = stats.get("golpes", ["golpe", "golpe", "pancada"])
	return str(list[attacks_done % list.size()])

func _begin_attack(player) -> void:
	_sleep(false)
	chase = 0.0
	move = _next_move() if boss else _pick_move(player)
	if move in BossMoves.FAR and move != "leque" and not game.clear_line(global_position, player.global_position):
		move = "golpe"
	slamming = move == "pancada"
	windup = float(stats.get("slam_windup", 1.1)) if slamming else (BossMoves.windup(move) if move != "golpe" else float(stats.get("windup", 0.65)))
	if enraged:
		windup *= 0.75
	committed = (player.global_position - global_position)
	committed.y = 0
	committed = committed.normalized()
	visual.rotation.y = atan2(committed.x, committed.z)
	telegraph.rotation.y = visual.rotation.y
	if boss and move != "golpe":
		BossMoves.begin(self, move)
	if creature or animator == null:
		game.sound.play_at("chiado", global_position, 0.4)
		return
	# The slam has its own animation; both are timed so the blow lands when the windup ends.
	var anim: String = "pancada" if move in ["pancada", "onda", "chuva", "invocar"] and animator.has_animation("pancada") else "attack"
	if animator.has_animation(anim):
		var length: float = animator.get_animation(anim).length
		var hit_at: float = Animacoes.impact(str(stats.get("model", "")), anim, 0.0) * length
		var anim_speed: float = hit_at / windup if hit_at > 0.0 else length / (windup + 0.30)
		animator.speed_scale = 1.0
		animator.play(anim, 0.08, anim_speed)

func _strike(player) -> void:
	telegraph.visible = false
	if slam_ring:
		slam_ring.visible = false
	if lane:
		lane.visible = false
	attack_recovery = 0.30
	attacks_done += 1
	game.sound.play_at("swing", global_position, 0.45 if not boss else 0.9)
	var offset: Vector3 = player.global_position - global_position
	offset.y = 0
	var sees: bool = game.clear_line(global_position, player.global_position)
	var amount: float = float(stats.get("damage", 17.0)) * damage_scale
	if boss and move != "golpe" and not slamming:
		BossMoves.strike(self, move)
		cooldown = (1.0 if not enraged else 0.7) if move != "sumir" else 0.15
		return
	if move == "lingua":
		_lash(player, amount, offset, sees)
		return
	if move == "teia":
		cooldown = 1.3
		EnemyShot.fire(game, global_position + Vector3(0, float(stats.get("altura", 1.0)), 0) + committed * 0.6, committed, "teia", float(stats.get("tiro_vel", 11.0)), amount * 0.35)
		game.sound.play_at("chiado", global_position, 0.6)
		return
	if _leaps():
		leaping = true
		rush_hit = false
		rush_time = 0.4
		rush_velocity = committed * minf(float(stats.get("salto", 4.0)), offset.length() + 0.6) / rush_time
		cooldown = 1.7
		return
	if ia in ["atirador", "conjurador", "voador"]:
		_shoot(amount)
		return
	if slamming:
		game.camera_impact(0.16)
		Vfx.dust_ring(game, global_position, float(stats.get("slam_radius", 3.0)) * 0.8)
		game.sound.play_at("estouro", global_position, 0.6)
		if not game.is_safe() and offset.length() < float(stats.get("slam_radius", 3.0)) and sees:
			player.receive_damage(float(stats.get("slam_damage", 30.0)) * damage_scale, offset.normalized(), false)
	elif not game.is_safe() and sees and Hitbox.monster_hits(game, self):
		# The claw has to touch the adventurer over the swing (see Hitbox).
		_wound(player, amount, committed)
	if stats.get("rastro", false):
		Danger.Fire.place(game, global_position + committed * 1.3, 0.8, 3.5)
	slamming = false
	cooldown = 1.2 if not enraged else 0.85

## The mimic's tongue: it catches whoever is in line and pulls.
func _lash(player, amount: float, offset: Vector3, sees: bool) -> void:
	cooldown = 1.1
	var length: float = float(stats["lingua"])
	var caught: bool = sees and offset.length() < length + 0.3 and offset.normalized().dot(committed) > 0.93 and not game.is_safe()
	creature.lash(minf(length, offset.length()) if caught else length)
	game.sound.play_at("swing", global_position, 0.7)
	if not caught:
		return
	var before: float = player.health
	player.receive_damage(amount * 0.35, committed)
	if player.health < before and player.health > 0:
		player.impulse = -committed * sqrt(24.0 * maxf(0.2, offset.length() - 1.2))
		game.hint("mimico", "A língua puxa. Role para o lado quando ele abrir a boca, ou erga a guarda.")

## A blow of this monster lands: damage, and what comes with it.
func _wound(player, amount: float, from: Vector3) -> void:
	var before: float = player.health
	player.receive_damage(amount, from)
	if player.health >= before:
		if game.relics.on("guarda") and player.can_block():
			receive_damage(4.0, -from, {"stagger": 0.9, "knockback": 8.0, "eco": true})
		return
	if stats.get("sangra", false):
		player.bleeding = true
	if stats.has("prende"):
		player.hold(float(stats["prende"]), 0.85, "A garra prendeu você!")
	if stats.get("incendeia", false):
		player.catch_fire(2.5)
	if game.relics.on("espinhos"):
		receive_damage(game.relics.sum("espinhos"), -from, {"stagger": 0.15, "eco": true})

func _shoot(amount: float) -> void:
	cooldown = 1.9
	casts += 1
	if str(stats.get("tiro", "")) == "granada":
		_bombard(amount)
		return
	var hand: Vector3 = global_position + Vector3(0, float(stats.get("altura", 1.2)), 0) + committed * 0.6
	if ia == "conjurador":
		# The Carpideira calls the fallen before she wails.
		for other in game.enemies:
			if other.down and other.global_position.distance_to(global_position) < 11.0:
				other.stand_up()
				game.sound.play_at("lamento", global_position, 0.7)
				return
		if casts % 3 == 0 and game.enemies.filter(func(e): return e.alive and e.summoned).size() < 4:
			var cell: Vector2i = game.layout.to_cell(global_position + committed * 2.0)
			if game.layout.is_floor(cell) and not game.layout.pathfinder.is_point_solid(cell):
				game.spawn_enemy("ossada", game.layout.to_world(cell), level).rise()
				game.sound.play_at("lamento", global_position, 0.7)
				return
		cooldown = 2.4
	EnemyShot.fire(game, hand, committed, str(stats.get("tiro", "flecha")), float(stats.get("tiro_vel", 11.0)), amount)
	game.sound.play_at({"fogo": "fogo", "lamento": "lamento"}.get(str(stats.get("tiro", "")), "swing"), global_position, 0.5)

## The Artilheiro aims at where you are going; every third volley is of three.
func _bombard(amount: float) -> void:
	cooldown = 2.6
	var player = game.player
	var target: Vector3 = player.global_position + Vector3(player.velocity.x, 0, player.velocity.z) * 0.6
	var mouth: Vector3 = global_position + Vector3(0, float(stats.get("altura", 1.8)), 0) - committed * 0.2
	for i in (3 if casts % 3 == 0 else 1):
		var spot: Vector3 = target + (committed * (i * 2.1) if i < 2 else -committed * 2.1)
		if i == 0 or game.layout.is_floor(game.layout.to_cell(spot)):
			Mortar.lob(game, mouth, spot, amount, 1.2 + 0.18 * i)
	game.sound.play_at("estouro", global_position, 0.5)

## A guard's rush: `length` metres at `pace_now` m/s along the committed line.
func charge(length: float, pace_now: float) -> void:
	rush_hit = false
	leaping = false
	rush_time = length / pace_now
	rush_velocity = committed * pace_now
	Visuals.play(animator, "run", 1.8)

func _rush(delta: float, player) -> void:
	rush_time -= delta
	velocity = rush_velocity
	velocity.y = -2
	move_and_slide()
	if not leaping:
		burn_step(delta)
	var gap: Vector3 = player.global_position - global_position
	gap.y = 0
	if not rush_hit and gap.length() < float(stats.get("radius", 0.4)) + 0.65 and not game.is_safe():
		rush_hit = true
		_wound(player, float(stats.get("damage", 17.0)) * damage_scale * (1.0 if leaping else 1.15), rush_velocity.normalized())
	if is_on_wall() and not leaping:
		# Into the stone: a long moment to punish it.
		rush_time = 0.0
		stagger = 1.3
		impulse = Vector3.ZERO
		game.camera_impact(0.2)
		game.sound.play_at("estouro", global_position, 0.7)
		Vfx.dust_ring(game, global_position, 1.2)
		if animator and animator.has_animation("hit"):
			animator.play("hit", 0.05, 0.5)
	if rush_time <= 0:
		leaping = false
		attack_recovery = 0.35

var _step_fx: float = 0.0
func burn_step(delta: float) -> void:
	_step_fx -= delta
	if _step_fx <= 0.0:
		_step_fx = 0.07
		Vfx.dust(game, global_position, 1, 0.3, 1.3)

## The body throws itself forward into the claw ("lunge" metres at the blow,
## amount 0..1), the same reach the hitbox gives it. Only the model moves.
func _lean(amount: float) -> void:
	var lunge: float = float(stats.get("lunge", 0.0)) * smoothstep(0.0, 1.0, amount)
	visual.position = Vector3(committed.x, 0, committed.z).normalized() * lunge + Vector3(0, visual.position.y, 0)

## hit: optional "stagger" (seconds) and "knockback" (weapon force; 3 is the base).
func receive_damage(amount: float, direction: Vector3 = Vector3.ZERO, hit: Dictionary = {}) -> void:
	if not alive:
		return
	_sleep(false)
	if disguised:
		# Whoever distrusts a chest strikes first, and strikes well.
		reveal()
		born = 0.0
		amount *= 1.6
		hit["stagger"] = maxf(1.2, float(hit.get("stagger", 0.0)))
	if down:
		# Finished on the ground.
		_die()
		return
	amount = _shielded(amount, direction, hit)
	if creature == null or not leaping:
		flash()
	Vfx.number(game, self, amount, bool(hit.get("forte", false)))
	health -= amount
	# Bosses flinch briefly instead of being stun-locked; the others are stunned
	# and lose their attack, then stay steady for a while.
	var steady: bool = not boss and (firm > 0.0 or _held)
	_held = false
	if boss:
		stagger = 0.12 if hit.has("stagger") else 0.06
	elif not steady:
		stagger = float(hit.get("stagger", 0.25))
		firm = stagger + float(stats.get("firmeza", 1.0))
	if not steady:
		impulse = direction.normalized() * float(stats.get("knockback", 3.0)) * float(hit.get("knockback", 3.0)) / 3.0
		if animator and animator.has_animation("hit") and not (boss and windup > 0):
			animator.play("hit", 0.04, animator.get_animation("hit").length / maxf(0.25, minf(stagger, 0.6)))
	if not boss and not steady:
		rush_time = 0
		leaping = false
		windup = 0
		telegraph.visible = false
	aggro = true
	last_seen = game.player.global_position
	memory = 3.0
	if boss and not enraged and health > 0 and health < maximum_health * 0.5:
		enraged = true
		speed *= 1.35
		Visuals.tint(visual, Color(1.35, 0.75, 0.65))
		game.message("%s se enfurece!" % display_name(), 3)
		game.sound.play_at("rugido", global_position, 1.0)
		game.camera_impact(0.12)
	if health <= 0:
		if stats.get("remonta", false) and not hit.has("sela") and not hit.has("crush") and not hit.has("queda"):
			_fall_apart()
		else:
			_die()

## Part of a blow from the front stops on the shield, unless the monster is
## striking, or the blow is heavy enough to knock the shield aside.
func _shielded(amount: float, direction: Vector3, hit: Dictionary) -> float:
	var share: float = float(stats.get("escudo", 0.0))
	# Behind a shell a daze does not help: only its blow, its back or a crack.
	var shell: bool = stats.get("casca", false)
	_held = false
	if share <= 0.0 or guard_open > 0 or windup > 0 or not aggro or hit.has("eco") or (not shell and (attack_recovery > 0 or stagger > 0)):
		return amount
	var front := Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	if direction.length() < 0.01 or front.dot(-direction.normalized()) < 0.35:
		return amount
	Vfx.burst(game, "faisca", Vfx.body_point(self) + front * 0.4)
	game.sound.play_at("escudo", global_position, 0.7)
	if hit.has("crush") or float(hit.get("stagger", 0.0)) >= 0.9 or float(hit.get("knockback", 0.0)) >= 6.0:
		guard_open = 3.5
		game.message("A casca rachou!" if stats.get("casca", false) else "O escudo abriu!", 1.5)
		return amount * 0.6
	_held = shell
	return amount * (1.0 - share)

## A skeleton comes down in pieces and will rise unless it is hit there.
func _fall_apart() -> void:
	down = true
	down_time = 4.5
	health = 1.0
	windup = 0
	stagger = 0
	rush_time = 0
	bleed_time = 0
	burn_time = 0
	telegraph.visible = false
	health_label.visible = false
	collision_layer = 0
	collision_mask = 1
	Visuals.play(animator, "die")
	Vfx.shards(game, global_position + Vector3(0, 0.8, 0), Color("cdbd92"), 10)
	game.sound.play_at("ossos", global_position, 0.8)
	game.hint("ossada", "Os ossos ainda se mexem. Bata neles no chão, ou use uma arma de esmagar.")

func _tick_down(delta: float) -> void:
	down_time -= delta
	visible = true
	if down_time < 1.0:
		visual.position.x = sin(down_time * 60.0) * 0.03
	if down_time <= 0:
		stand_up()

func stand_up() -> void:
	if not down or not alive:
		return
	down = false
	health = maximum_health * 0.6
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	visual.position = Vector3.ZERO
	born = 0.6
	aggro = true
	last_seen = game.player.global_position
	memory = 4.0
	if animator:
		animator.speed_scale = 1.0
		animator.play_backwards("die", 0.05)
		animator.seek(minf(animator.get_animation("die").length, 0.8), true)
	game.sound.play_at("ossos", global_position, 0.6)

## White flash of a blow that landed.
static var _flash_material: StandardMaterial3D
func flash() -> void:
	if game.test_mode:
		return
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.albedo_color = Color(1, 0.95, 0.88, 0.75)
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		if not mesh.has_meta("efeito"):
			mesh.material_overlay = _flash_material
	get_tree().create_timer(0.07, true, false, true).timeout.connect(_unflash)

func _unflash() -> void:
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = null

## The ring of "onda"; furious guards send a second one.
func send_wave() -> void:
	if not alive:
		return
	var tint: Color = Color(1.0, 0.45, 0.15, 0.95) if str(stats.get("tiro", "")) != "osso" else Color(0.55, 0.95, 0.85, 0.95)
	EnemyShot.Wave.send(game, global_position, float(stats.get("slam_damage", 28.0)) * 0.8 * damage_scale, tint)

func apply_burn(dps: float, time: float) -> void:
	if not alive or down or str(stats.get("sangue", "")) == "ff8a2e":
		return  # what lives in the furnace does not burn
	burn_dps = maxf(burn_dps, dps)
	burn_time = maxf(burn_time, time)

func tick_burn(delta: float) -> void:
	if burn_time <= 0 or down:
		return
	burn_time -= delta
	health -= burn_dps * delta
	_burn_fx -= delta
	if _burn_fx <= 0.0:
		_burn_fx = 0.25
		if visible:
			Vfx.burst(game, "faisca", Vfx.body_point(self, 0.9) + Vfx.jitter(0.25), 0.8)
	if burn_time <= 0:
		burn_dps = 0
	if health <= 0:
		_die()

func apply_bleed(dps: float, time: float, wound_path: Array = []) -> void:
	if not alive or down or str(stats.get("sangue", "x")) != "x":
		return  # bones and embers have nothing to bleed
	bleed_path = wound_path
	bleed_dps = maxf(bleed_dps, dps)
	bleed_time = maxf(bleed_time, time)

func tick_bleed(delta: float) -> void:
	if bleed_time <= 0 or not alive:
		return
	var step: float = minf(delta, bleed_time)
	bleed_time -= step
	var dealt: float = minf(bleed_dps * step, maxf(0.0, health))
	health -= bleed_dps * step
	game.sheet.award_damage(self, dealt, bleed_path)
	bleed_fx -= step
	if bleed_fx <= 0.0:
		bleed_fx = 0.5
		if visible:
			Vfx.burst(game, "gota", Vfx.body_point(self, 0.9) + Vfx.jitter(0.15))
	if bleed_time <= 0:
		bleed_dps = 0
	if health <= 0:
		_die()

func _die() -> void:
	if not alive:
		return
	alive = false
	down = false
	was_burning = burn_time > 0 or health <= 0 and burn_dps > 0
	bleed_time = 0
	burn_time = 0
	rush_time = 0
	# A body stays where it fell, drawn even when it died far away (bleeding).
	_sleep(false)
	visible = true
	_lean(0.0)
	collision_layer = 0
	collision_mask = 0
	health_label.visible = false
	telegraph.visible = false
	if slam_ring:
		slam_ring.visible = false
	if lane:
		lane.visible = false
	visual.position = Vector3.ZERO
	if creature:
		creature.die()
		set_physics_process(true)
	elif animator and animator.current_animation != "die":
		Visuals.play(animator, "die")
	if boss:
		game.sound.play_at("rugido", global_position, 1.0)
		game.hit_stop(0.25)
	if stats.has("estouro"):
		Danger.place(game, global_position, float(stats["estouro_raio"]), 0.85, float(stats["estouro"]) * damage_scale, 0.0, true)
		game.sound.play_at("chiado", global_position, 0.7)
	Vfx.burst(game, "fumaca_morte", global_position + Vector3(0, 0.7, 0), float(stats.get("scale", 1.0)))
	game.enemy_defeated(self)
