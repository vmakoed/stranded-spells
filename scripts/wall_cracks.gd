@tool
class_name WallCracks
extends Node2D


@export var cracks: Array[PackedVector2Array] = []:
	set(value):
		cracks = value
		queue_redraw()
@export var color := Color.BLACK:
	set(value):
		color = value
		queue_redraw()


func _draw() -> void:
	for crack in cracks:
		var points := PackedVector2Array()
		for p in crack:
			points.append(p.round() + Vector2(0.5, 0.5))
		draw_polyline(points, color, -1.0)
