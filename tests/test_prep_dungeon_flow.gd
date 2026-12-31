extends GutTest
## Integration tests verifying PartyManager initializes spawned units from the
## locked GameSession loadouts and executes the configured Gambit rules.

const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const OVERRIDES_PATH: String = "user://tuning_overrides.json"
const UNIT_COUNT: int = 4

var _main: PartyManager = null
var _units: Array[Unit] = []


func before_each() -> void:
	_remove_file(OVERRIDES_PATH)
	_remove_file(GameSession.SAVE_PATH)
	TuningRegistry.reset_to_defaults()
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)


func after_each() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	_main = null
	_units.clear()
	_remove_file(OVERRIDES_PATH)
	_remove_file(GameSession.SAVE_PATH)
	TuningRegistry.reset_to_defaults()
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)
	GameSession.reset_progress(false)


func test_party_manager_applies_locked_loadouts_and_custom_gambits() -> void:
	var custom: UnitLoadout = GameSession.get_loadout(1)
	custom.display_name = "Locked Tester"
	custom.max_hp = 77
	custom.attack_power = 33
	var disabled_profile: GambitProfile = GambitProfile.new()
	var disabled_rule: GambitRule = GambitRule.new()
	disabled_rule.enabled = false
	disabled_profile.add_rule(disabled_rule)
	custom.gambit_profile = disabled_profile
	# Edit after locking to prove the dungeon only reads the locked snapshot.
	GameSession.lock_loadouts()
	custom.display_name = "Edited After Lock"
	custom.gambit_profile = null

	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	for index: int in UNIT_COUNT:
		_units.append(_main.get_node("Units/Unit%d" % (index + 1)) as Unit)
	await _wait_physics_frames(5)

	var unit: Unit = _units[1]
	var locked: UnitLoadout = GameSession.get_locked_loadout(1)
	assert_eq(unit.get_unit_id(), locked.unit_id)
	assert_eq(unit.get_display_name(), "Locked Tester")
	assert_eq(unit.get_max_hp(), 77)
	assert_eq(unit.get_attack_power(), 33)
	assert_eq(unit.gambit_profile, locked.gambit_profile)
	assert_eq(unit.gambit_profile.rules.size(), 1)
	assert_false(unit.gambit_profile.rules[0].enabled)
	assert_eq(_units[0].get_display_name(), GameSession.get_locked_loadout(0).display_name)

	TuningRegistry.set_value("unit.move_speed", 12.0)
	TuningRegistry.set_value("party.leash_range", 35.0)
	TuningRegistry.set_value("unit.detection_range", 17.0)
	await _wait_physics_frames(240)
	assert_gt(_units[0].get_attack_pulse_count(), 0, "default unit attacks the dummy")
	assert_eq(_units[1].get_attack_pulse_count(), 0, "locked disabled rule never attacks")
	assert_null(_units[1].get_gambit_target(), "locked disabled rule never targets")


func test_locked_profile_with_only_hold_rule_keeps_unit_from_attacking() -> void:
	var custom: UnitLoadout = GameSession.get_loadout(2)
	var hold_profile: GambitProfile = GambitProfile.new()
	var hold_rule: GambitRule = GambitRule.new()
	hold_rule.condition_id = "cond_enemy_nearest"
	hold_rule.action_id = "act_hold"
	hold_profile.add_rule(hold_rule)
	custom.gambit_profile = hold_profile
	GameSession.lock_loadouts()

	_main = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(_main)
	for index: int in UNIT_COUNT:
		_units.append(_main.get_node("Units/Unit%d" % (index + 1)) as Unit)
	TuningRegistry.set_value("unit.move_speed", 12.0)
	TuningRegistry.set_value("party.leash_range", 35.0)
	TuningRegistry.set_value("unit.detection_range", 17.0)
	await _wait_physics_frames(240)
	assert_gt(_units[0].get_attack_pulse_count(), 0)
	assert_eq(_units[2].get_attack_pulse_count(), 0, "HOLD rule does not attack")
	assert_null(_units[2].get_gambit_target())


func _wait_physics_frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
