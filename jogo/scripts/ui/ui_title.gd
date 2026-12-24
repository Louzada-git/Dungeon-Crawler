extends Control
class_name UiTitle
## Title screen, over the shelter where the run begins or goes on.

signal chosen(what: String)

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func build(loaded: bool, floor_number: int) -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.012, 0.012, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var name_label := UiStyle.shadowed(UiStyle.heading("Fundo", 260))
	name_label.add_theme_font_override("font", UiStyle.font("logo"))
	name_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	name_label.offset_top = 120
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(name_label)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.position = Vector2(-130, 110)
	col.custom_minimum_size.x = 260
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	var entries: Array = [["Continuar no andar %d" % floor_number, "continuar"], ["Começar de novo", "nova"]] if loaded else [["Começar", "continuar"]]
	entries.append(["Sair", "sair"])
	for entry in entries:
		var b := UiStyle.button(entry[0], func(): chosen.emit(entry[1]))
		b.add_theme_font_size_override("font_size", UiStyle.fs(17))
		b.custom_minimum_size.y = 46
		b.name = "Botao_" + entry[1]
		col.add_child(b)
