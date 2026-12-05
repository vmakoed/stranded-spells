class_name AimAssist
extends RefCounted


const RANGE = 170.0
const CONE = deg_to_rad(35.0)
const DISTANCE_WEIGHT = 0.5
const WORLD_MASK = 1 << 2
const GROUP = &"aim_targets"
const TORCH_GROUP = &"torches"
const TORCH_LOS_MARGIN = 8.0


static func find_target(origin: Vector2, direction: Vector2, space: PhysicsDirectSpaceState2D, group := GROUP) -> Node2D:
	var best: Node2D = null
	var best_score := INF
	for node in _candidates(group):
		var target := _aim_node(node)
		if target == null: continue
		var offset := target.global_position - origin
		var distance := offset.length()
		if distance > RANGE or distance < 0.01: continue
		var angle := absf(direction.angle_to(offset))
		if angle > CONE: continue
		var score := angle / CONE + DISTANCE_WEIGHT * distance / RANGE
		if score >= best_score: continue
		if not _has_line_of_sight(origin, target, node, space): continue
		best = target
		best_score = score
	return best


static func is_valid(target: Node2D) -> bool:
	if not is_instance_valid(target): return false
	if target is Switch: return not (target as Switch).on
	if target is Bell: return true
	var parent := target.get_parent()
	if parent is Torch: return _torch_usable(parent)
	if parent is EnemyNew: return not (parent as EnemyNew).is_dead() and (parent as EnemyNew).aim_node() == target
	if parent is BreakableBox: return not (parent as BreakableBox).is_broken()
	return false


static func _candidates(group: StringName) -> Array[Node]:
	return (Engine.get_main_loop() as SceneTree).get_nodes_in_group(group)


static func _torch_usable(torch: Torch) -> bool:
	return not torch.lit and torch.facing != Torch.Facing.DOWN


static func _aim_node(node: Node) -> Node2D:
	if node is EnemyNew:
		var enemy := node as EnemyNew
		return null if enemy.is_dead() else enemy.aim_node()
	if node is BreakableBox:
		var box := node as BreakableBox
		return null if box.is_broken() else box.hurtbox
	if node is Switch:
		var switch := node as Switch
		return null if switch.on else switch
	if node is Bell:
		return node as Bell
	if node is Torch:
		var torch := node as Torch
		return torch.shape if _torch_usable(torch) else null
	return null


static func _has_line_of_sight(origin: Vector2, target: Node2D, node: Node, space: PhysicsDirectSpaceState2D) -> bool:
	var query := PhysicsRayQueryParameters2D.create(origin, target.global_position, WORLD_MASK)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or hit.collider == node: return true
	return node is Torch and (hit.position as Vector2).distance_to(target.global_position) <= TORCH_LOS_MARGIN
