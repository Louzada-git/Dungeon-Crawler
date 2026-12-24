extends CanvasLayer
class_name UiPadNav
## Walks through the windows with the pad: finds what can be chosen in the open
## one, moves the choice by where things are on the screen, shows the card of
## what is chosen and which button does what. Nothing in the windows knows it.

const FIRST_WAIT := 0.36
const NEXT_WAIT := 0.10
const CARD_WAIT := 0.25
## Longer lines of a card break.
const WIDE := 430.0
## Before a choice that cannot be taken back, so that a button already being
## pressed in the fight does not take it.
const CALM := 0.6
const WAYS := {"up": Vector2(0, -1), "down": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}

var game: DungeonGame
var pad: Gamepad
## Over everything: draws the choice and keeps the hidden cursor from touching the windows.
var glass: Control
var card: PanelContainer
var hints: HBoxContainer
var current: Control
var _scope: Control
var _spot: Rect2
var _way: Vector2 = Vector2.ZERO
var _wait: float = 0.0
var _card_of: Control
var _card_wait: float = 0.0
var _calm: float = 0.0
var _shown: String = ""
var _follow: bool = false

func _init(owner_game: DungeonGame, owner_pad: Gamepad) -> void:
	game = owner_game
	pad = owner_pad
	pad.nav = self
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "ControleJanelas"

