extends SkeletonModifier3D
class_name Archer
## The body of the adventurer with a bow in hand, on top of the animation: the
## bow upright in the plane of the shot, the body sideways, the string drawn to
## the chin with the arrow on it. Only what is seen: damage, reach and timing
## belong to player.gd and combat.gd.

const FORWARD := Vector3(0, 0, 1)
## Bow model (assets/armas/arco.glb): limbs toward +X, string along Y at this X.
const STRING_X := -0.131
const TIP := Vector3(-0.128, 0.555, 0)
## Where the arrow crosses the bow: over the fist, on the right side.
const REST_Y := 0.055
const REST_Z := 0.02
## Turn of the hips and of the chest, so the left shoulder points at the target.
const HIPS := -22.0
const CHEST := -42.0
## Drawing hand at the jaw, from the head bone, and from the wrist to the fingers.
const JAW := Vector3(-0.055, 0.0, 0.05)
const FINGERS := 0.095
## Reach of the left arm to the grip, short of locked straight.
const REACH := 0.52
## Height the arrow leaves the string at (m).
const SHOT_HEIGHT := 1.5

var player: DungeonPlayer
var weapon: Node3D
var arrow: Node3D
var _arrow_id: String = ""
var _strings: Array[MeshInstance3D] = []
var _raised: float = 0.0
var _carried: float = 0.0
## How far behind the resting string the drawing hand is (m), and since the release (s).
var _back: float = 0.0
var _since: float = 9.0
var _drawn: float = 0.0
static var _bare: Dictionary = {}
static var _cord: StandardMaterial3D

static func make(owner_player: DungeonPlayer, bow: Node3D) -> Archer:
	var made := Archer.new()
	made.name = "Arqueiro"
	made.player = owner_player
	made.weapon = bow
	if _cord == null:
		_cord = StandardMaterial3D.new()
		_cord.albedo_color = Color("cdbf98")
		_cord.roughness = 0.9
	for part in bow.find_children("*", "MeshInstance3D", true, false):
		part.mesh = _without_string(part.mesh)
	for i in 2:
		var line := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.0042
		tube.bottom_radius = 0.0042
		tube.height = 1.0
		tube.radial_segments = 5
		tube.rings = 0
		line.mesh = tube
		line.material_override = _cord
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bow.add_child(line)
		made._strings.append(line)
	made._string_to(Vector3(STRING_X, REST_Y, 0))
	return made

