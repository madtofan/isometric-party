class_name PrepMenu
extends Control
## Pre-dungeon preparation screen: pick a party member, edit their ordered
## Gambit rules, then lock the loadouts in and enter the dungeon.

const SLOT_COLORS: Array[Color] = [
	Color(0.9, 0.3, 0.28, 1.0),
	Color(0.24, 0.55, 0.95, 1.0),
	Color(0.3, 0.8, 0.42, 1.0),
	Color(0.66, 0.42, 0.92, 1.0),
]
const PANEL_BG_COLOR: Color = Color(0.08, 0.11, 0.17, 0.96)
const PANEL_BORDER_COLOR: Color = Color(0.3, 0.44, 0.66, 0.9)
const TEXT_COLOR: Color = Color(0.9, 0.94, 1.0, 1.0)
const MUTED_TEXT_COLOR: Color = Color(0.66, 0.76, 0.9, 1.0)
const ACCENT_COLOR: Color = Color(1.0, 0.84, 0.35, 1.0)
const ENTER_BG_COLOR: Color = Color(0.16, 0.45, 0.3, 0.98)
const ENTER_BORDER_COLOR: Color = Color(0.48, 0.92, 0.64, 1.0)
const ADD_BG_COLOR: Color = Color(0.16, 0.24, 0.36, 0.96)
const TAB_ACTIVE_BORDER_COLOR: Color = Color(1.0, 0.84, 0.35, 1.0)
const TAB_INACTIVE_BORDER_COLOR: Color = Color(0.16, 0.2, 0.28, 0.95)

var _selected_index: int = 0
var _character_buttons: Array[Button] = []
var _rows: Array[GambitRuleRow] = []

@onready var _character_tabs: HBoxContainer = %CharacterTabs
@onready var _gold_label: Label = %GoldLabel
@onready var _shards_label: Label = %ShardsLabel
@onready var _character_card: PanelContainer = %CharacterCard
@onready var _gambit_panel: PanelContainer = %GambitPanel
@onready var _character_name_label: Label = %CharacterNameLabel
@onready var _character_stats_label: Label = %CharacterStatsLabel
@onready var _gambit_list: VBoxContainer = %GambitList
@onready var _add_rule_button: Button = %AddRuleButton
@onready var _debug_unlock_all_button: Button = %DebugUnlockAllButton
@onready var _status_label: Label = %StatusLabel
@onready var _enter_dungeon_button: Button = %EnterDungeonButton
@onready var _upgrade_attack_button: Button = %UpgradeAttackButton
@onready var _upgrade_hp_button: Button = %UpgradeHpButton
@onready var _upgrade_gear_label: Label = %UpgradeGearLabel


func _ready() -> void:
	_collect_character_buttons()
	_apply_theme()
	_connect_static_buttons()
	if not GameSession.progress_changed.is_connected(_on_progress_changed):
		GameSession.progress_changed.connect(_on_progress_changed)
	if not GameSession.loadout_changed.is_connected(_on_loadout_changed):
		GameSession.loadout_changed.connect(_on_loadout_changed)
	if not GameSession.gear_changed.is_connected(_on_gear_changed):
		GameSession.gear_changed.connect(_on_gear_changed)
	_refresh_progress_labels()
	_refresh_tab_labels()
	select_character(0)


## Selects the party member at [param index] and shows their Gambit rules.
func select_character(index: int) -> void:
	var party_count: int = mini(GameSession.loadouts.size(), GameSession.PARTY_SIZE)
	if party_count <= 0:
		return
	_selected_index = clampi(index, 0, party_count - 1)
	_refresh_tab_styles()
	_refresh_character_card()
	_rebuild_rule_rows()
	_set_status("Editing %s - changes lock in when you enter the dungeon." % _current_name())


## Returns the currently displayed party member index.
func get_selected_character_index() -> int:
	return _selected_index


## Returns the character tab button at [param index], or null when out of range.
func get_character_button(index: int) -> Button:
	if index < 0 or index >= _character_buttons.size():
		return null
	return _character_buttons[index]


## Returns shallow copies of the currently displayed rule rows.
func get_rule_rows() -> Array[GambitRuleRow]:
	var rows_copy: Array[GambitRuleRow] = []
	rows_copy.append_array(_rows)
	return rows_copy


## Returns the rule row at [param index], or null when out of range.
func get_rule_row(index: int) -> GambitRuleRow:
	if index < 0 or index >= _rows.size():
		return null
	return _rows[index]


