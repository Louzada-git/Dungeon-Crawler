extends RefCounted
class_name Swing
## A blow while it happens. The shape of the weapon (or fist, or claw: see
## Hitbox.shape) follows its attack animation and whoever it touches is hit at
## that moment, once per swing. Nothing is hit by being "near": no circles, no
## cones, no list of targets. Walls stop the blow.
##
## The swing is cut in even steps of its own clock (never more than STEP of
## travel between two), and each tick checks the steps that came due. So a blow
## touches the same bodies in the same order at 30, 60 or 120 frames per second.

## Longest way the farthest point travels between two checks (m).
const STEP := 0.12
const MOST_STEPS := 96
## The edge cuts while it moves at least this share of its top speed...
const FAST := 0.30
## ...inside this stretch around the impact (shares of the animation).
const BEFORE := 0.20
const AFTER := 0.20
## And at least this much around it.
const CORE := 0.05
## A blow that turns the body cuts for longer: this share more on each side of
## the impact for a whole turn.
const TURNING := 0.20
## How far the adventurer bends down (or back) to bring the blow to the height
## of what is in front, in radians: a leech is not cut at the waist.
const BEND := 0.55
const BEND_BACK := 0.2

var game: DungeonGame
## DungeonPlayer or DungeonEnemy, and what it strikes with.
var attacker
var weapon: Dictionary = {}
var item: String = ""
var anim: String = ""
## Seconds the whole animation takes, and the seconds already gone.
var duration: float = 0.6
var elapsed: float = 0.0
## Stretch of the swing (seconds of its own clock) when the edge cuts, and the
## moment of the impact.
var span := Vector2.ZERO
var impact: float = 0.3
var facing := Vector3.FORWARD
## Metres the body throws itself forward at the impact (monsters).
var throw: float = 0.0
## Called for each one touched: func(target, point: Vector3, direction: Vector3).
## `point` is on the skin of the body; `direction` mixes away-from-the-attacker
## with the way the blade was going there. `part` says what touched.
var on_touch: Callable
## Called with the edge of the weapon over the last tick, one capsule per step
## (for the trail): func(capsules: Array).
var on_sweep: Callable
## Called once, when the weapon first meets a wall: func(point, normal).
var on_wall: Callable
var hit: Dictionary = {}
## "fio" (blade, head, fist, claw) or "cabo" (shaft) for the touch being told.
var part: String = "fio"
## Capsules of the last check (world), and all of them over the last tick.
var now: Array = []
var swept: Array = []
## Radians the body bends forward in this blow (see BEND). The model bends the same.
var bend: float = 0.0

var _shape: Array = []
var _track: Hitbox.Track
## The hand of an armed monster (its weapon follows _track).
var _fist: Hitbox.Track
var _grip := Transform3D.IDENTITY
var _aligned: bool = false
var _size: Vector3 = Vector3.ONE
var _turn_goal: float = 0.0
var _model: String = ""
var _steps: int = 1
var _next: int = 0
var _edge_last: Array = []
var _from: Vector3
var _walled: bool = false
var _pending: Dictionary = {}
var _far: float = 3.0
var _over: bool = false
var _leaning: bool = false

## The adventurer's blow, with the weapon in hand ("" = fists). `stats` are the
## numbers of this step of the blow: "giro", "janela", "forma" and
## "alinhar_ao_golpe" are read from there, not from the item.
static func of_player(owner_game: DungeonGame, stats: Dictionary, held: String, anim_name: String, seconds: float, toward: Vector3 = Vector3.ZERO) -> Swing:
	var s := Swing.new()
	# "punho": this step strikes with the hand, whatever it holds.
	if stats.get("punho", false):
		held = ""
	s.game = owner_game
	s.attacker = owner_game.player
	s.weapon = stats
	s.item = held
	s.anim = anim_name
	s.duration = maxf(0.05, seconds)
	s.facing = toward if toward != Vector3.ZERO else owner_game.player.attack_facing
	s._shape = Hitbox.shape_with(held, Hitbox.extras(CharacterSheet.base_stats(held), stats))
	s._aligned = held != "" and bool(stats.get("alinhar_ao_golpe", false))
	s._setup(DungeonPlayer.MODEL, float(stats.get("impacto", 0.39)))
	return s

