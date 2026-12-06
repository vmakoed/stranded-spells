class_name SpellAreaBurst
extends Area2D


enum State { IDLE, PREVIEW, BURSTING, SPENT }


const FILL_TEXTURE_RADIUS = 64.0
const MANIFEST_DURATION = 0.2
const DISMISS_DURATION = 0.15
const PULSE_PERIOD = 1.0
const PULSE_SCALE = 1.06
const RELEASE_FLASH_DURATION = 0.12
const RELEASE_FLASH_SCALE = 1.15
const WAVE_DURATION = 0.25
const WAVE_FADE_DURATION = 0.15
const HIT_PAD = 8.0
const BASE_RADIUS = 44.0
const FLASH_TEXTURE_RADIUS = 32.0
const FLASH_SIZE = 0.8
const FLASH_GROW = 0.06
const FLASH_FADE = 0.15
const WAVE_WIDTH_START = 6.0
const WAVE_WIDTH_END = 1.0
const WAVE_SEGMENTS = 48
const RING_WIDTH = 1.0
const LIGHT_ENERGY = 2.5
const LIGHT_PEAK = 0.04
const LIGHT_FADE = 0.25
const SPARK_WHITE = 0.5


var state := State.IDLE
var damage := 0.0
var stun := 0.0
var radius := 0.0
var _wave_radius := 0.0
var _wave_width := 0.0
var _wave_alpha := 0.0
var _color := Color(0.5, 0.72, 0.78)
var _hit: Array[int] = []
var _tween: Tween


@onready var visual: Node2D = %Visual
@onready var ring: Node2D = $Visual/Ring
@onready var burst: CPUParticles2D = %Burst
@onready var embers: CPUParticles2D = %Embers
@onready var flash: Sprite2D = %Flash
@onready var light: PointLight2D = %Light
@onready var shockwave: Node2D = %Shockwave
@onready var _spark_velocity := Vector2(burst.initial_velocity_min, burst.initial_velocity_max)
@onready var _ember_velocity := Vector2(embers.initial_velocity_min, embers.initial_velocity_max)


func _ready() -> void:
	radius = (%CollisionShape2D.shape as CircleShape2D).radius
	shockwave.draw.connect(_draw_shockwave)
	ring.draw.connect(_draw_ring)
	_scale_visuals()
	_apply_color()


func set_radius(value: float) -> void:
	radius = value
	var shape := CircleShape2D.new()
	shape.radius = value
	%CollisionShape2D.shape = shape
	_scale_visuals()


func _scale_visuals() -> void:
	$Visual/Fill.scale = Vector2.ONE * (radius / FILL_TEXTURE_RADIUS)
	ring.queue_redraw()
	var k := radius / BASE_RADIUS
	burst.initial_velocity_min = _spark_velocity.x * k
	burst.initial_velocity_max = _spark_velocity.y * k
	embers.initial_velocity_min = _ember_velocity.x * k
	embers.initial_velocity_max = _ember_velocity.y * k
	embers.emission_sphere_radius = radius * 0.2


func tint(color: Color) -> void:
	for sprite: CanvasItem in [$Visual/Fill, ring]:
		sprite.modulate = Color(color, sprite.modulate.a)
	_color = color
	_apply_color()


func _apply_color() -> void:
	flash.modulate = _color.lerp(Color.WHITE, SPARK_WHITE)
	burst.color = _color.lerp(Color.WHITE, SPARK_WHITE)
	embers.color = _color
	light.color = _color


func _physics_process(_delta: float) -> void:
	if state != State.BURSTING: return
	_sweep()


func manifest() -> void:
	if state != State.IDLE: return
	state = State.PREVIEW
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
	_tween.tween_callback(_start_pulse)


