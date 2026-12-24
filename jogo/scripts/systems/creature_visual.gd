extends Node3D
class_name CreatureVisual
## Monsters without a skeleton, moved by code: the leech (a chain of segments
## that arches as it crawls), the living ember (a burning skull with shards
## turning around it), the mimic (a chest with a hinge and a tongue), the crab
## (six legs and two claws) and the weaver (eight legs that find the ground).

const FOLDER := "res://assets/regioes/bichos/"
const KINDS := ["sanguessuga", "brasa", "mimico", "caranguejo", "tecela"]
var kind: String = ""
var _parts: Array = []
var _shards: Array = []
var _legs: Array = []
var _time: float = randf() * TAU
var _death: float = -1.0
## The mimic before it wakes: an ordinary chest.
var _mask: Node3D
## Metres the mimic's tongue is out of its mouth now (the monster drives it).
var tongue: float = 0.0
## Blow under way ("garra", "martelada", "mordida", "patas", "bote"...): which
## pieces move when it strikes, and which ones hurt (strike_capsules).
var blow: String = ""
## How far into the strike it is now, 0..1.
var _strike: float = 0.0
var _leap: float = 0.0

static func handles(model: String) -> bool:
	return model in KINDS

static func make(model: String) -> CreatureVisual:
	var node := CreatureVisual.new()
	node.kind = model
	node._build()
	return node

func _part(piece: String, factor: float = 1.0, holder: Node3D = self) -> Node3D:
	var node: Node3D = Visuals.scene(FOLDER + piece + ".glb", factor)
	holder.add_child(node)
	return node

func _build() -> void:
	match kind:
		"sanguessuga":
			for i in 6:
				_parts.append(_part("sanguessuga_cabeca" if i == 0 else "sanguessuga_gomo", 1.15 if i == 0 else 1.25 - 0.13 * i))
		"mimico":
			var body: Node3D = _part("mimico_corpo")
			var lid: Node3D = _part("mimico_tampa", 1.0, body)
			lid.position = Vector3(0, 0.42, -0.25)
			var tongue: Node3D = _part("mimico_lingua", 1.0, body)
			tongue.position = Vector3(0, 0.38, 0.0)
			_parts = [body, lid, tongue]
		"caranguejo":
			var shell: Node3D = _part("caranguejo_corpo")
			_parts.append(shell)
			for side in [-1.0, 1.0]:
				for i in 3:
					var leg: Node3D = _part("caranguejo_perna", 1.0, shell)
					leg.position = Vector3(side * 0.33, 0.24, 0.12 - 0.16 * i)
					_legs.append({"node": leg, "side": side, "turn": side * (PI * 0.5 + (i - 1) * 0.45 * 1.0), "phase": i * 2.1 + (0.0 if side > 0 else PI)})
			for side in [-1.0, 1.0]:
				var claw: Node3D = _part("caranguejo_garra", 1.0 if side > 0 else 0.82, shell)
				claw.position = Vector3(side * 0.33, 0.27, 0.22)
				var finger: Node3D = _part("caranguejo_pinca", 1.0, claw)
				finger.position = Vector3(0, 0.075, 0.50)
				_shards.append([claw, finger, side])
		"tecela":
			_parts.append(_part("tecela_corpo"))
			for i in 8:
				var side: float = -1.0 if i < 4 else 1.0
				var row: int = i % 4
				_legs.append({"hip": Vector3(side * 0.13, 0.0, 0.10 - 0.10 * row), "foot": Vector3(side * [0.62, 0.86, 0.84, 0.60][row], 0.0, [0.62, 0.24, -0.26, -0.68][row]), "side": side,
					"thigh": _part("tecela_coxa"), "shin": _part("tecela_canela"), "phase": (row + (0 if side < 0 else 1)) % 2 * PI + row * 0.35})
		_:
			var core: Node3D = _part("brasa_nucleo", 1.15)
			_parts.append(core)
			for i in 5:
				_shards.append(_part("brasa_caco", 1.3))
			for i in 3:
				var flame: MeshInstance3D = Vfx.flame(core, Vector3((i - 1) * 0.09, 0.02, -0.04), 1.9 if i == 1 else 1.3)
				if flame:
					_parts.append(flame)
			var light := OmniLight3D.new()
			light.light_color = Color("ff7a2e")
			light.light_energy = 1.5
			light.omni_range = 4.5
			core.add_child(light)
	animate(0.0, 0.0, 0.0, 0.0)

