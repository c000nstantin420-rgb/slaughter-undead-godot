extends Control
## Round virtual stick: a faint ring plus a knob that follows the drag.

var vec := Vector2.ZERO
var base_color := Color(0.9, 0.9, 0.95, 0.35)
const R := 46.0


func _ready() -> void:
	size = Vector2(R, R) * 4.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_vec(v: Vector2) -> void:
	vec = v
	queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	draw_arc(c, R, 0.0, TAU, 32, Color(base_color.r, base_color.g, base_color.b, 0.28), 3.0)
	draw_circle(c, R * 0.92, Color(base_color.r, base_color.g, base_color.b, 0.08))
	draw_circle(c + vec * R, R * 0.42, Color(base_color.r, base_color.g, base_color.b, 0.55))
