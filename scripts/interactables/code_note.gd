extends Interactable
class_name CodeNote
## Paper note / envelope in Master Bedroom revealing the randomized 3-digit Safe Code.

func _ready() -> void:
	collision_layer = 8
	display_label = "Torn Note"
	add_to_group("interactables")
	var slot := Node3D.new()
	slot.name = "ModelSlot"
	add_child(slot)
	var loaded := false
	if ResourceLoader.exists("res://assets/models/homely_house/letter.gltf"):
		var ps := load("res://assets/models/homely_house/letter.gltf") as PackedScene
		if ps:
			var inst := ps.instantiate() as Node3D
			inst.scale = Vector3.ONE * 0.72
			inst.rotation_degrees = Vector3(-90.0, 22.0, 0.0)
			inst.position = Vector3(0.0, 0.04, 0.0)
			slot.add_child(inst)
			loaded = true
	if not loaded:
		var accent := Color(0.95, 0.90, 0.72)
		PlaceholderModels.add_box(slot, Vector3(0.30, 0.025, 0.38), Vector3(0, 0.03, 0), PlaceholderModels.make_mat(accent, 0.85, accent, 0.25), "Note")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.45, 0.30, 0.45)
	col.shape = shape
	col.position = Vector3(0, 0.1, 0)
	add_child(col)

func get_prompt(_player: Node) -> String:
	return "Read Safe Code Note"

func interact(_player: Node) -> void:
	GameManager.safe_code_found = true
	AudioManager.play_sfx("pickup", -5.0, 1.05)
	GameManager.post_message("SAFE CODE WRITTEN: %s — Unlock the safe in Upper Study!" % GameManager.safe_code, 4.5)
	GameManager.state_updated.emit()
	GameManager.auto_save(get_tree().get_first_node_in_group("player") as Node3D)
