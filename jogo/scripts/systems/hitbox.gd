extends RefCounted
class_name Hitbox
## The shapes of a blow: what the weapon, the fist and the claw are made of
## (shape, measured from the model's vertices), where the attack animation takes
## them (Track) and the bodies they touch. Everything is a capsule: two ends and
## a radius. Swing moves the shapes along the blow; nothing here decides who is
## hit by distance, circle or cone.

const PLAYER_RADIUS := 0.33
const PLAYER_HEIGHT := 1.75
## Share of the collision radius that counts as flesh: the collider keeps
## monsters apart, the body a blade touches is a little slimmer.
const FLESH := 0.95
## A blade is never thinner than this (m), so a graze reads as a hit.
const THIN := 0.05
const THICK := 0.24
## The fist, from the wrist on, in the frame of the forearm (+Y to the knuckles).
const FIST := [[Vector3(0, -0.04, 0), Vector3(0, 0.12, 0), 0.11, false]]
## The claw of a monster of size 1, in the same frame.
const CLAW := [[Vector3(0, -0.10, 0), Vector3(0, 0.32, 0), 0.14, false]]
## What the shaft of a hammer or a spear does: a share of the damage, no wound.
## It shoves whoever got inside the reach of the head.
const SHAFT_DAMAGE := 0.4
## Weapons that cut from guard to tip; the others have a shaft and a head.
const BLADED := ["espada", "rapieira", "adaga"]
## How thick the edge usually is, by style (for models that grow with "forma").
const RADIUS := {"slash": 0.06, "thrust": 0.06, "smash": 0.13, "punhos": 0.11}
## Bodies that are not a standing person, by model, in the monster's space
## (x to its left, z forward, metres at scale 1; they turn with it):
## [x1, y1, z1, x2, y2, z2, radius]. "corpo" in inimigos.json comes first.
const BODIES := {
	"caranguejo": [[-0.24, 0.30, 0.0, 0.24, 0.30, 0.0, 0.26], [-0.52, 0.18, 0.0, 0.52, 0.18, 0.0, 0.12]],
	"tecela": [[0.0, 0.66, 0.16, 0.0, 0.70, -0.38, 0.24], [-0.62, 0.30, 0.0, 0.62, 0.30, 0.0, 0.14]],
	"mimico": [[-0.26, 0.30, 0.0, 0.26, 0.30, 0.0, 0.30], [-0.24, 0.62, 0.0, 0.24, 0.62, 0.0, 0.22]],
	"sanguessuga": [[0.0, 0.20, 0.40, 0.0, 0.18, -0.55, 0.19]],
	"brasa": [[0.0, 1.22, 0.0, 0.0, 1.50, 0.0, 0.36]],
}

static var _shapes: Dictionary = {}
static var _tracks: Dictionary = {}

# --- capsules ------------------------------------------------------------------

