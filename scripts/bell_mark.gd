class_name BellMark
extends Sprite2D


const MANIFEST_DURATION = 0.2
const DISMISS_DURATION = 0.15


var _base_scale := Vector2.ONE
var _tween: Tween


func _ready() -> void:
	_base_scale = scale


func manifest() -> void:
	scale = Vector2.ZERO
	_tween = create_tween()
	_tween \
		.tween_property(self, "scale", _base_scale, MANIFEST_DURATION) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


func dismiss() -> void:
	if _tween: _tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "scale", Vector2.ZERO, DISMISS_DURATION)
	_tween.tween_property(self, "modulate:a", 0.0, DISMISS_DURATION)
	_tween.finished.connect(queue_free)
