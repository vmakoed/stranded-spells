class_name GoldenGlow
extends Sprite2D


const PULSE_PERIOD = 0.6
const PULSE_SCALE = 1.3


func _ready() -> void:
	var base := scale
	var tween := create_tween().set_loops()
	tween.tween_property(self, "scale", base * PULSE_SCALE, PULSE_PERIOD / 2.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "scale", base, PULSE_PERIOD / 2.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
