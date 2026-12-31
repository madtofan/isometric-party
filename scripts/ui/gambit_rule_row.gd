class_name GambitRuleRow
extends PanelContainer
## One editable Gambit rule row in the Prep Menu: enable toggle, condition,
## target priority, action, and priority/remove controls.

signal enabled_toggled(rule_index: int, enabled: bool)
signal condition_selected(rule_index: int, condition: int)
signal target_priority_selected(rule_index: int, priority: int)
signal action_selected(rule_index: int, action: int)
signal move_up_requested(rule_index: int)
signal move_down_requested(rule_index: int)
signal remove_requested(rule_index: int)

const TOUCH_HEIGHT: float = 48.0
const OPTION_MIN_WIDTH: float = 140.0
const NAV_BUTTON_WIDTH: float = 68.0
const ROW_BG_COLOR: Color = Color(0.09, 0.12, 0.18, 0.96)
const ROW_BORDER_COLOR: Color = Color(0.3, 0.42, 0.62, 0.9)
const DISABLED_MODULATE: Color = Color(0.7, 0.72, 0.78, 0.8)
const PRIORITY_COLOR: Color = Color(1.0, 0.86, 0.5, 1.0)
const CONDITION_LABELS: Array[String] = [
	"Enemy in detection range",
	"Self idle",
]
const TARGET_PRIORITY_LABELS: Array[String] = [
	"Nearest",
]
const ACTION_LABELS: Array[String] = [
	"Engage & Attack",
	"Hold Position",
]

## Zero-based rule position inside the profile.
var rule_index: int = 0
## Rule resource edited in place by this row.
var rule: GambitRule = null

var _syncing: bool = false
var _priority_label: Label = null
var _enabled_check: CheckButton = null
var _condition_option: OptionButton = null
var _target_priority_option: OptionButton = null
var _action_option: OptionButton = null
var _move_up_button: Button = null
var _move_down_button: Button = null
var _remove_button: Button = null


func _ready() -> void:
	if rule == null:
		rule = GambitRule.new()
	_build_ui()
	_sync_from_rule()


## Assigns the rule and index this row displays. Safe to call before or after
## the row enters the scene tree.
func configure(index: int, target_rule: GambitRule) -> void:
	rule_index = index
	rule = target_rule
	if is_node_ready():
		_sync_from_rule()
		_update_priority_label()


## Returns the rule resource this row edits.
func get_rule() -> GambitRule:
	return rule


## Returns the ON/OFF toggle for this rule.
func get_enabled_check() -> CheckButton:
	return _enabled_check


## Returns the condition selector.
func get_condition_option() -> OptionButton:
	return _condition_option


## Returns the target priority selector.
func get_target_priority_option() -> OptionButton:
	return _target_priority_option


## Returns the action selector.
func get_action_option() -> OptionButton:
	return _action_option


## Returns the button that raises this rule's priority.
func get_move_up_button() -> Button:
	return _move_up_button


## Returns the button that lowers this rule's priority.
func get_move_down_button() -> Button:
	return _move_down_button


## Returns the button that deletes this rule.
func get_remove_button() -> Button:
	return _remove_button


## Enables or disables the Up/Down buttons based on list boundaries.
func set_move_buttons_enabled(can_move_up: bool, can_move_down: bool) -> void:
	if _move_up_button != null:
		_move_up_button.disabled = not can_move_up
	if _move_down_button != null:
		_move_down_button.disabled = not can_move_down


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = ROW_BG_COLOR
	style.border_color = ROW_BORDER_COLOR
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)
	_apply_enabled_style()

	var layout: VBoxContainer = VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", 6)
	add_child(layout)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.name = "TopRow"
	top_row.add_theme_constant_override("separation", 8)
	layout.add_child(top_row)

	_priority_label = Label.new()
	_priority_label.name = "PriorityLabel"
	_priority_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_priority_label.add_theme_color_override("font_color", PRIORITY_COLOR)
	_priority_label.add_theme_font_size_override("font_size", 16)
	_priority_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_row.add_child(_priority_label)
	_update_priority_label()

	_enabled_check = CheckButton.new()
	_enabled_check.name = "EnabledCheck"
	_enabled_check.custom_minimum_size = Vector2(88.0, TOUCH_HEIGHT)
	_enabled_check.toggle_mode = true
	_enabled_check.add_theme_font_size_override("font_size", 15)
	_enabled_check.toggled.connect(_on_enabled_toggled)
	top_row.add_child(_enabled_check)

	_move_up_button = _make_action_button("MoveUpButton", "Up", NAV_BUTTON_WIDTH)
	_move_up_button.pressed.connect(_on_move_up_pressed)
	top_row.add_child(_move_up_button)

	_move_down_button = _make_action_button("MoveDownButton", "Down", NAV_BUTTON_WIDTH)
	_move_down_button.pressed.connect(_on_move_down_pressed)
	top_row.add_child(_move_down_button)

	_remove_button = _make_action_button("RemoveButton", "Remove", 92.0)
	_remove_button.pressed.connect(_on_remove_pressed)
	top_row.add_child(_remove_button)

	var option_row: HBoxContainer = HBoxContainer.new()
	option_row.name = "OptionRow"
	option_row.add_theme_constant_override("separation", 10)
	layout.add_child(option_row)

	_condition_option = _make_option_column(
		option_row, "Condition", "ConditionOption", CONDITION_LABELS
	)
	_condition_option.item_selected.connect(_on_condition_item_selected)
	_target_priority_option = _make_option_column(
		option_row, "Target", "TargetPriorityOption", TARGET_PRIORITY_LABELS
	)
	_target_priority_option.item_selected.connect(_on_target_priority_item_selected)
	_action_option = _make_option_column(
		option_row, "Action", "ActionOption", ACTION_LABELS
	)
	_action_option.item_selected.connect(_on_action_item_selected)


