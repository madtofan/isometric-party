class_name GambitProfile
extends Resource
## Ordered list of Gambit rules evaluated top-to-bottom. The first enabled rule
## whose condition matches wins; when none match the unit falls back to idle.

## Rules in evaluation order.
@export var rules: Array[GambitRule] = []


## Returns the first rule whose condition matches, or null when none match.
func select_rule(has_enemy_in_detection_range: bool, is_idle: bool) -> GambitRule:
	for rule: GambitRule in rules:
		if rule == null:
			continue
		if rule.matches(has_enemy_in_detection_range, is_idle):
			return rule
	return null
