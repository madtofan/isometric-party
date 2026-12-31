class_name UnitLoadout
extends Resource
## Per-member configuration prepared in the Prep Menu and locked into
## [GameSession] before the party enters the dungeon.

## Stable identifier matching the party slot, e.g. "unit_1".
@export var unit_id: String = ""
## Name shown on the Prep Menu character cards.
@export var display_name: String = ""
## Maximum health this unit enters the dungeon with.
@export var max_hp: int = 100
## Attack power applied when this unit attacks.
@export var attack_power: int = 10
## Ordered Gambit rules evaluated top-to-bottom during combat.
@export var gambit_profile: GambitProfile = null


## Returns an independent copy of this loadout, including its Gambit profile.
func duplicate_loadout() -> UnitLoadout:
	var copy: UnitLoadout = UnitLoadout.new()
	copy.unit_id = unit_id
	copy.display_name = display_name
	copy.max_hp = max_hp
	copy.attack_power = attack_power
	if gambit_profile != null:
		copy.gambit_profile = gambit_profile.duplicate_profile()
	return copy
