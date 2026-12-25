extends Node3D
class_name GameCamera
## The game camera, in one of two modes (choice in the pause menu, saved in the
## user settings):
## - "iso": orthographic isometric camera that follows a target, with zoom;
## - "terceira": third person, behind the character, turned by the mouse, on a
##   spring arm that stops at walls so the camera never goes through them.
## Both keep the short shake of impacts.

const MIN_ZOOM := 13.0
const MAX_ZOOM := 27.0
const ISO := "iso"
const THIRD := "terceira"
## Third person: arm length limits (wheel), pivot height, look limits.
const MIN_ARM := 2.0
const MAX_ARM := 6.0
const PIVOT_HEIGHT := 1.55
const MIN_PITCH := -1.15
const MAX_PITCH := 0.35

var mode: String = ISO
## Active camera (the iso one or the third-person one).
var camera: Camera3D
var iso_camera: Camera3D
var third_camera: Camera3D
var target: Node3D
var zoom: float = 16.0
var shake: float = 0.0
var strength: float = 0.0
## Push of a blow: offset of the picture on the ground (m) and its speed, a
## spring that comes back almost without swinging.
var _push: Vector3 = Vector3.ZERO
var _push_speed: Vector3 = Vector3.ZERO
const SPRING := 420.0
const DAMP := 27.0
## How closely the camera follows (1/s), eased when the adventurer lunges or rolls.
const FOLLOW := {"iso": 9.0, "terceira": 13.0}
const FOLLOW_BURST := {"iso": 7.5, "terceira": 7.0}
var _follow: float = 9.0
## Third person: turn (yaw), look up/down (pitch), arm length and mouse speed.
var yaw: float = PI * 0.25
var pitch: float = -0.26
var arm_length: float = 3.3
var sensitivity: float = 0.0035
var yaw_node: Node3D
var pitch_node: Node3D
var arm: SpringArm3D

func _ready() -> void:
	iso_camera = Camera3D.new()
	add_child(iso_camera)
	iso_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	iso_camera.size = zoom
	iso_camera.position = Vector3(12, 9.798, 12)
	iso_camera.look_at_from_position(iso_camera.position, Vector3.ZERO)
	iso_camera.far = 100
	# Third person: pivot at shoulder height, turned by yaw and pitch, camera at the end of the arm.
	yaw_node = Node3D.new()
	yaw_node.name = "Giro"
	add_child(yaw_node)
	yaw_node.position.y = PIVOT_HEIGHT
	pitch_node = Node3D.new()
	pitch_node.name = "Inclinacao"
	yaw_node.add_child(pitch_node)
	arm = SpringArm3D.new()
	arm.name = "Braco"
	# The view can change in the pause menu: the arm must reach its length there,
	# or the camera stays inside the head.
	arm.process_mode = Node.PROCESS_MODE_ALWAYS
	arm.collision_mask = 1
	arm.margin = 0.25
	var probe := SphereShape3D.new()
	probe.radius = 0.25
	arm.shape = probe
	pitch_node.add_child(arm)
	# A little over the right shoulder, so the character does not hide the aim.
	arm.position = Vector3(0.45, 0.0, 0.0)
	third_camera = Camera3D.new()
	third_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	third_camera.fov = 68.0
	third_camera.near = 0.08
	third_camera.far = 55.0  # the fog hides what is past this
	arm.add_child(third_camera)
	set_mode(mode)
	snap()

## Switches between "iso" and "terceira"; the active camera becomes current.
func set_mode(value: String) -> void:
	mode = THIRD if value == THIRD else ISO
	camera = third_camera if mode == THIRD else iso_camera
	if is_inside_tree():
		camera.current = true
	_apply_third()

func third_person() -> bool:
	return mode == THIRD

func _apply_third() -> void:
	if yaw_node == null:
		return
	yaw_node.rotation.y = yaw
	pitch_node.rotation.x = pitch
	arm.spring_length = arm_length

## Ground direction the camera looks at (for walking, aiming and blows in third person).
func forward() -> Vector3:
	if mode == THIRD:
		return Vector3(-sin(yaw), 0, -cos(yaw))
	return Vector3(-1, 0, -1).normalized()

func right() -> Vector3:
	var f: Vector3 = forward()
	return Vector3(-f.z, 0, f.x)

## Walking direction for the input axis (x right, y down/back), on the ground.
func move_direction(axis: Vector2) -> Vector3:
	if mode == THIRD:
		return (right() * axis.x - forward() * axis.y).normalized()
	return Vector3(axis.x + axis.y, 0, axis.y - axis.x).normalized()

## Mouse motion while the cursor is captured (third person).
func look(relative: Vector2) -> void:
	yaw -= relative.x * sensitivity
	pitch = clampf(pitch - relative.y * sensitivity, MIN_PITCH, MAX_PITCH)
	_apply_third()

## Faces the camera behind a direction (used when switching to third person).
func look_along(direction: Vector3) -> void:
	direction.y = 0
	if direction.length() < 0.01:
		return
	direction = direction.normalized()
	yaw = atan2(-direction.x, -direction.z)
	_apply_third()

func snap() -> void:
	_push = Vector3.ZERO
	_push_speed = Vector3.ZERO
	if target:
		position = target.position

func zoom_by(amount: float) -> void:
	if mode == THIRD:
		arm_length = clampf(arm_length + amount * 0.3, MIN_ARM, MAX_ARM)
		_apply_third()
	else:
		zoom = clampf(zoom + amount, MIN_ZOOM, MAX_ZOOM)

## A shake of `value` metres. With a direction most of it is a push that way.
func impact(value: float, direction: Vector3 = Vector3.ZERO) -> void:
	if direction.length() > 0.01:
		push(direction, value)
		value *= 0.45
	strength = maxf(value, strength * shake / 0.16)
	shake = 0.16

func push(direction: Vector3, value: float) -> void:
	var way := Vector3(direction.x, 0, direction.z)
	if way.length() < 0.01:
		return
	_push_speed += way.normalized() * value * 62.0
	_push_speed = _push_speed.limit_length(0.22 * 62.0)

func _process(delta: float) -> void:
	if target == null:
		return
	var burst: bool = target is DungeonPlayer and (target.dodge_timer > 0 or target.attack_timer > 0)
	_follow = lerpf(_follow, float((FOLLOW_BURST if burst else FOLLOW)[mode]), 1.0 - exp(-delta * 8.0))
	position = position.lerp(target.position, 1.0 - exp(-delta * _follow))
	iso_camera.size = lerpf(iso_camera.size, zoom, 1.0 - exp(-delta * 10))
	shake = maxf(0, shake - delta)
	var amount: float = strength * shake / 0.16 * (0.35 if mode == THIRD else 1.0)
	var left: float = minf(delta, 0.1)
	while left > 0.0:
		var dt: float = minf(left, 1.0 / 120.0)
		left -= dt
		_push_speed += (-_push * SPRING - _push_speed * DAMP) * dt
		_push += _push_speed * dt
	var soft: Vector3 = _push * (0.4 if mode == THIRD else 1.0)
	var view: Basis = camera.global_transform.basis
	camera.h_offset = sin(shake * 180) * amount + view.x.dot(soft)
	camera.v_offset = cos(shake * 155) * amount * 0.6 + view.y.dot(soft)
