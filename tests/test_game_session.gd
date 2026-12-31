extends GutTest
## Unit tests for UnitLoadout defaults, GameSession loadout locking, and the
## persistent gold / upgrade-shard counters.

const EXPECTED_PARTY_SIZE: int = 4


func before_each() -> void:
	_remove_save_file()
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)
	GameSession.reset_progress(false)


func after_each() -> void:
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)
	GameSession.reset_progress(false)
	_remove_save_file()


func test_default_loadouts_have_stats_and_sensible_gambits() -> void:
	var loadouts: Array[UnitLoadout] = GameSession.get_loadouts()
	assert_eq(loadouts.size(), EXPECTED_PARTY_SIZE)
	var seen_ids: Array[String] = []
	for index: int in loadouts.size():
		var loadout: UnitLoadout = loadouts[index]
		assert_not_null(loadout, "loadout %d exists" % (index + 1))
		if loadout == null:
			continue
		assert_false(loadout.unit_id.is_empty(), "loadout has a unit_id")
		assert_false(loadout.display_name.is_empty(), "loadout has a display name")
		assert_gt(loadout.max_hp, 0)
		assert_gt(loadout.attack_power, 0)
		assert_false(seen_ids.has(loadout.unit_id), "unit ids are unique")
		seen_ids.append(loadout.unit_id)
		assert_not_null(loadout.gambit_profile, "loadout has a GambitProfile")
		if loadout.gambit_profile == null:
			continue
		var rules: Array[GambitRule] = loadout.gambit_profile.rules
		if index == GameSession.HEALER_INDEX:
			assert_gte(rules.size(), 3, "healer profile has heal + engage + idle")
			if rules.size() >= 3:
				assert_true(rules[0].enabled)
				assert_eq(rules[0].condition_id, "cond_ally_hp_50")
				assert_eq(rules[0].action_id, "act_heal")
				assert_eq(rules[1].condition_id, "cond_enemy_nearest")
				assert_eq(rules[1].action_id, "act_attack")
				assert_eq(rules[2].condition_id, "cond_self_idle")
				assert_eq(rules[2].action_id, "act_hold")
			continue
		assert_gte(rules.size(), 2, "default profile has engage + idle fallback")
		if rules.size() >= 2:
			assert_true(rules[0].enabled)
			assert_eq(rules[0].condition_id, "cond_enemy_nearest")
			assert_eq(rules[0].action_id, "act_attack")
			assert_true(rules[1].enabled)
			assert_eq(rules[1].condition_id, "cond_self_idle")
			assert_eq(rules[1].action_id, "act_hold")


func test_default_loadouts_do_not_share_profile_instances() -> void:
	var first: UnitLoadout = GameSession.get_loadout(0)
	var second: UnitLoadout = GameSession.get_loadout(1)
	assert_not_null(first)
	assert_not_null(second)
	if first == null or second == null:
		return
	assert_ne(first.gambit_profile, second.gambit_profile)
	assert_ne(first.gambit_profile.rules[0], second.gambit_profile.rules[0])
	first.gambit_profile.rules[0].enabled = false
	assert_true(
		second.gambit_profile.rules[0].enabled,
		"editing unit 1 does not mutate unit 2's profile"
	)


func test_lock_loadouts_snapshots_edits_and_ignores_later_changes() -> void:
	var editable: UnitLoadout = GameSession.get_loadout(1)
	assert_not_null(editable)
	if editable == null:
		return
	editable.display_name = "Tester"
	editable.max_hp = 77
	editable.attack_power = 33
	editable.gambit_profile.rules[0].enabled = false
	var extra_rule: GambitRule = GambitRule.new()
	extra_rule.action_id = "act_hold"
	editable.gambit_profile.add_rule(extra_rule)
	watch_signals(GameSession)
	GameSession.lock_loadouts()
	assert_signal_emitted(GameSession, "loadouts_locked")

	var locked: UnitLoadout = GameSession.get_locked_loadout(1)
	assert_not_null(locked)
	if locked == null:
		return
	assert_eq(locked.display_name, "Tester")
	assert_eq(locked.max_hp, 77)
	assert_eq(locked.attack_power, 33)
	assert_false(locked.gambit_profile.rules[0].enabled)
	assert_eq(locked.gambit_profile.rules.size(), 3)
	assert_ne(locked, editable, "locked loadout is a deep copy")
	assert_ne(locked.gambit_profile, editable.gambit_profile)

	editable.display_name = "Changed Later"
	editable.gambit_profile.rules[0].enabled = true
	editable.gambit_profile.remove_rule(2)
	assert_eq(locked.display_name, "Tester", "locked loadout ignores later edits")
	assert_false(locked.gambit_profile.rules[0].enabled)
	assert_eq(locked.gambit_profile.rules.size(), 3)


