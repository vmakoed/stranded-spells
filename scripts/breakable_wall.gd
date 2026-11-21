class_name BreakableWall
extends StaticBody2D


const DEATH_SHATTER_SCENE = preload("res://scenes/game_scene/death_shatter.tscn")
const BREAK_FLASH_HOLD = 0.1


@export var save_id := ""


@onready var collision_shape: CollisionShape2D = %CollisionShape2D
@onready var sprites: Node2D = %Sprites


var _broken := false


func _ready() -> void:
	if GameState.get_flag(self, false):
		queue_free()


func takedown() -> void:
	if _broken: return
	_broken = true
	GameState.set_flag(self, true)
	collision_shape.set_deferred("disabled", true)
	for sprite: Sprite2D in sprites.get_children():
		(sprite.material as ShaderMaterial).set_shader_parameter("flash_amount", 1.0)
	await get_tree().create_timer(BREAK_FLASH_HOLD).timeout
	for sprite: Sprite2D in sprites.get_children():
		var shatter: DeathShatter = DEATH_SHATTER_SCENE.instantiate()
		shatter.z_index = z_index + 1
		get_parent().add_child(shatter)
		shatter.global_position = sprite.global_position
		shatter.play(sprite)
	queue_free()
