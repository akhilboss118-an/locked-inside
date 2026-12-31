extends Interactable
class_name FuseBox
## Breaker box in Utility Room. Requires a Fuse Cartridge to restore house power.

signal power_restored

var _led: MeshInstance3D

func _ready() -> void:
	collision_layer = 1 | 8
	display_label = "Fuse Box"
	add_to_group("interactables")
	var slot := Node3D.new()
	slot.name = "ModelSlot"
	add_child(slot)
	var built_pf := false
	if ResourceLoader.exists("res://assets/models/polyfork/breaker_cabinet.glb"):
		var bps := load("res://assets/models/polyfork/breaker_cabinet.glb") as PackedScene
		if bps:
			var binst := bps.instantiate() as Node3D
			binst.scale = Vector3(0.56, 0.44, 0.32)
			binst.position = Vector3(0.0, 0.0, 0.02)
			binst.rotation_degrees.y = 180.0
			PlaceholderModels.prepare_imported_model(binst)
			slot.add_child(binst)
			built_pf = true
	if not built_pf:
		PlaceholderModels.add_box(slot, Vector3(0.62, 0.82, 0.24), Vector3(0, 0.41, 0), PlaceholderModels.make_mat(Color(0.24, 0.28, 0.30), 0.6), "Box")
	PlaceholderModels.add_box(slot, Vector3(0.14, 0.24, 0.08), Vector3(0, 0.36, -0.17), PlaceholderModels.make_mat(Color(0.75, 0.25, 0.20), 0.5), "Lever")
	var led_col := Color(0.2, 0.95, 0.35) if GameManager.power_restored else Color(0.95, 0.2, 0.2)
	_led = PlaceholderModels.add_box(slot, Vector3(0.12, 0.08, 0.05), Vector3(0, 0.68, -0.17), PlaceholderModels.make_mat(led_col, 0.2, led_col, 2.0, true), "StatusLed")

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.7, 0.9, 0.32)
	col.shape = shape
	col.position = Vector3(0, 0.45, 0)
	add_child(col)

func get_prompt(_player: Node) -> String:
	if GameManager.power_restored:
		return "Fuse Box (Power Online)"
	if GameManager.has_item("fuse"):
		return "Insert Fuse & Restore Power"
	return "Fuse Box (Missing Fuse Cartridge)"

func interact(player: Node) -> void:
	if GameManager.power_restored:
		GameManager.post_message("Power is already on. Front Door mag-lock is released.", 2.4)
		return
	if GameManager.consume_item("fuse", 1):
		GameManager.power_restored = true
		var green := Color(0.2, 0.95, 0.35)
		_led.material_override = PlaceholderModels.make_mat(green, 0.2, green, 2.2, true)
		AudioManager.play_sfx("power", -4.0)
		GameManager.post_message("Lockdown [2/4] broken! Emergency power back & Front Door mag-lock released!", 3.8)
		if player and player.has_method("emit_noise"):
			player.emit_noise(global_position, 16.0)
		GameManager.trigger_host_event("breaker_restored", global_position, 1)
		GameManager.state_updated.emit()
		GameManager.auto_save(player as Node3D)
		power_restored.emit()
	else:
		AudioManager.play_sfx("locked", -6.0)
		GameManager.post_message("Need a Fuse Cartridge (search the Dining Hall).", 2.6)
