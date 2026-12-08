class_name SpellProjectile
extends Area2D


signal spent


enum State { IDLE, PREVIEW, FLYING, SPENT, FROZEN }


const MANIFEST_DURATION = 0.2
const DISMISS_DURATION = 0.15
const PULSE_PERIOD = 1.0
const PULSE_SCALE = 1.12
const WORLD_LAYER = 3
const ENEMY_LAYER = 4
const PLAYER_HURTBOX_LAYER = 5
const FIZZLE_DISTANCE = 6.0
const FIZZLE_DURATION = 0.2
const FIRE_COLOR = Color(1, 0.45, 0.1)
const GROUP = &"projectiles"
const GOLDEN_GROUP = &"golden_projectiles"
const GOLDEN_COLOR = Color(1, 0.85, 0.5)
const GOLDEN_HIT_RADIUS = 6.0
const BLOCK_HIT_RADIUS = 8.0
const GOLDEN_GLOW_SCENE = preload("res://scenes/golden_glow.tscn")


@export var damage := 50.0
@export var stun_damage := 0.0
@export var player_stun_time := 0.0
@export var ignites_torches := false
@export var toggles_switches := false
@export var homing_turn_rate := 0.0
@export var blocks_spells := false
@export var rings_bells := false
@export var push_distance := 0.0
@export var pulses := true
@export var catches_fire := false
@export var fire_damage := 0.0


var state := State.IDLE
var velocity := Vector2.ZERO
var homing_target: Node2D
var return_target: Node2D
var _tween: Tween
var _hit := false
var _deflected := false
var _burning := false
var _frozen_speed := 0.0


@onready var visual: Node2D = %Visual
@onready var trail: CPUParticles2D = %Trail
@onready var flame: CPUParticles2D = get_node_or_null(^"%Flame")
@onready var fire_light: PointLight2D = get_node_or_null(^"%FireLight")


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	if state != State.FLYING: return
	if homing_target != null: _home(delta)
	position += velocity * delta
	if is_in_group(GOLDEN_GROUP): smash_nearby(self)
	elif push_distance > 0.0 and not _hit and _blocked_in_flight():
		_hit = true
		_spend()


func _blocked_in_flight() -> bool:
	for node in get_tree().get_nodes_in_group(GROUP):
		if node == self or node is not SpellProjectile: continue
		if not node.blocks_spells or not node.is_flying(): continue
		if global_position.distance_to(node.global_position) <= BLOCK_HIT_RADIUS: return true
	return false


func _home(delta: float) -> void:
	if not AimAssist.is_valid(homing_target):
		homing_target = null
		return
	var angle := velocity.angle_to(homing_target.global_position - global_position)
	if absf(angle) > PI / 2.0:
		homing_target = null
		return
	velocity = velocity.rotated(clampf(angle, -homing_turn_rate * delta, homing_turn_rate * delta))
	rotation = velocity.angle()


func manifest() -> void:
	if state != State.IDLE: return
	state = State.PREVIEW
	if blocks_spells: set_deferred(&"collision_layer", 1 << (ENEMY_LAYER - 1))
	_kill_tween()
	visual.scale = Vector2.ZERO
	visual.modulate.a = 0.0

	_tween = create_tween()
	_tween \
		.tween_property(visual, "scale", Vector2.ONE, MANIFEST_DURATION) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)
	_tween \
		.parallel() \
		.tween_property(visual, "modulate:a", 1.0, MANIFEST_DURATION)
	if pulses: _tween.tween_callback(_start_pulse)


func launch(direction: Vector2, speed: float) -> void:
	if state != State.PREVIEW and state != State.IDLE: return
	state = State.FLYING
	if blocks_spells: set_deferred(&"collision_layer", 0)
	_kill_tween()
	visual.scale = Vector2.ONE
	visual.modulate.a = 1.0
	velocity = direction * speed
	rotation = direction.angle()
	trail.emitting = true
	_sweep_after_launch()


func _sweep_after_launch() -> void:
	await get_tree().physics_frame
	if state != State.FLYING or _hit: return
	for area in get_overlapping_areas():
		if _try_hit(area): return
	for body in get_overlapping_bodies():
		if _try_hit_wall(body): return


func dismiss() -> void:
	if state != State.PREVIEW: return
	state = State.SPENT
	if blocks_spells: set_deferred(&"collision_layer", 0)
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(visual, "scale", Vector2.ZERO, DISMISS_DURATION)
	_tween.parallel().tween_property(visual, "modulate:a", 0.0, DISMISS_DURATION)
	_tween.finished.connect(queue_free)


func is_flying() -> bool:
	return state == State.FLYING


func freeze() -> void:
	if state != State.FLYING: return
	state = State.FROZEN
	_frozen_speed = velocity.length()
	velocity = Vector2.ZERO
	homing_target = null
	return_target = null
	trail.emitting = false
	set_deferred(&"monitoring", false)


func release(direction: Vector2) -> void:
	if state != State.FROZEN: return
	state = State.FLYING
	_deflected = true
	velocity = direction.normalized() * _frozen_speed
	rotation = velocity.angle()
	trail.emitting = true
	var mask := collision_mask | 1 << (ENEMY_LAYER - 1) | 1 << (PLAYER_HURTBOX_LAYER - 1)
	set_deferred(&"collision_mask", mask)
	set_deferred(&"monitoring", true)


func consume() -> void:
	_spend()


func make_golden() -> void:
	if is_in_group(GOLDEN_GROUP): return
	add_to_group(GOLDEN_GROUP)
	#visual.modulate = Color(GOLDEN_COLOR, visual.modulate.a)
	visual.add_child(GOLDEN_GLOW_SCENE.instantiate())


func shatter() -> void:
	_fizzle()


