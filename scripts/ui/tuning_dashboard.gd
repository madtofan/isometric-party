class_name TuningDashboard
extends CanvasLayer
## Collapsible, touch-friendly side drawer that builds its controls from
## [TuningRegistry]'s schema and updates values live.
##
## Every visible panel and control uses [constant Control.MOUSE_FILTER_STOP]
## (labels ignore input so their parent consumes it) so clicks and touches on
## the dashboard never leak through to the 3D world.

const TOGGLE_ACTION: StringName = &"toggle_tuning_dashboard"
const TOUCH_TARGET_HEIGHT: float = 48.0
const MAX_STEP_DECIMALS: int = 4
const DRAWER_BG_COLOR: Color = Color(0.07, 0.09, 0.13, 0.95)
const DRAWER_BORDER_COLOR: Color = Color(0.34, 0.5, 0.72, 0.9)
const CATEGORY_COLOR: Color = Color(0.56, 0.78, 1.0, 1.0)
const VALUE_COLOR: Color = Color(1.0, 0.86, 0.5, 1.0)
const STATUS_COLOR: Color = Color(0.68, 0.9, 0.72, 1.0)

var _sliders: Dictionary = {}
var _checks: Dictionary = {}
var _value_labels: Dictionary = {}
var _syncing: bool = false

@onready var _toggle_button: Button = %ToggleButton
@onready var _drawer: PanelContainer = %Drawer
@onready var _close_button: Button = %CloseButton
@onready var _controls_root: VBoxContainer = %ControlsRoot
@onready var _save_button: Button = %SaveButton
@onready var _reset_button: Button = %ResetButton
@onready var _status_label: Label = %StatusLabel


func _ready() -> void:
	_apply_theme_overrides()
	_connect_static_controls()
	if not TuningRegistry.value_changed.is_connected(_on_registry_value_changed):
		TuningRegistry.value_changed.connect(_on_registry_value_changed)
	_build_controls()
	_sync_all_controls()
	set_drawer_open(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(TOGGLE_ACTION):
		toggle_drawer()
		get_viewport().set_input_as_handled()


## Opens the drawer when collapsed, or collapses it when open.
func toggle_drawer() -> void:
	set_drawer_open(not _drawer.visible)


## Shows or hides the drawer without rebuilding its controls.
func set_drawer_open(open: bool) -> void:
	_drawer.visible = open
	_toggle_button.tooltip_text = (
		"Close Tuning Dashboard (F1)" if open else "Open Tuning Dashboard (F1)"
	)


## Returns true while the tuning drawer is visible.
func is_drawer_open() -> bool:
	return _drawer.visible


## Returns the interactive control (HSlider or CheckButton) for [param key] if present.
func get_control_for_key(key: String) -> Control:
	if _sliders.has(key):
		return _sliders[key] as HSlider
	if _checks.has(key):
		return _checks[key] as CheckButton
	return null


## Returns the value label text for [param key], or an empty string if unknown.
func get_value_text(key: String) -> String:
	if not _value_labels.has(key):
		return ""
	return (_value_labels[key] as Label).text


func _apply_theme_overrides() -> void:
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = DRAWER_BG_COLOR
	panel_style.border_color = DRAWER_BORDER_COLOR
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_bottom = 1
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	panel_style.shadow_size = 8
	_drawer.add_theme_stylebox_override("panel", panel_style)
	_toggle_button.add_theme_font_size_override("font_size", 16)
	_close_button.add_theme_font_size_override("font_size", 18)
	_save_button.add_theme_font_size_override("font_size", 16)
	_reset_button.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", STATUS_COLOR)


func _connect_static_controls() -> void:
	_toggle_button.pressed.connect(toggle_drawer)
	_close_button.pressed.connect(_on_close_pressed)
	_save_button.pressed.connect(_on_save_pressed)
	_reset_button.pressed.connect(_on_reset_pressed)


func _on_close_pressed() -> void:
	set_drawer_open(false)


func _on_save_pressed() -> void:
	TuningRegistry.save_overrides()
	_show_status("Saved tuning overrides.")


func _on_reset_pressed() -> void:
	TuningRegistry.reset_to_defaults()
	TuningRegistry.save_overrides()
	_show_status("Restored and saved defaults.")


func _build_controls() -> void:
	for child: Node in _controls_root.get_children():
		_controls_root.remove_child(child)
		child.queue_free()
	_sliders.clear()
	_checks.clear()
	_value_labels.clear()
	var entries: Array[Dictionary] = TuningRegistry.get_entries()
	for category: String in TuningRegistry.get_categories():
		var section: VBoxContainer = _create_category_section(category)
		_controls_root.add_child(section)
		for entry: Dictionary in entries:
			if str(entry.get("category", "")) == category:
				_create_entry_row(section, entry)


func _create_category_section(category: String) -> VBoxContainer:
	var section: VBoxContainer = VBoxContainer.new()
	section.name = "Category_%s" % category.validate_node_name()
	section.set_meta("tuning_category", category)
	section.mouse_filter = Control.MOUSE_FILTER_STOP
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.add_theme_constant_override("separation", 6)
	var header: Label = Label.new()
	header.name = "Header"
	header.text = category
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", CATEGORY_COLOR)
	section.add_child(header)
	var separator: HSeparator = HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_child(separator)
	return section


func _create_entry_row(parent: VBoxContainer, entry: Dictionary) -> void:
	var key: String = str(entry.get("key", ""))
	var type_name: String = str(entry.get("type", "float"))
	var row: VBoxContainer = VBoxContainer.new()
	row.name = "Row_%s" % key.validate_node_name()
	row.set_meta("tuning_key", key)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 2)

	var top_line: HBoxContainer = HBoxContainer.new()
	top_line.name = "TopLine"
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label: Label = Label.new()
	name_label.name = "NameLabel"
	name_label.text = str(entry.get("label", key))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 14)
	var value_label: Label = Label.new()
	value_label.name = "ValueLabel"
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.add_theme_font_size_override("font_size", 14)
	value_label.add_theme_color_override("font_color", VALUE_COLOR)
	value_label.set_meta("tuning_key", key)
	top_line.add_child(name_label)
	top_line.add_child(value_label)
	row.add_child(top_line)
	_value_labels[key] = value_label
	parent.add_child(row)

	if type_name == "bool":
		_create_bool_control(row, key)
	else:
		_create_slider_control(row, key, entry, type_name)