func _ready() -> void:
	glass = Control.new()
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.theme = game.ui.root.theme
	glass.draw.connect(_draw_choice)
	add_child(glass)
	card = PanelContainer.new()
	card.theme_type_variation = "TooltipPanel"
	card.add_theme_stylebox_override("panel", UiStyle.recess("vao_claro", Vector4(16, 12, 16, 14)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.hide()
	glass.add_child(card)
	hints = HBoxContainer.new()
	hints.add_theme_constant_override("separation", 7)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.add_child(hints)
	pad.changed.connect(_on_changed)
	_on_changed()

func _on_changed() -> void:
	glass.mouse_filter = Control.MOUSE_FILTER_STOP if pad.active else Control.MOUSE_FILTER_IGNORE
	glass.visible = pad.active
	_shown = ""

# --- what is open ------------------------------------------------------------------

func scope() -> Control:
	return game.ui.pad_scope()

func _is(window: Control) -> bool:
	return window != null and _scope == window

func _menu_open() -> bool:
	return game.ui.inventory != null and game.ui.inventory.menu != null and game.ui.inventory.menu.visible

## Everything that can be chosen in the open window.
func options() -> Array[Control]:
	var out: Array[Control] = []
	if _scope == null or _is(game.ui.map_panel):
		return out
	_collect(_scope, out)
	if _is(game.ui.inventory):
		_collect(game.ui.hotbar, out)
	return out

func _collect(node: Node, out: Array[Control]) -> void:
	if node is Control and not node.visible:
		return
	if node is UiWindow:
		for child in [node.extras, node.body]:
			_collect(child, out)
		return
	if node is UiItemRow or node is UiProficiencyWindow.Row or node is UiProficiencyWindow.Chip:
		out.append(node)
		return
	if node is Button:
		if not node.disabled and node != game.ui.inventory.title_take_all and not (_is(game.ui.tech_window) and node in game.ui.tech_window.key_buttons):
			out.append(node)
		return
	for child in node.get_children():
		_collect(child, out)

static func scroll_of(node: Node) -> ScrollContainer:
	var up: Node = node.get_parent() if node else null
	while up:
		if up is ScrollContainer:
			return up
		up = up.get_parent()
	return null

## Where the choice starts in a window just opened.
func _first(all: Array[Control]) -> Control:
	if all.is_empty():
		return null
	var ui: DungeonUI = game.ui
	if _is(ui.inventory):
		for list in [ui.inventory.loot_list, ui.inventory.bag_list]:
			if list.rows.get_child_count() > 1:
				return list.rows.get_child(1)
	if _is(ui.tech_window):
		for b in all:
			if b.get_parent() == ui.tech_window.list_box and b.text.begins_with(Techniques.form_name(ui.tech_window.selected) + "\n"):
				return b
	if _is(ui.creation_panel):
		return ui.creation_panel.plus_buttons.values()[0]
	if _is(ui.prof_window):
		return ui.prof_window.list.get_child(1)
	return all[0]

func _pick(what: Control) -> void:
	current = what
	_card_wait = CARD_WAIT
	card.hide()
	_card_of = null
	if what == null:
		return
	_spot = what.get_global_rect()
	_follow = true
	if what is UiItemRow:
		what.list.select(what.item_id)

## The windows rebuild their lists: stay in the same place.
func _again(all: Array[Control]) -> void:
	var best: Control = null
	var least: float = INF
	for c in all:
		var far: float = c.get_global_rect().get_center().distance_to(_spot.get_center())
		if far < least:
			least = far
			best = c
	_pick(best)

func _alive(c: Variant) -> bool:
	return is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree() and not c.is_queued_for_deletion() and not (c is Button and c.disabled)

# --- moving ---------------------------------------------------------------------------

func move(way: Vector2) -> void:
	var all: Array[Control] = options()
	if all.is_empty():
		return
	if not _alive(current):
		_again(all)
		return
	var next: Control = neighbour(current, way, all)
	if next:
		_pick(next)

## The nearest option on that side. Inside a list that scrolls, its own lines
## come first; from outside, only the lines that show.
func neighbour(from: Control, way: Vector2, all: Array[Control]) -> Control:
	var mine: ScrollContainer = scroll_of(from)
	var inside: Array[Control] = []
	var outside: Array[Control] = []
	for c in all:
		if c == from:
			continue
		var s: ScrollContainer = scroll_of(c)
		if s != null and s == mine:
			inside.append(c)
		elif s == null or s.get_global_rect().grow(-4).intersects(c.get_global_rect()):
			outside.append(c)
	var found: Control = _best(from, way, inside)
	return found if found else _best(from, way, outside)

func _best(from: Control, way: Vector2, among: Array[Control]) -> Control:
	var a: Rect2 = from.get_global_rect()
	var best: Control = null
	var least: float = INF
	var flat: bool = way.x != 0
	for c in among:
		var b: Rect2 = c.get_global_rect()
		var ahead: float
		var aside: float
		if flat:
			ahead = b.position.x - a.end.x if way.x > 0 else a.position.x - b.end.x
			aside = maxf(0.0, maxf(b.position.y - a.end.y, a.position.y - b.end.y))
		else:
			ahead = b.position.y - a.end.y if way.y > 0 else a.position.y - b.end.y
			aside = maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
		if ahead < -6.0:
			continue
		var off: Vector2 = b.get_center() - a.get_center()
		var score: float = maxf(0.0, ahead) + aside * 3.0 + absf(off.y if flat else off.x) * 0.12
		if score < least:
			least = score
			best = c
	return best

# --- buttons ----------------------------------------------------------------------------

func press(id: String) -> void:
	_refresh_scope()
	if _menu_open() or _scope == null:
		return
	var ui: DungeonUI = game.ui
	if _is(ui.map_panel):
		_press_map(id)
		return
	if WAYS.has(id):
		_way = WAYS[id]
		_wait = FIRST_WAIT
		move(_way)
		return
	match id:
		"a":
			if _calm <= 0.0:
				use()
		"b":
			back()
		"x":
			_other()
		"y":
			if _is(ui.inventory) and not ui.inventory.take_all_button.disabled:
				ui.inventory.take_all()
		"lb", "rb":
			if tabbed():
				ui.next_tab(1 if id == "rb" else -1)
		"back":
			if tabbed():
				ui.close_windows()
		"start":
			if _is(ui.creation_panel):
				if not ui.creation_panel.start_button.disabled:
					ui.creation_panel.start_button.pressed.emit()
			elif not _is(ui.title_screen):
				back()

func use() -> void:
	if not _alive(current):
		_again(options())
		return
	if current is UiItemRow:
		current.list.item_activated.emit(current.item_id)
	elif current is Button:
		current.pressed.emit()

func back() -> void:
	if _is(game.ui.title_screen) or _is(game.ui.creation_panel) or _is(game.ui.ending_panel):
		return
	game.ui.close_windows()

## X: the options of an item, or the bigger amount with the merchant.
func _other() -> void:
	var ui: DungeonUI = game.ui
	if _is(ui.shop_window) and current is UiItemRow:
		var button: Button = ui.shop_window.buy_more_button if current.list == ui.shop_window.stock_list else ui.shop_window.sell_all_button
		if not button.disabled:
			button.pressed.emit()
	elif _is(ui.inventory) and current is UiItemRow:
		var r: Rect2 = current.get_global_rect()
		current.list.item_context.emit(current.item_id, r.position + Vector2(40, r.size.y - 4))
		for i in ui.inventory.menu.item_count:
			if not ui.inventory.menu.is_item_separator(i):
				ui.inventory.menu.set_focused_item(i)
				break
	elif _is(ui.inventory) and current is UiHotbar.SlotButton and current.index >= 0:
		game.quick_bar.remove(current.index)

func _press_map(id: String) -> void:
	match id:
		"rt":
			game.ui.full_map.zoom_by(1)
		"lt":
			game.ui.full_map.zoom_by(-1)
		"a":
			game.ui.full_map.recenter()
		"lb", "rb":
			game.ui.next_tab(1 if id == "rb" else -1)
		"b", "start", "back":
			game.ui.close_windows()
		"down":
			if game.ui.map_panel.visible:
				game.ui.close_windows()

func tabbed() -> bool:
	return game.ui.tab() >= 0

# --- every frame ---------------------------------------------------------------------------

func _refresh_scope() -> void:
	var now: Control = scope()
	if now == _scope:
		return
	_scope = now
	_calm = CALM if now != null and now in [game.ui.ending_panel, game.ui.relic_window, game.ui.choice_panel] else 0.0
	_way = Vector2.ZERO
	current = null
	if _scope:
		_pick(_first(options()))

func _process(delta: float) -> void:
	if not pad.active:
		_scope = null
		current = null
		return
	_refresh_scope()
	_calm = maxf(0.0, _calm - delta)
	_refresh_hints()
	if _scope == null or _menu_open():
		card.hide()
		glass.queue_redraw()
		return
	if _is(game.ui.map_panel):
		var drag: Vector2 = pad.stick("left") + pad.stick("right")
		if drag != Vector2.ZERO:
			game.ui.full_map.drag(-drag * 620.0 * delta)
		glass.queue_redraw()
		return
	if not _alive(current):
		_again(options())
	_repeat(delta)
	_scroll(delta)
	if _alive(current):
		_spot = current.get_global_rect()
		_show_card(delta)
	glass.queue_redraw()

## The stick, or a direction held, goes on walking.
func _repeat(delta: float) -> void:
	var way := Vector2.ZERO
	for id in WAYS:
		if pad.held(id):
			way = WAYS[id]
	var s: Vector2 = pad.stick("left")
	if way == Vector2.ZERO and s.length() > 0.45:
		way = Vector2(signf(s.x), 0) if absf(s.x) > absf(s.y) else Vector2(0, signf(s.y))
	if way != _way:
		_way = way
		_wait = FIRST_WAIT
		if way != Vector2.ZERO:
			move(way)
		return
	if way == Vector2.ZERO:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = NEXT_WAIT
		move(way)

func _scroll(delta: float) -> void:
	var list: ScrollContainer = scroll_of(current) if _alive(current) else null
	if list == null:
		return
	if _follow:
		_follow = false
		list.ensure_control_visible(current)
	var s: float = pad.stick("right").y
	if s != 0.0:
		list.scroll_vertical += roundi(s * 1100.0 * delta)

# --- card and hints -------------------------------------------------------------------------

func _show_card(delta: float) -> void:
	if _card_of == current:
		return
	_card_wait -= delta
	if _card_wait > 0.0:
		return
	_card_of = current
	for child in card.get_children():
		card.remove_child(child)
		child.queue_free()
	var inside: Object = null
	if current.tooltip_text != "":
		if current.has_method("_make_custom_tooltip"):
			inside = current._make_custom_tooltip(current.tooltip_text)
		else:
			inside = UiStyle.label(current.tooltip_text, 13)
	if inside == null:
		card.hide()
		return
	card.add_child(inside)
	for line in card.find_children("*", "Label", true, false):
		if line.get_combined_minimum_size().x > WIDE:
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.custom_minimum_size.x = WIDE
	card.show()
	card.reset_size()
	_place_card()

## Beside the window, or the list, when it fits; else beside the choice. The
## card of an item covers the other list, never its own.
func _place_card() -> void:
	var view: Vector2 = glass.size
	var s: Vector2 = card.get_combined_minimum_size()
	var r: Rect2 = current.get_global_rect()
	var frame: Rect2 = r
	for w in _windows():
		frame = frame.merge(w.get_global_rect())
	var spots: Array = [Vector2(frame.end.x + 8, r.position.y - 8), Vector2(frame.position.x - s.x - 8, r.position.y - 8), Vector2(r.position.x, r.end.y + 10), Vector2(r.position.x, r.position.y - s.y - 10)]
	for at in spots:
		at.y = clampf(at.y, 8.0, maxf(8.0, view.y - s.y - 8.0)) if at.x >= frame.end.x or at.x + s.x <= frame.position.x else at.y
		at.x = clampf(at.x, 8.0, maxf(8.0, view.x - s.x - 8.0)) if at.y >= r.end.y or at.y + s.y <= r.position.y else at.x
		if at.x >= 0 and at.y >= 0 and at.x + s.x <= view.x and at.y + s.y <= view.y:
			card.position = at.round()
			return
	card.position = (view - s - Vector2(8, 8)).max(Vector2.ZERO)

func _windows() -> Array:
	if _is(game.ui.inventory):
		for w in [game.ui.inventory.bag_window, game.ui.inventory.loot_window]:
			if w.is_ancestor_of(current):
				return [w]
		return []
	if _is(game.ui.shop_window) and current is UiItemRow:
		return [current.list]
	return [_scope] if _scope is UiWindow else []

## [button, what it does] for the open window.
func hint_list() -> Array:
	var ui: DungeonUI = game.ui
	if _menu_open():
		return [["a", "Escolher"], ["b", "Voltar"]]
	if _scope == null:
		return []
	var out: Array = []
	if _is(ui.map_panel):
		out = [["ls", "Mover"], ["lt", ""], ["rt", "Zoom"], ["a", "Centralizar"]]
	elif _is(ui.inventory):
		if current is UiItemRow:
			out = [["a", "Pegar a pilha" if current.list == ui.inventory.loot_list else ui.inventory.use_label(current.item_id)], ["x", "Opções"]]
		elif current is UiHotbar.SlotButton:
			out = [["a", "Usar"], ["x", "Tirar da barra"]]
		else:
			out = [["a", "Escolher"]]
		if not ui.inventory.take_all_button.disabled:
			out.append(["y", "Pegar tudo"])
	elif _is(ui.shop_window) and current is UiItemRow:
		out = [["a", "Comprar 1"], ["x", "Comprar 10"]] if current.list == ui.shop_window.stock_list else [["a", "Vender 1"], ["x", "Vender todos"]]
	elif _is(ui.prof_window):
		out = []
	else:
		out = [["a", "Escolher"]]
	if _is(ui.creation_panel) and not ui.creation_panel.start_button.disabled:
		out.append(["start", "Começar"])
	if tabbed():
		out.append_array([["lb", ""], ["rb", "Outra janela"]])
	if not (_is(ui.title_screen) or _is(ui.creation_panel) or _is(ui.ending_panel)):
		out.append(["b", "Fechar"])
	return out

func _refresh_hints() -> void:
	var list: Array = hint_list()
	var key: String = pad.brand + str(list)
	if key != _shown:
		_shown = key
		for child in hints.get_children():
			hints.remove_child(child)
			child.queue_free()
		for entry in list:
			hints.add_child(UiPadGlyph.new(pad, entry[0], 26))
			if entry[1] == "":
				continue
			var text := UiStyle.shadowed(UiStyle.label(entry[1], 14, UiStyle.TEXT, "medium"))
			hints.add_child(text)
			var gap := Control.new()
			gap.custom_minimum_size.x = 12
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hints.add_child(gap)
	if list.is_empty():
		return
	var s: Vector2 = hints.get_combined_minimum_size()
	# Over the bars at the bottom when they show, else at the bottom itself.
	var low: float = 44.0 if game.ui.modal.visible or not game.ui.hud.visible else 116.0
	hints.size = s
	hints.position = Vector2((glass.size.x - s.x) * 0.5, glass.size.y - low).round()

func _draw_choice() -> void:
	if _scope == null or _menu_open() or not _alive(current):
		return
	var r: Rect2 = current.get_global_rect()
	var list: ScrollContainer = scroll_of(current)
	if list:
		r = r.intersection(list.get_global_rect())
	if r.size.y < 4.0:
		return
	r = Rect2(r.position.round(), r.size.round()).grow(2)
	glass.draw_rect(r, Color(0, 0, 0, 0.55), false, 4.0)
	glass.draw_rect(r, Color(UiStyle.ACCENT, 0.75), false, 2.0)
	# Iron corners, as in the windows.
	var arm: float = minf(12.0, r.size.y * 0.35)
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at: Vector2 = r.position + r.size * corner
		var into := Vector2(1.0 - corner.x * 2.0, 1.0 - corner.y * 2.0)
		for entry in [[Vector2(arm, 4), Vector2.ZERO], [Vector2(4, arm), Vector2.ZERO]]:
			glass.draw_rect(Rect2(at - into * 2.0, entry[0] * into).abs(), UiStyle.TEXT)
