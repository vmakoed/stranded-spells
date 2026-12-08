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
const WARNING_TIME = 0.6
const BLINK_PERIOD = 0.15
const BLINK_FLASH = 0.6
const TURN_DURATION = 0.3


@export var size := Vector2(24, 24)
@export var wait_time := 3.0
@export var hold_time := 6.0
@export var permanent := false
@export var catch_depth := 6.0


var _frozen: Array[Area2D] = []
var _drift := {}
var _inside: Array[Area2D] = []
var _released: Array[Area2D] = []
var _direction := Vector2.ZERO
var _done := false
var _tween: Tween
var _tint: Tween
var _turn: Tween
var _rim_color: Color
var _fill_color: Color
var _last_transform: Transform2D
var _arrow_radius := 0.0


@onready var _field: Sprite2D = %Field
@onready var _arrow: Sprite2D = %DirectionArrow
@onready var _burst: CPUParticles2D = %Burst
@onready var _timer: Timer = %Timer
@onready var _material: ShaderMaterial = _field.material


func _ready() -> void:
	_field.scale = size / Vector2(_field.texture.get_size())
	_material.set_shader_parameter(&"size", size)
	_burst.emission_rect_extents = size * 0.5
	_arrow_radius = _arrow.position.length()
	_arrow.hide()
	_rim_color = _material.get_shader_parameter(&"rim_color")
	_fill_color = _material.get_shader_parameter(&"fill_color")
	_last_transform = global_transform
	_timer.timeout.connect(_on_timer_timeout)
	if not permanent: _timer.start(wait_time)
	_inside = _projectiles_inside()
	_fade_in()


func _process(_delta: float) -> void:
	if _done or permanent or _timer.is_stopped(): return
	var left := _timer.time_left
	if left > WARNING_TIME: return
	if _tween and _tween.is_running(): return
	var on := fmod(left, BLINK_PERIOD) > BLINK_PERIOD * 0.5
	_material.set_shader_parameter(&"flash", BLINK_FLASH if on else 0.0)


func _physics_process(delta: float) -> void:
	if _done: return
	var carry := global_transform * _last_transform.affine_inverse()
	_last_transform = global_transform
	if not _frozen.is_empty():
		for i in range(_frozen.size() - 1, -1, -1):
			if not is_instance_valid(_frozen[i]): _frozen.remove_at(i)
			else: _carry(_frozen[i], carry, delta)
		if _frozen.is_empty():
			_drift.clear()
			_finish()
			return
	var inside := _projectiles_inside()
	for i in range(_released.size() - 1, -1, -1):
		if not is_instance_valid(_released[i]) or _released[i] not in inside: _released.remove_at(i)
	for projectile in inside:
		if projectile in _inside or projectile in _released: continue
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
	var direction: Vector2 = projectile.velocity.normalized().rotated(-global_rotation)
	var is_hand := _is_hand(projectile)
	if not _frozen.is_empty() and is_hand:
		projectile.consume()
		_direction = direction
		_turn_and_release()
		return
	if not _turning():
		_direction = direction
		_point_arrow(_direction.angle())
	var velocity: Vector2 = projectile.velocity
	projectile.freeze()
	_frozen.append(projectile)
	if is_hand:
		_drift_to_center(projectile, velocity.length())
	elif catch_depth > 0.0 and velocity != Vector2.ZERO:
		_drift[projectile] = [velocity, velocity.length_squared() / (2.0 * catch_depth)]
	if _frozen.size() == 1: _begin_hold()
	_pulse()


func _drift_to_center(projectile: Area2D, speed: float) -> void:
	var to_center := global_position - projectile.global_position
	var distance := to_center.length()
	if distance < 0.5 or speed <= 0.0:
		projectile.global_position = global_position
		return
	_drift[projectile] = [to_center / distance * speed, speed * speed / (2.0 * distance)]


func _point_arrow(angle: float) -> void:
	_arrow.rotation = angle
	_arrow.position = Vector2.from_angle(angle) * _arrow_radius


func _turning() -> bool:
	return _turn != null and _turn.is_running()


func _turn_and_release() -> void:
	_timer.stop()
	_pulse()
	if _turn: _turn.kill()
	var start := _arrow.rotation
	var end := start + angle_difference(start, _direction.angle())
	_turn = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_turn.tween_method(_point_arrow, start, end, TURN_DURATION) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)
	_turn.tween_callback(_release)


func _begin_hold() -> void:
	_timer.start(hold_time)
	_arrow.show()
	_tint_to(HOLD_RIM_COLOR, HOLD_FILL_COLOR)


func _is_hand(projectile: Area2D) -> bool:
	return projectile is SpellProjectile and (projectile as SpellProjectile).push_distance > 0.0


func _release() -> void:
	var direction := _direction.rotated(global_rotation)
	var space := get_world_2d().direct_space_state
	for projectile in _frozen:
		if not is_instance_valid(projectile): continue
		projectile.release(direction)
		projectile.make_golden()
		if _is_hand(projectile):
			projectile.homing_target = AimAssist.find_target(projectile.global_position, direction, space)
		_released.append(projectile)
	_frozen.clear()
	_drift.clear()
	_finish()


func _carry(projectile: Area2D, carry: Transform2D, delta: float) -> void:
	if _drift.has(projectile): _drift[projectile][0] = carry.basis_xform(_drift[projectile][0])
	projectile.global_position = carry * projectile.global_position + _slow_down(projectile, delta)
	projectile.global_rotation += carry.get_rotation()


func _slow_down(projectile: Area2D, delta: float) -> Vector2:
	if not _drift.has(projectile): return Vector2.ZERO
	var drift: Array = _drift[projectile]
	var velocity: Vector2 = drift[0]
	var next := velocity.move_toward(Vector2.ZERO, drift[1] * delta)
	if next == Vector2.ZERO: _drift.erase(projectile)
	else: drift[0] = next
	return (velocity + next) * 0.5 * delta


func _finish() -> void:
	if _turn: _turn.kill()
	_turn = null
	if permanent: _rearm()
	else: _end()


func _rearm() -> void:
	_timer.stop()
	_arrow.hide()
	_burst.restart()
	_pulse()
	_tint_to(_rim_color, _fill_color)


func _tint_to(rim: Color, fill: Color) -> void:
	if _tint: _tint.kill()
	_tint = create_tween().set_parallel(true)
	_tint.tween_property(_material, "shader_parameter/rim_color", rim, TINT_DURATION)
	_tint.tween_property(_material, "shader_parameter/fill_color", fill, TINT_DURATION)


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
