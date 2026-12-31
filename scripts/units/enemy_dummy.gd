class_name EnemyDummy
extends CharacterBody3D
## Stationary red target used to verify autonomous Gambit behavior.
## Lives on physics layer 3 ("enemies") and in the "enemies" group so party
## members' DetectionArea spheres can find it.

const ENEMIES_GROUP: StringName = &"enemies"
## Physics layer 3 ("enemies") bitmask.
const ENEMY_COLLISION_LAYER: int = 4


func _ready() -> void:
	add_to_group(ENEMIES_GROUP)
	collision_layer = ENEMY_COLLISION_LAYER
	collision_mask = 0


## Returns the world position Gambit runners should path toward.
func get_target_position() -> Vector3:
	return global_position
