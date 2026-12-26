extends Node3D
class_name Warmup
## Draws once, behind a black screen as the game opens, everything that only
## shows up in a fight. The graphics driver prepares each kind of drawing the
## first time it is used, and that used to stop the picture for a tenth of a
## second or more on the first blow, the first blood and the first third-person view.

const FRAMES := 4
## What monsters throw, read from disk ahead of the first shot.
const THROWN := ["osso_voador", "teia_bola", "brasa_caco", "brasa_nucleo"]
static var _done: bool = false

var game: DungeonGame
var _left: int = FRAMES
var _fog: bool = false
var _third: bool = false

static func run(owner_game: DungeonGame) -> void:
	if _done or DisplayServer.get_name() == "headless":
		return
	_done = true
	var node := Warmup.new()
	node.game = owner_game
	node.name = "Aquecimento"
	owner_game.add_child(node)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cover := CanvasLayer.new()
	cover.layer = 120
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(black)
	add_child(cover)
	# The whole view of third person: tall walls, ceiling and fog.
	_third = game.third_person()
	WorldBuilder.apply_view(game.world_root, true)
	var env: Environment = game.get_node("Ambiente").environment
	_fog = env.fog_enabled
	env.fog_enabled = true
	var camera: Camera3D = game.camera_rig.camera
	global_position = camera.global_position - camera.global_basis.z * (camera.near + 3.0)
	for id in Vfx.EFFECTS:
		Vfx.burst(self, id, global_position)
	Vfx.shards(self, global_position, Color("cfc6ac"), 3)
	Vfx.shards(self, global_position, Color("ff8a2e"), 3)
	Vfx.bolt(self, global_position, global_position + Vector3.RIGHT)
	Vfx.swing_trail(self, [[global_position, global_position + Vector3.UP], [global_position, global_position + Vector3.RIGHT], [global_position, global_position + Vector3.DOWN]])
	Vfx.cut_trail()
	var tell := Tell.make(1.0)
	add_child(tell)
	tell.show_blow(1.0, true, true, 0.0)
	add_child(Visuals.ring(0.5, Color(1, 0.3, 0.2, 0.8), 0.1))
	for id in THROWN:
		add_child(Visuals.scene("res://assets/regioes/bichos/%s.glb" % id))
	add_child(Visuals.item_model("flecha"))
	var glare := MeshInstance3D.new()
	glare.mesh = QuadMesh.new()
	glare.material_override = DungeonEnemy.flash_material()
	add_child(glare)
	# The crest of a shock wave: painted by its vertices.
	var crest := MeshInstance3D.new()
	crest.mesh = QuadMesh.new()
	crest.material_override = EnemyShot.Wave.material()
	add_child(crest)

func _process(_delta: float) -> void:
	_left -= 1
	if _left > 0:
		return
	WorldBuilder.apply_view(game.world_root, _third)
	game.get_node("Ambiente").environment.fog_enabled = _fog
	queue_free()
