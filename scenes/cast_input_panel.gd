@tool
class_name CastInputPanel
extends Control


enum Spell { 
	ATTACK_TARGET, 
	ATTACK_AREA,
	SHIELD,
	HEAL,
	MAGIC_MISSILE,
	MISTY_STEP,
	TAKEDOWN,
	REVEAL,
	HAND,
	STASIS
}
enum SpellDirection { UP, DOWN, LEFT, RIGHT }


const SPELL_LABELS: Dictionary[Spell, String] = {
	Spell.ATTACK_TARGET: "Sacred Flame",
	Spell.ATTACK_AREA: "Word of Radiance",
	Spell.SHIELD: "Shield of Faith",
	Spell.HEAL: "Healing Word",
	Spell.MAGIC_MISSILE: "Magic Missile",
	Spell.MISTY_STEP: "Misty Step",
	Spell.TAKEDOWN: "Toll the Dead",
	Spell.REVEAL: "Reveal",
	Spell.HAND: "Mage Hand",
	Spell.STASIS: "Stasis"
}


const SPELL_ACTIONS: Dictionary[SpellDirection, StringName] = {
	SpellDirection.UP: &"glyph_up",
	SpellDirection.DOWN: &"glyph_down",
	SpellDirection.LEFT: &"glyph_left",
	SpellDirection.RIGHT: &"glyph_right"
}


const SPELL_DIRECTION_LABELS: Dictionary[StringName, String] = {
	SPELL_ACTIONS[SpellDirection.UP]: "X",
	SPELL_ACTIONS[SpellDirection.DOWN]: "B",
	SPELL_ACTIONS[SpellDirection.LEFT]: "Y",
	SPELL_ACTIONS[SpellDirection.RIGHT]: "A"
}


const SPELL_SEQUENCES: Dictionary[Spell, Array] = {
	Spell.ATTACK_TARGET: [
		SPELL_ACTIONS[SpellDirection.DOWN],
		SPELL_ACTIONS[SpellDirection.RIGHT],
		SPELL_ACTIONS[SpellDirection.UP]
	],
	# Spell.ATTACK_AREA: [
	# 	SPELL_ACTIONS[SpellDirection.DOWN],
	# 	SPELL_ACTIONS[SpellDirection.LEFT],
	# 	SPELL_ACTIONS[SpellDirection.UP]
	# ],
	Spell.SHIELD: [
		SPELL_ACTIONS[SpellDirection.DOWN],
		SPELL_ACTIONS[SpellDirection.LEFT],
	],
	Spell.HAND: [
		SPELL_ACTIONS[SpellDirection.LEFT],
		SPELL_ACTIONS[SpellDirection.DOWN]
	],
	# Spell.HEAL: [
	# 	SPELL_ACTIONS[SpellDirection.RIGHT],
	# 	SPELL_ACTIONS[SpellDirection.DOWN],
	# 	SPELL_ACTIONS[SpellDirection.LEFT]
	# ]
	Spell.MAGIC_MISSILE: [
		SPELL_ACTIONS[SpellDirection.LEFT],
		SPELL_ACTIONS[SpellDirection.UP]
	],
	Spell.MISTY_STEP: [
		SPELL_ACTIONS[SpellDirection.RIGHT],
		SPELL_ACTIONS[SpellDirection.UP]
	],
	Spell.TAKEDOWN: [
		SPELL_ACTIONS[SpellDirection.UP],
		SPELL_ACTIONS[SpellDirection.DOWN],
		SPELL_ACTIONS[SpellDirection.RIGHT],
	],
	Spell.REVEAL: [
		SPELL_ACTIONS[SpellDirection.RIGHT],
		SPELL_ACTIONS[SpellDirection.LEFT]
	],
	Spell.STASIS: [
		SPELL_ACTIONS[SpellDirection.DOWN],
		SPELL_ACTIONS[SpellDirection.UP]
	]
}

const CAST_COOLDOWN = 0.3
const SPELL_COOLDOWNS: Dictionary[Spell, float] = {
	Spell.HAND: 1.0,
	Spell.MAGIC_MISSILE: 1.0,
	Spell.MISTY_STEP: 0.5,
	Spell.SHIELD: 0.5,
	Spell.TAKEDOWN: 1.0,
	Spell.REVEAL: 5.0,
	Spell.STASIS: 3.0
}
const SHOT_COOLDOWN = 0.15
const SPELL_CHARGES: Dictionary[Spell, int] = {
	Spell.MAGIC_MISSILE: MagicMissileOrbit.ORB_COUNT,
}

const MOUSE_DRAW_SCALE = 200.0
const PEN_START_DISTANCE = 0.12