## The mimic pretends (true) or shows its teeth (false).
func disguise(on: bool) -> void:
	if on and _mask == null:
		_mask = Visuals.scene("res://assets/regioes/bau.glb")
		add_child(_mask)
	if _mask:
		_mask.visible = on
	_parts[0].visible = not on

func breathe(delta: float) -> void:
	# The only sign: every few seconds the lid lifts by a finger.
	_time += delta
	var k: float = maxf(0.0, sin(_time * 1.4) - 0.93) / 0.07
	if _mask:
		_mask.scale = Vector3(1.0 + k * 0.012, 1.0 + k * 0.035, 1.0 + k * 0.012)

## moving 0..1, windup 0..1 (gathering for the blow), leap 0..1, strike 0..1
## (the blow itself: 1 is the claw at its farthest).
func animate(delta: float, moving: float, windup: float, leap: float, strike: float = 0.0) -> void:
	_time += delta * (2.0 + 7.0 * moving)
	_strike = strike
	if _death >= 0.0:
		_death += delta
	match kind:
		"sanguessuga":
			_leech(delta, moving, windup, leap)
		"mimico":
			_mimic(moving, windup, leap)
		"caranguejo":
			_crab(moving, windup)
		"tecela":
			_weaver(moving, windup, leap)
		_:
			_leap = leap
			_ember(windup)

func _leech(delta: float, moving: float, windup: float, leap: float) -> void:
	if _death >= 0.0:
		for i in _parts.size():
			_parts[i].position.y = 0.09
			_parts[i].rotation.z = lerpf(_parts[i].rotation.z, PI * 0.9, minf(1.0, delta * 6.0))
		return
	var stretch: float = 1.0 - 0.45 * windup + 0.25 * leap
	for i in _parts.size():
		var wave: float = sin(_time - i * 0.9)
		var arch: float = maxf(0.0, wave) * 0.16 * (0.3 + moving) + windup * 0.32 * sin(PI * clampf(i / 5.0, 0.0, 1.0))
		# The front half darts out in the bite; the tail holds the ground.
		var dart: float = _strike * 0.42 * clampf(1.0 - i / 4.0, 0.0, 1.0)
		_parts[i].position = Vector3(sin(_time * 0.6 - i * 0.7) * 0.05, 0.13 + arch + (0.30 * windup + 0.22 * _strike if i == 0 else 0.0) + leap * 0.55, (0.42 - i * 0.21) * stretch + dart)
		_parts[i].rotation.x = -0.5 * windup + 0.3 * _strike if i == 0 else 0.0

func _ember(windup: float) -> void:
	if _death >= 0.0:
		_parts[0].position.y = maxf(0.18, 1.35 - _death * _death * 6.0)
		for shard in _shards:
			shard.visible = _death < 0.3
		for i in range(1, _parts.size()):
			_parts[i].visible = _death < 0.5
		return
	_parts[0].position.y = 1.35 + sin(_time * 1.3) * 0.12 + windup * 0.15 - 0.25 * _leap
	_parts[0].rotation.x = -0.35 * windup + 0.4 * _leap
	for i in _shards.size():
		var a: float = _time * (1.2 + 3.0 * windup) + TAU * i / _shards.size()
		var far: float = 0.48 - 0.22 * windup
		_shards[i].position = Vector3(cos(a) * far, 1.35 + sin(a * 2.0 + i) * 0.16, sin(a) * far)
		_shards[i].rotation = Vector3(a, a * 1.3, 0)