## Returns the button that appends a new Gambit rule.
func get_add_rule_button() -> Button:
	return _add_rule_button


## Returns the temporary debug button that unlocks every catalog condition.
func get_debug_unlock_all_button() -> Button:
	return _debug_unlock_all_button


## Returns the prominent Enter Dungeon button.
func get_enter_dungeon_button() -> Button:
	return _enter_dungeon_button


## Returns the gold counter label.
func get_gold_label() -> Label:
	return _gold_label


## Returns the upgrade shard counter label.
func get_shards_label() -> Label:
	return _shards_label


## Returns the button that spends shards on Attack Power.
func get_upgrade_attack_button() -> Button:
	return _upgrade_attack_button


## Returns the button that spends shards on Max HP.
func get_upgrade_hp_button() -> Button:
	return _upgrade_hp_button


## Returns the label listing gear equipped on the selected character.
func get_upgrade_gear_label() -> Label:
	return _upgrade_gear_label


## Alias for [method get_upgrade_attack_button].
func get_attack_upgrade_button() -> Button:
	return _upgrade_attack_button


## Alias for [method get_upgrade_hp_button].
func get_hp_upgrade_button() -> Button:
	return _upgrade_hp_button


func _collect_character_buttons() -> void:
	_character_buttons.clear()
	for child: Node in _character_tabs.get_children():
		if child is Button:
			_character_buttons.append(child as Button)
	for index: int in _character_buttons.size():
		var button: Button = _character_buttons[index]
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.focus_mode = Control.FOCUS_ALL
		if not button.pressed.is_connected(_on_character_tab_pressed):
			button.pressed.connect(_on_character_tab_pressed.bind(index))


func _connect_static_buttons() -> void:
	_add_rule_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_add_rule_button.pressed.connect(_on_add_rule_pressed)
	_debug_unlock_all_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_debug_unlock_all_button.pressed.connect(_on_debug_unlock_all_pressed)
	_enter_dungeon_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_enter_dungeon_button.pressed.connect(_on_enter_dungeon_pressed)
	_upgrade_attack_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_upgrade_attack_button.pressed.connect(_on_upgrade_attack_pressed)
	_upgrade_hp_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_upgrade_hp_button.pressed.connect(_on_upgrade_hp_pressed)


func _apply_theme() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_character_card.add_theme_stylebox_override("panel", _make_panel_style())
	_gambit_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_gold_label.add_theme_color_override("font_color", ACCENT_COLOR)
	_shards_label.add_theme_color_override("font_color", ACCENT_COLOR)
	_character_name_label.add_theme_color_override("font_color", TEXT_COLOR)
	_character_stats_label.add_theme_color_override("font_color", MUTED_TEXT_COLOR)
	_status_label.add_theme_color_override("font_color", MUTED_TEXT_COLOR)
	_style_action_button(_add_rule_button, ADD_BG_COLOR, PANEL_BORDER_COLOR)
	_style_action_button(_debug_unlock_all_button, ADD_BG_COLOR, PANEL_BORDER_COLOR)
	_style_action_button(_enter_dungeon_button, ENTER_BG_COLOR, ENTER_BORDER_COLOR)
	_enter_dungeon_button.add_theme_font_size_override("font_size", 20)
	_style_action_button(_upgrade_attack_button, ADD_BG_COLOR, ACCENT_COLOR)
	_style_action_button(_upgrade_hp_button, ADD_BG_COLOR, ACCENT_COLOR)
	_upgrade_attack_button.add_theme_font_size_override("font_size", 15)
	_upgrade_hp_button.add_theme_font_size_override("font_size", 15)
	_upgrade_gear_label.add_theme_color_override("font_color", MUTED_TEXT_COLOR)


func _make_panel_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PANEL_BG_COLOR
	style.border_color = PANEL_BORDER_COLOR
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 8
	return style


func _style_action_button(button: Button, bg_color: Color, border_color: Color) -> void:
	button.add_theme_stylebox_override("normal", _make_button_style(bg_color, border_color, 2))
	button.add_theme_stylebox_override(
		"hover", _make_button_style(bg_color.lightened(0.12), border_color, 2)
	)
	button.add_theme_stylebox_override(
		"pressed", _make_button_style(bg_color.darkened(0.15), border_color, 2)
	)
	button.add_theme_stylebox_override(
		"disabled", _make_button_style(bg_color.darkened(0.35), border_color.darkened(0.4), 2)
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.7, 0.72, 0.76, 0.8))


