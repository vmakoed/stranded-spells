@tool
class_name Revealable
extends Node


signal revealed_changed(active: bool)


const FADE_DURATION = 0.4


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
	var alpha := 1.0 if active else 0.0
	if not animate:
		for target in targets: target.self_modulate.a = alpha
		return
	_tween = create_tween().set_parallel()
	for target in targets:
		if is_instance_valid(target):
			_tween.tween_property(target, "self_modulate:a", alpha, FADE_DURATION)
