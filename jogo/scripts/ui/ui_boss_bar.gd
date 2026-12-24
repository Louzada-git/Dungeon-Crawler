extends Control
class_name UiBossBar
## Name and life of the floor's guard while it fights.

const WIDTH := 620.0

var game: DungeonGame
var title: Label
var bar: Control
var _shown_health: float = 1.0
var _target: DungeonEnemy

func _init(game_ref: DungeonGame) -> void:
	game = game_ref
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(WIDTH, 84)
	position = Vector2(720 - WIDTH * 0.5, 8)
	title = UiStyle.shadowed(UiStyle.heading("", 52))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size = Vector2(WIDTH, 52)
	add_child(title)
	bar = Control.new()
	bar.position = Vector2(0, 58)
	bar.size = Vector2(WIDTH, 26)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_bar)
	add_child(bar)
	visible = false

func refresh() -> void:
	var b: DungeonEnemy = game.boss() if game.has_method("boss") else null
	var shown: bool = b != null and b.alive and b.aggro and not game.ended
	visible = shown
	if not shown:
		_target = null
		return
	if _target != b:
		_target = b
		_shown_health = b.health / b.maximum_health
	title.text = b.display_name()
	UiStyle.set_color(title, Color("e8705a") if b.enraged else UiStyle.TEXT)
	bar.queue_redraw()

func _process(delta: float) -> void:
	if _target and visible:
		_shown_health = move_toward(_shown_health, _target.health / _target.maximum_health, delta * 0.6)
		bar.queue_redraw()

func _draw_bar() -> void:
	if _target:
		UiStyle.draw_bar(bar, Rect2(Vector2.ZERO, bar.size), _target.health / _target.maximum_health, "sangrando" if _target.enraged else "vida", _shown_health)
