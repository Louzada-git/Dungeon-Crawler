extends Node
class_name Gamepad
## The gamepad: which device is in use, the names of its buttons, and playing
## with it. Runs while the game is paused, since the windows pause it.
## UiPadNav walks through the windows.
##
## Buttons go by position, with the names of an Xbox pad: "a" is the one below,
## "b" the one on the right, "x" on the left and "y" above.

## The device in use changed, or the pad became one of another maker.
signal changed

const IDS := {
	JOY_BUTTON_A: "a", JOY_BUTTON_B: "b", JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb",
	JOY_BUTTON_LEFT_STICK: "l3", JOY_BUTTON_RIGHT_STICK: "r3",
	JOY_BUTTON_BACK: "back", JOY_BUTTON_START: "start", JOY_BUTTON_TOUCHPAD: "back",
	JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down",
	JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right",
}
const TRIGGERS := {JOY_AXIS_TRIGGER_LEFT: "lt", JOY_AXIS_TRIGGER_RIGHT: "rt"}

## Buttons of the four positions of the habilidade bar.
const TECHNIQUES := ["rb", "lb", "y", "b"]

const NAMES := {
	"xbox": {"a": "A", "b": "B", "x": "X", "y": "Y", "lb": "LB", "rb": "RB", "lt": "LT", "rt": "RT", "back": "View", "start": "Menu"},
	"ps": {"a": "xis", "b": "bola", "x": "quadrado", "y": "triângulo", "lb": "L1", "rb": "R1", "lt": "L2", "rt": "R2", "back": "Create", "start": "Options"},
	"nintendo": {"a": "B", "b": "A", "x": "Y", "y": "X", "lb": "L", "rb": "R", "lt": "ZL", "rt": "ZR", "back": "−", "start": "+"},
}
const COMMON := {"l3": "L3", "r3": "R3", "up": "direcional para cima", "down": "direcional para baixo", "left": "direcional para a esquerda", "right": "direcional para a direita", "ls": "analógico esquerdo", "rs": "analógico direito"}

## A trigger counts as pressed past PULL and as let go under RELEASE.
const PULL := 0.5
const RELEASE := 0.35
const DEAD := 0.24
## Third person: turn speed of the right stick (rad/s), sideways and up.
const TURN := Vector2(3.4, 2.0)
## Help with the aim: the stick is coarser than a cursor. It only turns the
## adventurer; what gets hit is still what the blade touches.
const NEAR_CONE := 32.0
const FAR_CONE := 8.0
## With the guard up and the right stick at rest, the adventurer faces who is this close.
const GUARD_REACH := 5.0
const GUARD_CONE := 100.0

var game: DungeonGame
var nav: UiPadNav
## The last thing touched was the pad.
var active: bool = false
var device: int = 0
var brand: String = "xbox"
var vibration: bool = true
## Running goes on until the stick is let go or the breath ends.
var running: bool = false
var quick: int = 0
var _pulled: Dictionary = {}
var _attack: bool = false
## This node paused the game for a window that does not pause it.
var _paused_it: bool = false

func _init(owner_game: DungeonGame) -> void:
	game = owner_game
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "Controle"

func _ready() -> void:
	vibration = game.load_setting("controle", "vibracao", true)
	Input.ignore_joypad_on_unfocused_application = true
	Input.joy_connection_changed.connect(_on_connection)

# --- which device ----------------------------------------------------------------

static func brand_of(joy_name: String) -> String:
	var n: String = joy_name.to_lower()
	for word in ["playstation", "dualsense", "dualshock", "sony", "ps3", "ps4", "ps5"]:
		if word in n:
			return "ps"
	for word in ["nintendo", "switch", "joy-con", "joycon"]:
		if word in n:
			return "nintendo"
	return "xbox"

## Name of a button as the pad in use calls it.
func label(id: String) -> String:
	return str(NAMES[brand].get(id, COMMON.get(id, id)))

## `key` with the keyboard, the name of the button with the pad.
func say(key: String, id: String) -> String:
	return label(id) if active else key

func word() -> String:
	return "botão" if active else "tecla"