## Closest points of segments p1-q1 and p2-q2, as (share of the first, share of
## the second) (Ericson, Real-Time Collision Detection 5.1.9).
static func closest(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Vector2:
	var d1: Vector3 = q1 - p1
	var d2: Vector3 = q2 - p2
	var r: Vector3 = p1 - p2
	var a: float = d1.dot(d1)
	var e: float = d2.dot(d2)
	var f: float = d2.dot(r)
	if a <= 1e-9 and e <= 1e-9:
		return Vector2.ZERO
	if a <= 1e-9:
		return Vector2(0.0, clampf(f / e, 0.0, 1.0))
	var c: float = d1.dot(r)
	if e <= 1e-9:
		return Vector2(clampf(-c / a, 0.0, 1.0), 0.0)
	var b: float = d1.dot(d2)
	var denom: float = a * e - b * b
	var s: float = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom > 1e-9 else 0.0
	var t: float = (b * s + f) / e
	if t < 0.0:
		return Vector2(clampf(-c / a, 0.0, 1.0), 0.0)
	if t > 1.0:
		return Vector2(clampf((b - c) / a, 0.0, 1.0), 1.0)
	return Vector2(s, t)

static func segment_distance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var at: Vector2 = closest(p1, q1, p2, q2)
	return p1.lerp(q1, at.x).distance_to(p2.lerp(q2, at.y))

## A capsule [a, b, radius] touches another.
static func touches(capsule: Array, body: Array) -> bool:
	return segment_distance(capsule[0], capsule[1], body[0], body[1]) <= float(capsule[2]) + float(body[2])

## Where they touch, on the skin of the body (null when they do not).
static func contact(capsule: Array, body: Array) -> Variant:
	var at: Vector2 = closest(capsule[0], capsule[1], body[0], body[1])
	var mine: Vector3 = (capsule[0] as Vector3).lerp(capsule[1], at.x)
	var its: Vector3 = (body[0] as Vector3).lerp(body[1], at.y)
	var gap: float = mine.distance_to(its)
	if gap > float(capsule[2]) + float(body[2]):
		return null
	return its if gap < 0.001 else its + (mine - its) * minf(1.0, float(body[2]) / gap)

# --- bodies --------------------------------------------------------------------

## The body of a monster as capsules in the world.
static func enemy_body(enemy) -> Array:
	var at: Vector3 = enemy.global_position
	if enemy.visual:
		# The body is where the model is, also while it throws itself into a blow.
		at += Vector3(enemy.visual.position.x, 0, enemy.visual.position.z)
	var r: float = float(enemy.stats.get("radius", 0.4))
	if enemy.down or TechniqueMoves.fallen(enemy):
		return [[at + Vector3(0, r, 0), at + Vector3(0, maxf(r, 0.75 - r), 0), r]]
	var size: float = float(enemy.stats.get("scale", 1.0))
	var list: Array = enemy.stats.get("corpo", BODIES.get(str(enemy.stats.get("model", "")), []))
	if list.is_empty():
		var h: float = maxf(1.72 * size, r * 2.0 + 0.1)
		r *= FLESH
		return [[at + Vector3(0, r, 0), at + Vector3(0, h - r, 0), r]]
	var turned := Basis(Vector3.UP, enemy.visual.rotation.y if enemy.visual else 0.0)
	# The creature's leap and hop move the whole body up.
	if enemy.creature and enemy.leaping:
		at.y += 0.45 * size
	var out: Array = []
	for c in list:
		out.append([at + turned * Vector3(c[0], c[1], c[2]) * size, at + turned * Vector3(c[3], c[4], c[5]) * size, float(c[6]) * size])
	return out

## A body lower than this (m) is easier to hit from above: its capsules also
## count LOW_ROOM higher, and are LOW_SIDE thicker.
const LOW := 1.15
const LOW_ROOM := 0.28
const LOW_SIDE := 0.06

static func top_of(body: Array) -> float:
	var high: float = -INF
	for c in body:
		high = maxf(high, maxf(c[0].y, c[1].y) + float(c[2]))
	return high

## Is the body all below the waist, or all above the chest?
static func low_or_high(enemy) -> bool:
	var body: Array = enemy_body(enemy)
	var bottom: float = INF
	for c in body:
		bottom = minf(bottom, minf(c[0].y, c[1].y) - float(c[2]))
	return top_of(body) - enemy.global_position.y <= LOW or bottom - enemy.global_position.y > 0.9

## The body the adventurer's blows look for: the monster's own, with some room
## over the low ones (leech, crab, chest, spider, whoever is on the ground).
static func hurt_body(enemy) -> Array:
	var body: Array = enemy_body(enemy)
	if top_of(body) - enemy.global_position.y > LOW:
		return body
	var out: Array = []
	for c in body:
		out.append([c[0], c[1], float(c[2]) + LOW_SIDE])
		out.append([c[0] + Vector3(0, LOW_ROOM, 0), c[1] + Vector3(0, LOW_ROOM, 0), float(c[2]) + LOW_SIDE])
	return out

## A touch in that room is shown on the back of the monster.
static func on_skin(enemy, point: Vector3) -> Vector3:
	return Vector3(point.x, minf(point.y, top_of(enemy_body(enemy))), point.z)

## The adventurer is one capsule.
static func player_body(player) -> Array:
	var at: Vector3 = player.global_position
	return [at + Vector3(0, PLAYER_RADIUS, 0), at + Vector3(0, PLAYER_HEIGHT - PLAYER_RADIUS, 0), PLAYER_RADIUS]

## The capsules of whoever it is.
static func body_of(target) -> Array:
	return [player_body(target)] if target is DungeonPlayer else enemy_body(target)

## Farthest a body goes from its centre on the ground: whoever is beyond this
## plus the weapon's reach is dropped before any capsule is measured.
static func body_reach(target) -> float:
	if target is DungeonPlayer:
		return PLAYER_RADIUS
	var size: float = float(target.stats.get("scale", 1.0))
	var far: float = float(target.stats.get("radius", 0.4))
	for c in target.stats.get("corpo", BODIES.get(str(target.stats.get("model", "")), [])):
		far = maxf(far, (maxf(Vector2(c[0], c[2]).length(), Vector2(c[3], c[5]).length()) + float(c[6])) * size)
	if target.visual:
		far += Vector2(target.visual.position.x, target.visual.position.z).length()
	return far

# --- what strikes --------------------------------------------------------------

## The capsules of an item, measured once from its vertices: [a, b, radius,
## shaft], in the space of the weapon in the hand (grip at the origin, tip
## toward +Y). A blade counts from the guard up; hammers, axes, scythes and
## poles have the head apart from the shaft (shaft = true). "" is the fist.
static func shape(item: String) -> Array:
	if item == "" or not Items.DATA.has(item):
		return FIST
	if not _shapes.has(item):
		_shapes[item] = _measure(item)
	return _shapes[item]

## The point of the shape farthest up the weapon (m from the grip).
static func top(item: String) -> float:
	var y: float = 0.0
	for c in shape(item):
		y = maxf(y, maxf(c[0].y, c[1].y) + float(c[2]))
	return y

## The stretch of the weapon ahead of the hand: (0, top).
static func extent(item: String) -> Vector2:
	return Vector2(0.0, top(item))

## What techniques, objects and perks change in the shape, in metres:
## x = added to the tip ("forma": {"comprimento"}; without it, what "range" has
## above the bare weapon), y = added to the radius ("forma": {"largura"}).
static func extras(base: Dictionary, weapon: Dictionary) -> Vector2:
	var form: Dictionary = weapon.get("forma", {})
	var more: float = maxf(0.0, float(weapon.get("range", 0.0)) - float(base.get("range", 0.0)))
	return Vector2(float(form.get("comprimento", more)), float(form.get("largura", 0.0)))

## The shape after those changes: a longer weapon stretches from the hand, a
## wider one gets thicker (the shaft does not).
static func shape_with(item: String, extra: Vector2) -> Array:
	var list: Array = shape(item)
	if extra == Vector2.ZERO:
		return list
	var height: float = top(item)
	var longer: float = maxf(0.2, (height + extra.x) / maxf(0.05, height))
	var out: Array = []
	for c in list:
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		out.append([Vector3(a.x, a.y * longer, a.z), Vector3(b.x, b.y * longer, b.z), float(c[2]) if c[3] else maxf(0.02, float(c[2]) + extra.y), c[3]])
	return out

static func _scale(item: String, data: Dictionary) -> Vector3:
	if Visuals.has_custom_model(item):
		return Vector3.ONE * float(data.get("escala_modelo", 1.0))
	if data.has("escala_mao") and not data.has("blocks"):
		return Vector3(data["escala_mao"][0], data["escala_mao"][1], data["escala_mao"][2])
	return Vector3.ONE

## Points over the surface of the model. Big faces get points inside, so a low
## poly blade (a tip and a guard) is measured along all its length.
static func _surface(item: String) -> PackedVector3Array:
	const FINE := 0.05
	const MOST := 1500
	var out := PackedVector3Array()
	var model: Node3D = Visuals.item_model(item)
	var size: Vector3 = _scale(item, Items.DATA[item])
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null:
			continue
		var t := Transform3D.IDENTITY
		var walk: Node = m
		while walk != null and walk != model:
			t = walk.transform * t
			walk = walk.get_parent()
		t = Transform3D(Basis.from_scale(size), Vector3.ZERO) * t
		for s in m.mesh.get_surface_count():
			var data: Array = m.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = t * (data[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var index: PackedInt32Array = data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vertices.size()))
			@warning_ignore("integer_division")
			var step: int = maxi(1, index.size() / 3 / MOST) * 3
			for i in range(0, index.size() - 2, step):
				var a: Vector3 = vertices[index[i]]
				var b: Vector3 = vertices[index[i + 1]]
				var c: Vector3 = vertices[index[i + 2]]
				var n: int = clampi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / FINE), 1, 40)
				for u in n + 1:
					for v in (n + 1 - u if n < 4 else 2):
						# Long slivers: only their edges and the middle line.
						var ku: float = float(u) / n
						var kv: float = float(v) / n if n < 4 else (1.0 - ku) * v
						out.append(a + (b - a) * ku + (c - a) * kv)
					if n >= 4:
						out.append(b.lerp(c, float(u) / n))
	model.free()
	return out

