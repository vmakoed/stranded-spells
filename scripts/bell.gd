@tool
class_name Bell
extends StaticBody2D


signal rung


@onready var sprite: Sprite2D = %Sprite2D


var _wave_time := -1.0
var _tween: Tween


func _process(delta: float) -> void:
	if _wave_time < 0.0: return
	_wave_time += delta
	queue_redraw()


func _draw() -> void:
	if Engine.is_editor_hint(): SpellTakedown.draw_range(self, Vector2.ZERO)
	if _wave_time >= 0.0: SpellTakedown.draw_waves(self, Vector2.ZERO, _wave_time)


func ring() -> void:
	if _wave_time >= 0.0: return
	_wave_time = 0.0
	rung.emit()
	_tween = create_tween()
	var shake := SpellTakedown.RING_SHAKE
	for angle in [shake, -shake, shake * 0.5, 0.0]:
		_tween \
			.tween_property(sprite, "rotation", angle, SpellTakedown.RING_SHAKE_STEP) \
			.set_trans(Tween.TRANS_SINE)
	var waves_end := SpellTakedown.WAVE_INTERVAL * (SpellTakedown.WAVE_COUNT - 1) + SpellTakedown.WAVE_DURATION
	await get_tree().create_timer(waves_end).timeout
	_wave_time = -1.0
	queue_redraw()