## The model without its stiff string (kept in the .glb for icons and the floor).
static func _without_string(mesh: Mesh) -> Mesh:
	if _bare.has(mesh):
		return _bare[mesh]
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var parts: Array = mesh.surface_get_arrays(s)
		var points: PackedVector3Array = parts[Mesh.ARRAY_VERTEX]
		var kept := PackedInt32Array()
		var all: PackedInt32Array = parts[Mesh.ARRAY_INDEX]
		for t in range(0, all.size(), 3):
			var string: bool = true
			for j in 3:
				var p: Vector3 = points[all[t + j]]
				string = string and absf(p.x - STRING_X) < 0.013 and absf(p.y) < TIP.y
			if not string:
				kept.append_array(all.slice(t, t + 3))
		parts[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		out.surface_set_material(s, mesh.surface_get_material(s))
	_bare[mesh] = out
	return out

func _string_to(nock: Vector3) -> void:
	for i in 2:
		var tip := Vector3(TIP.x, TIP.y if i == 0 else -TIP.y, 0)
		var way: Vector3 = tip - nock
		var turn := Basis(Quaternion(Vector3.UP, way.normalized()))
		_strings[i].transform = Transform3D(turn * Basis.from_scale(Vector3(1, way.length(), 1)), nock + way * 0.5)

func _process_modification_with_delta(delta: float) -> void:
	if player == null or not is_instance_valid(weapon):
		return
	var sk: Skeleton3D = get_skeleton()
	var shooting: bool = player.attack_timer > 0 and str(player.attack_weapon.get("style", "")) == "shoot"
	var prep: bool = shooting and player.blow_phase() == DungeonPlayer.Blow.PREP
	var up: bool = prep or shooting and (player.recovered() < 0.55 or player.attack_held)
	_raised = move_toward(_raised, 1.0 if up else 0.0, delta / (0.09 if up else 0.2))
	var carry: bool = player.animator != null and str(player.animator.current_animation).ends_with("_arco")
	_carried = move_toward(_carried, 1.0 if carry or up else 0.0, delta / 0.12)
	var scale_now: float = weapon.scale.x
	var saved: Array = []
	for i in sk.get_bone_count():
		saved.append(sk.get_bone_pose_rotation(i))
	var share: float = smoothstep(0.0, 1.0, _raised)
	var full: float = 0.0
	if _raised > 0.0:
		full = _stand(sk, scale_now)
	# The string and the hand on it.
	var nock_back: float = 0.0
	if prep:
		var at: float = clampf(player.blow_clock / maxf(0.05, player.blow_clock + player.attack_wait), 0.0, 1.0)
		_drawn = smoothstep(0.28, 0.85, at)
		_back = lerpf(_back, 0.0, smoothstep(0.0, 0.25, at)) if at < 0.28 else full * _drawn
		nock_back = full * _drawn
		_since = 0.0
		_show_arrow(at > 0.14)
	else:
		_since += delta
		_show_arrow(false)
		if shooting and _since < 0.12:
			_back = full + 0.09 * smoothstep(0.0, 0.07, _since)
		else:
			_back = move_toward(_back, 0.0, delta * 3.0)
		nock_back = -0.03 * exp(-_since * 16.0) * cos(_since * 95.0) if _since < 0.4 else 0.0
	if _raised > 0.0:
		_hands(sk, scale_now)
		for i in sk.get_bone_count():
			sk.set_bone_pose_rotation(i, (saved[i] as Quaternion).slerp(sk.get_bone_pose_rotation(i), share))
	if _carried > 0.0:
		# At the side: the bow along the walk, never flat against the view.
		var up_way: Vector3 = Vector3(0, 0.95, 0.31).lerp(Vector3.UP, share).normalized()
		var held := Basis(up_way.cross(Vector3.LEFT).normalized(), up_way, Vector3.LEFT)
		if held.x.z < 0.0:
			held = Basis(-held.x, up_way, -held.z)
		_turn(sk, "mixamorig_LeftHand", held * _grip().inverse(), _carried)
	var nock := Vector3(STRING_X - nock_back / scale_now, REST_Y, 0)
	_string_to(nock)
	if is_instance_valid(arrow):
		arrow.transform = Transform3D(Basis(Vector3.BACK, -PI * 0.5).scaled(Vector3.ONE / scale_now), nock + Vector3(0, 0, REST_Z))

static func _grip() -> Basis:
	return Basis(DungeonPlayer.MOUNTS["hand-left"][1] as Quaternion)

func _show_arrow(on: bool) -> void:
	if on:
		var id: String = player.game.ammo_for(player.attack_weapon)
		if not is_instance_valid(arrow) or id != _arrow_id:
			if is_instance_valid(arrow):
				arrow.queue_free()
			_arrow_id = id
			arrow = Visuals.item_model(id)
			weapon.add_child(arrow)
	if is_instance_valid(arrow):
		arrow.visible = on

## Sets the whole-body turn of `bone` (skeleton space), or a share of the way.
static func _turn(sk: Skeleton3D, bone: String, wanted: Basis, share: float = 1.0) -> void:
	var i: int = sk.find_bone(bone)
	var parent: int = sk.get_bone_parent(i)
	var from: Basis = sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var turn: Quaternion = (from.orthonormalized().inverse() * wanted.orthonormalized()).get_rotation_quaternion()
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(turn, share) if share < 1.0 else turn)

static func _rest(sk: Skeleton3D, bone: String) -> Basis:
	return sk.get_bone_global_rest(sk.find_bone(bone)).basis

static func _at(sk: Skeleton3D, bone: String) -> Vector3:
	return sk.get_bone_global_pose(sk.find_bone(bone)).origin

