extends CharacterBody3D
class_name DungeonPlayer

## A press made a little early is kept this long (blow, dodge, habilidade).
const INPUT_BUFFER: float = 0.30
## Recovery added per kg of the weapon (martelo 6,5 kg: +0,65 s): the body
## carries the weight, slow at first and free at the end.
const DELAY_PER_KG: float = 0.1
## Shares of the recovery after which something else may cut it: the dodge and
## the guard, a habilidade, and the next blow of the sequence (light, heavy).
## Only the finisher's recovery carries the weight (see Techniques.step).
const DODGE_AFTER: float = 0.22
const TECHNIQUE_AFTER: float = 0.30
const LINK_AFTER := Vector2(0.65, 0.80)
## Share of the preparation in which a dodge still calls the blow off.
const FEINT: float = 0.40
## Pause after a blow in which the sequence still goes on.
const COMBO_MEMORY: float = 0.45
## How much the aim may still turn while the blow is prepared (degrees; light, heavy).
const AIM_TURN := Vector2(80.0, 28.0)
## The aim leans this much (degrees) to a monster this close to its line.
const ASSIST: float = 7.0
const ASSIST_CONE: float = 14.0
## Weights (kg) that feel light and heavy.
const LIGHT: float = 1.0
const HEAVY: float = 6.5
## The roll: seconds, metres and the part in which nothing hits.
const DODGE_TIME: float = 0.34
const DODGE_DISTANCE: float = 2.4
const DODGE_SAFE: float = 0.27
## A guard raised this long before the blow parries it.
const PARRY_TIME: float = 0.15
## Raising the guard again sooner than this does not parry (no tapping).
const PARRY_REST: float = 0.40
const PARRY_BREATH: float = 15.0
## Health lost per second while bleeding and while starving.
const BLEED_PER_SECOND: float = 0.5
const STARVE_PER_SECOND: float = 0.2
const BURN_PER_SECOND: float = 4.0
## At or below this much food the stamina recovers slowly.
const HUNGRY: float = 10.0
var game: DungeonGame
var visual: Node3D
var animator: AnimationPlayer
## Character model (assets/originais/<id>.glb) and where its hands and torso are.
const MODEL := "aventureiro_psx"
## Rigs with other bone names: [bone, rotation, offset] for each mount.
## Hands (17/10/2026): a natural grip in the closed fist; the handle runs along
## the axis the fingers wrap around, the head or edge (+X) toward the knuckles.
## The same values are GRIP in arte/fontes/personagem_psx/personagens.gd.
## The spine: from arte/fontes/personagem_psx/transferir_animacoes.gd (MOUNT lines).
const MOUNTS := {
	"hand-right": ["mixamorig_RightHand", Quaternion(0.63048505783081, 0.77200245857239, -0.05100067332387, 0.06244818121195), Vector3(-0.03210743889213, 0.06280439347029, 0.02609892003238)],
	"hand-left": ["mixamorig_LeftHand", Quaternion(0.67360925674438, 0.73670476675034, -0.0400165617466, 0.04376482963562), Vector3(-0.03327637538314, 0.06309830397367, -0.02205528132617)],
	"spine": ["mixamorig_Spine1", Quaternion(0.039866824, 0.705982, -0.03986682, 0.705982), Vector3(0.0030038357, -0.16223324, -0.025849571)],
}
var weapon_mount: Node3D
var left_mount: Node3D
## Worn armor rides on the spine bone.
var armor_mount: Node3D
var worn_model: Node3D
var _worn_id: String = ""
var held_weapon: Node3D
## The one in the left hand, for weapons held in pairs ("duplas").
var second_weapon: Node3D
## Pose, string and arrow while a bow is in hand (systems/archer.gd).
var archer: Archer
## Item whose model is in the hand now (refresh_weapon rebuilds only when it changes).
var _held_id: String = ""
var facing: Vector3 = Vector3(0,0,-1)
var health: float = 100.0
var stamina: float = 100.0
## Set from the adventurer's attributes (CharacterSheet).
var max_health: float = 100.0
var max_stamina: float = 100.0
var food: float = 85.0
var bleeding: bool = false
## On fire: seconds left. Water puts it out.
var burning: float = 0.0
var _burn_fx: float = 0.0
## Seconds the body is still in the blow (preparation, cut and recovery).
var attack_timer: float = 0.0
## Seconds to the moment the blow lands.
var attack_wait: float = 0.0
## The blow under way: its hitbox follows the blade (see Swing).
var swing: Swing
## Seconds to the next puff of dust during a run ("corre").
var _run_fx: float = 0.0
var attack_weapon: Dictionary = {}
## Item held when the blow started ("" = fists): the hitbox follows its model.
var attack_item: String = ""
var attack_facing: Vector3 = Vector3.FORWARD
var attack_serial: int = 0
var resolved_serial: int = -1
## Presses waiting for their moment, in seconds left.
var attack_buffer: float = 0.0
var dodge_buffer: float = 0.0
var technique_buffer: float = 0.0
var technique_slot: int = -1
## The attack button is down: the sequence goes on by itself.
var attack_held: bool = false
## Seconds until a new sequence may start.
var cooldown: float = 0.0
## The sequence (stats of each step, from Combo.steps), the step under way (-1 = none) and the seconds
## left to go on from it.
var combo_steps: Array = []
var combo_step: int = -1
var combo_left: float = 0.0
## Seconds to the point where the next step, or a habilidade, may cut in.
var link_in: float = 0.0
var technique_in: float = 0.0
## Numbers of the habilidade under way ({} = normal blows).
var _technique: Dictionary = {}
## The blow under way: seconds since it began, whole recovery, whether the edge
## already cut and the recovery began.
var blow_clock: float = 0.0
var blow_recovery: float = 0.0
var _cut_begun: bool = false
var _recovering: bool = false
## Aim still open while preparing, and how much it may still turn (radians).
var _steering: bool = false
var _turn_left: float = 0.0
## Step of the blow: metres (back when negative) and the stretch of its clock
## it takes.
var _lunge: float = 0.0
var _lunge_span := Vector2.ZERO
## Seconds since the roll in which the next blow comes out of it.
var _after_roll: float = 0.0
var dodge_timer: float = 0.0
## Seconds until the dodge is free again after a blow.
var dodge_lock: float = 0.0
var dodge_direction: Vector3
## Seconds left in which the guard parries; the press waiting for the guard to
## be up; seconds since the guard was last raised.
var parry_left: float = 0.0
var _guard_press: float = 0.0
var _guard_rest: float = 9.0
var _aim_was: bool = false
## Heading of the body, without the turn of a spinning blow.
var _yaw: float = 0.0
var _yaw_shown: float = 0.0
var _spin: float = 0.0
var invulnerable: float = 0.0
var walking: bool = false
var sprinting: bool = false
## Out of breath: no running again until WIND_BACK. Without this gap the hero
## swaps run and walk at every step of the clock and the legs freeze.
var winded: bool = false
const WIND_OUT: float = 4.0
const WIND_BACK: float = 25.0
var aiming: bool = false
## Crouched and quiet (C): slower, harder to notice.
var sneaking: bool = false
var hurt_timer: float = 0.0
var impulse: Vector3 = Vector3.ZERO
## Caught by a web or a claw: seconds left and the share of the pace it takes.
var held_time: float = 0.0
var held_share: float = 0.0
var motion_velocity: Vector3 = Vector3.ZERO
var step_time: float = 0.0
var test_direction: Vector2 = Vector2.ZERO
## Tests and bots aim here instead of at the cursor.
var test_aim: Vector3 = Vector3.ZERO

