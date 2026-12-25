extends RefCounted
class_name UiStyle
## Palette, fonts, frames and small builders of the interface: carved stone in
## an iron frame, drawn in pixels (arte/fontes/gerar_ui.py), as in the games of
## the first PlayStation. Titles in blackletter, everything else in Grenze.

const PANEL := Color(0.09, 0.095, 0.085, 0.97)
const PANEL_SOLID := Color(0.09, 0.095, 0.085, 1.0)
const BORDER := Color("52493f")
const BORDER_SOFT := Color("39342d")
const TEXT := Color("ddd3bd")
const MUTED := Color("a89d86")
const DIM := Color("7d7463")
const ACCENT := Color("d98a42")
const ACCENT_DARK := Color("8a5228")
const GOOD := Color("86a86a")
const WARN := Color("cf9a44")
const BAD := Color("c9553a")
const BLOOD := Color("a32a22")
const ROW_ALT := Color(1, 1, 1, 0.035)
const ROW_HOVER := Color(1, 1, 1, 0.08)
const ROW_SELECTED := Color(0.62, 0.31, 0.14, 0.42)
const SHADOW := Color(0, 0, 0, 0.85)

## Category id -> [label, color, sort order]
const CATEGORIES := {
	"ARMA": ["Arma", Color("dc9f80"), 0],
	"RELIQUIA": ["Relíquia", Color("c9a2e0"), -1],
	"MUNICAO": ["Munição", Color("d2b48a"), 1],
	"ARMADURA": ["Armadura", Color("9fb4c8"), 1],
	"FERRAMENTA": ["Ferramenta", Color("b7a98f"), 4],
	"TRATAMENTO": ["Tratamento", Color("8cc6b6"), 2],
	"ALIMENTO": ["Alimento", Color("bfca7c"), 3],
	"MATERIAL": ["Material", Color("aaa6c2"), 4],
	"TESOURO": ["Tesouro", Color("e0c46c"), 5],
	"OBJETIVO": ["Objetivo", Color("e39bd6"), 6],
}

static var _fonts: Dictionary = {}
static var _icons: Dictionary = {}

## Grenze is small for its size: every size asked for in the interface goes
## through here.
static func fs(size: int) -> int:
	return roundi(size * 1.24)

static func font(weight: String = "regular") -> Font:
	if not _fonts.has(weight):
		var file: String = {"medium": "Grenze-SemiBold", "semibold": "Grenze-SemiBold", "bold": "Grenze-Bold", "titulo": "FundoGotica", "logo": "Jacquard24"}.get(weight, "Grenze-Medium")
		var base: FontFile = load("res://assets/fontes/%s.ttf" % file)
		# Arrows and other signs neither of them has.
		base.fallbacks = [load("res://assets/fontes/Inter-Medium.otf")]
		_fonts[weight] = base
	return _fonts[weight]

## Section labels.
static func caps_font() -> Font:
	return font("semibold")

const FRAMES := "res://assets/ui/moldura/%s.png"
static var _frames: Dictionary = {}

static var _textures: Dictionary = {}