func _make_action_button(node_name: String, text: String, width: float) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(width, TOUCH_HEIGHT)
	button.add_theme_font_size_override("font_size", 14)
	return button


func _make_option_column(
	parent: HBoxContainer, label_text: String, node_name: String, labels: Array[String]
) -> OptionButton:
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 2)
	parent.add_child(column)

	var label: Label = Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.68, 0.78, 0.92, 1.0))
	column.add_child(label)

	var option: OptionButton = OptionButton.new()
	option.name = node_name
	option.custom_minimum_size = Vector2(OPTION_MIN_WIDTH, TOUCH_HEIGHT)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.add_theme_font_size_override("font_size", 14)
	for index: int in labels.size():
		option.add_item(labels[index], index)
	column.add_child(option)
	return option


func _update_priority_label() -> void:
	if _priority_label != null:
		_priority_label.text = "Priority %d" % (rule_index + 1)


func _sync_from_rule() -> void:
	if rule == null:
		return
	_syncing = true
	_enabled_check.set_pressed_no_signal(rule.enabled)
	_update_enabled_text()
	_select_option_id(_condition_option, int(rule.condition))
	_select_option_id(_target_priority_option, int(rule.target_priority))
	_select_option_id(_action_option, int(rule.action))
	_syncing = false
	_apply_enabled_style()


func _select_option_id(option: OptionButton, id: int) -> void:
	for item_index: int in option.item_count:
		if option.get_item_id(item_index) == id:
			option.select(item_index)
			return


func _update_enabled_text() -> void:
	if _enabled_check != null:
		_enabled_check.text = "ON" if _enabled_check.button_pressed else "OFF"


func _apply_enabled_style() -> void:
	var enabled: bool = rule == null or rule.enabled
	modulate = Color.WHITE if enabled else DISABLED_MODULATE


func _on_enabled_toggled(pressed: bool) -> void:
	if _syncing or rule == null:
		return
	rule.enabled = pressed
	_update_enabled_text()
	_apply_enabled_style()
	enabled_toggled.emit(rule_index, pressed)


func _on_condition_item_selected(item_index: int) -> void:
	if _syncing or rule == null:
		return
	var selected_id: int = _condition_option.get_item_id(item_index)
	rule.condition = _condition_from_id(selected_id)
	condition_selected.emit(rule_index, int(rule.condition))


func _on_target_priority_item_selected(item_index: int) -> void:
	if _syncing or rule == null:
		return
	var selected_id: int = _target_priority_option.get_item_id(item_index)
	rule.target_priority = _target_priority_from_id(selected_id)
	target_priority_selected.emit(rule_index, int(rule.target_priority))


func _on_action_item_selected(item_index: int) -> void:
	if _syncing or rule == null:
		return
	var selected_id: int = _action_option.get_item_id(item_index)
	rule.action = _action_from_id(selected_id)
	action_selected.emit(rule_index, int(rule.action))


func _on_move_up_pressed() -> void:
	move_up_requested.emit(rule_index)


func _on_move_down_pressed() -> void:
	move_down_requested.emit(rule_index)


func _on_remove_pressed() -> void:
	remove_requested.emit(rule_index)


func _condition_from_id(id: int) -> GambitRule.ConditionType:
	match id:
		GambitRule.ConditionType.SELF_IDLE:
			return GambitRule.ConditionType.SELF_IDLE
		_:
			return GambitRule.ConditionType.ENEMY_IN_DETECTION_RANGE


func _target_priority_from_id(_id: int) -> GambitRule.TargetPriority:
	return GambitRule.TargetPriority.NEAREST


func _action_from_id(id: int) -> GambitRule.ActionType:
	match id:
		GambitRule.ActionType.HOLD_POSITION:
			return GambitRule.ActionType.HOLD_POSITION
		_:
			return GambitRule.ActionType.ENGAGE_AND_ATTACK