static func bladed(item: String) -> bool:
	return Items.DATA[item].get("proficiencias", []).any(func(b): return b in BLADED)

static func _measure(item: String) -> Array:
	var points: PackedVector3Array = _surface(item)
	if points.size() < 8:
		return [[Vector3.ZERO, Vector3(0, 0.8, 0), 0.06, false]]
	return _blade(points) if bladed(item) else _headed(points)

const BINS := 32

## From the guard (the widest stretch near the hand) to the tip.
static func _blade(points: PackedVector3Array) -> Array:
	var high: float = 0.0
	for p in points:
		high = maxf(high, p.y)
	var wide := PackedFloat32Array()
	wide.resize(BINS)
	for p in points:
		if p.y >= 0.0:
			var i: int = mini(BINS - 1, int(p.y / high * BINS))
			wide[i] = maxf(wide[i], Vector2(p.x, p.z).length())
	var usual: Array = Array(wide.slice(BINS / 2))
	usual.sort()
	var normal: float = usual[usual.size() / 2]
	var guard: int = 2
	for i in range(0, int(BINS * 0.45)):
		if wide[i] > wide[guard]:
			guard = i
	var start: int = guard + 1
	while start < int(BINS * 0.45) and wide[start] > maxf(normal * 1.5, wide[guard] * 0.6):
		start += 1
	var from: float = high * start / BINS
	var edge := PackedVector3Array()
	for p in points:
		if p.y >= from:
			edge.append(p)
	return _cells(edge, Vector3.UP, 0.30, 4)

