extends SceneTree
# Every animation of the adventurer, one after the other, with the weapon that
# uses it and its name on screen: from the front, the side and behind at once.
# Blows play at full speed and then slowly.
#   godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30
#     --write-movie /tmp/animacoes.avi -s res://tests/animacoes_video.gd [-- --so=estocada_lanca,idle]
const CARRY := {"_livre": "", "_duas": "montante", "_haste": "spear", "_besta": "besta", "_arco": "arco"}
const WEAPON := {
	"golpe_espada": "espada_larga", "golpe_katana": "katana", "golpe_machado": "machado", "golpe_maca": "maca",
	"golpe_adaga": "adaga", "golpe_montante": "montante", "golpe_foice": "foice", "pancada_martelo": "martelo",
	"estocada_lanca": "spear", "estocada_alabarda": "alabarda", "estocada_florete": "florete", "stab": "spear",
	"disparo_arco": "arco", "disparo_besta": "besta", "lancar_funda": "funda", "arremesso": "adaga", "soco": "",
}
const LOOPS := [
	["idle", "Parado"], ["walk", "Andando"], ["run", "Correndo"], ["guard", "Em guarda"],
	["furtivo", "Agachado"], ["furtivo_andar", "Andando agachado"], ["bloqueio", "Bloqueando"],
]
const HANDS := [["", "uma mão"], ["_livre", "mãos livres"], ["_duas", "duas mãos"], ["_haste", "haste"], ["_besta", "besta"], ["_arco", "arco"]]
const BLOWS := [
	["golpe_espada", "Espada, 1º golpe"], ["golpe_espada_2", "Espada, 2º golpe"], ["golpe_espada_3", "Espada, 3º golpe"],
	["golpe_katana", "Sabre, 1º golpe"], ["golpe_katana_2", "Sabre, 2º golpe"],
	["golpe_adaga", "Adaga, 1º golpe"], ["golpe_adaga_2", "Adaga, 2º golpe"], ["golpe_adaga_3", "Adaga, 3º golpe"],
	["golpe_adaga_canhota", "Adaga, mão esquerda, 1º"], ["golpe_adaga_2_canhota", "Adaga, mão esquerda, 2º"], ["golpe_adaga_3_canhota", "Adaga, mão esquerda, 3º"],
	["golpe_machado", "Machado, 1º golpe"], ["golpe_machado_2", "Machado, 2º golpe"],
	["golpe_maca", "Maça, 1º golpe"], ["golpe_maca_2", "Maça, 2º golpe"],
	["golpe_montante", "Montante, 1º golpe"], ["golpe_montante_2", "Montante, 2º golpe"], ["golpe_montante_3", "Montante, 3º golpe"],
	["pancada_martelo", "Martelo, 1º golpe"], ["pancada_martelo_2", "Martelo, 2º golpe"],
	["golpe_foice", "Foice, 1º golpe"], ["golpe_foice_2", "Foice, 2º golpe"],
	["estocada_lanca", "Lança, 1ª estocada"], ["estocada_lanca_2", "Lança, 2ª estocada"], ["stab", "Estocada simples"],
	["estocada_alabarda", "Alabarda, 1ª estocada"], ["estocada_alabarda_2", "Alabarda, 2ª estocada"],
	["estocada_florete", "Rapieira, 1ª estocada"], ["estocada_florete_2", "Rapieira, 2ª estocada"],
	["disparo_arco", "Tiro de arco"], ["disparo_besta", "Tiro de besta"], ["lancar_funda", "Funda"],
	["soco", "1º soco"], ["soco_2", "2º soco"], ["soco_3", "3º soco"], ["attack", "Golpe comum"],
	["hit", "Apanhando"], ["dodge", "Rolamento"], ["die", "Morrendo"],
]
const TECHNIQUES := [
	["giro", "Giro"], ["giro_duas", "Giro, duas mãos"], ["giro_haste", "Giro, haste"],
	["salto_golpe", "Golpe em salto"], ["salto_golpe_duas", "Golpe em salto, duas mãos"], ["salto_golpe_haste", "Golpe em salto, haste"],
	["investida", "Investida"], ["investida_duas", "Investida, duas mãos"], ["investida_haste", "Investida, haste"], ["arremesso", "Arremesso"],
]

var game: DungeonGame
var stage: Node3D
var heroes: Array = []
var title: Label
var small: Label
var only: PackedStringArray = []
var shown: int = 0
var total: int = 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--so="):
			only = a.trim_prefix("--so=").split(",", false)
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://video.json"
	game.knowledge_path = "user://video_c.json"
	game.settings_path = "user://video.cfg"
	run()

