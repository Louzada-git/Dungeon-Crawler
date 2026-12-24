extends Node3D
class_name CreatureVisual
## Monsters without a skeleton, moved by code: the leech (a chain of segments
## that arches as it crawls) and the living ember (a burning skull with shards
## turning around it).

const FOLDER := "res://assets/regioes/bichos/"
var kind: String = ""
var _parts: Array = []
var _shards: Array = []
var _time: float = randf() * TAU
var _death: float = -1.0

static func handles(model: String) -> bool:
	return model in ["sanguessuga", "brasa"]

static func make(model: String) -> CreatureVisual:
	var node := CreatureVisual.new()
	node.kind = model
	node._build()
	return node

func _build() -> void:
	if kind == "sanguessuga":
		for i in 6:
			var part: Node3D = Visuals.scene(FOLDER + ("sanguessuga_cabeca.glb" if i == 0 else "sanguessuga_gomo.glb"), 1.15 if i == 0 else 1.25 - 0.13 * i)
			add_child(part)
			_parts.append(part)
	else:
		var core: Node3D = Visuals.scene(FOLDER + "brasa_nucleo.glb", 1.15)
		add_child(core)
		_parts.append(core)
		for i in 5:
			var shard: Node3D = Visuals.scene(FOLDER + "brasa_caco.glb", 1.3)
			add_child(shard)
			_shards.append(shard)
		for i in 3:
			var flame: MeshInstance3D = Vfx.flame(core, Vector3((i - 1) * 0.09, 0.02, -0.04), 1.9 if i == 1 else 1.3)
			if flame:
				_parts.append(flame)
		var light := OmniLight3D.new()
		light.light_color = Color("ff7a2e")
		light.light_energy = 1.5
		light.omni_range = 4.5
		core.add_child(light)

## moving 0..1, windup 0..1 (gathering for the blow), leap 0..1.
func animate(delta: float, moving: float, windup: float, leap: float) -> void:
	_time += delta * (2.0 + 7.0 * moving)
	if _death >= 0.0:
		_death += delta
		if kind == "brasa":
			_parts[0].position.y = maxf(0.18, 1.35 - _death * _death * 6.0)
			for shard in _shards:
				shard.visible = _death < 0.3
			for i in range(1, _parts.size()):
				_parts[i].visible = _death < 0.5
		else:
			for i in _parts.size():
				_parts[i].position.y = 0.09
				_parts[i].rotation.z = lerpf(_parts[i].rotation.z, PI * 0.9, minf(1.0, delta * 6.0))
		return
	if kind == "sanguessuga":
		var stretch: float = 1.0 - 0.45 * windup + 0.25 * leap
		for i in _parts.size():
			var wave: float = sin(_time - i * 0.9)
			var arch: float = maxf(0.0, wave) * 0.16 * (0.3 + moving) + windup * 0.32 * sin(PI * clampf(i / 5.0, 0.0, 1.0))
			_parts[i].position = Vector3(sin(_time * 0.6 - i * 0.7) * 0.05, 0.13 + arch + (0.30 * windup if i == 0 else 0.0) + leap * 0.55, (0.42 - i * 0.21) * stretch)
			_parts[i].rotation.x = -0.5 * windup if i == 0 else 0.0
	else:
		_parts[0].position.y = 1.35 + sin(_time * 1.3) * 0.12 + windup * 0.15
		_parts[0].rotation.x = -0.35 * windup
		for i in _shards.size():
			var a: float = _time * (1.2 + 3.0 * windup) + TAU * i / _shards.size()
			var far: float = 0.48 - 0.22 * windup
			_shards[i].position = Vector3(cos(a) * far, 1.35 + sin(a * 2.0 + i) * 0.16, sin(a) * far)
			_shards[i].rotation = Vector3(a, a * 1.3, 0)

func die() -> void:
	if _death < 0.0:
		_death = 0.0
