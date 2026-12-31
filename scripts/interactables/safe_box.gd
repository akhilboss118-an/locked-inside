extends Interactable
class_name SafeBox
## Study safe holding the Main Door Key. Opens keypad UI when interacted with.

signal keypad_requested(safe_ref: SafeBox)

var _door_mesh: MeshInstance3D

func _ready() -> void:
	collision_layer = 1 | 8
	display_label = "Locked Safe"
	add_to_group("interactables")
	var slot := Node3D.new()
	slot.name = "ModelSlot"
	add_child(slot)
	PlaceholderModels.add_box(slot, Vector3(0.68, 0.68, 0.62), Vector3(0, 0.34, 0), PlaceholderModels.make_mat(Color(0.20, 0.22, 0.25), 0.55), "Body")
	_door_mesh = PlaceholderModels.add_box(slot, Vector3(0.56, 0.56, 0.08), Vector3(0, 0.34, -0.32), PlaceholderModels.make_mat(Color(0.32, 0.34, 0.38), 0.45), "SafeDoor")
	if GameManager.safe_unlocked:
		_door_mesh.position = Vector3(-0.42, 0.34, -0.45)
	PlaceholderModels.add_box(slot, Vector3(0.14, 0.14, 0.05), Vector3(0.12, 0.38, -0.37), PlaceholderModels.make_mat(Color(0.85, 0.72, 0.28), 0.35), "Dial")

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.72, 0.72, 0.70)
	col.shape = shape
	col.position = Vector3(0, 0.36, 0)
	add_child(col)

func get_prompt(_player: Node) -> String:
	if GameManager.safe_unlocked:
		return "Safe (Unlocked — Empty)"
	return "Unlock Safe (Enter 3-Digit Code)"

func interact(_player: Node) -> void:
	if GameManager.safe_unlocked:
		GameManager.post_message("Already unlocked. You took the Main Door Key.", 2.2)
		return
	keypad_requested.emit(self)

func try_code(entered: String) -> bool:
	if entered == GameManager.safe_code:
		GameManager.safe_unlocked = true
		if _door_mesh:
			var tw := create_tween()
			tw.tween_property(_door_mesh, "position", Vector3(-0.42, 0.34, -0.45), 0.35)
		GameManager.add_item("main_key", 1, global_position)
		AudioManager.play_sfx("unlock", -3.0)
		GameManager.post_message("SAFE UNLOCKED! Main Door Key acquired — he heard the safe click open!", 3.6)
		GameManager.trigger_host_event("safe_opened", global_position, 1)
		GameManager.state_updated.emit()
		GameManager.auto_save(get_tree().get_first_node_in_group("player") as Node3D)
		return true
	AudioManager.play_sfx("locked", -5.0)
	GameManager.post_message("Wrong code! Check Master Bedroom for the note.", 2.5)
	return false
