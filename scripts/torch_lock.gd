class_name TorchLock
extends Node2D


@export var plates: Array[PressurePlate] = []
@export var torches: Array[Torch] = []
@export var save_id := ""


func _ready() -> void:
	if GameState.get_flag(self, false):
		_restore.call_deferred()
		return
	for plate in plates:
		if is_instance_valid(plate): plate.pressed.connect(_on_pressed)


func _on_pressed() -> void:
	for plate in plates:
		if is_instance_valid(plate) and plate.pressed.is_connected(_on_pressed):
			plate.pressed.disconnect(_on_pressed)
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
