class_name SpellCircle
extends Control


const GLYPH_COLOR = Color(0.5, 0.72, 0.78)
const COOLDOWN_COLOR = Color(0.0, 0.0, 0.0, 0.6)
const BACKDROP_COLOR = Color(0.0, 0.0, 0.0, 1.0)
const MARKER_OFFSET = 15.5 / 48.0
const MARKER_RADIUS = 5.5 / 48.0
const TEXEL = 1.0 / 48.0
const START_DOT_RADIUS = 1.5 / 48.0
const RING_COLOR = Color(1.0, 1.0, 1.0)
const LOCKED_ALPHA = 0.35
const GROW_TIME = 0.12
const ARC_POINTS = 32
const DIRECTIONS: Dictionary[StringName, Vector2] = {
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.UP]: Vector2.UP,
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.RIGHT]: Vector2.RIGHT,
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.DOWN]: Vector2.DOWN,
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.LEFT]: Vector2.LEFT
}


@export var slot := 0
@export var casting_scale := 2.0
@export var grow_anchor := Vector2(0.5, 1.0)
@export_group("Spell icons")
@export var icon_sacred_flame: Texture2D
@export var icon_word_of_radiance: Texture2D
@export var icon_shield: Texture2D
@export var icon_hand: Texture2D
@export var icon_heal: Texture2D
@export var icon_magic_missile: Texture2D
@export var icon_misty_step: Texture2D
@export var icon_toll_the_dead: Texture2D
@export var icon_reveal: Texture2D
@export var icon_stasis: Texture2D


var _spell: Variant = null
var _sequence: Array[StringName] = []
var _casting := false
var _cooldown := 0.0
var _grow_tween: Tween
var _ring_idle_tint: Color
var _complete := false
var _cooldown_tween: Tween
var _pen := Vector2.ZERO
var _pen_active := false


@onready var circle: Control = %Circle
@onready var backdrop: Control = %Backdrop
@onready var ring: Control = %Ring
@onready var glyph: Control = %Glyph
@onready var spell_icon: TextureRect = %SpellIcon
@onready var cooldown_overlay: Control = %CooldownOverlay
@onready var icon_rows: Dictionary[StringName, GridContainer] = {
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.UP]: %UpIcons,
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.RIGHT]: %RightIcons,
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.DOWN]: %DownIcons,
	CastInputPanel.SPELL_ACTIONS[CastInputPanel.SpellDirection.LEFT]: %LeftIcons
}


func _ready() -> void:
	_ring_idle_tint = ring.modulate
	backdrop.draw.connect(_draw_backdrop)
	ring.draw.connect(_draw_ring)
	glyph.draw.connect(_draw_glyph)
	cooldown_overlay.draw.connect(_draw_cooldown)
	circle.resized.connect(_layout)
	GameUIBridge.spells_changed.connect(_on_spells_changed)
	GameUIBridge.spell_equipped.connect(_on_spell_equipped)
	GameUIBridge.spell_drawn.connect(_on_spell_drawn)
	GameUIBridge.spell_unequipped.connect(_on_spell_unequipped)
	GameUIBridge.spell_reset.connect(_on_spell_reset)
	GameUIBridge.cast_cooldown_started.connect(_on_cast_cooldown_started)
	GameUIBridge.cast_mode_changed.connect(_on_cast_mode_changed)
	GameUIBridge.spell_sequence_changed.connect(_on_spell_sequence_changed)
	GameUIBridge.glyph_pen_changed.connect(_on_glyph_pen_changed)
	GameUIBridge.level_ready.connect(_stop_cooldown)
	_on_spells_changed(CastInputPanel.known_spells)
	_show_spell(null)
	_refresh_icons()


func _on_spells_changed(spells: Array[CastInputPanel.Spell]) -> void:
	modulate.a = 1.0 if slot < spells.size() else LOCKED_ALPHA


func _on_spell_equipped(equipped_slot: int, spell: CastInputPanel.Spell) -> void:
	if equipped_slot == slot: _show_spell(spell)


func _on_spell_drawn(drawn_slot: int, spell: CastInputPanel.Spell) -> void:
	if drawn_slot != slot: return
	_stop_cooldown()
	_show_spell(spell)


func _on_spell_unequipped(unequipped_slot: int) -> void:
	if unequipped_slot != slot: return
	_stop_cooldown()
	_show_spell(null)


func _on_spell_reset() -> void:
	_stop_cooldown()
	_show_spell(null)


func _on_cast_cooldown_started(cooldown_slot: int, duration: float) -> void:
	if cooldown_slot != slot: return
	_stop_cooldown()
	_cooldown_tween = create_tween()
	_cooldown_tween.tween_method(_set_cooldown, 1.0, 0.0, duration)


func _on_cast_mode_changed(active: bool, cast_slot: int) -> void:
	var casting := active and cast_slot == slot
	if casting == _casting: return
	_casting = casting
	if _grow_tween: _grow_tween.kill()
	_grow_tween = create_tween()
	_grow_tween.tween_method(_set_grow, circle.scale.x, casting_scale if casting else 1.0, GROW_TIME)
	_refresh_icons()


func _on_spell_sequence_changed(sequence: Array[StringName]) -> void:
	_sequence = sequence.duplicate()
	_refresh_icons()


func _on_glyph_pen_changed(pen: Vector2, active: bool) -> void:
	_pen = pen
	_pen_active = active
	glyph.queue_redraw()


