extends Node


signal level_lost
signal level_won(level_path: String)


@export_file("*.tscn") var exit_up_path: String
@export_file("*.tscn") var exit_left_path: String
@export_file("*.tscn") var exit_down_path: String
@export_file("*.tscn") var exit_right_path: String


const SPELL_AREA_DAMAGE = 50.0
const SPELL_HEAL_AMOUNT = 50.0
const SPELL_PROJECTILE_SPEED = 160.0
const SPELL_PROJECTILE_OFFSET = 16.0
const MAGIC_MISSILE_SPEED = 220.0
const HAND_SPEED = 160.0
const HAND_LAUNCH_BIAS = 0.5
const SPELL_MISTY_STEP_DISTANCE = 48.0
const PARRY_DURATION = 0.2
const TAKEDOWN_DAMAGE = 125.0
const TAKEDOWN_SPLASH_DAMAGE = 50.0
const TAKEDOWN_SPLASH_STUN = 15.0
const ARRIVAL_FADE_TIME = 0.5
const TAKEDOWN_QUERY_MASK = 1 << 2 | 1 << 3
const TAKEDOWN_MAX_RESULTS = 64
const BELL_MARK_OFFSET = Vector2(0, -18)
const AIMED_SPELLS: Array[CastInputPanel.Spell] = [
	CastInputPanel.Spell.ATTACK_TARGET,
	CastInputPanel.Spell.MAGIC_MISSILE,
	CastInputPanel.Spell.MISTY_STEP,
	CastInputPanel.Spell.HAND,
	CastInputPanel.Spell.STASIS,
]


@export var projectile_scene := preload("res://scenes/spell_projectile_area.tscn")
@export var area_burst_scene := preload("res://scenes/spell_area_burst.tscn")
@export var heal_scene := preload("res://scenes/spell_heal.tscn")
@export var shield_scene := preload("res://scenes/spell_shield.tscn")
@export var basic_projectile_scene := preload("res://scenes/basic_attack_projectile.tscn")
@export var misty_step_scene := preload("res://scenes/spell_misty_step.tscn")
@export var takedown_scene := preload("res://scenes/spell_takedown.tscn")
@export var hand_scene := preload("res://scenes/hand_projectile.tscn")
@export var bell_mark_scene := preload("res://scenes/bell_mark.tscn")
@export var stasis_scene := preload("res://scenes/spell_stasis.tscn")


@onready var player: Player = %PlayerCharacter
@onready var magic_circle: MagicCircle = %MagicCircleNode


var _preview_spells: Array[Node2D] = [null, null]
var _slot_spells: Array = [null, null]
var _takedown_marks: Dictionary = {}
var _bell_marks: Dictionary = {}
var level_state: LevelState

var player_spawn_up_marker: Marker2D
var player_spawn_right_marker: Marker2D
var player_spawn_down_marker: Marker2D
var player_spawn_left_marker: Marker2D
var player_spawn_center_marker: Marker2D


func _enter_tree() -> void:
	GameUIBridge.set_reveal(false)


func _ready() -> void:
	player.destroyed.connect(func():
		_dismiss_preview_spells()
		level_lost.emit()
	)
	player.fainted.connect(_dismiss_preview_spells)
	GameUIBridge.spell_equipped.connect(_on_spell_equipped)
	GameUIBridge.spell_reset.connect(_on_spell_reset)
	GameUIBridge.spell_unequipped.connect(_on_spell_unequipped)
	GameUIBridge.spell_casted.connect(_on_spell_casted)
	GameUIBridge.spell_sequence_changed.connect(_on_spell_sequence_changed)
	for bell in get_tree().get_nodes_in_group("bells"):
		bell.rung.connect(_on_bell_rung.bind(bell))

	_initialize_markers()
	_position_player()
	GameUIBridge.level_ready.emit()


