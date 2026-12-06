class_name SpellStasis
extends Node2D


const APPEAR_DURATION = 0.2
const HIT_KICK_DURATION = 0.3
const HIT_KICK_SCALE = 1.15
const HIT_FLASH = 0.8
const HIT_FLASH_DURATION = 0.12
const TINT_DURATION = 0.25
const BREAK_DURATION = 0.15
const BREAK_SCALE = 1.35
const HOLD_RIM_COLOR = Color(1, 0.85, 0.5, 0.95)
const HOLD_FILL_COLOR = Color(0.25, 0.18, 0.05, 0.35)


@export var size := Vector2(16, 16)
@export var wait_time := 3.0
@export var hold_time := 6.0


var _frozen: Array[Area2D] = []
var _inside: Array[Area2D] = []
var _direction := Vector2.ZERO
var _done := false
var _tween: Tween


@onready var _field: Sprite2D = %Field
@onready var _arrow: Sprite2D = %DirectionArrow
@onready var _burst: CPUParticles2D = %Burst
@onready var _timer: Timer = %Timer
@onready var _material: ShaderMaterial = _field.material


func _ready() -> void:
	_field.scale = size / Vector2(_field.texture.get_size())
	_material.set_shader_parameter(&"size", size)
	_burst.emission_rect_extents = size * 0.5
	_arrow.hide()
	_timer.timeout.connect(_on_timer_timeout)
	_timer.start(wait_time)
	_inside = _projectiles_inside()
	_fade_in()


func _physics_process(_delta: float) -> void:
	if _done: return
	if not _frozen.is_empty():
		for i in range(_frozen.size() - 1, -1, -1):
			if not is_instance_valid(_frozen[i]): _frozen.remove_at(i)
		if _frozen.is_empty():
			_end()
			return
	var inside := _projectiles_inside()
	for projectile in inside:
		if projectile in _inside: continue
		_catch(projectile)
		if _done: return
	_inside = inside


func _projectiles_inside() -> Array[Area2D]:
	var rect := Rect2(global_position - size * 0.5, size)
	var result: Array[Area2D] = []
	for node in get_tree().get_nodes_in_group(SpellProjectile.GROUP):
		var projectile = node
		if not projectile.is_flying(): continue
		if rect.has_point(projectile.global_position): result.append(projectile)
	return result


func _catch(projectile) -> void:
	_direction = projectile.velocity.normalized()
	_arrow.rotation = _direction.angle()
	if not _frozen.is_empty() and projectile is SpellProjectile and projectile.push_distance > 0.0:
		projectile.consume()
		_release()
		return
	projectile.freeze()
	_frozen.append(projectile)
	if _frozen.size() == 1: _begin_hold()
	_pulse()


func _begin_hold() -> void:
	_timer.start(hold_time)
	_arrow.show()
	var tint := create_tween().set_parallel(true)
	tint.tween_property(_material, "shader_parameter/rim_color", HOLD_RIM_COLOR, TINT_DURATION)
	tint.tween_property(_material, "shader_parameter/fill_color", HOLD_FILL_COLOR, TINT_DURATION)


func _release() -> void:
	for projectile in _frozen:
		if is_instance_valid(projectile): projectile.release(_direction)
	_frozen.clear()
	_end()


func _end() -> void:
	if _done: return
	_done = true
	_timer.stop()
	_arrow.hide()
	_burst.restart()
	_kill_tween()
	_material.set_shader_parameter(&"flash", 1.0)
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_field, "scale", _field.scale * BREAK_SCALE, BREAK_DURATION)
	_tween.tween_property(_field, "modulate:a", 0.0, BREAK_DURATION)
	_tween.set_parallel(false).tween_callback(_field.hide)
	await get_tree().create_timer(maxf(BREAK_DURATION, _burst.lifetime) + 0.1).timeout
	if is_inside_tree(): queue_free()


func _fade_in() -> void:
	var target := _field.scale
	_field.scale = Vector2.ZERO
	_tween = create_tween()
	_tween \
		.tween_property(_field, "scale", target, APPEAR_DURATION) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


func _pulse() -> void:
	var target := size / Vector2(_field.texture.get_size())
	_kill_tween()
	_material.set_shader_parameter(&"flash", HIT_FLASH)
	_field.scale = target * HIT_KICK_SCALE
	_tween = create_tween().set_parallel(true)
	_tween \
		.tween_property(_material, "shader_parameter/flash", 0.0, HIT_FLASH_DURATION) \
		.set_ease(Tween.EASE_OUT)
	_tween \
		.tween_property(_field, "scale", target, HIT_KICK_DURATION) \
		.set_trans(Tween.TRANS_ELASTIC) \
		.set_ease(Tween.EASE_OUT)


func _kill_tween() -> void:
	if _tween: _tween.kill()
	_tween = null


func _on_timer_timeout() -> void:
	if _frozen.is_empty(): _end()
	else: _release()
