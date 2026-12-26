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
## The gathering and the leap as shown: they never snap back in one frame.
var _raise: float = 0.0
var _air: float = 0.0
## The ember: angle of its shards, how much it leans into its flight, its light.
var _turn: float = 0.0
var _drift: float = 0.0
var _glow: OmniLight3D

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
			_glow = light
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
	if delta > 0.0:
		# The blow itself keeps the clock of its hitbox.
		_raise = windup if windup > _raise or strike > 0.0 else move_toward(_raise, windup, delta * 9.0)
		_air = move_toward(_air, leap, delta * 9.0)
		windup = _raise
		leap = _air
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
			_turn += delta * (1.2 * (2.0 + 7.0 * moving) * 0.5 + 9.0 * windup)
			_drift = move_toward(_drift, moving, delta * 4.0)
			_ember(windup)

## Half length of each piece of the leech, from the head to the tail.
const LEECH := [0.27, 0.155, 0.137, 0.119, 0.101, 0.083]

## The body is one curve: the head goes ahead and each segment hangs on to the
## one before it, turned along the way, so that it never comes apart.
func _leech(delta: float, moving: float, windup: float, leap: float) -> void:
	if _death >= 0.0:
		# It turns over, writhes for a moment and goes flat.
		var fall: float = smoothstep(0.0, 0.35, _death)
		var writhe: float = maxf(0.0, 1.0 - _death / 0.9)
		var at := Vector3(0, 0.12, 0.40)
		for i in _parts.size():
			var yaw: float = 0.55 * sin(i * 1.3 + 0.6) * fall + 0.5 * writhe * sin(_death * 19.0 - i * 1.1)
			var way := Vector3(sin(yaw), 0, cos(yaw))
			if i > 0:
				at -= way * LEECH[i] * 0.85
			_parts[i].basis = Basis.looking_at(way, Vector3.UP, true) * Basis(Vector3.BACK, PI * 0.9 * fall) * Basis.from_scale(_leech_size(i) * Vector3(1.0 + 0.12 * fall, 1.0 - 0.22 * fall, 1.0))
			_parts[i].position = at + Vector3(0, writhe * 0.10 * absf(sin(_death * 13.0 - i * 0.9)) - 0.02 * i * 0.5, 0)
			at -= way * LEECH[i] * 0.85
		return
	# Crawling, a hump runs from the tail to the head and the body gathers and stretches.
	var pull: float = 0.5 + 0.5 * sin(_time)
	var head := Vector3(sin(_time * 0.6) * 0.05, 0.14 + 0.05 * moving * pull + 0.34 * windup + 0.20 * _strike + 0.55 * leap,
		0.42 - 0.16 * moving * (1.0 - pull) - 0.24 * windup + 0.40 * _strike + 0.10 * leap)
	var nose: float = -0.45 * windup + 0.42 * _strike - 0.25 * leap + 0.10 * sin(_time * 0.8)
	var at: Vector3 = head
	var pitch: float = nose
	for i in _parts.size():
		var ground: float = _leech_size(i).y * 0.125 + leap * (0.55 - 0.05 * i) + 0.02
		if i > 0:
			# Towards the ground, over the hump of the crawl.
			var hump: float = maxf(0.0, sin(_time + i * 1.0)) * 0.20 * moving * sin(PI * i / 5.0) + 0.16 * windup * sin(PI * clampf((i - 0.5) / 4.0, 0.0, 1.0)) + 0.03 * maxf(0.0, sin(_time - i * 0.9))
			var goal: float = ground + hump
			var long: float = LEECH[i] * 2.0 * 0.86
			var lift: float = clampf((at.y - goal) / long, -0.92, 0.92)
			var yaw: float = 0.16 * sin(_time * 0.6 - i * 0.7)
			var flat: float = sqrt(1.0 - lift * lift)
			var way := Vector3(sin(yaw) * flat, lift, cos(yaw) * flat)
			_parts[i].basis = Basis.looking_at(way, Vector3.UP, true) * Basis.from_scale(_leech_size(i) * Vector3(1, 1, 1.0 + 0.12 * _strike))
			_parts[i].position = at - way * long * 0.5
			at -= way * long
		else:
			_parts[0].basis = Basis(Vector3.RIGHT, pitch) * Basis.from_scale(_leech_size(0))
			_parts[0].position = head
			at = head - _parts[0].basis.orthonormalized().z * LEECH[0] * 0.80

func _leech_size(i: int) -> Vector3:
	return Vector3.ONE * (1.15 if i == 0 else 1.25 - 0.13 * i)