func test_notify_loadout_changed_emits_index() -> void:
	watch_signals(GameSession)
	GameSession.notify_loadout_changed(2)
	assert_signal_emitted_with_parameters(GameSession, "loadout_changed", [2])
	GameSession.notify_loadout_changed(-1)
	GameSession.notify_loadout_changed(4)
	GameSession.notify_loadout_changed(99)
	assert_signal_emit_count(GameSession, "loadout_changed", 1)


func test_progress_counters_save_and_load_from_save_data_json() -> void:
	watch_signals(GameSession)
	GameSession.set_gold(75)
	assert_signal_emitted_with_parameters(GameSession, "progress_changed", [75, 0])
	GameSession.add_upgrade_shards(4)
	assert_eq(GameSession.get_gold(), 75)
	assert_eq(GameSession.get_upgrade_shards(), 4)
	assert_true(FileAccess.file_exists(GameSession.SAVE_PATH), "save file written")

	var file: FileAccess = FileAccess.open(GameSession.SAVE_PATH, FileAccess.READ)
	assert_not_null(file)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(parsed is Dictionary)
	var data: Dictionary = parsed as Dictionary
	assert_eq(int(data.get("gold", -1)), 75)
	assert_eq(int(data.get("upgrade_shards", -1)), 4)

	GameSession.reset_progress(false)
	assert_eq(GameSession.get_gold(), 0)
	assert_eq(GameSession.get_upgrade_shards(), 0)
	GameSession.load_progress()
	assert_eq(GameSession.get_gold(), 75, "load_progress restores saved gold")
	assert_eq(GameSession.get_upgrade_shards(), 4, "load_progress restores shards")


func test_progress_counters_clamp_negative_values() -> void:
	GameSession.add_gold(10)
	GameSession.add_gold(-50)
	GameSession.add_upgrade_shards(-3)
	assert_eq(GameSession.get_gold(), 0)
	assert_eq(GameSession.get_upgrade_shards(), 0)


func test_missing_save_file_loads_zero_counters() -> void:
	_remove_save_file()
	GameSession.reset_progress(false)
	GameSession.load_progress()
	assert_eq(GameSession.get_gold(), 0)
	assert_eq(GameSession.get_upgrade_shards(), 0)


func test_unlocked_conditions_start_at_starters_and_persist() -> void:
	assert_true(GameSession.is_condition_unlocked("cond_enemy_nearest"))
	assert_true(GameSession.is_condition_unlocked("cond_ally_hp_50"))
	assert_true(GameSession.is_condition_unlocked("cond_self_idle"))
	assert_false(GameSession.is_condition_unlocked("cond_enemy_lowest_hp"))
	assert_false(GameSession.is_condition_unlocked("cond_terrain_hazard"))

	GameSession.unlock_condition("cond_enemy_lowest_hp")
	assert_true(GameSession.is_condition_unlocked("cond_enemy_lowest_hp"))
	assert_true(FileAccess.file_exists(GameSession.SAVE_PATH), "unlock writes save file")
	var file: FileAccess = FileAccess.open(GameSession.SAVE_PATH, FileAccess.READ)
	assert_not_null(file)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(parsed is Dictionary)
	if parsed is Dictionary:
		var data: Dictionary = parsed as Dictionary
		var raw_ids: Array = data.get("unlocked_condition_ids", []) as Array
		assert_true(raw_ids.has("cond_enemy_lowest_hp"), "unlock id saved")
		assert_true(raw_ids.has("cond_enemy_nearest"), "starter id remains saved")

	GameSession.reset_unlocked_conditions_to_starters(false)
	assert_false(GameSession.is_condition_unlocked("cond_enemy_lowest_hp"))
	GameSession.load_progress()
	assert_true(
		GameSession.is_condition_unlocked("cond_enemy_lowest_hp"),
		"load_progress restores unlocked conditions"
	)

	GameSession.unlock_condition("unknown_condition")
	assert_false(GameSession.is_condition_unlocked("unknown_condition"))


func test_unlock_all_conditions_unlocks_entire_catalog() -> void:
	GameSession.unlock_all_conditions()
	for condition_id: String in GambitCatalog.get_condition_ids():
		assert_true(
			GameSession.is_condition_unlocked(condition_id),
			"condition '%s' is unlocked" % condition_id
		)


func _remove_save_file() -> void:
	if FileAccess.file_exists(GameSession.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.SAVE_PATH))
