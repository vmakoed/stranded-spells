class_name EnemyNew
extends CharacterBody2D


signal died
signal woken


enum State { IDLE, CHASING, CHARGING, ATTACKING, RECHARGING, DEAD, STUNNED }


const STUN_MARK_COLOR = Color(0.7, 0.7, 0.7)
const CHASE_ACCELERATION = 40.0
const CHASE_SLOWDOWN = 5.0
const MAX_ATTACK_DISTANCE = 70.0
const ATTACK_WALL_DOT = 0.5
const ATTACK_PROBE_DISTANCE = 4.0
const SPEED = 30.0
const FACING_MIN_SPEED = 1.0
const CHARGE_SHAKE_DURATION = 0.9
const CHARGE_SHAKE_STRENGTH = 1.0
const CHARGE_SHAKE_STEP = 0.06
const DAMAGE_FLASH_DURATION = 1.0
const DEATH_FLASH_HOLD = 0.1
const DEATH_SHATTER_SCENE = preload("res://scenes/game_scene/death_shatter.tscn")
const IDLE_ANIMATION := &"idle"
const MOVE_ANIMATION := &"move"
const STUN_BLINK_PERIOD_START = 0.25
const STUN_BLINK_PERIOD_END = 0.05
const SEPARATION_STRENGTH = 1.0
const SEPARATION_FLANK = 0.6
const SEPARATION_FLANK_DOT = 0.7
const PUSH_DURATION = 0.15
const PUSH_HOLD_DURATION = 0.3
const PIT_LAYER = 7


@export var player: Player
@export var shielded := true
@export var recharge_time_min := 0.35
@export var recharge_time_max := 0.8


var _attack_start_position: Vector2
var _attack_direction: Vector2
var _charge_tween: Tween
var _damage_tween: Tween
var _death_tween: Tween
var _state: State: set = _set_state
var _blink_phase := 0.0
var _push_velocity := Vector2.ZERO
var _push_time := 0.0
var _push_hold_time := 0.0


func _ready() -> void:
	_state = State.IDLE
	%ShieldBubble.radius = hurtbox_radius()
	if shielded:
		%ShieldComponent.activate()


func start_chase() -> void:
	if _state != State.IDLE: return
	_state = State.CHASING
	woken.emit()


func push(offset: Vector2) -> void:
	if _state == State.DEAD: return
	start_chase()
	_push_velocity = offset / PUSH_DURATION
	_push_time = PUSH_DURATION
	if _state != State.ATTACKING:
		_push_hold_time = PUSH_DURATION + PUSH_HOLD_DURATION


func is_stunned() -> bool:
	return _state == State.STUNNED


func is_dead() -> bool:
	return _state == State.DEAD


func is_flying() -> bool:
	return not get_collision_mask_value(PIT_LAYER)


func aim_node() -> Node2D:
	return hurtbox()


func hurtbox() -> HurtboxComponent:
	return $HurtboxComponent


func hurtbox_radius() -> float:
	return ($HurtboxComponent/CollisionShape2D.shape as CircleShape2D).radius


func stun_color() -> Color:
	return STUN_MARK_COLOR


func _physics_process(delta: float) -> void:
	var held := _push_hold_time > 0.0 and (_state == State.CHASING or _state == State.RECHARGING)
	_push_hold_time = maxf(_push_hold_time - delta, 0.0)
	if held:
		velocity = Vector2.ZERO
	else:
		match _state:
			State.IDLE: pass
			State.CHASING: _chase(delta)
			State.CHARGING: pass
			State.ATTACKING: _attack(delta)
			State.RECHARGING: _recharge(delta)
			State.DEAD: pass
			State.STUNNED: _update_stun_tint(delta)

	if _push_time > 0.0:
		_push_time -= delta
		velocity = _push_velocity
	elif _push_velocity != Vector2.ZERO:
		_push_velocity = Vector2.ZERO
		velocity = Vector2.ZERO
	_update_facing()
	move_and_slide()