func set_active(value: bool, from: int = 0) -> void:
	var maker: String = brand_of(Input.get_joy_name(from)) if value else brand
	if value == active and maker == brand:
		device = from if value else device
		return
	active = value
	brand = maker
	if value:
		device = from
	else:
		_let_go()
	changed.emit()

func _on_connection(which: int, connected: bool) -> void:
	if game.test_mode:
		return
	if connected:
		game.message("Controle conectado.", 3)
	elif active and which == device:
		set_active(false)
		if playing():
			game.ui.toggle_pause()
			game.ui.pause_title.text = "O controle desligou"
			game.ui.pause_title.show()

func _let_go() -> void:
	running = false
	_pulled.clear()
	if _attack:
		_attack = false
		if game.player:
			game.player.attack_held = false

func stick(side: String) -> Vector2:
	var x: int = JOY_AXIS_LEFT_X if side == "left" else JOY_AXIS_RIGHT_X
	var y: int = JOY_AXIS_LEFT_Y if side == "left" else JOY_AXIS_RIGHT_Y
	var v := Vector2(Input.get_joy_axis(device, x), Input.get_joy_axis(device, y))
	var n: float = v.length()
	return Vector2.ZERO if n < DEAD else v / n * minf(1.0, (n - DEAD) / (0.95 - DEAD))

func held(id: String) -> bool:
	for code in IDS:
		if IDS[code] == id and Input.is_joy_button_pressed(device, code):
			return true
	return false

func trigger(id: String) -> float:
	return Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT if id == "lt" else JOY_AXIS_TRIGGER_RIGHT)

# --- events -----------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if game == null or game.ui == null:
		return
	if event is InputEventJoypadButton:
		if not IDS.has(event.button_index):
			return
		if event.pressed:
			_press(IDS[event.button_index], event.device)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		if TRIGGERS.has(event.axis):
			_pull(TRIGGERS[event.axis], event.axis_value, event.device)
		elif absf(event.axis_value) > 0.5:
			set_active(true, event.device)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventMouseButton:
		set_active(false)
	elif event is InputEventMouseMotion and event.relative.length() > 3.0:
		set_active(false)

func _pull(id: String, value: float, from: int) -> void:
	if value > PULL and not _pulled.has(id):
		_pulled[id] = true
		_press(id, from)
	elif value < RELEASE and _pulled.has(id):
		_pulled.erase(id)
		if id == "rt" and _attack:
			_attack = false
			game.player.attack_held = false

func _press(id: String, from: int) -> void:
	var woke: bool = not active
	set_active(true, from)
	if nav.scope() != null:
		# Coming from the mouse, the first press only shows where the choice is.
		if not woke or id in ["b", "start", "back"]:
			nav.press(id)
	elif playing():
		_play(id)

## The adventurer is under command: no window, no title, not dead.
func playing() -> bool:
	return game.player != null and not game.ended and not game.choosing_character and not game.title_open and nav.scope() == null

func _play(id: String) -> void:
	var slot: int = TECHNIQUES.find(id)
	if slot >= 0:
		game.player.request_technique(slot)
		return
	match id:
		"rt":
			_attack = true
			game.player.request_attack()
			game.player.attack_held = true
		"a":
			game.player.request_dodge()
		"x":
			game.interact()
		"l3":
			running = not running
		"r3":
			game.player.toggle_sneak()
		"left":
			_choose(-1)
		"right":
			_choose(1)
		"up":
			if quick_slot() >= 0:
				game.ui.press_quick(quick_slot())
			else:
				game.message("A barra está vazia.", 2)
		"down":
			game.ui.toggle_map()
		"back":
			game.ui.toggle_inventory()
		"start":
			game.ui.toggle_pause()

# --- quick bar --------------------------------------------------------------------

## The item the pad uses: the chosen one, or the next that is not empty (-1: none).
func quick_slot() -> int:
	for i in QuickBar.SIZE:
		var at: int = (quick + i) % QuickBar.SIZE
		if game.quick_bar.at(at) != "":
			return at
	return -1

func _choose(way: int) -> void:
	var from: int = quick_slot()
	if from < 0:
		return
	for i in range(1, QuickBar.SIZE + 1):
		var at: int = posmod(from + i * way, QuickBar.SIZE)
		if game.quick_bar.at(at) != "":
			quick = at
			return