const SLOT_COUNT = 2
const HOLD_ACTIONS: Array[StringName] = [&"select_left_spell", &"select_right_spell"]
const FIRE_ACTIONS: Array[StringName] = [&"cast_left_spell", &"cast_right_spell"]
const HOLD_LABELS: Array[String] = ["LB", "RB"]
const FIRE_LABELS: Array[String] = ["LT", "RT"]
const HAND_NAMES: Array[String] = ["left", "right"]


static var known_spells: Array[Spell] = []


var spell_sequence: Array[StringName] = []
var casting := false
var spells_unlocked := false: set = _set_spells_unlocked
var _slot_spells: Array = [null, null]
var _active_slot := 0
var _drawn_this_hold := false
var _alive := true
var _cast_timers: Array[Timer] = []
var _charges: Array[int] = [0, 0]
var _pen := Vector2.ZERO
var _mouse_captured := false
var _saved_mouse := Vector2.ZERO


@onready var button_container: HBoxContainer = %ButtonContainer
@onready var prompt_container_left_spacer: Control = %PromptContainerLeftSpacer
@onready var prompt_container: VBoxContainer = %PromptContainer
@onready var button_container_left_spacer: Control = %ButtonContainerLeftSpacer
@onready var button_box: HBoxContainer = %ButtonBox


func _ready() -> void:
	_clear_spell_sequence()
	button_container_left_spacer.resized.connect(_update_prompt_position)
	if Engine.is_editor_hint(): return
	for slot in SLOT_COUNT:
		var timer := Timer.new()
		timer.one_shot = true
		timer.timeout.connect(_on_cast_timer_timeout.bind(slot))
		add_child(timer)
		_cast_timers.append(timer)
	set_process_input(false)	# locked until a spell is learned
	set_physics_process(false)
	GameUIBridge.spells_changed.connect(_on_spells_changed)
	GameUIBridge.player_alive_changed.connect(_on_player_alive_changed)
	GameUIBridge.level_ready.connect(_on_level_ready)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_EXIT_TREE:
			_set_mouse_captured(false)
		NOTIFICATION_UNPAUSED:
			if not casting: return
			if Input.is_action_pressed(HOLD_ACTIONS[_active_slot]): _set_mouse_captured(true)
			else: _end_casting()


func _set_spells_unlocked(new_value: bool) -> void:
	if new_value == spells_unlocked: return
	spells_unlocked = new_value
	set_process_input(spells_unlocked)
	set_physics_process(spells_unlocked)
	if spells_unlocked:
		_restore_slots()
		for slot in SLOT_COUNT:
			if _cast_timers[slot].is_stopped(): _equip(slot)
		for slot in SLOT_COUNT:
			if _slot_available(slot) and Input.is_action_pressed(HOLD_ACTIONS[slot]): return _begin_casting(slot)
		return
	var was_casting := casting
	casting = false
	_set_mouse_captured(false)
	for timer in _cast_timers: timer.stop()
	_clear_spell_sequence()
	_unequip_all()
	if was_casting: GameUIBridge.cast_mode_changed.emit(false, _active_slot)


func _on_spells_changed(spells: Array[Spell]) -> void:
	known_spells = spells.duplicate()
	for spell in _slot_spells:
		if spell != null and not is_known(spell):
			_unequip_all()
			break
	if not casting: _clear_spell_sequence()
	_refresh_unlock()


func _on_player_alive_changed(alive: bool) -> void:
	_alive = alive
	_refresh_unlock()


func _on_level_ready() -> void:
	for slot in SLOT_COUNT:
		_cast_timers[slot].stop()
		_equip(slot)


func _refresh_unlock() -> void:
	spells_unlocked = not known_spells.is_empty() and _alive


static func is_known(spell: Spell) -> bool:
	return Engine.is_editor_hint() or spell in known_spells


func _slot_available(slot: int) -> bool:
	return slot < known_spells.size()


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint(): return
	for slot in SLOT_COUNT:
		if not _slot_available(slot): continue
		if Input.is_action_just_pressed(HOLD_ACTIONS[slot]):
			_begin_casting(slot)
		elif casting and slot == _active_slot and Input.is_action_just_released(HOLD_ACTIONS[slot]):
			_end_casting()
		if Input.is_action_just_pressed(FIRE_ACTIONS[slot]): _cast_slot(slot)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_cast"):
		_clear_spell_sequence()
		_unequip_all()
		return _save_slots()

	if not casting: return

	var motion := event as InputEventMouseMotion
	if motion and not _drawn_this_hold:
		var from := _pen
		_pen = (_pen + motion.screen_relative / MOUSE_DRAW_SCALE).limit_length(SpellCircle.MARKER_OFFSET)
		return _advance_pen(from)

	for action in SPELL_ACTIONS.values():
		if event.is_action_pressed(action):
			_append_to_spell_sequence(action)


