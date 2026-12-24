extends UiWindow
class_name UiRelicWindow
## Choosing a relic: three from a reliquary, two from a blood altar (which
## takes maximum life). Closing without choosing leaves the offer there.

var game: DungeonGame
var cards: HBoxContainer
var note: Label
var _feature: Dictionary = {}
var _cost: int = 0

func _init(owner_game: DungeonGame) -> void:
	super._init("Relicário", UiIcon.new("star", UiStyle.ACCENT), 900, 430)
	game = owner_game
	note = UiStyle.label("", 14, UiStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 860
	body.add_child(note)
	cards = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 14)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(cards)

func open(feature: Dictionary, offer: Array, cost: int) -> void:
	_feature = feature
	_cost = cost
	set_title("Relicário" if cost == 0 else "Altar de sangue")
	note.text = "Escolha uma. Ela fica com você até a morte." if cost == 0 else "O altar quer %d da sua vida máxima, para sempre. Em troca, uma destas." % cost
	for child in cards.get_children():
		child.queue_free()
	for id in offer:
		cards.add_child(_card(id))
	if offer.is_empty():
		note.text = "Não sobrou nenhuma relíquia que você já não carregue."
	show()

func _card(id: String) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.07, 0.07, 0.065, 0.95), Relics.color(id).darkened(0.35), 1, Vector4(16, 16, 16, 14)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var gem := UiRelicIcon.new(id, 64)
	gem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(gem)
	var title := UiStyle.label(Relics.title(id), 18, UiStyle.TEXT, "semibold")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	var text := UiStyle.label(Relics.text(id), 14, UiStyle.MUTED)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(text)
	var take := UiStyle.button("Pegar" if _cost == 0 else "Pagar com sangue", func(): choose(id))
	take.custom_minimum_size.y = 36
	col.add_child(take)
	return panel

func choose(id: String) -> void:
	if Features.take(game, _feature, id, _cost):
		game.ui.close_all()
