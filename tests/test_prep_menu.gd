extends GutTest
## Tests the PrepMenu tabs, Gambit rule editing controls, unlock filtering,
## and HUD retreat button.

const PREP_MENU_SCENE: PackedScene = preload("res://scenes/ui/PrepMenu.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/Main.tscn")
const STARTER_CONDITION_IDS: Array[String] = [
	"cond_enemy_nearest",
	"cond_ally_hp_50",
	"cond_self_idle",
]

var _menu: PrepMenu = null


func before_each() -> void:
	_remove_save_file()
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)
	GameSession.reset_progress(false)
	_menu = PREP_MENU_SCENE.instantiate() as PrepMenu
	add_child_autofree(_menu)


func after_each() -> void:
	GameSession.reset_loadouts_to_defaults()
	GameSession.reset_unlocked_conditions_to_starters(false)
	GameSession.reset_progress(false)
	_remove_save_file()


func test_prep_menu_shows_four_touch_friendly_tabs_and_first_character() -> void:
	assert_not_null(_menu)
	assert_eq(_menu.get_selected_character_index(), 0)
	for index: int in 4:
		var button: Button = _menu.get_character_button(index)
		assert_not_null(button, "character tab %d exists" % (index + 1))
		if button == null:
			continue
		assert_true(button.custom_minimum_size.y >= 48.0, "tab is touch-friendly")
		assert_eq(button.mouse_filter, Control.MOUSE_FILTER_STOP)
		var display_name: String = GameSession.get_loadout(index).display_name
		assert_true(button.text.contains(display_name), "tab shows display name")
	var enter_button: Button = _menu.get_enter_dungeon_button()
	assert_not_null(enter_button)
	if enter_button != null:
		assert_eq(enter_button.text, "Enter Dungeon")
		assert_true(enter_button.custom_minimum_size.y >= 48.0)
		assert_eq(enter_button.mouse_filter, Control.MOUSE_FILTER_STOP)
		assert_gt(enter_button.pressed.get_connections().size(), 0)
	var add_button: Button = _menu.get_add_rule_button()
	assert_not_null(add_button)
	if add_button != null:
		assert_true(add_button.custom_minimum_size.y >= 48.0)
		assert_eq(add_button.mouse_filter, Control.MOUSE_FILTER_STOP)
	var debug_button: Button = _menu.get_debug_unlock_all_button()
	assert_not_null(debug_button)
	if debug_button != null:
		assert_eq(debug_button.text, "Debug: Unlock All Conditions")
		assert_true(debug_button.custom_minimum_size.y >= 48.0)
		assert_eq(debug_button.mouse_filter, Control.MOUSE_FILTER_STOP)
		assert_gt(debug_button.pressed.get_connections().size(), 0)
	assert_eq(_menu.get_rule_rows().size(), 2)
	var first_row: GambitRuleRow = _menu.get_rule_row(0)
	assert_not_null(first_row)
	if first_row != null:
		var condition_option: OptionButton = first_row.get_condition_option()
		assert_eq(condition_option.item_count, STARTER_CONDITION_IDS.size())
		for index: int in STARTER_CONDITION_IDS.size():
			assert_eq(
				first_row.get_condition_id_for_item(index),
				STARTER_CONDITION_IDS[index],
				"starter condition %d is listed" % index
			)
		assert_true(
			condition_option.get_item_text(0).contains("[COMMON]"),
			"condition labels include rarity tags"
		)
		assert_eq(first_row.get_action_option().item_count, 2)
		assert_false(first_row.has_method("get_target_priority_option"))
		assert_true(first_row.get_move_up_button().disabled, "first rule cannot move up")
		assert_false(first_row.get_move_down_button().disabled)
		assert_true(first_row.get_enabled_check().custom_minimum_size.y >= 48.0)


func test_character_tabs_switch_selected_loadout_and_rules() -> void:
	var tab_2: Button = _menu.get_character_button(1)
	assert_not_null(tab_2)
	if tab_2 == null:
		return
	tab_2.pressed.emit()
	assert_eq(_menu.get_selected_character_index(), 1)
	var name_label: Label = _menu.get_node("%CharacterNameLabel") as Label
	assert_eq(name_label.text, GameSession.get_loadout(1).display_name)
	var rows: Array[GambitRuleRow] = _menu.get_rule_rows()
	assert_eq(rows.size(), GameSession.get_loadout(1).gambit_profile.rules.size())
	assert_eq(rows[0].get_rule(), GameSession.get_loadout(1).gambit_profile.rules[0])


