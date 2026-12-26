extends CharacterBody3D
class_name DungeonEnemy
## Monster driven by its type in data/inimigos.json, scaled by the floor level.
## "ia" in the data picks how it fights: most walk up and strike; others leap,
## shoot, cast, fly or burst when they fall. Every type knows a few blows
## ("golpes", see EnemyTypes.blows), made of one or more steps; a blow hurts
## when the claw, weapon or body touches the adventurer (Swing and BodySweep),
## and never by being near. Guards (boss) go through a sequence, and another one
## when furious. Skeletons ("remonta") put themselves together again unless they
## are finished on the ground. Monsters far from the player sleep.

const SLEEP_DISTANCE := 26.0
## How far a monster sees when its type does not say ("sight" in inimigos.json).
const SIGHT := 7.5
## Part of the animation before its impact when the arm is already up: the blow
## waits there and then comes down in STRIKE of its preparation.
const RAISED := 0.16
const STRIKE := 0.3
## Radians per second it can still turn while it raises the blow; none once it
## comes down: whoever steps aside at that moment is safe.
const TRACK := 2.6
## Creatures: seconds of the claw going out before the impact, held, and back.
const DART := 0.10
const HOLD := 0.08
## How far past its collision body a rush still touches.
const RUSH_SKIN := 0.10
## Seconds a leap stays in the air.
const LEAP := 0.42
## A shield stops what comes within 65 degrees of it; it sits 15 to the left.
const SHIELD_ARC := 0.42
const SHIELD_SIDE := 0.26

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
## The glow on the claw or the weapon that is about to strike.
var telegraph: Tell
var health_label: Label3D
## Seconds to the impact of the blow being prepared; 0 when there is none.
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
## A rush or a leap: seconds left and its velocity.
var rush_time: float = 0.0
var rush_velocity: Vector3 = Vector3.ZERO
var leaping: bool = false
## The blows it knows, and the one it is giving: which step, and the clock.
var blows: Dictionary = {}
var blow: Dictionary = {}
var step_index: int = 0
var last_blow: String = ""
## Its name ("golpe", "pancada", "investida"...).
var move: String = "golpe"
## The hitbox of the step under way: Swing (weapon, right claw) or BodySweep.
var swing = null
var _anim: String = ""
## Clock of the animation (its own seconds), and where in it the arm is up and
## the blow lands. The hitbox runs on the same clock.
var _clock: float = 0.0
var _raised_at: float = 0.0
var _impact_at: float = 0.0
var _windup_full: float = 0.6
var _strike_time: float = 0.18
## Seconds since the impact (-1 before it).
var _after: float = -1.0
## The blow touched somebody / the adventurer was already touched by its weapon.
var _touched: bool = false
## Where the weapon was last (the shock wave of a slam starts there).
var _tip: Vector3 = Vector3.ZERO
## The player's guard is answering this blow right now: a stun means a parry.
var _landing: bool = false
## Has the floor's leave to strike (Encounters.ask_turn), and for how long.
var turn_time: float = 0.0
## The blow it wants to give next.
var plan: Dictionary = {}
var _plan_time: float = 0.0
## Side it circles to, and seconds until it changes its mind.
var _side: float = 1.0
var _side_time: float = 0.0
## Tongue: metres out, and whether it is coming back (and with whom).
var _lash: float = 0.0
var _lash_back: bool = false
var _lash_caught: bool = false
## How the body gives to a blow: tilt (x forward, y sideways) and its speed.
var _tilt: Vector2 = Vector2.ZERO
var _tilt_speed: Vector2 = Vector2.ZERO
var _weapon_tip: Node3D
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
	# Flat floors: slides along walls and posts (see DungeonPlayer).
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	axis_lock_linear_y = true
	collision_mask = 1 | 2 | 4
	home = position
	last_seen = home
	var scale_factor: float = float(stats.get("scale", 1.0))
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = float(stats.get("radius", 0.4))
	capsule.height = maxf(1.5 * scale_factor, capsule.radius * 2.0 + 0.1)
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5 + 0.03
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
		_block(true)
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
	MonsterAnims.prepare(animator, Visuals.skeleton(visual), scale_factor)
	blows = EnemyTypes.blows(kind)
	_side = 1.0 if randf() < 0.5 else -1.0
	telegraph = Tell.make(sqrt(scale_factor))
	telegraph.top_level = true
	add_child(telegraph)
	if boss:
		# The line a rush will run, as wide as the body that runs it.
		lane = MeshInstance3D.new()
		var strip := BoxMesh.new()
		strip.size = Vector3((float(stats.get("radius", 0.4)) + RUSH_SKIN) * 2.0, 0.01, 1.0)
		lane.mesh = strip
		lane.material_override = Visuals.material(Color(0.95, 0.30, 0.18, 0.28), true)
		lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lane.visible = false
		add_child(lane)
	add_child(BlobShadow.new(float(stats.get("radius", 0.4))))
	health_label = Label3D.new()
	health_label.position.y = 2.05 * scale_factor
	health_label.font_size = 40
	health_label.pixel_size = 0.006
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
	_weapon_tip = Node3D.new()
	_weapon_tip.position.y = _length_of(weapon) * 0.9
	hand.add_child(_weapon_tip)

static func _length_of(model: Node3D) -> float:
	var top: float = 0.4
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var walk: Node = m
		while walk != null and walk != model:
			t = walk.transform * t
			walk = walk.get_parent()
		top = maxf(top, (t * m.get_aabb()).end.y)
	return top * model.scale.y

## While it passes for a chest it is in the way like one: paths go around it.
func _block(on: bool) -> void:
	game.layout.pathfinder.set_point_solid(game.layout.to_cell(home), on)

