extends RefCounted
class_name MonsterAnims
## More blows from the two each monster model has ("attack", the right claw
## coming down, and "pancada", both arms from above). Built once per model from
## its own poses when the first one appears; the .glb files are not touched:
##   golpe_volta     the way back of "attack": a rising backhand (armed hand)
##   golpe_esquerda  "attack" with the other hand (mirrored body)
## and, for the guards, the three of them stooping ("_curvado"): they are so tall
## that the weapon would pass over the adventurer's head.
## All of them land at half their length, like "attack".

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
const TALL := 1.35
## Backhand: [moment, moment of "attack" it shows, turn of the trunk in degrees].
const BACK_KEYS := [[0.0, 0.70, 0.0], [0.34, 0.60, 26.0], [0.40, 0.57, 18.0], [0.50, 0.485, -6.0], [0.60, 0.41, -24.0], [0.74, 0.38, -22.0], [1.0, 1.0, 0.0]]

## Moment of the impact, as a fraction of the animation.
static func impact(model: String, anim: String) -> float:
	return Animacoes.impact(model, anim, 0.5)

static func prepare(player: AnimationPlayer, sk: Skeleton3D, size: float = 1.0) -> void:
	_first(player, sk)
	if size < TALL or player == null or not player.has_animation(LEFT) or player.has_animation("attack" + LOW):
		return
	var library: AnimationLibrary = player.get_animation_library(player.get_animation_library_list()[0])
	var keep: Array = save_pose(sk)
	var most: float = clampf(18.0 + (size - TALL) * 45.0, 18.0, 36.0)
	for name in ["attack", BACKHAND, LEFT]:
		library.add_animation(name + LOW, _build(sk, _prefix(player.get_animation(name)), func(t: float) -> Array: return _stooped(player, sk, name, t, most)))
	load_pose(sk, keep)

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

static func _first(player: AnimationPlayer, sk: Skeleton3D) -> void:
	if player == null or sk == null or not player.has_animation("attack") or player.has_animation(BACKHAND):
		return
	if sk.find_bone("mixamorig_RightHand") < 0 or sk.find_bone("mixamorig_LeftHand") < 0:
		return
	var prefix: String = _prefix(player.get_animation("attack"))
	if prefix == "":
		return
	var library: AnimationLibrary = player.get_animation_library(player.get_animation_library_list()[0])
	var keep: Array = save_pose(sk)
	library.add_animation(BACKHAND, _build(sk, prefix, func(t: float) -> Array: return _backhand(player, sk, t)))
	library.add_animation(LEFT, _build(sk, prefix, func(t: float) -> Array: return _mirrored(player, sk, t)))
	load_pose(sk, keep)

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

static func _pose(player: AnimationPlayer, sk: Skeleton3D, share: float) -> void:
	Hitbox.pose_at(player, sk, "attack", share * player.get_animation("attack").length)

static func _backhand(player: AnimationPlayer, sk: Skeleton3D, t: float) -> Array:
	var k: int = 0
	while k < BACK_KEYS.size() - 2 and t > float(BACK_KEYS[k + 1][0]):
		k += 1
	var a: Array = BACK_KEYS[k]
	var b: Array = BACK_KEYS[k + 1]
	var f: float = clampf(inverse_lerp(a[0], b[0], t), 0.0, 1.0)
	if k == BACK_KEYS.size() - 2:
		# Back to the stance by the short way, not through the blow again.
		f = smoothstep(0.0, 1.0, f)
		_pose(player, sk, a[1])
		var from: Array = save_pose(sk)
		_pose(player, sk, b[1])
		var to: Array = save_pose(sk)
		for i in from.size():
			from[i] = [(from[i][0] as Vector3).lerp(to[i][0], f), (from[i][1] as Quaternion).slerp(to[i][1], f), from[i][2]]
		load_pose(sk, from)
	else:
		_pose(player, sk, lerpf(a[1], b[1], f))
	_bend(sk, _axes(sk)[1], lerpf(a[2], b[2], f))
	return save_pose(sk)

## [side, up] of the body in the space of the skeleton, from its rest.
static func _axes(sk: Skeleton3D) -> Array:
	var side: Vector3 = sk.get_bone_global_rest(sk.find_bone("mixamorig_LeftHand")).origin - sk.get_bone_global_rest(sk.find_bone("mixamorig_RightHand")).origin
	var up: Vector3 = sk.get_bone_global_rest(sk.find_bone("mixamorig_Head")).origin - sk.get_bone_global_rest(sk.find_bone("mixamorig_Hips")).origin
	return [_nearest(side), _nearest(up)]

static func _nearest(v: Vector3) -> Vector3:
	var out := Vector3.ZERO
	out[v.abs().max_axis_index()] = signf(v[v.abs().max_axis_index()])
	return out

## The turn each bone made from its rest, seen in a mirror, given to its pair.
static func _mirrored(player: AnimationPlayer, sk: Skeleton3D, t: float) -> Array:
	_pose(player, sk, t)
	var side: Vector3 = _axes(sk)[0]
	var mirror := Basis.from_scale(Vector3.ONE - 2.0 * side.abs())
	var out: Array = save_pose(sk)
	var turned: Array = []
	for b in sk.get_bone_count():
		var pair: int = sk.find_bone(_other(sk.get_bone_name(b)))
		if pair < 0:
			pair = b
		var made: Basis = sk.get_bone_global_pose(pair).basis.orthonormalized() * sk.get_bone_global_rest(pair).basis.orthonormalized().inverse()
		turned.append(mirror * made * mirror * sk.get_bone_global_rest(b).basis.orthonormalized())
	for b in sk.get_bone_count():
		var parent: int = sk.get_bone_parent(b)
		var local: Basis = turned[b] if parent < 0 else (turned[parent] as Basis).inverse() * turned[b]
		var at: Vector3 = out[b][0]
		if sk.get_bone_name(b) == "mixamorig_Hips":
			var rest: Vector3 = sk.get_bone_rest(b).origin
			at = rest + mirror * (at - rest) if parent < 0 else at
		out[b] = [at, local.orthonormalized().get_rotation_quaternion(), out[b][2]]
	return out

static func _other(bone: String) -> String:
	if bone.contains("Right"):
		return bone.replace("Right", "Left")
	return bone.replace("Left", "Right")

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
