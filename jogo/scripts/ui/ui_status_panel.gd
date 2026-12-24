extends Control
class_name UiStatusPanel
## Life, breath and food as iron troughs at the foot of the screen. The number
## of the life sits inside its trough; food only shows once it starts to matter.

signal open_requested

var game: DungeonGame
var cells: Dictionary = {}

## id: [title, place, size, liquid]
const BARS := {
	"health": ["Vida", Vector2(0, 0), Vector2(330, 30), "vida"],
	"stamina": ["Fôlego", Vector2(0, 32), Vector2(262, 22), "folego"],
	"food": ["Fome", Vector2(0, 56), Vector2(170, 18), "fome"],
}

## Tooltip of a bar, from the rules as they are now for this adventurer.
func tip_text(id: String) -> String:
	match id:
		"health":
			return "Não volta sozinha. Uma atadura cura %d." % UiMoodles.bandage_heal(game)
		"stamina":
			return "Correr, bater e esquivar gastam. Volta %s por segundo." % UiStyle.fmt(game.player.stamina_regen(game.player.food <= DungeonPlayer.HUNGRY), 1)
		"food":
			return "Cai com o tempo, e mais rápido se você correr. Abaixo de %d o fôlego demora a voltar." % roundi(DungeonPlayer.HUNGRY)
		"load":
			return UiMoodles.load_rule(game)
	return ""

func _init(game_ref: DungeonGame) -> void:
	game = game_ref
	custom_minimum_size = Vector2(330, 74)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in BARS:
		var bar := Bar.new()
		bar.title = BARS[id][0]
		bar.text_of = tip_text.bind(id)
		bar.liquid = BARS[id][3]
		bar.position = BARS[id][1]
		bar.size = BARS[id][2]
		bar.tooltip_text = bar.title
		bar.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				open_requested.emit())
		add_child(bar)
		var value := UiStyle.shadowed(UiStyle.label("", 14, UiStyle.TEXT, "bold"))
		value.position = Vector2(16, 2)
		value.visible = id == "health"
		bar.add_child(value)
		cells[id] = {"bar": bar, "value": value}

func refresh() -> void:
	var p = game.player
	if p == null:
		return
	_set_bar("health", p.health / p.max_health, str(ceili(p.health)))
	_set_bar("stamina", p.stamina / p.max_stamina, str(ceili(p.stamina)))
	_set_bar("food", p.food / 100.0, str(ceili(p.food)))
	cells["health"]["bar"].liquid = "sangrando" if p.bleeding else "vida"
	cells["food"]["bar"].visible = p.food < 60.0

func _set_bar(id: String, ratio: float, text: String) -> void:
	cells[id]["bar"].ratio = ratio
	if cells[id]["value"].text != text:
		cells[id]["value"].text = text

class Bar extends Control:
	var title: String = ""
	var text_of: Callable
	var liquid: String = "vida"
	var ratio: float = 1.0
	## What was just lost stays pale for a moment before it drains.
	var _trail: float = 1.0
	var _wait: float = 0.0
	var _drawn: String = ""
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _process(delta: float) -> void:
		if ratio < _trail:
			_wait += delta
			if _wait > 0.35:
				_trail = maxf(ratio, _trail - delta * 0.7)
		else:
			_trail = ratio
			_wait = 0.0
		var key := "%s%d|%d" % [liquid, roundi(ratio * size.x), roundi(_trail * size.x)]
		if key != _drawn:
			_drawn = key
			queue_redraw()
	func _draw() -> void:
		UiStyle.draw_bar(self, Rect2(Vector2.ZERO, size), ratio, liquid, _trail)
	func _make_custom_tooltip(_for_text: String) -> Object:
		return UiStyle.tip(title, str(text_of.call()))