## A monster's blow with its claw or the weapon in its fist ("arma").
## `seconds` is how long the whole animation takes at the speed it is played.
static func of_monster(enemy, anim_name: String, seconds: float) -> Swing:
	var s := Swing.new()
	s.game = enemy.game
	s.attacker = enemy
	s.weapon = enemy.stats
	s.item = str(enemy.stats.get("arma", ""))
	if str(Items.info(s.item).get("style", "shoot")) == "shoot":
		s.item = ""
	s.anim = anim_name
	s.duration = maxf(0.05, seconds)
	s.facing = enemy.committed
	s.throw = float(enemy.stats.get("lunge", 0.0))
	s._shape = Hitbox.shape(s.item) if s.item != "" else Hitbox.CLAW
	s._setup(str(enemy.stats.get("model", "")), 0.5)
	return s

func by_player() -> bool:
	return attacker is DungeonPlayer

func _setup(model: String, fallback: float) -> void:
	_model = model
	_from = attacker.global_position
	if attacker.visual:
		_size = attacker.visual.scale
	var share: float = Animacoes.impact(model, anim, fallback)
	impact = share * duration
	_find_hand(attacker.visual, share)
	_turn_goal = deg_to_rad(float(weapon.get("giro", 0.0)))
	var window: Vector2 = _window(share)
	span = window * duration
	if _turn_goal != 0.0 and _track:
		_turn_goal *= _sweep_side(share)
	var radius: float = _radius()
	# Even steps, as many as the fastest stretch of the window asks for.
	_steps = clampi(ceili((_top_speed(window) * (window.y - window.x) + absf(_turn_goal) * 1.5 * radius) / STEP), 4, MOST_STEPS)
	_far = radius + throw + 0.4

func _find_hand(visual: Node3D, share: float) -> void:
	var sk: Skeleton3D = Visuals.skeleton(visual) if visual else null
	if sk == null:
		return
	if item != "":
		# A pair strikes with one hand or the other ("mao" of the step).
		var hand: String = "hand-left" if by_player() and str(weapon.get("mao", "")) == "esquerda" else Hitbox.hand_mount(item)
		_track = Hitbox.track(visual, sk, attacker.animator, anim, DungeonPlayer.MOUNTS[hand][0], false)
		_grip = Hitbox.grip(item, hand)
		if not by_player():
			# The fist that holds it comes along: it strikes too.
			_fist = Hitbox.track(visual, sk, attacker.animator, anim, DungeonPlayer.MOUNTS[Hitbox.hand_mount(item)][0], true)
		return
	# Fists and claws: the hand that is farthest forward at the impact.
	var best: float = -INF
	for side in ["mixamorig_RightHand", "mixamorig_LeftHand"]:
		var fist: Hitbox.Track = Hitbox.track(visual, sk, attacker.animator, anim, side, true)
		if fist == null:
			continue
		var ahead: float = fist.at(share * fist.length).origin.z
		if ahead > best + (0.08 if _track else 0.0):
			best = ahead
			_track = fist

# --- the window that cuts --------------------------------------------------------

static var _windows: Dictionary = {}

## Shares of the animation between which the edge cuts: "janela" of the step
## when it has one; else while the edge is fast, around the impact, and only
## once it has left the back of the body (the wind-up over the shoulder is not
## a blow). Measured from the animation, once.
func _window(share: float) -> Vector2:
	var own: Array = weapon.get("janela", []) if by_player() else []
	if own.size() == 2:
		return Vector2(clampf(own[0], 0.0, 0.98), clampf(own[1], float(own[0]) + 0.01, 1.0))
	if _track == null:
		return Vector2(maxf(0.0, share - BEFORE), minf(1.0, share + AFTER * 0.5))
	var wide: float = absf(_turn_goal) / TAU * TURNING
	if wide > 0.0:
		# The turn starts with the blade already out in front, never from the
		# wind-up behind the back; what that costs it gets at the end.
		var early: float = maxf(0.0, share - BEFORE - wide)
		var start: float = share
		while start > early and _tip(start - 0.01).z > 0.0:
			start -= 0.01
		return Vector2(start, clampf(share + AFTER + wide + (start - early) * 0.5, start + 0.1, 1.0))
	var key: String = "%d|%s|%s" % [_track.get_instance_id(), item, _aligned]
	if _windows.has(key):
		return _windows[key]
	const N := 40
	var lo: float = maxf(0.0, share - BEFORE)
	var hi: float = minf(1.0, share + AFTER)
	var tips := PackedVector3Array()
	for i in N + 1:
		tips.append(_tip(lerpf(lo, hi, float(i) / N)))
	var speed := PackedFloat32Array()
	var top: float = 0.001
	for i in N:
		speed.append(tips[i].distance_to(tips[i + 1]))
		top = maxf(top, speed[i])
	var middle: int = clampi(roundi((share - lo) / (hi - lo) * N), 0, N - 1)
	var core: int = ceili(CORE / (hi - lo) * N)
	var first: int = middle
	while first > 0 and tips[first - 1].z > 0.0 and (middle - first < core or speed[first - 1] >= top * FAST):
		first -= 1
	var last: int = middle
	while last < N and (last - middle < core or speed[last] >= top * FAST):
		last += 1
	var out := Vector2(lerpf(lo, hi, float(first) / N), lerpf(lo, hi, float(last) / N))
	_windows[key] = out
	return out