func _update_facing() -> void:
	if _state == State.DEAD:
		return
	if absf(velocity.x) < FACING_MIN_SPEED:
		return
	%Sprite2D.flip_h = velocity.x < 0.0


func _set_state(new_value: State) -> void:
	_state = new_value
	match _state:
		State.IDLE:
			_play_animation(IDLE_ANIMATION)
		State.CHASING:
			_play_animation(MOVE_ANIMATION)
		State.CHARGING:
			velocity = Vector2.ZERO
			_start_charge_shake()
		State.ATTACKING:
			_attack_start_position = global_position
			_attack_direction = global_position.direction_to(player.global_position)
			velocity = _attack_direction * SPEED * 3.0
		State.RECHARGING:
			velocity = Vector2.ZERO
			%RechargeTimer.start(randf_range(recharge_time_min, recharge_time_max))
			_play_animation(IDLE_ANIMATION)
		State.STUNNED:
			velocity = Vector2.ZERO
			_stop_charge_shake()
			%RechargeTimer.stop()
			_blink_phase = 0.0
			_set_stun_tint(1.0)
			%Sprite2D.pause()
		State.DEAD:
			velocity = Vector2.ZERO
			%RechargeTimer.stop()
			%StunComponent.stop()
			_set_stun_tint(0.0)
			%ShieldComponent.disable()
			%ShieldBubble.disable()
			%AttackArea.set_deferred("monitoring", false)
			$HurtboxComponent.set_deferred("monitorable", false)
			$HitboxComponent.set_deferred("monitoring", false)
			set_physics_process(false)
			_start_death_animation()


func _play_animation(animation_name: StringName) -> void:
	var sprite: AnimatedSprite2D = %Sprite2D
	if sprite.sprite_frames.has_animation(animation_name):
		sprite.play(animation_name)


func _chase(delta: float) -> void:
	if not is_instance_valid(player):
		return

	var direction := global_position.direction_to(player.global_position)
	var desired := (direction * SPEED + _separation(direction) * SPEED).limit_length(SPEED)
	velocity = lerp(velocity, desired, delta * CHASE_ACCELERATION)

	if _can_start_attack():
		_begin_attack()


func _separation(heading: Vector2) -> Vector2:
	var area: Area2D = %SeparationArea
	var radius := (area.get_node("CollisionShape2D").shape as CircleShape2D).radius
	var push := Vector2.ZERO
	for body in area.get_overlapping_bodies():
		if body == self or not body is EnemyNew or body.is_dead():
			continue
		var offset: Vector2 = global_position - body.global_position
		var distance := offset.length()
		var away := offset / distance if distance > 0.01 else Vector2.RIGHT.rotated(get_instance_id() % 628 / 100.0)
		var weight := 1.0 - minf(distance / radius, 1.0)
		push += away * weight
		if heading != Vector2.ZERO and away.dot(-heading) > SEPARATION_FLANK_DOT:
			var side := 1.0 if get_instance_id() > body.get_instance_id() else -1.0
			push += heading.orthogonal() * side * weight * SEPARATION_FLANK
	return push * SEPARATION_STRENGTH


func _attack(_delta: float) -> void:
	velocity = _attack_direction * SPEED * 3.0
	if _is_attack_finished() or _is_lunge_blocked():
		_state = State.RECHARGING


func _can_start_attack() -> bool:
	if not is_instance_valid(player):
		return false
	if not %AttackArea.overlaps_body(player):
		return false

	var direction := global_position.direction_to(player.global_position)
	var collision := KinematicCollision2D.new()
	if not test_move(global_transform, direction * ATTACK_PROBE_DISTANCE, collision):
		return true

	return collision.get_normal().dot(direction) > -ATTACK_WALL_DOT


func _begin_attack() -> void:
	_state = State.CHARGING


func _is_lunge_blocked() -> bool:
	if not is_on_wall():
		return false
	return get_wall_normal().dot(_attack_direction) < -ATTACK_WALL_DOT


func _recharge(_delta: float) -> void:
	pass


func _is_attack_finished() -> bool:
	return _attack_start_position.distance_to(global_position) >= MAX_ATTACK_DISTANCE