## The chest shows its teeth.
func reveal() -> void:
	if not disguised:
		return
	disguised = false
	_block(false)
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
		_block(false)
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
	health_label.text = display_name()
	# The name reddens as the life goes.
	health_label.modulate = Color("e03c28").lerp(Color("ddd3bd"), clampf(health / maximum_health, 0.0, 1.0))
	cooldown = maxf(0, cooldown - delta)
	stagger = maxf(0, stagger - delta)
	firm = maxf(0, firm - delta)
	memory = maxf(0, memory - delta)
	attack_recovery = maxf(0, attack_recovery - delta)
	turn_time = maxf(0, turn_time - delta)
	_sway(delta)
	if creature:
		_animate_creature(delta)
	if rush_time > 0:
		_rush(delta)
		return
	if stagger > 0:
		if not blow.is_empty():
			cancel_blow()  # thrown or pulled by something else
		velocity = impulse
		velocity.y = 0
		move_and_slide()
		impulse = impulse.move_toward(Vector3.ZERO, 16 * delta)
		_settle("idle")
		return
	impulse = impulse.move_toward(Vector3.ZERO, 16 * delta)
	if windup > 0 or not blow.is_empty():
		_tick_blow(delta, player, can_see)
		return
	if telegraph.visible:
		telegraph.off()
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
		# The opening after a blow: it stands where it ended.
		_slide(Vector3.ZERO, delta)
		_settle("guard")
		return
	if aggro and can_see and not game.is_safe():
		if boss:
			_guard_mind(delta, player, distance)
			return
		if ia in ["atirador", "conjurador", "voador"]:
			_shooter_mind(delta, player, distance)
			return
		if distance < maxf(4.6, reach + 0.6):
			_close_mind(delta, player, distance)
			return
	give_turn()
	_walk_to(last_seen if aggro else home, 1.4 if aggro else 0.25, delta, can_see and aggro)

## Standing still, the end of a run or of a blow flows into a stance: without
## this it would keep running on the spot, or freeze on the last frame.
func _settle(stance: String) -> void:
	if animator == null or not animator.has_animation(stance) or animator.current_animation == stance:
		return
	var now: String = animator.current_animation
	if animator.is_playing() and now != "":
		var clip: Animation = animator.get_animation(now)
		if clip.loop_mode == Animation.LOOP_NONE:
			var left: float = (clip.length - animator.current_animation_position) / maxf(0.05, absf(animator.get_playing_speed()))
			if left > 0.18:
				return
	animator.speed_scale = 1.0
	animator.play(stance, 0.25)

## Walks to a point around walls and furniture.
func _walk_to(target: Vector3, near: float, delta: float, straight: bool, share: float = 1.0) -> void:
	var direction := Vector3.ZERO
	if global_position.distance_to(target) > near:
		repath -= delta
		if repath <= 0:
			path = game.layout.route(global_position, target)
			repath = 0.4
		if path.size() > 1:
			var next = game.layout.to_world(path[1])
			if global_position.distance_to(next) < 0.24:
				path.pop_front()
			direction = (next - global_position).normalized()
		elif straight:
			direction = (target - global_position).normalized()
	direction.y = 0
	if ia == "caranguejo" and aggro:
		_sidle(delta, game.player, direction, global_position.distance_to(target))
		return
	_go(direction * share, Vector3.ZERO, delta)

## Moves at `want` (1 is its full pace), looking along `look` or where it goes.
func _go(want: Vector3, look: Vector3, delta: float) -> void:
	_slide((want + _apart() * 0.6).limit_length(1.0) * speed * pace() if want.length() > 0.05 else Vector3.ZERO, delta)
	var ahead: Vector3 = look if look.length() > 0.05 else want
	if ahead.length() > 0.05:
		visual.rotation.y = rotate_toward(visual.rotation.y, atan2(ahead.x, ahead.z), delta * 7.0)
	var moving := Vector3(velocity.x, 0, velocity.z)
	if moving.length() > 0.25:
		var forward: float = moving.normalized().dot(Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y)))
		var size: float = float(stats.get("scale", 1.0))
		if moving.length() > 3.0 and forward > 0.6:
			Visuals.play(animator, "run", clampf(moving.length() / (4.2 * size), 0.6, 1.4))
		else:
			# Backing off is the same walk the other way round.
			Visuals.play(animator, "walk", clampf(moving.length() / (1.7 * size), 0.5, 1.7) * (-0.8 if forward < -0.35 else 1.0))
		step_time -= delta
		if step_time <= 0:
			game.sound.play_at("step", global_position, 0.22 if not boss else 0.5)
			step_time = 0.55
	else:
		Visuals.play(animator, "guard" if aggro else "idle")

## A body thrown into a piece of furniture cannot walk out: after a moment
## without leaving the spot it steps to the open cell beside it.
var _stuck: float = 0.0
func _free_itself(want: Vector3, delta: float) -> void:
	var cell: Vector2i = game.layout.to_cell(global_position)
	if want.length() < 0.5 or get_real_velocity().length() > 0.2 or not game.layout.pathfinder.is_point_solid(cell):
		_stuck = 0.0
		return
	_stuck += delta
	if _stuck < 0.8:
		return
	_stuck = 0.0
	var way: Array[Vector2i] = game.layout.route(global_position, last_seen if aggro else home)
	if way.size() > 1:
		global_position = game.layout.to_world(way[1])

## The body takes a moment to reach its pace and to stop.
func _slide(want: Vector3, delta: float) -> void:
	velocity = Vector3(velocity.x, 0, velocity.z).move_toward(want, delta * 14.0)
	velocity.y = 0
	move_and_slide()
	_free_itself(want, delta)

## Away from the others that crowd around the same adventurer.
func _apart() -> Vector3:
	var out := Vector3.ZERO
	for other in game.encounters.hunters():
		if not is_instance_valid(other) or other == self:
			continue
		var gap: Vector3 = global_position - other.global_position
		gap.y = 0
		var room: float = float(stats.get("radius", 0.4)) + float(other.stats.get("radius", 0.4)) + 0.55
		if gap.length() < room and gap.length() > 0.01:
			out += gap.normalized() * (1.0 - gap.length() / room) * 1.6
	return out

