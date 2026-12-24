extends Node
class_name GameAudio
## Original procedural sounds (arte/fontes/gerar_audio.py): bounded positional
## voices for the blows and one looping ambience per region, which crossfades.

const SOUNDS := ["step", "swing", "hit", "hurt", "loot", "clique", "lamina", "fogo", "grade", "pedra", "quebra", "estouro", "rugido", "chiado", "ossos", "escudo", "sino", "lamento", "reliquia", "fonte", "corte_leve", "corte_pesado", "aparo", "carne", "baque"]
var enabled: bool = true:
	set(value):
		enabled = value
		for player in _ambience:
			player.stream_paused = not value
var streams: Dictionary = {}
var voices: Array[AudioStreamPlayer3D] = []
var cursor: int = 0
var _ambience: Array[AudioStreamPlayer] = []
var _front: int = 0
var _region: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in SOUNDS:
		var path: String = "res://assets/audio/" + id + ".wav"
		if ResourceLoader.exists(path):
			streams[id] = load(path)
	for i in 14:
		var voice = AudioStreamPlayer3D.new()
		voice.max_distance = 24
		voice.unit_size = 5
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(voice)
		voices.append(voice)
	for i in 2:
		var bed := AudioStreamPlayer.new()
		bed.volume_db = -60
		add_child(bed)
		_ambience.append(bed)

func play_at(id: String, pos: Vector3, volume: float = 1.0, pitch: float = 1.0) -> void:
	if not enabled or voices.is_empty() or not streams.has(id):
		return
	var voice = voices[cursor]
	cursor = (cursor+1)%voices.size()
	voice.stream = streams[id]
	voice.global_position = pos+Vector3.UP*0.7
	voice.volume_db = linear_to_db(maxf(0.01,volume))-6
	voice.pitch_scale = randf_range(0.92,1.08)*pitch
	voice.play()

## The air cut by a weapon, when its edge goes live: thin and high for a dagger,
## low and full for a great hammer.
func play_swing(weapon: Dictionary, pos: Vector3, finisher: bool = false) -> void:
	var heavy: float = DungeonPlayer.heaviness(weapon)
	var fist: bool = weapon.get("punho",false) or float(weapon.get("peso",weapon.get("weight",0.0))) <= 0.0
	var id: String = "corte_pesado" if heavy > 0.55 else ("corte_leve" if heavy < 0.2 else "swing")
	if fist or not streams.has(id):
		id = "swing"
	play_at(id,pos,(0.4 if fist else lerpf(0.5,0.85,heavy))*(1.15 if finisher else 1.0),(1.3 if fist else lerpf(1.12,0.88,heavy))*(0.92 if finisher else 1.0))

## What was hit, over the plain blow: bone, shell and armour, embers or flesh.
func play_material(target, pos: Vector3, heavy: float) -> void:
	if not target is DungeonEnemy:
		return
	var fluid: String = str(target.stats.get("sangue","x"))
	if target.armored or float(target.stats.get("escudo",0.0)) > 0.0 and target.stats.get("casca",false):
		play_at("escudo",pos,0.35,lerpf(1.25,0.85,heavy))
	elif fluid == "ff8a2e":
		play_at("pedra",pos,0.4,1.3)
	elif fluid != "x":
		play_at("ossos",pos,0.5,lerpf(1.2,0.85,heavy))
	else:
		play_at("carne",pos,0.55,lerpf(1.2,0.85,heavy))
	if heavy > 0.55:
		play_at("baque",pos,0.6)

## The bed of sound of a region (water, wind among bones, the furnace).
func set_region(id: String) -> void:
	if id == _region or _ambience.is_empty():
		return
	_region = id
	var path: String = "res://assets/audio/ambiente_%s.wav" % id
	if not ResourceLoader.exists(path):
		return
	var old: AudioStreamPlayer = _ambience[_front]
	_front = 1 - _front
	var bed: AudioStreamPlayer = _ambience[_front]
	var stream: AudioStreamWAV = load(path)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	bed.stream = stream
	bed.volume_db = -40
	bed.play()
	bed.stream_paused = not enabled
	var fade := create_tween().set_parallel(true)
	fade.tween_property(bed, "volume_db", -11.0, 3.0)
	fade.tween_property(old, "volume_db", -60.0, 3.0)