func _advance_pen(from: Vector2) -> void:
	if spell_sequence.is_empty():
		if _pen.length() < PEN_START_DISTANCE: return
		var best: StringName = &""
		var best_dot := -INF
		for action in SpellCircle.DIRECTIONS:
			if spells_for_next_action(spell_sequence, action).is_empty(): continue
			var dot := SpellCircle.DIRECTIONS[action].dot(_pen)
			if dot > best_dot:
				best_dot = dot
				best = action
		if best != &"": return _append_to_spell_sequence(best)
	else:
		var hit: StringName = &""
		var hit_distance := INF
		for action in SpellCircle.DIRECTIONS:
			if action == spell_sequence.back(): continue
			var marker := _pen_marker(action)
			var closest := Geometry2D.get_closest_point_to_segment(marker, from, _pen)
			if closest.distance_to(marker) > SpellCircle.MARKER_RADIUS: continue
			if spells_for_next_action(spell_sequence, action).is_empty(): continue
			if from.distance_to(closest) < hit_distance:
				hit_distance = from.distance_to(closest)
				hit = action
		if hit != &"": return _append_to_spell_sequence(hit)
	_emit_pen()


func _pen_marker(action: StringName) -> Vector2:
	return SpellCircle.DIRECTIONS[action] * SpellCircle.MARKER_OFFSET


func _reset_pen() -> void:
	_pen = Vector2.ZERO if spell_sequence.is_empty() else _pen_marker(spell_sequence.back())
	_emit_pen()


func _emit_pen() -> void:
	if Engine.is_editor_hint(): return
	GameUIBridge.glyph_pen_changed.emit(_pen, casting and not spell_sequence.is_empty() and not _drawn_this_hold)


func _set_mouse_captured(captured: bool) -> void:
	if Engine.is_editor_hint() or captured == _mouse_captured: return
	_mouse_captured = captured
	if captured:
		_saved_mouse = get_tree().root.get_mouse_position()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().root.warp_mouse(_saved_mouse)


func _begin_casting(slot: int) -> void:
	_active_slot = slot
	_drawn_this_hold = false
	casting = true
	_clear_spell_sequence()
	_set_mouse_captured(true)
	GameUIBridge.cast_mode_changed.emit(true, slot)


func _end_casting() -> void:
	var other := (_active_slot + 1) % SLOT_COUNT
	if _slot_available(other) and Input.is_action_pressed(HOLD_ACTIONS[other]): return _begin_casting(other)
	casting = false
	_set_mouse_captured(false)
	_emit_pen()
	GameUIBridge.cast_mode_changed.emit(false, _active_slot)


func _cast_slot(slot: int) -> void:
	var spell = _slot_spells[slot]
	if spell == null: return
	if not _cast_timers[slot].is_stopped(): return
	GameUIBridge.spell_casted.emit(slot, spell)
	_charges[slot] -= 1
	if _charges[slot] > 0: return _cast_timers[slot].start(SHOT_COOLDOWN)
	var cooldown: float = SPELL_COOLDOWNS.get(spell, CAST_COOLDOWN)
	_cast_timers[slot].start(cooldown)
	GameUIBridge.cast_cooldown_started.emit(slot, cooldown)


func _on_cast_timer_timeout(slot: int) -> void:
	if _charges[slot] > 0: return
	_equip(slot)


func _clear_spell_sequence() -> void:
	spell_sequence.clear()
	var spells: Array[Spell] = []
	for spell in SPELL_SEQUENCES:
		if is_known(spell): spells.append(spell)
	_update_prompt(spells)
	_update_button_box()
	if not Engine.is_editor_hint(): GameUIBridge.spell_sequence_changed.emit(spell_sequence)
	_reset_pen()


func _unequip_all() -> void:
	_slot_spells = [null, null]
	if not Engine.is_editor_hint(): GameUIBridge.spell_reset.emit()


func _append_to_spell_sequence(action: StringName) -> void:
	spell_sequence.append(action)

	var spells = _find_matching_spells()
	if spells.is_empty():
		print("spell does not exist")
		spell_sequence.pop_back()
	else:
		_continue_casting(spells)


func _find_matching_spells() -> Array[Spell]:
	var matching_spells: Array[Spell]
	for spell in SPELL_SEQUENCES:
		if not is_known(spell): continue
		var sequence_definition = SPELL_SEQUENCES[spell]
		if _is_spell_matching(sequence_definition): matching_spells.append(spell)
	return matching_spells


func _find_complete_spell() -> Variant:
	return find_complete_spell(spell_sequence)