## Can stand (or fly) a step to that side?
func _open_ground(way: Vector3) -> bool:
	if ia == "voador":
		return true
	var cell: Vector2i = game.layout.to_cell(global_position + way.normalized() * 1.1)
	return game.layout.is_floor(cell) and not game.layout.pathfinder.is_point_solid(cell)

## Hand to hand: while it may not strike it circles at arm's length and watches;
## with its turn and rested it picks a blow and goes in for it.
func _close_mind(delta: float, player, distance: float) -> void:
	var toward: Vector3 = player.global_position - global_position
	toward.y = 0
	toward = toward.normalized()
	_plan_time -= delta
	if cooldown <= 0 and (turn_time > 0 or game.encounters.ask_turn(self)):
		if plan.is_empty() or _plan_time <= 0:
			plan = MonsterMoves.pick(self, player, distance)
			_plan_time = 1.4
		if not plan.is_empty():
			if distance < float(plan.get("de", 0.0)) - 0.2:
				plan = {}
				return
			if distance <= MonsterMoves.start_at(self, plan) and _faces(toward, 1.0):
				_begin_attack(player)
				return
			if ia == "caranguejo":
				_sidle(delta, player, toward, distance)
			elif distance > 2.6:
				_walk_to(player.global_position, 0.6, delta, true)
			else:
				_go(toward, toward, delta)
			return
	_circle(delta, player, toward, distance, maxf(1.9, MonsterMoves.closest(self) + 0.55) + 0.22 * (enemy_id % 3))

func _faces(toward: Vector3, within: float) -> bool:
	return absf(angle_difference(visual.rotation.y, atan2(toward.x, toward.z))) < within

## Keeps `room` metres from the adventurer, going around.
func _circle(delta: float, player, toward: Vector3, distance: float, room: float) -> void:
	if ia == "caranguejo":
		_sidle(delta, player, toward if distance > room else Vector3.ZERO, distance)
		return
	_side_time -= delta
	var across: Vector3 = Vector3.UP.cross(toward) * _side
	if _side_time <= 0 or not _open_ground(across):
		_side = -_side
		_side_time = randf_range(1.1, 2.6)
		across = -across
	var want: Vector3 = across * 0.42
	if distance > room + 0.35:
		want += toward * 0.75
	elif distance < room - 0.25:
		want -= toward * 0.6
	if not _open_ground(want):
		want = Vector3.ZERO
	_go(want, toward, delta)

## The guards: their blows come in the order of "sequencia" (or "furia").
func _guard_mind(delta: float, player, distance: float) -> void:
	var toward: Vector3 = player.global_position - global_position
	toward.y = 0
	toward = toward.normalized()
	if cooldown > 0:
		_circle(delta, player, toward, distance, MonsterMoves.closest(self) + 0.3)
		return
	chase += delta
	plan = _next_blow()
	var far: bool = str(plan["passos"][0].get("acao", "golpe")) in BossMoves.FAR
	if far and distance < float(plan.get("de", 0.0)) and chase < 1.2:
		# Steps back to have room for the rush.
		_circle(delta, player, toward, distance, float(plan["de"]) + 0.8)
		return
	if distance < 12.0 if far else distance <= MonsterMoves.start_at(self, plan):
		if _faces(toward, 1.1):
			_begin_attack(player)
			return
	elif chase > 2.6:
		# The adventurer keeps away: go on to a blow that reaches.
		chase = 0.0
		attacks_done += 1
	if distance > 2.6:
		_walk_to(player.global_position, 0.6, delta, true)
	else:
		_go(toward if distance > 1.2 else Vector3.ZERO, toward, delta)

func _next_blow() -> Dictionary:
	var order: Array = stats.get("furia", stats.get("sequencia", [])) if enraged else stats.get("sequencia", [])
	if order.is_empty():
		return blows.values()[0]
	return blows.get(str(order[attacks_done % order.size()]), blows.values()[0])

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

## Shooters step back when the adventurer is close and circle when he is not;
## pressed against them, they shove.
func _shooter_mind(delta: float, player, distance: float) -> void:
	if cooldown <= 0 and distance < reach and (turn_time > 0 or game.encounters.ask_turn(self)):
		plan = MonsterMoves.pick(self, player, distance)
		if not plan.is_empty() and distance <= MonsterMoves.start_at(self, plan):
			_begin_attack(player)
			return
	if distance >= reach:
		_walk_to(player.global_position, 1.4, delta, true)
		return
	var toward: Vector3 = player.global_position - global_position
	toward.y = 0
	toward = toward.normalized()
	_side_time -= delta
	if _side_time <= 0:
		_side = -_side
		_side_time = randf_range(1.8, 3.6)
	var want: Vector3 = Vector3.UP.cross(toward) * _side * (0.75 if ia == "voador" else 0.35)
	if distance < 4.5:
		want -= toward
	elif distance > 7.5:
		want += toward * 0.6
	if not _open_ground(want):
		_side = -_side
		want = -toward if distance < 4.5 and _open_ground(-toward) else Vector3.UP.cross(toward) * _side
		if not _open_ground(want):
			want = Vector3.ZERO
	_go(want.normalized() * 0.8, toward, delta)

## Back to the queue: somebody else may strike.
func give_turn() -> void:
	if turn_time > 0:
		turn_time = 0
		game.encounters.end_turn(self)
	plan = {}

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
	velocity.y = 0
	move_and_slide()
	visual.rotation.y = rotate_toward(visual.rotation.y, atan2(toward.x, toward.z), delta * 1.9)
	step_time -= delta
	if way.length() > 0.1 and step_time <= 0:
		game.sound.play_at("ossos", global_position, 0.18)
		step_time = 0.35

