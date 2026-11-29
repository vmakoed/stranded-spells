class_name Wire
extends RefCounted


static func set_lit(wire: TileMapLayer, lit: bool) -> void:
	if is_instance_valid(wire): wire.modulate = ProgressRing.FILL_COLOR if lit else Color.WHITE
