# gdlint: ignore=max-public-methods
class_name EnemyBoss
extends EnemyDummy
## Large dungeon boss with a higher HP pool and a telegraphed floor AoE slam.
##
## The boss periodically reveals a glowing circle on the floor for
## "combat.boss_aoe_telegraph" seconds, then damages every living party unit
## inside "combat.boss_aoe_radius" for "combat.boss_aoe_damage".

signal aoe_telegraph_started
signal aoe_impacted(hit_count: int)

const BOSS_HP_KEY: String = "combat.boss_hp"
const AOE_DAMAGE_KEY: String = "combat.boss_aoe_damage"
const AOE_RADIUS_KEY: String = "combat.boss_aoe_radius"
const AOE_TELEGRAPH_KEY: String = "combat.boss_aoe_telegraph"
const AOE_COOLDOWN_KEY: String = "combat.boss_aoe_cooldown"
const BOSSES_GROUP: StringName = &"bosses"
const PARTY_MANAGER_GROUP: StringName = &"party_manager"
const AOE_INDICATOR_HEIGHT: float = 0.07
const AOE_PULSE_MIN_ALPHA: float = 0.22
const AOE_PULSE_MAX_ALPHA: float = 0.6
const AOE_PULSE_COLOR: Color = Color(1.0, 0.22, 0.12, 1.0)

var _aoe_damage: int = 0
var _aoe_radius: float = 0.0
var _aoe_telegraph_duration: float = 0.0
var _aoe_cooldown: float = 0.0
var _aoe_cooldown_remaining: float = 0.0
var _aoe_telegraph_remaining: float = 0.0
var _aoe_telegraph_active: bool = false
var _aoe_material: StandardMaterial3D = null

@onready var _aoe_indicator: MeshInstance3D = %AoEIndicator


func _ready() -> void:
	super._ready()
	add_to_group(BOSSES_GROUP)
	_read_aoe_tuning()
	_aoe_cooldown_remaining = _aoe_cooldown
	if not TuningRegistry.value_changed.is_connected(_on_boss_tuning_changed):
		TuningRegistry.value_changed.connect(_on_boss_tuning_changed)
	_prepare_aoe_indicator()
	_hide_aoe_indicator()


func _physics_process(delta: float) -> void:
	if not is_alive():
		if _aoe_telegraph_active:
			_cancel_telegraph()
		return
	if _aoe_telegraph_active:
		_aoe_telegraph_remaining -= delta
		_update_indicator_pulse()
		if _aoe_telegraph_remaining <= 0.0:
			_resolve_aoe()
		return
	_aoe_cooldown_remaining -= delta
	if _aoe_cooldown_remaining <= 0.0:
		trigger_aoe_telegraph()


## Starts the floor telegraph circle without resolving damage yet.
func trigger_aoe_telegraph() -> void:
	if not is_alive() or _aoe_telegraph_active:
		return
	if _aoe_telegraph_duration <= 0.0 or _aoe_radius <= 0.0:
		return
	_aoe_telegraph_active = true
	_aoe_telegraph_remaining = _aoe_telegraph_duration
	_show_aoe_indicator()
	_update_indicator_pulse()
	aoe_telegraph_started.emit()


## Cancels an active telegraph without dealing damage.
func cancel_aoe_telegraph() -> void:
	if not _aoe_telegraph_active:
		return
	_cancel_telegraph()


## Returns true while the AoE warning circle is ticking down.
func is_aoe_telegraph_active() -> bool:
	return _aoe_telegraph_active


## Returns the current AoE radius in meters.
func get_aoe_radius() -> float:
	return _aoe_radius


## Returns the floor telegraph indicator node.
func get_aoe_indicator() -> MeshInstance3D:
	return _aoe_indicator


func _hp_tuning_key() -> String:
	return BOSS_HP_KEY