## Starts the blow of the plan (a guard: the next of its sequence).
func _begin_attack(player) -> void:
	_sleep(false)
	chase = 0.0
	if boss:
		plan = _next_blow()
	elif plan.is_empty():
		plan = MonsterMoves.pick(self, player, global_position.distance_to(player.global_position))
	if plan.is_empty():
		plan = blows.values()[0]
	blow = plan
	plan = {}
	if boss and str(blow["passos"][0].get("acao", "golpe")) in BossMoves.FAR and not game.clear_line(global_position, player.global_position):
		blow = blows.values()[0]
	turn_time = maxf(turn_time, 5.0)
	game.encounters.take_turn(self)
	move = str(blow["id"])
	last_blow = move
	step_index = 0
	_touched = false
	committed = player.global_position - global_position
	committed.y = 0
	committed = committed.normalized() if committed.length() > 0.05 else Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	_start_step()

func _step() -> Dictionary:
	return blow["passos"][step_index] if not blow.is_empty() else {}

func _action() -> String:
	return str(_step().get("acao", "golpe"))

## One step: its preparation, its animation and its hitbox.
func _start_step() -> void:
	var s: Dictionary = _step()
	var action: String = _action()
	slamming = bool(s.get("onda", false))
	_windup_full = (float(stats.get("slam_windup", 1.1)) if slamming else BossMoves.windup(action, float(stats.get("windup", 0.65)))) * float(s.get("tempo", 1.0))
	if enraged:
		_windup_full *= 0.85
	windup = _windup_full
	_strike_time = clampf(_windup_full * STRIKE, 0.12, 0.24)
	_after = -1.0
	_clock = 0.0
	swing = null
	if creature:
		creature.blow = str(s.get("pose", action))
	if boss and action != "golpe":
		BossMoves.begin(self, action)
	game.sound.play_at("chiado" if creature else "step", global_position, 0.4)
	_anim = str(s.get("animacao", MonsterAnims.of_action(animator, action)))
	if creature or animator == null:
		return
	if not animator.has_animation(_anim):
		_anim = "attack"
	_anim = MonsterAnims.own(animator, _anim, float(stats.get("scale", 1.0)))
	if not animator.has_animation(_anim):
		return
	var length: float = animator.get_animation(_anim).length
	_impact_at = MonsterAnims.impact(str(stats.get("model", "")), _anim) * length
	_raised_at = maxf(0.05, _impact_at - RAISED * length)
	if action == "golpe":
		_arm_swing(make_sweep(_anim))
	animator.speed_scale = _rate()
	animator.play(_anim, 0.14 if step_index == 0 else 0.10)

## The hitbox of an animation: the weapon or the right claw follows Swing; the
## left claw and both fists are swept here. The clock of both is the animation's.
func make_sweep(anim_name: String):
	if creature == null and animator and animator.has_animation(anim_name):
		var side: String = "esquerda" if anim_name.begins_with(MonsterAnims.LEFT) else ("duas" if anim_name == "pancada" and not stats.has("arma") else "")
		if side != "":
			var length: float = animator.get_animation(anim_name).length
			var middle: float = MonsterAnims.impact(str(stats.get("model", "")), anim_name) * length
			return BodySweep.of(self, func(t: float) -> Array: return MonsterAnims.hands(self, anim_name, t, side), Vector2(middle - MonsterAnims.BEFORE * length, middle + MonsterAnims.AFTER * length))
		return Swing.of_monster(self, anim_name, animator.get_animation(anim_name).length)
	if creature:
		return BodySweep.of(self, func(_t: float) -> Array: return creature.strike_capsules(), Vector2(0.0, DART + HOLD))
	return Swing.of_monster(self, anim_name, 1.0)

func _arm_swing(made) -> void:
	swing = made
	swing.on_touch = _touch
	swing.on_sweep = _swept

func _swept(capsules: Array) -> void:
	for cap in capsules:
		if _after < 0.0 or (cap[1] as Vector3).y < _tip.y:
			_tip = cap[1]
	if visible and not game.test_mode and not (creature and rush_time > 0) and _action() in ["golpe", "bote"]:
		Vfx.swing_trail(game, capsules)

## How fast the animation runs now: slowly while the arm goes up, then the blow.
func _rate() -> float:
	if _after >= 0.0 or _clock >= _raised_at:
		return (_impact_at - _raised_at) / _strike_time
	return _raised_at / maxf(0.05, _windup_full - _strike_time)

## The blow under way, tick by tick: raise, come down, follow through.
func _tick_blow(delta: float, player, can_see: bool) -> void:
	if blow.is_empty():
		windup = maxf(0, windup - delta)
		return
	if _after < 0.0 and windup <= 0.0:
		cancel_blow()  # somebody else called it off
		return
	if _lash > 0.0 or _lash_back:
		_tick_lash(delta, player)
		return
	var s: Dictionary = _step()
	var action: String = _action()
	if _after < 0.0:
		windup -= delta
		_track(delta, player, can_see, action)
		_warn(delta, action)
	else:
		_after += delta
	visual.rotation.y = rotate_toward(visual.rotation.y, atan2(committed.x, committed.z), delta * 11.0)
	_step_forward(s, delta, player)
	if creature or _anim == "":
		if action == "golpe" and swing == null and windup <= DART and _after < 0.0:
			_arm_swing(make_sweep(""))
			game.sound.play_at("swing", global_position, 0.5)
		if swing:
			swing.tick(delta)
	else:
		var before: float = _clock
		_clock += delta * _rate()
		if before < _raised_at and _clock >= _raised_at and action == "golpe":
			game.sound.play_at("swing", global_position, 0.45 if not boss else 0.9)
		if animator.current_animation == _anim:
			animator.speed_scale = _rate()
		if swing:
			if swing is Swing:
				swing.facing = committed
			swing.tick(_clock - before)
	if blow.is_empty():
		return  # the guard of the adventurer broke it
	if _after < 0.0:
		if windup <= 0.0:
			_after = 0.0
			windup = 0.0
			_impact(player)
	elif swing != null and not swing.over():
		return
	elif rush_time <= 0.0 and _after >= (0.12 if action == "golpe" else 0.22):
		_end_step()

