extends Interactable
class_name PoliceCallbox
## Outdoor Police Callbox / Cruiser trigger where players file the case to end the run.

func _ready() -> void:
	collision_layer = 1 | 8
	display_label = "Police Callbox"
	add_to_group("interactables")
	var slot := Node3D.new()
	slot.name = "ModelSlot"
	add_child(slot)
	if not PlaceholderModels.try_instantiate_override("callbox", slot):
		var mat_blue := PlaceholderModels.make_mat(Color(0.14, 0.26, 0.56), 0.55)
		var mat_trim := PlaceholderModels.make_mat(Color(0.84, 0.88, 0.94), 0.5)
		var beacon := PlaceholderModels.make_mat(Color(0.25, 0.65, 1.0), 0.2, Color(0.25, 0.65, 1.0), 2.8, true)
		PlaceholderModels.add_box(slot, Vector3(0.95, 2.05, 0.85), Vector3(0, 1.025, 0), mat_blue, "Booth")
		PlaceholderModels.add_box(slot, Vector3(1.06, 0.16, 0.96), Vector3(0, 2.10, 0), mat_trim, "Roof")
		PlaceholderModels.add_box(slot, Vector3(0.26, 0.22, 0.26), Vector3(0, 2.28, 0), beacon, "Beacon")
		PlaceholderModels.add_box(slot, Vector3(0.45, 0.42, 0.08), Vector3(0, 1.32, -0.44), PlaceholderModels.make_mat(Color(0.92, 0.92, 0.96), 0.4, Color(0.7, 0.8, 1.0), 0.6), "PhonePanel")

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.1, 2.2, 1.0)
	col.shape = shape
	col.position = Vector3(0, 1.1, 0)
	add_child(col)

func get_prompt(_player: Node) -> String:
	return "FILE CASE ON CAPTOR (%d/%d Evidence)" % [GameManager.collected_evidence.size(), GameManager.TOTAL_EVIDENCE_COUNT]

func interact(_player: Node) -> void:
	AudioManager.play_sfx("unlock", -3.0, 1.1)
	GameManager.evaluate_and_file_case()