func test_rule_rows_toggle_condition_and_filter_actions_by_domain() -> void:
	var profile: GambitProfile = GameSession.get_loadout(0).gambit_profile
	var row: GambitRuleRow = _menu.get_rule_row(0)
	assert_not_null(row)
	if row == null:
		return
	var rule: GambitRule = profile.rules[0]
	assert_eq(row.get_rule(), rule)
	assert_eq(rule.condition_id, "cond_enemy_nearest")
	assert_eq(rule.action_id, "act_attack")

	var check: CheckButton = row.get_enabled_check()
	check.button_pressed = false
	assert_false(rule.enabled, "toggle OFF updates the rule")
	check.button_pressed = true
	assert_true(rule.enabled, "toggle ON updates the rule")

	var condition_option: OptionButton = row.get_condition_option()
	var action_option: OptionButton = row.get_action_option()
	assert_eq(
		_find_action_index(action_option, row, "act_attack") >= 0,
		true,
		"ENEMY condition allows attack"
	)
	assert_eq(
		_find_action_index(action_option, row, "act_heal"),
		-1,
		"ENEMY condition hides heal"
	)
	var self_idle_index: int = _find_condition_index(
		condition_option, row, "cond_self_idle"
	)
	assert_gt(self_idle_index, -1, "self idle is unlocked and listed")
	condition_option.select(self_idle_index)
	condition_option.item_selected.emit(self_idle_index)
	assert_eq(rule.condition_id, "cond_self_idle")
	assert_eq(action_option.item_count, 1, "SELF only allows Hold Position")
	assert_eq(row.get_action_id_for_item(0), "act_hold")
	assert_eq(rule.action_id, "act_hold", "incompatible action falls back automatically")

	var ally_index: int = _find_condition_index(
		condition_option, row, "cond_ally_hp_50"
	)
	assert_gt(ally_index, -1, "ally condition is unlocked and listed")
	assert_true(
		condition_option.get_item_text(ally_index).contains("[RARE]"),
		"ally condition shows its rarity tag"
	)
	condition_option.select(ally_index)
	condition_option.item_selected.emit(ally_index)
	assert_eq(rule.condition_id, "cond_ally_hp_50")
	assert_eq(action_option.item_count, 2, "ALLY allows Heal and Hold Position")
	assert_gt(_find_action_index(action_option, row, "act_heal"), -1)
	assert_gt(_find_action_index(action_option, row, "act_hold"), -1)
	var heal_index: int = _find_action_index(action_option, row, "act_heal")
	action_option.select(heal_index)
	action_option.item_selected.emit(heal_index)
	assert_eq(rule.action_id, "act_heal")


func test_condition_dropdown_only_shows_unlocked_and_debug_button_unlocks_all() -> void:
	var row: GambitRuleRow = _menu.get_rule_row(0)
	assert_not_null(row)
	if row == null:
		return
	var condition_option: OptionButton = row.get_condition_option()
	assert_eq(condition_option.item_count, STARTER_CONDITION_IDS.size())
	assert_eq(
		_find_condition_index(condition_option, row, "cond_enemy_lowest_hp"),
		-1,
		"locked rare condition is hidden before unlock"
	)
	assert_eq(
		_find_condition_index(condition_option, row, "cond_terrain_hazard"),
		-1,
		"locked SR condition is hidden before unlock"
	)

	_menu.get_debug_unlock_all_button().pressed.emit()
	assert_true(GameSession.is_condition_unlocked("cond_enemy_lowest_hp"))
	assert_true(GameSession.is_condition_unlocked("cond_terrain_hazard"))
	assert_eq(GameSession.get_unlocked_condition_ids().size(), 5)
	assert_true(FileAccess.file_exists(GameSession.SAVE_PATH), "debug unlock persists")
	var row_after: GambitRuleRow = _menu.get_rule_row(0)
	assert_not_null(row_after)
	if row_after == null:
		return
	var condition_after: OptionButton = row_after.get_condition_option()
	var action_after: OptionButton = row_after.get_action_option()
	assert_eq(condition_after.item_count, 5, "all catalog conditions are now listed")
	var lowest_index: int = _find_condition_index(
		condition_after, row_after, "cond_enemy_lowest_hp"
	)
	assert_gt(lowest_index, -1)
	assert_true(
		condition_after.get_item_text(lowest_index).contains("[RARE]"),
		"unlocked rare condition shows rarity tag"
	)
	condition_after.select(lowest_index)
	condition_after.item_selected.emit(lowest_index)
	assert_eq(row_after.get_rule().condition_id, "cond_enemy_lowest_hp")
	assert_gt(_find_action_index(action_after, row_after, "act_attack"), -1)
	assert_gt(_find_action_index(action_after, row_after, "act_hold"), -1)

	var terrain_index: int = _find_condition_index(
		condition_after, row_after, "cond_terrain_hazard"
	)
	assert_gt(terrain_index, -1)
	assert_true(
		condition_after.get_item_text(terrain_index).contains("[SR]"),
		"unlocked SR condition shows rarity tag"
	)
	condition_after.select(terrain_index)
	condition_after.item_selected.emit(terrain_index)
	assert_eq(row_after.get_rule().condition_id, "cond_terrain_hazard")
	assert_eq(action_after.item_count, 2, "TERRAIN allows Evade and Hold Position")
	assert_gt(_find_action_index(action_after, row_after, "act_evade"), -1)
	assert_gt(_find_action_index(action_after, row_after, "act_hold"), -1)