func _read_aoe_tuning() -> void:
	_aoe_damage = TuningRegistry.get_int(AOE_DAMAGE_KEY)
	_aoe_radius = TuningRegistry.get_float(AOE_RADIUS_KEY)
	_aoe_telegraph_duration = TuningRegistry.get_float(AOE_TELEGRAPH_KEY)
	_aoe_cooldown = TuningRegistry.get_float(AOE_COOLDOWN_KEY)


func _on_boss_tuning_changed(key: String, _new_value: Variant) -> void:
	if (
		key != AOE_DAMAGE_KEY
		and key != AOE_RADIUS_KEY
		and key != AOE_TELEGRAPH_KEY
		and key != AOE_COOLDOWN_KEY
	):
		return
	_read_aoe_tuning()
	if not _aoe_telegraph_active:
		_aoe_cooldown_remaining = minf(_aoe_cooldown_remaining, _aoe_cooldown)
	if _aoe_telegraph_active:
		_show_aoe_indicator()
		_update_indicator_pulse()


func _prepare_aoe_indicator() -> void:
	if _aoe_indicator == null:
		return
	_aoe_indicator.top_level = true
	_aoe_indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var current_material: Material = _aoe_indicator.material_override
	if current_material is StandardMaterial3D:
		_aoe_material = (current_material as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		_aoe_material = StandardMaterial3D.new()
		_aoe_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_aoe_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_aoe_material.no_depth_test = true
	_aoe_indicator.material_override = _aoe_material


func _show_aoe_indicator() -> void:
	if _aoe_indicator == null:
		return
	_aoe_indicator.visible = true
	_aoe_indicator.global_position = global_position + Vector3.UP * AOE_INDICATOR_HEIGHT
	_aoe_indicator.global_rotation = Vector3.ZERO
	_aoe_indicator.scale = Vector3(_aoe_radius, 1.0, _aoe_radius)


func _hide_aoe_indicator() -> void:
	if _aoe_indicator != null:
		_aoe_indicator.visible = false


func _update_indicator_pulse() -> void:
	if _aoe_material == null or _aoe_telegraph_duration <= 0.0:
		return
	var progress: float = 1.0 - clampf(
		_aoe_telegraph_remaining / _aoe_telegraph_duration, 0.0, 1.0
	)
	var alpha: float = lerpf(AOE_PULSE_MIN_ALPHA, AOE_PULSE_MAX_ALPHA, progress)
	_aoe_material.albedo_color = Color(
		AOE_PULSE_COLOR.r, AOE_PULSE_COLOR.g, AOE_PULSE_COLOR.b, alpha
	)


func _resolve_aoe() -> void:
	_aoe_telegraph_active = false
	_aoe_telegraph_remaining = 0.0
	_hide_aoe_indicator()
	var hit_count: int = 0
	for unit: Node3D in _get_party_units():
		if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
			continue
		if _flat_distance_to(unit.global_position) > _aoe_radius:
			continue
		if unit.has_method("take_damage"):
			unit.call("take_damage", _aoe_damage)
			hit_count += 1
	_aoe_cooldown_remaining = _aoe_cooldown
	aoe_impacted.emit(hit_count)


func _cancel_telegraph() -> void:
	_aoe_telegraph_active = false
	_aoe_telegraph_remaining = 0.0
	_hide_aoe_indicator()
	_aoe_cooldown_remaining = _aoe_cooldown


func _get_party_units() -> Array[Node3D]:
	var units: Array[Node3D] = []
	if not is_inside_tree():
		return units
	var party_node: Node = get_tree().get_first_node_in_group(PARTY_MANAGER_GROUP)
	if party_node == null or not party_node.has_method("get_units"):
		return units
	var raw: Variant = party_node.call("get_units")
	if not (raw is Array):
		return units
	for item: Variant in raw as Array:
		if item is Node3D and is_instance_valid(item):
			units.append(item as Node3D)
	return units


func _flat_distance_to(world_position: Vector3) -> float:
	var offset: Vector3 = world_position - global_position
	return Vector2(offset.x, offset.z).length()
