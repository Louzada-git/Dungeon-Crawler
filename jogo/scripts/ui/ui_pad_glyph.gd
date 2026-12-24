extends Control
class_name UiPadGlyph
## A button of the pad, drawn as the pad in use shows it.

const FACES := {
	"xbox": {"a": ["A", Color("8fb86a")], "b": ["B", Color("d2694d")], "x": ["X", Color("7ba6c9")], "y": ["Y", Color("dcb452")]},
	"nintendo": {"a": ["B", Color("ddd3bd")], "b": ["A", Color("ddd3bd")], "x": ["Y", Color("ddd3bd")], "y": ["X", Color("ddd3bd")]},
	"ps": {"a": ["", Color("8fb0d6")], "b": ["", Color("d9705f")], "x": ["", Color("d39ac0")], "y": ["", Color("7fbf9f")]},
}
const BACK := Color("23211c")
const RIM := Color("6a5f50")
const ARMS := {"up": Vector2(0, -1), "down": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}

var pad: Gamepad
var id: String
var tall: float

func _init(owner_pad: Gamepad, button: String, height: float = 24.0) -> void:
	pad = owner_pad
	tall = height
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_button(button)

func set_button(button: String) -> void:
	id = button
	var wide: float = tall
	if not _round():
		wide = maxf(tall, _font().get_string_size(pad.label(id), HORIZONTAL_ALIGNMENT_LEFT, -1, _letter()).x + tall * 0.55)
	custom_minimum_size = Vector2(wide, tall)
	size = custom_minimum_size
	queue_redraw()

func _round() -> bool:
	return FACES[pad.brand].has(id) or ARMS.has(id) or id in ["ls", "rs"]

func _font() -> Font:
	return UiStyle.font("bold")

func _letter() -> int:
	return roundi(tall * 0.72)

func _write(text: String, color: Color) -> void:
	var f: Font = _font()
	var s: int = _letter()
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	draw_string(f, Vector2((size.x - w) * 0.5, tall * 0.5 + (f.get_ascent(s) - f.get_descent(s)) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, color)

func _draw() -> void:
	var c := Vector2(tall, tall) * 0.5
	var r: float = tall * 0.5 - 1.0
	if ARMS.has(id):
		var arm: float = tall * 0.17
		for grow in [1.5, 0.0]:
			var paint: Color = Color(0, 0, 0, 0.8) if grow > 0.0 else RIM
			draw_rect(Rect2(c - Vector2(arm, r), Vector2(arm, r) * 2.0).grow(grow), paint)
			draw_rect(Rect2(c - Vector2(r, arm), Vector2(r, arm) * 2.0).grow(grow), paint)
		var tip: Vector2 = c + ARMS[id] * (r - arm)
		draw_rect(Rect2(tip - Vector2(arm, arm), Vector2(arm, arm) * 2.0), UiStyle.TEXT)
		return
	if id in ["ls", "rs"]:
		draw_circle(c, r, Color(0, 0, 0, 0.8))
		draw_circle(c, r - 1.0, RIM)
		draw_circle(c, r * 0.68, BACK)
		_write("L" if id == "ls" else "R", UiStyle.TEXT)
		return
	if not _round():
		UiStyle.slab("placa", Vector4.ZERO).draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
		_write(pad.label(id), UiStyle.TEXT)
		return
	var face: Array = FACES[pad.brand][id]
	draw_circle(c, r, Color(0, 0, 0, 0.8))
	draw_circle(c, r - 1.0, RIM)
	draw_circle(c, r - 2.5, BACK)
	if face[0] != "":
		_write(face[0], face[1])
		return
	var s: float = r * 0.46
	var line: float = maxf(1.6, tall * 0.085)
	match id:
		"a":
			draw_line(c - Vector2(s, s), c + Vector2(s, s), face[1], line, true)
			draw_line(c + Vector2(-s, s), c + Vector2(s, -s), face[1], line, true)
		"b":
			draw_arc(c, s * 1.12, 0, TAU, 28, face[1], line, true)
		"x":
			draw_rect(Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0), face[1], false, line)
		"y":
			var top := c + Vector2(0, -s * 1.2)
			draw_polyline(PackedVector2Array([top, c + Vector2(s * 1.15, s * 0.8), c + Vector2(-s * 1.15, s * 0.8), top]), face[1], line, true)

## Buttons side by side.
static func row(pad: Gamepad, ids: Array, height: float = 24.0) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for one in ids:
		box.add_child(UiPadGlyph.new(pad, one, height))
	return box
