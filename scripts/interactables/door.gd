extends Interactable
class_name DoorInteractable
## Hinged door supporting interior swing, 3-lock front exit, yard gate, and holding cell rescue.

signal power_changed
signal door_opened(door_pos: Vector3)

enum DoorKind {
	INTERIOR,
	FRONT_EXIT,
	YARD_GATE,
	HOLDING_CELL,
}

@export var door_kind: DoorKind = DoorKind.INTERIOR
@export var hinge_angle_deg: float = 95.0
@export var door_width: float = 1.45
@export var door_height: float = 2.15
@export var starts_open: bool = false

var is_open: bool = false
var _hinge: Node3D
var _boards_node: Node3D
var _padlock_node: Node3D
var _status_led: MeshInstance3D
var _collider: CollisionShape3D
var _anim_tween: Tween

func setup_door(kind: DoorKind, width: float = 1.45, height: float = 2.15, open_angle: float = 95.0) -> void:
	door_kind = kind
	door_width = width
	door_height = height
	hinge_angle_deg = open_angle

func _ready() -> void:
	collision_layer = 1 | 8
	add_to_group("interactables")
	_build_visual()
	if starts_open or (door_kind == DoorKind.YARD_GATE and GameManager.yard_gate_unlocked) or (door_kind == DoorKind.HOLDING_CELL and GameManager.bedroom_door_opened):
		is_open = true
		_hinge.rotation_degrees.y = hinge_angle_deg
		if _collider:
			_collider.disabled = true
	GameManager.state_updated.connect(_refresh_locks)
	_refresh_locks()

func _build_visual() -> void:
	# Hinge pivot sits at local (-door_width/2, 0, 0) so door spans across centered doorway!
	_hinge = Node3D.new()
	_hinge.name = "HingePivot"
	_hinge.position = Vector3(-door_width * 0.5, 0.0, 0.0)
	add_child(_hinge)

	var slot := Node3D.new()
	slot.name = "ModelSlot"
	_hinge.add_child(slot)

	var body_color := Color(0.32, 0.21, 0.14)
	match door_kind:
		DoorKind.FRONT_EXIT:
			body_color = Color(0.28, 0.14, 0.14)
		DoorKind.YARD_GATE:
			body_color = Color(0.18, 0.20, 0.22)
		DoorKind.HOLDING_CELL:
			body_color = Color(0.22, 0.24, 0.27)

	if door_kind == DoorKind.YARD_GATE or door_kind == DoorKind.HOLDING_CELL:
		var mat_bar := PlaceholderModels.make_mat(body_color, 0.55)
		PlaceholderModels.add_box(slot, Vector3(door_width, 0.12, 0.08), Vector3(door_width * 0.5, 0.25, 0), mat_bar, "RailBot")
		PlaceholderModels.add_box(slot, Vector3(door_width, 0.12, 0.08), Vector3(door_width * 0.5, door_height - 0.15, 0), mat_bar, "RailTop")
		var bars := 6
		for i in range(bars):
			var bx := (float(i) / (bars - 1)) * (door_width - 0.1) + 0.05
			PlaceholderModels.add_box(slot, Vector3(0.06, door_height, 0.06), Vector3(bx, door_height * 0.5, 0), mat_bar, "Bar%d" % i)
	else:
		var built_door := false
		if ResourceLoader.exists("res://assets/models/doors/psx_doors_pack.glb"):
			var dps := load("res://assets/models/doors/psx_doors_pack.glb") as PackedScene
			if dps:
				var droot := dps.instantiate() as Node3D
				var leaf_name := "Front Door_006_001" if door_kind == DoorKind.FRONT_EXIT else "Worn Door_004_001"
				var leaf_src := droot.find_child(leaf_name, true, false) as Node3D
				if leaf_src:
					var holder := Node3D.new()
					holder.name = "PSXDoorLeaf"
					# Raw PSX leaves are Z-up (-0.98..-0.90 bottom, H=1.806) and X from -0.765..0.0 (W=0.756)
					holder.position = Vector3(door_width, door_height * 0.5 + 0.108, 0.0)
					holder.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
					holder.scale = Vector3(door_width / 0.756, 0.85, door_height / 1.806)
					var clone := leaf_src.duplicate() as Node3D
					clone.position = Vector3.ZERO
					clone.rotation = Vector3.ZERO
					clone.scale = Vector3.ONE
					PlaceholderModels.prepare_imported_model(clone)
					holder.add_child(clone)
					slot.add_child(holder)
					built_door = true
				droot.free()
		if not built_door:
			var mat := PlaceholderModels.make_mat(body_color, 0.85)
			PlaceholderModels.add_box(slot, Vector3(door_width, door_height, 0.10), Vector3(door_width * 0.5, door_height * 0.5, 0), mat, "DoorLeaf")
			var mat_knob := PlaceholderModels.make_mat(Color(0.78, 0.64, 0.26), 0.35)
			PlaceholderModels.add_box(slot, Vector3(0.12, 0.10, 0.18), Vector3(door_width - 0.18, 1.02, 0), mat_knob, "Knob")

	# Extra lock indicators on Front Exit & Yard Gate
	if door_kind == DoorKind.FRONT_EXIT:
		_boards_node = Node3D.new()
		_boards_node.name = "Boards"
		var bmat := PlaceholderModels.make_mat(Color(0.48, 0.34, 0.20), 0.92)
		var b1 := PlaceholderModels.add_box(_boards_node, Vector3(door_width + 0.22, 0.18, 0.08), Vector3(0, 1.35, -0.11), bmat, "Board1")
		b1.rotation_degrees.z = -7.0
		var b2 := PlaceholderModels.add_box(_boards_node, Vector3(door_width + 0.22, 0.18, 0.08), Vector3(0, 0.78, -0.11), bmat, "Board2")
		b2.rotation_degrees.z = 6.0
		add_child(_boards_node)

		_status_led = PlaceholderModels.add_box(self, Vector3(0.14, 0.14, 0.08), Vector3(door_width * 0.5 + 0.2, 1.55, -0.14), PlaceholderModels.make_mat(Color(0.95, 0.18, 0.18), 0.3, Color(1, 0.1, 0.1), 2.0, true), "MagLed")

	if door_kind == DoorKind.FRONT_EXIT or door_kind == DoorKind.YARD_GATE:
		_padlock_node = Node3D.new()
		_padlock_node.name = "Padlock"
		if ResourceLoader.exists("res://assets/models/polyfork/padlock.glb"):
			var pps := load("res://assets/models/polyfork/padlock.glb") as PackedScene
			if pps:
				var pinst := pps.instantiate() as Node3D
				pinst.position = Vector3(door_width * 0.5 - 0.18, 0.86, -0.14)
				pinst.scale = Vector3.ONE * 0.50
				PlaceholderModels.prepare_imported_model(pinst)
				_padlock_node.add_child(pinst)
		else:
			var pmat := PlaceholderModels.make_mat(Color(0.86, 0.68, 0.22), 0.4, Color(0.7, 0.55, 0.1), 0.4)
			PlaceholderModels.add_box(_padlock_node, Vector3(0.20, 0.24, 0.12), Vector3(door_width * 0.5 - 0.18, 1.05, -0.14), pmat, "LockBody")
		add_child(_padlock_node)

	_collider = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(door_width, door_height, 0.16)
	_collider.shape = shape
	_collider.position = Vector3(0, door_height * 0.5, 0)
	add_child(_collider)