static func smash_nearby(shot: Area2D) -> void:
	for node in shot.get_tree().get_nodes_in_group(GROUP):
		if node == shot or node.is_in_group(GOLDEN_GROUP): continue
		var other = node
		if not other.is_flying(): continue
		if shot.global_position.distance_to(other.global_position) <= GOLDEN_HIT_RADIUS:
			other.shatter()


func _start_pulse() -> void:
	_kill_tween()
	_tween = create_tween().set_loops()
	_tween \
		.tween_property(visual, "scale", Vector2.ONE * PULSE_SCALE, PULSE_PERIOD / 2.0) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
	_tween \
		.tween_property(visual, "scale", Vector2.ONE, PULSE_PERIOD / 2.0) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)


func _spend() -> void:
	if state != State.FLYING: return
	_finish()


func _deflect(area: Area2D) -> void:
	_deflected = true
	homing_target = null
	var shield := (area as HurtboxComponent).shield_component
	velocity = shield.deflect(velocity)
	rotation = velocity.angle()
	if AimAssist.is_valid(return_target):
		var to_target := return_target.global_position - global_position
		if absf(velocity.angle_to(to_target)) <= AimAssist.CONE:
			homing_target = return_target
	return_target = null
	var mask := collision_mask | 1 << (ENEMY_LAYER - 1) | 1 << (PLAYER_HURTBOX_LAYER - 1)
	set_deferred(&"collision_mask", mask)


func _finish() -> void:
	if state == State.SPENT: return
	state = State.SPENT
	velocity = Vector2.ZERO
	_kill_tween()
	set_deferred(&"monitoring", false)
	visual.hide()
	trail.emitting = false
	if flame: flame.emitting = false
	spent.emit()
	await get_tree().create_timer(trail.lifetime + 0.1).timeout
	if is_inside_tree(): queue_free()


func _fizzle() -> void:
	if state != State.FLYING: return
	state = State.SPENT
	var back := -velocity.normalized() * FIZZLE_DISTANCE
	velocity = Vector2.ZERO
	homing_target = null
	_kill_tween()
	set_deferred(&"monitoring", false)
	trail.emitting = false
	if flame: flame.emitting = false
	if fire_light: fire_light.enabled = false
	spent.emit()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "global_position", global_position + back, FIZZLE_DURATION) \
		.set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT)
	_tween.tween_property(visual, "scale", Vector2.ZERO, FIZZLE_DURATION)
	_tween.tween_property(visual, "modulate:a", 0.0, FIZZLE_DURATION)
	await get_tree().create_timer(maxf(FIZZLE_DURATION, trail.lifetime) + 0.1).timeout
	if is_inside_tree(): queue_free()


func _try_hit(area: Area2D) -> bool:
	if area is Torch:
		if catches_fire and area.lit and not _burning: _ignite_self()
		if ignites_torches: area.ignite()
		return false
	if area is SpellProjectile:
		if not area.blocks_spells or area.state != State.PREVIEW: return false
		_hit = true
		_spend()
		return true
	if area is not HurtboxComponent: return false
	_hit = true
	if push_distance > 0.0:
		_push_hit(area)
		return true
	if player_stun_time > 0.0 and area.get_parent() is Player:
		_stun_hit(area)
		return true
	if area.damage(damage, stun_damage):
		_deflect(area)
	else:
		_spend()
	return true


func _push_hit(hurtbox: HurtboxComponent) -> void:
	if hurtbox.shield_component and hurtbox.shield_component.active:
		_deflect(hurtbox)
		return
	var target := hurtbox.get_parent()
	if _burning:
		hurtbox.damage(damage)
		if target.has_method("melt"): target.melt()
	var offset := velocity.normalized() * push_distance
	if target is EnemyNew: target.push(offset)
	elif target is Player: target.knock_back(offset)
	_spend()


func _stun_hit(hurtbox: HurtboxComponent) -> void:
	if hurtbox.shield_component and hurtbox.shield_component.try_absorb(0.0):
		_deflect(hurtbox)
		return
	hurtbox.get_parent().stun(player_stun_time)
	_spend()


func _ignite_self() -> void:
	_burning = true
	ignites_torches = true
	damage = fire_damage
	visual.modulate = Color(FIRE_COLOR, visual.modulate.a)
	trail.color = FIRE_COLOR
	if flame: flame.emitting = true
	if fire_light: fire_light.enabled = true
	if homing_turn_rate > 0.0: _seek_torch()


func _seek_torch() -> void:
	await get_tree().physics_frame
	if state != State.FLYING: return
	var space := get_world_2d().direct_space_state
	var torch := AimAssist.find_target(global_position, velocity.normalized(), space, AimAssist.TORCH_GROUP)
	if torch != null: homing_target = torch


func _try_hit_wall(body: Node2D) -> bool:
	if not _is_world(body): return false
	_hit = true
	if body is BreakableWall:
		_fizzle()
		return true
	if body is Switch and toggles_switches: body.activate()
	if body is Bell and (rings_bells or _deflected): body.ring()
	if ignites_torches:
		for area in get_overlapping_areas():
			if area is Torch: area.ignite()
	_spend()
	return true


func _is_world(body: Node2D) -> bool:
	if body is TileMapLayer: return true
	if body is PhysicsBody2D: return body.get_collision_layer_value(WORLD_LAYER)
	return false


func _kill_tween() -> void:
	if _tween: _tween.kill()
	_tween = null


func _on_area_entered(area: Area2D) -> void:
	if state != State.FLYING: return
	_try_hit(area)


func _on_body_entered(body: Node2D) -> void:
	if state != State.FLYING: return
	_try_hit_wall(body)


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	if state != State.FLYING: return
	_spend()
