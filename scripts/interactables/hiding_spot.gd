extends Interactable
class_name HidingSpot
## Wardrobe, pantry locker, or bed hiding spot.
## Player smoothly moves inside and becomes hidden from Captor unless seen entering.

@export var spot_style: String = "wardrobe"  # "wardrobe", "locker", "bed"
@export var hide_height: float = 1.25
@export var exit_offset: Vector3 = Vector3(0.0, 0.0, -1.15)

var occupied: bool = false

func setup_spot(style: String) -> void:
	spot_style = style
	match style:
		"bed":
			display_label = "Under Bed"
			hide_height = 0.36
			exit_offset = Vector3(0.0, 0.0, -1.55)
		"locker":
			display_label = "Pantry Locker"
			hide_height = 1.30
			exit_offset = Vector3(0.0, 0.0, -1.05)
		_:
			display_label = "Wardrobe"
			hide_height = 1.25
			exit_offset = Vector3(0.0, 0.0, -1.10)

func _ready() -> void:
	collision_layer = 1 | 8 | 16
	add_to_group("interactables")
	var slot := Node3D.new()
	slot.name = "ModelSlot"
	add_child(slot)
	PlaceholderModels.build_hiding_spot_placeholder(slot, spot_style)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	match spot_style:
		"bed":
			shape.size = Vector3(1.55, 0.90, 2.10)
			col.position = Vector3(0, 0.45, 0)
		"locker":
			shape.size = Vector3(0.95, 2.00, 0.70)
			col.position = Vector3(0, 1.00, 0)
		_:
			shape.size = Vector3(1.15, 2.05, 0.74)
			col.position = Vector3(0, 1.025, 0)
	col.shape = shape
	add_child(col)

func get_prompt(player: Node) -> String:
	if occupied and player.has_method("is_hiding_in") and player.is_hiding_in(self):
		return "Exit " + display_label
	return "Hide in " + display_label

func interact(player: Node) -> void:
	if not player.has_method("toggle_hide"):
		return
	var hide_pos := global_position + Vector3(0, hide_height, 0)
	var exit_pos := to_global(exit_offset)
	var look_dir := -global_transform.basis.z
	occupied = player.toggle_hide(self, hide_pos, exit_pos, look_dir)
	if occupied:
		GameManager.mark_tutorial_done("hid")
	AudioManager.play_sfx("door", -10.0, 1.25 if occupied else 0.95)