func test_add_move_remove_rules_reorders_gambit_profile() -> void:
	var profile: GambitProfile = GameSession.get_loadout(0).gambit_profile
	var original_first: GambitRule = profile.rules[0]
	var original_second: GambitRule = profile.rules[1]
	assert_eq(profile.rules.size(), 2)

	_menu.get_add_rule_button().pressed.emit()
	assert_eq(profile.rules.size(), 3)
	assert_eq(_menu.get_rule_rows().size(), 3)
	var added_rule: GambitRule = profile.rules[2]
	assert_not_null(added_rule)
	assert_true(added_rule.enabled)
	assert_eq(added_rule.condition_id, "cond_enemy_nearest")
	assert_eq(added_rule.action_id, "act_attack")

	var last_row: GambitRuleRow = _menu.get_rule_row(2)
	last_row.get_move_up_button().pressed.emit()
	assert_eq(profile.rules[1], added_rule, "added rule moved up one slot")
	assert_eq(profile.rules[0], original_first)
	assert_eq(profile.rules[2], original_second)
	assert_eq(_menu.get_rule_row(0).get_rule(), original_first)
	assert_eq(_menu.get_rule_row(1).get_rule(), added_rule)
	assert_true(_menu.get_rule_row(0).get_move_up_button().disabled)
	assert_true(_menu.get_rule_row(2).get_move_down_button().disabled)

	_menu.get_rule_row(1).get_move_down_button().pressed.emit()
	assert_eq(profile.rules[2], added_rule, "rule moved back down")
	assert_eq(profile.rules[1], original_second)

	_menu.get_rule_row(0).get_remove_button().pressed.emit()
	assert_eq(profile.rules.size(), 2)
	assert_eq(profile.rules[0], original_second)
	assert_eq(_menu.get_rule_rows().size(), 2)


func test_edits_survive_tab_switches_and_lock_with_enter_snapshot() -> void:
	var row: GambitRuleRow = _menu.get_rule_row(0)
	assert_not_null(row)
	if row == null:
		return
	var action_option: OptionButton = row.get_action_option()
	var hold_index: int = _find_action_index(action_option, row, "act_hold")
	assert_gt(hold_index, -1)
	action_option.select(hold_index)
	action_option.item_selected.emit(hold_index)
	_menu.get_character_button(2).pressed.emit()
	_menu.get_character_button(0).pressed.emit()
	assert_eq(
		_menu.get_rule_row(0).get_rule().action_id,
		"act_hold",
		"edit persists when switching away and back"
	)
	var enter_button: Button = _menu.get_enter_dungeon_button()
	assert_not_null(enter_button)
	if enter_button == null:
		return
	var has_enter_handler: bool = false
	for connection: Dictionary in enter_button.pressed.get_connections():
		var callable: Callable = connection["callable"] as Callable
		if callable.get_method() == &"_on_enter_dungeon_pressed":
			has_enter_handler = true
	assert_true(has_enter_handler, "Enter Dungeon button locks and loads the dungeon")

	GameSession.lock_loadouts()
	var locked_rule: GambitRule = GameSession.get_locked_loadout(0).gambit_profile.rules[0]
	assert_eq(locked_rule.action_id, "act_hold")


func test_progress_labels_show_game_session_counters() -> void:
	GameSession.set_gold(42)
	GameSession.set_upgrade_shards(7)
	assert_true(_menu.get_gold_label().text.contains("42"))
	assert_true(_menu.get_shards_label().text.contains("7"))


func test_hud_retreat_button_returns_to_prep_menu() -> void:
	var main: PartyManager = MAIN_SCENE.instantiate() as PartyManager
	add_child_autofree(main)
	var hud: PartyHUD = main.get_node("PartyHUD") as PartyHUD
	assert_not_null(hud)
	if hud == null:
		return
	var retreat_button: Button = hud.get_retreat_button()
	assert_not_null(retreat_button)
	if retreat_button == null:
		return
	assert_eq(retreat_button.text, "Retreat to Prep")
	assert_true(retreat_button.custom_minimum_size.y >= 48.0)
	assert_eq(retreat_button.mouse_filter, Control.MOUSE_FILTER_STOP)
	var has_retreat_handler: bool = false
	for connection: Dictionary in retreat_button.pressed.get_connections():
		var callable: Callable = connection["callable"] as Callable
		if callable.get_method() == &"_on_retreat_pressed":
			has_retreat_handler = true
	assert_true(has_retreat_handler, "Retreat button is wired to return to PrepMenu")
	assert_true(GameSession.has_method("return_to_prep"))


func _find_condition_index(
	option: OptionButton, row: GambitRuleRow, condition_id: String
) -> int:
	for index: int in option.item_count:
		if row.get_condition_id_for_item(index) == condition_id:
			return index
	return -1


func _find_action_index(
	option: OptionButton, row: GambitRuleRow, action_id: String
) -> int:
	for index: int in option.item_count:
		if row.get_action_id_for_item(index) == action_id:
			return index
	return -1


func _remove_save_file() -> void:
	if FileAccess.file_exists(GameSession.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.SAVE_PATH))
