class_name GambitEvaluator
extends RefCounted
## Registry mapping catalog evaluator keys to modular condition evaluators.
##
## Every evaluator receives the full condition entry (including its params),
## the acting unit, and an evaluation context dictionary. It returns a
## [GambitTarget] when the condition holds, or null otherwise.

const DOMAIN_ENEMY: String = "ENEMY"
const DOMAIN_ALLY: String = "ALLY"
const DOMAIN_TERRAIN: String = "TERRAIN"
const DOMAIN_SELF: String = "SELF"
const HAZARD_GROUPS: Array[StringName] = [&"terrain_hazards", &"hazards"]
const PARTY_MANAGER_GROUP: StringName = &"party_manager"
const DEFAULT_ALLY_THRESHOLD: float = 0.5
const DEFAULT_SAFE_DISTANCE: float = 3.5

var _evaluators: Dictionary = {}


func _init() -> void:
	_evaluators = {
		"enemy_nearest": Callable(self, "_evaluate_enemy_nearest"),
		"enemy_lowest_hp": Callable(self, "_evaluate_enemy_lowest_hp"),
		"ally_hp_below": Callable(self, "_evaluate_ally_hp_below"),
		"terrain_in_hazard": Callable(self, "_evaluate_terrain_in_hazard"),
		"self_idle": Callable(self, "_evaluate_self_idle"),
	}


## Returns every registered evaluator key.
func get_evaluator_keys() -> Array[String]:
	var keys: Array[String] = []
	for raw_key: Variant in _evaluators.keys():
		keys.append(str(raw_key))
	return keys


## Returns true when [param evaluator_key] has a registered evaluator.
func has_evaluator(evaluator_key: String) -> bool:
	return _evaluators.has(evaluator_key)


## Evaluates [param condition] using the registered [param evaluator_key].
## Returns a [GambitTarget] on match or null when the condition does not hold.
func evaluate(
	evaluator_key: String,
	condition: Dictionary,
	unit: Node3D,
	context: Dictionary = {}
) -> GambitTarget:
	if not _evaluators.has(evaluator_key):
		push_warning("GambitEvaluator: unknown evaluator '%s'." % evaluator_key)
		return null
	var evaluator: Callable = _evaluators[evaluator_key] as Callable
	return evaluator.call(condition, unit, context) as GambitTarget


func _evaluate_enemy_nearest(
	_condition: Dictionary, unit: Node3D, context: Dictionary
) -> GambitTarget:
	var unit_position: Vector3 = _node_position(unit)
	var nearest: Node3D = null
	var nearest_distance: float = INF
	for enemy: Node3D in _get_enemies(unit, context):
		if not _is_living_enemy(enemy):
			continue
		var distance: float = _flat_distance(unit_position, _target_position(enemy))
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = enemy
	if nearest == null:
		return null
	return _make_target(nearest, DOMAIN_ENEMY)


func _evaluate_enemy_lowest_hp(
	_condition: Dictionary, unit: Node3D, context: Dictionary
) -> GambitTarget:
	var unit_position: Vector3 = _node_position(unit)
	var lowest: Node3D = null
	var lowest_ratio: float = INF
	var lowest_distance: float = INF
	for enemy: Node3D in _get_enemies(unit, context):
		if not _is_living_enemy(enemy):
			continue
		var ratio: float = _hp_ratio(enemy)
		var distance: float = _flat_distance(unit_position, _target_position(enemy))
		if (
			ratio < lowest_ratio - 0.0001
			or (is_equal_approx(ratio, lowest_ratio) and distance < lowest_distance)
		):
			lowest = enemy
			lowest_ratio = ratio
			lowest_distance = distance
	if lowest == null:
		return null
	return _make_target(lowest, DOMAIN_ENEMY)


func _evaluate_ally_hp_below(
	condition: Dictionary, unit: Node3D, context: Dictionary
) -> GambitTarget:
	var params: Dictionary = _params(condition)
	var threshold: float = float(params.get("threshold", DEFAULT_ALLY_THRESHOLD))
	var unit_position: Vector3 = _node_position(unit)
	var target: Node3D = null
	var lowest_ratio: float = threshold
	var lowest_distance: float = INF
	for ally: Node3D in _get_allies(unit, context):
		if not _is_valid_node(ally) or ally == unit:
			continue
		if ally.has_method("is_alive") and not bool(ally.call("is_alive")):
			continue
		var ratio: float = _hp_ratio(ally)
		if ratio >= threshold:
			continue
		var distance: float = _flat_distance(unit_position, _target_position(ally))
		if (
			ratio < lowest_ratio - 0.0001
			or (is_equal_approx(ratio, lowest_ratio) and distance < lowest_distance)
		):
			target = ally
			lowest_ratio = ratio
			lowest_distance = distance
	if target == null:
		return null
	return _make_target(target, DOMAIN_ALLY)