## Kept here: a texture drawn by hand must outlive the call that draws it.
static func texture(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = load(FRAMES % id)
	return _textures[id]

## A frame cut in nine. `cut` is the border in pixels of the picture.
static func frame(id: String, cut: float, margin: Vector4) -> StyleBoxTexture:
	var key := "%s|%s|%s" % [id, cut, margin]
	if not _frames.has(key):
		var style := StyleBoxTexture.new()
		style.texture = texture(id)
		style.set_texture_margin_all(cut)
		style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		style.content_margin_left = margin.x
		style.content_margin_top = margin.y
		style.content_margin_right = margin.z
		style.content_margin_bottom = margin.w
		_frames[key] = style
	return _frames[key]

static func window_frame(margin: Vector4 = Vector4(16, 14, 16, 16)) -> StyleBoxTexture:
	return frame("janela", 18, margin)

static func slab(id: String = "placa", margin: Vector4 = Vector4(14, 4, 14, 6)) -> StyleBoxTexture:
	return frame(id, 6, margin)

## Recess where an item sits.
static func recess(id: String = "vao", margin: Vector4 = Vector4(8, 8, 8, 8)) -> StyleBoxTexture:
	return frame(id, 8, margin)

## Slab styles of a button for each state.
static func dress(b: Button, normal: String = "placa", margin: Vector4 = Vector4(14, 4, 14, 6)) -> void:
	for entry in [["normal", normal], ["hover", "placa_clara"], ["pressed", "placa_funda"], ["disabled", "placa_morta"]]:
		b.add_theme_stylebox_override(entry[0], slab(entry[1], margin))

## Iron trough with the liquid of a bar inside.
static func draw_bar(on: CanvasItem, r: Rect2, ratio: float, fill: String, trail: float = 0.0) -> void:
	frame("cocho", 8, Vector4.ZERO).draw(on.get_canvas_item(), r)
	var inside := Rect2(r.position + Vector2(8, 6), r.size - Vector2(16, 10))
	for entry in [[trail, "rastro"], [ratio, fill]]:
		var w: float = roundf(inside.size.x * clampf(entry[0], 0.0, 1.0) * 0.5) * 2.0
		var tex: Texture2D = texture(entry[1])
		var x: float = 0.0
		while x < w:
			var piece: float = minf(tex.get_width(), w - x)
			on.draw_texture_rect_region(tex, Rect2(inside.position + Vector2(x, 0), Vector2(piece, inside.size.y)), Rect2(0, 0, piece, tex.get_height()))
			x += piece

static func category(tag: String) -> Array:
	return CATEGORIES.get(tag, [tag.capitalize(), MUTED, 9])

## Rendered icon for an item or container id (assets/ui/icones/<id>.png).
static func item_icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var path := "res://assets/ui/icones/%s.png" % id
		_icons[id] = load(path) if ResourceLoader.exists(path) else null
	return _icons[id]

static func value_color(ratio: float) -> Color:
	if ratio >= 0.6:
		return GOOD
	if ratio >= 0.3:
		return WARN
	return BAD

static func box(bg: Color, border: Color = BORDER, width: int = 1, margin: Vector4 = Vector4(8, 4, 8, 4)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.content_margin_left = margin.x
	style.content_margin_top = margin.y
	style.content_margin_right = margin.z
	style.content_margin_bottom = margin.w
	style.anti_aliasing = false
	return style

static func empty_box() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()

static func label(text: String, size: int = 14, color: Color = TEXT, weight: String = "regular") -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font", font(weight))
	node.add_theme_font_size_override("font_size", fs(size))
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node

## Heading of a section.
static func caps(text: String, size: int = 12, color: Color = MUTED) -> Label:
	return label(text, maxi(size + 2, 12), color.lerp(ACCENT, 0.35), "semibold")

## Blackletter, for the names of guards and regions. Its pixels are even at
## multiples of 26.
static func heading(text: String, size: int = 52, color: Color = TEXT) -> Label:
	var node := label(text, 10, color)
	node.add_theme_font_override("font", font("titulo"))
	node.add_theme_font_size_override("font_size", size)
	return node

## Text straight over the picture: black outline, no box.
static func shadowed(node: Label) -> Label:
	node.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.95))
	node.add_theme_constant_override("outline_size", 6)
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	node.add_theme_constant_override("shadow_offset_x", 2)
	node.add_theme_constant_override("shadow_offset_y", 2)
	return node

static func button(text: String, callback: Callable, min_width: float = 0.0) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = Vector2(min_width, 32)
	node.focus_mode = Control.FOCUS_NONE
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.pressed.connect(callback)
	return node

## Flat icon-only button (title bar close, collapse arrows).
static func flat_button(text: String, callback: Callable, size: int = 16) -> Button:
	var node := button(text, callback)
	node.custom_minimum_size = Vector2(24, 22)
	node.add_theme_font_size_override("font_size", fs(size))
	for state in ["normal", "disabled", "focus"]:
		node.add_theme_stylebox_override(state, empty_box())
	node.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, Vector4(4, 0, 4, 0)))
	node.add_theme_stylebox_override("pressed", box(Color(1, 1, 1, 0.14), Color(0, 0, 0, 0), 0, Vector4(4, 0, 4, 0)))
	node.add_theme_color_override("font_color", MUTED)
	node.add_theme_color_override("font_hover_color", TEXT)
	return node

## Keyboard key drawn as a small cap, used in prompts and the controls table.
static func keycap(key: String, size: int = 12) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", slab("placa", Vector4(8, 0, 8, 3)))
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := label(key, size, TEXT, "semibold")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(text)
	cap.custom_minimum_size.x = 26
	return cap