## While it raises the blow it still turns after the adventurer, a little.
func _track(delta: float, player, can_see: bool, action: String) -> void:
	var late: float = _strike_time + 0.04
	var turn: float = float(stats.get("vira", TRACK))
	if action in ["tiro", "teia", "lingua", "leque"]:
		late = 0.22
		turn = 6.0
	if windup <= late or not can_see:
		return
	var want: Vector3 = player.global_position - global_position
	committed = _turned(committed, want, turn * delta)

static func _turned(from: Vector3, to: Vector3, most: float) -> Vector3:
	if Vector2(to.x, to.z).length() < 0.05:
		return from
	var yaw: float = rotate_toward(atan2(from.x, from.z), atan2(to.x, to.z), most)
	return Vector3(sin(yaw), 0, cos(yaw))

## The glow on what will strike, with a flash (and a glint of sound) right
## before it comes down.
func _warn(delta: float, action: String) -> void:
	var flash_at: float = _strike_time + 0.10
	var now: bool = windup <= flash_at and windup + delta > flash_at
	telegraph.global_position = _warn_point(action)
	telegraph.show_blow(1.0 - windup / _windup_full, now, slamming or action in BossMoves.UNBLOCKABLE, delta)
	if now:
		game.sound.play_at("lamina" if stats.has("arma") else "chiado", global_position, 0.35 if not boss else 0.6)
	if lane:
		lane.visible = action == "investida"
		if lane.visible:
			var length: float = _rush_room(float(_step().get("comprimento", 9.0)))
			lane.scale.z = length
			lane.position = committed * length * 0.5 + Vector3(0, 0.06, 0)
			lane.rotation.y = atan2(committed.x, committed.z)

func _warn_point(action: String) -> Vector3:
	if creature:
		return creature.strike_point()
	var sk: Skeleton3D = Visuals.skeleton(visual)
	if action != "golpe" or sk == null:
		return global_position + Vector3(0, 1.25 * float(stats.get("scale", 1.0)), 0) + committed * 0.3
	if _weapon_tip and not _anim.begins_with(MonsterAnims.LEFT):
		return _weapon_tip.global_position
	var bone: int = sk.find_bone("mixamorig_LeftHand" if _anim.begins_with(MonsterAnims.LEFT) else "mixamorig_RightHand")
	return (sk.global_transform * sk.get_bone_global_pose(bone)).origin if bone >= 0 else global_position + Vector3(0, 1.3, 0)

## The body goes with the blow: "passo" metres, over the last "corre" seconds
## before the impact. It stops against the adventurer.
func _step_forward(s: Dictionary, delta: float, player) -> void:
	var length: float = float(s.get("passo", 0.0))
	var run: float = float(s.get("corre", _strike_time + 0.08))
	var left: float = windup if _after < 0.0 else -_after
	var want := Vector3.ZERO
	if length > 0.0 and _action() == "golpe" and left < run - 0.04 and left > -0.04:
		var gap: Vector3 = player.global_position - global_position
		gap.y = 0
		if gap.length() > float(stats.get("radius", 0.4)) + 0.42 or gap.normalized().dot(committed) < 0.5:
			want = committed * length / run
		velocity = want + impulse * 0.3
		if length / run > 3.0 and _step_dust(delta):
			Vfx.dust(game, global_position, 1, 0.2, 0.9)
	else:
		velocity = Vector3(velocity.x, 0, velocity.z).move_toward(Vector3.ZERO, delta * 22.0)
	velocity.y = 0
	move_and_slide()

## The moment of the impact: what the blow does besides the touch.
func _impact(player) -> void:
	telegraph.off()
	if lane:
		lane.visible = false
	var s: Dictionary = _step()
	var amount: float = float(stats.get("damage", 17.0)) * damage_scale * float(s.get("dano", 1.0))
	match _action():
		"golpe":
			if slamming:
				_slam()
			if stats.get("rastro", false):
				Danger.Fire.place(game, global_position + committed * 1.3, 0.8, 3.5)
		"bote":
			_leap(float(s.get("salto", stats.get("salto", 4.0))), player)
		"lingua":
			_lash = 0.3
			_lash_back = false
			_lash_caught = false
			_arm_swing(BodySweep.of(self, func(_t: float) -> Array: return creature.strike_capsules()))
			game.sound.play_at("swing", global_position, 0.7)
		"teia":
			EnemyShot.fire(game, global_position + Vector3(0, float(stats.get("altura", 1.0)), 0) + committed * 0.6, committed, "teia", float(stats.get("tiro_vel", 11.0)), amount)
			game.sound.play_at("chiado", global_position, 0.6)
		"tiro":
			_shoot(amount)
		"investida":
			charge(_rush_room(float(s.get("comprimento", 9.0))), float(s.get("vel", 12.5)) * (1.15 if enraged else 1.0))
		_:
			BossMoves.strike(self, _action())

## The weapon meets the ground: a short wave runs out of that point. Whoever the
## weapon already touched does not pay twice.
func _slam() -> void:
	var at: Vector3 = _tip - global_position
	at.y = 0
	at = global_position + at.limit_length(1.7 * float(stats.get("scale", 1.0)))
	var reach_now: float = float(stats.get("slam_radius", 3.0))
	game.camera_impact(0.16 if boss else 0.08)
	Vfx.dust_ring(game, at, minf(1.4, reach_now * 0.5))
	game.sound.play_at("estouro", global_position, 0.6 if boss else 0.4)
	if not game.is_safe():
		EnemyShot.Wave.send(game, at, float(stats.get("slam_damage", 30.0)) * 0.7 * damage_scale, _wave_color(), reach_now, 6.5, _touched)