func _make_button_style(bg_color: Color, border_color: Color, border_width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _refresh_progress_labels() -> void:
	_gold_label.text = "Gold: %d" % GameSession.get_gold()
	_shards_label.text = "Shards: %d" % GameSession.get_upgrade_shards()
	_refresh_upgrade_controls()


func _refresh_tab_labels() -> void:
	for index: int in _character_buttons.size():
		var loadout: UnitLoadout = GameSession.get_loadout(index)
		var display_name: String = "Unit %d" % (index + 1)
		if loadout != null and not loadout.display_name.is_empty():
			display_name = loadout.display_name
		_character_buttons[index].text = "%d  %s" % [index + 1, display_name]


func _refresh_tab_styles() -> void:
	for index: int in _character_buttons.size():
		var button: Button = _character_buttons[index]
		var active: bool = index == _selected_index
		var base: Color = SLOT_COLORS[index % SLOT_COLORS.size()]
		button.set_pressed_no_signal(active)
		button.add_theme_stylebox_override(
			"normal",
			_make_button_style(
				base.darkened(0.45 if not active else 0.15),
				TAB_ACTIVE_BORDER_COLOR if active else TAB_INACTIVE_BORDER_COLOR,
				4 if active else 2
			)
		)
		button.add_theme_stylebox_override(
			"hover",
			_make_button_style(
				base.darkened(0.3 if not active else 0.05),
				TAB_ACTIVE_BORDER_COLOR if active else TAB_INACTIVE_BORDER_COLOR,
				4 if active else 2
			)
		)
		button.add_theme_stylebox_override(
			"pressed",
			_make_button_style(
				base.darkened(0.15),
				TAB_ACTIVE_BORDER_COLOR,
				4
			)
		)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.add_theme_font_size_override("font_size", 17)
		button.add_theme_color_override("font_color", Color.WHITE)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_color_override("font_pressed_color", Color.WHITE)


func _refresh_character_card() -> void:
	var loadout: UnitLoadout = GameSession.get_loadout(_selected_index)
	if loadout == null:
		_character_name_label.text = ""
		_character_stats_label.text = ""
		return
	_character_name_label.text = loadout.display_name
	var rule_count: int = 0
	if loadout.gambit_profile != null:
		rule_count = loadout.gambit_profile.rules.size()
	_character_stats_label.text = "HP  %d\nATK  %d\nRules  %d" % [
		loadout.max_hp, loadout.attack_power, rule_count
	]
	_refresh_upgrade_controls()


func _refresh_upgrade_controls() -> void:
	if _upgrade_attack_button == null or _upgrade_hp_button == null:
		return
	var loadout: UnitLoadout = GameSession.get_loadout(_selected_index)
	var attack_cost: int = GameSession.get_upgrade_cost("attack_power")
	var attack_amount: int = GameSession.get_upgrade_amount("attack_power")
	var hp_cost: int = GameSession.get_upgrade_cost("max_hp")
	var hp_amount: int = GameSession.get_upgrade_amount("max_hp")
	var shards: int = GameSession.get_upgrade_shards()
	_upgrade_attack_button.text = "Upgrade ATK  +%d  (%d shards)" % [
		attack_amount, attack_cost
	]
	_upgrade_hp_button.text = "Upgrade HP  +%d  (%d shards)" % [hp_amount, hp_cost]
	_upgrade_attack_button.disabled = loadout == null or shards < attack_cost
	_upgrade_hp_button.disabled = loadout == null or shards < hp_cost
	if _upgrade_gear_label != null:
		_upgrade_gear_label.text = _format_gear_summary()


func _format_gear_summary() -> String:
	var items: Array[String] = []
	for gear: Dictionary in GameSession.get_gear_inventory():
		if int(gear.get("unit_index", -1)) != _selected_index:
			continue
		var stat: String = str(gear.get("stat", "attack_power"))
		var stat_label: String = "Max HP" if stat == "max_hp" else "ATK"
		items.append("%s (+%d %s)" % [
			str(gear.get("name", "Gear")),
			int(gear.get("bonus", 0)),
			stat_label,
		])
	if items.is_empty():
		return "Gear: none yet"
	return "Gear: %s" % ", ".join(items)


func _rebuild_rule_rows() -> void:
	for child: Node in _gambit_list.get_children():
		_gambit_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	var loadout: UnitLoadout = GameSession.get_loadout(_selected_index)
	if loadout == null:
		return
	if loadout.gambit_profile == null:
		loadout.gambit_profile = GambitProfile.new()
	var profile: GambitProfile = loadout.gambit_profile
	for index: int in profile.rules.size():
		var rule: GambitRule = profile.rules[index]
		if rule == null:
			rule = GambitRule.new()
			profile.rules[index] = rule
		var row: GambitRuleRow = GambitRuleRow.new()
		row.name = "RuleRow%d" % index
		row.configure(index, rule)
		_connect_row(row)
		_gambit_list.add_child(row)
		row.set_move_buttons_enabled(index > 0, index < profile.rules.size() - 1)
		_rows.append(row)
	_refresh_character_card()


func _connect_row(row: GambitRuleRow) -> void:
	row.enabled_toggled.connect(_on_rule_enabled_toggled)
	row.condition_selected.connect(_on_rule_condition_selected)
	row.action_selected.connect(_on_rule_action_selected)
	row.move_up_requested.connect(_on_rule_move_up_requested)
	row.move_down_requested.connect(_on_rule_move_down_requested)
	row.remove_requested.connect(_on_rule_remove_requested)


func _current_name() -> String:
	var loadout: UnitLoadout = GameSession.get_loadout(_selected_index)
	if loadout == null or loadout.display_name.is_empty():
		return "Unit"
	return loadout.display_name


func _set_status(text: String) -> void:
	_status_label.text = text


func _notify_edit(status_text: String) -> void:
	GameSession.notify_loadout_changed(_selected_index)
	_set_status(status_text)


func _on_character_tab_pressed(index: int) -> void:
	select_character(index)


func _on_progress_changed(_gold: int, _shards: int) -> void:
	_refresh_progress_labels()


func _on_loadout_changed(index: int) -> void:
	if index == _selected_index:
		_refresh_character_card()


func _on_gear_changed() -> void:
	_refresh_upgrade_controls()


func _on_rule_enabled_toggled(_index: int, enabled: bool) -> void:
	var state: String = "enabled" if enabled else "disabled"
	_notify_edit("Rule %s." % state)


func _on_rule_condition_selected(_index: int, _condition_id: String) -> void:
	_notify_edit("Condition updated.")


func _on_rule_action_selected(_index: int, _action_id: String) -> void:
	_notify_edit("Action updated.")


func _on_rule_move_up_requested(index: int) -> void:
	var profile: GambitProfile = _selected_profile()
	if profile == null or not profile.move_rule(index, -1):
		return
	_notify_edit("Rule moved up.")
	_rebuild_rule_rows()


func _on_rule_move_down_requested(index: int) -> void:
	var profile: GambitProfile = _selected_profile()
	if profile == null or not profile.move_rule(index, 1):
		return
	_notify_edit("Rule moved down.")
	_rebuild_rule_rows()


func _on_rule_remove_requested(index: int) -> void:
	var profile: GambitProfile = _selected_profile()
	if profile == null or not profile.remove_rule(index):
		return
	_notify_edit("Rule removed.")
	_rebuild_rule_rows()


func _on_add_rule_pressed() -> void:
	var profile: GambitProfile = _selected_profile()
	if profile == null:
		return
	profile.add_rule(GambitRule.new())
	_notify_edit("Rule added.")
	_rebuild_rule_rows()
	_gambit_list.queue_sort()


func _on_debug_unlock_all_pressed() -> void:
	GameSession.unlock_all_conditions()
	_rebuild_rule_rows()
	_set_status("Debug: all conditions unlocked.")


func _on_upgrade_attack_pressed() -> void:
	if GameSession.upgrade_loadout_stat(_selected_index, "attack_power"):
		_set_status("%s Attack Power upgraded." % _current_name())
	else:
		_set_status("Not enough shards for an Attack Power upgrade.")
	_refresh_upgrade_controls()


func _on_upgrade_hp_pressed() -> void:
	if GameSession.upgrade_loadout_stat(_selected_index, "max_hp"):
		_set_status("%s Max HP upgraded." % _current_name())
	else:
		_set_status("Not enough shards for a Max HP upgrade.")
	_refresh_upgrade_controls()


func _on_enter_dungeon_pressed() -> void:
	_set_status("Locking loadouts and entering the dungeon...")
	var error: Error = GameSession.enter_dungeon()
	if error != OK:
		_set_status("Could not load the dungeon (error %d)." % error)


func _selected_profile() -> GambitProfile:
	var loadout: UnitLoadout = GameSession.get_loadout(_selected_index)
	if loadout == null:
		return null
	if loadout.gambit_profile == null:
		loadout.gambit_profile = GambitProfile.new()
	return loadout.gambit_profile
