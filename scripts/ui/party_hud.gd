class_name PartyHUD
extends CanvasLayer
## Touch-friendly party switcher at the bottom of the screen.
##
## Shows four unit slot buttons, highlights the active unit, switches units on
## press/tap, and adapts keycap/gamepad badges to InputRouter's active mode.

const SLOT_COUNT: int = 4
const SLOT_COLORS: Array[Color] = [
	Color(0.9, 0.3, 0.28, 1.0),
	Color(0.24, 0.55, 0.95, 1.0),
	Color(0.3, 0.8, 0.42, 1.0),
	Color(0.66, 0.42, 0.92, 1.0),
]
const DESKTOP_KEYCAPS: Array[String] = ["1", "2", "3", "4"]
const GAMEPAD_BADGES: Array[String] = ["A", "B", "X", "Y"]
const PANEL_BG_COLOR: Color = Color(0.07, 0.09, 0.13, 0.92)
const PANEL_BORDER_COLOR: Color = Color(0.34, 0.5, 0.72, 0.85)
const ACTIVE_BORDER_COLOR: Color = Color(1.0, 0.84, 0.35, 1.0)
const INACTIVE_BORDER_COLOR: Color = Color(0.16, 0.2, 0.28, 0.95)
const HINT_COLOR: Color = Color(0.82, 0.88, 0.96, 0.95)
const BADGE_BG_COLOR: Color = Color(0.05, 0.07, 0.1, 0.92)
const EXPLORATION_BG_COLOR: Color = Color(0.08, 0.28, 0.2, 0.95)
const EXPLORATION_BORDER_COLOR: Color = Color(0.35, 0.85, 0.58, 1.0)
const EXPLORATION_TEXT_COLOR: Color = Color(0.8, 1.0, 0.88, 1.0)
const COMBAT_BG_COLOR: Color = Color(0.38, 0.1, 0.09, 0.96)
const COMBAT_BORDER_COLOR: Color = Color(1.0, 0.45, 0.35, 1.0)
const COMBAT_TEXT_COLOR: Color = Color(1.0, 0.88, 0.84, 1.0)
const REGROUP_BG_COLOR: Color = Color(0.16, 0.24, 0.36, 0.96)
const REGROUP_HOVER_COLOR: Color = Color(0.22, 0.32, 0.47, 0.98)
const REGROUP_BORDER_COLOR: Color = Color(0.52, 0.7, 0.94, 0.95)
const RETREAT_BG_COLOR: Color = Color(0.3, 0.16, 0.16, 0.96)
const RETREAT_HOVER_COLOR: Color = Color(0.42, 0.22, 0.2, 0.98)
const RETREAT_BORDER_COLOR: Color = Color(0.92, 0.58, 0.48, 0.95)

var _active_index: int = 0
var _party_manager: PartyManager = null
var _slot_buttons: Array[Button] = []
var _badges: Array[Label] = []

@onready var _hud_root: Control = %HUDRoot
@onready var _bottom_bar: PanelContainer = %BottomBar
@onready var _mode_badge: Label = %ModeBadge
@onready var _prev_badge: Label = %PrevBadge
@onready var _next_badge: Label = %NextBadge
@onready var _hint_label: Label = %HintLabel
@onready var _regroup_button: Button = %RegroupButton
@onready var _retreat_button: Button = %RetreatButton


func _ready() -> void:
	_slot_buttons = [
		%Slot1 as Button,
		%Slot2 as Button,
		%Slot3 as Button,
		%Slot4 as Button,
	]
	for button: Button in _slot_buttons:
		_badges.append(button.get_node("Badge") as Label)
	_apply_static_style()
	_connect_slots()
	_connect_regroup_button()
	_connect_retreat_button()
	_connect_input_router()
	_connect_party_manager()
	_active_index = clampi(_active_index, 0, SLOT_COUNT - 1)
	_update_badges()
	_refresh_active_slot()


## Highlights the slot at [param index] without changing party selection.
func set_active_index(index: int) -> void:
	_active_index = clampi(index, 0, SLOT_COUNT - 1)
	_refresh_active_slot()


## Returns the highlighted slot index.
func get_active_index() -> int:
	return _active_index


## Returns true when the slot at [param index] is highlighted as active.
func is_slot_active(index: int) -> bool:
	if index < 0 or index >= _slot_buttons.size():
		return false
	return _slot_buttons[index].button_pressed


## Returns the slot button at [param index], or null when out of range.
func get_slot_button(index: int) -> Button:
	if index < 0 or index >= _slot_buttons.size():
		return null
	return _slot_buttons[index]


## Returns the current badge text shown on the slot at [param index].
func get_badge_text(index: int) -> String:
	if index < 0 or index >= _badges.size():
		return ""
	return _badges[index].text


