extends RefCounted
class_name MonsterAnims
## The blows of the two legged monsters. The .glb files bring them ready (made by
## arte/fontes/forja/monstros_mixamo.py): "attack", "golpe_volta" (its way back),
## "golpe_esquerda" (the other hand or the shield), "pancada" (both arms from
## above) and, for who has them, "disparo" and "conjura".
## Built here, for the guards, the first three stooping ("_curvado"): they are so
## tall that the weapon would pass over the adventurer's head.

const FPS := 30.0
## The claw past the wrist and its thickness at scale 1, and the share of the
## animation when it cuts, before and after the impact.
const CLAW := 0.32
const CLAW_RADIUS := 0.14
const BEFORE := 0.14
const AFTER := 0.12
const LENGTH := 1.0
const BACKHAND := "golpe_volta"
const LEFT := "golpe_esquerda"
const LOW := "_curvado"
## What the body does for the actions that are no blow of its own.
const ACTIONS := {"onda": "pancada", "chuva": "conjura", "invocar": "conjura", "sumir": "conjura", "tiro": "disparo", "leque": "disparo"}
const TALL := 1.35

## Moment of the impact, as a fraction of the animation.
static func impact(model: String, anim: String) -> float:
	return Animacoes.impact(model, anim, 0.5)

static func prepare(player: AnimationPlayer, sk: Skeleton3D, size: float = 1.0) -> void:
	if size < TALL or player == null or not player.has_animation(LEFT) or player.has_animation("attack" + LOW):
		return
	var library: AnimationLibrary = player.get_animation_library(player.get_animation_library_list()[0])
	var keep: Array = save_pose(sk)
	var most: float = clampf(18.0 + (size - TALL) * 45.0, 18.0, 36.0)
	for name in ["attack", BACKHAND, LEFT]:
		library.add_animation(name + LOW, _build(sk, _prefix(player.get_animation(name)), func(t: float) -> Array: return _stooped(player, sk, name, t, most)))
	load_pose(sk, keep)

## The animation of an action, for who has it.
static func of_action(player: AnimationPlayer, action: String) -> String:
	var name: String = ACTIONS.get(action, "attack")
	if player != null and not player.has_animation(name):
		return "pancada" if name == "conjura" and action != "sumir" else "attack"
	return name

## The animation a monster really plays for a blow.
static func own(player: AnimationPlayer, name: String, size: float) -> String:
	return name + LOW if size >= TALL and player != null and player.has_animation(name + LOW) else name

static func _stooped(player: AnimationPlayer, sk: Skeleton3D, name: String, t: float, most: float) -> Array:
	Hitbox.pose_at(player, sk, name, t * player.get_animation(name).length)
	var share: float = smoothstep(0.28, 0.46, t) * (1.0 - smoothstep(0.66, 1.0, t)) - 0.25 * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.28, 0.40, t))
	_bend(sk, _axes(sk)[0], most * share)
	return save_pose(sk)

## Turns the trunk around `axis` (space of the skeleton) by `degrees`.
static func _bend(sk: Skeleton3D, axis: Vector3, degrees: float) -> void:
	var spine: int = sk.find_bone("mixamorig_Spine")
	if spine < 0:
		return
	var parent: Basis = sk.get_bone_global_pose(sk.get_bone_parent(spine)).basis.orthonormalized()
	var turn := Basis((parent.inverse() * axis).normalized(), deg_to_rad(degrees))
	sk.set_bone_pose_rotation(spine, (turn * Basis(sk.get_bone_pose_rotation(spine))).get_rotation_quaternion())

static func save_pose(sk: Skeleton3D) -> Array:
	var out: Array = []
	for b in sk.get_bone_count():
		out.append([sk.get_bone_pose_position(b), sk.get_bone_pose_rotation(b), sk.get_bone_pose_scale(b)])
	return out

static func load_pose(sk: Skeleton3D, pose: Array) -> void:
	for b in pose.size():
		sk.set_bone_pose_position(b, pose[b][0])
		sk.set_bone_pose_rotation(b, pose[b][1])
		sk.set_bone_pose_scale(b, pose[b][2])
	sk.force_update_all_bone_transforms()

## Path to the skeleton as the tracks of the model write it.
static func _prefix(source: Animation) -> String:
	for i in source.get_track_count():
		if source.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			return str(source.track_get_path(i).get_concatenated_names())
	return ""

static func _build(sk: Skeleton3D, prefix: String, pose: Callable) -> Animation:
	var out := Animation.new()
	out.length = LENGTH
	out.loop_mode = Animation.LOOP_NONE
	var hips: int = sk.find_bone("mixamorig_Hips")
	for b in sk.get_bone_count():
		out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(b, NodePath(prefix + ":" + sk.get_bone_name(b)))
	var place: int = out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(place, NodePath(prefix + ":mixamorig_Hips"))
	for i in int(LENGTH * FPS) + 1:
		var t: float = i / FPS
		var bones: Array = pose.call(t / LENGTH)
		for b in bones.size():
			out.rotation_track_insert_key(b, t, bones[b][1])
		out.position_track_insert_key(place, t, bones[hips][0])
	return out

## [side, up] of the body in the space of the skeleton, from its rest.
static func _axes(sk: Skeleton3D) -> Array:
	var side: Vector3 = sk.get_bone_global_rest(sk.find_bone("mixamorig_LeftHand")).origin - sk.get_bone_global_rest(sk.find_bone("mixamorig_RightHand")).origin
	var up: Vector3 = sk.get_bone_global_rest(sk.find_bone("mixamorig_Head")).origin - sk.get_bone_global_rest(sk.find_bone("mixamorig_Hips")).origin
	return [_nearest(side), _nearest(up)]

static func _nearest(v: Vector3) -> Vector3:
	var out := Vector3.ZERO
	out[v.abs().max_axis_index()] = signf(v[v.abs().max_axis_index()])
	return out

## Claws and fists as capsules at `t` seconds of `anim`, in the world: the right
## one, the left one or both ("direita", "esquerda", "duas").
static func hands(enemy, anim: String, t: float, which: String) -> Array:
	var sk: Skeleton3D = Visuals.skeleton(enemy.visual)
	# The skeleton in the space of the model, and the model turned to the line of the blow.
	var inside: Transform3D = enemy.visual.global_transform.affine_inverse() * sk.global_transform
	var place := Transform3D(Basis(Vector3.UP, atan2(enemy.committed.x, enemy.committed.z)) * Basis.from_scale(enemy.visual.scale), enemy.global_position + Vector3(0, enemy.visual.position.y, 0))
	var view: Transform3D = place * inside
	var keep: Array = save_pose(sk)
	Hitbox.pose_at(enemy.animator, sk, anim, t)
	var size: float = float(enemy.stats.get("scale", 1.0))
	var out: Array = []
	for side in (["Right", "Left"] if which == "duas" else ["Left" if which == "esquerda" else "Right"]):
		var fore: Vector3 = (view * sk.get_bone_global_pose(sk.find_bone("mixamorig_%sForeArm" % side))).origin
		var hand: Vector3 = (view * sk.get_bone_global_pose(sk.find_bone("mixamorig_%sHand" % side))).origin
		out.append([fore, hand + (hand - fore).normalized() * CLAW * size, CLAW_RADIUS * size])
	load_pose(sk, keep)
	return out