func _ready() -> void:
	collision_layer = 2
	# The floors are flat: no ground logic, which stopped the body dead when it
	# brushed a doorpost and the floor at once. It slides along anything.
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	axis_lock_linear_y = true
	collision_mask = 1 | 4
	var collision = CollisionShape3D.new()
	var capsule = CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.4
	collision.shape = capsule
	collision.position.y = 0.72
	add_child(collision)
	visual = Visuals.model(MODEL,1.0)
	add_child(visual)
	animator = Visuals.animation(visual)
	var skel = Visuals.skeleton(visual)
	if skel:
		weapon_mount = mount(skel,"hand-right")
		left_mount = mount(skel,"hand-left")
		armor_mount = mount(skel,"spine")
		MirrorAnim.add(animator,skel)
	var listener = AudioListener3D.new()
	add_child(listener)
	listener.make_current()
	refresh_weapon()

## Suffix of the standing and moving animations for the way the weapon in hand
## is carried (data "porte": duas, haste, besta, arco; empty hands: livre).
func carry_suffix() -> String:
	var id: String = game.inventory.equipped if game else ""
	if id == "":
		return "_livre"
	var way: String = str(Items.info(id).get("porte",""))
	return "_" + way if way != "" else ""

## Animation for moving or standing still, in the variant for the way the weapon
## is carried when the rig has it. Optional animations made for the rig
## (furtivo, furtivo_andar, bloqueio) replace the stand-ins when they exist.
func locomotion(moving: float) -> Array:
	var pose: Array = _locomotion(moving)
	var carried: String = str(pose[0]) + carry_suffix()
	if animator != null and animator.has_animation(carried):
		pose[0] = carried
	return pose

func _locomotion(moving: float) -> Array:
	var has = func(n: String) -> bool: return animator != null and animator.has_animation(n)
	if moving > 0.3:
		if sneaking and not sprinting and has.call("furtivo_andar"):
			return ["furtivo_andar",true,clampf(moving/2.0,0.45,1.25)]
		return ["run" if sprinting else "walk",true,clampf(moving/(5.7 if sprinting else 3.5),0.45,1.25)]
	if aiming and can_block() and has.call("bloqueio"):
		return ["bloqueio",true,1.0]
	if sneaking and has.call("furtivo"):
		return ["furtivo",true,1.0]
	return ["guard" if aiming or sneaking else "idle",true,1.0]

## Attachment that follows a bone of the original rig, or the matching bone of
## another rig with the correction from MOUNTS.
static func mount(skel: Skeleton3D, bone: String) -> Node3D:
	var attach := BoneAttachment3D.new()
	skel.add_child(attach)
	if skel.find_bone(bone) >= 0 or not MOUNTS.has(bone):
		attach.bone_name = bone
		return attach
	var entry: Array = MOUNTS[bone]
	attach.bone_name = entry[0]
	var grip := Node3D.new()
	grip.name = "ponto_" + bone
	grip.transform = Transform3D(Basis(entry[1]), entry[2])
	attach.add_child(grip)
	return grip

## Puts the equipped weapon's model in the hand. Called on every change of the
## backpack; the model is rebuilt only when the weapon itself changes (eating or
## shooting an arrow keeps the one in hand).
func refresh_weapon() -> void:
	refresh_armor()
	if weapon_mount == null:
		return
	var id: String = game.inventory.equipped
	if id == _held_id and (id == "" or is_instance_valid(held_weapon)):
		return
	_held_id = id
	for hand in [weapon_mount,left_mount]:
		for child in hand.get_children():
			child.queue_free()
	held_weapon = null
	second_weapon = null
	if is_instance_valid(archer):
		archer.queue_free()
	archer = null
	if id == "":
		return
	var data: Dictionary = Items.info(id)
	var weapon = Visuals.item_model(id)
	held_weapon = weapon
	# "mao": "esquerda" holds the weapon in the left hand (bows).
	(left_mount if str(data.get("mao","direita")) == "esquerda" else weapon_mount).add_child(weapon)
	weapon.position = Vector3(0,0.035,0)
	weapon.rotation_degrees = rest_rotation(data)
	weapon.scale = hand_scale(id,data)
	if data.get("duplas",false):
		second_weapon = Visuals.item_model(id)
		left_mount.add_child(second_weapon)
		second_weapon.transform = weapon.transform
	if str(data.get("porte","")) == "arco":
		archer = Archer.make(self,weapon)
		Visuals.skeleton(visual).add_child(archer)

## Shows the worn armor on the torso. Data "corpo": {"pos":[x,y,z], "escala":[x,y,z]}
## places it relative to the spine bone (models made for the rig use the defaults).
func refresh_armor() -> void:
	if armor_mount == null:
		return
	var id: String = game.inventory.armor
	if id == _worn_id and (id == "" or is_instance_valid(worn_model)):
		return
	if is_instance_valid(worn_model):
		worn_model.queue_free()
	worn_model = null
	_worn_id = id
	if id == "":
		return
	var data: Dictionary = Items.info(id)
	var place: Dictionary = data.get("corpo",{})
	worn_model = Visuals.item_model(id)
	armor_mount.add_child(worn_model)
	var pos: Array = place.get("pos",[0,0,0])
	var size: Array = place.get("escala",[1,1,1])
	worn_model.position = Vector3(pos[0],pos[1],pos[2])
	worn_model.scale = Vector3(size[0],size[1],size[2])

## Angle of the weapon in the fist: data "rotacao_mao", else the natural grip
## (the handle straight through the fist).
func rest_rotation(data: Dictionary) -> Vector3:
	if data.has("rotacao_mao"):
		var r: Array = data["rotacao_mao"]
		return Vector3(r[0],r[1],r[2])
	return Vector3.ZERO

## "escala_mao" stretches the old short spear model; models made for the item use 1.
func hand_scale(id: String, data: Dictionary) -> Vector3:
	if data.has("escala_modelo") and Visuals.has_custom_model(id):
		return Vector3.ONE * float(data["escala_modelo"])
	if data.has("escala_mao") and not Visuals.has_custom_model(id) and not data.has("blocks"):
		var s: Array = data["escala_mao"]
		return Vector3(s[0],s[1],s[2])
	return Vector3.ONE

