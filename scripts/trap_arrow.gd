class_name TrapArrow
extends Area2D


const WORLD_LAYER = 3


@export var damage := 25.0


var velocity := Vector2.ZERO
var trap: ArrowTrap
var _push := Vector2.ZERO
var _launch_direction := Vector2.ZERO
var _deflected := false
var _frozen := false
var _frozen_speed := 0.0


@onready var _sprite: Sprite2D = %Sprite2D


func _ready() -> void:
	add_to_group(SpellProjectile.GROUP)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _frozen: return
	position += velocity * delta
	if is_in_group(SpellProjectile.GOLDEN_GROUP): SpellProjectile.smash_nearby(self)
	if _deflected and _returned():
		_deflected = false
		trap.on_arrow_returned()
		_hit()


func launch(direction: Vector2, speed: float, push: float) -> void:
	_launch_direction = direction.normalized()
	velocity = _launch_direction * speed
	_push = _launch_direction * push
	rotation = direction.angle() - PI / 2.0


func is_flying() -> bool:
	return not _frozen and velocity != Vector2.ZERO


func freeze() -> void:
	if not is_flying(): return
	_frozen = true
	_frozen_speed = velocity.length()
	velocity = Vector2.ZERO
	set_deferred(&"monitoring", false)


func release(direction: Vector2) -> void:
	if not _frozen: return
	_frozen = false
	_deflected = true
	velocity = direction.normalized() * _frozen_speed
	_push = velocity.normalized() * _push.length()
	rotation = velocity.angle() - PI / 2.0
	set_deferred(&"monitoring", true)


func make_golden() -> void:
	if is_in_group(SpellProjectile.GOLDEN_GROUP): return
	add_to_group(SpellProjectile.GOLDEN_GROUP)
	#_sprite.modulate = SpellProjectile.GOLDEN_COLOR
	add_child(SpellProjectile.GOLDEN_GLOW_SCENE.instantiate())


func shatter() -> void:
	_hit()


func _deflect(area: Area2D) -> void:
	_deflected = true
	var shield := (area as HurtboxComponent).shield_component
	velocity = shield.deflect(velocity)
	if is_instance_valid(trap):
		var to_trap := trap.spawn_position() - global_position
		if absf(velocity.angle_to(to_trap)) <= AimAssist.CONE:
			velocity = to_trap.normalized() * velocity.length()
	_push = velocity.normalized() * _push.length()
	rotation = velocity.angle() - PI / 2.0


func _returned() -> bool:
	if not is_instance_valid(trap): return false
	if velocity.normalized().dot(_launch_direction) > -0.99: return false
	return (global_position - trap.spawn_position()).dot(velocity) >= 0.0


func _hit() -> void:
	velocity = Vector2.ZERO
	set_deferred(&"monitoring", false)
	queue_free()


func _is_world(body: Node2D) -> bool:
	if body is TileMapLayer: return true
	if body is PhysicsBody2D: return body.get_collision_layer_value(WORLD_LAYER)
	return false


func _on_area_entered(area: Area2D) -> void:
	if not area is HurtboxComponent: return
	var hurtbox := area as HurtboxComponent
	var player := area.get_parent() as Player
	if _deflected and not player: return
	if hurtbox.shield_component and hurtbox.shield_component.active:
		hurtbox.damage(0.0)
		_deflect(area)
		return
	var target := area.get_parent()
	if player:
		hurtbox.damage(damage)
		player.knock_back(_push)
	elif target is EnemyNew:
		hurtbox.damage(damage)
		target.push(_push)
	_hit()


func _on_body_entered(body: Node2D) -> void:
	if _is_world(body): _hit()
