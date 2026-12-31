extends StaticBody3D
class_name Interactable
## Base class for world objects the player can aim at and interact with.

@export var display_label: String = "Object"

func _ready() -> void:
	collision_layer = 1 | 8  # World (optional) + Interactable layer 4
	add_to_group("interactables")

func get_prompt(_player: Node) -> String:
	return "Interact: " + display_label

func interact(_player: Node) -> void:
	pass