# --- every frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	if game.ui == null or game.player == null:
		return
	_keep_paused()
	if not active:
		return
	if not playing():
		if _attack or running:
			_let_go()
		return
	if running and (stick("left") == Vector2.ZERO or game.player.stamina <= 4.0 or game.player.sneaking):
		running = false
	if game.third_person():
		var turn: Vector2 = stick("right")
		if turn != Vector2.ZERO:
			# Slow near the middle, quick at the edge.
			turn *= turn.length() * (0.55 if game.player.aiming else 1.0)
			game.camera_rig.look(turn * TURN * delta / game.camera_rig.sensitivity)

## Habilidades, proficiências and saúde do not pause the game with the
## keyboard. The pad needs the sticks to walk through them, so it pauses.
func _keep_paused() -> void:
	var open: bool = game.ui.side_window() != null
	if active and open and not get_tree().paused:
		get_tree().paused = true
		_paused_it = true
	elif _paused_it and not open:
		_paused_it = false
		if not game.ui.any_panel() and not game.ended:
			get_tree().paused = false

## How much of the walking speed the stick asks for.
func pace() -> float:
	return clampf(stick("left").length(), 0.4, 1.0) if active and not running else 1.0

# --- aim ----------------------------------------------------------------------------

## Isometric view: where the blow goes. The right stick points; without it, the
## way the adventurer walks. A monster close to that line takes the aim.
func aim(facing: Vector3) -> Vector3:
	var player: DungeonPlayer = game.player
	var right: Vector2 = stick("right")
	var left: Vector2 = stick("left")
	var way: Vector3 = facing
	var pointed: bool = right != Vector2.ZERO
	if pointed:
		way = game.camera_rig.move_direction(right)
	elif left != Vector2.ZERO and not player.aiming:
		way = game.camera_rig.move_direction(left)
	var weapon: Dictionary = game.sheet.weapon_stats(game.inventory.equipped)
	var shoots: bool = str(weapon.get("style", "slash")) == "shoot"
	var reach: float = float(weapon.get("range", 1.5))
	var target: DungeonEnemy = null
	if player.aiming and not pointed and not shoots:
		target = nearest(way, GUARD_REACH, GUARD_CONE)
	elif shoots:
		target = nearest(way, reach, NEAR_CONE if player.aiming and not pointed else FAR_CONE)
	else:
		target = nearest(way, reach + 1.6, NEAR_CONE)
	if target == null:
		return way
	var to: Vector3 = target.global_position - player.global_position
	to.y = 0
	return to.normalized()

## The monster in sight that is best placed inside the cone around `way`.
func nearest(way: Vector3, reach: float, cone: float) -> DungeonEnemy:
	var best: DungeonEnemy = null
	var best_score: float = INF
	var flat := Vector3(way.x, 0, way.z).normalized()
	for enemy in game.enemies:
		if not is_instance_valid(enemy) or not enemy.alive or enemy.disguised or not enemy.visible:
			continue
		var to: Vector3 = enemy.global_position - game.player.global_position
		to.y = 0
		var far: float = to.length()
		if far < 0.1 or far > reach:
			continue
		var angle: float = rad_to_deg(flat.angle_to(to / far))
		if angle > cone:
			continue
		var score: float = far / reach + angle / cone
		if score < best_score and game.clear_line(game.player.global_position, enemy.global_position):
			best = enemy
			best_score = score
	return best

## Where the ring of the aim goes: ahead, as far as the weapon reaches.
func aim_point() -> Vector3:
	var reach: float = float(game.sheet.weapon_stats(game.inventory.equipped).get("range", 1.5))
	var target: DungeonEnemy = nearest(game.player.facing, maxf(reach + 1.6, GUARD_REACH), 6.0)
	if target:
		return target.global_position
	return game.player.global_position + game.player.facing * clampf(reach, 1.2, 6.0)

# --- vibration ------------------------------------------------------------------------

func rumble(weak: float, strong: float, seconds: float) -> void:
	if active and vibration:
		Input.start_joy_vibration(device, clampf(weak, 0, 1), clampf(strong, 0, 1), seconds)

func set_vibration(on: bool) -> void:
	vibration = on
	game.save_setting("controle", "vibracao", on)
	rumble(0.4, 0.6, 0.2)