## How much the pole follows the line of the blow (0: as the hand holds it).
var _aim: float = 0.0
const AIM_IN := 0.07
const AIM_OUT := 0.20

func _process(delta: float) -> void:
	if not is_instance_valid(held_weapon):
		return
	var data: Dictionary = Items.info(game.inventory.equipped)
	if not data.get("alinhar_ao_golpe",false):
		return
	var size: Vector3 = hand_scale(game.inventory.equipped,data)
	# Keep the pole aimed down the committed attack line until the cut is over,
	# coming from the hand and going back to it without a jump.
	var aiming: bool = attack_timer > 0 and bool(attack_weapon.get("alinhar_ao_golpe",false)) and (swing != null or attack_wait > 0)
	_aim = move_toward(_aim,1.0 if aiming else 0.0,delta/(AIM_IN if aiming else AIM_OUT))
	var rest: Vector3 = rest_rotation(data)
	if _aim > 0.0:
		aim_held(held_weapon,Visuals.skeleton(visual),data,swing.axis() if swing else attack_facing,size)
		var aimed: Quaternion = held_weapon.basis.get_rotation_quaternion()
		held_weapon.basis = Basis(Quaternion.from_euler(rest*(PI/180.0)).slerp(aimed,smoothstep(0.0,1.0,_aim)))*Basis.from_scale(size)
	else:
		held_weapon.rotation_degrees = rest
		held_weapon.scale = size

## Points a held weapon along `axis` (its +Y), the head or edge (+X) level, from
## the hand bone's current pose (the bone attachment only follows at the end of
## the frame, so its transform may still be the last one).
static func aim_held(weapon: Node3D, skel: Skeleton3D, data: Dictionary, axis: Vector3, size: Vector3) -> void:
	if weapon == null or skel == null:
		return
	var entry: Array = MOUNTS["hand-left" if str(data.get("mao","direita")) == "esquerda" else "hand-right"]
	var bone: int = skel.find_bone(entry[0])
	if bone < 0:
		return
	var parent: Basis = (skel.global_transform*skel.get_bone_global_pose(bone)).basis.orthonormalized()*Basis(entry[1])
	var forward: Vector3 = axis.normalized()
	var side: Vector3 = Vector3.UP.cross(forward).normalized()
	weapon.basis = parent.inverse()*Basis(side,forward,side.cross(forward))*Basis.from_scale(size)

func aim_mouse() -> void:
	if test_aim != Vector3.ZERO:
		facing = test_aim.normalized()
		return
	if game.camera == null:
		return
	# Third person: blows and aim go where the camera looks.
	if game.third_person():
		facing = game.camera_rig.forward()
		return
	if game.gamepad.active:
		facing = game.gamepad.aim(facing)
		return
	var mouse = get_viewport().get_mouse_position()
	var point = Plane(Vector3.UP,0.65).intersects_ray(game.camera.project_ray_origin(mouse),game.camera.project_ray_normal(mouse))
	if point != null:
		var target: Vector3 = point-global_position
		target.y = 0
		if target.length() > 0.25:
			facing = target.normalized()

# --- presses -------------------------------------------------------------------

## The attack button: the next blow, now or as soon as the body allows.
func request_attack() -> void:
	if health <= 0:
		return
	_clear_presses()
	attack_buffer = INPUT_BUFFER
	_use_presses()

func request_dodge() -> void:
	if health <= 0 or dodge():
		return
	_clear_presses()
	dodge_buffer = INPUT_BUFFER

func request_technique(slot: int) -> bool:
	if use_technique(slot):
		return true
	if health > 0 and game.techniques.at_slot(slot) != "" and not _free_for_technique():
		_clear_presses()
		technique_slot = slot
		technique_buffer = INPUT_BUFFER
	return false

func _clear_presses() -> void:
	attack_buffer = 0
	dodge_buffer = 0
	technique_buffer = 0

## Spends the press that waits, if its moment came. `late`: how long ago (within
## this tick) it came, so the rhythm is the same at any frame rate.
func _use_presses(late: float = 0.0) -> void:
	if health <= 0 or hurt_timer > 0:
		return
	if dodge_buffer > 0 and dodge():
		return
	if dodge_timer > 0:
		return
	if technique_buffer > 0 and _free_for_technique():
		technique_buffer = 0
		if use_technique(technique_slot):
			return
	# The other blows of a habilidade come by themselves.
	if auto_next():
		if _steering:
			aim_mouse()
		else:
			facing = attack_facing
		_start_blow(_technique,combo_step+1,late,_steering)
		return
	if attack_buffer <= 0 and not attack_held:
		return
	var next: int = _next_step()
	if next < 0:
		return
	attack_buffer = 0
	aim_mouse()
	if not _start_blow(game.sheet.weapon_stats(game.inventory.equipped),next,late,true):
		attack_held = false

## The step a press now would start; -1 when the body is not free for it.
func _next_step() -> int:
	if cooldown <= 0:
		return combo_step+1 if combo_left > 0 and _goes_on() else 0
	return combo_step+1 if link_open() else -1

func _goes_on() -> bool:
	return _technique.is_empty() and combo_step >= 0 and combo_step+1 < combo_steps.size() and attack_item == game.inventory.equipped

## The recovery reached the point where the next step comes in.
func link_open() -> bool:
	return _goes_on() and combo_left > 0 and link_in <= 0 and cooldown > 0

## A habilidade with blows still to come, ready for the next.
func auto_next(now: bool = false) -> bool:
	return not _technique.is_empty() and combo_step >= 0 and combo_step+1 < combo_steps.size() and (now or link_in <= 0) and hurt_timer <= 0 and dodge_timer <= 0 and health > 0

## The next blow of a habilidade without waiting for its moment (main.resolve_player_attack).
func next_step_now() -> bool:
	return _start_blow(_technique,combo_step+1)

func _free_for_technique() -> bool:
	return health > 0 and hurt_timer <= 0 and dodge_timer <= 0 and (cooldown <= 0 or technique_in <= 0)

## For the HUD: {"step", "count", "open"} while a sequence is alive, else {}.
func combo_state() -> Dictionary:
	if combo_step < 0 or combo_left <= 0 or combo_steps.size() < 2:
		return {}
	return {"step": combo_step, "count": combo_steps.size(), "open": link_open() or cooldown <= 0 and _goes_on()}

# --- the blow ------------------------------------------------------------------

## Stages of a blow: preparation, cut (the edge is live) and recovery.
enum Blow {NONE, PREP, CUT, RECOVER}

func blow_phase() -> Blow:
	if attack_timer <= 0:
		return Blow.NONE
	if swing != null and not swing.over():
		if swing.active():
			return Blow.CUT
		return Blow.PREP if swing.elapsed < swing.span.x else Blow.RECOVER
	return Blow.PREP if attack_wait > 0 and resolved_serial != attack_serial else Blow.RECOVER

## 0..1 of the recovery already gone.
func recovered() -> float:
	return clampf(1.0-attack_timer/maxf(0.01,blow_recovery),0.0,1.0) if attack_timer > 0 else 1.0