## The shaft from the hand to the head, and the head by itself.
static func _headed(points: PackedVector3Array) -> Array:
	var high: float = 0.0
	var low: float = 0.0
	for p in points:
		high = maxf(high, p.y)
		low = minf(low, p.y)
	# The line of the shaft, from the middle of each stretch of its lower part.
	var middle: Array = []
	for i in 8:
		var from: float = lerpf(low, high * 0.5, i / 8.0)
		var to: float = lerpf(low, high * 0.5, (i + 1) / 8.0)
		var xs: Array = []
		var zs: Array = []
		for p in points:
			if p.y >= from and p.y < to:
				xs.append(p.x)
				zs.append(p.z)
		if xs.size() > 3:
			xs.sort()
			zs.sort()
			middle.append(Vector3(xs[xs.size() / 2], (from + to) * 0.5, zs[zs.size() / 2]))
	var foot: Vector3 = Vector3(0, low, 0)
	var way: Vector3 = Vector3.UP
	if middle.size() >= 2:
		var half: int = middle.size() / 2
		var first := Vector3.ZERO
		var last := Vector3.ZERO
		for i in half:
			first += middle[i] / half
			last += middle[middle.size() - 1 - i] / half
		foot = first
		way = (last - first).normalized()
	var off := PackedFloat32Array()
	var near: Array = []
	for p in points:
		var d: float = (p - foot - way * (p - foot).dot(way)).length()
		off.append(d)
		if p.y > 0.0 and p.y < high * 0.5:
			near.append(d)
	near.sort()
	var thick: float = clampf(near[near.size() / 2] if not near.is_empty() else 0.03, 0.012, 0.06)
	# Down from the widest stretch of the upper half until it is only shaft again.
	var wide := PackedFloat32Array()
	wide.resize(BINS)
	for i in points.size():
		if points[i].y > 0.0 and off[i] < thick * 6.0:
			var k: int = mini(BINS - 1, int(points[i].y / high * BINS))
			wide[k] = maxf(wide[k], off[i])
	var peak: int = BINS - 1
	for i in range(int(BINS * 0.5), BINS):
		if wide[i] > wide[peak]:
			peak = i
	while peak > int(BINS * 0.3) and wide[peak - 1] > maxf(thick * 1.7, wide[peak] * 0.3):
		peak -= 1
	var start: float = high * peak / BINS
	var head := PackedVector3Array()
	for i in points.size():
		if points[i].y >= start or (points[i].y > high * 0.35 and off[i] > thick * 3.0):
			head.append(points[i])
	var out: Array = _cells(head, _main_axis(head), 0.26, 6)
	var hand: Vector3 = foot + way * ((0.0 - foot.y) / way.y)
	var neck: Vector3 = foot + way * ((start - foot.y) / way.y)
	out.append([hand, neck, maxf(0.03, thick), true])
	return out

