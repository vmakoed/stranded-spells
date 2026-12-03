@tool
class_name Revealable
extends Node


signal revealed_changed(active: bool)


const FADE_DURATION = 0.4
const BLINK_COUNT = 2
const BLINK_DURATION = 0.12


@export var targets: Array[CanvasItem] = []
@export var fade := true


var _tween: Tween


static func attach(node: Node) -> Revealable:
	var revealable := Revealable.new()
	node.add_child(revealable)
	return revealable


func _ready() -> void:
	if Engine.is_editor_hint(): return
	if targets.is_empty() and get_parent() is CanvasItem:
		targets.append(get_parent())
	GameUIBridge.reveal_changed.connect(_on_reveal_changed)
	_apply(GameUIBridge.reveal_active, false)


func is_revealed() -> bool:
	return GameUIBridge.reveal_active


func _on_reveal_changed(active: bool) -> void:
	_apply(active, true)


func _apply(active: bool, animate: bool) -> void:
	revealed_changed.emit(active)
	if not fade or targets.is_empty(): return
	if _tween: _tween.kill()
	_tween = null
	var alpha := 1.0 if active else 0.0
	var fade_in := FADE_DURATION if animate else 0.0
	var time_left := GameUIBridge.reveal_time_left()
	if not active or is_inf(time_left):
		if not animate:
			_set_alpha(alpha)
			return
		_tween = create_tween()
		_tween.tween_method(_set_alpha, _alpha(), alpha, FADE_DURATION)
		return
	_tween = create_tween()
	if animate: _tween.tween_method(_set_alpha, _alpha(), 1.0, fade_in)
	else: _set_alpha(1.0)
	var blinks := BLINK_COUNT * 2 * BLINK_DURATION
	_tween.tween_interval(maxf(time_left - fade_in - blinks - FADE_DURATION, 0.0))
	for i in BLINK_COUNT:
		_tween.tween_method(_set_alpha, 1.0, 0.0, BLINK_DURATION)
		_tween.tween_method(_set_alpha, 0.0, 1.0, BLINK_DURATION)
	_tween.tween_method(_set_alpha, 1.0, 0.0, FADE_DURATION)


func _alpha() -> float:
	for target in targets:
		if is_instance_valid(target): return target.self_modulate.a
	return 0.0


func _set_alpha(alpha: float) -> void:
	for target in targets:
		if is_instance_valid(target): target.self_modulate.a = alpha