func _wave_color() -> Color:
	return {"ff8a2e": Color(1.0, 0.45, 0.15, 0.95), "d8cba4": Color(0.55, 0.95, 0.85, 0.95)}.get(str(stats.get("sangue", "")), Color(0.92, 0.80, 0.58, 0.95))

## Next step of a combination, or the opening after the last one.
func _end_step() -> void:
	swing = null
	if step_index + 1 < blow["passos"].size():
		step_index += 1
		var player = game.player
		committed = _turned(committed, player.global_position - global_position, 0.9)
		_start_step()
		return
	var s: Dictionary = _step()
	attacks_done += 1
	# A blow that found nobody leaves it open for longer.
	attack_recovery = float(stats.get("recupera", 0.5)) * float(s.get("depois", 1.0)) * (1.0 if _touched else 1.25)
	cooldown = attack_recovery + float(stats.get("descanso", 0.7)) * float(blow.get("descanso", 1.0)) * randf_range(0.85, 1.25) * (0.75 if enraged else 1.0)
	if animator and animator.current_animation == _anim and _anim != "":
		# The end of the animation fills the opening.
		animator.speed_scale = clampf((animator.get_animation(_anim).length - animator.current_animation_position) / attack_recovery, 0.3, 1.6)
	blow = {}
	slamming = false
	telegraph.off()
	give_turn()

## Drops the blow under way: stunned, dead, fallen.
func cancel_blow() -> void:
	if swing:
		swing.cancel()
	swing = null
	blow = {}
	windup = 0
	_after = -1.0
	if alive and not down:
		collision_mask = 1 | 2 | 4
	rush_time = 0
	leaping = false
	slamming = false
	_lash = 0.0
	_lash_back = false
	if creature:
		creature.tongue = 0.0
	if telegraph:
		telegraph.off()
	if lane:
		lane.visible = false
	give_turn()

## Something of this monster touched the adventurer. A roll spends the touch:
## the same blow does not wait for the end of the dodge to hit (Swing and
## BodySweep already count each one once).
func _touch(player, _point: Vector3, direction: Vector3) -> void:
	if blow.is_empty():
		return
	_touched = true
	var s: Dictionary = _step()
	var base: float = float(stats.get("slam_damage", 30.0)) if slamming else float(stats.get("damage", 17.0))
	if _action() == "lingua":
		_catch(player, base * damage_scale * float(s.get("dano", 0.35)))
		return
	_wound(player, base * damage_scale * float(s.get("dano", 1.0)), direction, s, not slamming)

## A blow of this monster lands: damage, and what comes with it. The arms coming
## down with the ground wave are too much for a guard (`blockable` false).
func _wound(player, amount: float, from: Vector3, s: Dictionary = {}, blockable: bool = true) -> void:
	var before: float = player.health
	_landing = true
	if player.receive_damage.get_argument_count() > 3:
		player.receive_damage.call(amount, from, blockable, self)
	else:
		player.receive_damage(amount, from, blockable)
	_landing = false
	if player.health >= before:
		if alive and game.relics.on("guarda") and player.can_block():
			receive_damage(4.0, -from, {"stagger": 0.9, "knockback": 8.0, "eco": true})
		return
	if s.has("empurra") and player.health > 0:
		player.impulse *= float(s["empurra"])
	if stats.get("sangra", false):
		player.bleeding = true
	if s.get("prende", true) and stats.has("prende"):
		player.hold(float(stats["prende"]), 0.85, "A garra prendeu você!")
	if stats.get("incendeia", false):
		player.catch_fire(2.5)
	if game.relics.on("espinhos"):
		receive_damage(game.relics.sum("espinhos"), -from, {"stagger": 0.15, "eco": true})

## The mimic's tongue runs out in a line, stops at whoever it touches and comes
## back with them. It is thin and does not turn: a step aside is enough.
func _tick_lash(delta: float, player) -> void:
	var longest: float = float(stats.get("lingua", 4.0))
	if not _lash_back:
		_lash = minf(longest, _lash + delta * 13.0)
	else:
		_lash = maxf(0.0, _lash - delta * 9.0)
	creature.tongue = _lash
	if swing:
		swing.tick(delta)
	if blow.is_empty():
		return
	if not _lash_back and _lash >= longest:
		_lash_back = true
		swing = null
	if _lash_back:
		if _lash_caught and player.dodge_timer > 0:
			_lash_caught = false  # the roll slips it
		if _lash_caught and global_position.distance_to(player.global_position) > 1.25:
			player.impulse = (global_position - player.global_position).normalized() * 7.5
		if _lash <= 0.3:
			_lash = 0.0
			_lash_back = false
			creature.tongue = 0.0
			_after = 1.0
			_end_step()

func _catch(player, amount: float) -> void:
	var before: float = player.health
	_wound(player, amount, committed, {})
	if blow.is_empty():
		return
	_lash_back = true
	swing = null
	if player.health < before and player.health > 0:
		_lash_caught = true
		game.hint("mimico", "A língua puxa. Role para o lado quando ele abrir a boca, ou erga a guarda.")

func _shoot(amount: float) -> void:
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
	EnemyShot.fire(game, hand, committed, str(stats.get("tiro", "flecha")), float(stats.get("tiro_vel", 11.0)), amount)
	game.sound.play_at({"fogo": "fogo", "lamento": "lamento"}.get(str(stats.get("tiro", "")), "swing"), global_position, 0.5)

## The Artilheiro aims at where you are going; every third volley is of three.
func _bombard(amount: float) -> void:
	var player = game.player
	var target: Vector3 = player.global_position + Vector3(player.velocity.x, 0, player.velocity.z) * 0.6
	var mouth: Vector3 = global_position + Vector3(0, float(stats.get("altura", 1.8)), 0) - committed * 0.2
	for i in (3 if casts % 3 == 0 else 1):
		var spot: Vector3 = target + (committed * (i * 2.1) if i < 2 else -committed * 2.1)
		if i == 0 or game.layout.is_floor(game.layout.to_cell(spot)):
			Mortar.lob(game, mouth, spot, amount, 1.2 + 0.18 * i)
	game.sound.play_at("estouro", global_position, 0.5)

