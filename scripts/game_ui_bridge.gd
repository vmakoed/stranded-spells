extends Node

@warning_ignore("unused_signal")
signal health_changed
@warning_ignore("unused_signal")
signal room_changed
@warning_ignore("unused_signal")
signal spell_unlocked
@warning_ignore("unused_signal")
signal spell_reset()
@warning_ignore("unused_signal")
signal spell_unequipped(slot: int)
@warning_ignore("unused_signal")
signal spell_equipped(slot: int, spell: CastInputPanel.Spell)
@warning_ignore("unused_signal")
signal spell_drawn(slot: int, spell: CastInputPanel.Spell)
@warning_ignore("unused_signal")
signal spell_casted(slot: int, spell: CastInputPanel.Spell)
@warning_ignore("unused_signal")
signal cast_cooldown_started(slot: int, duration: float)
@warning_ignore("unused_signal")
signal spell_sequence_changed(sequence: Array[StringName])
@warning_ignore("unused_signal")
signal glyph_pen_changed(pen: Vector2, active: bool)
@warning_ignore("unused_signal")
signal cast_mode_changed(active: bool, slot: int)
@warning_ignore("unused_signal")
signal spells_changed(spells: Array[CastInputPanel.Spell])
@warning_ignore("unused_signal")
signal player_alive_changed(alive: bool)
@warning_ignore("unused_signal")
signal level_ready

@warning_ignore("unused_signal")
signal reveal_changed(active: bool)


var reveal_active := false
var _reveal_timer: SceneTreeTimer


func set_reveal(active: bool, duration := 0.0) -> void:
	var timed := active and duration > 0.0
	if reveal_active == active and not timed: return
	reveal_active = active
	_reveal_timer = null
	if timed:
		var timer := get_tree().create_timer(duration, false)
		_reveal_timer = timer
		timer.timeout.connect(func():
			if _reveal_timer == timer: set_reveal(false))
	reveal_changed.emit(active)


func reveal_time_left() -> float:
	if _reveal_timer == null: return INF
	return _reveal_timer.time_left
