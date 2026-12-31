extends Node
## Data-driven catalog of Gambit conditions and actions.
##
## Loads [constant CATALOG_PATH] on startup and exposes typed lookup helpers
## used by the Prep Menu, [GameSession], and the Gambit runtime. Returned
## entries are deep copies so callers cannot mutate the master catalog.

const CATALOG_PATH: String = "res://data/gambit_catalog.json"
const REQUIRED_CONDITION_FIELDS: Array[String] = [
	"id", "label", "domain", "rarity", "starter_unlocked", "evaluator", "params"
]
const REQUIRED_ACTION_FIELDS: Array[String] = ["id", "label", "allowed_domains"]
const VALID_DOMAINS: Array[String] = ["ENEMY", "ALLY", "TERRAIN", "SELF"]
const VALID_RARITIES: Array[String] = ["COMMON", "RARE", "SR"]
## Friendly design-doc names accepted alongside canonical catalog ids.
const CONDITION_ALIASES: Dictionary = {
	"ALLY_HP_BELOW_50": "cond_ally_hp_50",
	"cond_ally_hp_below_50": "cond_ally_hp_50",
}
const ACTION_ALIASES: Dictionary = {
	"HEAL_TARGET": "act_heal",
	"heal_target": "act_heal",
}

var _conditions: Dictionary = {}
var _condition_ids: Array[String] = []
var _actions: Dictionary = {}
var _action_ids: Array[String] = []


func _ready() -> void:
	_load_catalog()


## Returns true when [param condition_id] exists in the catalog.
func has_condition(condition_id: String) -> bool:
	return _conditions.has(_resolve_condition_id(condition_id))


## Returns a copy of the condition entry for [param condition_id], or {}.
func get_condition(condition_id: String) -> Dictionary:
	var resolved_id: String = _resolve_condition_id(condition_id)
	if not _conditions.has(resolved_id):
		return {}
	return (_conditions[resolved_id] as Dictionary).duplicate(true) as Dictionary


## Returns all condition ids in catalog order.
func get_condition_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(_condition_ids)
	return ids


## Returns true when [param action_id] exists in the catalog.
func has_action(action_id: String) -> bool:
	return _actions.has(_resolve_action_id(action_id))


## Returns a copy of the action entry for [param action_id], or {}.
func get_action(action_id: String) -> Dictionary:
	var resolved_id: String = _resolve_action_id(action_id)
	if not _actions.has(resolved_id):
		return {}
	return (_actions[resolved_id] as Dictionary).duplicate(true) as Dictionary


## Returns all action ids in catalog order.
func get_action_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(_action_ids)
	return ids


## Returns copies of every action whose allowed_domains includes [param domain].
func get_actions_for_domain(domain: String) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	for action_id: String in _action_ids:
		var action: Dictionary = _actions[action_id] as Dictionary
		var allowed: Array = action.get("allowed_domains", []) as Array
		if allowed.has(domain):
			matches.append(action.duplicate(true) as Dictionary)
	return matches


## Returns ids of every action compatible with [param domain], in catalog order.
func get_action_ids_for_domain(domain: String) -> Array[String]:
	var ids: Array[String] = []
	for action: Dictionary in get_actions_for_domain(domain):
		ids.append(str(action.get("id", "")))
	return ids


## Returns ids of conditions marked starter_unlocked in the catalog.
func get_starter_unlocked_condition_ids() -> Array[String]:
	var starter_ids: Array[String] = []
	for condition_id: String in _condition_ids:
		var condition: Dictionary = _conditions[condition_id] as Dictionary
		if bool(condition.get("starter_unlocked", false)):
			starter_ids.append(condition_id)
	return starter_ids


func _resolve_condition_id(condition_id: String) -> String:
	if CONDITION_ALIASES.has(condition_id):
		return str(CONDITION_ALIASES[condition_id])
	return condition_id


func _resolve_action_id(action_id: String) -> String:
	if ACTION_ALIASES.has(action_id):
		return str(ACTION_ALIASES[action_id])
	return action_id