## Cuts a cloud of points in stretches along `axis` and gives each its capsule.
static func _cells(points: PackedVector3Array, axis: Vector3, size: float, most: int) -> Array:
	var lo: float = INF
	var hi: float = -INF
	for p in points:
		lo = minf(lo, p.dot(axis))
		hi = maxf(hi, p.dot(axis))
	var count: int = clampi(roundi((hi - lo) / size), 1, most)
	var groups: Array = []
	for i in count:
		groups.append(PackedVector3Array())
	for p in points:
		groups[clampi(int((p.dot(axis) - lo) / maxf(0.001, hi - lo) * count), 0, count - 1)].append(p)
	var out: Array = []
	for g in groups:
		if g.size() >= 4:
			out.append(_fit(g))
	return out

## Direction in which the points spread the most (power iteration).
static func _main_axis(points: PackedVector3Array, without: Vector3 = Vector3.ZERO) -> Vector3:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in points:
		lo = lo.min(p)
		hi = hi.max(p)
	var mid: Vector3 = (lo + hi) * 0.5
	var c := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for p in points:
		var d: Vector3 = p - mid
		d -= without * d.dot(without)
		c.x += d * d.x
		c.y += d * d.y
		c.z += d * d.z
	var v := Vector3(0.31, 0.83, 0.46)
	v -= without * v.dot(without)
	for i in 24:
		var next: Vector3 = c * v
		if next.length() < 1e-12:
			break
		v = next.normalized()
	return v.normalized()

## The capsule that fills a group of points.
static func _fit(points: PackedVector3Array) -> Array:
	var u: Vector3 = _main_axis(points)
	var v: Vector3 = _main_axis(points, u)
	var w: Vector3 = u.cross(v).normalized()
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in points:
		var q := Vector3(p.dot(u), p.dot(v), p.dot(w))
		lo = lo.min(q)
		hi = hi.max(q)
	var mid: Vector3 = (lo + hi) * 0.5
	var half: Vector3 = (hi - lo) * 0.5
	var r: float = clampf((half.y + half.z) * 0.5, THIN, THICK)
	var center: Vector3 = u * mid.x + v * mid.y + w * mid.z
	var arm: Vector3 = u * maxf(0.0, half.x - r)
	return [center - arm, center + arm, r, false]

# --- where the animation takes it ------------------------------------------------

## The hand along one animation, in the space of the model (its feet at the
## origin, facing +Z): read straight from the animation's tracks, so it does not
## depend on what the AnimationPlayer shows or blends, and kept, so the second
## blow costs nothing.
class Track extends RefCounted:
	const SAMPLES := 72
	var length: float = 1.0
	var _anim: Animation
	var _chain: Array = []
	var _root := Transform3D.IDENTITY
	var _fore: int = -1
	var _kept: Array = []

	func _init(visual: Node3D, sk: Skeleton3D, animation: Animation, bone: String, along_arm: bool) -> void:
		_anim = animation
		length = maxf(0.01, animation.length)
		_kept.resize(SAMPLES + 1)
		var walk: Node = sk
		while walk != null and walk != visual:
			_root = walk.transform * _root
			walk = walk.get_parent()
		var tracks: Dictionary = {}
		for i in animation.get_track_count():
			var kind: int = animation.track_get_type(i)
			if kind in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
				tracks["%s|%d" % [animation.track_get_path(i).get_concatenated_subnames(), kind]] = i
		var b: int = sk.find_bone(bone)
		while b >= 0:
			var rest: Transform3D = sk.get_bone_rest(b)
			var id: String = sk.get_bone_name(b)
			_chain.push_front([tracks.get("%s|%d" % [id, Animation.TYPE_POSITION_3D], -1), tracks.get("%s|%d" % [id, Animation.TYPE_ROTATION_3D], -1), tracks.get("%s|%d" % [id, Animation.TYPE_SCALE_3D], -1), rest.origin, rest.basis.get_rotation_quaternion(), rest.basis.get_scale(), sk.motion_scale])
			b = sk.get_bone_parent(b)
		_fore = _chain.size() - 2 if along_arm else -1

	func _pose(t: float) -> Transform3D:
		var out: Transform3D = _root
		var elbow := Vector3.ZERO
		for i in _chain.size():
			var c: Array = _chain[i]
			var p: Vector3 = _anim.position_track_interpolate(c[0], t) * float(c[6]) if c[0] >= 0 else c[3]
			var q: Quaternion = _anim.rotation_track_interpolate(c[1], t) if c[1] >= 0 else c[4]
			var s: Vector3 = _anim.scale_track_interpolate(c[2], t) if c[2] >= 0 else c[5]
			out = out * Transform3D(Basis(q) * Basis.from_scale(s), p)
			if i == _fore:
				elbow = out.origin
		if _fore < 0:
			return out.orthonormalized()
		# The frame of the fist: +Y from the elbow through the knuckles.
		var y: Vector3 = (out.origin - elbow).normalized()
		var x: Vector3 = y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		return Transform3D(Basis(x, y, x.cross(y)), out.origin)

	func _sample(i: int) -> Transform3D:
		if _kept[i] == null:
			_kept[i] = _pose(length * i / SAMPLES)
		return _kept[i]

	## The hand at `t` seconds of the animation.
	func at(t: float) -> Transform3D:
		var k: float = clampf(t / length, 0.0, 1.0) * SAMPLES
		var i: int = mini(SAMPLES - 1, int(k))
		return _sample(i).interpolate_with(_sample(i + 1), k - i)