func _mimic(moving: float, windup: float, leap: float) -> void:
	var body: Node3D = _parts[0]
	var lid: Node3D = _parts[1]
	var flesh: Node3D = _parts[2]
	if _death >= 0.0:
		var k: float = minf(1.0, _death * 2.5)
		body.position.y = 0.06
		body.rotation = Vector3(0, 0, 0.12 * k)
		lid.rotation.x = -2.3 * k
		flesh.scale = Vector3(1, 1, 0.75)
		flesh.rotation.x = 0.35 * k
		return
	var hop: float = absf(sin(_time * 0.9)) * moving
	body.position = Vector3(0, 0.09 + hop * 0.20 + leap * 0.45 + 0.10 * _strike, 0.34 * _strike - 0.12 * windup)
	body.rotation.x = 0.16 * sin(_time * 0.9) * moving - 0.35 * windup + 0.30 * leap + 0.28 * _strike
	body.rotation.z = 0.05 * sin(_time * 0.45) * moving
	var open: float = 0.32 + 0.14 * sin(_time * 1.1) + 0.95 * windup + 0.85 * leap + (0.9 if tongue > 0.0 else 0.0)
	lid.rotation.x = -open * (1.0 - 0.95 * _strike)
	var out: float = 1.0 if tongue > 0.0 else 0.0
	flesh.scale = Vector3(1, 1, tongue if tongue > 0.0 else 0.62 + 0.06 * sin(_time * 2.3))
	flesh.rotation = Vector3((0.10 + 0.08 * sin(_time * 1.7)) * (1.0 - out), 0.20 * sin(_time * 1.3) * (1.0 - out), 0)

func _crab(moving: float, windup: float) -> void:
	var shell: Node3D = _parts[0]
	if _death >= 0.0:
		var k: float = minf(1.0, _death * 2.2)
		shell.rotation.z = PI * smoothstep(0.0, 1.0, k)
		shell.position.y = 0.62 * k + sin(PI * k) * 0.35
		for leg in _legs:
			leg["node"].rotation = Vector3(-0.9 * k + sin(_death * 14.0 + leg["phase"]) * 0.12 * maxf(0.0, 1.5 - _death), leg["turn"], 0)
		return
	shell.position.y = 0.05 + 0.02 * sin(_time * 2.0) - 0.05 * windup
	shell.rotation.z = 0.04 * sin(_time) * moving
	shell.rotation.x = -0.16 * windup
	for leg in _legs:
		var w: float = _time * 1.6 + leg["phase"]
		leg["node"].rotation = Vector3(-maxf(0.0, sin(w)) * 0.45 * moving, leg["turn"] + cos(w) * 0.30 * moving, 0)
	var hammer: bool = blow == "martelada"
	for entry in _shards:
		var side: float = entry[2]
		var idle: float = sin(_time * 0.7 + side)
		if hammer and side > 0.0:
			# The big claw goes up closed and comes down like a mallet.
			entry[0].rotation = Vector3(-0.10 - 1.25 * windup + 0.32 * _strike + 0.05 * idle, side * (0.10 - 0.18 * _strike), 0)
			entry[0].position.z = 0.22 + 0.24 * _strike
			entry[1].rotation.x = -0.10
			continue
		var share: float = 0.25 if hammer else 1.0
		entry[0].rotation = Vector3(-0.10 - 0.55 * windup * share + 0.12 * _strike * share + 0.05 * idle, side * (0.10 + 0.65 * windup * share - 0.40 * _strike * share), 0)
		entry[0].position.z = 0.22 + 0.24 * _strike * share
		entry[1].rotation.x = -(0.18 + 0.12 * maxf(0.0, idle) + 0.65 * windup * share) * (1.0 - _strike * share)

