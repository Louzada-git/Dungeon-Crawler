extends RefCounted
class_name MirrorAnim
## Left-handed copies of the adventurer's blows, for weapons held in pairs
## (itens.json "duplas"): the chest, head and arms swap sides, the hips and legs
## stay as they are, so the feet do not jump from one blow to the next.

const SUFFIX := "_canhota"
const BLOWS := ["golpe_adaga", "golpe_adaga_2", "golpe_adaga_3"]
const PREFIX := "mixamorig_"
const RATE := 30.0

## Adds the copies to the animations of a model, once.
static func add(player: AnimationPlayer, sk: Skeleton3D) -> void:
	if player == null or sk == null:
		return
	var library: AnimationLibrary = player.get_animation_library("")
	for id in BLOWS:
		if library.has_animation(id) and not library.has_animation(id + SUFFIX):
			library.add_animation(id + SUFFIX, _mirrored(library.get_animation(id), sk))

## The blow a left-handed copy came from ("golpe_adaga_canhota" → "golpe_adaga").
static func source(id: String) -> String:
	return id.trim_suffix(SUFFIX)

static func _other(bone: String) -> String:
	if bone.begins_with(PREFIX + "Left"):
		return bone.replace(PREFIX + "Left", PREFIX + "Right")
	return bone.replace(PREFIX + "Right", PREFIX + "Left")

static func _upper(sk: Skeleton3D, bone: int) -> bool:
	while bone >= 0:
		if sk.get_bone_name(bone) == PREFIX + "Spine":
			return true
		bone = sk.get_bone_parent(bone)
	return false

static func _mirrored(from: Animation, sk: Skeleton3D) -> Animation:
	var out: Animation = from.duplicate(true)
	var tracks: Dictionary = {}
	var path: String = ""
	for i in from.get_track_count():
		if from.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			var at: NodePath = from.track_get_path(i)
			path = str(at.get_concatenated_names())
			tracks[str(at.get_concatenated_subnames())] = i
	var upper: Array = []
	for b in sk.get_bone_count():
		if _upper(sk, b):
			upper.append(b)
	for i in range(out.get_track_count() - 1, -1, -1):
		var b: int = sk.find_bone(out.track_get_path(i).get_concatenated_subnames())
		if b in upper and out.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			out.remove_track(i)
	var written: Dictionary = {}
	for b in upper:
		written[b] = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(written[b], NodePath("%s:%s" % [path, sk.get_bone_name(b)]))
	var last: int = ceili(from.length * RATE)
	for k in last + 1:
		var t: float = minf(from.length, k / RATE)
		# The pose of the blow, every bone in the space of the model.
		var pose: Array = []
		for b in sk.get_bone_count():
			var id: String = sk.get_bone_name(b)
			var turn: Quaternion = from.rotation_track_interpolate(tracks[id], t) if tracks.has(id) else sk.get_bone_rest(b).basis.get_rotation_quaternion()
			var parent: int = sk.get_bone_parent(b)
			pose.append(((pose[parent] as Quaternion) * turn if parent >= 0 else turn).normalized())
		# How far each bone is from rest, seen in a mirror, goes to its pair.
		var done: Array = pose.duplicate()
		for b in upper:
			var pair: int = sk.find_bone(_other(sk.get_bone_name(b)))
			var off: Quaternion = (pose[pair] as Quaternion) * _rest(sk, pair).inverse()
			done[b] = (Quaternion(off.x, -off.y, -off.z, off.w) * _rest(sk, b)).normalized()
			out.rotation_track_insert_key(written[b], t, ((done[sk.get_bone_parent(b)] as Quaternion).inverse() * done[b]).normalized())
	return out

static func _rest(sk: Skeleton3D, bone: int) -> Quaternion:
	return sk.get_bone_global_rest(bone).basis.get_rotation_quaternion()