func _ember(windup: float) -> void:
	var core: Node3D = _parts[0]
	if _death >= 0.0:
		# It drops, bounces twice, rolls onto its side and goes out.
		var fall: float = 0.42
		var y: float = 1.35 - 1.17 * pow(_death / fall, 2.0) if _death < fall else 0.18 + 0.24 * absf(sin((_death - fall) * 9.0)) * exp(-(_death - fall) * 5.0)
		core.position = Vector3(0.22 * smoothstep(fall, 1.1, _death), y, 0.10 * smoothstep(0.0, 0.8, _death))
		core.rotation = Vector3(0.5 * smoothstep(0.0, fall, _death), 0, -1.25 * smoothstep(fall, 1.1, _death))
		for i in _shards.size():
			var a: float = TAU * i / _shards.size()
			var t: float = _death
			_shards[i].position = Vector3(cos(a) * (0.48 + 0.9 * minf(t, 0.55)), maxf(0.05, 1.35 + 0.5 * t - 5.0 * t * t), sin(a) * (0.48 + 0.9 * minf(t, 0.55)))
			_shards[i].rotation += Vector3(0.21, 0.13, 0) * maxf(0.0, 0.55 - t)
		var fire: float = 1.0 - smoothstep(0.25, 0.95, _death)
		for i in range(1, _parts.size()):
			_parts[i].visible = fire > 0.02
			_parts[i].transparency = 1.0 - fire
		if _glow:
			_glow.light_energy = 0.25 + 1.25 * fire
		_upright(0.02)
		return
	core.position = Vector3(0, 1.35 + sin(_time * 1.3) * 0.12 + windup * 0.15 - 0.25 * _leap, -0.16 * windup + 0.06 * _leap)
	core.rotation = Vector3(-0.35 * windup + 0.24 * _leap + 0.16 * _drift, 0.10 * sin(_time * 0.5), 0.08 * sin(_time * 0.9))
	for i in _shards.size():
		var a: float = _turn + TAU * i / _shards.size()
		var far: float = 0.48 - 0.22 * windup + 0.10 * _leap
		_shards[i].position = Vector3(cos(a) * far, core.position.y + sin(a * 2.0 + i) * 0.16, core.position.z + sin(a) * far - 0.14 * _leap)
		_shards[i].rotation = Vector3(a, a * 1.3, 0)
	_upright(0.10 + 0.08 * _drift + 0.10 * _leap)

## Fire always goes up, and stays behind the face however the skull leans.
func _upright(behind: float) -> void:
	var back: Basis = _parts[0].basis.orthonormalized().inverse()
	for i in range(1, _parts.size()):
		var flame: Node3D = _parts[i]
		if not flame.has_meta("casa"):
			flame.set_meta("casa", flame.position)
		flame.transform = Transform3D(back.scaled(flame.scale), back * ((flame.get_meta("casa") as Vector3) + Vector3(0, 0, -behind)))

func _mimic(moving: float, windup: float, leap: float) -> void:
	var body: Node3D = _parts[0]
	var lid: Node3D = _parts[1]
	var flesh: Node3D = _parts[2]
	if _death >= 0.0:
		# One last hop, then it lands on its back legs and the lid falls open.
		var k: float = minf(1.0, _death * 2.5)
		var hit: float = maxf(0.0, _death - 0.4)
		body.scale = Vector3.ONE
		body.position = Vector3(0, 0.02 + 0.16 * sin(PI * k) + 0.05 * exp(-hit * 7.0) * absf(sin(hit * 14.0)) * k, 0)
		body.rotation = Vector3(-0.22 * sin(PI * k), 0, 0.05 * exp(-hit * 5.0) * sin(hit * 18.0))
		lid.rotation.x = -2.3 * k * k + 0.35 * exp(-hit * 5.0) * absf(sin(hit * 11.0)) * float(k >= 1.0)
		flesh.scale = Vector3(1, 1, 0.75)
		flesh.rotation.x = 0.35 * k
		return
	var hop: float = absf(sin(_time * 0.9)) * moving
	body.position = Vector3(0, 0.09 + hop * 0.20 + leap * 0.45 + 0.10 * _strike, 0.34 * _strike - 0.12 * windup)
	body.rotation.x = 0.16 * sin(_time * 0.9) * moving - 0.35 * windup + 0.30 * leap + 0.28 * _strike
	body.rotation.z = 0.05 * sin(_time * 0.45) * moving
	# Wood that gives a little: flat when it lands or gathers, long in the air.
	var squash: float = 0.10 * moving * (1.0 - smoothstep(0.0, 0.45, hop)) + 0.07 * windup - 0.07 * leap - 0.04 * hop
	body.scale = Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5)
	var open: float = 0.32 + 0.14 * sin(_time * 1.1) + 0.95 * windup + 0.85 * leap + (0.9 if tongue > 0.0 else 0.0)
	lid.rotation.x = -open * (1.0 - 0.95 * _strike)
	var out: float = 1.0 if tongue > 0.0 else 0.0
	flesh.scale = Vector3(1, 1, tongue if tongue > 0.0 else 0.62 + 0.06 * sin(_time * 2.3))
	flesh.rotation = Vector3((0.10 + 0.08 * sin(_time * 1.7)) * (1.0 - out), 0.20 * sin(_time * 1.3) * (1.0 - out), 0)