## The point of the shape farthest from the hand, in body space, at a share of
## the animation.
func _tip(k: float) -> Vector3:
	var held: Transform3D = _held(k)
	var best := Vector3.ZERO
	var far: float = -1.0
	for c in _shape:
		for p in [c[0], c[1]]:
			var q: Vector3 = held * p
			var d: float = q.distance_to(held.origin)
			if d > far:
				far = d
				best = q
	return best

## Metres per whole animation, at the fastest stretch.
func _top_speed(window: Vector2) -> float:
	if _track == null:
		return 6.0
	var top: float = 0.5
	var last: Vector3 = _tip(window.x) * _size
	for i in range(1, 25):
		var next: Vector3 = _tip(lerpf(window.x, window.y, i / 24.0)) * _size
		top = maxf(top, last.distance_to(next) * 24.0 / (window.y - window.x))
		last = next
	return top

func _radius() -> float:
	if _track == null:
		return 3.0
	var far: float = 0.0
	for i in 9:
		var p: Vector3 = _tip(lerpf(span.x, span.y, i / 8.0) / duration) * _size
		far = maxf(far, Vector2(p.x, p.z).length())
	return far + 0.25

## +1 when the blade crosses the front from right to left (the body turns the
## way it cuts), -1 the other way; "giro" below zero turns against the blade.
func _sweep_side(share: float) -> float:
	var a: Vector3 = _tip(maxf(0.0, share - 0.10))
	var b: Vector3 = _tip(minf(1.0, share + 0.05))
	return 1.0 if a.z * b.x - a.x * b.z >= 0.0 else -1.0

# --- clock -----------------------------------------------------------------------

## Is the edge cutting now?
func active() -> bool:
	return not _over and elapsed >= span.x and elapsed <= span.y

func over() -> bool:
	return _over

func cancel() -> void:
	_end()

func _end() -> void:
	_over = true
	# What the callbacks hold is let go.
	on_touch = Callable()
	on_sweep = Callable()
	on_wall = Callable()


## Radians the body has turned so far in this blow ("giro", in degrees, spread
## over the window). The shape turns with it; the model has to do the same.
func turn() -> float:
	return turn_at(elapsed)

func turn_at(t: float) -> float:
	if _turn_goal == 0.0:
		return 0.0
	return _turn_goal * smoothstep(0.0, 1.0, clampf((t - span.x) / maxf(0.001, span.y - span.x), 0.0, 1.0))

## Metres the body is thrown forward now (monsters' "lunge"): nothing in the
## wind-up, all of it at the impact, back to nothing after it. The model has to
## move the same.
func lunge() -> float:
	return lunge_at(elapsed)

func lunge_at(t: float) -> float:
	if throw == 0.0:
		return 0.0
	if t <= impact:
		return throw * smoothstep(0.0, 1.0, 1.0 - clampf((impact - t - 0.06) / 0.24, 0.0, 1.0))
	return throw * smoothstep(0.0, 1.0, 1.0 - clampf((t - impact - 0.05) / 0.30, 0.0, 1.0))

