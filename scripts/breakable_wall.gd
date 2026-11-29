@tool
class_name BreakableWall
extends StaticBody2D


enum Axis { VERTICAL, HORIZONTAL }


const DEATH_SHATTER_SCENE = preload("res://scenes/game_scene/death_shatter.tscn")
const BREAK_FLASH_HOLD = 0.1
const TILE_HALF = 8.0
const REVEAL_FADE = 0.4


@export var axis := Axis.VERTICAL:
	set(value):
		axis = value
		_apply_axis()
@export var save_id := ""


@onready var collision_shape: CollisionShape2D = %CollisionShape2D
@onready var sprites: Node2D = %Sprites
@onready var revealable: Revealable = %Revealable


var _broken := false


func _ready() -> void:
	_apply_axis()
	if Engine.is_editor_hint(): return
	if GameState.get_flag(self, false):
		queue_free()
		return
	_set_stun(1.0 if revealable.is_revealed() else 0.0)
	revealable.revealed_changed.connect(_on_revealed_changed)


func _on_revealed_changed(active: bool) -> void:
	create_tween().tween_method(_set_stun, _stun(), 1.0 if active else 0.0, REVEAL_FADE)


func _stun() -> float:
	return ($Sprites/Top.material as ShaderMaterial).get_shader_parameter("stun_amount")


func _set_stun(value: float) -> void:
	for sprite: Sprite2D in sprites.get_children():
		(sprite.material as ShaderMaterial).set_shader_parameter("stun_amount", value)


func _apply_axis() -> void:
	if not is_node_ready(): return
	var step := Vector2(0.0, TILE_HALF) if axis == Axis.VERTICAL else Vector2(TILE_HALF, 0.0)
	$Sprites/Top.position = -step
	$Sprites/Bottom.position = step
	collision_shape.rotation = 0.0 if axis == Axis.VERTICAL else PI / 2.0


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
