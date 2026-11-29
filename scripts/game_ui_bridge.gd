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
signal spell_casted(slot: int, spell: CastInputPanel.Spell)
@warning_ignore("unused_signal")
signal cast_cooldown_started(slot: int, duration: float)
@warning_ignore("unused_signal")
signal spell_sequence_changed(sequence: Array[StringName])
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


func set_reveal(active: bool) -> void:
	if reveal_active == active: return
	reveal_active = active
	reveal_changed.emit(active)