func _start_charge_shake() -> void:
	if _charge_tween:
		_charge_tween.kill()

	var sprite: Node2D = %Sprite2D
	var origin := sprite.position
	_charge_tween = create_tween()
	_charge_tween.set_loops(int(CHARGE_SHAKE_DURATION / CHARGE_SHAKE_STEP))
	_charge_tween.tween_callback(func() -> void:
		sprite.position = origin + Vector2(
			randf_range(-CHARGE_SHAKE_STRENGTH, CHARGE_SHAKE_STRENGTH),
			randf_range(-CHARGE_SHAKE_STRENGTH, CHARGE_SHAKE_STRENGTH)
		)
	)
	_charge_tween.tween_interval(CHARGE_SHAKE_STEP)
	_charge_tween.finished.connect(func() -> void:
		sprite.position = origin
		_on_charge_finished()
	)


func _stop_charge_shake() -> void:
	if _charge_tween:
		_charge_tween.kill()
	%Sprite2D.position = Vector2.ZERO


func _update_stun_tint(delta: float) -> void:
	var stun: StunComponent = %StunComponent
	var remaining := stun.stun_remaining()
	if remaining > stun.warning_time:
		_set_stun_tint(1.0)
		return
	var t := 1.0 - remaining / maxf(stun.warning_time, 0.001)
	_blink_phase += delta / lerpf(STUN_BLINK_PERIOD_START, STUN_BLINK_PERIOD_END, t)
	_set_stun_tint(1.0 if fmod(_blink_phase, 1.0) < 0.5 else 0.0)


func _set_stun_tint(amount: float) -> void:
	(%Sprite2D.material as ShaderMaterial).set_shader_parameter("stun_amount", amount)
	%IceBlock.visible = amount > 0.0


func _on_charge_finished() -> void:
	_state = State.ATTACKING


func _flash_damage() -> void:
	if _damage_tween:
		_damage_tween.kill()

	var flash_material: ShaderMaterial = %Sprite2D.material
	flash_material.set_shader_parameter("flash_amount", 1.0)
	_damage_tween = create_tween()
	_damage_tween.tween_property(
		flash_material,
		"shader_parameter/flash_amount",
		0.0,
		DAMAGE_FLASH_DURATION
	)


func _start_death_animation() -> void:
	if _charge_tween:
		_charge_tween.kill()
	if _damage_tween:
		_damage_tween.kill()

	var flash_material: ShaderMaterial = %Sprite2D.material
	flash_material.set_shader_parameter("flash_amount", 1.0)

	_death_tween = create_tween()
	_death_tween.tween_interval(DEATH_FLASH_HOLD)
	_death_tween.tween_callback(_shatter)


func _shatter() -> void:
	var sprite: AnimatedSprite2D = %Sprite2D
	sprite.position = Vector2.ZERO	# charge shake may have left an offset

	var shatter: DeathShatter = DEATH_SHATTER_SCENE.instantiate()
	shatter.z_index = z_index + 1
	get_parent().add_child(shatter)
	shatter.global_position = sprite.global_position
	shatter.play(sprite)

	sprite.hide()
	died.emit()


func _on_attack_area_body_entered(_body: Node2D) -> void:
	if not _state == State.CHASING:
		return

	if _can_start_attack():
		_begin_attack()


func _on_recharge_timer_timeout() -> void:
	if _can_start_attack():
		_begin_attack()
	else:
		_state = State.CHASING


func _on_health_component_damaged(_value: float) -> void:
	start_chase()
	_flash_damage()


func _on_health_component_health_below_minimum() -> void:
	_state = State.DEAD


func _on_stun_component_stunned() -> void:
	if _state == State.DEAD: return
	_state = State.STUNNED


func melt() -> void:
	%StunComponent.recover_now()


func _on_stun_component_recovered() -> void:
	if _state != State.STUNNED: return
	_set_stun_tint(0.0)
	%Sprite2D.play()
	_state = _state_after_stun()


func _state_after_stun() -> State:
	return State.CHASING
