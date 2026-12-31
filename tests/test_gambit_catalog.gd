extends GutTest
## Deterministic validation for data/gambit_catalog.json and catalog/evaluator wiring.

const CATALOG_PATH: String = "res://data/gambit_catalog.json"
const REQUIRED_CONDITION_FIELDS: Array[String] = [
	"id", "label", "domain", "rarity", "starter_unlocked", "evaluator", "params"
]
const REQUIRED_ACTION_FIELDS: Array[String] = ["id", "label", "allowed_domains"]
const VALID_DOMAINS: Array[String] = ["ENEMY", "ALLY", "TERRAIN", "SELF"]
const VALID_RARITIES: Array[String] = ["COMMON", "RARE", "SR"]
const EXPECTED_EVALUATORS: Array[String] = [
	"enemy_nearest",
	"enemy_lowest_hp",
	"ally_hp_below",
	"terrain_in_hazard",
	"self_idle",
]
const EXPECTED_CONDITION_IDS: Array[String] = [
	"cond_enemy_nearest",
	"cond_enemy_lowest_hp",
	"cond_ally_hp_50",
	"cond_terrain_hazard",
	"cond_self_idle",
]
const EXPECTED_STARTER_IDS: Array[String] = [
	"cond_enemy_nearest",
	"cond_ally_hp_50",
	"cond_self_idle",
]
const EXPECTED_ACTIONS_FOR_DOMAIN: Dictionary = {
	"ENEMY": ["act_attack", "act_hold"],
	"ALLY": ["act_heal", "act_hold"],
	"TERRAIN": ["act_evade", "act_hold"],
	"SELF": ["act_hold"],
}


class MockCombatant:
	extends Node3D

	var hp_ratio: float = 1.0

	func get_hp_ratio() -> float:
		return hp_ratio


func test_every_condition_has_registered_evaluator_and_compatible_action() -> void:
	var data: Dictionary = _load_catalog()
	var conditions: Array = data.get("conditions", []) as Array
	var actions: Array = data.get("actions", []) as Array
	assert_gt(conditions.size(), 0, "catalog defines conditions")
	assert_gt(actions.size(), 0, "catalog defines actions")
	var evaluator: GambitEvaluator = GambitEvaluator.new()
	for raw_action_entry: Variant in actions:
		assert_true(raw_action_entry is Dictionary, "action entry is an object")
		if not (raw_action_entry is Dictionary):
			continue
		var action: Dictionary = raw_action_entry as Dictionary
		var action_id: String = str(action.get("id", ""))
		for field: String in REQUIRED_ACTION_FIELDS:
			assert_true(
				action.has(field), "action '%s' should define '%s'" % [action_id, field]
			)
		var allowed: Variant = action.get("allowed_domains", [])
		assert_true(allowed is Array, "action '%s' allowed_domains is an array" % action_id)
		if allowed is Array:
			assert_gt((allowed as Array).size(), 0, "action '%s' allows a domain" % action_id)
			for raw_domain: Variant in allowed as Array:
				assert_true(
					VALID_DOMAINS.has(str(raw_domain)),
					"action '%s' uses a valid domain" % action_id
				)
	for raw_condition_entry: Variant in conditions:
		assert_true(raw_condition_entry is Dictionary, "condition entry is an object")
		if not (raw_condition_entry is Dictionary):
			continue
		var condition: Dictionary = raw_condition_entry as Dictionary
		var condition_id: String = str(condition.get("id", ""))
		for field: String in REQUIRED_CONDITION_FIELDS:
			assert_true(
				condition.has(field),
				"condition '%s' should define '%s'" % [condition_id, field]
			)
		var domain: String = str(condition.get("domain", ""))
		assert_true(
			VALID_DOMAINS.has(domain), "condition '%s' uses a valid domain" % condition_id
		)
		assert_true(
			VALID_RARITIES.has(str(condition.get("rarity", ""))),
			"condition '%s' uses a valid rarity" % condition_id
		)
		assert_true(
			condition.get("starter_unlocked") is bool,
			"condition '%s' starter_unlocked is bool" % condition_id
		)
		assert_true(
			condition.get("params") is Dictionary,
			"condition '%s' params is a dictionary" % condition_id
		)
		var evaluator_key: String = str(condition.get("evaluator", ""))
		assert_true(
			evaluator.has_evaluator(evaluator_key),
			"condition '%s' evaluator '%s' is registered" % [condition_id, evaluator_key]
		)
		var compatible_actions: Array[String] = []
		for raw_action_candidate: Variant in actions:
			if not (raw_action_candidate is Dictionary):
				continue
			var action_candidate: Dictionary = raw_action_candidate as Dictionary
			var allowed_domains: Array = (
				action_candidate.get("allowed_domains", []) as Array
			)
			if allowed_domains.has(domain):
				compatible_actions.append(str(action_candidate.get("id", "")))
		assert_gt(
			compatible_actions.size(),
			0,
			"condition '%s' domain '%s' has at least one compatible action"
			% [condition_id, domain]
		)


