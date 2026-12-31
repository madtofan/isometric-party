class_name GambitRule
extends Resource
## One FFXII-style Gambit entry: when the condition referenced by
## [member condition_id] holds, the unit performs [member action_id].
## Conditions, actions, and their domains live in the data-driven catalog.

## Disabled rules are skipped during evaluation without being removed.
@export var enabled: bool = true
## Catalog id of the condition that must hold for this rule to fire.
@export var condition_id: String = "cond_enemy_nearest"
## Catalog id of the action to perform when this rule is the first match.
@export var action_id: String = "act_attack"


## Returns an independent copy of this rule.
func duplicate_rule() -> GambitRule:
	var copy: GambitRule = GambitRule.new()
	copy.enabled = enabled
	copy.condition_id = condition_id
	copy.action_id = action_id
	return copy
