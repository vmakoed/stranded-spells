class_name TorchLock
extends Node2D


@export var plates: Array[PressurePlate] = []
@export var torches: Array[Torch] = []
@export var save_id := ""


var _tween: Tween
var _holder: PressurePlate
var _done := false


func _ready() -> void:
	if GameState.get_flag(self, false):
		_restore.call_deferred()
		return
	for plate in plates:
		if not is_instance_valid(plate): continue
		plate.pressed.connect(_on_pressed.bind(plate))
		plate.released.connect(_on_released.bind(plate))


func _on_pressed(plate: PressurePlate) -> void:
	if _holder or _done: return
	_holder = plate
	_tween = create_tween()
	_tween.tween_interval(plate.hold_time)
	_tween.finished.connect(_complete)


func _on_released(plate: PressurePlate) -> void:
	if plate != _holder: return
	_tween.kill()
	_holder = null


func _complete() -> void:
	_done = true
	_holder = null
	GameState.set_flag(self, true)
	_latch()
	for torch in torches:
		if is_instance_valid(torch): torch.ignite()


func _restore() -> void:
	_latch()
	for torch in torches:
		if is_instance_valid(torch): torch.light_now()


func _latch() -> void:
	for plate in plates:
		if is_instance_valid(plate): plate.latched = true
