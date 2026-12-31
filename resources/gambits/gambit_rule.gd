class_name GambitRule
extends Resource
## One FFXII-style Gambit entry: when [member condition] holds, the unit
## performs [member action] against a target picked by [member target_priority].

enum ConditionType {
	ENEMY_IN_DETECTION_RANGE,
	SELF_IDLE,
}
enum TargetPriority {
	NEAREST,
}
enum ActionType {
	ENGAGE_AND_ATTACK,
	HOLD_POSITION,
}

## Disabled rules are skipped during evaluation without being removed.
@export var enabled: bool = true
## Situation that must hold for this rule to fire.
@export var condition: ConditionType = ConditionType.ENEMY_IN_DETECTION_RANGE
## How the unit chooses a target once [member condition] matches.
@export var target_priority: TargetPriority = TargetPriority.NEAREST
## What the unit does when this rule is the first match in its profile.
@export var action: ActionType = ActionType.ENGAGE_AND_ATTACK


## Returns true when this rule is enabled and its condition holds for the unit.
func matches(has_enemy_in_detection_range: bool, is_idle: bool) -> bool:
	if not enabled:
		return false
	match condition:
		ConditionType.ENEMY_IN_DETECTION_RANGE:
			return has_enemy_in_detection_range
		ConditionType.SELF_IDLE:
			return is_idle
	return false


## Returns an independent copy of this rule.
func duplicate_rule() -> GambitRule:
	var copy: GambitRule = GambitRule.new()
	copy.enabled = enabled
	copy.condition = condition
	copy.target_priority = target_priority
	copy.action = action
	return copy