## 0 for a dagger, 1 for a great hammer.
static func heaviness(weapon: Dictionary) -> float:
	return clampf((float(weapon.get("peso",weapon.get("weight",0.0)))-LIGHT)/(HEAVY-LIGHT),0.0,1.0)

func finishing() -> bool:
	return combo_steps.size() > 1 and combo_step == combo_steps.size()-1

## Plays a one-shot action (blow, dodge, hit) so that it lasts `duration`
## seconds. The walk leaves its own pace in speed_scale (slower while speeding
## up or carrying weight), which would stretch the action: it goes back to 1.
func animate_action(anim_name: String, duration: float) -> void:
	if animator and animator.has_animation(anim_name):
		animator.speed_scale = 1.0
		animator.play(anim_name,0.07,animator.get_animation(anim_name).length/duration)

func _physics_process(delta: float) -> void:
	if health <= 0:
		return
	# How long ago, within this tick, the next blow became possible.
	var late: float = 0.0
	if cooldown > 0 and cooldown <= delta:
		late = delta-cooldown
	elif link_in > 0 and link_in <= delta:
		late = delta-link_in
	cooldown = maxf(0,cooldown-delta)
	link_in -= delta
	technique_in -= delta
	combo_left = maxf(0,combo_left-delta)
	game.techniques.tick(delta)
	invulnerable = maxf(0,invulnerable-delta)
	dodge_lock = maxf(0,dodge_lock-delta)
	attack_timer = maxf(0,attack_timer-delta)
	hurt_timer = maxf(0,hurt_timer-delta)
	held_time = maxf(0,held_time-delta)
	parry_left = maxf(0,parry_left-delta)
	_after_roll = maxf(0,_after_roll-delta)
	_tick_blow(delta)
	_tick_presses(delta,late)
	var input_axis = Input.get_vector("left","right","up","down")
	if game.ui and game.ui.typing():
		input_axis = Vector2.ZERO
	if test_direction != Vector2.ZERO:
		input_axis = test_direction
	# Isometric: screen-aligned; third person: relative to where the camera looks.
	var direction: Vector3 = game.camera_rig.move_direction(input_axis) if game.camera_rig else Vector3(input_axis.x+input_axis.y,0,input_axis.y-input_axis.x).normalized()
	aiming = Input.is_action_pressed("aim") and hurt_timer <= 0
	_tick_guard(delta)
	walking = direction.length_squared() > 0.01
	# Late in the recovery the body is free enough to turn and to break into a run.
	var phase: Blow = blow_phase()
	var loose: bool = phase == Blow.NONE or phase == Blow.RECOVER and recovered() > 0.6 and attack_buffer <= 0 and not attack_held
	if loose and dodge_timer <= 0:
		if aiming:
			aim_mouse()
		elif walking:
			facing = direction
	if stamina <= WIND_OUT:
		winded = true
	elif stamina >= minf(WIND_BACK, max_stamina * 0.5):
		winded = false
	sprinting = walking and (Input.is_action_pressed("sprint") or game.gamepad.running) and not aiming and not winded and loose and hurt_timer <= 0 and dodge_timer <= 0
	if sprinting:
		sneaking = false
		attack_timer = 0
	var armor: String = game.inventory.armor
	var speed: float = 3.5
	if sprinting:
		speed = 5.7
		stamina = maxf(0,stamina-game.sheet.stamina_rule("corrida",8.0)*delta*game.sheet.sprint_cost_mult())
	elif (attack_timer <= 0 or phase == Blow.RECOVER and recovered() > 0.5) and dodge_timer <= 0 and hurt_timer <= 0:
		stamina = minf(max_stamina,stamina+stamina_regen(food <= HUNGRY)*delta)
	if sneaking:
		speed *= 0.55
	speed *= 1.0 - game.sheet.armor_speed_penalty(armor)
	if aiming:
		speed *= 0.75 if direction.dot(facing) >= 0 else 0.55
	speed *= game.sheet.speed_mult()*(1.0+game.relics.sum("velocidade"))*game.gamepad.pace()
	var ground: String = game.layout.liquid_at(global_position)
	if not game.relics.on("lodo"):
		speed *= Liquids.slow(ground)
	if game.inventory.weight() > game.inventory.comfort:
		speed *= lerpf(1.0,0.72,(game.inventory.weight()-game.inventory.comfort)/(game.inventory.capacity-game.inventory.comfort))
	if held_time > 0:
		speed *= 1.0-held_share
	speed *= _blow_pace()
	if hurt_timer > 0:
		speed *= 0.20
	var horizontal = motion_velocity
	# Turning back is as quick as stopping: no skating.
	var grip: float = 26.0 if not walking or horizontal.dot(direction) < 0 else 20.0
	horizontal = horizontal.move_toward(direction*speed,grip*delta)
	var stride := Vector3.ZERO
	var glide := Vector3.ZERO
	if dodge_timer > 0:
		# Quick out, easing into a walk.
		var was: float = 1.0-dodge_timer/DODGE_TIME
		dodge_timer = maxf(0,dodge_timer-delta)
		var now: float = 1.0-dodge_timer/DODGE_TIME
		horizontal = dodge_direction*DODGE_DISTANCE*((1.45*now-0.45*now*now)-(1.45*was-0.45*was*was))/delta
		if dodge_timer <= 0:
			_after_roll = 0.25
			glide = dodge_direction*3.5
	else:
		stride = _stride(delta,direction)
	motion_velocity = horizontal if glide == Vector3.ZERO else glide
	impulse = impulse.move_toward(Vector3.ZERO,12*delta)
	velocity = horizontal+stride+impulse
	velocity.y = 0
	move_and_slide()
	if sprinting and horizontal.length() > 3.0 and not game.is_safe():
		game.on_sprint(horizontal.length()*delta)
	_turn_body(delta,loose)
	# One-shot actions start only on entry; they are not restarted on every frame.
	if hurt_timer <= 0 and dodge_timer <= 0 and (attack_timer <= 0 or loose and walking):
		var pose: Array = locomotion(horizontal.length())
		Visuals.play(animator,pose[0],pose[2])
	step_time -= delta
	if horizontal.length() > 0.5 and dodge_timer <= 0 and step_time <= 0:
		game.sound.play_at("step",global_position,0.48 if sprinting else (0.1 if sneaking else 0.28))
		step_time = 0.25 if sprinting else 0.42
	food = maxf(0,food-delta*(0.07 if sprinting else 0.025)*game.sheet.hunger_mult()*(1.0-game.relics.sum("fome")))
	if ground == "agua" and burning > 0:
		burning = 0
		game.message("A água apaga o fogo.",1.5)
	if ground == "lava" and dodge_timer <= 0:
		catch_fire(1.5)
		health = maxf(0,health-delta*Liquids.LAVA_PER_SECOND)
	if burning > 0:
		burning = maxf(0,burning-delta)
		health = maxf(0,health-delta*BURN_PER_SECOND)
		_burn_fx -= delta
		if _burn_fx <= 0:
			_burn_fx = 0.2
			Vfx.burst(game,"faisca",Vfx.body_point(self,0.9)+Vfx.jitter(0.25),0.8)
	if bleeding:
		health = maxf(0,health-delta*BLEED_PER_SECOND)
	if food <= 0:
		health = maxf(0,health-delta*STARVE_PER_SECOND)
	if health <= 0:
		die()

