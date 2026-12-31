extends Interactable
class_name ItemPickup
## Collectible key, tool, battery, distraction bottle, or evidence item.

@export var item_id: String = "ev_newspaper"
@export var pickup_id: String = ""
var is_dropped_copy: bool = false
var _item_data: ItemData
var _slot: Node3D
var _glint: MeshInstance3D
var _base_y: float = 0.0
var _time_acc: float = 0.0
var _is_ev: bool = false
var _glint_scale: float = 0.9

func setup_item(id: String, unique_pickup_id: String = "") -> void:
	item_id = id
	pickup_id = unique_pickup_id

func _ready() -> void:
	collision_layer = 8  # Interactable only (player walks smoothly past)
	add_to_group("interactables")
	_item_data = RosterCatalog.make_item(item_id)
	display_label = _item_data.display_name

	_slot = Node3D.new()
	_slot.name = "ModelSlot"
	add_child(_slot)
	PlaceholderModels.build_item_placeholder(_slot, item_id, _item_data.accent_color)

	# Small unshaded glint diamond so items remain readable on mobile screens
	var glint_col := _item_data.accent_color
	_glint = PlaceholderModels.add_box(self, Vector3(0.08, 0.08, 0.08), Vector3(0, 0.42, 0), PlaceholderModels.make_mat(glint_col, 0.1, glint_col, 1.8, true), "Glint")
	_glint.rotation_degrees = Vector3(45, 45, 0)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.45, 0.45, 0.45)
	col.shape = shape
	col.position = Vector3(0, 0.22, 0)
	add_child(col)
	_base_y = _slot.position.y
	_is_ev = (_item_data and _item_data.item_type == ItemData.ItemType.EVIDENCE)
	var bonus := GameManager.get_active_character().evidence_highlight_bonus if _is_ev else 0.0
	_glint_scale = 1.25 if bonus > 0.0 else 0.9
	_glint.scale = Vector3.ONE * _glint_scale

func _process(delta: float) -> void:
	_time_acc += delta
	if _slot:
		_slot.position.y = _base_y + sin(_time_acc * 2.4) * 0.035
		_slot.rotate_y(delta * 0.85)
	if _glint:
		_glint.position.y = 0.40 + sin(_time_acc * 3.4) * 0.05

func get_prompt(_player: Node) -> String:
	var tag := " [EVIDENCE]" if (_item_data and _item_data.item_type == ItemData.ItemType.EVIDENCE) else ""
	return "Pick up %s%s" % [display_label, tag]

func interact(player: Node) -> void:
	if is_dropped_copy:
		GameManager.remove_dropped_record(item_id, global_position)
	elif not pickup_id.is_empty():
		GameManager.mark_pickup_collected(pickup_id)
	if player and player.has_method("on_item_picked_up"):
		player.on_item_picked_up(item_id)
	if item_id == "battery" and player.has_method("recharge_flashlight"):
		player.recharge_flashlight(0.55)
		GameManager.post_message("Flashlight recharged (+55%).", 2.2)
		AudioManager.play_sfx("pickup", -5.0, 1.15)
		GameManager.auto_save(player as Node3D)
	else:
		GameManager.add_item(item_id, 1, global_position)
	queue_free()