func _load_catalog() -> void:
	_conditions.clear()
	_condition_ids.clear()
	_actions.clear()
	_action_ids.clear()
	if not FileAccess.file_exists(CATALOG_PATH):
		push_error("GambitCatalog: catalog not found at '%s'." % CATALOG_PATH)
		return
	var file: FileAccess = FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		push_error(
			"GambitCatalog: could not read '%s' (error %d)."
			% [CATALOG_PATH, FileAccess.get_open_error()]
		)
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("GambitCatalog: '%s' must contain a JSON object." % CATALOG_PATH)
		return
	var data: Dictionary = parsed as Dictionary
	_load_conditions(data.get("conditions", []))
	_load_actions(data.get("actions", []))


func _load_conditions(raw_conditions: Variant) -> void:
	if not (raw_conditions is Array):
		push_error("GambitCatalog: 'conditions' must be an array.")
		return
	for raw_entry: Variant in raw_conditions as Array:
		if not (raw_entry is Dictionary):
			push_error("GambitCatalog: every condition entry must be an object.")
			continue
		var entry: Dictionary = (raw_entry as Dictionary).duplicate(true) as Dictionary
		var error: String = _validate_condition_entry(entry)
		if not error.is_empty():
			push_error(error)
			continue
		var condition_id: String = str(entry["id"])
		if _conditions.has(condition_id):
			push_error("GambitCatalog: duplicate condition id '%s'." % condition_id)
			continue
		_conditions[condition_id] = entry
		_condition_ids.append(condition_id)


func _load_actions(raw_actions: Variant) -> void:
	if not (raw_actions is Array):
		push_error("GambitCatalog: 'actions' must be an array.")
		return
	for raw_entry: Variant in raw_actions as Array:
		if not (raw_entry is Dictionary):
			push_error("GambitCatalog: every action entry must be an object.")
			continue
		var entry: Dictionary = (raw_entry as Dictionary).duplicate(true) as Dictionary
		var error: String = _validate_action_entry(entry)
		if not error.is_empty():
			push_error(error)
			continue
		var action_id: String = str(entry["id"])
		if _actions.has(action_id):
			push_error("GambitCatalog: duplicate action id '%s'." % action_id)
			continue
		_actions[action_id] = entry
		_action_ids.append(action_id)


func _validate_condition_entry(entry: Dictionary) -> String:
	var condition_id: String = str(entry.get("id", ""))
	var error: String = ""
	for field: String in REQUIRED_CONDITION_FIELDS:
		if not entry.has(field):
			error = (
				"GambitCatalog: condition '%s' is missing '%s'."
				% [condition_id, field]
			)
			break
	if error.is_empty() and condition_id.is_empty():
		error = "GambitCatalog: condition entry needs a non-empty id."
	if error.is_empty() and not VALID_DOMAINS.has(str(entry.get("domain", ""))):
		error = "GambitCatalog: condition '%s' has invalid domain." % condition_id
	if error.is_empty() and not VALID_RARITIES.has(str(entry.get("rarity", ""))):
		error = "GambitCatalog: condition '%s' has invalid rarity." % condition_id
	if error.is_empty() and not (entry.get("starter_unlocked") is bool):
		error = "GambitCatalog: condition '%s' needs a bool starter_unlocked." % condition_id
	if error.is_empty() and str(entry.get("evaluator", "")).is_empty():
		error = "GambitCatalog: condition '%s' needs an evaluator key." % condition_id
	if error.is_empty() and not (entry.get("params") is Dictionary):
		error = "GambitCatalog: condition '%s' params must be an object." % condition_id
	return error


func _validate_action_entry(entry: Dictionary) -> String:
	var action_id: String = str(entry.get("id", ""))
	for field: String in REQUIRED_ACTION_FIELDS:
		if not entry.has(field):
			return "GambitCatalog: action '%s' is missing '%s'." % [action_id, field]
	if action_id.is_empty():
		return "GambitCatalog: action entry needs a non-empty id."
	if str(entry.get("label", "")).is_empty():
		return "GambitCatalog: action '%s' needs a label." % action_id
	var allowed: Variant = entry.get("allowed_domains")
	if not (allowed is Array) or (allowed as Array).is_empty():
		return "GambitCatalog: action '%s' needs allowed_domains." % action_id
	for raw_domain: Variant in allowed as Array:
		if not VALID_DOMAINS.has(str(raw_domain)):
			return "GambitCatalog: action '%s' has invalid domain '%s'." % [
				action_id, str(raw_domain)
			]
	return ""