## The kept track of a bone in an animation (null when the model has none).
static func track(visual: Node3D, sk: Skeleton3D, player: AnimationPlayer, anim: String, bone: String, along_arm: bool) -> Track:
	if visual == null or sk == null or player == null or not player.has_animation(anim) or sk.find_bone(bone) < 0:
		return null
	var animation: Animation = player.get_animation(anim)
	var key: String = "%d|%s|%s|%s" % [animation.get_instance_id(), visual.scene_file_path, bone, along_arm]
	if not _tracks.has(key):
		_tracks[key] = Track.new(visual, sk, animation, bone, along_arm)
	return _tracks[key]

## The weapon in the frame of the hand bone (same grip as DungeonPlayer.mount
## and refresh_weapon; monsters hold theirs the same way).
static func grip(item: String, hand: String = "") -> Transform3D:
	var data: Dictionary = Items.info(item)
	var entry: Array = DungeonPlayer.MOUNTS[hand if hand != "" else hand_mount(item)]
	var turned: Array = data.get("rotacao_mao", [0, 0, 0])
	var held := Transform3D(Basis.from_euler(Vector3(turned[0], turned[1], turned[2]) * PI / 180.0), Vector3(0, 0.035, 0))
	return Transform3D(Basis(entry[1]), entry[2]) * held

static func hand_mount(item: String) -> String:
	return "hand-left" if str(Items.info(item).get("mao", "direita")) == "esquerda" else "hand-right"

## Puts the skeleton in the pose of animation `name` at `t` seconds, straight
## from its tracks (bones it does not key go to rest). For pictures and tools.
static func pose_at(anim: AnimationPlayer, sk: Skeleton3D, name: String, t: float) -> void:
	var a: Animation = anim.get_animation(name)
	sk.reset_bone_poses()
	for i in a.get_track_count():
		var kind: int = a.track_get_type(i)
		if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D and kind != Animation.TYPE_SCALE_3D:
			continue
		var bone: int = sk.find_bone(a.track_get_path(i).get_concatenated_subnames())
		if bone < 0:
			continue
		if kind == Animation.TYPE_ROTATION_3D:
			sk.set_bone_pose_rotation(bone, a.rotation_track_interpolate(i, t))
		elif kind == Animation.TYPE_POSITION_3D:
			sk.set_bone_pose_position(bone, a.position_track_interpolate(i, t))
		else:
			sk.set_bone_pose_scale(bone, a.scale_track_interpolate(i, t))
	sk.force_update_all_bone_transforms()

## How far the bare weapon reaches from the adventurer's centre over its blow,
## in metres: what the item shows as "Alcance".
static func reach(game: DungeonGame, item: String) -> float:
	var stats: Dictionary = CharacterSheet.base_stats(item)
	var swing := Swing.of_player(game, stats, item, game.player.attack_animation(stats), 1.0, Vector3.FORWARD)
	return swing.reach()

## Would the monster's plain blow touch the adventurer where they stand now?
## (Pictures, tools/calibrar_bote.gd.)
static func monster_hits(game: DungeonGame, enemy) -> bool:
	var seconds: float = float(enemy.stats.get("windup", 0.65)) / Animacoes.impact(str(enemy.stats.get("model", "")), "attack", 0.5)
	return Swing.of_monster(enemy, "attack", seconds).would_touch(game.player)