func _weaver(moving: float, windup: float, leap: float) -> void:
	var body: Node3D = _parts[0]
	var k: float = minf(1.0, _death * 2.0) if _death >= 0.0 else 0.0
	var height: float = lerpf(0.66 + 0.03 * sin(_time * 1.1) - 0.24 * windup + 0.55 * leap, 0.26, k)
	body.position = Vector3(0, height, -0.12 * windup + 0.10 * _strike)
	body.rotation = Vector3(-0.30 * windup + 0.25 * leap, 0, 0.35 * k)
	for leg in _legs:
		var w: float = _time * 1.25 + leg["phase"]
		var foot: Vector3 = leg["foot"]
		foot += Vector3(0, maxf(0.0, sin(w)) * 0.22, cos(w) * 0.20) * moving
		if windup > 0.0 and absf(foot.z) > 0.55 and foot.z > 0.0:
			# The front pair rises before the blow.
			foot += Vector3(-leg["side"] * 0.15, 0.85, 0.05) * windup
		if _strike > 0.0 and foot.z > 0.55:
			# And stabs down ahead of it.
			foot = foot.lerp(Vector3(leg["side"] * 0.16, 0.30, 1.02), _strike)
		foot.y += leap * 0.35
		foot = foot.lerp(Vector3(leg["side"] * 0.24, 0.42, foot.z * 0.35), k)
		_limb(body.transform * Vector3(leg["hip"]), foot, leg["thigh"], leg["shin"])

## Two bones from the hip to the foot, with the knee high.
func _limb(hip: Vector3, foot: Vector3, thigh: Node3D, shin: Node3D) -> void:
	const A := 0.40
	const B := 0.60
	var line: Vector3 = foot - hip
	var d: float = clampf(line.length(), absf(A - B) + 0.02, A + B - 0.01)
	var along: Vector3 = line.normalized()
	var x: float = (A * A - B * B + d * d) / (2.0 * d)
	var up: Vector3 = (Vector3.UP - along * along.y).normalized()
	var knee: Vector3 = hip + along * x + up * sqrt(maxf(0.0, A * A - x * x))
	_aim(thigh, hip, knee)
	_aim(shin, knee, hip + along * d)

static func _aim(node: Node3D, from: Vector3, to: Vector3) -> void:
	var way: Vector3 = (to - from).normalized()
	node.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT, true), from)

func die() -> void:
	if _death < 0.0:
		_death = 0.0
		if _mask:
			disguise(false)

## The pieces that hurt now, as [a, b, radius] in the world, where the animation
## has them: claws closing, jaws, the front legs, the head in a leap, the tongue.
func strike_capsules() -> Array:
	var size: float = scale.x
	var out: Array = []
	match kind:
		"sanguessuga":
			out.append(_piece(_parts[0], Vector3(0, 0, -0.18), Vector3(0, 0, 0.20), 0.15 * size))
			out.append([_parts[1].global_position, _parts[2].global_position, 0.15 * size])
		"mimico":
			var body: Node3D = _parts[0]
			if tongue > 0.0:
				out.append([body.global_transform * Vector3(0, 0.38, 0.2), _parts[2].global_transform * Vector3(0, 0, 0.93), 0.11 * size])
			else:
				out.append(_piece(body, Vector3(-0.36, 0.42, 0.20), Vector3(0.36, 0.42, 0.20), 0.16 * size))
				out.append(_piece(_parts[1], Vector3(-0.34, 0.04, 0.42), Vector3(0.34, 0.04, 0.42), 0.13 * size))
		"caranguejo":
			for entry in _shards:
				if blow != "martelada" or entry[2] > 0.0:
					out.append(_piece(entry[0], Vector3(0, 0, 0.12), Vector3(0, 0.01, 0.70), 0.13 * size * entry[0].scale.x))
		"tecela":
			if blow == "patas":
				for leg in _legs:
					if leg["foot"].z > 0.55:
						out.append(_piece(leg["shin"], Vector3(0, 0, 0.05), Vector3(0, 0, 0.58), 0.07 * size))
			else:
				out.append(_piece(_parts[0], Vector3(0, -0.02, -0.10), Vector3(0, -0.06, 0.24), 0.24 * size))
		_:
			out.append(_piece(_parts[0], Vector3(0, -0.06, 0), Vector3(0, 0.22, 0), 0.27 * size))
	return out

## Where the warning of a blow shines: the tip of what will strike.
func strike_point() -> Vector3:
	var caps: Array = strike_capsules()
	return global_position + Vector3(0, 0.6, 0) if caps.is_empty() else caps[-1][1]

static func _piece(node: Node3D, a: Vector3, b: Vector3, radius: float) -> Array:
	return [node.global_transform * a, node.global_transform * b, radius]