func tick(delta: float) -> void:
	if _over:
		return
	if by_player() and _next == 0:
		_bend_to_target(delta)
	var before: float = elapsed
	elapsed += delta
	swept.clear()
	var edges: Array = [_edge_last] if not _edge_last.is_empty() else []
	var here: Vector3 = attacker.global_position
	while _next <= _steps and not _over:
		var due: float = lerpf(span.x, span.y, float(_next) / _steps)
		if due > elapsed + 1e-6:
			break
		_next += 1
		var spot: Vector3 = _from.lerp(here, clampf((due - before) / maxf(0.0001, delta), 0.0, 1.0))
		var last: Array = now
		now = capsules_at(due, spot)
		_edge_last = _edge(now, spot)
		_touch(last, spot)
		swept.append_array(now)
		edges.append(_edge_last)
	_from = here
	if on_sweep.is_valid() and edges.size() > 1:
		on_sweep.call(edges)
	if _next > _steps and not _over:
		_settle(true)
		_end()

## The rest of the blow at once (tests, and blows that must resolve now).
func finish() -> void:
	var guard: int = 0
	while not _over and guard < 2000:
		tick(1.0 / 60.0)
		guard += 1

## Where a pole held along the blow points now (DungeonPlayer.aim_held).
func axis() -> Vector3:
	var flat := Vector3(facing.x, 0, facing.z).normalized()
	return Basis(Vector3.UP, atan2(flat.x, flat.z) + turn()) * Basis(Vector3.RIGHT, bend) * Vector3.BACK

# --- height ----------------------------------------------------------------------

## Until the edge goes live, bends the body toward the nearest monster in front
## when the blow as it is would pass over it (or under it).
func _bend_to_target(delta: float) -> void:
	if _track == null:
		return
	var flat := Vector3(facing.x, 0, facing.z).normalized()
	var at: Vector3 = attacker.global_position
	var best: float = _far + 0.6
	var low: float = 0.0
	var high: float = 0.0
	var found: bool = false
	for enemy in game.enemies:
		if not enemy.alive or absf(enemy.global_position.x - at.x) > 5.0 or absf(enemy.global_position.z - at.z) > 5.0:
			continue
		for c in Hitbox.enemy_body(enemy):
			var gap: Vector3 = ((c[0] as Vector3) + c[1]) * 0.5 - at
			gap.y = 0
			var far: float = gap.length()
			if far < best and gap.normalized().dot(flat) > 0.6:
				best = far
				found = true
				low = minf(c[0].y, c[1].y) - float(c[2]) - at.y
				high = maxf(c[0].y, c[1].y) + float(c[2]) - at.y
	var goal: float = 0.0
	if found:
		var span_y: Vector2 = _heights()
		var h: float = INF
		var want: float = 0.0
		if span_y.x > high - 0.06:
			h = span_y.x
			want = (low + high) * 0.5
		elif span_y.y < low + 0.06:
			h = span_y.y
			want = low + 0.12
		if h != INF:
			# The blade turns with the body around the feet: h cos(b) - best sin(b) = want.
			var whole: float = Vector2(h, best).length()
			goal = clampf(acos(clampf(want / whole, -1.0, 1.0)) - atan2(best, h), -BEND_BACK, BEND)
	bend = goal
	if attacker.visual and (goal != 0.0 or attacker.visual.rotation.x != 0.0):
		_lean_model(goal, delta)

## The model leans with the blow and straightens up by itself when it is over
## (also when the blow is dropped halfway).
func _lean_model(goal: float, delta: float) -> void:
	var visual: Node3D = attacker.visual
	var left: float = maxf(delta, span.x - elapsed)
	visual.rotation.x = lerpf(visual.rotation.x, goal, clampf(delta / left, 0.0, 1.0))
	if not _leaning and visual.is_inside_tree():
		_leaning = true
		if visual.has_meta("curva") and (visual.get_meta("curva") as Tween).is_valid():
			visual.get_meta("curva").kill()
		var back: Tween = visual.create_tween()
		back.tween_interval(maxf(0.05, span.y - elapsed + 0.03))
		back.tween_property(visual, "rotation:x", 0.0, 0.18)
		visual.set_meta("curva", back)

static var _spans: Dictionary = {}