## Returns the previous-unit hint badge text for the active input mode.
func get_prev_badge_text() -> String:
	return _prev_badge.text


## Returns the next-unit hint badge text for the active input mode.
func get_next_badge_text() -> String:
	return _next_badge.text


## Returns the control hint line shown under the slots.
func get_hint_text() -> String:
	return _hint_label.text


## Returns the current party mode badge text ("EXPLORATION" or "COMBAT").
func get_mode_badge_text() -> String:
	return _mode_badge.text


## Returns the party mode status badge label.
func get_mode_badge() -> Label:
	return _mode_badge


## Returns the touch-friendly Regroup / Disengage button.
func get_regroup_button() -> Button:
	return _regroup_button


## Returns the touch-friendly button that exits to the Prep Menu.
func get_retreat_button() -> Button:
	return _retreat_button


func _connect_slots() -> void:
	for index: int in _slot_buttons.size():
		var button: Button = _slot_buttons[index]
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		if not button.pressed.is_connected(_on_slot_pressed):
			button.pressed.connect(_on_slot_pressed.bind(index))


func _connect_regroup_button() -> void:
	_regroup_button.focus_mode = Control.FOCUS_NONE
	_regroup_button.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _regroup_button.pressed.is_connected(_on_regroup_pressed):
		_regroup_button.pressed.connect(_on_regroup_pressed)


func _connect_retreat_button() -> void:
	_retreat_button.focus_mode = Control.FOCUS_NONE
	_retreat_button.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _retreat_button.pressed.is_connected(_on_retreat_pressed):
		_retreat_button.pressed.connect(_on_retreat_pressed)


func _connect_input_router() -> void:
	if not InputRouter.unit_selected.is_connected(_on_unit_selected):
		InputRouter.unit_selected.connect(_on_unit_selected)
	if not InputRouter.input_mode_changed.is_connected(_on_input_mode_changed):
		InputRouter.input_mode_changed.connect(_on_input_mode_changed)


func _connect_party_manager() -> void:
	var party_node: Node = get_tree().get_first_node_in_group(PartyManager.PARTY_GROUP)
	if party_node is PartyManager:
		_party_manager = party_node as PartyManager
		_active_index = maxi(_party_manager.get_active_index(), 0)
		if not _party_manager.active_unit_changed.is_connected(_on_active_unit_changed):
			_party_manager.active_unit_changed.connect(_on_active_unit_changed)
		if not _party_manager.party_mode_changed.is_connected(_on_party_mode_changed):
			_party_manager.party_mode_changed.connect(_on_party_mode_changed)
		_update_mode_badge(_party_manager.get_party_mode())
	else:
		_update_mode_badge(PartyManager.PartyMode.EXPLORATION)


func _on_slot_pressed(index: int) -> void:
	InputRouter.request_unit_selection(index)


func _on_regroup_pressed() -> void:
	InputRouter.request_party_regroup()


func _on_retreat_pressed() -> void:
	GameSession.return_to_prep()


func _on_unit_selected(index: int) -> void:
	set_active_index(index)


func _on_active_unit_changed(index: int) -> void:
	set_active_index(index)


func _on_input_mode_changed(_mode: int) -> void:
	_update_badges()


func _on_party_mode_changed(mode: PartyManager.PartyMode) -> void:
	_update_mode_badge(mode)


func _update_mode_badge(mode: PartyManager.PartyMode) -> void:
	var is_combat: bool = mode == PartyManager.PartyMode.COMBAT
	_mode_badge.text = "COMBAT" if is_combat else "EXPLORATION"
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = COMBAT_BG_COLOR if is_combat else EXPLORATION_BG_COLOR
	style.border_color = COMBAT_BORDER_COLOR if is_combat else EXPLORATION_BORDER_COLOR
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	_mode_badge.add_theme_stylebox_override("normal", style)
	_mode_badge.add_theme_color_override(
		"font_color", COMBAT_TEXT_COLOR if is_combat else EXPLORATION_TEXT_COLOR
	)


func _refresh_active_slot() -> void:
	for index: int in _slot_buttons.size():
		var button: Button = _slot_buttons[index]
		var active: bool = index == _active_index
		button.set_pressed_no_signal(active)
		_style_slot_button(index, active)


func _update_badges() -> void:
	match InputRouter.input_mode:
		InputRouter.InputMode.GAMEPAD:
			for index: int in _badges.size():
				_set_badge(index, GAMEPAD_BADGES[index], true)
			_prev_badge.text = "LB"
			_next_badge.text = "RB"
			_hint_label.text = "Left stick move  ·  LB/RB cycle  ·  D-pad Down regroup"
		InputRouter.InputMode.TOUCH:
			for index: int in _badges.size():
				_set_badge(index, "", false)
			_prev_badge.text = "◀"
			_next_badge.text = "▶"
			_hint_label.text = "Tap a unit  ·  Tap ground to move  ·  Regroup button"
		_:
			for index: int in _badges.size():
				_set_badge(index, DESKTOP_KEYCAPS[index], true)
			_prev_badge.text = "Q"
			_next_badge.text = "E"
			_hint_label.text = "Click ground to move  ·  1-4 / Q E select  ·  R regroup"