func _process(_delta: float) -> void:
	for slot in _preview_spells.size():
		var preview := _preview_spells[slot]
		if preview == null: continue
		if not is_instance_valid(player) or not is_instance_valid(preview):
			_preview_spells[slot] = null
			continue
		_place_preview(preview)


func _initialize_markers() -> void:
	player_spawn_up_marker = get_node_or_null("%PlayerSpawnUpMarker")
	player_spawn_right_marker = get_node_or_null("%PlayerSpawnRightMarker")
	player_spawn_down_marker = get_node_or_null("%PlayerSpawnDownMarker")
	player_spawn_left_marker = get_node_or_null("%PlayerSpawnLeftMarker")
	player_spawn_center_marker = get_node_or_null("%PlayerSpawnCenterMarker")


func _position_player() -> void:
	if (GameState.get_checkpoint_level_entry_direction() == GameState.EntryDirection.NONE):
		return

	if player_spawn_up_marker and (GameState.get_checkpoint_level_entry_direction() == GameState.EntryDirection.UP):
		player.global_position = player_spawn_up_marker.global_position

	if player_spawn_right_marker and (GameState.get_checkpoint_level_entry_direction() == GameState.EntryDirection.RIGHT):
		player.global_position = player_spawn_right_marker.global_position

	if player_spawn_down_marker and (GameState.get_checkpoint_level_entry_direction() == GameState.EntryDirection.DOWN):
		player.global_position = player_spawn_down_marker.global_position

	if player_spawn_left_marker and (GameState.get_checkpoint_level_entry_direction() == GameState.EntryDirection.LEFT):
		player.global_position = player_spawn_left_marker.global_position

	if player_spawn_center_marker and (GameState.get_checkpoint_level_entry_direction() == GameState.EntryDirection.CENTER):
		player.global_position = player_spawn_center_marker.global_position
		_fade_in_from_white()


func _fade_in_from_white() -> void:
	var fade := ScreenFade.new()
	fade.color = Color.WHITE
	fade.alpha = 1.0
	add_child(fade)
	fade.fade_to(0.0, ARRIVAL_FADE_TIME).finished.connect(fade.queue_free)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player): return
	for preview in _preview_spells:
		if preview is SpellMistyStep and is_instance_valid(preview):
			preview.global_position = player.blink_destination(SPELL_MISTY_STEP_DISTANCE)
	if CastInputPanel.Spell.TAKEDOWN in _slot_spells:
		_update_takedown_marks()
	elif not _takedown_marks.is_empty():
		_clear_takedown_marks()
	_update_bell_marks()


func _place_preview(preview: Node2D) -> void:
	if preview is SpellProjectile:
		_place_projectile(preview)
	elif preview is SpellMistyStep:
		return
	else:
		preview.global_position = player.global_position


func _setup_projectile() -> SpellProjectile:
	var projectile := projectile_scene.instantiate() as SpellProjectile
	add_child(projectile)
	return projectile


func _setup_hand() -> SpellProjectile:
	var hand := hand_scene.instantiate() as SpellProjectile
	add_child(hand)
	return hand


func _setup_area_burst() -> SpellAreaBurst:
	var burst := area_burst_scene.instantiate() as SpellAreaBurst
	add_child(burst)
	burst.global_position = player.global_position
	return burst


func _setup_takedown_splash() -> SpellAreaBurst:
	var burst := _setup_area_burst()
	burst.set_radius(SpellTakedown.RANGE)
	return burst


func _setup_heal() -> SpellHeal:
	var heal := heal_scene.instantiate() as SpellHeal
	add_child(heal)
	heal.target = player
	heal.global_position = player.global_position
	heal.arrived.connect(_on_heal_arrived)
	return heal


func _setup_shield() -> SpellHeal:
	var shield := shield_scene.instantiate() as SpellHeal
	add_child(shield)
	shield.target = player
	shield.radius = player.shield_radius()
	shield.global_position = player.global_position
	return shield