## Holds the adventurer: the pace drops by `share` until it wears off or a roll.
func hold(seconds: float, share: float, text: String) -> void:
	if health <= 0 or dodge_timer > 0:
		return
	if held_time <= 0:
		game.message(text+" Role para se soltar.",2)
	held_time = maxf(held_time,seconds)
	held_share = share

## Sets the adventurer on fire for `seconds`.
func catch_fire(seconds: float) -> void:
	if health <= 0 or invulnerable > 0 and dodge_timer > 0:
		return
	if burning <= 0:
		game.message("Você está em chamas!",1.5)
	burning = maxf(burning,seconds)

## Stamina recovered per second while resting from blows, fed or hungry, with
## this adventurer's Destreza and the armor worn (the HUD texts show it too).
func stamina_regen(hungry: bool) -> float:
	var base: float = game.sheet.stamina_rule("recuperacao_com_fome",7.8) if hungry else game.sheet.stamina_rule("recuperacao",20.8)
	return base*(1.0+game.relics.sum("folego_rec"))*game.sheet.stamina_regen_mult()*(1.0-game.sheet.armor_regen_penalty(game.inventory.armor))

## One blow from the first step: with the weapon in hand, or a habilidade when
## `stats` is given (Techniques.stats). Keeps the current facing. The player's
## presses go through request_attack, which also goes on with the sequence.
func attack(stats: Dictionary = {}) -> bool:
	if cooldown > 0 or dodge_timer > 0 or hurt_timer > 0 or health <= 0:
		return false
	return _start_blow(stats if not stats.is_empty() else game.sheet.weapon_stats(game.inventory.equipped),0,0.0,false,not stats.is_empty())

## Starts step `index` of a sequence. `late`: seconds of it already gone;
## `steering`: the aim may still turn while preparing (a press of the player).
func _start_blow(weapon: Dictionary, index: int, late: float = 0.0, steering: bool = false, technique: bool = false) -> bool:
	technique = technique or index > 0 and not _technique.is_empty()
	var steps: Array = Combo.steps(weapon,animator,technique)
	index = mini(index,steps.size()-1)
	var step: Dictionary = steps[index]
	# Each normal blow costs its breath; a habilidade is paid whole when it starts.
	var cost: float = float(weapon.get("cost",10.0)) if index == 0 or not technique else 0.0
	var ammo: String = game.ammo_for(weapon)
	if ammo != "" and game.inventory.count(ammo) <= 0:
		game.message("Acabaram as %ss." % str(Items.info(ammo).get("name",ammo)).to_lower())
		return false
	if stamina < cost:
		game.message("Sem fôlego.")
		return false
	stamina -= cost
	var chained: bool = index > 0
	var shooting: bool = str(weapon.get("style","slash")) == "shoot"
	if swing != null:
		swing.cancel()
		swing = null
	combo_steps = steps
	combo_step = index
	_technique = weapon if technique else {}
	attack_weapon = step
	attack_item = game.inventory.equipped
	attack_facing = _assisted(facing) if steering else facing
	attack_serial += 1
	_steering = steering
	var heavy: float = heaviness(weapon)
	_turn_left = deg_to_rad(lerpf(AIM_TURN.x,AIM_TURN.y,heavy))
	# Out of a run the blow comes with the run; out of a roll it comes sooner.
	_lunge = float(step.get("passo",0.0))
	var running: bool = sprinting and not chained and not technique and not shooting
	if running:
		_lunge += 0.9
	elif _after_roll > 0 and not chained and not technique and not shooting:
		_lunge += 0.3
		step["windup"] = float(step["windup"])*0.85
		step["cooldown"] = float(step["cooldown"])-float(step["windup"])*0.15/0.85
	_after_roll = 0
	var windup: float = float(step["windup"])
	blow_recovery = recovery_of(step)
	attack_wait = windup
	attack_timer = windup+blow_recovery
	cooldown = attack_timer
	combo_left = attack_timer+COMBO_MEMORY
	blow_clock = 0
	_cut_begun = false
	_recovering = false
	# The animation is timed so its blow lands when the preparation ends. A step
	# that repeats the animation before it starts with the weapon already raised.
	var anim: String = step["animacao"]
	var impact: float = clampf(Animacoes.impact(MODEL,anim,float(weapon.get("impacto",0.39))),0.1,0.9)
	var entry: float = minf(float(step.get("entrada",0.0)),impact*0.5)
	var length: float = windup/(impact-entry)
	_play_blow(anim,length,entry,chained)
	# The step goes with the weapon; a run ("corre") lasts the whole animation.
	_run_fx = 0.0
	if step.get("corre",false):
		_lunge_span = Vector2(0.0,maxf(windup+0.05,length*0.9))
	elif _lunge < 0.0:
		# Leaving: the blade cuts first, the hop back goes with it.
		_lunge_span = Vector2(windup*0.9,windup+0.30)
	else:
		_lunge_span = Vector2(0.0 if running else windup*0.35,windup+0.05)
	Vfx.cut_trail(Color(1.0,0.86,0.58) if finishing() else Color(0.95,0.93,0.86))
	var cut_end: float = windup
	if not shooting:
		swing = Combat.begin(game,anim,length)
		swing.elapsed = entry*length
		cut_end = swing.span.y-swing.elapsed
		_watch(swing)
	_moves("begin",[self,step,length])
	dodge_lock = maxf(cut_end,windup+blow_recovery*DODGE_AFTER)
	technique_in = maxf(cut_end,windup+blow_recovery*(TECHNIQUE_AFTER if not technique else LINK_AFTER.y))
	link_in = maxf(cut_end,windup+blow_recovery*(1.0 if technique else lerpf(LINK_AFTER.x,LINK_AFTER.y,heavy)))
	if late > 0.0:
		late = minf(late,(swing.span.x-swing.elapsed if swing != null else windup)*0.9)
		attack_wait -= late
		attack_timer -= late
		cooldown -= late
		combo_left -= late
		dodge_lock -= late
		technique_in -= late
		link_in -= late
		blow_clock = late
		if swing != null:
			swing.elapsed += late
	return true

## Hooks of the habilidades' own moves (systems/technique_moves.gd: hop, grown
## weapon, counter), called only when the project has them.
static var _moves_script: Script = load(MOVES) if ResourceLoader.exists(MOVES) else null
const MOVES := "res://scripts/systems/technique_moves.gd"

static func _moves(hook: String, args: Array) -> Variant:
	return _moves_script.callv(hook,args) if _moves_script != null else null

