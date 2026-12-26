extends SkeletonModifier3D
class_name Waist
## Bends the adventurer at the waist, so a blow goes down to a leech or up to
## what flies. Swing works out the angle and moves the hitbox by the same turn.

const BONE := "mixamorig_Spine"
## Radians forward: now, and where it is going.
var angle: float = 0.0
var goal: float = 0.0
## Seconds left to get there, and to stay before straightening up.
var time: float = 0.0
var hold: float = 0.0

static func of(visual: Node3D) -> Waist:
	var sk: Skeleton3D = Visuals.skeleton(visual) if visual else null
	if sk == null or sk.find_bone(BONE) < 0:
		return null
	for child in sk.get_children():
		if child is Waist:
			return child
	var made := Waist.new()
	sk.add_child(made)
	# Before the bow's pose: that one starts from the chest as it is.
	sk.move_child(made, 0)
	return made

## Bends to `to` in `seconds` and stays there for `stay` more.
func bend(to: float, seconds: float, stay: float) -> void:
	goal = to
	time = maxf(0.01, seconds)
	hold = stay

func _physics_process(delta: float) -> void:
	if time > 0.0:
		angle = lerpf(angle, goal, clampf(delta / time, 0.0, 1.0))
		time -= delta
	elif hold > 0.0:
		angle = goal
		hold -= delta
	else:
		angle = move_toward(angle, 0.0, delta * 5.0)

func _process_modification_with_delta(_delta: float) -> void:
	if absf(angle) < 0.001:
		return
	var sk: Skeleton3D = get_skeleton()
	var b: int = sk.find_bone(BONE)
	var pose: Transform3D = sk.get_bone_global_pose(b)
	pose.basis = Basis(sk.global_basis.orthonormalized().inverse() * (sk.get_parent() as Node3D).global_basis.orthonormalized() * Vector3.RIGHT, angle) * pose.basis
	sk.set_bone_global_pose(b, pose)
