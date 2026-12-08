class_name Player
extends CharacterBody2D


signal destroyed
signal fainted


const AIM_TEXTURE_DISTANCE = 64.0
const MAX_HEALTH = 3.0
const SPEED = 75.0
const CAST_FADEOUT_DURATION = 0.25
const INVINCIBILITY_BLINK_FREQUENCY = 0.1
const CAST_FRAME_FREEZE_TIME_SCALE = 0.01
const CAST_FRAME_FREEZE_DURATION = 0.15
const BLOCK_HIT_STOP_TIME_SCALE = 0.01
const BLOCK_HIT_STOP_DURATION = 0.05
const BLINK_SOLID_MASK = 36
const BLINK_LANDING_MASK = 100
const BLINK_BACKOFF_STEP = 4.0
const KNOCKBACK_DURATION = 0.5
const KNOCKBACK_STUN_MULTIPLIER = 1.5


@export var push_sound: AudioStream
@export var frost_sound: AudioStream
@export var shock_sound: AudioStream
@export var fire_sound: AudioStream
@export var hit_sound: AudioStream
@export var pickup_sound: AudioStream
@export_flags("Sacred Flame", "Word of Radiance", "Shield of Faith", "Healing Word", "Magic Missile", "Misty Step", "Toll the Dead", "Reveal", "Mage Hand", "Stasis") var debug_spells := 0


var health: float: set = _set_health
var invincible := false
var dead := false
var respawn_point: Node2D
var invincibility_tween: Tween 
var initial_sprite_modulate: Color
var initial_aim_modulate: Color
var aim_angle: float: set = _set_aim_angle
var aim_active: bool: set = _set_aim_active
var spells: Array[CastInputPanel.Spell] = []
var _knockback := Vector2.ZERO
var _knockback_time := 0.0
var _stun_time := 0.0
var _mouse_aim := false
var _last_mouse := Vector2.ZERO


@onready var spell_area: Area2D = %SpellArea
@onready var hurtbox_collision_shape: CollisionShape2D = %HurtboxCollisionShape
@onready var invincibility_timer: Timer = %InvincibilityTimer
@onready var character_sprite: Sprite2D = %CharacterSprite
@onready var audio_stream_player: AudioStreamPlayer2D = %AudioStreamPlayer2D
@onready var aim_sprite: Sprite2D = %AimSprite
@onready var direction_arrow: Sprite2D = %DirectionArrow
@onready var hint: PlayerHint = %Hint
@onready var health_component: HealthComponent = %HealthComponent
@onready var shield_component: ShieldComponent = %ShieldComponent
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	health = GameState.get_player_character_health()
	# SpellSystem.spell_casted.connect(_on_spell_casted)
	initial_sprite_modulate = character_sprite.modulate
	initial_aim_modulate = aim_sprite.modulate
	aim_angle = 0.0
	aim_active = false
	_last_mouse = get_tree().root.get_mouse_position()
	%ShieldBubble.radius = shield_radius()
	shield_component.blocked.connect(_hit_stop)
	GameUIBridge.player_alive_changed.emit(true)
	var saved_health := GameState.get_player_health()
	if saved_health > 0.0:
		health_component.health = saved_health
	GameUIBridge.health_changed.emit(health_component.health, health_component.max_health)
	_load_spells()
	_apply_debug_spells()
	_emit_spells()


func _load_spells() -> void:
	for spell_name in GameState.get_spells():
		if CastInputPanel.Spell.has(spell_name) and not knows_spell(CastInputPanel.Spell[spell_name]):
			spells.append(CastInputPanel.Spell[spell_name])


func _apply_debug_spells() -> void:
	if not OS.is_debug_build(): return
	for spell: CastInputPanel.Spell in CastInputPanel.Spell.values():
		if debug_spells & (1 << spell) and not knows_spell(spell):
			spells.append(spell)


func _physics_process(delta: float) -> void:
	if _stun_time > 0.0:
		_stun_time = maxf(_stun_time - delta, 0.0)
		if _stun_time == 0.0: _set_stun_tint(0.0)
		velocity = Vector2.ZERO
		move_and_slide()
		return
	if _knockback_time > 0.0:
		_knockback_time = maxf(_knockback_time - delta, 0.0)
		velocity = _knockback * (_knockback_time / KNOCKBACK_DURATION)
	else:
		var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		velocity = direction * SPEED
	move_and_slide()

	var aim_direction := Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
	var mouse := get_tree().root.get_mouse_position()
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if captured: mouse = _last_mouse
	if mouse != _last_mouse:
		_last_mouse = mouse
		_mouse_aim = true
	if aim_direction.length_squared() > 0.0:
		_mouse_aim = false
		aim_angle = aim_direction.angle()
	elif _mouse_aim and not captured:
		var to_mouse := _mouse_world(mouse) - global_position
		if to_mouse.length_squared() > 1.0: aim_angle = to_mouse.angle()


