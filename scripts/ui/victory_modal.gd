# gdlint: ignore=max-public-methods
class_name VictoryModal
extends CanvasLayer
## Modal overlay shown when the dungeon boss dies.
##
## Displays the awarded upgrade shards and random gear drop, blocks 3D world
## clicks while open, and offers a button that unpauses and returns to Prep.

signal continue_requested
signal victory_shown(shards: int, gear: Dictionary)

const PANEL_BG_COLOR: Color = Color(0.07, 0.1, 0.16, 0.98)
const PANEL_BORDER_COLOR: Color = Color(1.0, 0.82, 0.34, 1.0)
const TITLE_COLOR: Color = Color(1.0, 0.86, 0.42, 1.0)
const SHARD_COLOR: Color = Color(0.62, 0.9, 1.0, 1.0)
const GEAR_COLOR: Color = Color(0.86, 1.0, 0.72, 1.0)
const MUTED_COLOR: Color = Color(0.7, 0.78, 0.9, 1.0)
const CONTINUE_BG_COLOR: Color = Color(0.16, 0.45, 0.3, 0.98)
const CONTINUE_BORDER_COLOR: Color = Color(0.48, 0.92, 0.64, 1.0)
const DIM_COLOR: Color = Color(0.02, 0.03, 0.05, 0.72)
const PANEL_MIN_SIZE: Vector2 = Vector2(500.0, 0.0)
const CONTINUE_MIN_SIZE: Vector2 = Vector2(260.0, 56.0)
const STAT_ATTACK_POWER: String = "attack_power"
const STAT_MAX_HP: String = "max_hp"

var _root: Control = null
var _panel: PanelContainer = null
var _shards_label: Label = null
var _gear_label: Label = null
var _gear_bonus_label: Label = null
var _continue_button: Button = null
var _is_shown: bool = false
var _shard_reward: int = 0
var _gear_reward: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	if _continue_button != null and not _continue_button.pressed.is_connected(
		_on_continue_pressed
	):
		_continue_button.pressed.connect(_on_continue_pressed)
	visible = false


func _exit_tree() -> void:
	if _is_shown and get_tree() != null:
		get_tree().paused = false


## Shows the modal with [param shards] and [param gear] rewards and pauses the tree.
func show_victory(shards: int, gear: Dictionary) -> void:
	_shard_reward = shards
	_gear_reward = gear.duplicate(true) as Dictionary
	_is_shown = true
	_refresh_reward_labels()
	visible = true
	if _root != null:
		_root.visible = true
	if get_tree() != null:
		get_tree().paused = true
	victory_shown.emit(_shard_reward, _gear_reward.duplicate(true) as Dictionary)


## Hides the modal without changing the paused state.
func hide_victory() -> void:
	_is_shown = false
	if _root != null:
		_root.visible = false
	visible = false


## Returns true while the victory modal is displayed.
func is_shown() -> bool:
	return _is_shown and _root != null and _root.visible


## Returns the shard amount awarded for the victory.
func get_shards_reward() -> int:
	return _shard_reward


## Returns a copy of the awarded gear drop.
func get_gear_reward() -> Dictionary:
	return _gear_reward.duplicate(true) as Dictionary


## Returns the modal root control that blocks world clicks.
func get_root_control() -> Control:
	return _root


## Returns the shards reward label.
func get_shards_label() -> Label:
	return _shards_label


## Returns the gear reward label.
func get_gear_label() -> Label:
	return _gear_label


## Returns the button that returns the player to the Prep Menu.
func get_continue_button() -> Button:
	return _continue_button


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "VictoryRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = DIM_COLOR
	_root.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "VictoryPanel"
	_panel.custom_minimum_size = PANEL_MIN_SIZE
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _make_panel_style())
	center.add_child(_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	_panel.add_child(margin)

	var layout: VBoxContainer = VBoxContainer.new()
	layout.name = "Layout"
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)

	var title: Label = Label.new()
	title.name = "TitleLabel"
	title.text = "VICTORY!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	layout.add_child(title)

	var subtitle: Label = Label.new()
	subtitle.name = "SubtitleLabel"
	subtitle.text = "The dungeon boss has fallen."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", MUTED_COLOR)
	layout.add_child(subtitle)

	_shards_label = Label.new()
	_shards_label.name = "ShardsLabel"
	_shards_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shards_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shards_label.add_theme_font_size_override("font_size", 21)
	_shards_label.add_theme_color_override("font_color", SHARD_COLOR)
	layout.add_child(_shards_label)

	_gear_label = Label.new()
	_gear_label.name = "GearLabel"
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gear_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_label.add_theme_font_size_override("font_size", 19)
	_gear_label.add_theme_color_override("font_color", GEAR_COLOR)
	layout.add_child(_gear_label)

	_gear_bonus_label = Label.new()
	_gear_bonus_label.name = "GearBonusLabel"
	_gear_bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_bonus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gear_bonus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_bonus_label.add_theme_font_size_override("font_size", 15)
	_gear_bonus_label.add_theme_color_override("font_color", MUTED_COLOR)
	layout.add_child(_gear_bonus_label)

	_continue_button = Button.new()
	_continue_button.name = "ContinueButton"
	_continue_button.text = "Continue to Prep"
	_continue_button.custom_minimum_size = CONTINUE_MIN_SIZE
	_continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_continue_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_continue_button.add_theme_font_size_override("font_size", 20)
	_style_continue_button(_continue_button)
	layout.add_child(_continue_button)


func _refresh_reward_labels() -> void:
	if _shards_label != null:
		_shards_label.text = "Upgrade Shards  +%d" % _shard_reward
	if _gear_label == null:
		return
	if _gear_reward.is_empty():
		_gear_label.text = "No gear dropped."
		if _gear_bonus_label != null:
			_gear_bonus_label.text = ""
		return
	var gear_name: String = str(_gear_reward.get("name", "Adventurer Gear"))
	var stat: String = str(_gear_reward.get("stat", STAT_ATTACK_POWER))
	var bonus: int = int(_gear_reward.get("bonus", 0))
	var stat_label: String = "Max HP" if stat == STAT_MAX_HP else "Attack Power"
	_gear_label.text = "Gear Drop: %s  (+%d %s)" % [gear_name, bonus, stat_label]
	if _gear_bonus_label != null:
		var unit_index: int = int(_gear_reward.get("unit_index", 0))
		var target_name: String = "Party"
		var loadout: UnitLoadout = GameSession.get_loadout(unit_index)
		if loadout != null and not loadout.display_name.is_empty():
			target_name = loadout.display_name
		_gear_bonus_label.text = "Saved to GameSession and equipped on %s." % target_name


func _make_panel_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PANEL_BG_COLOR
	style.border_color = PANEL_BORDER_COLOR
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_left = 18
	style.corner_radius_bottom_right = 18
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	style.shadow_size = 12
	return style


func _style_continue_button(button: Button) -> void:
	button.add_theme_stylebox_override(
		"normal", _make_button_style(CONTINUE_BG_COLOR, CONTINUE_BORDER_COLOR)
	)
	button.add_theme_stylebox_override(
		"hover", _make_button_style(CONTINUE_BG_COLOR.lightened(0.12), CONTINUE_BORDER_COLOR)
	)
	button.add_theme_stylebox_override(
		"pressed", _make_button_style(CONTINUE_BG_COLOR.darkened(0.15), CONTINUE_BORDER_COLOR)
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)


func _make_button_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


func _on_continue_pressed() -> void:
	if get_tree() != null:
		get_tree().paused = false
	continue_requested.emit()
	GameSession.return_to_prep()
