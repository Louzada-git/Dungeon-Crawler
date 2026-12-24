extends Control
class_name UiRelicIcon
## A relic as a cut stone: the colour is its group, the cut comes from its name.

var id: String

func _init(relic_id: String, extent: float = 28.0) -> void:
	id = relic_id
	custom_minimum_size = Vector2(extent, extent)
	tooltip_text = " "

func _make_custom_tooltip(_for_text: String) -> Object:
	return UiStyle.tip(Relics.title(id), Relics.text(id), Relics.color(id))

func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.46
	var base: Color = Relics.color(id)
	var sides: int = rng.randi_range(5, 8)
	var turn: float = rng.randf() * TAU
	var tall: float = rng.randf_range(0.82, 1.18)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in sides:
		var a: float = turn + TAU * i / sides
		var k: float = rng.randf_range(0.82, 1.0)
		var d := Vector2(cos(a) / maxf(tall, 1.0), sin(a) * minf(tall, 1.0))
		outer.append(c + d * r * k)
		inner.append(c + d * r * k * 0.5 + Vector2(-r, -r) * 0.06)
	for i in sides:
		var j: int = (i + 1) % sides
		var normal: Vector2 = ((outer[i] + outer[j]) * 0.5 - c).normalized()
		var light: float = normal.dot(Vector2(-0.6, -0.8))
		draw_colored_polygon(PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]), base.darkened(0.45 - 0.35 * light) if light < 0.6 else base.lightened(0.15))
	draw_colored_polygon(inner, base.lightened(0.12))
	outer.append(outer[0])
	draw_polyline(outer, Color(0.05, 0.04, 0.03, 0.9), maxf(1.5, r * 0.09), true)
	draw_circle(inner[0].lerp(c, 0.25), r * 0.09, Color(1, 1, 1, 0.7))