func _mouse_world(root_mouse: Vector2) -> Vector2:
	var container := get_viewport().get_parent() as SubViewportContainer
	if container == null: return get_global_mouse_position()
	var local := (root_mouse - container.get_global_rect().position) / float(container.stretch_shrink)
	return get_viewport().canvas_transform.affine_inverse() * local


func _input(event: InputEvent) -> void:
	for action in SpellDefinitions.SPELL_ACTIONS.values():
		if event.is_action_pressed(action):
			return SpellSystem.append_to_spell_sequence(action)


func _set_aim_active(new_value: bool) -> void:
	aim_active = new_value
	# if aim_active:
	# 	aim_sprite.modulate = Color(1, 1, 1, 0.8)
	# else:
	# 	aim_sprite.modulate = initial_aim_modulate


func _set_aim_angle(new_value: float) -> void:
	aim_angle = new_value
	aim_sprite.position = Vector2(64, 0).rotated(aim_angle)
	direction_arrow.rotation = aim_angle
	var facing_x := cos(aim_angle)
	if absf(facing_x) > 0.1: character_sprite.flip_h = facing_x < 0.0


func take_damage(damage: float) -> void:
	if dead: return

	if not invincible:
		health -= damage
		_play_hit_sound()
		_blink_sprite()
		
	if health <= 0:
		dead = true
		destroyed.emit()
		queue_free()
	else:
		invincible = true
		hurtbox_collision_shape.set_deferred("disabled", true)
		invincibility_timer.start()


func heal(value: float) -> void:
	if dead: return
	health_component.heal(value)


func revive() -> void:
	health_component.reset()
	GameUIBridge.player_alive_changed.emit(true)


func blink_destination(distance: float) -> Vector2:
	var direction := Vector2.from_angle(aim_angle)
	var space := get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collision_shape.shape
	query.transform = global_transform
	query.exclude = [get_rid()]
	query.collision_mask = BLINK_SOLID_MASK
	query.motion = direction * distance
	var travel := distance * space.cast_motion(query)[0]

	query.motion = Vector2.ZERO
	query.collision_mask = BLINK_LANDING_MASK
	while travel > 0.0:
		query.transform = Transform2D(0.0, global_position + direction * travel)
		if space.intersect_shape(query, 1).is_empty(): break
		travel = maxf(travel - BLINK_BACKOFF_STEP, 0.0)
	return global_position + direction * travel


func knock_back(offset: Vector2) -> void:
	_knockback = offset * 2.0 / KNOCKBACK_DURATION
	_knockback_time = KNOCKBACK_DURATION * KNOCKBACK_STUN_MULTIPLIER


func stun(duration: float) -> void:
	if dead: return
	_stun_time = maxf(_stun_time, duration)
	_knockback_time = 0.0
	_set_stun_tint(1.0)


func melt() -> void:
	if _stun_time <= 0.0: return
	_stun_time = 0.0
	_set_stun_tint(0.0)


func _set_stun_tint(amount: float) -> void:
	(character_sprite.material as ShaderMaterial).set_shader_parameter("stun_amount", amount)
	%IceBlock.visible = amount > 0.0


func teleport(destination: Vector2) -> void:
	global_position = destination


func shield_radius() -> float:
	return (%ShieldCollisionShape.shape as CircleShape2D).radius


func parry(duration: float) -> void:
	if dead: return
	shield_component.activate()
	%ParryTimer.start(duration)


func _hit_stop() -> void:
	Engine.time_scale = BLOCK_HIT_STOP_TIME_SCALE
	get_tree().create_timer(BLOCK_HIT_STOP_DURATION, true, false, true).timeout.connect(
		func(): Engine.time_scale = 1.0
	)


func learn_spell(spell: CastInputPanel.Spell) -> void:
	if knows_spell(spell): return
	spells.append(spell)
	GameState.add_spell(CastInputPanel.Spell.find_key(spell))
	_emit_spells()


func knows_spell(spell: CastInputPanel.Spell) -> bool:
	return spell in spells


func show_hint(texture: Texture2D) -> void:
	hint.show_icon(texture)


func _emit_spells() -> void:
	# aim_sprite.visible = not spells.is_empty()	# reticle only once there is something to aim
	GameUIBridge.spells_changed.emit(spells.duplicate())


func save_health() -> void:
	GameState.set_player_character_health(health)


func play_pickup_sound() -> void:
	if not pickup_sound: return
	audio_stream_player.stream = pickup_sound
	audio_stream_player.play()


func receive_push(_vector: Vector2) -> void:
	print("player received push")


func focus() -> void:
	$FocusSprite.show()


func unfocus() -> void:
	$FocusSprite.hide()


func show_spell_area() -> void:
	spell_area.show()


func hide_spell_area() -> void:
	spell_area.hide()