func release(damage_value: float, stun_value := 0.0, ignore: Array[Area2D] = []) -> void:
	if state != State.PREVIEW and state != State.IDLE: return
	state = State.BURSTING
	_kill_tween()
	damage = damage_value
	stun = stun_value
	_hit.clear()
	for area in ignore: _hit.append(area.get_instance_id())
	_wave_radius = 0.0
	_wave_width = WAVE_WIDTH_START
	_wave_alpha = 1.0

	burst.restart()
	embers.restart()
	flash.scale = Vector2.ZERO
	flash.modulate.a = 1.0
	flash.show()
	light.energy = 0.0

	_tween = create_tween() \
		.set_parallel(true) \
		.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(visual, "scale", Vector2.ONE * RELEASE_FLASH_SCALE, RELEASE_FLASH_DURATION)
	_tween.tween_property(visual, "modulate:a", 0.0, RELEASE_FLASH_DURATION)
	_tween \
		.tween_method(_set_wave_radius, 0.0, radius, WAVE_DURATION) \
		.set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)
	_tween \
		.tween_method(_set_wave_width, WAVE_WIDTH_START, WAVE_WIDTH_END, WAVE_DURATION + WAVE_FADE_DURATION)
	_tween \
		.tween_method(_set_wave_alpha, 1.0, 0.0, WAVE_FADE_DURATION) \
		.set_delay(WAVE_DURATION)
	_tween \
		.tween_property(flash, "scale", Vector2.ONE * (radius * FLASH_SIZE / FLASH_TEXTURE_RADIUS), FLASH_GROW) \
		.set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT)
	_tween \
		.tween_property(flash, "modulate:a", 0.0, FLASH_FADE) \
		.set_delay(FLASH_GROW)
	_tween.tween_property(light, "energy", LIGHT_ENERGY, LIGHT_PEAK)
	_tween \
		.tween_property(light, "energy", 0.0, LIGHT_FADE) \
		.set_delay(LIGHT_PEAK)
	_tween.finished.connect(_finish)

	_sweep()


func dismiss() -> void:
	if state != State.PREVIEW: return
	state = State.SPENT
	_kill_tween()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(visual, "scale", Vector2.ZERO, DISMISS_DURATION)
	_tween.tween_property(visual, "modulate:a", 0.0, DISMISS_DURATION)
	_tween.finished.connect(queue_free)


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


func _set_wave_radius(value: float) -> void:
	_wave_radius = value
	shockwave.queue_redraw()


func _set_wave_width(value: float) -> void:
	_wave_width = value
	shockwave.queue_redraw()


func _set_wave_alpha(value: float) -> void:
	_wave_alpha = value
	shockwave.queue_redraw()


func _draw_ring() -> void:
	ring.draw_arc(Vector2.ZERO, radius, 0.0, TAU, WAVE_SEGMENTS, Color.WHITE, RING_WIDTH)


func _draw_shockwave() -> void:
	if state != State.BURSTING or _wave_radius <= 0.0: return
	var color := Color(_color.lerp(Color.WHITE, SPARK_WHITE), _wave_alpha)
	shockwave.draw_arc(Vector2.ZERO, _wave_radius, 0.0, TAU, WAVE_SEGMENTS, color, _wave_width)


func _sweep() -> void:
	for area in get_overlapping_areas():
		if area is not HurtboxComponent: continue
		var id := area.get_instance_id()
		if id in _hit: continue
		if global_position.distance_to(area.global_position) > _wave_radius + HIT_PAD: continue
		area.damage(damage, stun)
		_hit.append(id)


func _finish() -> void:
	if state != State.BURSTING: return
	_wave_radius = radius
	_sweep()
	state = State.SPENT
	set_deferred(&"monitoring", false)
	visual.hide()
	flash.hide()
	light.energy = 0.0
	shockwave.queue_redraw()
	await get_tree().create_timer(maxf(burst.lifetime, embers.lifetime) + 0.1).timeout
	if is_inside_tree(): queue_free()


func _kill_tween() -> void:
	if _tween: _tween.kill()
	_tween = null