## Legs, chest and head of the archer. Returns the length of a full draw (m).
func _stand(sk: Skeleton3D, scale_now: float) -> float:
	var hips: int = sk.find_bone("mixamorig_Hips")
	_turn(sk, "mixamorig_Hips", Basis(Vector3.UP, deg_to_rad(HIPS)) * sk.get_bone_global_pose(hips).basis)
	var step: int = 0
	for bone in ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]:
		step += 1
		_turn(sk, bone, Basis(Vector3.UP, deg_to_rad(HIPS + CHEST * step / 3.0)) * _rest(sk, bone))
	_turn(sk, "mixamorig_Neck", Basis(Vector3.UP, deg_to_rad(-18.0)) * _rest(sk, "mixamorig_Neck"))
	_turn(sk, "mixamorig_Head", _rest(sk, "mixamorig_Head"))
	for bone in ["mixamorig_LeftShoulder", "mixamorig_RightShoulder"]:
		var i: int = sk.find_bone(bone)
		sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
	var jaw: Vector3 = _at(sk, "mixamorig_Head") + JAW
	return _grip_at(sk, jaw, scale_now).z + STRING_X * scale_now - jaw.z

## The grip on the line that leaves the jaw toward the target.
func _grip_at(sk: Skeleton3D, jaw: Vector3, scale_now: float) -> Vector3:
	var shoulder: Vector3 = _at(sk, "mixamorig_LeftArm")
	var at := Vector3(jaw.x, jaw.y - REST_Y * scale_now, shoulder.z)
	at.z += sqrt(maxf(0.04, REACH * REACH - Vector2(at.x - shoulder.x, at.y - shoulder.y).length_squared()))
	return at

func _hands(sk: Skeleton3D, scale_now: float) -> void:
	var jaw: Vector3 = _at(sk, "mixamorig_Head") + JAW
	var grip: Vector3 = _grip_at(sk, jaw, scale_now)
	var held := Basis(FORWARD, Vector3.UP, FORWARD.cross(Vector3.UP))
	var hand: Basis = held * _grip().inverse()
	var offset: Vector3 = DungeonPlayer.MOUNTS["hand-left"][2]
	_reach(sk, "Left", grip - hand * offset - held.y * 0.035, Vector3(0.5, -1.0, 0.0))
	_turn(sk, "mixamorig_LeftHand", hand)
	var fingers: Vector3 = jaw
	fingers.z = grip.z + STRING_X * scale_now - _back
	_reach(sk, "Right", fingers - FORWARD * FINGERS, Vector3(-1.0, 0.1, -0.5))
	var fist: Basis = sk.get_bone_global_pose(sk.find_bone("mixamorig_RightHand")).basis
	_turn(sk, "mixamorig_RightHand", Basis(Quaternion(fist.y.normalized(), FORWARD)) * fist)

## Bends one arm so its wrist gets to `target`, the elbow toward `pole`.
static func _reach(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3) -> void:
	var names: Array = ["mixamorig_%sArm" % side, "mixamorig_%sForeArm" % side, "mixamorig_%sHand" % side]
	for bone in names:
		var i: int = sk.find_bone(bone)
		sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
	var root: Vector3 = _at(sk, names[0])
	var upper: float = sk.get_bone_rest(sk.find_bone(names[1])).origin.length()
	var lower: float = sk.get_bone_rest(sk.find_bone(names[2])).origin.length()
	var way: Vector3 = target - root
	var far: float = clampf(way.length(), absf(upper - lower) + 0.02, upper + lower - 0.004)
	way = way.normalized()
	var along: float = (upper * upper - lower * lower + far * far) / (2.0 * far)
	var side_way: Vector3 = (pole - way * pole.dot(way)).normalized()
	var elbow: Vector3 = root + way * along + side_way * sqrt(maxf(0.0, upper * upper - along * along))
	_point(sk, names[0], names[1], elbow)
	_point(sk, names[1], names[2], root + way * far)

## Turns `bone` by the shortest way so that `child` falls on the line to `target`.
static func _point(sk: Skeleton3D, bone: String, child: String, target: Vector3) -> void:
	var pose: Transform3D = sk.get_bone_global_pose(sk.find_bone(bone))
	var now: Vector3 = (_at(sk, child) - pose.origin).normalized()
	_turn(sk, bone, Basis(Quaternion(now, (target - pose.origin).normalized())) * pose.basis)