func get_spell_area_bodies() -> Array[Node2D]:
	return spell_area.get_overlapping_bodies()


func get_spell_area_areas() -> Array[Area2D]:
	return spell_area.get_overlapping_areas()


func _set_health(new_value: float) -> void:
	health = new_value


func _blink_sprite() -> void:
	invincibility_tween = create_tween()
	invincibility_tween.set_loops()
	invincibility_tween.tween_property(
		character_sprite,
		"modulate",
		Color(initial_sprite_modulate - Color.BLACK),
		INVINCIBILITY_BLINK_FREQUENCY
	).from(initial_sprite_modulate)


func _resolve_spell_effects(spell: SpellDefinitions.Spell) -> void:
	var receiving_method := SpellDefinitions.SPELL_RECEIVING_METHODS[spell]
	# var spell_receivers := _get_spell_receivers(spell)
	var spell_receivers := get_spell_receivers_ordered_by_distance()
	_play_spell_sound(spell)
	if spell_receivers.is_empty(): return

	spell_receivers.resize(1)

	Engine.time_scale = CAST_FRAME_FREEZE_TIME_SCALE
	get_tree() \
		.create_timer(
			CAST_FRAME_FREEZE_DURATION, true, false, true
		).timeout \
		.connect(
			func(): Engine.time_scale = 1.0
		)

	for spell_receiver: Node2D in spell_receivers:
		print(spell_receiver)
		if spell_receiver.has_method(receiving_method):
			spell_receiver.call(
				receiving_method, \
				global_position.\
				direction_to(spell_receiver.global_position).\
				normalized() \
			)


func _get_spell_receivers(spell: SpellDefinitions.Spell) -> Array:
	var targets := spell_area.get_overlapping_bodies()

	if targets.is_empty():
		return []

	if spell in SpellDefinitions.ROOM_WIDE_SPELLS:
		targets.append_array(
			get_tree() \
				.get_nodes_in_group("enemies") \
				.filter(
					func(enemy): return not (enemy in targets)
				)
		)
		return targets
	else:
		return targets


func get_spell_receivers_ordered_by_distance() -> Array[Node]:
	var spell_receivers = get_tree().get_nodes_in_group("enemies")

	for receiver in spell_receivers:
		print(global_position.distance_to(receiver.global_position))

	spell_receivers \
		.sort_custom(
			func(node_1, node_2): return \
				global_position \
					.distance_to(node_1.global_position) < \
					global_position \
						.distance_to(node_2.global_position)
		)
	return spell_receivers


func _play_spell_sound(spell: SpellDefinitions.Spell) -> void:
	var sound = _get_spell_stream(spell)
	if not sound: return
	audio_stream_player.stream = sound

	match spell:
		SpellDefinitions.Spell.SHOCK:
			audio_stream_player.play(0.5)
		_:
			audio_stream_player.play()


func _play_hit_sound() -> void:
	var sound = hit_sound
	if not sound: return
	audio_stream_player.stream = sound
	audio_stream_player.play()


func _get_spell_stream(spell: SpellDefinitions.Spell) -> AudioStream:
	match spell:
		SpellDefinitions.Spell.PUSH: return push_sound
		SpellDefinitions.Spell.FROST: return frost_sound
		SpellDefinitions.Spell.SHOCK: return shock_sound
		SpellDefinitions.Spell.FIRE: return fire_sound
		_: return push_sound


func _on_spell_casted(spell: SpellDefinitions.Spell) -> void:
	spell_area.animate(spell, _resolve_spell_effects.bind(spell))


func _on_invincibility_timer_timeout() -> void:
	if invincibility_tween: invincibility_tween.stop()
	character_sprite.modulate = initial_sprite_modulate
	hurtbox_collision_shape.set_deferred("disabled", false)
	invincible = false


func _on_health_component_health_changed(new_value: float) -> void:
	if not is_node_ready(): return
	GameState.set_player_health(new_value)
	GameUIBridge.health_changed.emit(new_value, health_component.max_health)


func _on_health_component_damaged(_value: float) -> void:
	if dead: return
	_start_invincibility()


func _on_parry_timer_timeout() -> void:
	shield_component.disable()


func _on_shield_changed(active: bool) -> void:
	%ShieldHurtbox.set_deferred(&"monitorable", active)


func _start_invincibility() -> void:
	if not invincible:
		_play_hit_sound()
		_blink_sprite()
	invincible = true
	hurtbox_collision_shape.set_deferred("disabled", true)
	invincibility_timer.start()


func _on_health_component_health_below_minimum() -> void:
	if dead: return
	GameUIBridge.player_alive_changed.emit(false)
	if is_instance_valid(respawn_point):
		fainted.emit()
		return
	dead = true
	velocity = Vector2.ZERO
	aim_active = false
	set_physics_process(false)
	collision_shape.set_deferred(&"disabled", true)
	destroyed.emit()
