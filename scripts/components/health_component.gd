# gdlint: ignore=max-public-methods
class_name HealthComponent
extends Node
## Reusable health container shared by party units and enemies.
##
## Tracks [member max_hp] and [member current_hp], exposes typed damage/heal
## helpers, emits [signal health_changed] and [signal died], and renders a
## simple camera-facing 3D HP bar floating above its parent node.

signal health_changed(current_hp: int, max_hp: int)
signal died

const BAR_NODE_NAME: String = "HPBar"
const BAR_FILL_RATIO_EPSILON: float = 0.0001
const BAR_BACKGROUND_COLOR: Color = Color(0.05, 0.06, 0.09, 0.9)
const BAR_LOW_COLOR: Color = Color(0.92, 0.24, 0.2, 1.0)
const BAR_MID_COLOR: Color = Color(1.0, 0.78, 0.24, 1.0)
const BAR_HIGH_COLOR: Color = Color(0.28, 0.86, 0.44, 1.0)
const BAR_BORDER_PADDING: float = 0.06
const BAR_FILL_DEPTH_OFFSET: float = 0.002
const LOW_HP_RATIO: float = 0.3
const HIGH_HP_RATIO: float = 0.6

## Maximum health. Owners call [method configure] or [method set_max_hp].
@export var max_hp: int = 100
## Width of the floating 3D HP bar in meters.
@export var bar_width: float = 1.2
## Height of the floating 3D HP bar in meters.
@export var bar_height: float = 0.14
## World-space height above the owner's origin for the floating HP bar.
@export var bar_offset_y: float = 2.35
## When false the floating HP bar is not created.
@export var show_bar: bool = true

## Current health. Initialized to [member max_hp] on ready unless configured.
var current_hp: int = 0

var _configured: bool = false
var _bar_root: Node3D = null
var _bar_owner: Node3D = null
var _fill_mesh: MeshInstance3D = null
var _fill_material: StandardMaterial3D = null


func _ready() -> void:
	if not _configured:
		current_hp = maxi(max_hp, 0)
		_configured = true
	call_deferred("_initialize_hp_bar")


func _process(_delta: float) -> void:
	_face_hp_bar_to_camera()


func _initialize_hp_bar() -> void:
	if _bar_root == null:
		_build_hp_bar()
	_update_hp_bar()
	set_process(show_bar)


## Sets the maximum and current HP to [param new_max_hp] and refills the bar.
func configure(new_max_hp: int) -> void:
	max_hp = maxi(new_max_hp, 0)
	current_hp = max_hp
	_configured = true
	_update_hp_bar()
	health_changed.emit(current_hp, max_hp)


## Updates [member max_hp] while respecting [param heal_to_full] or a full bar.
func set_max_hp(new_max_hp: int, heal_to_full: bool = false) -> void:
	var clamped_max: int = maxi(new_max_hp, 0)
	var was_full: bool = current_hp >= max_hp and max_hp > 0
	max_hp = clamped_max
	if heal_to_full or was_full:
		current_hp = max_hp
	else:
		current_hp = mini(current_hp, max_hp)
	_configured = true
	_update_hp_bar()
	health_changed.emit(current_hp, max_hp)


## Applies [param amount] damage and returns the HP actually removed.
func take_damage(amount: int) -> int:
	if amount <= 0 or not is_alive():
		return 0
	var applied: int = mini(current_hp, amount)
	current_hp -= applied
	_update_hp_bar()
	health_changed.emit(current_hp, max_hp)
	if current_hp <= 0:
		died.emit()
	return applied


## Restores up to [param amount] HP and returns the HP actually restored.
func heal(amount: int) -> int:
	if amount <= 0 or not is_alive() or max_hp <= 0:
		return 0
	var applied: int = mini(amount, max_hp - current_hp)
	if applied <= 0:
		return 0
	current_hp += applied
	_update_hp_bar()
	health_changed.emit(current_hp, max_hp)
	return applied


