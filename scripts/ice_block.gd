@tool
class_name IceBlock
extends Node2D

const FILL_COLOR = Color(0.6, 0.85, 1.0, 0.35)
const RIM_COLOR = Color(0.45, 0.75, 1.0, 0.95)
const SHADE_COLOR = Color(0.35, 0.6, 0.9, 0.6)
const GLINT_COLOR = Color(1, 1, 1, 0.85)

@export var size := Vector2(18, 18):
	set(value):
		size = value
		queue_redraw()


func _draw() -> void:
	var rect := Rect2((-size / 2.0).round(), size.round())
	draw_rect(rect, FILL_COLOR)
	draw_rect(Rect2(rect.position.x, rect.end.y - 2, rect.size.x, 2), SHADE_COLOR)
	draw_rect(rect.grow(-0.5), RIM_COLOR, false, 1.0)
	var corner := rect.position + Vector2(2, 2)
	for i in 3:
		draw_rect(Rect2(corner + Vector2(i, 2 - i), Vector2.ONE), GLINT_COLOR)
	for i in 2:
		draw_rect(Rect2(corner + Vector2(i + 2, 4 - i), Vector2.ONE), GLINT_COLOR)
