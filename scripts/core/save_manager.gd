extends Node
## Lightweight JSON progression & save manager for Locked Inside.
## Persists selected character, inventory, collected pickups, evidence,
## puzzle/objective progress, tutorial progress, player position/battery,
## and unlocked endings across New Game / Continue Game sessions.

const SAVE_PATH := "user://savegame.json"
const SAVE_VERSION := 1

var unlocked_endings: Array[String] = []
var pending_restore_player_state: Dictionary = {}
var _save_meta: Dictionary = {}

func _ready() -> void:
	_read_meta()

func _read_meta() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_save_meta.clear()
		unlocked_endings.clear()
		return
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		_save_meta = parsed
		unlocked_endings.clear()
		for e in _save_meta.get("unlocked_endings", []):
			var es := str(e)
			if not es.is_empty() and not unlocked_endings.has(es):
				unlocked_endings.append(es)

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func has_active_run() -> bool:
	_read_meta()
	return bool(_save_meta.get("run_active", false))

func get_save_summary() -> Dictionary:
	_read_meta()
	if _save_meta.is_empty():
		return {}
	var diff_idx := clampi(int(_save_meta.get("difficulty", SettingsManager.difficulty)), 0, 2)
	var max_att := int((GameManager.DIFFICULTY_PRESETS[diff_idx] as Dictionary).get("max_attempts", GameManager.MAX_ATTEMPTS))
	return {
		"character_id": str(_save_meta.get("character_id", "ananya")),
		"difficulty": diff_idx,
		"evidence_count": (_save_meta.get("collected_evidence", []) as Array).size(),
		"attempts_left": int(_save_meta.get("attempts_left", max_att)),
		"max_attempts": int(_save_meta.get("max_attempts", max_att)),
		"timestamp": str(_save_meta.get("timestamp", "")),
		"run_active": bool(_save_meta.get("run_active", false)),
	}

func save_game(player_node: Node3D = null) -> bool:
	var p_state: Dictionary = {}
	if player_node != null and is_instance_valid(player_node):
		var p_pos := player_node.global_position
		p_state = {
			"x": p_pos.x,
			"y": p_pos.y,
			"z": p_pos.z,
			"yaw": player_node.rotation.y,
			"battery": float(player_node.get("battery")) if player_node.get("battery") != null else 1.0,
		}
	elif not pending_restore_player_state.is_empty():
		p_state = pending_restore_player_state.duplicate()
	else:
		p_state = _save_meta.get("player_state", {})

	var payload := {
		"version": SAVE_VERSION,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"run_active": GameManager.run_active,
		"character_id": GameManager.selected_character_id,
		"difficulty": GameManager.difficulty,
		"max_attempts": GameManager.get_max_attempts(),
		"attempts_left": GameManager.attempts_left,
		"times_caught": GameManager.times_caught,
		"run_elapsed_sec": GameManager.run_elapsed_sec,
		"host_escalation": GameManager.host_escalation,
		"inventory": GameManager.inventory.duplicate(true),
		"held_item_id": GameManager.held_item_id,
		"dropped_items": GameManager.dropped_items.duplicate(true),
		"collected_evidence": GameManager.collected_evidence.duplicate(),
		"collected_pickups": GameManager.collected_pickup_ids.duplicate(),
		"discovered_whispers": GameManager.discovered_whispers.duplicate(),
		"tutorial_done": GameManager.tutorial_done.duplicate(true),
		"objectives": {
			"bedroom_door_opened": GameManager.bedroom_door_opened,
			"main_door_opened": GameManager.main_door_opened,
			"front_boards_removed": GameManager.front_boards_removed,
			"power_restored": GameManager.power_restored,
			"front_key_unlocked": GameManager.front_key_unlocked,
			"yard_gate_unlocked": GameManager.yard_gate_unlocked,
			"safe_unlocked": GameManager.safe_unlocked,
			"safe_code": GameManager.safe_code,
			"safe_code_found": GameManager.safe_code_found,
		},
		"player_state": p_state,
		"last_ending_id": GameManager.last_ending_id,
		"unlocked_endings": unlocked_endings.duplicate(),
	}

	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	_save_meta = payload
	return true

func load_game() -> bool:
	_read_meta()
	if _save_meta.is_empty():
		return false
	GameManager.restore_from_save(_save_meta)
	var ps: Variant = _save_meta.get("player_state", {})
	pending_restore_player_state = (ps as Dictionary).duplicate() if ps is Dictionary else {}
	return true

func consume_pending_player_state() -> Dictionary:
	var copy := pending_restore_player_state.duplicate()
	pending_restore_player_state.clear()
	return copy

func record_ending(ending_id: String) -> void:
	if not ending_id.is_empty() and not unlocked_endings.has(ending_id):
		unlocked_endings.append(ending_id)
	pending_restore_player_state.clear()
	save_game(null)

func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	_save_meta.clear()
	unlocked_endings.clear()
	pending_restore_player_state.clear()
