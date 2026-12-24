extends RefCounted
class_name Combat
## The adventurer's blows. A melee blow is a Swing: whoever the blade, the head
## or the fist touches is hurt at that moment (land), in the order it gets
## there, each one a little less than the last ("corte"). "shoot" fires a
## projectile. Effects of a hit (apply_hit): sneak_mult (unaware monsters),
## bleed, crush (armoured monsters), stagger, knockback and cura (health back
## to the adventurer for each blow that lands).

## Share of the damage left for each next body of the same blow, by style;
## "corte" in the weapon's numbers comes first.
const CUT := {"slash": 0.8, "thrust": 0.65, "smash": 0.75, "punhos": 0.8}
## However many bodies it went through, a blow keeps this share.
const CUT_LEAST := 0.3
## A shaft shoves: the knockback of a touch without the head.
const SHAFT_PUSH := 4.5
## The head of a hammer this close to the ground has hit it (m).
const GROUND := 0.10

## Fires the shot that was being prepared, or ends the blow under way at once.
static func resolve_player_attack(game: DungeonGame) -> void:
	var player = game.player
	# Each committed swing resolves once, even if another callback arrives.
	if player.resolved_serial == player.attack_serial or player.health <= 0:
		return
	player.resolved_serial = player.attack_serial
	var weapon: Dictionary = player.attack_weapon
	if str(weapon.get("style", "slash")) == "shoot":
		_shoot(game, weapon)
	elif player.swing:
		player.swing.finish()
		player.swing = null

## Starts the blow the adventurer just committed to (one step of a combo; its
## numbers are in player.attack_weapon).
static func begin(game: DungeonGame, anim: String, seconds: float) -> Swing:
	var weapon: Dictionary = game.player.attack_weapon
	var swing := Swing.of_player(game, weapon, TechniqueMoves.striker(weapon, game.player.attack_item), anim, seconds)
	# Bodies already cut in this blow, and whether the head has hit the ground.
	# Weak: the swing holds these callbacks, they must not hold it back.
	var me: WeakRef = weakref(swing)
	var count := {"cortados": 0, "chao": str(weapon.get("style", "")) != "smash"}
	swing.on_touch = func(enemy, point: Vector3, direction: Vector3):
		if me.get_ref().part == "cabo":
			graze(game, enemy, weapon, direction, point)
			return
		land(game, enemy, weapon, direction, point, cut_share(weapon, count["cortados"]))
		count["cortados"] += 1
	swing.on_sweep = func(edges: Array):
		Vfx.swing_trail(game, edges)
		var swept: Array = me.get_ref().swept
		Breakables.swing(game, swept)
		if not count["chao"]:
			var ground: Variant = _ground_under(game, swept)
			if ground != null:
				count["chao"] = true
				_smash_fx(game, ground, count["cortados"] > 0)
	swing.on_wall = func(point: Vector3, normal: Vector3): _wall_fx(game, weapon, point, normal)
	return swing

## Share of the damage for the body number `index` (0 = the first) of a blow.
static func cut_share(weapon: Dictionary, index: int) -> float:
	return maxf(CUT_LEAST, pow(float(weapon.get("corte", CUT.get(str(weapon.get("style", "slash")), 0.8))), index))

## The blade, head or fist reached `enemy` at `point`, going `direction`.
static func land(game: DungeonGame, enemy, weapon: Dictionary, direction: Vector3, point: Variant = null, share: float = 1.0) -> void:
	var note: String = apply_hit(game, enemy, weapon, direction, float(weapon.get("damage", 9.0)) * share, point)
	# Effects of a technique on whoever it touches (pull, knock down, open the
	# guard...) hook in here: one line, with (game, enemy, weapon, direction, point).
	game.sound.play_at("hit", enemy.global_position, 0.8)
	game.camera_impact(0.045 if float(weapon.get("knockback", 3.0)) <= 3.0 else 0.08)
	if note != "":
		game.message(note, 1.3)

## Only the shaft touched: a shove that hurts little, with no edge to it.
static func graze(game: DungeonGame, enemy, weapon: Dictionary, direction: Vector3, point: Variant = null) -> void:
	var shove := {
		"damage": float(weapon.get("damage", 9.0)) * float(weapon.get("cabo", Hitbox.SHAFT_DAMAGE)),
		"stagger": 0.2, "knockback": maxf(SHAFT_PUSH, float(weapon.get("knockback", 3.0))),
		"style": str(weapon.get("style", "slash")), "proficiencias": weapon.get("proficiencias", []), "cabo_so": true,
	}
	apply_hit(game, enemy, shove, direction, -1.0, point)
	game.sound.play_at("hit", enemy.global_position, 0.45)

## Where the head of a hammer meets the ground in this tick (null when it does not).
static func _ground_under(game: DungeonGame, swept: Array) -> Variant:
	var floor_y: float = game.player.global_position.y
	for c in swept:
		if c[3]:
			continue
		for p in [c[0], c[1]]:
			if p.y - float(c[2]) <= floor_y + GROUND:
				return Vector3(p.x, floor_y, p.z)
	return null

## The heavy head hits the ground: dust, chips and a shake. Only to be seen:
## nobody is hurt by it.
static func _smash_fx(game: DungeonGame, head: Vector3, landed: bool) -> void:
	Vfx.dust_ring(game, head, 0.45)
	Vfx.shards(game, head + Vector3(0, 0.08, 0), Color("6f6a62"), 7)
	game.camera_impact(0.12)
	game.sound.play_at("pedra", head, 0.8)
	game.sound.play_at("hit", head, 0.6 if landed else 0.35)

