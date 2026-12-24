extends Control
class_name UiCombo
## The sequence of blows, as small marks near the adventurer: one per step,
## the finisher longer and golden. Blows already given are filled; when the
## next one may come in, its mark lights up. Nothing is drawn outside a sequence.

const MARK := Vector2(9, 3)
const LAST := Vector2(15, 3)
const GAP := 4.0
var game: DungeonGame
var _state: Dictionary = {}
var _shown: float = 0.0
var _open: float = 0.0

func _init(game_ref) -> void:
	game = game_ref
	name = "Sequencia"
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	var now: Dictionary = game.player.combo_state() if game.player and not game.ended else {}
	var before: float = _shown
	if now.is_empty():
		_shown = maxf(0.0, _shown - delta * 5.0)
	else:
		_state = now
		_shown = minf(1.0, _shown + delta * 12.0)
		_open = minf(1.0, _open + delta * 14.0) if now["open"] else 0.0
	# Below the feet; in third person, below the cross.
	position = Vector2(720, 486 if game.third_person() else 512) + game.ui.spare * 0.5
	if _shown > 0.0 or before > 0.0:
		queue_redraw()

func _draw() -> void:
	if _shown <= 0.0 or _state.is_empty():
		return
	var count: int = _state["count"]
	var step: int = _state["step"]
	var x: float = -((MARK.x + GAP) * (count - 1) + LAST.x) * 0.5
	for i in count:
		var last: bool = i == count - 1
		var area := Rect2(Vector2(x, 0), LAST if last else MARK)
		var color: Color = UiStyle.ACCENT if last else UiStyle.TEXT
		var alpha: float = 0.9 if i <= step else 0.22
		if i == step + 1:
			alpha = lerpf(0.22, 0.7, _open)
			if _open > 0.0:
				area = area.grow(_open * 0.75)
		draw_rect(Rect2(area.position + Vector2(1, 1), area.size), Color(0, 0, 0, 0.45 * _shown))
		draw_rect(area, Color(color, alpha * _shown))
		x += area.size.x + GAP