func test_autoload_exposes_conditions_actions_and_domain_filters() -> void:
	assert_eq(GambitCatalog.get_condition_ids(), EXPECTED_CONDITION_IDS)
	var enemy_condition: Dictionary = GambitCatalog.get_condition("cond_enemy_nearest")
	assert_eq(str(enemy_condition.get("domain", "")), "ENEMY")
	assert_eq(str(enemy_condition.get("rarity", "")), "COMMON")
	assert_true(bool(enemy_condition.get("starter_unlocked", false)))
	assert_eq(str(enemy_condition.get("evaluator", "")), "enemy_nearest")

	var ally_condition: Dictionary = GambitCatalog.get_condition("cond_ally_hp_50")
	assert_eq(str(ally_condition.get("domain", "")), "ALLY")
	assert_eq(str(ally_condition.get("rarity", "")), "RARE")
	assert_true(bool(ally_condition.get("starter_unlocked", false)))
	var ally_params: Dictionary = ally_condition.get("params", {}) as Dictionary
	assert_almost_eq(float(ally_params.get("threshold", 0.0)), 0.5, 0.0001)

	var terrain_condition: Dictionary = GambitCatalog.get_condition("cond_terrain_hazard")
	assert_eq(str(terrain_condition.get("domain", "")), "TERRAIN")
	assert_eq(str(terrain_condition.get("rarity", "")), "SR")
	assert_false(bool(terrain_condition.get("starter_unlocked", true)))
	var terrain_params: Dictionary = terrain_condition.get("params", {}) as Dictionary
	assert_almost_eq(float(terrain_params.get("safe_distance", 0.0)), 3.5, 0.0001)

	var lowest_condition: Dictionary = GambitCatalog.get_condition("cond_enemy_lowest_hp")
	assert_eq(str(lowest_condition.get("domain", "")), "ENEMY")
	assert_eq(str(lowest_condition.get("rarity", "")), "RARE")
	assert_false(bool(lowest_condition.get("starter_unlocked", true)))
	assert_eq(str(lowest_condition.get("evaluator", "")), "enemy_lowest_hp")

	var idle_condition: Dictionary = GambitCatalog.get_condition("cond_self_idle")
	assert_eq(str(idle_condition.get("domain", "")), "SELF")
	assert_eq(str(idle_condition.get("rarity", "")), "COMMON")
	assert_true(bool(idle_condition.get("starter_unlocked", false)))

	assert_eq(str(GambitCatalog.get_action("act_hold").get("label", "")), "Hold Position")
	assert_eq(GambitCatalog.get_starter_unlocked_condition_ids(), EXPECTED_STARTER_IDS)
	for domain: String in EXPECTED_ACTIONS_FOR_DOMAIN.keys():
		var expected_ids: Array = EXPECTED_ACTIONS_FOR_DOMAIN[domain] as Array
		var actual_ids: Array[String] = GambitCatalog.get_action_ids_for_domain(domain)
		assert_eq(
			actual_ids.size(), expected_ids.size(), "%s action count" % domain
		)
		for index: int in expected_ids.size():
			assert_eq(
				actual_ids[index], str(expected_ids[index]), "%s action %d" % [domain, index]
			)


func test_evaluator_registry_registers_all_catalog_keys() -> void:
	var evaluator: GambitEvaluator = GambitEvaluator.new()
	var keys: Array[String] = evaluator.get_evaluator_keys()
	for key: String in EXPECTED_EVALUATORS:
		assert_true(evaluator.has_evaluator(key), "evaluator '%s' is registered" % key)
		assert_true(keys.has(key), "evaluator key '%s' is listed" % key)
	assert_false(evaluator.has_evaluator("missing_evaluator"))


