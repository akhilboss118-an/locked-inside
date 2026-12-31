extends Resource
class_name ItemData
## Lightweight data description for pickups and case evidence.

enum ItemType {
	TOOL,
	KEY,
	FUSE,
	BATTERY,
	DISTRACTION,
	EVIDENCE,
}

@export var id: String = ""
@export var display_name: String = ""
@export var item_type: ItemType = ItemType.TOOL
@export var short_description: String = ""
@export var case_note: String = ""
@export var accent_color: Color = Color(0.9, 0.78, 0.3)
@export var model_scene_path: String = ""
