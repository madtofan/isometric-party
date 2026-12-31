class_name GambitProfile
extends Resource
## Ordered list of Gambit rules evaluated top-to-bottom. The first enabled rule
## whose catalog condition matches wins; when none match the unit falls back
## to idle.

## Rules in evaluation order.
@export var rules: Array[GambitRule] = []


## Returns the first enabled rule whose condition matches through
## [param evaluator], or null when none match.
func select_rule(
	evaluator: GambitEvaluator, unit: Node3D, context: Dictionary
) -> GambitRule:
	if evaluator == null:
		return null
	for rule: GambitRule in rules:
		if rule == null or not rule.enabled:
			continue
		var condition: Dictionary = GambitCatalog.get_condition(rule.condition_id)
		if condition.is_empty():
			continue
		var evaluator_key: String = str(condition.get("evaluator", ""))
		if not evaluator.has_evaluator(evaluator_key):
			continue
		if evaluator.evaluate(evaluator_key, condition, unit, context) != null:
			return rule
	return null


## Appends [param rule] to the end of the evaluation order.
func add_rule(rule: GambitRule) -> void:
	if rule == null:
		return
	rules.append(rule)


## Removes the rule at [param index]. Returns true when a rule was removed.
func remove_rule(index: int) -> bool:
	if index < 0 or index >= rules.size():
		return false
	rules.remove_at(index)
	return true


## Moves the rule at [param index] by [param offset] positions in the priority
## order. Returns true when the rule actually moved.
func move_rule(index: int, offset: int) -> bool:
	if index < 0 or index >= rules.size():
		return false
	var target: int = index + offset
	if offset == 0 or target < 0 or target >= rules.size():
		return false
	var rule: GambitRule = rules[index]
	rules.remove_at(index)
	rules.insert(target, rule)
	return true


## Returns an independent copy of this profile and all of its rules.
func duplicate_profile() -> GambitProfile:
	var copy: GambitProfile = GambitProfile.new()
	var copied_rules: Array[GambitRule] = []
	for rule: GambitRule in rules:
		if rule == null:
			continue
		copied_rules.append(rule.duplicate_rule())
	copy.rules = copied_rules
	return copy