func test_evaluators_return_expected_targets_and_domains() -> void:
	var evaluator: GambitEvaluator = GambitEvaluator.new()
	var actor: Node3D = Node3D.new()
	add_child_autofree(actor)
	actor.global_position = Vector3.ZERO

	var near_enemy: MockCombatant = MockCombatant.new()
	add_child_autofree(near_enemy)
	near_enemy.global_position = Vector3(2.0, 0.0, 0.0)
	near_enemy.hp_ratio = 0.8
	var weak_enemy: MockCombatant = MockCombatant.new()
	add_child_autofree(weak_enemy)
	weak_enemy.global_position = Vector3(5.0, 0.0, 0.0)
	weak_enemy.hp_ratio = 0.2
	var enemy_context: Dictionary = {"detected_enemies": [near_enemy, weak_enemy]}

	var nearest_condition: Dictionary = GambitCatalog.get_condition("cond_enemy_nearest")
	var nearest: GambitTarget = evaluator.evaluate(
		"enemy_nearest", nearest_condition, actor, enemy_context
	)
	assert_not_null(nearest)
	if nearest != null:
		assert_eq(nearest.target_node, near_enemy)
		assert_eq(nearest.domain, "ENEMY")
		assert_eq(nearest.target_position, near_enemy.global_position)

	var lowest_condition: Dictionary = GambitCatalog.get_condition("cond_enemy_lowest_hp")
	var lowest: GambitTarget = evaluator.evaluate(
		"enemy_lowest_hp", lowest_condition, actor, enemy_context
	)
	assert_not_null(lowest)
	if lowest != null:
		assert_eq(lowest.target_node, weak_enemy)
		assert_eq(lowest.domain, "ENEMY")

	var ally: MockCombatant = MockCombatant.new()
	add_child_autofree(ally)
	ally.global_position = Vector3(1.0, 0.0, 1.0)
	ally.hp_ratio = 0.4
	var ally_condition: Dictionary = GambitCatalog.get_condition("cond_ally_hp_50")
	var ally_context: Dictionary = {"allies": [actor, ally]}
	var ally_target: GambitTarget = evaluator.evaluate(
		"ally_hp_below", ally_condition, actor, ally_context
	)
	assert_not_null(ally_target)
	if ally_target != null:
		assert_eq(ally_target.target_node, ally)
		assert_eq(ally_target.domain, "ALLY")
	ally.hp_ratio = 0.6
	assert_null(
		evaluator.evaluate("ally_hp_below", ally_condition, actor, ally_context)
	)

	var hazard: Node3D = Node3D.new()
	add_child_autofree(hazard)
	hazard.global_position = Vector3(3.0, 0.0, 0.0)
	var hazard_condition: Dictionary = GambitCatalog.get_condition("cond_terrain_hazard")
	var hazard_context: Dictionary = {"hazards": [hazard]}
	var hazard_target: GambitTarget = evaluator.evaluate(
		"terrain_in_hazard", hazard_condition, actor, hazard_context
	)
	assert_not_null(hazard_target)
	if hazard_target != null:
		assert_eq(hazard_target.target_node, hazard)
		assert_eq(hazard_target.domain, "TERRAIN")
	hazard.global_position = Vector3(4.0, 0.0, 0.0)
	assert_null(
		evaluator.evaluate("terrain_in_hazard", hazard_condition, actor, hazard_context)
	)

	var self_condition: Dictionary = GambitCatalog.get_condition("cond_self_idle")
	assert_not_null(
		evaluator.evaluate("self_idle", self_condition, actor, {"is_idle": true})
	)
	assert_null(
		evaluator.evaluate("self_idle", self_condition, actor, {"is_idle": false})
	)


func _load_catalog() -> Dictionary:
	var file: FileAccess = FileAccess.open(CATALOG_PATH, FileAccess.READ)
	assert_not_null(file, "could not read '%s'" % CATALOG_PATH)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(parsed is Dictionary, "'%s' should contain a JSON object" % CATALOG_PATH)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