func _setup_magic_missiles() -> MagicMissileOrbit:
	var orbit := MagicMissileOrbit.new()
	orbit.player = player
	add_child(orbit)
	for i in MagicMissileOrbit.ORB_COUNT:
		var orb := basic_projectile_scene.instantiate() as SpellProjectile
		add_child(orb)
		orbit.add_orb(orb)
		orb.manifest()
	return orbit


func _setup_misty_step() -> SpellMistyStep:
	var step := misty_step_scene.instantiate() as SpellMistyStep
	add_child(step)
	step.global_position = player.global_position
	return step


func _setup_takedown() -> SpellTakedown:
	var bell := takedown_scene.instantiate() as SpellTakedown
	add_child(bell)
	bell.global_position = player.global_position
	return bell


func _spawn_origin() -> Vector2:
	return player.global_position + \
		Vector2(SPELL_PROJECTILE_OFFSET, 0.0).rotated(player.aim_angle)


func _place_projectile(projectile: SpellProjectile) -> void:
	projectile.global_position = _spawn_origin()
	projectile.rotation = player.aim_angle


func _dismiss_preview_spells() -> void:
	for slot in _preview_spells.size(): _dismiss_preview_spell(slot)
	_clear_takedown_marks()


func _update_takedown_marks() -> void:
	for enemy in _takedown_marks.keys():
		var mark: SpellAreaBurst = _takedown_marks[enemy]
		if not is_instance_valid(mark):
			_takedown_marks.erase(enemy)
		elif not is_instance_valid(enemy) or not enemy.is_stunned():
			mark.dismiss()
			_takedown_marks.erase(enemy)
		else:
			mark.global_position = enemy.hurtbox().global_position
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is not EnemyNew or not node.is_stunned() or _takedown_marks.has(node): continue
		var mark := _setup_takedown_splash()
		mark.global_position = node.hurtbox().global_position
		mark.tint(node.stun_color())
		mark.manifest()
		_takedown_marks[node] = mark


func _update_bell_marks() -> void:
	var targets: Array[EnemyNew] = []
	for bell in get_tree().get_nodes_in_group("bells"):
		for enemy in _stunned_targets(_takedown_hits((bell as Node2D).global_position)):
			if enemy not in targets: targets.append(enemy)
	for enemy in _bell_marks.keys():
		var mark: BellMark = _bell_marks[enemy]
		if not is_instance_valid(mark):
			_bell_marks.erase(enemy)
		elif not is_instance_valid(enemy) or enemy not in targets:
			mark.dismiss()
			_bell_marks.erase(enemy)
	for enemy in targets:
		var mark: BellMark = _bell_marks.get(enemy)
		if mark == null:
			mark = bell_mark_scene.instantiate() as BellMark
			add_child(mark)
			mark.manifest()
			_bell_marks[enemy] = mark
		mark.global_position = enemy.global_position + BELL_MARK_OFFSET


func _clear_takedown_marks() -> void:
	for mark in _takedown_marks.values():
		if is_instance_valid(mark): mark.dismiss()
	_takedown_marks.clear()


func _dismiss_preview_spell(slot: int) -> void:
	var preview := _preview_spells[slot]
	_preview_spells[slot] = null
	if preview != null and is_instance_valid(preview): preview.dismiss()


func _take_preview_spell(slot: int) -> Node2D:
	var spell := _preview_spells[slot]
	_preview_spells[slot] = null
	if spell != null and not is_instance_valid(spell): return null
	return spell


func _refresh_aim() -> void:
	player.aim_active = _slot_spells.any(func(spell): return spell != null and spell in AIMED_SPELLS)