## Lowest and highest the edge passes in front of the body, without bending.
func _heights() -> Vector2:
	var key: String = "%d|%s|%s|%.2f|%.2f" % [_track.get_instance_id(), item, _aligned, span.x / duration, span.y / duration]
	if not _spans.has(key):
		var out := Vector2(INF, -INF)
		for i in 13:
			var held: Transform3D = _held(lerpf(span.x, span.y, i / 12.0) / duration)
			for c in _shape:
				if c[3]:
					continue
				var p: Vector3 = held * (((c[0] as Vector3) + c[1]) * 0.5)
				if p.z > 0.15:
					out = Vector2(minf(out.x, p.y - float(c[2])), maxf(out.y, p.y + float(c[2])))
		_spans[key] = out if out.x < INF else Vector2(1.0, 1.0)
	return _spans[key]

# --- shape -----------------------------------------------------------------------

## The weapon at a share of the animation, in the space of the body.
func _held(k: float) -> Transform3D:
	var hand: Transform3D = _track.at(k * _track.length)
	if item == "":
		return hand
	var held: Transform3D = hand * _grip
	if _aligned:
		# Poles are held along the line of the blow while it lasts (DungeonPlayer.aim_held).
		held.basis = Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
	return held

## The capsules [a, b, radius, shaft] in the world at `t` seconds of the swing.
func capsules_at(t: float, origin: Vector3) -> Array:
	var flat := Vector3(facing.x, 0, facing.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	if _track == null:
		return _plain(t, origin, flat)
	var height: float = attacker.visual.position.y if attacker.visual else 0.0
	var body := Transform3D(Basis(Vector3.UP, atan2(flat.x, flat.z) + turn_at(t)) * Basis(Vector3.RIGHT, bend) * Basis.from_scale(_size), origin + Vector3(0, height, 0) + flat * lunge_at(t))
	var held: Transform3D = body * _held(t / duration)
	var thick: float = held.basis.x.length()
	var out: Array = []
	for c in _shape:
		out.append([held * (c[0] as Vector3), held * (c[1] as Vector3), float(c[2]) * thick, c[3]])
	if _fist:
		var hand: Transform3D = body * _fist.at(t / duration * _fist.length)
		for c in Hitbox.CLAW:
			out.append([hand * (c[0] as Vector3), hand * (c[1] as Vector3), float(c[2]) * _size.x, false])
	return out

## Attackers without a skeleton: the shapes their model gives (strike_capsules:
## [[a, b, radius], ...] in the world), or an arm that stretches from the chest.
func _plain(t: float, origin: Vector3, flat: Vector3) -> Array:
	var visual = attacker.visual
	if visual != null and visual.has_method("strike_capsules"):
		var out: Array = []
		for c in visual.strike_capsules():
			out.append([c[0], c[1], float(c[2]), false])
		return out
	var size: float = _size.x
	var chest: Vector3 = origin + Vector3(0, minf(1.1, float(weapon.get("altura", 1.1))) * size, 0)
	var k: float = clampf((t - span.x) / maxf(0.001, impact - span.x), 0.05, 1.0)
	return [[chest, chest + flat * (minf(2.0, float(weapon.get("range", weapon.get("reach", 1.5)))) * k + lunge_at(t)), 0.14 * size, false]]

## One line for the trail: where the edge starts and its farthest point.
func _edge(caps: Array, origin: Vector3) -> Array:
	var tip: Vector3 = Vector3.ZERO
	var root: Vector3 = Vector3.ZERO
	var far: float = -1.0
	var near: float = INF
	var thick: float = 0.1
	var center: Vector3 = origin + Vector3(0, 1.0, 0)
	for c in caps:
		if c[3]:
			continue
		for p in [c[0], c[1]]:
			var d: float = center.distance_to(p)
			if d > far:
				far = d
				tip = p
				thick = c[2]
			if d < near:
				near = d
				root = p
	return [root, tip, thick]

## The edge at `t` seconds as a single capsule [root, tip, radius].
func capsule_at(t: float) -> Array:
	return _edge(capsules_at(t, attacker.global_position), attacker.global_position)

## Farthest the cutting shape gets from the attacker's centre, on the ground.
func reach() -> float:
	var far: float = 0.0
	var at: Vector3 = attacker.global_position
	for i in _steps + 1:
		for c in capsules_at(lerpf(span.x, span.y, float(i) / _steps), at):
			if c[3]:
				continue
			for p in [c[0], c[1]]:
				far = maxf(far, Vector2(p.x - at.x, p.z - at.z).length() + float(c[2]))
	return far

## Would the cutting shape touch `target` where both stand now? (Tools and tests.)
func would_touch(target) -> bool:
	var at: Vector3 = attacker.global_position
	for i in _steps + 1:
		for c in capsules_at(lerpf(span.x, span.y, float(i) / _steps), at):
			if c[3]:
				continue
			for b in Hitbox.body_of(target):
				if Hitbox.touches(c, b):
					return true
	return false

# --- touch -----------------------------------------------------------------------

func _touch(last: Array, origin: Vector3) -> void:
	if by_player():
		for enemy in game.enemies.duplicate():
			if not is_instance_valid(enemy) or not enemy.alive or hit.has(enemy.get_instance_id()):
				continue
			var gap := Vector2(enemy.global_position.x - origin.x, enemy.global_position.z - origin.z)
			if gap.length() <= _far + Hitbox.body_reach(enemy):
				_try(enemy, last, origin)
	elif not hit.has(game.player.get_instance_id()) and not game.is_safe():
		var gap := Vector2(game.player.global_position.x - origin.x, game.player.global_position.z - origin.z)
		if gap.length() <= _far + Hitbox.PLAYER_RADIUS:
			_try(game.player, last, origin)
	_settle(false)
	if not _walled and on_wall.is_valid():
		_against_wall(origin)

func _try(target, last: Array, origin: Vector3) -> void:
	var body: Array = Hitbox.body_of(target)
	var id: int = target.get_instance_id()
	for i in now.size():
		var cap: Array = now[i]
		for b in body:
			var point: Variant = Hitbox.contact(cap, b)
			if point == null or not _open(origin, target, point):
				continue
			var way: Vector3 = _way(cap, last[i] if last.size() == now.size() else [], point, origin, target)
			if cap[3]:
				# The head may still get here: the shaft counts only once it has gone by.
				_pending[id] = [target, point, way, _next]
				continue
			_pending.erase(id)
			_tell(target, point, way, "fio")
			return

func _tell(target, point: Vector3, way: Vector3, what: String) -> void:
	hit[target.get_instance_id()] = true
	part = what
	if on_touch.is_valid():
		on_touch.call(target, point, way)

## Bodies only the shaft touched, once it has left them (or the blow is over).
func _settle(all: bool) -> void:
	for id in _pending.keys():
		var entry: Array = _pending[id]
		if all or entry[3] < _next:
			_pending.erase(id)
			if is_instance_valid(entry[0]) and not hit.has(id):
				_tell(entry[0], entry[1], entry[2], "cabo")

## Which way the touch pushes: away from the attacker, bent toward where that
## point of the weapon was going (a blow that falls pushes only away).
func _way(cap: Array, before: Array, point: Vector3, origin: Vector3, target) -> Vector3:
	var away: Vector3 = target.global_position - origin
	away.y = 0
	away = away.normalized() if away.length() > 0.05 else facing.normalized()
	if before.is_empty() or not by_player():
		return away
	var share: float = Hitbox.closest(cap[0], cap[1], point, point).x
	var moved: Vector3 = (cap[0] as Vector3).lerp(cap[1], share) - (before[0] as Vector3).lerp(before[1], share)
	if moved.length() < 0.004:
		return away
	moved = moved.normalized()
	return (away + Vector3(moved.x, 0, moved.z) * 0.8).normalized()

## No wall between the attacker and the body, or the part of it that was touched.
func _open(origin: Vector3, target, point: Vector3) -> bool:
	return game.clear_line(origin, target.global_position) or _ray(origin + Vector3(0, 1.1, 0), point).is_empty()

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	if from.distance_squared_to(to) < 0.001:
		return {}
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))

## The weapon runs into stone: told once per swing.
func _against_wall(origin: Vector3) -> void:
	var tip: Vector3 = _edge_last[1]
	var found: Dictionary = _ray(origin + Vector3(0, clampf(tip.y, 0.5, 1.5), 0), tip)
	if found.is_empty() or found["normal"].y > 0.6 or Breakables.owns(game, found["collider"]):
		return
	_walled = true
	on_wall.call(found["position"], found["normal"])