## Clamps and assigns [member current_hp], emitting signals when it changes.
func set_current_hp(value: int) -> void:
	var was_alive: bool = is_alive()
	var next_hp: int = clampi(value, 0, maxi(max_hp, 0))
	if next_hp == current_hp:
		return
	current_hp = next_hp
	_update_hp_bar()
	health_changed.emit(current_hp, max_hp)
	if was_alive and current_hp <= 0:
		died.emit()


## Returns true while current HP is above zero.
func is_alive() -> bool:
	return current_hp > 0


## Returns true when current HP equals maximum HP.
func is_full() -> bool:
	return max_hp > 0 and current_hp >= max_hp


## Returns the current HP as a fraction of maximum HP in the range 0..1.
func get_hp_ratio() -> float:
	if max_hp <= 0:
		return 0.0
	return clampf(float(current_hp) / float(max_hp), 0.0, 1.0)


## Returns the current HP value.
func get_current_hp() -> int:
	return current_hp


## Returns the maximum HP value.
func get_max_hp() -> int:
	return max_hp


## Returns the floating 3D HP bar root node, or null when hidden.
func get_hp_bar() -> Node3D:
	return _bar_root


func _build_hp_bar() -> void:
	if _bar_root != null or not show_bar:
		return
	var parent_node: Node = get_parent()
	if not (parent_node is Node3D):
		return
	_bar_owner = parent_node as Node3D
	_bar_root = Node3D.new()
	_bar_root.name = BAR_NODE_NAME
	_bar_root.top_level = true
	_bar_owner.add_child(_bar_root)
	_bar_root.global_position = _bar_owner.global_position + Vector3.UP * bar_offset_y

	var background: MeshInstance3D = _make_bar_quad(
		"Background",
		Vector2(bar_width + BAR_BORDER_PADDING, bar_height + BAR_BORDER_PADDING),
		BAR_BACKGROUND_COLOR
	)
	_bar_root.add_child(background)
	_fill_mesh = _make_bar_quad("Fill", Vector2(bar_width, bar_height), BAR_HIGH_COLOR)
	_fill_material = _fill_mesh.material_override as StandardMaterial3D
	_fill_mesh.position = Vector3(0.0, 0.0, BAR_FILL_DEPTH_OFFSET)
	_bar_root.add_child(_fill_mesh)


func _make_bar_quad(
	node_name: String, size: Vector2, color: Color
) -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = node_name
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	mesh_instance.mesh = quad
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.no_depth_test = true
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_instance


func _update_hp_bar() -> void:
	if _fill_mesh == null or _bar_root == null:
		return
	var ratio: float = get_hp_ratio()
	_fill_mesh.visible = ratio > 0.0
	if _fill_material != null:
		_fill_material.albedo_color = _color_for_ratio(ratio)
	if ratio <= 0.0:
		_fill_mesh.scale = Vector3(BAR_FILL_RATIO_EPSILON, 1.0, 1.0)
		_fill_mesh.position.x = -bar_width * 0.5
		return
	_fill_mesh.scale = Vector3(ratio, 1.0, 1.0)
	_fill_mesh.position.x = -bar_width * 0.5 + bar_width * ratio * 0.5


func _color_for_ratio(ratio: float) -> Color:
	if ratio <= LOW_HP_RATIO:
		return BAR_LOW_COLOR
	if ratio <= HIGH_HP_RATIO:
		return BAR_MID_COLOR
	return BAR_HIGH_COLOR


func _face_hp_bar_to_camera() -> void:
	if _bar_root == null or _bar_owner == null or not is_instance_valid(_bar_owner):
		return
	var anchor_position: Vector3 = _bar_owner.global_position + Vector3.UP * bar_offset_y
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		_bar_root.global_position = anchor_position
		return
	_bar_root.global_transform = Transform3D(camera.global_transform.basis, anchor_position)
