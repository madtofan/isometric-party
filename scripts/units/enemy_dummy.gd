# gdlint: ignore=max-public-methods
class_name EnemyDummy
extends CharacterBody3D
## Stationary enemy target with a [HealthComponent].
##
## Lives on physics layer 3 ("enemies") and in the "enemies" group so party
## members' DetectionArea spheres and Gambit targeting can find it. Regular
## enemies read their maximum HP from the "combat.enemy_hp" tuning entry.

signal died

const ENEMIES_GROUP: StringName = &"enemies"
## Physics layer 3 ("enemies") bitmask.
const ENEMY_COLLISION_LAYER: int = 4
const ENEMY_HP_KEY: String = "combat.enemy_hp"
const DEFEATED_BODY_COLOR: Color = Color(0.22, 0.2, 0.22, 1.0)

var _is_dead: bool = false

@onready var _health_component: HealthComponent = %HealthComponent


func _ready() -> void:
	add_to_group(ENEMIES_GROUP)
	collision_layer = ENEMY_COLLISION_LAYER
	collision_mask = 0
	_setup_health()
	if not TuningRegistry.value_changed.is_connected(_on_tuning_value_changed):
		TuningRegistry.value_changed.connect(_on_tuning_value_changed)


## Returns the world position Gambit runners should path toward.
func get_target_position() -> Vector3:
	return global_position


## Returns the shared health component attached to this enemy.
func get_health_component() -> HealthComponent:
	return _health_component


## Returns true while this enemy has HP remaining.
func is_alive() -> bool:
	if _is_dead:
		return false
	if _health_component == null:
		return true
	return _health_component.is_alive()


## Returns the current HP value.
func get_current_hp() -> int:
	if _health_component == null:
		return 0
	return _health_component.current_hp


## Returns the maximum HP value.
func get_max_hp() -> int:
	if _health_component == null:
		return 0
	return _health_component.max_hp


## Returns the current HP as a fraction of maximum HP in the range 0..1.
func get_hp_ratio() -> float:
	if _health_component == null:
		return 1.0
	return _health_component.get_hp_ratio()


## Applies [param amount] damage to this enemy and returns HP removed.
func take_damage(amount: int) -> int:
	if _health_component == null or _is_dead:
		return 0
	return _health_component.take_damage(amount)


## Restores up to [param amount] HP and returns HP restored.
func heal(amount: int) -> int:
	if _health_component == null or _is_dead:
		return 0
	return _health_component.heal(amount)


func _hp_tuning_key() -> String:
	return ENEMY_HP_KEY


func _setup_health() -> void:
	if _health_component == null:
		_health_component = get_node_or_null("%HealthComponent") as HealthComponent
	if _health_component == null:
		return
	if not _health_component.died.is_connected(_on_health_died):
		_health_component.died.connect(_on_health_died)
	_health_component.configure(TuningRegistry.get_int(_hp_tuning_key()))


func _on_tuning_value_changed(key: String, _new_value: Variant) -> void:
	if key != _hp_tuning_key() or _health_component == null or _is_dead:
		return
	_health_component.set_max_hp(TuningRegistry.get_int(key))


func _on_health_died() -> void:
	if _is_dead:
		return
	_is_dead = true
	collision_layer = 0
	_apply_defeated_visuals()
	died.emit()


func _apply_defeated_visuals() -> void:
	var body_mesh: MeshInstance3D = get_node_or_null("BodyMesh") as MeshInstance3D
	if body_mesh == null:
		return
	var material: StandardMaterial3D = body_mesh.material_override as StandardMaterial3D
	if material == null:
		return
	var defeated_material: StandardMaterial3D = material.duplicate() as StandardMaterial3D
	defeated_material.albedo_color = DEFEATED_BODY_COLOR
	body_mesh.material_override = defeated_material