func _refresh_locks() -> void:
	if _boards_node:
		_boards_node.visible = not GameManager.front_boards_removed
	if _status_led:
		var powered := GameManager.power_restored
		var col := Color(0.2, 0.95, 0.35) if powered else Color(0.95, 0.18, 0.18)
		_status_led.material_override = PlaceholderModels.make_mat(col, 0.3, col, 2.2, true)
	if _padlock_node:
		if door_kind == DoorKind.FRONT_EXIT:
			_padlock_node.visible = not GameManager.front_key_unlocked
		elif door_kind == DoorKind.YARD_GATE:
			_padlock_node.visible = not GameManager.yard_gate_unlocked

func get_prompt(_player: Node) -> String:
	match door_kind:
		DoorKind.INTERIOR:
			return "Close Door" if is_open else "Open Door"
		DoorKind.HOLDING_CELL:
			return "Close Bedroom Door" if is_open else "Unlatch Bedroom Door"
		DoorKind.FRONT_EXIT:
			if not GameManager.front_boards_removed:
				return "Pry Boards (Crowbar)" if GameManager.has_item("crowbar") else "Barricaded — Need Crowbar"
			if not GameManager.power_restored:
				return "Mag-Lock Offline — Restore Fuse Box"
			if not GameManager.front_key_unlocked:
				return "Unlock Deadbolt (Main Key)" if GameManager.has_item("main_key") else "Locked — Need Main Door Key"
			return "Close Front Door" if is_open else "Open Front Exit Door!"
		DoorKind.YARD_GATE:
			if not GameManager.yard_gate_unlocked:
				return "Cut Chain (Bolt Cutters)" if GameManager.has_item("bolt_cutters") else "Chained Gate — Need Bolt Cutters"
			return "Close Yard Gate" if is_open else "Open Yard Gate!"
	return "Interact"