func _create_slider_control(
	row: VBoxContainer, key: String, entry: Dictionary, type_name: String
) -> void:
	var slider: HSlider = HSlider.new()
	slider.name = "Slider"
	slider.min_value = float(entry.get("min", 0.0))
	slider.max_value = float(entry.get("max", 1.0))
	slider.step = float(entry.get("step", 0.1))
	slider.allow_greater = false
	slider.allow_lesser = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0.0, TOUCH_TARGET_HEIGHT)
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	slider.set_meta("tuning_key", key)
	row.add_child(slider)
	_sliders[key] = slider
	if type_name == "int":
		slider.value_changed.connect(_on_int_slider_changed.bind(key))
	else:
		slider.value_changed.connect(_on_float_slider_changed.bind(key))


func _create_bool_control(row: VBoxContainer, key: String) -> void:
	var check: CheckButton = CheckButton.new()
	check.name = "CheckButton"
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.custom_minimum_size = Vector2(0.0, TOUCH_TARGET_HEIGHT)
	check.mouse_filter = Control.MOUSE_FILTER_STOP
	check.set_meta("tuning_key", key)
	row.add_child(check)
	_checks[key] = check
	check.toggled.connect(_on_bool_toggled.bind(key))


func _on_float_slider_changed(raw_value: float, key: String) -> void:
	if _syncing:
		return
	TuningRegistry.set_value(key, raw_value)


func _on_int_slider_changed(raw_value: float, key: String) -> void:
	if _syncing:
		return
	TuningRegistry.set_value(key, roundi(raw_value))


func _on_bool_toggled(pressed: bool, key: String) -> void:
	if _syncing:
		return
	TuningRegistry.set_value(key, pressed)


func _on_registry_value_changed(key: String, _new_value: Variant) -> void:
	if not _value_labels.has(key):
		return
	_update_control(key)


func _sync_all_controls() -> void:
	for key: String in TuningRegistry.get_keys():
		if _value_labels.has(key):
			_update_control(key)


func _update_control(key: String) -> void:
	var entry: Dictionary = TuningRegistry.get_entry(key)
	var current: Variant = TuningRegistry.get_value(key)
	if current == null:
		return
	_syncing = true
	if _sliders.has(key):
		var slider: HSlider = _sliders[key] as HSlider
		slider.set_value_no_signal(float(current))
	elif _checks.has(key):
		var check: CheckButton = _checks[key] as CheckButton
		check.set_pressed_no_signal(bool(current))
	if _value_labels.has(key):
		var label: Label = _value_labels[key] as Label
		label.text = _format_value(entry, current)
	_syncing = false


func _format_value(entry: Dictionary, value: Variant) -> String:
	var type_name: String = str(entry.get("type", "float"))
	if type_name == "bool":
		return "On" if bool(value) else "Off"
	var text: String
	if type_name == "int":
		text = str(int(value))
	else:
		var step: float = float(entry.get("step", 0.1))
		var decimals: int = maxi(_decimals_for_step(step), 1)
		text = String.num(float(value), decimals)
	var unit: String = str(entry.get("unit", ""))
	if unit.is_empty():
		return text
	return "%s %s" % [text, unit]


func _decimals_for_step(step: float) -> int:
	var decimals: int = 0
	var scaled: float = absf(step)
	while decimals < MAX_STEP_DECIMALS and not is_equal_approx(scaled, roundf(scaled)):
		scaled *= 10.0
		decimals += 1
	return decimals


func _show_status(message: String) -> void:
	_status_label.text = message
