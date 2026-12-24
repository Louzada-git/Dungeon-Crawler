extends Control
class_name UiTitle
## Title screen, over the shelter where the run begins or goes on.

signal chosen(what: String)

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func build(loaded: bool, floor_number: int) -> void:
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.02, 0.03, 0.03, 0.96))
	gradient.set_color(1, Color(0.02, 0.03, 0.03, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.22, 0)
	texture.fill_to = Vector2(0.75, 0)
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var col := VBoxContainer.new()
	col.position = Vector2(110, 230)
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	var name_label := UiStyle.label("FUNDO", 118, Color("efe6d2"), "bold")
	name_label.add_theme_constant_override("line_spacing", -20)
	col.add_child(name_label)
	col.add_child(UiStyle.label("Nove andares até quem alimenta o fogo.", 19, Color("b9b19c")))
	var gap := Control.new()
	gap.custom_minimum_size.y = 34
	col.add_child(gap)
	var entries: Array = [["Continuar  ·  %dº andar" % floor_number, "continuar"], ["Nova descida", "nova"]] if loaded else [["Descer", "continuar"]]
	entries.append(["Sair", "sair"])
	for entry in entries:
		var b := UiStyle.flat_button(entry[0], func(): chosen.emit(entry[1]), 24)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.name = "Botao_" + entry[1]
		col.add_child(b)