func _set_badge(index: int, text: String, shown: bool) -> void:
	var badge: Label = _badges[index]
	badge.text = text
	badge.visible = shown


func _apply_static_style() -> void:
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = PANEL_BG_COLOR
	panel_style.border_color = PANEL_BORDER_COLOR
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = 16
	panel_style.corner_radius_top_right = 16
	panel_style.corner_radius_bottom_left = 16
	panel_style.corner_radius_bottom_right = 16
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	panel_style.shadow_size = 8
	_bottom_bar.add_theme_stylebox_override("panel", panel_style)
	_hint_label.add_theme_color_override("font_color", HINT_COLOR)
	_hint_label.add_theme_font_size_override("font_size", 12)
	_mode_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_badge.add_theme_font_size_override("font_size", 13)
	var badge_style: StyleBoxFlat = StyleBoxFlat.new()
	badge_style.bg_color = BADGE_BG_COLOR
	badge_style.border_color = PANEL_BORDER_COLOR
	badge_style.border_width_left = 1
	badge_style.border_width_top = 1
	badge_style.border_width_right = 1
	badge_style.border_width_bottom = 1
	badge_style.corner_radius_top_left = 8
	badge_style.corner_radius_top_right = 8
	badge_style.corner_radius_bottom_left = 8
	badge_style.corner_radius_bottom_right = 8
	for label: Label in [_prev_badge, _next_badge]:
		label.add_theme_stylebox_override("normal", badge_style)
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color.WHITE)
	for badge: Label in _badges:
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override("normal", badge_style)
		badge.add_theme_font_size_override("font_size", 13)
		badge.add_theme_color_override("font_color", Color.WHITE)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_regroup_button.add_theme_stylebox_override(
		"normal", _make_regroup_style(REGROUP_BG_COLOR)
	)
	_regroup_button.add_theme_stylebox_override(
		"hover", _make_regroup_style(REGROUP_HOVER_COLOR)
	)
	_regroup_button.add_theme_stylebox_override(
		"pressed", _make_regroup_style(REGROUP_HOVER_COLOR.darkened(0.15))
	)
	_regroup_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_regroup_button.add_theme_font_size_override("font_size", 15)
	_regroup_button.add_theme_color_override("font_color", Color.WHITE)
	_regroup_button.add_theme_color_override("font_hover_color", Color.WHITE)
	_regroup_button.add_theme_color_override("font_pressed_color", Color.WHITE)
	_retreat_button.add_theme_stylebox_override(
		"normal", _make_retreat_style(RETREAT_BG_COLOR)
	)
	_retreat_button.add_theme_stylebox_override(
		"hover", _make_retreat_style(RETREAT_HOVER_COLOR)
	)
	_retreat_button.add_theme_stylebox_override(
		"pressed", _make_retreat_style(RETREAT_HOVER_COLOR.darkened(0.15))
	)
	_retreat_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_retreat_button.add_theme_font_size_override("font_size", 15)
	_retreat_button.add_theme_color_override("font_color", Color.WHITE)
	_retreat_button.add_theme_color_override("font_hover_color", Color.WHITE)
	_retreat_button.add_theme_color_override("font_pressed_color", Color.WHITE)


func _make_retreat_style(bg_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = _make_regroup_style(bg_color)
	style.border_color = RETREAT_BORDER_COLOR
	return style


func _make_regroup_style(bg_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = REGROUP_BORDER_COLOR
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _style_slot_button(index: int, active: bool) -> void:
	var button: Button = _slot_buttons[index]
	var base: Color = SLOT_COLORS[index]
	var normal: StyleBoxFlat = _make_slot_style(base, active, false)
	var hover: StyleBoxFlat = _make_slot_style(base, active, true)
	var pressed: StyleBoxFlat = _make_slot_style(base, true, false)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 15)
	var text_color: Color = Color.WHITE if active else Color(0.88, 0.9, 0.94, 1.0)
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)


func _make_slot_style(base: Color, active: bool, hovered: bool) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = base.darkened(0.15 if active else 0.45)
	if hovered:
		style.bg_color = style.bg_color.lightened(0.12)
	style.border_color = ACTIVE_BORDER_COLOR if active else INACTIVE_BORDER_COLOR
	var border_width: int = 4 if active else 2
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style