## The body thrown at the adventurer: what touches is the head, the jaws or the
## fangs, where the animation has them.
func _leap(most: float, player) -> void:
	var gap: Vector3 = player.global_position - global_position
	gap.y = 0
	leaping = true
	rush_time = LEAP
	rush_velocity = committed * clampf(gap.length() - 0.3, 1.0, most) / LEAP
	collision_mask = 1
	_arm_swing(BodySweep.of(self, func(_t: float) -> Array: return creature.strike_capsules()))
	game.sound.play_at("swing", global_position, 0.6)

## A guard's rush: `length` metres at `pace_now` m/s along the committed line.
## It hurts with the whole body; rolling through it is the way out.
func charge(length: float, pace_now: float) -> void:
	leaping = false
	rush_time = length / pace_now
	rush_velocity = committed * pace_now
	collision_mask = 1
	_arm_swing(BodySweep.of(self, func(_t: float) -> Array: return body_capsules(RUSH_SKIN)))
	Visuals.play(animator, "run", 1.8)

## The body of the monster as one capsule, a little thicker by `more`.
func body_capsules(more: float = 0.0) -> Array:
	var r: float = float(stats.get("radius", 0.4))
	var top: float = maxf(1.5 * float(stats.get("scale", 1.0)), r * 2.0 + 0.1)
	return [[global_position + Vector3(0, r, 0), global_position + Vector3(0, top - r, 0), r + more]]

## Free metres ahead, up to `most`: the rush (and its line on the floor) ends
## at the wall.
func _rush_room(most: float) -> float:
	var from: Vector3 = global_position + Vector3(0, 0.8, 0)
	var query := PhysicsRayQueryParameters3D.create(from, from + committed * most, 1)
	var wall: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return most if wall.is_empty() else maxf(0.6, from.distance_to(wall["position"]))

func _rush(delta: float) -> void:
	rush_time -= delta
	velocity = rush_velocity
	velocity.y = 0
	move_and_slide()
	if not leaping and _step_dust(delta):
		Vfx.dust(game, global_position, 1, 0.3, 1.3)
	if swing:
		swing.tick(delta)
	if blow.is_empty():
		collision_mask = 7
		return
	if is_on_wall() and not leaping:
		# Into the stone: a long moment to punish it.
		attacks_done += 1
		cancel_blow()
		collision_mask = 7
		stagger = 1.3
		cooldown = 1.6
		impulse = Vector3.ZERO
		game.camera_impact(0.2)
		game.sound.play_at("estouro", global_position, 0.7)
		Vfx.dust_ring(game, global_position, 1.2)
		if animator and animator.has_animation("hit"):
			animator.speed_scale = 1.0
			animator.play("hit", 0.05, 0.5)
		return
	if leaping and _touched:
		rush_velocity *= 0.8
	if rush_time <= 0:
		rush_time = 0
		leaping = false
		collision_mask = 7
		velocity *= 0.3
		_after = 0.0
		swing = null
		_end_step()

## True once every 0.07 s: puffs of dust under a running body.
var _step_fx: float = 0.0
func _step_dust(delta: float) -> bool:
	_step_fx -= delta
	if _step_fx > 0.0:
		return false
	_step_fx = 0.07
	return true

## Creatures are moved by code: how far the blow is, for CreatureVisual.
func _animate_creature(delta: float) -> void:
	var raise: float = clampf(1.0 - windup / maxf(0.1, _windup_full), 0.0, 1.0) if windup > 0 else 0.0
	var strike: float = 0.0
	if not blow.is_empty() and _action() == "golpe":
		var t: float = _after if _after >= 0.0 else -windup
		if t < 0.0:
			strike = smoothstep(-DART, 0.0, t)
		else:
			strike = 1.0 - smoothstep(HOLD, HOLD + 0.22, t)
	var leap: float = sin(PI * clampf(rush_time / LEAP, 0.0, 1.0)) if leaping else 0.0
	creature.animate(delta, clampf(Vector2(velocity.x, velocity.z).length() / maxf(speed, 0.1), 0.0, 1.0), raise * (1.0 - strike), leap, strike)

## The body gives to a blow in the direction it came from and swings back.
func _sway(delta: float) -> void:
	if int(get_meta("caido_ate", -1)) > Engine.get_physics_frames():
		_tilt = Vector2.ZERO  # lying on the floor (TechniqueMoves)
		_tilt_speed = Vector2.ZERO
		return
	if _tilt == Vector2.ZERO and _tilt_speed == Vector2.ZERO:
		return
	_tilt_speed += (-_tilt * 150.0 - _tilt_speed * 15.0) * delta
	_tilt += _tilt_speed * delta
	if _tilt.length() < 0.004 and _tilt_speed.length() < 0.05:
		_tilt = Vector2.ZERO
		_tilt_speed = Vector2.ZERO
	visual.rotation.x = _tilt.x
	visual.rotation.z = _tilt.y