## Recovery of a blow: the rest of its cycle and the weight of the weapon.
static func recovery_of(weapon: Dictionary) -> float:
	var windup: float = float(weapon.get("windup",0.22))
	# A long wind-up (heavy techniques) keeps a moment after the blow.
	return maxf(float(weapon.get("cooldown",0.62)),windup+0.15)-windup+weight_delay(weapon)

## Adds the feel of the hit to the hitbox of the blow.
func _watch(blow: Swing) -> void:
	var land: Callable = blow.on_touch
	blow.on_touch = func(target, point: Vector3, direction: Vector3):
		if land.is_valid():
			land.call(target,point,direction)
		_on_landed(target,point,direction)

func _on_landed(target, point: Vector3, direction: Vector3) -> void:
	game.sound.play_material(target,point,heaviness(attack_weapon))
	if game.camera_rig:
		game.camera_rig.push(direction,lerpf(0.05,0.13,heaviness(attack_weapon))*(1.3 if finishing() else 1.0))

## Plays the animation of a blow from `entry` (a fraction of it) so that the
## whole would last `length` seconds. A chained step blends from the pose the
## body is in, even into the same animation (through a twin of it).
func _play_blow(anim_name: String, length: float, entry: float, chained: bool) -> void:
	if animator == null or not animator.has_animation(anim_name):
		return
	var anim: Animation = animator.get_animation(anim_name)
	var id: String = anim_name
	if chained and animator.current_animation == anim_name:
		id = anim_name+TWIN
		if not animator.has_animation(id):
			animator.get_animation_library("").add_animation(id,anim)
	animator.speed_scale = 1.0
	animator.play(id,0.09 if chained else 0.07,anim.length/length)
	animator.seek(entry*anim.length)

const TWIN := "_outra_vez"

## One tick of the blow: aim, cut and recovery.
func _tick_blow(delta: float) -> void:
	blow_clock += delta
	if _steering and swing != null and blow_phase() == Blow.PREP:
		_steer(delta)
	if attack_wait > 0:
		attack_wait -= delta
		if attack_wait <= 0 and str(attack_weapon.get("style","slash")) == "shoot":
			game.resolve_player_attack()
	if swing != null:
		if not _cut_begun and swing.elapsed+delta >= swing.span.x:
			_cut_begun = true
			game.sound.play_swing(attack_weapon,global_position,finishing())
		swing.tick(delta)
		# What the blade touched may have answered: the swing can be gone by now.
		if swing != null and swing.over():
			swing = null
	if not _recovering and attack_timer > 0 and blow_phase() == Blow.RECOVER:
		_recovering = true
		_stretch_recovery()

## The rest of the animation takes the rest of the recovery: a heavy weapon
## comes back slowly instead of standing still at the end.
func _stretch_recovery() -> void:
	if animator == null or not animator.is_playing() or attack_timer <= 0:
		return
	var left: float = (animator.current_animation_length-animator.current_animation_position)/maxf(0.01,animator.get_playing_speed())
	animator.speed_scale = clampf(left/(attack_timer*0.9),0.3,1.0)

## The aim follows the cursor while the weapon goes up, less the heavier it is.
func _steer(delta: float) -> void:
	aim_mouse()
	var want: Vector3 = _assisted(facing)
	var angle: float = Vector3(attack_facing.x,0,attack_facing.z).signed_angle_to(want,Vector3.UP)
	var rate: float = _turn_left/maxf(0.03,attack_wait)*1.6
	angle = clampf(angle,-minf(_turn_left,rate*delta),minf(_turn_left,rate*delta))
	_turn_left -= absf(angle)
	attack_facing = attack_facing.rotated(Vector3.UP,angle)
	swing.facing = attack_facing

## `aim` turned a few degrees to the monster closest to its line. Only the
## direction: what is hit is still what the blade touches.
func _assisted(aim: Vector3) -> Vector3:
	var flat := Vector3(aim.x,0,aim.z).normalized()
	if flat == Vector3.ZERO or str(attack_weapon.get("style","slash")) == "shoot":
		return aim
	var best: float = deg_to_rad(ASSIST_CONE)
	var turn: float = 0.0
	for enemy in game.enemies:
		if not is_instance_valid(enemy) or not enemy.alive or enemy.disguised or not enemy.visible:
			continue
		var to: Vector3 = enemy.global_position-global_position
		to.y = 0
		if to.length() > float(attack_weapon.get("range",1.5))+2.0 or to.length() < 0.1:
			continue
		var angle: float = flat.signed_angle_to(to.normalized(),Vector3.UP)
		if absf(angle) < best:
			best = absf(angle)
			turn = angle
	return flat.rotated(Vector3.UP,clampf(turn,-deg_to_rad(ASSIST),deg_to_rad(ASSIST)))

## The buffered presses, the held button and the guard's wish, once per tick.
func _tick_presses(delta: float, late: float) -> void:
	if attack_buffer > 0 or attack_held or dodge_buffer > 0 or technique_buffer > 0 or not _technique.is_empty():
		_use_presses(late)
	# A press made during the cut or the recovery waits for the seam, one
	# made in the roll for its end; any other press is forgotten soon.
	var seam: bool = dodge_timer > 0 or blow_phase() in [Blow.CUT,Blow.RECOVER] and _goes_on()
	if not seam:
		attack_buffer = maxf(0,attack_buffer-delta)
	if technique_in <= 0 or blow_phase() == Blow.PREP or attack_timer <= 0:
		technique_buffer = maxf(0,technique_buffer-delta)
	dodge_buffer = maxf(0,dodge_buffer-delta)

## The guard: it cuts the recovery short, and a fresh one parries for a moment.
func _tick_guard(delta: float) -> void:
	_guard_rest += delta
	_guard_press = maxf(0,_guard_press-delta)
	if aiming and not _aim_was:
		if _guard_rest >= PARRY_REST:
			_guard_press = INPUT_BUFFER
		_guard_rest = 0
	_aim_was = aiming
	if not aiming:
		return
	if blow_phase() == Blow.RECOVER and dodge_lock <= 0 and attack_buffer <= 0 and not attack_held and not auto_next(true) and _guards(game.inventory.equipped):
		attack_timer = 0
	if _guard_press > 0 and can_block():
		_guard_press = 0
		parry_left = PARRY_TIME

## Share of the walk left at each stage: the feet are planted for the cut and
## come back little by little, later with more weight.
func _blow_pace() -> float:
	var heavy: float = heaviness(attack_weapon)
	match blow_phase():
		Blow.PREP:
			return lerpf(0.55,0.30,heavy)
		Blow.CUT:
			return 0.12
		Blow.RECOVER:
			return lerpf(lerpf(0.42,0.22,heavy),1.0,pow(recovered(),1.6))
	return 1.0

