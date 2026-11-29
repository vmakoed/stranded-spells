class_name EnemyFlyingAxe
extends EnemyNew


const SPIN_SPEED = 24.0
const BOB_AMPLITUDE = 1.5
const BOB_SPEED = 4.0


var _bob_time := 0.0


func _physics_process(delta: float) -> void:
	super(delta)
	var sprite: AnimatedSprite2D = %Sprite2D
	if _state == State.STUNNED:
		sprite.offset.y = 0.0
		return
	_bob_time += delta * BOB_SPEED
	sprite.offset.y = roundf(sin(_bob_time) * BOB_AMPLITUDE)


func _set_state(new_value: State) -> void:
	if _state == State.ATTACKING and new_value != State.ATTACKING:
		%Sprite2D.rotation = 0.0
	if _state == State.STUNNED and new_value != State.STUNNED:
		%ShieldComponent.disable()
	super(new_value)
	$HitboxComponent.set_deferred("monitoring", new_value == State.ATTACKING)
	if new_value == State.STUNNED:
		%ShieldComponent.activate()


func _attack(delta: float) -> void:
	var sprite: AnimatedSprite2D = %Sprite2D
	sprite.rotation += (-SPIN_SPEED if sprite.flip_h else SPIN_SPEED) * delta
	super(delta)


func _on_health_component_damaged(_value: float) -> void:
	start_chase()
	%StunComponent.stun_now()
	%HealthComponent.reset.call_deferred()


func _on_health_component_health_below_minimum() -> void:
	%HealthComponent.reset()
