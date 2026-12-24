extends Node
class_name GameAudio
## Original procedural sounds (arte/fontes/gerar_audio.py): bounded positional
## voices for the blows and one looping ambience per region, which crossfades.

const SOUNDS := ["step", "swing", "hit", "hurt", "loot", "clique", "lamina", "fogo", "grade", "pedra", "quebra", "estouro", "rugido", "chiado", "ossos", "escudo", "sino", "lamento", "reliquia", "fonte"]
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

func play_at(id: String, pos: Vector3, volume: float = 1.0) -> void:
	if not enabled or voices.is_empty() or not streams.has(id):
		return
	var voice = voices[cursor]
	cursor = (cursor+1)%voices.size()
	voice.stream = streams[id]
	voice.global_position = pos+Vector3.UP*0.7
	voice.volume_db = linear_to_db(maxf(0.01,volume))-6
	voice.pitch_scale = randf_range(0.92,1.08)
	voice.play()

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