## Velocity of the step of the blow in this tick.
func _stride(delta: float, direction: Vector3) -> Vector3:
	if _lunge == 0.0 or attack_timer <= 0 or blow_clock-delta >= _lunge_span.y:
		return Vector3.ZERO
	# Pulling back holds the feet.
	if _lunge > 0.0 and _technique.is_empty() and direction.dot(attack_facing) < -0.5:
		return Vector3.ZERO
	var share: float = smoothstep(_lunge_span.x,_lunge_span.y,blow_clock)-smoothstep(_lunge_span.x,_lunge_span.y,maxf(0,blow_clock-delta))
	var way: Vector3 = Vector3(attack_facing.x,0,attack_facing.z).normalized()*signf(_lunge)
	var far: float = minf(absf(_lunge)*share,room_ahead(way))
	if far <= 0.0 or game.layout.liquid_at(global_position+way*(far+0.35)) == "lava" and game.layout.liquid_at(global_position) != "lava":
		return Vector3.ZERO
	if absf(_lunge) > 1.0:
		_run_fx -= delta
		if _run_fx <= 0:
			_run_fx = 0.08
			Vfx.dust(game,global_position,1,0.15,0.8)
	return way*far/delta

## Metres free along `way` before standing at arm's length of a monster: the
## step of a blow stops there, it neither goes through nor pushes.
func room_ahead(way: Vector3) -> float:
	var room: float = INF
	var fist: bool = attack_item == "" or attack_weapon.get("punho",false)
	var keep: float = 0.12 if fist else clampf(float(attack_weapon.get("range",1.5))*0.3,0.25,0.7)
	for enemy in game.enemies:
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		var to: Vector3 = enemy.global_position-global_position
		to.y = 0
		var along: float = to.dot(way)
		if along <= 0 or along > 6.0:
			continue
		var body: float = 0.34+float(enemy.stats.get("radius",0.4))
		var side: float = to.length_squared()-along*along
		if side < body*body:
			room = minf(room,along-sqrt(body*body-side)-keep)
	return maxf(0.0,room)

## Turns the model: quick when a blow is prepared, already in place for the cut,
## unhurried when walking. A spinning blow adds its own turn.
func _turn_body(delta: float, loose: bool) -> void:
	if not is_equal_approx(visual.rotation.y,_yaw_shown):
		_yaw = visual.rotation.y
	var spin: float = swing.call("turn") if swing != null and swing.has_method("turn") else 0.0
	if spin == 0.0 and _spin != 0.0:
		_yaw = wrapf(_yaw+_spin,-PI,PI)
	_spin = spin
	var look: Vector3 = facing
	var rate: float = 14.0
	if dodge_timer > 0:
		look = dodge_direction
		rate = 24.0
	elif attack_timer > 0 and not (loose and walking):
		look = attack_facing
		rate = 45.0 if blow_phase() == Blow.CUT else 22.0
	_yaw = wrapf(lerp_angle(_yaw,atan2(look.x,look.z),1.0-exp(-delta*rate)),-PI,PI)
	visual.rotation.y = _yaw+spin
	_yaw_shown = visual.rotation.y

## Drops the blow and everything waiting on it.
func _drop_blow() -> void:
	if swing != null:
		swing.cancel()
	swing = null
	attack_timer = 0
	attack_wait = 0
	dodge_lock = 0
	link_in = 0
	technique_in = 0
	combo_step = -1
	combo_left = 0
	combo_steps = []
	_technique = {}
	_lunge = 0
	_steering = false
	attack_held = false
	parry_left = 0
	_guard_press = 0
	resolved_serial = attack_serial
	_clear_presses()

## Extra seconds before the next blow from the weapon's weight.
static func weight_delay(weapon: Dictionary) -> float:
	return maxf(0.0,float(weapon.get("weight",0.0)))*DELAY_PER_KG

## Uses the habilidade on bar slot `slot` (keys chosen by the player) toward the cursor
## (aim = false keeps the current facing; used by tests).
func use_technique(slot: int, aim: bool = true) -> bool:
	var book: TechniqueBook = game.techniques
	var form_id: String = book.at_slot(slot)
	if form_id == "":
		game.message(("Nada no botão %s. Monte as habilidades em %s." % [game.technique_key_name(slot),game.gamepad.label("back")] if game.gamepad.active else "Nada na tecla %s. T monta as habilidades." % game.technique_key_name(slot)),2)
		return false
	if health <= 0:
		return false
	var weapon: String = game.inventory.equipped
	var problem: String = Techniques.problem(game.sheet,book,form_id,weapon)
	if problem != "":
		game.message(problem,2.5)
		return false
	if book.remaining(form_id) > 0:
		game.message("%s recarrega em %s s." % [Techniques.form_name(form_id),UiStyle.fmt(book.remaining(form_id))],1.5)
		return false
	if not _free_for_technique():
		return false
	if aim:
		aim_mouse()
	var stats: Dictionary = Techniques.stats(game.sheet,form_id,book.objects(form_id),weapon)
	var refusal: Variant = _moves("refusal",[stats])
	if refusal is String and refusal != "":
		game.message(refusal,2)
		return false
	if not _start_blow(stats,0,0.0,aim,true):
		return false
	_clear_presses()
	book.start(form_id,float(stats.get("recarga",1.5)))
	game.on_technique_used(form_id)
	return true

## The animation made for the weapon when the rig has it; else the closest existing one.
func attack_animation(weapon: Dictionary) -> String:
	return attack_animation_for(weapon,animator)

static func attack_animation_for(weapon: Dictionary, anim_player: AnimationPlayer) -> String:
	var wanted: String = str(weapon.get("animacao",""))
	if wanted != "" and anim_player and anim_player.has_animation(wanted):
		return wanted
	match str(weapon.get("style","slash")):
		"thrust":
			return "stab"
		"shoot":
			return "guard"
	return "attack"

func dodge_cost() -> float:
	return game.sheet.dodge_cost()*(1.0-game.relics.sum("esquiva_custo"))

## The roll. It cuts the recovery of a blow early and calls off one that is just
## beginning, never the cut itself.
func dodge() -> bool:
	var cost: float = dodge_cost()
	if stamina < cost or dodge_timer > 0 or hurt_timer > 0 or health <= 0:
		return false
	var feint: bool = blow_phase() == Blow.PREP and attack_wait > float(attack_weapon.get("windup",0.22))*(1.0-FEINT)
	if not feint and (dodge_lock > 0 or attack_wait > 0):
		return false
	# A heavy weapon still weighs a little on the blow after the roll.
	cooldown = minf(cooldown,DODGE_TIME+maxf(0.0,weight_delay(attack_weapon)*0.5-0.12))
	var held: bool = attack_held
	_drop_blow()
	attack_held = held
	var input = Input.get_vector("left","right","up","down")
	if test_direction != Vector2.ZERO:
		input = test_direction
	var dir: Vector3 = game.camera_rig.move_direction(input) if game.camera_rig else Vector3(input.x+input.y,0,input.y-input.x).normalized()
	dodge_direction = dir if input.length()>0 else facing
	held_time = 0  # the roll tears the web and slips the claw
	stamina -= cost
	if not aiming:
		facing = dodge_direction
	dodge_timer = DODGE_TIME
	invulnerable = DODGE_SAFE+game.relics.sum("esquiva_tempo")
	animate_action("dodge",dodge_timer+0.04)
	game.sound.play_at("step",global_position,0.55)
	Vfx.dust(game,global_position-dodge_direction*0.2,2,0.2)
	return true