func _on_spell_equipped(slot: int, spell: CastInputPanel.Spell) -> void:
	_dismiss_preview_spell(slot)
	_slot_spells[slot] = spell
	_refresh_aim()
	if spell == CastInputPanel.Spell.ATTACK_AREA:
		var burst := _setup_area_burst()
		burst.manifest()
		_preview_spells[slot] = burst
	elif spell == CastInputPanel.Spell.ATTACK_TARGET:
		var projectile := _setup_projectile()
		_place_projectile(projectile)
		projectile.manifest()
		_preview_spells[slot] = projectile
	elif spell == CastInputPanel.Spell.HEAL:
		var heal := _setup_heal()
		heal.manifest()
		_preview_spells[slot] = heal
	elif spell == CastInputPanel.Spell.TAKEDOWN:
		var bell := _setup_takedown()
		bell.manifest()
		_preview_spells[slot] = bell
	elif spell == CastInputPanel.Spell.MAGIC_MISSILE:
		_preview_spells[slot] = _setup_magic_missiles()
	elif spell == CastInputPanel.Spell.MISTY_STEP:
		var step := _setup_misty_step()
		step.manifest()
		_preview_spells[slot] = step


func _on_spell_unequipped(slot: int) -> void:
	_dismiss_preview_spell(slot)
	_slot_spells[slot] = null
	_refresh_aim()


func _on_spell_reset() -> void:
	_slot_spells = [null, null]
	_refresh_aim()
	magic_circle.clear_sequence()
	_dismiss_preview_spells()


func _on_spell_casted(slot: int, spell: CastInputPanel.Spell) -> void:
	if spell == CastInputPanel.Spell.REVEAL:
		GameUIBridge.set_reveal(true, CastInputPanel.SPELL_COOLDOWNS[CastInputPanel.Spell.REVEAL])
		return
	if spell == CastInputPanel.Spell.ATTACK_AREA:
		var burst := _take_preview_spell(slot) as SpellAreaBurst
		if burst == null:
			burst = _setup_area_burst()
		burst.global_position = player.global_position
		burst.release(SPELL_AREA_DAMAGE)
		return
	if spell == CastInputPanel.Spell.ATTACK_TARGET:
		var projectile := _take_preview_spell(slot) as SpellProjectile
		if projectile == null:
			projectile = _setup_projectile()
		_place_projectile(projectile)
		projectile.launch(Vector2.from_angle(player.aim_angle), SPELL_PROJECTILE_SPEED)
		return
	if spell == CastInputPanel.Spell.HAND:
		var hand := _take_preview_spell(slot) as SpellProjectile
		if hand == null:
			hand = _setup_hand()
		_place_projectile(hand)
		var direction := Vector2.from_angle(player.aim_angle)
		var space := player.get_world_2d().direct_space_state
		var target := AimAssist.find_target(player.global_position, direction, space)
		if target != null:
			var to_target := hand.global_position.direction_to(target.global_position)
			direction = direction.rotated(direction.angle_to(to_target) * HAND_LAUNCH_BIAS)
		hand.launch(direction, HAND_SPEED)
		hand.homing_target = target
		return
	if spell == CastInputPanel.Spell.HEAL:
		var heal := _take_preview_spell(slot) as SpellHeal
		if heal == null:
			heal = _setup_heal()
		heal.release()
		return
	if spell == CastInputPanel.Spell.SHIELD:
		player.parry(PARRY_DURATION)
		return
	if spell == CastInputPanel.Spell.STASIS:
		var stasis := stasis_scene.instantiate() as SpellStasis
		stasis.position = _spawn_origin()
		add_child(stasis)
		return
	if spell == CastInputPanel.Spell.TAKEDOWN:
		var bell := _take_preview_spell(slot) as SpellTakedown
		if bell: bell.ring()
		_takedown(player.global_position)
		return
	if spell == CastInputPanel.Spell.MISTY_STEP:
		var step := _take_preview_spell(slot) as SpellMistyStep
		if step == null:
			step = _setup_misty_step()
		var origin := player.global_position
		var destination := player.blink_destination(SPELL_MISTY_STEP_DISTANCE)
		player.teleport(destination)
		step.release(origin, destination)
		return
	if spell == CastInputPanel.Spell.MAGIC_MISSILE:
		var orbit := _preview_spells[slot] as MagicMissileOrbit
		if orbit == null or not is_instance_valid(orbit): return
		orbit.launch_front(MAGIC_MISSILE_SPEED)
		if orbit.orbs.is_empty():
			_preview_spells[slot] = null
			orbit.queue_free()
		return