func build() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.canvas_transform = Transform2D.IDENTITY
	stage = Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("2b2f36")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.75
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	stage.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("2f3339")
	floor_mesh.material_override = mat
	stage.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.fov = 26.5
	stage.add_child(cam)
	cam.position = Vector3(0.1, 1.9, 8.6)
	cam.look_at(Vector3(0.1, 1.3, 0))
	cam.make_current()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	title = Label.new()
	title.position = Vector2(120, 26)
	title.add_theme_font_size_override("font_size", 40)
	layer.add_child(title)
	small = Label.new()
	small.position = Vector2(122, 78)
	small.add_theme_font_size_override("font_size", 20)
	small.modulate = Color("b9c0cb")
	layer.add_child(small)

## Fresh bodies with `weapon` in hand: from the front, in profile and from behind.
func dress(weapon: String, pair: bool) -> void:
	for h in heroes:
		h["body"].queue_free()
		if h["player"]:
			h["player"].free()
	heroes.clear()
	for side in 3:
		var body: Node3D = Visuals.model(DungeonPlayer.MODEL, 1.0)
		stage.add_child(body)
		body.position.x = [-2.5, -0.35, 2.4][side]
		body.rotation_degrees.y = [25.0, 90.0, 205.0][side]
		var anim: AnimationPlayer = Visuals.animation(body)
		var sk: Skeleton3D = Visuals.skeleton(body)
		MirrorAnim.add(anim, sk)
		var stub: DungeonPlayer = null
		if weapon != "":
			var data: Dictionary = Items.info(weapon)
			var hands: Array = ["hand-left"] if str(data.get("mao", "direita")) == "esquerda" else ["hand-right"]
			if pair:
				hands.append("hand-left")
			for hand in hands:
				var held: Node3D = Visuals.item_model(weapon)
				DungeonPlayer.mount(sk, hand).add_child(held)
				held.position = Vector3(0, 0.035, 0)
				if str(data.get("porte", "")) == "arco":
					stub = DungeonPlayer.new()
					stub.game = game
					stub.animator = anim
					stub.attack_weapon = data
					sk.add_child(Archer.make(stub, held))
		heroes.append({"body": body, "anim": anim, "player": stub})

func weapon_of(id: String) -> String:
	for suffix in CARRY:
		if id.ends_with(suffix):
			return CARRY[suffix]
	var best: String = ""
	for key in WEAPON:
		if id.begins_with(key) and key.length() > best.length():
			best = key
	return WEAPON[best] if best != "" else "espada_larga"

func play(id: String, name: String, looping: bool, technique: bool = false) -> void:
	if not only.is_empty() and not id in only:
		return
	dress(weapon_of(id), "canhota" in id)
	var length: float = heroes[0]["anim"].get_animation(id).length
	shown += 1
	title.text = name
	for speed in ([1.0] if looping else [1.0, 0.4]):
		small.text = "%d de %d   %s%s%s" % [shown, total, id, "   câmera lenta" if speed < 1.0 else "", "   técnica" if technique else ""]
		for h in heroes:
			h["anim"].stop()
			h["anim"].play(id, 0.0, speed)
		var time: float = maxf(1.7, length * ceilf(1.4 / length)) if looping else length / speed
		var impact: float = Animacoes.impact(DungeonPlayer.MODEL, id, 0.6)
		for f in ceili(time * 30.0):
			for h in heroes:
				var s: DungeonPlayer = h["player"]
				if s and not looping:
					# The bow follows the clock of the blow, not only the animation.
					var at: float = f / 30.0
					s.blow_clock = at
					s.attack_wait = maxf(0.0, impact * length / speed - at)
					s.attack_timer = maxf(0.0, time - at)
					s.blow_recovery = maxf(0.05, (1.0 - impact) * length / speed)
					s.resolved_serial = s.attack_serial - 1 if s.attack_wait > 0 else s.attack_serial
			await process_frame
		if not looping:
			for f in 7:
				await process_frame

func run() -> void:
	Warmup._done = true
	root.add_child(game)
	for i in 3:
		await process_frame
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.ui.root.visible = false
	for node in game.find_children("*", "CanvasLayer", true, false):
		node.visible = false
	for node in game.find_children("*", "WorldEnvironment", true, false):
		node.environment = null
	game.visible = false
	paused = false
	build()
	dress("", false)
	var list: Array = []
	for hand in HANDS:
		for one in LOOPS:
			var id: String = one[0] + hand[0]
			if heroes[0]["anim"].has_animation(id):
				list.append([id, "%s, %s" % [one[1], hand[1]], true, false])
	for one in BLOWS:
		list.append([one[0], one[1], false, false])
	for one in TECHNIQUES:
		list.append([one[0], one[1], false, true])
	total = list.size() if only.is_empty() else only.size()
	var known: Array = list.map(func(x): return x[0])
	for id in heroes[0]["anim"].get_animation_list():
		if not id in known:
			print("FORA DO VIDEO: ", id)
	print("TOTAL ", list.size(), " de ", heroes[0]["anim"].get_animation_list().size())
	for one in list:
		await play(one[0], one[1], one[2], one[3])
	quit()