## The weapon scrapes stone: sparks and a ring. The blow goes on.
static func _wall_fx(game: DungeonGame, weapon: Dictionary, point: Vector3, normal: Vector3) -> void:
	var heavy: bool = str(weapon.get("classe", "")) == "pesada" or str(weapon.get("style", "")) == "smash"
	if game.player.attack_item == "":
		Vfx.burst(game, "poeira", point + normal * 0.1, 0.5)
		return
	Vfx.burst(game, "faisca", point + normal * 0.08, 0.9 if heavy else 0.6)
	if heavy:
		Vfx.burst(game, "poeira", point + normal * 0.1, 0.8)
		game.camera_impact(0.05)
	game.sound.play_at("aparo" if game.sound.streams.has("aparo") else "escudo", point, 0.45 if heavy else 0.28)

## Damage and effects of one hit, seen at `point` (where the weapon touched the
## body; null = the chest). Returns a short note for the message line.
static func apply_hit(game: DungeonGame, enemy, weapon: Dictionary, direction: Vector3, damage: float = -1.0, point: Variant = null) -> String:
	var amount: float = float(weapon.get("damage", 9.0)) if damage < 0 else damage
	var note: String = ""
	if weapon.has("sneak_mult") and not enemy.aggro:
		amount *= float(weapon["sneak_mult"])
		note = "Ataque furtivo!"
	var sneak: bool = game.player.sneaking and not enemy.aggro
	if sneak:
		amount *= game.sheet.sneak_attack_mult()
		note = "Ataque furtivo!"
	if weapon.has("crush") and enemy.armored:
		amount *= float(weapon["crush"])
		note = "Esmagou a armadura!"
	var hit: Dictionary = {}
	if weapon.has("stagger"):
		hit["stagger"] = float(weapon["stagger"])
	if weapon.has("knockback"):
		hit["knockback"] = float(weapon["knockback"])
	if weapon.has("crush") or str(weapon.get("style", "")) == "smash" and not weapon.has("cabo_so"):
		hit["crush"] = true
	if weapon.get("unico", {}).has("sela"):
		hit["sela"] = true
	amount = Uniques.before_hit(enemy, weapon, amount)
	amount = game.relics.before_hit(game, enemy, amount)
	var before: float = enemy.health
	var path: Array = weapon.get("proficiencias", [])
	# Strong blows (sneak attacks, crushed armour, heavy stuns) get a bigger burst.
	var strong: bool = note != "" or float(weapon.get("stagger", 0.0)) >= 1.1 or float(weapon.get("knockback", 3.0)) >= 6.0
	hit["forte"] = strong
	enemy.receive_damage(amount, direction, hit)
	game.hit_stop(0.075 if strong else 0.035)
	Vfx.enemy_hit(game, enemy, strong, weapon.has("crush"), point)
	# Practice: the monster teaches in proportion to the damage that landed.
	var dealt: float = clampf(minf(amount, before), 0.0, before)
	game.sheet.award_damage(enemy, dealt, path)
	game.relics.after_hit(game, enemy, dealt)
	Uniques.after_hit(game, enemy, weapon, dealt, point)
	# Bálsamo (Tratamento): each blow that lands heals the adventurer.
	if weapon.has("cura") and dealt > 0.0 and game.player.health > 0.0:
		game.player.health = minf(game.player.max_health, game.player.health + float(weapon["cura"]))
	if sneak:
		var value: float = float(EnemyTypes.info(enemy.kind).get("xp", 20)) * (1.0 + 0.25 * (enemy.level - 1))
		game.sheet.award("furtividade", value * 0.3 * dealt / enemy.maximum_health, enemy.level)
	if weapon.has("bleed") and enemy.alive:
		enemy.apply_bleed(float(weapon["bleed"].get("dps", 4.0)), float(weapon["bleed"].get("time", 4.0)), path)
		if note == "":
			note = "Ferida aberta: o monstro sangra."
	TechniqueMoves.on_land(game, enemy, weapon, direction)
	return note

## Releases a projectile and spends one unit of ammunition.
static func _shoot(game: DungeonGame, weapon: Dictionary) -> void:
	var count: int = maxi(1, int(weapon.get("hits", 1)))
	for i in count:
		# Extra shots of a technique fan out a little.
		_shoot_one(game, weapon, deg_to_rad(5.0) * (i - (count - 1) * 0.5))

static func _shoot_one(game: DungeonGame, weapon: Dictionary, spread: float) -> void:
	var player = game.player
	var ammo: String = game.ammo_for(weapon)
	if ammo != "":
		var free: bool = game.relics.on("municao") and randf() < game.relics.sum("municao")
		if not free and not game.inventory.remove(ammo, 1):
			game.message("Sem munição.", 1.5)
			return
		weapon = Items.with_ammo(weapon, ammo)
	var shot := Projectile.new()
	shot.game = game
	shot.weapon = weapon
	shot.ammo = ammo
	shot.direction = player.attack_facing.normalized().rotated(Vector3.UP, spread)
	shot.speed = float(weapon.get("projectile_speed", 22.0))
	shot.max_distance = float(weapon.get("range", 14.0))
	shot.pierce = int(weapon.get("pierce", 1)) + int(game.relics.sum("perfura"))
	var from: Vector3 = player.position + Vector3(0, Projectile.HEIGHT, 0) + shot.direction * 0.45
	shot.direction = Projectile.aimed(game, from, shot.direction, shot.max_distance)
	game.add_child(shot)
	shot.global_position = from
	game.sound.play_at("swing", player.global_position, 0.5)
	game.ui.refresh_inventory()