func _takedown_hits(origin: Vector2) -> Array[Node]:
	var shape := CircleShape2D.new()
	shape.radius = SpellTakedown.RANGE
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, origin)
	query.collision_mask = TAKEDOWN_QUERY_MASK
	query.collide_with_areas = true
	var hits: Array[Node] = []
	for result in get_viewport().world_2d.direct_space_state.intersect_shape(query, TAKEDOWN_MAX_RESULTS):
		var collider: Node = result.collider
		if collider != null and collider not in hits: hits.append(collider)
	return hits


func _stunned_targets(hits: Array[Node]) -> Array[EnemyNew]:
	var enemies: Array[EnemyNew] = []
	for collider in hits:
		var enemy := collider.get_parent() as EnemyNew
		if collider is HurtboxComponent and enemy != null and enemy.is_stunned() \
				and enemy.hurtbox() == collider and enemy not in enemies:
			enemies.append(enemy)
	return enemies


func _takedown(origin: Vector2) -> void:
	var hits := _takedown_hits(origin)
	var receivers: Array[Node] = []
	for collider in hits:
		if collider is HurtboxComponent and collider.get_parent() is EnemyNew: continue
		if collider.has_method(&"takedown"):
			receivers.append(collider)
	for receiver in receivers:
		receiver.takedown()
	for enemy in _stunned_targets(hits):
		var hurtbox := enemy.hurtbox()
		var splash_origin := hurtbox.global_position
		hurtbox.damage(TAKEDOWN_DAMAGE)
		var burst: SpellAreaBurst = _takedown_marks.get(enemy)
		_takedown_marks.erase(enemy)
		if burst == null or not is_instance_valid(burst):
			burst = _setup_takedown_splash()
		burst.global_position = splash_origin
		burst.release(TAKEDOWN_SPLASH_DAMAGE, TAKEDOWN_SPLASH_STUN, [hurtbox])


func _on_bell_rung(bell: Bell) -> void:
	var origin := bell.global_position
	await get_tree().physics_frame
	_takedown(origin)


func _on_heal_arrived() -> void:
	if not is_instance_valid(player): return
	player.heal(SPELL_HEAL_AMOUNT)


func _on_spell_sequence_changed(sequence: Array[StringName]) -> void:
	magic_circle.set_sequence(sequence)


func _on_enemy_detection_area_body_entered(body: Node2D) -> void:
	if body is not Player: return
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is EnemyNew:
			node.player = player
			node.start_chase()


func _on_win_chest_body_entered(body: Node2D) -> void:
	if body is Player: 
		level_won.emit("res://scenes/game_scene/levels/prototype_large/room_prototype_1.tscn")


func _on_travel_requested(path: String) -> void:
	level_won.emit(path)


func _on_exit_up_area_body_entered(body: Node2D) -> void:
	if (body is Player) and exit_up_path:
		GameState.set_checkpoint_level_entry_direction(GameState.EntryDirection.DOWN)
		level_won.emit(exit_up_path)


func _on_exit_right_area_body_entered(body: Node2D) -> void:
	if (body is Player) and exit_right_path:
		GameState.set_checkpoint_level_entry_direction(GameState.EntryDirection.LEFT)
		level_won.emit(exit_right_path)


func _on_exit_down_area_body_entered(body: Node2D) -> void:
	if (body is Player) and exit_down_path:
		GameState.set_checkpoint_level_entry_direction(GameState.EntryDirection.UP)
		level_won.emit(exit_down_path)


func _on_exit_left_area_body_entered(body: Node2D) -> void:
	if (body is Player) and exit_left_path:
		GameState.set_checkpoint_level_entry_direction(GameState.EntryDirection.RIGHT)
		level_won.emit(exit_left_path)