## Thin bar (status cells, weight, health rows).
static func bar(min_size: Vector2, fill: Color) -> ProgressBar:
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.custom_minimum_size = min_size
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.max_value = 100
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.05, 0.045, 1.0)
	back.border_color = Color("39342d")
	back.set_border_width_all(1)
	var front := StyleBoxFlat.new()
	front.bg_color = fill
	front.border_color = Color(0, 0, 0, 0.35)
	front.border_width_bottom = 2
	meter.add_theme_stylebox_override("background", back)
	meter.add_theme_stylebox_override("fill", front)
	return meter

static func set_bar_color(meter: ProgressBar, color: Color) -> void:
	var fill: StyleBoxFlat = meter.get_theme_stylebox("fill")
	if fill.bg_color != color:
		fill = fill.duplicate()
		fill.bg_color = color
		meter.add_theme_stylebox_override("fill", fill)

## Two-level tooltip body: bold title and muted explanation.
static func tip(title: String, text: String = "", accent: Color = TEXT) -> Control:
	var box_node := VBoxContainer.new()
	box_node.add_theme_constant_override("separation", 3)
	box_node.add_child(label(title, 14, accent, "semibold"))
	if text != "":
		var body := label(text, 13, MUTED)
		box_node.add_child(body)
	return box_node

static func fmt(value: float, decimals: int = 1) -> String:
	# Portuguese decimal comma.
	return (("%." + str(decimals) + "f") % value).replace(".", ",")

## Sets a colour of a control's theme only when it changes: every override
## relays the control out, and the HUD refreshes every frame.
static func set_color(node: Control, color: Color, key: String = "font_color") -> void:
	if node.has_theme_color_override(key) and node.get_theme_color(key) == color:
		return
	node.add_theme_color_override(key, color)

## Whole numbers without decimals, others with one ("8,5", "16").
static func num(value: float) -> String:
	return "%d" % roundi(value) if is_equal_approx(value, roundf(value)) else fmt(value)

static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("regular")
	t.default_font_size = fs(14)
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color("5f584b"))
	t.set_font("font", "Button", font("medium"))
	t.set_font_size("font_size", "Button", fs(13))
	for entry in [["normal", "placa"], ["hover", "placa_clara"], ["pressed", "placa_funda"], ["disabled", "placa_morta"]]:
		t.set_stylebox(entry[0], "Button", slab(entry[1]))
	t.set_stylebox("focus", "Button", empty_box())
	# Tooltips
	var tip_box := recess("vao_claro", Vector4(16, 12, 16, 14))
	t.set_stylebox("panel", "TooltipPanel", tip_box)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", fs(13))
	t.set_font("font", "TooltipLabel", font("regular"))
	# Context menus
	t.set_stylebox("panel", "PopupMenu", recess("vao_claro", Vector4(10, 10, 10, 10)))
	t.set_stylebox("hover", "PopupMenu", box(ROW_SELECTED, Color(0, 0, 0, 0), 0, Vector4(4, 2, 4, 2)))
	var separator := StyleBoxLine.new()
	separator.color = BORDER_SOFT
	separator.thickness = 1
	t.set_stylebox("separator", "PopupMenu", separator)
	t.set_stylebox("labeled_separator_left", "PopupMenu", separator)
	t.set_stylebox("labeled_separator_right", "PopupMenu", separator)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", DIM)
	t.set_color("font_separator_color", "PopupMenu", MUTED)
	t.set_font("font", "PopupMenu", font("regular"))
	t.set_font("font_separator", "PopupMenu", caps_font())
	t.set_font_size("font_size", "PopupMenu", fs(13))
	t.set_font_size("font_separator_size", "PopupMenu", fs(11))
	t.set_constant("v_separation", "PopupMenu", 7)
	t.set_constant("item_start_padding", "PopupMenu", 10)
	t.set_constant("item_end_padding", "PopupMenu", 14)
	# Scrollbars: thin, dark
	var track := box(Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0))
	var grab := box(Color("52493f"), Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0))
	var grab_hi := box(Color("8a5228"), Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0))
	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, track)
		t.set_stylebox("grabber", kind, grab)
		t.set_stylebox("grabber_highlight", kind, grab_hi)
		t.set_stylebox("grabber_pressed", kind, grab_hi)
	var line := StyleBoxLine.new()
	line.color = BORDER_SOFT
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	var vline := StyleBoxLine.new()
	vline.color = BORDER_SOFT
	vline.thickness = 1
	vline.vertical = true
	t.set_stylebox("separator", "VSeparator", vline)
	return t
