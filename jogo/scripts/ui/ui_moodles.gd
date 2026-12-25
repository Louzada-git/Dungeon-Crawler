extends VBoxContainer
class_name UiMoodles
## What is wrong with the adventurer, in words, stacked over the life bar.
## Each word appears only while the condition is real in the simulation and
## its tooltip states the rule behind it.

## Good, mild, bad, severe, deadly.
const COLORS := [Color("9db384"), Color("c9b98f"), Color("d9a050"), Color("d96a48"), Color("e8402c")]

var game: DungeonGame
var tiles: Dictionary = {}
var _signature: String = ""

func _init(game_ref: DungeonGame) -> void:
	game = game_ref
	add_theme_constant_override("separation", -4)
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Current list of active indicators, most severe first.
func compute() -> Array:
	var p = game.player
	var out: Array = []
	if p == null or p.health <= 0:
		return out
	var bandage: String = "Use uma atadura" + game.quick_bar.key_hint("bandage") + "."
	var ration: String = "Coma alguma coisa" + game.quick_bar.key_hint("ration") + "."
	if p.bleeding:
		out.append({"id": "bleeding", "icon": "drop", "level": 3, "title": "Sangrando", "text": "Perde %s de vida por segundo.\n%s" % [UiStyle.fmt(DungeonPlayer.BLEED_PER_SECOND, 1), bandage]})
	var life: float = p.health / p.max_health
	if life < 0.75:
		var lv: int = 1 if life >= 0.5 else (2 if life >= 0.25 else (3 if life >= 0.12 else 4))
		var names := ["Machucado", "Ferido", "Gravemente ferido", "Quase morto"]
		out.append({"id": "hurt", "icon": "heart_crack", "level": lv, "title": names[lv - 1], "text": "Vida %d de %d. Não volta sozinha.\nUma atadura cura %d." % [ceili(p.health), roundi(p.max_health), bandage_heal(game)]})
	if p.food <= 0:
		out.append({"id": "food", "icon": "bread", "level": 4, "title": "Morrendo de fome", "text": "Perde %s de vida por segundo e o fôlego recupera devagar.\n%s" % [UiStyle.fmt(DungeonPlayer.STARVE_PER_SECOND, 1), ration]})
	elif p.food <= DungeonPlayer.HUNGRY:
		out.append({"id": "food", "icon": "bread", "level": 2, "title": "Faminto", "text": "Comida %d. O fôlego volta %s por segundo em vez de %s.\n%s" % [ceili(p.food), UiStyle.fmt(p.stamina_regen(true), 1), UiStyle.fmt(p.stamina_regen(false), 1), ration]})
	elif p.food <= 30:
		out.append({"id": "food", "icon": "bread", "level": 1, "title": "Com fome", "text": "Comida %d. Abaixo de %d o fôlego demora a voltar." % [ceili(p.food), roundi(DungeonPlayer.HUNGRY)]})
	# Runs every frame: the item data (cached) is enough, the full numbers of the
	# weapon (a deep copy with perks) only when stamina is near its cost.
	var held: Dictionary = Items.info(game.inventory.equipped) if game.inventory.equipped != "" else CharacterSheet.base_stats("")
	var ammo: String = game.ammo_for(held)
	if ammo != "" and game.inventory.count(ammo) <= 0:
		out.append({"id": "ammo", "icon": "arrow", "level": 2, "title": "Sem munição", "text": "%s sem %ss. Tem mais nos baús e nos monstros mortos." % [str(held.get("name", "")), str(Items.info(ammo).get("name", ammo)).to_lower()]})
	var cost: float = float(held.get("cost", 10.0))
	if p.stamina < cost + 5.0:
		cost = float(game.sheet.weapon_stats(game.inventory.equipped).get("cost", cost))
	if p.stamina < cost:
		out.append({"id": "stamina", "icon": "lungs", "level": 3, "title": "Exausto", "text": "Sem fôlego para bater. O golpe gasta %s." % UiStyle.num(cost)})
	elif p.stamina < p.dodge_cost():
		out.append({"id": "stamina", "icon": "lungs", "level": 2, "title": "Ofegante", "text": "Fôlego %d. Esquivar gasta %s." % [floori(p.stamina), UiStyle.num(p.dodge_cost())]})
	var w: float = game.inventory.weight()
	if w > lerpf(game.inventory.comfort, game.inventory.capacity, 0.57):
		var factor: float = lerpf(1.0, 0.72, (w - game.inventory.comfort) / (game.inventory.capacity - game.inventory.comfort))
		out.append({"id": "load", "icon": "weight", "level": 2, "title": "Sobrecarregado", "text": "%d%% mais lento.\n%s" % [roundi((1.0 - factor) * 100.0), load_rule(game)]})
	if p.can_block():
		out.append({"id": "guard", "icon": "shield", "level": 0, "title": "Em guarda", "text": "Golpes de frente dão %d%% menos dano e gastam fôlego." % roundi(game.sheet.block_reduction(game.inventory.equipped) * 100)})
	return out

## What a bandage heals for this adventurer (Tratamento makes it more).
static func bandage_heal(owner_game: DungeonGame) -> int:
	return roundi(float(Items.info("bandage").get("heal", 0.0)) * owner_game.sheet.heal_mult())

## What the backpack weighs and the most it holds (Força raises it).
static func load_rule(owner_game: DungeonGame) -> String:
	return "%s kg / %s kg" % [UiStyle.fmt(owner_game.inventory.weight()), UiStyle.num(owner_game.inventory.capacity)]

func refresh() -> void:
	var list: Array = compute()
	var parts: PackedStringArray = []
	for m in list:
		parts.append("%s:%d:%s" % [m["id"], m["level"], m["text"]])
	var signature := "|".join(parts)
	if signature == _signature:
		return
	_signature = signature
	var keep: Dictionary = {}
	var order: int = 0
	for m in list:
		keep[m["id"]] = true
		var tile: Control = tiles.get(m["id"])
		var fresh: bool = tile == null
		if fresh:
			tile = Word.new()
			add_child(tile)
			tiles[m["id"]] = tile
		var previous: int = tile.get_meta("level", -1)
		tile.set_meta("level", m["level"])
		tile.set_meta("title", m["title"])
		tile.set_meta("text", m["text"])
		tile.tooltip_text = m["title"]
		tile.text = m["title"]
		UiStyle.set_color(tile, COLORS[clampi(m["level"], 0, 4)])
		move_child(tile, order)
		order += 1
		if fresh or previous != m["level"]:
			_pop(tile)
	for id in tiles.keys():
		if not keep.has(id):
			tiles[id].queue_free()
			tiles.erase(id)

func _pop(word: Control) -> void:
	word.modulate = Color(2.2, 2.0, 1.8)
	var tween := word.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(word, "modulate", Color.WHITE, 0.6)

class Word extends Label:
	func _init() -> void:
		add_theme_font_override("font", UiStyle.font("semibold"))
		add_theme_font_size_override("font_size", UiStyle.fs(15))
		UiStyle.shadowed(self)
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	func _make_custom_tooltip(_for_text: String) -> Object:
		return UiStyle.tip(get_meta("title", ""), get_meta("text", ""), COLORS[clampi(get_meta("level", 1), 0, 4)])