func _crab(moving: float, windup: float) -> void:
	var shell: Node3D = _parts[0]
	if _death >= 0.0:
		# The legs push it over, it falls on its shell, rocks and curls up.
		var k: float = clampf(_death / 0.62, 0.0, 1.0)
		var rest: float = maxf(0.0, _death - 0.62)
		shell.rotation = Vector3(0, 0, PI * smoothstep(0.0, 1.0, k) + 0.22 * exp(-rest * 3.5) * sin(rest * 11.0))
		shell.position.y = 0.05 + 0.50 * smoothstep(0.0, 1.0, k) + sin(PI * k) * 0.34
		var curl: float = smoothstep(0.35, 1.3, _death)
		for leg in _legs:
			leg["node"].rotation = Vector3(-0.25 * k + 0.75 * curl + sin(_death * 16.0 + leg["phase"]) * 0.30 * k * maxf(0.0, 1.0 - _death / 1.4), leg["turn"], 0)
		for entry in _shards:
			entry[0].rotation = Vector3(0.35 * curl, entry[2] * (0.10 - 0.5 * curl), 0)
			entry[1].rotation.x = -0.45 * (1.0 - curl)
		return
	var sink: float = 0.06 * windup - 0.02 * _strike
	shell.position = Vector3(0, 0.08 + 0.02 * sin(_time * (2.0 if moving < 0.3 else 3.2)) - sink, -0.08 * windup + 0.10 * _strike)
	shell.rotation = Vector3(-0.16 * windup + 0.12 * _strike, 0.05 * sin(_time * 1.6) * moving, 0.05 * sin(_time * 1.6 + 0.8) * moving)
	for leg in _legs:
		var w: float = _time * 1.6 + leg["phase"]
		leg["node"].rotation = Vector3(-maxf(0.0, sin(w)) * 0.55 * moving - sink * 2.2, leg["turn"] + leg["side"] * cos(w) * 0.34 * moving, 0)
	var hammer: bool = blow == "martelada"
	for entry in _shards:
		var side: float = entry[2]
		var idle: float = sin(_time * 0.7 + side)
		if hammer and side > 0.0:
			# The big claw goes up closed and comes down like a mallet.
			entry[0].rotation = Vector3(-0.10 - 1.25 * windup + 0.18 * _strike + 0.05 * idle, side * (0.10 - 0.18 * _strike), 0)
			entry[0].position.z = 0.22 + 0.24 * _strike
			entry[1].rotation.x = -0.10
			continue
		var share: float = 0.25 if hammer else 1.0
		entry[0].rotation = Vector3(-0.10 - 0.55 * windup * share - 0.04 * _strike * share + 0.05 * idle, side * (0.10 + 0.65 * windup * share - 0.40 * _strike * share), 0)
		entry[0].position.z = 0.22 + 0.24 * _strike * share
		entry[1].rotation.x = -(0.18 + 0.12 * maxf(0.0, idle) + 0.65 * windup * share) * (1.0 - _strike * share)

func _weaver(moving: float, windup: float, leap: float) -> void:
	var body: Node3D = _parts[0]
	var k: float = minf(1.0, _death * 2.0) if _death >= 0.0 else 0.0
	var height: float = lerpf(0.66 + 0.03 * sin(_time * 1.1) - 0.24 * windup + 0.55 * leap, 0.26, k)
	body.position = Vector3(0, height, -0.12 * windup + 0.10 * _strike)
	body.rotation = Vector3(-0.30 * windup + 0.25 * leap + 0.03 * sin(_time * 0.8), 0.05 * sin(_time * 1.25) * moving, 0.35 * k + 0.04 * sin(_time * 1.25 + 0.7) * moving)
	if _death > 0.5:
		body.position.y += 0.05 * exp(-(_death - 0.5) * 6.0) * absf(sin((_death - 0.5) * 16.0))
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
		if leap > 0.0:
			# In the air: the front legs reach out and the others trail behind.
			var reach: Vector3 = Vector3(foot.x * 0.75, height + 0.12, foot.z + 0.42) if foot.z > 0.4 else Vector3(foot.x * 0.90, height - 0.34, foot.z - 0.34)
			foot = foot.lerp(reach, clampf(leap * 1.4, 0.0, 1.0))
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
