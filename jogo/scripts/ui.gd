extends CanvasLayer
class_name DungeonUI
## HUD root. The picture stays clear: weapon in hand and life at the bottom left,
## what the keys hold at the bottom right, the floor's guard at the top. The
## windows open by key. Pieces live in scripts/ui/.

const HELP_ROWS := [
	[["W", "A", "S", "D"], "Andar"],
	[["Shift"], "Correr"],
	[["Espaço"], "@esquiva"],
	[["Botão dir."], "Guarda. Na hora certa, apara o golpe"],
	[["Mouse"], "Virar a câmera em 3ª pessoa (Alt solta o cursor)"],
	[["C"], "Agachar"],
	[["Botão esq."], "Bater. Segure para emendar os golpes"],
	[["E"], "Usar o que estiver perto"],
	[["I", "Tab"], "Mochila"],
	[["M"], "Mapa"],
	[["H"], "Saúde e personagem"],
	[["1", "…", "9"], "Itens da barra (arraste da mochila)"],
	[["@habilidades"], "Habilidades"],
	[["T"], "Montar habilidades"],
	[["P"], "Proficiências"],
	[["F5"], "Salvar"],
]

## The same list for the pad.
const PAD_ROWS := [
	[["ls"], "Andar"],
	[["l3"], "Correr"],
	[["a"], "@esquiva"],
	[["lt"], "Guarda. Na hora certa, apara o golpe"],
	[["rs"], "Mirar. Em 3ª pessoa, vira a câmera"],
	[["r3"], "Agachar"],
	[["rt"], "Bater. Segure para emendar os golpes"],
	[["x"], "Usar o que estiver perto"],
	[["left", "right"], "Escolher um item da barra"],
	[["up"], "Usar o item escolhido"],
	[["@habilidades"], "Habilidades"],
	[["back"], "Mochila"],
	[["lb", "rb"], "Nas janelas, passar para a outra"],
	[["down"], "Mapa"],
	[["start"], "Pausa"],
]

var game: DungeonGame
var root: Control
var hud: Control
var modal: Control
var relic_window: UiRelicWindow
var choice_panel: UiWindow
var title_screen: UiTitle
var relic_strip: GridContainer
var _shown_relics: int = -1
var title_card: VBoxContainer
var _title_tween: Tween
var numbers_button: Button
## The merchant's window (E next to him).
var shop_window: UiShopWindow
var dim: ColorRect
var vignette: TextureRect
var inventory: UiInventory
var inventory_panel: UiWindow
var status_panel: UiStatusPanel
var moodles: UiMoodles
var hotbar: UiHotbar
var hands: PanelContainer
var hands_icon: TextureRect
var hands_ammo: Label
var hands_fists: UiIcon
var tracker: VBoxContainer
var _tracker_text: String = ""
var _tracker_time: float = 0.0
var area_label: Label
var objective: Label
var prompt_row: HBoxContainer
var toast_row: HBoxContainer
var badge_row: HBoxContainer
var prompt_box: PanelContainer
## Holds the key or the button of the prompt.
var prompt_key: HBoxContainer
var vibration_button: Button
var map_hint: HBoxContainer
var prompt_text: Label
var toast: PanelContainer
var toast_label: Label
var paused_badge: PanelContainer
var boss_bar: UiBossBar
var prof_window: UiProficiencyWindow
var tech_window: UiTechniqueWindow
var creation_panel: UiCreationPanel
var level_banner: UiLevelBanner
var end_buttons: HBoxContainer
var health_panel: UiHealthWindow
var map_panel: UiWindow
var full_map: DungeonMapView
var mini_map: DungeonMapView
var pause_panel: UiWindow
var pause_title: Label
var pause_note: Label
var controls_box: Control
## Key caps of the habilidade row in the controls list.
var technique_help_keys: HBoxContainer
## The dodge line of the controls list (its cost changes with Agilidade and Acrobacia).
var dodge_help: Label
var sound_button: Button
var psx_button: Button
var camera_button: Button
## Third person: small cross in the middle of the screen, where blows and shots go.
var crosshair: Control
var pause_confirm: bool = false
var ending_panel: UiWindow
var end_title: Label
var end_note: Label
var end_stats: GridContainer
var _time: float = 0.0
## The interface is laid out for this size; a wider or taller screen has `spare`
## pixels, and each piece in `_places` keeps its side of it (see _fit).
const BASE := Vector2(1440, 900)
var spare: Vector2 = Vector2.ZERO
var _places: Array = []
var _last_hands: String = ""
var _last_prompt: String = ""
## When the HUD last refreshed in full (see update_hud).
var _last_full_ms: int = -1000

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiStyle.build_theme()
	UiItemTooltip.inventory = game.inventory
	UiItemTooltip.sheet = game.sheet
	add_child(root)
	_build_effects()
	_build_hud()
	_build_modals()
	_build_extras()
	_place(hands, Vector2(0, 1))
	_place(status_panel, Vector2(0, 1))
	_place(moodles, Vector2(0, 1))
	_place(hotbar, Vector2(0, 1))
	_place(tracker, Vector2(1, 0))
	_place(boss_bar, Vector2(0.5, 0))
	_place(level_banner, Vector2(0.5, 0))
	_place(crosshair, Vector2(0.5, 0.5))
	for row in [prompt_row, badge_row, toast_row]:
		_place(row, Vector2(0.5, 1))
	_place(health_panel, Vector2(1, 0))
	_place(prof_window, Vector2(0.5, 0))
	_place(tech_window, Vector2(0.5, 0))
	root.resized.connect(_fit)
	_fit()
	update_hud()

