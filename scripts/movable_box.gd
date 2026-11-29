@tool
class_name MovableBox
extends StaticBody2D


enum Facing { RIGHT, DOWN, LEFT, UP }


const BLOCK_MASK := 1 | 4 | 8 | 32
const PIT_LAYER := 64
const QUERY_MARGIN := 1.0
const MAX_STEPS := 64


@export var move_switch: Switch
@export var rotate_switch: Switch
@export var facing := Facing.RIGHT:
	set(value):
		facing = value
		_apply()
@export var tile_size := 16.0
@export var slide_speed := 64.0
@export var save_id := ""


var _busy := false

@onready var _arrow: Sprite2D = %Arrow
@onready var _shape: CollisionShape2D = %CollisionShape2D


func _ready() -> void:
	_apply()
	if Engine.is_editor_hint(): return
	add_to_group("movable_boxes")
	var saved: Variant = GameState.get_flag(self)
	if saved is Array and saved.size() == 2:
		position = saved[0]
		facing = saved[1]
	if is_instance_valid(move_switch):
		move_switch.activated.connect(_on_move)
	if is_instance_valid(rotate_switch):
		rotate_switch.activated.connect(_on_rotate)


func _on_rotate() -> void:
	if _busy:
		rotate_switch.on = false
		return
	turn(1)
	rotate_switch.on = false


func turn(steps: int) -> void:
	facing = posmod(facing + steps, 4) as Facing
	save_state()


func _on_move() -> void:
	if _busy:
		move_switch.on = false
		return
	_busy = true
	await get_tree().physics_frame
	var dir := _direction()
	var steps := 0
	while steps < MAX_STEPS and _is_free(global_position + dir * tile_size * (steps + 1)):
		steps += 1
	if steps == 0:
		_finish_move()
		return
	var distance := tile_size * steps
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, "position", position + dir * distance, distance / slide_speed)
	tween.finished.connect(func() -> void:
		save_state()
		_finish_move())


func _finish_move() -> void:
	_busy = false
	move_switch.on = false


func _is_free(target: Vector2) -> bool:
	var rect := _shape.shape as RectangleShape2D
	var query_shape := RectangleShape2D.new()
	query_shape.size = rect.size - Vector2.ONE * QUERY_MARGIN * 2.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = query_shape
	query.transform = Transform2D(0.0, target + _shape.position)
	query.collision_mask = BLOCK_MASK
	query.exclude = _own_rids()
	var space := get_world_2d().direct_space_state
	return space.intersect_shape(query, 1).is_empty() and not _is_pit(target, space)


func _is_pit(point: Vector2, space: PhysicsDirectSpaceState2D) -> bool:
	for platform in get_tree().get_nodes_in_group("rotating_platforms"):
		var layer := platform.get_node_or_null("TileMapLayer") as TileMapLayer
		if not layer or not layer.tile_set:
			continue
		var data := layer.get_cell_tile_data(layer.local_to_map(layer.to_local(point)))
		if data:
			return _has_pit_collision(layer.tile_set, data)
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = PIT_LAYER
	return not space.intersect_point(query, 1).is_empty()


func _has_pit_collision(tile_set: TileSet, data: TileData) -> bool:
	for i in tile_set.get_physics_layers_count():
		if tile_set.get_physics_layer_collision_layer(i) & PIT_LAYER and data.get_collision_polygons_count(i) > 0:
			return true
	return false


func _own_rids() -> Array[RID]:
	var result: Array[RID] = [get_rid()]
	for node in find_children("*", "CollisionObject2D", true, false):
		result.append((node as CollisionObject2D).get_rid())
	return result


func _direction() -> Vector2:
	return Vector2.RIGHT.rotated(facing * PI / 2.0).round()


func save_state() -> void:
	GameState.set_flag(self, [position, facing])


func _apply() -> void:
	if not is_node_ready(): return
	_arrow.rotation = facing * PI / 2.0
