class_name GambitTarget
extends RefCounted
## Resolved target returned by a Gambit condition evaluator.
##
## [member target_node] may be null for position-only targets, while
## [member domain] records the catalog domain that produced the target.

## Node the condition selected, when one exists.
var target_node: Node3D = null
## World position the action should use for this target.
var target_position: Vector3 = Vector3.ZERO
## Catalog domain that produced this target.
var domain: String = ""


func _init(
	node_arg: Node3D = null,
	position_arg: Vector3 = Vector3.ZERO,
	domain_arg: String = ""
) -> void:
	target_node = node_arg
	target_position = position_arg
	domain = domain_arg