## `side`: 0 keeps to the left or top, 1 to the right or bottom, 0.5 to the middle.
func _place(node: Control, side: Vector2) -> void:
	_places.append([node, node.position, side])

func _fit() -> void:
	spare = (root.size - BASE).max(Vector2.ZERO)
	for place in _places:
		place[0].position = (place[1] + spare * place[2]).round()

# --- construction ------------------------------------------------------------

func _build_effects() -> void:
	# Red edges when life is low, under every panel.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.55, 0.02, 0.02, 0.0))
	gradient.set_color(1, Color(0.55, 0.02, 0.02, 0.85))
	gradient.add_point(0.55, Color(0.55, 0.02, 0.02, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.05, 1.05)
	texture.width = 256
	texture.height = 160
	vignette = TextureRect.new()
	vignette.texture = texture
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.modulate.a = 0.0
	root.add_child(vignette)

func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	# Where you are and what to do, top right: shows when it changes, then goes.
	tracker = VBoxContainer.new()
	tracker.add_theme_constant_override("separation", -4)
	tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker.position = Vector2(924, 12)
	tracker.custom_minimum_size = Vector2(500, 0)
	hud.add_child(tracker)
	area_label = UiStyle.shadowed(UiStyle.label("", 18, UiStyle.TEXT, "bold"))
	area_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tracker.add_child(area_label)
	objective = UiStyle.shadowed(UiStyle.label("", 14, UiStyle.MUTED))
	objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tracker.add_child(objective)
	status_panel = UiStatusPanel.new(game)
	status_panel.position = Vector2(104, 900 - 90)
	status_panel.open_requested.connect(toggle_health)
	hud.add_child(status_panel)
	moodles = UiMoodles.new(game)
	moodles.position = Vector2(20, 900 - 102 - 220)
	moodles.size = Vector2(300, 220)
	hud.add_child(moodles)
	_build_crosshair()
	hotbar = UiHotbar.new(game, self)
	hotbar.position = Vector2(1424, 900 - 76)
	hud.add_child(hotbar)
	_build_hands()
	_build_prompts()
	boss_bar = UiBossBar.new(game)
	hud.add_child(boss_bar)
	inventory = UiInventory.new(game, self)
	hud.add_child(inventory)
	inventory_panel = inventory.bag_window
	health_panel = UiHealthWindow.new(game, self)
	health_panel.hide()
	hud.add_child(health_panel)
	prof_window = UiProficiencyWindow.new(game, self)
	prof_window.hide()
	hud.add_child(prof_window)
	tech_window = UiTechniqueWindow.new(game, self)
	tech_window.hide()
	hud.add_child(tech_window)
	level_banner = UiLevelBanner.new()
	hud.add_child(level_banner)
	mini_map = DungeonMapView.new()
	mini_map.game = game
	mini_map.hide()
	hud.add_child(mini_map)

func _build_hands() -> void:
	hands = HandsCard.new()
	hands.ui = self
	hands.position = Vector2(16, 900 - 92)
	hands.custom_minimum_size = Vector2(80, 80)
	hands.add_theme_stylebox_override("panel", UiStyle.recess("vao", Vector4(11, 11, 11, 11)))
	hands.mouse_filter = Control.MOUSE_FILTER_STOP
	hands.tooltip_text = "Em mãos"
	hud.add_child(hands)
	hands_icon = TextureRect.new()
	hands_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hands_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hands_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hands.add_child(hands_icon)
	hands_fists = UiIcon.new("soco", UiStyle.MUTED)
	hands.add_child(hands_fists)
	hands_ammo = UiStyle.shadowed(UiStyle.label("", 15, UiStyle.TEXT, "bold"))
	hands_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hands_ammo.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hands_ammo.size_flags_vertical = Control.SIZE_FILL
	hands.add_child(hands_ammo)

## Full-width row that keeps its child centered as the text changes size.
func _center_row(y: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.position = Vector2(0, y)
	row.size = Vector2(1440, 0)
	hud.add_child(row)
	return row

func _build_prompts() -> void:
	prompt_row = _center_row(900 - 170)
	toast_row = _center_row(900 - 210)
	badge_row = _center_row(900 - 130)
	prompt_box = PanelContainer.new()
	prompt_box.add_theme_stylebox_override("panel", UiStyle.empty_box())
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_row.add_child(prompt_box)
	prompt_box.hide()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_box.add_child(row)
	prompt_key = HBoxContainer.new()
	prompt_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(prompt_key)
	_fill_prompt_key()
	prompt_text = UiStyle.shadowed(UiStyle.label("", 16, UiStyle.TEXT, "medium"))
	prompt_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(prompt_text)
	toast = PanelContainer.new()
	toast.add_theme_stylebox_override("panel", UiStyle.empty_box())
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_row.add_child(toast)
	toast_label = UiStyle.shadowed(UiStyle.label("", 16, UiStyle.TEXT))
	toast.add_child(toast_label)
	paused_badge = PanelContainer.new()
	paused_badge.add_theme_stylebox_override("panel", UiStyle.empty_box())
	paused_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_child(paused_badge)
	paused_badge.add_child(UiStyle.shadowed(UiStyle.label("Jogo parado", 14, UiStyle.MUTED)))
	paused_badge.hide()

func _build_modals() -> void:
	modal = Control.new()
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(modal)
	dim = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(dim)
	modal.hide()
	_build_map()
	_build_pause()
	_build_ending()
	shop_window = UiShopWindow.new(game)
	_centered(shop_window)
	shop_window.close_requested.connect(close_all)
	creation_panel = UiCreationPanel.new()
	_centered(creation_panel)
	creation_panel.confirmed.connect(_on_creation_confirmed)
	refresh_technique_keys()

func _centered(window: UiWindow) -> void:
	window.position = (BASE - window.custom_minimum_size) * 0.5
	_place(window, Vector2(0.5, 0.5))
	modal.add_child(window)
	window.hide()

func _build_map() -> void:
	map_panel = UiWindow.new("Mapa", 1060, 740)
	map_panel.close_requested.connect(close_all)
	_centered(map_panel)
	full_map = DungeonMapView.new()
	full_map.game = game
	full_map.large = true
	full_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	full_map.clip_contents = true
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiStyle.box(Color(0.015, 0.018, 0.018, 0.96), UiStyle.BORDER_SOFT, 1, Vector4(0, 0, 0, 0)))
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(full_map)
	map_panel.body.add_child(frame)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 18)
	map_panel.body.add_child(legend)
	for entry in [["arrow", Color("faf0d6"), "Você"], ["tent", Color("79c9a4"), "Abrigo"], ["chest", Color("c99a5b"), "Baú"], ["play", Color("9fdc8f"), "Descida (vermelha: trancada)"], ["diamond", Color("4f665f"), "Já visto"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		item.add_child(UiIcon.new(entry[0], entry[1], 16))
		item.add_child(UiStyle.label(entry[2], 13, UiStyle.MUTED))
		legend.add_child(item)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_child(spacer)
	map_hint = HBoxContainer.new()
	map_hint.add_theme_constant_override("separation", 18)
	legend.add_child(map_hint)
	map_hint.add_child(UiStyle.label("A roda aproxima, arrastar move, duplo clique centraliza", 13, UiStyle.DIM))
	map_hint.add_child(UiStyle.keycap("M"))
	map_hint.add_child(UiStyle.label("fecha", 13, UiStyle.DIM))

func _build_pause() -> void:
	pause_panel = UiWindow.new("Pausa", 780, 430)
	pause_panel.close_requested.connect(close_all)
	_centered(pause_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pause_panel.body.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.custom_minimum_size.x = 230
	row.add_child(left)
	pause_title = UiStyle.label("Jogo pausado", 20, UiStyle.TEXT, "semibold")
	pause_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(pause_title)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	left.add_child(gap)
	for entry in [["Continuar", close_all], ["Salvar", func(): game.save_game(); close_all()]]:
		var b := UiStyle.button(entry[0], entry[1])
		b.custom_minimum_size.y = 34
		left.add_child(b)
	sound_button = UiStyle.button("Som: ligado", func():
		game.sound.enabled = not game.sound.enabled
		sound_button.text = "Som: ligado" if game.sound.enabled else "Som: desligado"
	)
	sound_button.custom_minimum_size.y = 34
	left.add_child(sound_button)
	psx_button = UiStyle.button(psx_label(), func():
		game.set_psx_strength((game.psx.strength + 1) % 3)
		psx_button.text = psx_label()
	)
	psx_button.custom_minimum_size.y = 34
	psx_button.tooltip_text = "Pixels grandes, menos cores e vértices que tremem, como no PlayStation 1."
	left.add_child(psx_button)
	camera_button = UiStyle.button(camera_label(), func():
		game.set_camera_mode(GameCamera.ISO if game.third_person() else GameCamera.THIRD)
	)
	camera_button.custom_minimum_size.y = 34
	camera_button.tooltip_text = "Isométrica: vista de cima, mira com o cursor.\nTerceira pessoa: câmera atrás do personagem, mira com o meio da tela."
	left.add_child(camera_button)
	numbers_button = UiStyle.button("", func():
		game.show_numbers = not game.show_numbers
		game.save_setting("jogo", "numeros", game.show_numbers)
		numbers_button.text = "Números de dano: %s" % ("ligados" if game.show_numbers else "desligados"))
	numbers_button.text = "Números de dano: %s" % ("ligados" if game.show_numbers else "desligados")
	numbers_button.custom_minimum_size.y = 34
	left.add_child(numbers_button)
	vibration_button = UiStyle.button("", func():
		game.gamepad.set_vibration(not game.gamepad.vibration)
		vibration_button.text = vibration_label())
	vibration_button.text = vibration_label()
	vibration_button.custom_minimum_size.y = 34
	vibration_button.visible = game.gamepad.active
	left.add_child(vibration_button)
	var restart := UiStyle.button("Começar de novo", confirm_restart)
	restart.custom_minimum_size.y = 34
	left.add_child(restart)
	var quit := UiStyle.button("Salvar e sair", func():
		if game.save_game(false):
			get_tree().quit()
	)
	quit.custom_minimum_size.y = 34
	left.add_child(quit)
	pause_note = UiStyle.label("", 13, UiStyle.WARN)
	pause_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(pause_note)
	row.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	right.add_child(UiStyle.caps("Controles", 11, UiStyle.MUTED))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 7)
	right.add_child(grid)
	controls_box = grid
	_fill_help()

## The list of controls, for the device in use.
func _fill_help() -> void:
	var grid: GridContainer = controls_box
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for entry in (PAD_ROWS if game.gamepad.active else HELP_ROWS):
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", 3)
		keys.custom_minimum_size.x = 170
		keys.alignment = BoxContainer.ALIGNMENT_END
		if entry[0][0] == "@habilidades":
			# The player's own keys, filled by refresh_technique_keys.
			technique_help_keys = keys
			_fill_technique_help()
		elif game.gamepad.active:
			for id in entry[0]:
				keys.add_child(UiPadGlyph.new(game.gamepad, id, 24))
		else:
			for key in entry[0]:
				keys.add_child(UiStyle.keycap(key, 12))
		grid.add_child(keys)
		var line := UiStyle.label(entry[1], 13, UiStyle.TEXT)
		if entry[1] == "@esquiva":
			dodge_help = line
			line.text = dodge_text()
		grid.add_child(line)

func _build_ending() -> void:
	ending_panel = UiWindow.new("Fim", 640, 330, false)
	_centered(ending_panel)
	ending_panel.draggable = false
	end_title = UiStyle.label("", 28, UiStyle.TEXT, "bold")
	ending_panel.body.add_child(end_title)
	end_note = UiStyle.label("", 15, UiStyle.MUTED)
	end_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ending_panel.body.add_child(end_note)
	var rule := ColorRect.new()
	rule.color = UiStyle.BORDER_SOFT
	rule.custom_minimum_size.y = 1
	ending_panel.body.add_child(rule)
	end_stats = GridContainer.new()
	end_stats.columns = 2
	end_stats.add_theme_constant_override("h_separation", 24)
	end_stats.add_theme_constant_override("v_separation", 6)
	ending_panel.body.add_child(end_stats)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ending_panel.body.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	ending_panel.body.add_child(buttons)
	end_buttons = buttons

## Relic strip, region name across the screen, relic choice and the last choice.
func _build_extras() -> void:
	relic_strip = GridContainer.new()
	relic_strip.columns = 11
	relic_strip.position = Vector2(18, 18)
	relic_strip.add_theme_constant_override("h_separation", 3)
	relic_strip.add_theme_constant_override("v_separation", 3)
	hud.add_child(relic_strip)
	title_card = VBoxContainer.new()
	title_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_card.offset_top = 180
	title_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_card.modulate.a = 0.0
	for entry in [["Titulo", 104, Color("ddd3bd")], ["Frase", 19, Color("b9ad93")]]:
		var line := UiStyle.shadowed(UiStyle.heading("", entry[1], entry[2]) if entry[0] == "Titulo" else UiStyle.label("", entry[1], entry[2]))
		line.name = entry[0]
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_card.add_child(line)
	root.add_child(title_card)
	relic_window = UiRelicWindow.new(game)
	relic_window.close_requested.connect(close_all)
	_centered(relic_window)
	relic_window.hide()
	var ending: Dictionary = Features.STONES.get("final", {})
	choice_panel = UiWindow.new(str(ending.get("titulo", "")), 640, 330)
	choice_panel.close_requested.connect(close_all)
	_centered(choice_panel)
	choice_panel.hide()
	var text := UiStyle.label(str(ending.get("texto", "")), 16, UiStyle.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 600
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	choice_panel.body.add_child(text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	choice_panel.body.add_child(row)
	for entry in [["Inundar e ir embora", func(): game.finish_descent()], ["Continuar descendo", func(): game.go_past_the_furnace()]]:
		var b := UiStyle.button(entry[0], entry[1])
		b.custom_minimum_size = Vector2(280, 38)
		row.add_child(b)

func big_title(title: String, text: String) -> void:
	if title_card == null or game.test_mode:
		return
	title_card.get_node("Titulo").text = title
	title_card.get_node("Frase").text = text
	if _title_tween:
		_title_tween.kill()
	_title_tween = create_tween()
	_title_tween.tween_property(title_card, "modulate:a", 1.0, 0.5)
	_title_tween.tween_interval(2.6)
	_title_tween.tween_property(title_card, "modulate:a", 0.0, 1.0)

func open_relics(feature: Dictionary, offer: Array, cost: int) -> void:
	if game.ended:
		return
	hide_panels()
	modal.show()
	dim.show()
	relic_window.open(feature, offer, cost)
	get_tree().paused = true
	update_hud()

func show_final_choice() -> void:
	hide_panels()
	modal.show()
	dim.show()
	choice_panel.show()
	get_tree().paused = true

func show_title(loaded: bool) -> void:
	hud.hide()
	title_screen = UiTitle.new()
	root.add_child(title_screen)
	title_screen.build(loaded, game.current_floor)
	title_screen.chosen.connect(func(what: String):
		if what == "sair":
			get_tree().quit()
			return
		title_screen.queue_free()
		title_screen = null
		hud.show()
		if what == "nova":
			game.restart()
		else:
			game.leave_title(loaded))
	get_tree().paused = true

func _refresh_relics() -> void:
	if relic_strip == null or _shown_relics == game.relics.owned.size():
		return
	_shown_relics = game.relics.owned.size()
	for child in relic_strip.get_children():
		child.queue_free()
	for id in game.relics.owned:
		relic_strip.add_child(UiRelicIcon.new(id, 28))

# --- per frame -----------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if game == null or game.player == null:
		return
	var low: float = clampf((35.0 - game.player.health) / 35.0, 0.0, 1.0)
	var target: float = 0.0
	if game.player.health > 0 and low > 0:
		target = low * (0.55 + 0.25 * sin(_time * (2.2 + low * 2.5)))
	vignette.modulate.a = lerpf(vignette.modulate.a, target, minf(1.0, delta * 6.0))
	# A clear picture over the whole screen still costs its price.
	vignette.visible = vignette.modulate.a > 0.003
	_tracker_time = maxf(0.0, _tracker_time - delta)
	tracker.modulate.a = move_toward(tracker.modulate.a, 1.0 if _tracker_time > 0.0 or modal.visible else 0.0, delta * 2.5)
	# The game node stops while paused (inventory, map, pause menu), so the cursor
	# and the HUD are kept current from here, which always runs.
	game.update_cursor()
	if get_tree().paused:
		update_hud(true)

## Brings the HUD up to date. Called after every change, and every frame with
## every_frame = true: then the parts that look around the floor (indicators,
## what E does here, the nearest container) refresh ten times a second, and the
## bars and timers every frame.
func update_hud(every_frame: bool = false) -> void:
	if game == null or game.player == null or status_panel == null:
		return
	var now: int = Time.get_ticks_msec()
	var full: bool = not every_frame or now - _last_full_ms >= 100
	if full:
		_last_full_ms = now
	if crosshair:
		crosshair.visible = game.third_person() and not cursor_needed()
	status_panel.refresh()
	if full:
		moodles.refresh()
		inventory.update_bars()
	hotbar.refresh()
	if full and health_panel.visible:
		health_panel.refresh()
	if full and prof_window.visible:
		prof_window.refresh()
	if full and tech_window.visible:
		tech_window.refresh()
	_update_hands()
	var area: String = game.layout.room_name(game.player.position)
	if game.generated:
		area = "%s, andar %d" % [area, game.current_floor]
	if area_label.text != area:
		area_label.text = area
	objective.text = game.objective_text()
	var both: String = area + objective.text
	if both != _tracker_text:
		_tracker_text = both
		_tracker_time = 5.0
	boss_bar.refresh()
	_refresh_relics()
	if full:
		_update_prompt()
	_update_toast()

func _update_hands() -> void:
	var id: String = game.inventory.equipped
	var ammo: String = game.ammo_for(Items.info(id))
	var left: int = game.inventory.count(ammo) if ammo != "" else -1
	var key := "%s|%d" % [id, left]
	if key == _last_hands:
		return
	_last_hands = key
	hands.item_id = id
	hands_icon.texture = UiStyle.item_icon(id)
	hands_fists.visible = id == ""
	hands_ammo.text = str(left) if left >= 0 else ""
	UiStyle.set_color(hands_ammo, UiStyle.TEXT if left > 0 else UiStyle.BAD)

func _update_prompt() -> void:
	var raw: String = "" if any_panel() or game.ended else game.interaction_text()
	if raw != _last_prompt:
		_last_prompt = raw
		if raw == "":
			prompt_box.hide()
		else:
			var text: String = raw
			if raw.begins_with("E "):
				text = raw.substr(1).strip_edges()
			prompt_text.text = text
			prompt_box.show()
	paused_badge.visible = inventory.is_open and not game.ended and not game.gamepad.active

func _update_toast() -> void:
	var active: bool = game.message_time > 0 and game.message_text != "" and not game.ended
	toast.visible = active
	if not active:
		return
	if toast_label.text != game.message_text:
		toast_label.text = game.message_text
	toast.modulate.a = clampf(game.message_time / 0.6, 0.0, 1.0)
	toast_row.position.y = spare.y + 900 - 210 if (prompt_box.visible or paused_badge.visible) else spare.y + 900 - 170

# --- panels --------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if game == null or game.ended or game.choosing_character or game.title_open:
		return
	if typing():
		return
	# Choosing a key for a habilidade slot (T window): the next key press is it.
	if tech_window != null and tech_window.capturing >= 0 and event is InputEventKey and event.pressed and not event.echo:
		tech_window.capture_key(event.physical_keycode)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_T:
			toggle_techniques()
			get_viewport().set_input_as_handled()
			return
		var tech_slot: int = game.technique_slot_for_key(event.physical_keycode)
		if not any_panel() and tech_slot >= 0:
			game.player.request_technique(tech_slot)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_H:
			toggle_health()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_P:
			toggle_proficiencies()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
			var quick: int = event.physical_keycode - KEY_1
			# Backpack open with an item selected: the number puts it in that slot.
			var picked: String = inventory.bag_list.selected_id if inventory.is_open else ""
			if picked == "" and inventory.is_open:
				picked = inventory.loot_list.selected_id
			if picked != "":
				game.quick_bar.assign(quick, picked)
				game.message("%s na tecla %d." % [Items.info(picked).get("name", picked), quick + 1], 2)
				get_viewport().set_input_as_handled()
				return
			if not any_panel():
				press_quick(quick)
				get_viewport().set_input_as_handled()
				return
	if shop_window.visible and event.is_action_pressed("interact"):
		close_all()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory"):
		toggle_inventory()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map"):
		toggle_map()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("escape"):
		toggle_pause()
		get_viewport().set_input_as_handled()

func any_panel() -> bool:
	return modal.visible or (inventory != null and inventory.is_open)

func hide_panels() -> void:
	for p in [map_panel, pause_panel, ending_panel, shop_window, relic_window, choice_panel]:
		if p:
			p.hide()
	if inventory.is_open:
		inventory.set_open(false)
	modal.hide()

func close_all() -> void:
	if game.ended:
		return
	hide_panels()
	get_tree().paused = false
	pause_confirm = false
	update_hud()

func open_inventory(container: Dictionary = {}) -> void:
	if game.ended:
		return
	hide_panels()
	inventory.open(container)
	get_tree().paused = true
	update_hud()

func vibration_label() -> String:
	return "Vibração: %s" % ("ligada" if game.gamepad.vibration else "desligada")

# --- gamepad ----------------------------------------------------------------------

## The window the pad walks through, the one on top (null: playing).
func pad_scope() -> Control:
	if title_screen != null and is_instance_valid(title_screen) and not title_screen.is_queued_for_deletion():
		return title_screen
	if modal.visible:
		for w in [creation_panel, map_panel, pause_panel, ending_panel, shop_window, relic_window, choice_panel]:
			if w != null and w.visible:
				return w
	if inventory != null and inventory.is_open:
		return inventory
	return side_window()

## Habilidades, proficiências or saúde, which do not pause the game by themselves.
func side_window() -> UiWindow:
	for w in [tech_window, prof_window, health_panel]:
		if w != null and w.visible:
			return w
	return null

func close_windows() -> void:
	for w in [tech_window, prof_window, health_panel]:
		w.hide()
	if any_panel():
		close_all()
	update_hud()

## The windows LB and RB go through, and which one is open (-1: another one).
func _tabs() -> Array:
	return [inventory, tech_window, prof_window, health_panel, map_panel]

func tab() -> int:
	return _tabs().find(pad_scope())

func next_tab(step: int) -> void:
	var to: int = posmod(tab() + step, _tabs().size())
	close_windows()
	match to:
		0: open_inventory(game.nearest_container())
		1: toggle_techniques()
		2: toggle_proficiencies()
		3: toggle_health()
		4: toggle_map()

func _fill_prompt_key() -> void:
	for child in prompt_key.get_children():
		prompt_key.remove_child(child)
		child.queue_free()
	prompt_key.add_child(UiPadGlyph.new(game.gamepad, "x", 28) if game.gamepad.active else UiStyle.keycap("E", 13))

## Every place that names a key.
func on_device_changed() -> void:
	var on: bool = game.gamepad.active
	QuickBar.numbered = not on
	if game.message_text == game.start_tip(not on):
		game.message_text = game.start_tip(on)
	_fill_prompt_key()
	_fill_help()
	refresh_technique_keys()
	vibration_button.visible = on
	map_hint.visible = not on
	for line in inventory.mouse_hints + [shop_window.mouse_hint]:
		line.visible = not on
	update_hud()

func camera_label() -> String:
	return "Câmera: terceira pessoa" if game.third_person() else "Câmera: isométrica"

## The camera changed: button text, crosshair, controls list.
func on_camera_mode() -> void:
	if camera_button:
		camera_button.text = camera_label()
	update_hud()

## Third person: the cursor is needed (not captured) while a window, a menu or Alt is up.
func cursor_needed() -> bool:
	if any_panel() or game.choosing_character or game.ended:
		return true
	for w in [tech_window, prof_window, health_panel]:
		if w != null and w.visible:
			return true
	return Input.is_key_pressed(KEY_ALT)

func _build_crosshair() -> void:
	crosshair = Control.new()
	crosshair.name = "Mira"
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.position = Vector2(720, 450)
	crosshair.draw.connect(func():
		var c := Color(0.92, 0.88, 0.76, 0.85)
		var shade := Color(0, 0, 0, 0.6)
		for d in [Vector2(1, 1), Vector2.ZERO]:
			var col: Color = shade if d != Vector2.ZERO else c
			crosshair.draw_rect(Rect2(Vector2(-1, -9) + d, Vector2(2, 6)), col)
			crosshair.draw_rect(Rect2(Vector2(-1, 3) + d, Vector2(2, 6)), col)
			crosshair.draw_rect(Rect2(Vector2(-9, -1) + d, Vector2(6, 2)), col)
			crosshair.draw_rect(Rect2(Vector2(3, -1) + d, Vector2(6, 2)), col)
	)
	hud.add_child(crosshair)
	crosshair.visible = false
	hud.add_child(UiCombo.new(game))

func psx_label() -> String:
	return "Filtro PSX: %s" % PsxFilter.NAMES[game.psx.strength]

func toggle_inventory() -> void:
	if game.ended:
		return
	if inventory.is_open:
		close_all()
	else:
		open_inventory(game.nearest_container())

func toggle_health() -> void:
	if game.ended:
		return
	health_panel.visible = not health_panel.visible
	if health_panel.visible:
		health_panel.refresh()
		health_panel.reset_size()
		health_panel.move_to(health_panel.position)
	update_hud()

## A text field has the keyboard (technique name): game keys stay quiet.
func typing() -> bool:
	return get_viewport().gui_get_focus_owner() is LineEdit

func toggle_techniques() -> void:
	if game.ended or game.choosing_character:
		return
	tech_window.visible = not tech_window.visible
	if tech_window.visible:
		tech_window.open()
		tech_window.move_to(tech_window.position)
	update_hud()

func toggle_proficiencies() -> void:
	if game.ended or game.choosing_character:
		return
	prof_window.visible = not prof_window.visible
	if prof_window.visible:
		prof_window.refresh()
		prof_window.move_to(prof_window.position)
	update_hud()

## Start of a new run: the attribute points.
func show_creation() -> void:
	hide_panels()
	modal.show()
	dim.show()
	creation_panel.reset()
	creation_panel.show()
	get_tree().paused = true

func _on_creation_confirmed(values: Dictionary) -> void:
	creation_panel.hide()
	modal.hide()
	get_tree().paused = false
	game.start_character(values)
	update_hud()

func on_level_up(branch: String, level: int) -> void:
	level_banner.push("%s nível %d" % [ProficiencyTree.display_name(branch), level])
	# Habilidades and objetos that this level gives.
	for form_id in Techniques.FORMS:
		var req: Dictionary = Techniques.FORMS[form_id].get("requer", {})
		if int(req.get(branch, -1)) == level:
			level_banner.push("Nova habilidade: %s" % Techniques.form_name(form_id), ("Monte na mochila, em Habilidades. " if game.gamepad.active else "Aperte T para montar. ") + str(Techniques.FORMS[form_id].get("texto", "")))
	for id in Techniques.OBJECTS:
		if Techniques.object_branch(id) == branch and level in Techniques.OBJECTS[id].get("copias", []).map(func(v): return int(v)):
			var n: int = Techniques.copies(game.sheet, id)
			level_banner.push("Objeto: %s" % Techniques.object_name(id), "%s Você tem %d." % [str(Techniques.OBJECTS[id].get("texto", "")), n])
	if game.sound:
		game.sound.play_at("loot", game.player.global_position, 0.4)

func on_perk_unlocked(branch: String, perk: Dictionary) -> void:
	level_banner.push("Talento: %s" % perk.get("name", ""), "%s: %s" % [ProficiencyTree.display_name(branch), perk.get("text", "")])

## Opens the merchant's window; the game pauses meanwhile.
func open_shop() -> void:
	if game.ended:
		return
	hide_panels()
	modal.show()
	dim.show()
	shop_window.open()
	get_tree().paused = true
	update_hud()

func toggle_map() -> void:
	if game.ended:
		return
	if map_panel.visible:
		close_all()
		return
	hide_panels()
	modal.show()
	dim.show()
	map_panel.show()
	map_panel.set_title("Mapa do andar %d" % game.current_floor if game.generated else "Mapa")
	full_map.recenter()
	get_tree().paused = true
	update_hud()

func toggle_pause() -> void:
	if any_panel():
		close_all()
		return
	hide_panels()
	pause_confirm = false
	pause_title.text = "Jogo pausado"
	pause_note.text = ""
	controls_box.modulate.a = 1.0
	dodge_help.text = dodge_text()
	modal.show()
	dim.show()
	pause_panel.show()
	get_tree().paused = true
	update_hud()

## "Esquivar (11,5 de fôlego)", with what the dodge costs this adventurer now.
func dodge_text() -> String:
	return "Esquivar (%s de fôlego)" % UiStyle.num(game.player.dodge_cost())

func confirm_restart() -> void:
	if pause_confirm:
		game.restart()
		return
	pause_confirm = true
	pause_title.text = "Apagar tudo?"
	pause_note.text = "Apaga o save, o mapa e este labirinto. Escolha Começar de novo outra vez para confirmar."
	controls_box.modulate.a = 0.35

## Presses quick bar slot `index` (key or click): equips, wears, eats, treats.
func press_quick(index: int) -> void:
	if game.ended or game.choosing_character:
		return
	game.quick_bar.use(game, index)
	refresh_inventory()
	update_hud()

## The habilidade keys changed: bar labels, the controls list and the T window.
func refresh_technique_keys() -> void:
	if hotbar:
		hotbar.refresh_techniques()
	_fill_technique_help()
	if tech_window and tech_window.visible:
		tech_window.refresh(true)

func _fill_technique_help() -> void:
	if technique_help_keys == null:
		return
	for child in technique_help_keys.get_children():
		technique_help_keys.remove_child(child)
		child.queue_free()
	for i in game.technique_keys.size():
		technique_help_keys.add_child(UiPadGlyph.new(game.gamepad, Gamepad.TECHNIQUES[i], 24) if game.gamepad.active else UiStyle.keycap(game.technique_key_name(i), 12))

func quick_use(id: String) -> void:
	if game.ended or (any_panel() and not inventory.is_open):
		return
	game.use_item(id)
	refresh_inventory()
	update_hud()

func refresh_inventory() -> void:
	if inventory:
		inventory.refresh()

# Inventory actions kept on the root for the game code and tests.
func select_item(id: String) -> void:
	inventory.select_item(id)

func select_loot(id: String) -> void:
	inventory.select_loot(id)

func use_selected() -> void:
	inventory.use_selected()

func drop_selected() -> void:
	inventory.drop_selected()

func take_selected() -> void:
	inventory.take_selected()

func take_all() -> void:
	inventory.take_all()

## A blow taken: the edges of the screen go red, never the middle.
func damage_flash() -> void:
	vignette.modulate.a = maxf(vignette.modulate.a, 0.75)

func show_ending(success: bool) -> void:
	hide_panels()
	health_panel.hide()
	modal.show()
	dim.show()
	ending_panel.show()
	ending_panel.set_title("Fim")
	end_title.add_theme_color_override("font_color", UiStyle.ACCENT if success else Color("e08a72"))
	for child in end_buttons.get_children():
		child.queue_free()
	var rows: Array = []
	if game.generated and not success:
		end_title.text = "Você morreu no andar %d" % game.current_floor
		end_note.text = "O labirinto e o mapa continuam os mesmos. Todo o resto se perdeu."
		rows = [["Andar mais fundo", "%dº" % game.deepest], ["Monstros mortos", str(game.kills)], ["Vinténs", str(game.inventory.count("coin"))], ["Golpes levados", str(game.hits_received)]]
		rows.append(["Relíquias", str(game.relics.owned.size())])
		_end_button("Tentar de novo", func(): game.restart_same())
		_end_button("Sair", func(): get_tree().quit(), 110)
	elif game.generated:
		end_title.text = "Você inundou tudo"
		end_note.text = str(Features.STONES.get("final", {}).get("agua", ""))
		rows = [["Monstros mortos", str(game.kills)], ["Golpes levados", str(game.hits_received)], ["Relíquias", str(game.relics.owned.size())], ["Vinténs", str(game.inventory.count("coin"))]]
		_end_button("Jogar em outro labirinto", func(): game.restart())
		_end_button("Sair", func(): get_tree().quit(), 110)
	else:
		end_title.text = "Você saiu vivo" if success else "Você morreu"
		end_note.text = "O carcereiro morreu." if success else ""
		rows = [["Monstros mortos", str(game.kills)], ["Golpes levados", str(game.hits_received)], ["Carga", "%s kg" % UiStyle.fmt(game.inventory.weight())], ["Vinténs", str(game.inventory.count("coin"))]]
		_end_button("Jogar de novo", func(): game.restart())
		_end_button("Sair", func(): get_tree().quit(), 110)
	for child in end_stats.get_children():
		child.queue_free()
	for entry in rows:
		end_stats.add_child(UiStyle.label(entry[0], 14, UiStyle.DIM))
		end_stats.add_child(UiStyle.label(entry[1], 14, UiStyle.TEXT, "semibold"))
	get_tree().paused = true

func _end_button(text: String, callback: Callable, width: float = 0.0) -> void:
	var b := UiStyle.button(text, callback, width)
	b.custom_minimum_size.y = 36
	end_buttons.add_child(b)

class HandsCard extends PanelContainer:
	var ui
	var item_id: String = ""
	func _make_custom_tooltip(_for_text: String) -> Object:
		if item_id == "":
			return UiStyle.tip("Mãos vazias", "Equipe uma arma na mochila.")
		return UiItemTooltip.build(item_id, 1, true)
