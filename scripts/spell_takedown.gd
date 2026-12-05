class_name SpellTakedown
extends Node2D


enum State { IDLE, PREVIEW, SPENT, RINGING }


const MANIFEST_DURATION = 0.2
const DISMISS_DURATION = 0.15
const WAVE_COUNT = 3
const WAVE_INTERVAL = 0.1
const WAVE_DURATION = 0.5
const WAVE_WIDTH = 1.0
const WAVE_COLOR = Color.CORNFLOWER_BLUE
const WAVE_SEGMENTS = 48
const RING_SHAKE = 0.25
const RING_SHAKE_STEP = 0.05
const RANGE = 45.0
const RANGE_COLOR = Color.CORNFLOWER_BLUE
const RANGE_WIDTH = 1.0
const RANGE_SEGMENTS = 48


var state := State.IDLE
var _tween: Tween
var _wave_time := -1.0


func _process(delta: float) -> void:
	if _wave_time < 0.0: return
	_wave_time += delta
	queue_redraw()


func _draw() -> void:
	if _wave_time >= 0.0: draw_waves(self, Vector2.ZERO, _wave_time)


static func draw_range(canvas: CanvasItem, center: Vector2) -> void:
	canvas.draw_arc(center, RANGE, 0.0, TAU, RANGE_SEGMENTS, RANGE_COLOR, RANGE_WIDTH, false)


static func draw_waves(canvas: CanvasItem, center: Vector2, time: float) -> void:
	for i in WAVE_COUNT:
		var t := (time - i * WAVE_INTERVAL) / WAVE_DURATION
		if t < 0.0 or t > 1.0: continue
		var radius := RANGE * ease(t, 0.4)
		var color := Color(WAVE_COLOR, 1.0 - t)
		canvas.draw_arc(center, radius, 0.0, TAU, WAVE_SEGMENTS, color, WAVE_WIDTH, false)


func manifest() -> void:
	if state != State.IDLE: return
	state = State.PREVIEW
	queue_redraw()
	_kill_tween()
	modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, MANIFEST_DURATION)


func dismiss() -> void:
	if state != State.PREVIEW: return
	state = State.SPENT
	_kill_tween()
	_vanish()


func ring() -> void:
	if state != State.PREVIEW: return
	state = State.RINGING
	_kill_tween()
	modulate.a = 1.0
	_wave_time = 0.0
	_tween = create_tween()
	_tween.tween_interval(WAVE_INTERVAL * (WAVE_COUNT - 1) + WAVE_DURATION)
	_tween.tween_callback(_vanish)


func _vanish() -> void:
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, DISMISS_DURATION)
	_tween.finished.connect(queue_free)


func _kill_tween() -> void:
	if _tween: _tween.kill()
	_tween = null