func toggle_sneak() -> void:
	if health <= 0:
		return
	sneaking = not sneaking
	game.message("Agachado." if sneaking else "De pé.", 2.5)

## The guard is up while aiming (right button) with a melee weapon or bare hands.
func can_block() -> bool:
	if not aiming or attack_timer > 0 or dodge_timer > 0 or hurt_timer > 0 or health <= 0:
		return false
	return _guards(game.inventory.equipped)

static func _guards(item: String) -> bool:
	return str(CharacterSheet.base_stats(item).get("style","slash")) != "shoot"

## How far monsters notice the adventurer, relative to their normal sight.
func detection_mult(enemy = null) -> float:
	var noise: float = game.sheet.armor_noise(game.inventory.armor)
	if sprinting:
		return 1.47*(1.0+noise)
	if not sneaking:
		return 1.0+noise*0.5-game.relics.sum("sombra")*0.6
	noise -= game.relics.sum("sombra")
	var m: float = game.sheet.sneak_detection_mult()*(1.0+noise)
	if enemy != null and enemy.visual != null:
		var forward := Vector3(sin(enemy.visual.rotation.y),0,cos(enemy.visual.rotation.y))
		var to_me: Vector3 = global_position-enemy.global_position
		to_me.y = 0
		# Outside the monster's 120° view cone: from behind it notices even later.
		if to_me.length() > 0.01 and forward.dot(to_me.normalized()) < 0.5:
			m *= 0.6
	return m

## The guard was raised just in time: nothing gets through, the breath comes
## back and the monster loses its footing. The next blow is free at once.
func _parry(amount: float, from: Vector3, attacker) -> void:
	parry_left = 0
	_moves("parried",[])
	stamina = minf(max_stamina,stamina+PARRY_BREATH)
	invulnerable = 0.30
	cooldown = 0
	var way: Vector3 = Vector3(from.x,0,from.z).normalized()
	impulse = way*0.5
	game.on_hit_taken(amount,0.0)
	game.sound.play_at("aparo",global_position,0.95)
	var spark: Vector3 = Vfx.body_point(self,1.2)-way*0.45
	Vfx.burst(game,"faisca",spark,1.5)
	Vfx.burst(game,"impacto",spark,0.9)
	Vfx.flash_light(game,spark,Color(1.0,0.86,0.55),2.2,3.5)
	game.camera_impact(0.07,way)
	game.message("Aparou!",0.9)
	if attacker == null:
		attacker = _who_struck(way)
	if attacker != null and is_instance_valid(attacker) and attacker.alive:
		# Off balance even if it was standing firm.
		attacker.firm = 0.0
		attacker.receive_damage(2.0,-way,{"stagger":1.3,"knockback":4.5,"eco":true})
		if attacker.alive and attacker.boss:
			attacker.stagger = maxf(attacker.stagger,0.6)

## The monster at arm's length behind a blow that came along `way`.
func _who_struck(way: Vector3):
	var best = null
	var near: float = INF
	for enemy in game.enemies:
		if not is_instance_valid(enemy) or not enemy.alive or enemy.down:
			continue
		var to: Vector3 = enemy.global_position-global_position
		to.y = 0
		var striking: bool = enemy.attack_recovery > 0 or enemy.rush_time > 0 or enemy.windup > 0 and enemy.windup < 0.2
		if striking and to.length() < near and to.length() < enemy.reach+1.5 and (to.length() < 0.2 or to.normalized().dot(-way) > 0.5):
			near = to.length()
			best = enemy
	return best

## blockable = false for blows that cannot be parried (a boss slam on the ground).
## attacker: who struck, when the caller knows (a perfect parry throws it off balance).
func receive_damage(amount: float, from: Vector3 = Vector3.ZERO, blockable: bool = true, attacker = null) -> void:
	if health <= 0:
		return
	if invulnerable > 0:
		# A blow that lands during the dodge window trains Acrobacia.
		if dodge_timer > 0 and amount > 0:
			game.on_dodged(amount)
		return
	var blocked: float = 0.0
	if blockable and from.length() > 0.01 and can_block():
		var toward: Vector3 = -from
		toward.y = 0
		if facing.dot(toward.normalized()) >= cos(deg_to_rad(70.0)):
			if parry_left > 0:
				_parry(amount,from,attacker)
				return
			var reduction: float = game.sheet.block_reduction(game.inventory.equipped)
			var cost: float = game.sheet.block_cost(amount*reduction)
			if stamina >= cost:
				stamina -= cost
				blocked = amount*reduction
			else:
				stamina = 0
				game.message("Guarda quebrada!",2)
	var rest: float = amount-blocked
	var absorbed: float = rest*game.sheet.armor_protection(game.inventory.armor)
	var taken: float = (rest-absorbed)*(1.0-game.relics.sum("defesa"))
	if taken >= health and game.spare_life():
		return
	game.on_hit_taken(blocked,absorbed)
	if blocked > 0:
		_moves("parried",[])
		# A parried blow: no wound, a short recoil.
		health = maxf(0,health-taken)
		invulnerable = 0.35
		impulse = from.normalized()*0.8
		game.sound.play_at("hit",global_position,0.55)
		# Sparks where the guard met the blow, between the adventurer and the attacker.
		Vfx.burst(game,"faisca",Vfx.body_point(self,1.15)-from.normalized()*0.35)
		game.camera_impact(0.05,from)
		if health <= 0:
			die()
		return
	amount = taken
	health = maxf(0,health-amount)
	invulnerable = 0.7
	hurt_timer = 0.23
	_drop_blow()
	cooldown = minf(cooldown,hurt_timer)
	impulse = from.normalized()*1.8
	animate_action("hit",hurt_timer)
	game.sound.play_at("hurt",global_position,0.8)
	Vfx.burst(game,"sangue",Vfx.body_point(self)+Vfx.jitter(0.1),0.85)
	game.camera_impact(0.10,from)
	game.hits_received += 1
	if game.hits_received%3==0:
		bleeding = true
		game.message("Você está sangrando. Use uma atadura.")
	game.flash_damage()
	if health <= 0:
		die()

func reset_transients() -> void:
	motion_velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	impulse = Vector3.ZERO
	held_time = 0
	_drop_blow()
	cooldown = 0
	dodge_timer = 0
	hurt_timer = 0
	invulnerable = 0
	_after_roll = 0

func die() -> void:
	health = 0
	_drop_blow()
	Visuals.play(animator,"die")
	game.end_run(false)