static func spells_for_next_action(sequence: Array[StringName], action: StringName) -> Array[Spell]:
	var result: Array[Spell] = []
	var sequence_size := sequence.size()
	for spell in SPELL_SEQUENCES:
		if not is_known(spell): continue
		var definition: Array = SPELL_SEQUENCES[spell]
		if definition.size() <= sequence_size: continue
		if definition.slice(0, sequence_size) != sequence: continue
		if definition[sequence_size] == action: result.append(spell)
	return result


static func find_complete_spell(sequence: Array[StringName]) -> Variant:
	for spell in SPELL_SEQUENCES:
		if SPELL_SEQUENCES[spell] == sequence and is_known(spell): return spell
	return null


func _is_spell_matching(spell: Array) -> bool:
	return spell.slice(0, spell_sequence.size()) == spell_sequence


func _continue_casting(spells: Array[Spell]) -> void:
	_update_button_box()
	_update_prompt(spells)
	_check_complete_spell()
	GameUIBridge.spell_sequence_changed.emit(spell_sequence)
	_reset_pen()


func _check_complete_spell() -> void:
	var complete_spell = _find_complete_spell()
	if complete_spell == null or _drawn_this_hold: return
	_drawn_this_hold = true
	if complete_spell == _slot_spells[_active_slot]: return
	var wait := _take_from_other_slot(complete_spell)
	_slot_spells[_active_slot] = complete_spell
	GameUIBridge.spell_drawn.emit(_active_slot, complete_spell)
	_charges[_active_slot] = 0
	var timer := _cast_timers[_active_slot]
	timer.stop()
	if wait > 0.0:
		timer.start(wait)
		GameUIBridge.cast_cooldown_started.emit(_active_slot, wait)
	if timer.is_stopped(): _equip(_active_slot)
	_save_slots()


func _save_slots() -> void:
	if Engine.is_editor_hint(): return
	var names: Array[String] = []
	for spell in _slot_spells:
		names.append("" if spell == null else Spell.find_key(spell))
	GameState.set_equipped_spells(names)


func _restore_slots() -> void:
	var names := GameState.get_equipped_spells()
	_slot_spells = [null, null]
	for slot in mini(names.size(), SLOT_COUNT):
		if not Spell.has(names[slot]) or not _slot_available(slot): continue
		var spell: Spell = Spell[names[slot]]
		if is_known(spell) and not spell in _slot_spells: _slot_spells[slot] = spell


func _take_from_other_slot(spell: Spell) -> float:
	var other := (_active_slot + 1) % SLOT_COUNT
	if _slot_spells[other] != spell: return 0.0
	var timer := _cast_timers[other]
	var wait := 0.0
	if not timer.is_stopped(): wait = timer.time_left
	elif _charges[other] < SPELL_CHARGES.get(spell, 1): wait = SPELL_COOLDOWNS.get(spell, CAST_COOLDOWN)
	_slot_spells[other] = null
	_charges[other] = 0
	timer.stop()
	GameUIBridge.spell_unequipped.emit(other)
	return wait


func _equip(slot: int) -> void:
	if _slot_spells[slot] == null: return
	_charges[slot] = SPELL_CHARGES.get(_slot_spells[slot], 1)
	GameUIBridge.spell_equipped.emit(slot, _slot_spells[slot])


func _update_button_box() -> void:
	for node in button_box.get_children():
		var label: Label = node.get_child(0)
		label.text = ""

	for index in spell_sequence.size():
		var label: Label = button_box.get_child(index).get_child(0)
		label.text = SPELL_DIRECTION_LABELS[spell_sequence[index]]


func _update_prompt(spells: Array[Spell]) -> void:
	for child in prompt_container.get_children(): child.queue_free()
	_update_prompt_text(spells)
	_update_prompt_position()


func _update_prompt_text(spells: Array[Spell]) -> void:
	var sequence_size = spell_sequence.size()

	for spell in spells:
		var sequence_text: String = ""
		if SPELL_SEQUENCES[spell].size() == sequence_size:
			sequence_text += FIRE_LABELS[_active_slot]

		for action in SPELL_SEQUENCES[spell].slice(sequence_size):
			sequence_text += SPELL_DIRECTION_LABELS[action]

		var label := Label.new()
		label.text = "{sequence}: {spell}".format(
			{ "sequence": sequence_text, "spell": SPELL_LABELS[spell] }
		)
		label.add_theme_font_size_override(&"font_size", 32)
		prompt_container.add_child(label)


func _update_prompt_position() -> void:
	var button_separation = button_container.get_theme_constant("separation")
	var horizontal_offset = button_separation + spell_sequence.size() * (button_separation + 80.0)
	prompt_container_left_spacer.custom_minimum_size = Vector2(button_container_left_spacer.size.x + horizontal_offset, 0)