func _push(direction: Vector3, force: float) -> void:
	var local: Vector3 = Basis(Vector3.UP, -visual.rotation.y) * Vector3(direction.x, 0, direction.z)
	if local.length() < 0.01:
		return
	local = local.normalized() * force
	_tilt_speed += Vector2(local.z, -local.x)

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
	flash()
	Vfx.number(game, self, amount, bool(hit.get("forte", false)))
	health -= amount
	# A blow answered by a perfect guard opens the monster, whoever it is.
	var parried: bool = _landing and hit.has("stagger") or hit.has("aparo")
	var weight: float = float(stats.get("knockback", 3.0)) / 3.0
	_push(direction, clampf(2.2 + float(hit.get("knockback", 3.0)) * 0.45, 2.5, 6.0) * clampf(sqrt(weight), 0.35, 1.3))
	# Guards never lose a blow to a common hit; the others are stunned and lose
	# it, then stay steady for a while.
	var steady: bool = not parried and (firm > 0.0 or _held or boss and not blow.is_empty())
	_held = false
	if parried:
		cancel_blow()
		stagger = maxf(0.9, float(hit.get("stagger", 0.0))) * (0.8 if boss else 1.0)
		guard_open = maxf(guard_open, stagger + 0.6)
		firm = stagger + float(stats.get("firmeza", 1.0))
	elif boss and not steady:
		stagger = 0.12 if hit.has("stagger") else 0.06
	elif not steady:
		stagger = float(hit.get("stagger", 0.25))
		firm = stagger + float(stats.get("firmeza", 1.0))
	if not steady:
		impulse = direction.normalized() * float(stats.get("knockback", 3.0)) * float(hit.get("knockback", 3.0)) / 3.0
		if animator and animator.has_animation("hit"):
			animator.speed_scale = 1.0
			animator.play("hit", 0.06, animator.get_animation("hit").length / clampf(stagger, 0.25, 1.1))
	if not boss and not steady:
		cancel_blow()
	aggro = true
	last_seen = game.player.global_position
	memory = 3.0
	if boss and not enraged and health > 0 and health < maximum_health * 0.5:
		enraged = true
		attacks_done = 0
		speed *= 1.2
		Visuals.tint(visual, Color(1.35, 0.75, 0.65))
		game.message("%s se enfurece!" % display_name(), 3)
		game.sound.play_at("rugido", global_position, 1.0)
		game.camera_impact(0.12)
	if health <= 0:
		if stats.get("remonta", false) and not hit.has("sela") and not hit.has("crush") and not hit.has("queda"):
			_fall_apart()
		else:
			_die()

## Part of a blow stops on the shield when it comes from where the shield is,
## unless the monster is striking, or the blow is heavy enough to knock it aside.
## "ponto" in the hit is where the weapon touched; without it, its direction.
func _shielded(amount: float, direction: Vector3, hit: Dictionary) -> float:
	var share: float = float(stats.get("escudo", 0.0))
	# Behind a shell a daze does not help: only its blow, its back or a crack.
	var shell: bool = stats.get("casca", false)
	_held = false
	if share <= 0.0 or guard_open > 0 or windup > 0 or not blow.is_empty() or not aggro or hit.has("eco") or (not shell and (attack_recovery > 0 or stagger > 0)):
		return amount
	var from: Vector3 = -direction
	if hit.has("ponto"):
		from = hit["ponto"] - global_position
	from.y = 0
	if from.length() < 0.05:
		from = -direction
	# A knight's shield is on the left arm: it covers a little more of that side.
	var front := Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	var cover: Vector3 = front if shell else front.rotated(Vector3.UP, SHIELD_SIDE)
	if from.length() < 0.01 or cover.dot(from.normalized()) < SHIELD_ARC:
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
	cancel_blow()
	stagger = 0
	bleed_time = 0
	burn_time = 0
	visual.rotation.x = 0
	visual.rotation.z = 0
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
static var _flash_material: ShaderMaterial
## Snaps the vertices like the PSX filter, or the flash and the body would not
## match and it would come out in patches.
const FLASH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform float snap_lines = 0.0;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (snap_lines > 0.0) {
		vec2 grid = vec2(snap_lines * VIEWPORT_SIZE.x / max(VIEWPORT_SIZE.y, 1.0), snap_lines) * 0.5;
		clip.xy = round(clip.xy / clip.w * grid) / grid * clip.w;
	}
	POSITION = clip;
}
void fragment() {
	ALBEDO = vec3(1.0, 0.95, 0.88);
	ALPHA = 0.34;
}
"""
static func flash_material() -> ShaderMaterial:
	if _flash_material == null:
		_flash_material = ShaderMaterial.new()
		_flash_material.shader = Shader.new()
		_flash_material.shader.code = FLASH_SHADER
	return _flash_material

func flash() -> void:
	if game.test_mode:
		return
	flash_material()
	_flash_material.set_shader_parameter("snap_lines", game.psx.lines() if game.psx.enabled else 0.0)
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		if not mesh.has_meta("efeito"):
			mesh.material_overlay = _flash_material
	get_tree().create_timer(0.05, true, false, true).timeout.connect(_unflash)

func _unflash() -> void:
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = null

## The ring of "onda"; furious guards send a second one.
func send_wave() -> void:
	if not alive:
		return
	EnemyShot.Wave.send(game, global_position + committed * float(stats.get("radius", 0.4)), float(stats.get("slam_damage", 28.0)) * 0.8 * damage_scale, _wave_color())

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
	cancel_blow()
	# A body stays where it fell, drawn even when it died far away (bleeding).
	_sleep(false)
	visible = true
	_tilt = Vector2.ZERO
	_tilt_speed = Vector2.ZERO
	visual.rotation.x = 0
	visual.rotation.z = 0
	collision_layer = 0
	collision_mask = 0
	health_label.visible = false
	visual.position = Vector3.ZERO
	if creature:
		creature.die()
		set_physics_process(true)
	elif animator and animator.current_animation != "die":
		Visuals.play(animator, "die")
	if boss:
		game.sound.play_at("rugido", global_position, 1.0)
	if stats.has("estouro"):
		Danger.place(game, global_position, float(stats["estouro_raio"]), 0.85, float(stats["estouro"]) * damage_scale, 0.0, true)
		game.sound.play_at("chiado", global_position, 0.7)
	Vfx.burst(game, "fumaca_morte", global_position + Vector3(0, 0.7, 0), float(stats.get("scale", 1.0)))
	game.enemy_defeated(self)