func _evaluate_terrain_in_hazard(
	condition: Dictionary, unit: Node3D, context: Dictionary
) -> GambitTarget:
	if not _is_valid_node(unit):
		return null
	var params: Dictionary = _params(condition)
	var safe_distance: float = float(params.get("safe_distance", DEFAULT_SAFE_DISTANCE))
	var unit_position: Vector3 = unit.global_position
	var nearest: Node3D = null
	var nearest_distance: float = INF
	for hazard: Node3D in _get_hazards(unit, context):
		if not _is_valid_node(hazard):
			continue
		var distance: float = _flat_distance(unit_position, _target_position(hazard))
		if distance <= safe_distance and distance < nearest_distance:
			nearest = hazard
			nearest_distance = distance
	if nearest == null:
		return null
	return _make_target(nearest, DOMAIN_TERRAIN)


func _evaluate_self_idle(
	_condition: Dictionary, unit: Node3D, context: Dictionary
) -> GambitTarget:
	if not _is_valid_node(unit):
		return null
	var is_idle: bool = true
	if context.has("is_idle"):
		is_idle = bool(context["is_idle"])
	elif unit.has_method("is_moving"):
		is_idle = not bool(unit.call("is_moving"))
	if not is_idle:
		return null
	return _make_target(unit, DOMAIN_SELF)


func _get_enemies(unit: Node3D, context: Dictionary) -> Array[Node3D]:
	if context.has("detected_enemies"):
		return _to_node3d_array(context["detected_enemies"])
	if _is_valid_node(unit) and unit.has_method("get_detected_enemies"):
		return _to_node3d_array(unit.call("get_detected_enemies"))
	return []


func _get_allies(unit: Node3D, context: Dictionary) -> Array[Node3D]:
	if context.has("allies"):
		return _to_node3d_array(context["allies"])
	var allies: Array[Node3D] = []
	if not _is_valid_node(unit) or not unit.is_inside_tree():
		return allies
	var party_node: Node = unit.get_tree().get_first_node_in_group(PARTY_MANAGER_GROUP)
	if party_node == null or not party_node.has_method("get_units"):
		return allies
	for ally: Node3D in _to_node3d_array(party_node.call("get_units")):
		if ally != unit:
			allies.append(ally)
	return allies


func _get_hazards(unit: Node3D, context: Dictionary) -> Array[Node3D]:
	if context.has("hazards"):
		return _to_node3d_array(context["hazards"])
	var hazards: Array[Node3D] = []
	if not _is_valid_node(unit) or not unit.is_inside_tree():
		return hazards
	for group_name: StringName in HAZARD_GROUPS:
		for node: Node in unit.get_tree().get_nodes_in_group(group_name):
			if node is Node3D:
				var hazard: Node3D = node as Node3D
				if not hazards.has(hazard):
					hazards.append(hazard)
	return hazards


func _params(condition: Dictionary) -> Dictionary:
	var raw: Variant = condition.get("params", {})
	if raw is Dictionary:
		return raw as Dictionary
	return {}


func _make_target(node: Node3D, domain: String) -> GambitTarget:
	return GambitTarget.new(node, _target_position(node), domain)


func _target_position(node: Node3D) -> Vector3:
	if node.has_method("get_target_position"):
		var raw: Variant = node.call("get_target_position")
		if raw is Vector3:
			return raw
	return node.global_position


func _node_position(node: Node3D) -> Vector3:
	if not _is_valid_node(node):
		return Vector3.ZERO
	return node.global_position


func _is_living_enemy(enemy: Node3D) -> bool:
	if not _is_valid_node(enemy):
		return false
	if enemy.is_queued_for_deletion():
		return false
	if enemy.has_method("is_alive"):
		return bool(enemy.call("is_alive"))
	return true


func _is_valid_node(node: Node3D) -> bool:
	return node != null and is_instance_valid(node)


func _to_node3d_array(raw: Variant) -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	if raw is Array:
		for item: Variant in raw as Array:
			if item is Node3D and is_instance_valid(item):
				nodes.append(item as Node3D)
	return nodes


func _hp_ratio(node: Node3D) -> float:
	if node.has_method("get_hp_ratio"):
		return clampf(float(node.call("get_hp_ratio")), 0.0, 1.0)
	var current_hp: float = _read_numeric(
		node, "current_hp", ["get_current_hp", "get_hp"], -1.0
	)
	var max_hp: float = _read_numeric(node, "max_hp", ["get_max_hp"], -1.0)
	if current_hp >= 0.0 and max_hp > 0.0:
		return clampf(current_hp / max_hp, 0.0, 1.0)
	return 1.0


func _read_numeric(
	node: Node3D, property_name: String, methods: Array[String], fallback: float
) -> float:
	for method_name: String in methods:
		if node.has_method(method_name):
			var raw: Variant = node.call(method_name)
			if raw is int or raw is float:
				return float(raw)
	if _has_property(node, property_name):
		var raw_property: Variant = node.get(property_name)
		if raw_property is int or raw_property is float:
			return float(raw_property)
	return fallback


func _has_property(node: Node3D, property_name: String) -> bool:
	for property: Dictionary in node.get_property_list():
		if str(property.get("name", "")) == property_name:
			return true
	return false


func _flat_distance(from: Vector3, to: Vector3) -> float:
	var offset: Vector3 = to - from
	return Vector2(offset.x, offset.z).length()