func interact(player: Node) -> void:
	match door_kind:
		DoorKind.INTERIOR:
			_toggle_open(player)
		DoorKind.HOLDING_CELL:
			_toggle_open(player)
			if is_open and not GameManager.bedroom_door_opened:
				GameManager.bedroom_door_opened = true
				GameManager.mark_tutorial_done("door_opened")
				GameManager.post_message("Bedroom open! Unlock the Main Front Door to escape — stay quiet [C].", 4.4)
				GameManager.state_updated.emit()
				GameManager.auto_save(player as Node3D)
		DoorKind.FRONT_EXIT:
			if not GameManager.front_boards_removed:
				if GameManager.has_item("crowbar"):
					GameManager.front_boards_removed = true
					GameManager.post_message("Lockdown [1/4] broken! Next: Restore the Basement Breaker using the Dining Hall Fuse.", 3.6)
					AudioManager.play_sfx("door", -2.0, 0.72)
					_emit_noise(player, 14.0)
					GameManager.trigger_host_event("front_boards_pried", global_position, 1)
					GameManager.state_updated.emit()
					GameManager.auto_save(player as Node3D)
				else:
					GameManager.post_message("Need a Crowbar (check the Kitchen).", 2.4)
					AudioManager.play_sfx("locked", -6.0)
				return
			if not GameManager.power_restored:
				GameManager.post_message("Mag-lock has no power. Find the Fuse and restore the Breaker Box!", 3.0)
				AudioManager.play_sfx("locked", -6.0)
				return
			if not GameManager.front_key_unlocked:
				if GameManager.has_item("main_key"):
					GameManager.front_key_unlocked = true
					GameManager.post_message("Lockdown [3/4] broken! Push open the Front Exit & breach the Yard Gate!", 3.6)
					AudioManager.play_sfx("unlock", -3.0)
					GameManager.trigger_host_event("front_key_unlocked", global_position, 0)
					GameManager.state_updated.emit()
					GameManager.auto_save(player as Node3D)
				else:
					GameManager.post_message("Need Main Door Key (check the locked Safe in Upper Study).", 3.0)
					AudioManager.play_sfx("locked", -6.0)
				return
			_toggle_open(player)
			if is_open:
				if not GameManager.main_door_opened:
					GameManager.main_door_opened = true
					GameManager.post_message("Main Door open! All 4 Evidence spots are now marked (◆) — check [J], then cut the Yard Gate!", 5.2)
					GameManager.state_updated.emit()
					GameManager.auto_save(player as Node3D)
				else:
					GameManager.post_message("Yard ahead! Cut the Yard Gate chain to reach the Police Callbox.", 3.5)
		DoorKind.YARD_GATE:
			if not GameManager.yard_gate_unlocked:
				if GameManager.has_item("bolt_cutters"):
					GameManager.yard_gate_unlocked = true
					GameManager.post_message("Perimeter breached! Sprint to the Phone Booth on the road!", 3.8)
					AudioManager.play_sfx("unlock", -3.0, 0.85)
					_emit_noise(player, 18.0)
					GameManager.trigger_host_event("yard_gate_cut", global_position, 1)
					GameManager.state_updated.emit()
					GameManager.auto_save(player as Node3D)
					_toggle_open(player)
				else:
					GameManager.post_message("Need Bolt Cutters (check the Basement Boiler Room).", 2.6)
					AudioManager.play_sfx("locked", -6.0)
				return
			_toggle_open(player)

func can_captor_open() -> bool:
	return (not is_open) and (door_kind == DoorKind.INTERIOR or door_kind == DoorKind.HOLDING_CELL)

func open_by_captor() -> bool:
	if not can_captor_open():
		return false
	is_open = true
	if _anim_tween:
		_anim_tween.kill()
	_anim_tween = create_tween()
	_anim_tween.tween_property(_hinge, "rotation_degrees:y", hinge_angle_deg, 0.30).set_trans(Tween.TRANS_SINE)
	if _collider:
		_collider.disabled = true
	AudioManager.play_sfx("door", -8.0, 0.80)
	door_opened.emit(global_position)
	return true

func _toggle_open(player: Node) -> void:
	is_open = not is_open
	if _anim_tween:
		_anim_tween.kill()
	_anim_tween = create_tween()
	var target := hinge_angle_deg if is_open else 0.0
	_anim_tween.tween_property(_hinge, "rotation_degrees:y", target, 0.35).set_trans(Tween.TRANS_SINE)
	if _collider:
		_collider.disabled = is_open
	AudioManager.play_sfx("door", -7.0, 1.0 if is_open else 0.86)
	# Opening/closing doors gently while crouched stays quiet; walking doors only carry 4m!
	var is_cr: bool = (player != null and bool(player.get("is_crouching")))
	_emit_noise(player, 2.0 if is_cr else 4.0)
	door_opened.emit(global_position)

func _emit_noise(player: Node, radius: float) -> void:
	if player and player.has_method("emit_noise"):
		player.emit_noise(global_position, radius)
