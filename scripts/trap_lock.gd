class_name TrapLock
extends Node2D


@export var plates: Array[PressurePlate] = []
@export var traps: Array[ArrowTrap] = []
@export var save_id := ""


func _ready() -> void:
	if GameState.get_flag(self, false):
		_jam.call_deferred()
		return
	for plate in plates:
		if is_instance_valid(plate): plate.pressed.connect(_on_pressed)


func _on_pressed() -> void:
	for plate in plates:
		if is_instance_valid(plate) and plate.pressed.is_connected(_on_pressed):
			plate.pressed.disconnect(_on_pressed)
	GameState.set_flag(self, true)
	_jam()


func _jam() -> void:
	for plate in plates:
		if is_instance_valid(plate): plate.latched = true
	for trap in traps:
		if is_instance_valid(trap): trap.disable()
