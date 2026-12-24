extends UiWindow
class_name UiRelicWindow
## Choosing a relic: three from a reliquary, two from a blood altar (which
## takes maximum life). Closing without choosing leaves the offer there.

var game: DungeonGame
var cards: VBoxContainer
var note: Label
var _feature: Dictionary = {}
var _cost: int = 0

func _init(owner_game: DungeonGame) -> void:
	super._init("Relicário", 640, 330)
	game = owner_game
	note = UiStyle.label("", 14, UiStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 600
	body.add_child(note)
	cards = VBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(cards)

func open(feature: Dictionary, offer: Array, cost: int) -> void:
	_feature = feature
	_cost = cost
	set_title("Relicário" if cost == 0 else "Altar de sangue")
	note.text = "Escolha uma." if cost == 0 else "Custa %d da sua vida máxima, e não volta. Escolha uma ou feche." % cost
	for child in cards.get_children():
		child.queue_free()
	for id in offer:
		cards.add_child(_card(id))
	if offer.is_empty():
		note.text = "Você já tem todas."
	show()

## One relic: the whole slab is the button.
func _card(id: String) -> Control:
	var b := UiStyle.button("", func(): choose(id))
	b.name = "Pegar_" + id
	b.custom_minimum_size = Vector2(606, 82)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	var stone := UiRelicIcon.new(id, 46)
	stone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stone)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", -2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(UiStyle.label(Relics.title(id), 17, UiStyle.TEXT, "semibold"))
	var text := UiStyle.label(Relics.text(id), 14, UiStyle.MUTED)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(text)
	return b

func choose(id: String) -> void:
	if Features.take(game, _feature, id, _cost):
		game.ui.close_all()