func _show_spell(spell: Variant) -> void:
	_spell = spell
	_update_center()
	glyph.queue_redraw()


func _update_center() -> void:
	var complete: Variant = CastInputPanel.find_complete_spell(_sequence) if _casting else null
	if _casting: _complete = complete != null
	ring.modulate = _ring_idle_tint if complete == null else GLYPH_COLOR
	var shown: Variant = complete if _casting else _spell
	spell_icon.texture = null if shown == null else _icon(shown)
	cooldown_overlay.visible = not _casting


func _stop_cooldown() -> void:
	if _cooldown_tween: _cooldown_tween.kill()
	_set_cooldown(0.0)


func _set_cooldown(value: float) -> void:
	_cooldown = value
	cooldown_overlay.queue_redraw()


func _set_grow(value: float) -> void:
	circle.scale = Vector2(value, value)
	backdrop.queue_redraw()
	_layout()


func _refresh_icons() -> void:
	for action in icon_rows:
		var spells: Array[CastInputPanel.Spell] = []
		if _casting: spells = CastInputPanel.spells_for_next_action(_sequence, action)
		var rects := icon_rows[action].get_children()
		for index in rects.size():
			var rect: TextureRect = rects[index]
			rect.visible = index < spells.size()
			if rect.visible: rect.texture = _icon(spells[index])
	_update_center()
	_layout()
	glyph.queue_redraw()


func _layout() -> void:
	circle.pivot_offset = circle.size * grow_anchor
	var inverse := Vector2.ONE / circle.scale
	spell_icon.pivot_offset = spell_icon.size * 0.5
	spell_icon.scale = Vector2.ONE if _complete else inverse
	for action in icon_rows:
		var row := icon_rows[action]
		row.reset_size()
		row.pivot_offset = row.size * 0.5
		row.position = _marker(action) - row.size * 0.5
		row.scale = inverse


func _marker(action: StringName) -> Vector2:
	return circle.size * 0.5 + DIRECTIONS[action] * circle.size.x * MARKER_OFFSET


func _glyph_sequence() -> Array:
	if _casting: return _sequence
	if _spell == null: return []
	return CastInputPanel.SPELL_SEQUENCES.get(_spell, [])


func _draw_backdrop() -> void:
	var grow := inverse_lerp(1.0, casting_scale, circle.scale.x) if casting_scale > 1.0 else 0.0
	if grow <= 0.0: return
	var color := BACKDROP_COLOR
	color.a *= grow
	backdrop.draw_circle(backdrop.size * 0.5, backdrop.size.x * 0.5, color)


func _draw_ring() -> void:
	var width := ring.size.x * TEXEL
	var center := ring.size * 0.5
	ring.draw_arc(center, (ring.size.x - width) * 0.5, 0.0, TAU, ARC_POINTS * 2, RING_COLOR, width)
	for action in DIRECTIONS:
		ring.draw_arc(_marker(action), ring.size.x * MARKER_RADIUS, 0.0, TAU, ARC_POINTS, RING_COLOR, width)


func _draw_glyph() -> void:
	var sequence := _glyph_sequence()
	var radius := circle.size.x * MARKER_RADIUS
	var width := circle.size.x * TEXEL
	if not sequence.is_empty():
		glyph.draw_circle(_marker(sequence[0]), circle.size.x * START_DOT_RADIUS, GLYPH_COLOR)
	for action in sequence:
		glyph.draw_arc(_marker(action), radius, 0.0, TAU, ARC_POINTS, GLYPH_COLOR, width)
	for index in sequence.size() - 1:
		var from := _marker(sequence[index])
		var to := _marker(sequence[index + 1])
		var step := (to - from).normalized() * radius
		glyph.draw_line(from + step, to - step, GLYPH_COLOR, width)
	if _casting and _pen_active and not sequence.is_empty():
		var from := _marker(sequence.back())
		var to := circle.size * 0.5 + _pen * circle.size.x
		if from.distance_to(to) > radius:
			glyph.draw_line(from + (to - from).normalized() * radius, to, GLYPH_COLOR, width)


func _draw_cooldown() -> void:
	if _cooldown <= 0.0: return
	var center := cooldown_overlay.size * 0.5
	var radius := cooldown_overlay.size.x * 0.5
	var points := PackedVector2Array([center])
	for index in ARC_POINTS + 1:
		var angle := -PI * 0.5 + TAU * _cooldown * index / ARC_POINTS
		points.append(center + Vector2.from_angle(angle) * radius)
	cooldown_overlay.draw_colored_polygon(points, COOLDOWN_COLOR)


func _icon(spell: CastInputPanel.Spell) -> Texture2D:
	match spell:
		CastInputPanel.Spell.ATTACK_TARGET: return icon_sacred_flame
		CastInputPanel.Spell.ATTACK_AREA: return icon_word_of_radiance
		CastInputPanel.Spell.HAND: return icon_hand
		CastInputPanel.Spell.SHIELD: return icon_shield
		CastInputPanel.Spell.HEAL: return icon_heal
		CastInputPanel.Spell.MAGIC_MISSILE: return icon_magic_missile
		CastInputPanel.Spell.MISTY_STEP: return icon_misty_step
		CastInputPanel.Spell.TAKEDOWN: return icon_toll_the_dead
		CastInputPanel.Spell.REVEAL: return icon_reveal
		CastInputPanel.Spell.STASIS: return icon_stasis
	return null
