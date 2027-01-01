extends Node
## Global run state for 1 selected player (from 3 girls in Main Menu),
## 3 escape attempts, connected 4-lock escape plan, mystery evidence,
## reactive Host escalation level, and cinematic endings.

signal state_updated
signal message_posted(text: String, duration: float)
signal discovery_triggered(title: String, history: String, personal: String, host_reaction: String)
signal host_alert_event(event_tag: String, pos: Vector3, escalation_bump: int)
signal item_dropped_in_world(item_id: String, world_pos: Vector3)
signal ending_triggered(ending_id: String)

const TOTAL_EVIDENCE_COUNT := 4
const MAX_ATTEMPTS := 3

const DIFFICULTY_PRESETS := {
	0: { # EASY — Forgiving story/exploration pace
		"label": "EASY",
		"max_attempts": 5,
		"patrol_speed": 0.85,
		"investigate_speed": 1.15,
		"chase_speed": 1.95,
		"sight_range": 8.5,
		"crouch_dark_sight": 3.2,
		"crouch_light_sight": 5.5,
		"catch_distance": 1.35,
		"esc_speed_mult": 0.015,
		"esc_sight_bonus": 0.35,
		"noise_mult": 0.62,
		"catch_cooldown": 10.5,
		"search_dur": 2.8,
		"chase_lose_dur": 2.8,
		"stamina_drain_mult": 0.55,
		"stamina_regen": 0.26,
		"battery_drain_mult": 0.45,
		"player_speed_mult": 1.08,
	},
	1: { # MEDIUM — New balanced default!
		"label": "MEDIUM",
		"max_attempts": 4,
		"patrol_speed": 1.00,
		"investigate_speed": 1.35,
		"chase_speed": 2.28,
		"sight_range": 10.8,
		"crouch_dark_sight": 4.2,
		"crouch_light_sight": 7.0,
		"catch_distance": 1.50,
		"esc_speed_mult": 0.025,
		"esc_sight_bonus": 0.55,
		"noise_mult": 0.80,
		"catch_cooldown": 8.0,
		"search_dur": 3.5,
		"chase_lose_dur": 3.4,
		"stamina_drain_mult": 0.75,
		"stamina_regen": 0.21,
		"battery_drain_mult": 0.70,
		"player_speed_mult": 1.04,
	},
	2: { # HARD — Previous classic tuning!
		"label": "HARD",
		"max_attempts": 3,
		"patrol_speed": 1.15,
		"investigate_speed": 1.55,
		"chase_speed": 2.65,
		"sight_range": 13.0,
		"crouch_dark_sight": 5.5,
		"crouch_light_sight": 9.0,
		"catch_distance": 1.65,
		"esc_speed_mult": 0.035,
		"esc_sight_bonus": 0.75,
		"noise_mult": 1.00,
		"catch_cooldown": 6.0,
		"search_dur": 4.2,
		"chase_lose_dur": 4.2,
		"stamina_drain_mult": 1.00,
		"stamina_regen": 0.16,
		"battery_drain_mult": 1.00,
		"player_speed_mult": 1.00,
	},
}

var selected_character_id: String = "ananya"
var _active_char_cache: CharacterData = null
var difficulty: int = 1
var attempts_left: int = 4

var inventory: Dictionary = {}
var held_item_id: String = "" # ONLY ONE physical tool/bottle held in hand at a time!
var dropped_items: Array[Dictionary] = [] # [{id, x, y, z}] persisted across Continue Game
var collected_evidence: Array[String] = [] # Safely stored in Evidence Bag (kept across catches #1 & #2!)
var collected_pickup_ids: Array[String] = []
var discovered_whispers: Array[String] = []
var tutorial_done: Dictionary = {}
var host_escalation: int = 0  # 0 (Calm) .. 4 (Furious)

## Connected lockdown escape plan progress
var bedroom_door_opened: bool = false
var main_door_opened: bool = false
var front_boards_removed: bool = false
var power_restored: bool = false
var front_key_unlocked: bool = false
var yard_gate_unlocked: bool = false
var safe_unlocked: bool = false
var safe_code: String = "472"
var safe_code_found: bool = false

## Run stats for Ending Cutscene & Police Case Report
var run_elapsed_sec: float = 0.0
var times_caught: int = 0
var run_active: bool = false
var last_ending_id: String = ""
var last_ending_summary: Dictionary = {}

func _ready() -> void:
	_rng_randomize_code()

func _process(delta: float) -> void:
	if run_active:
		run_elapsed_sec += delta

func set_selected_character(char_id: String) -> void:
	_active_char_cache = RosterCatalog.get_character_by_id(char_id)
	selected_character_id = _active_char_cache.id
	state_updated.emit()

func set_difficulty(preset: int) -> void:
	difficulty = clampi(preset, 0, 2)
	SettingsManager.set_difficulty(difficulty)
	if not run_active:
		attempts_left = get_max_attempts()
	state_updated.emit()

func get_difficulty_cfg() -> Dictionary:
	return DIFFICULTY_PRESETS.get(clampi(difficulty, 0, 2), DIFFICULTY_PRESETS[1])

func get_difficulty_label() -> String:
	return str(get_difficulty_cfg().get("label", "MEDIUM"))

func get_max_attempts() -> int:
	return int(get_difficulty_cfg().get("max_attempts", MAX_ATTEMPTS))

func start_new_run() -> void:
	_rng_randomize_code()
	difficulty = clampi(SettingsManager.difficulty, 0, 2)
	attempts_left = get_max_attempts()
	inventory.clear()
	held_item_id = ""
	dropped_items.clear()
	collected_evidence.clear()
	collected_pickup_ids.clear()
	discovered_whispers.clear()
	tutorial_done.clear()
	host_escalation = 0
	bedroom_door_opened = false
	main_door_opened = false
	front_boards_removed = false
	power_restored = false
	front_key_unlocked = false
	yard_gate_unlocked = false
	safe_unlocked = false
	safe_code_found = false
	run_elapsed_sec = 0.0
	times_caught = 0
	run_active = true
	last_ending_id = ""
	last_ending_summary.clear()
	state_updated.emit()

func restore_from_save(data: Dictionary) -> void:
	_active_char_cache = RosterCatalog.get_character_by_id(str(data.get("character_id", "ananya")))
	selected_character_id = _active_char_cache.id
	difficulty = clampi(int(data.get("difficulty", SettingsManager.difficulty)), 0, 2)
	var max_att := get_max_attempts()
	attempts_left = clampi(int(data.get("attempts_left", max_att)), 1, max_att)
	times_caught = int(data.get("times_caught", 0))
	run_elapsed_sec = float(data.get("run_elapsed_sec", 0.0))
	host_escalation = clampi(int(data.get("host_escalation", 0)), 0, 4)

	inventory.clear()
	var inv_raw: Variant = data.get("inventory", {})
	if inv_raw is Dictionary:
		for k in inv_raw.keys():
			inventory[str(k)] = int(inv_raw[k])
	held_item_id = str(data.get("held_item_id", ""))
	if held_item_id.is_empty() and not inventory.is_empty():
		held_item_id = str(inventory.keys()[0])
	dropped_items.clear()
	for di in data.get("dropped_items", []):
		if di is Dictionary:
			dropped_items.append(di)

	collected_evidence.clear()
	for e in data.get("collected_evidence", []):
		collected_evidence.append(str(e))

	collected_pickup_ids.clear()
	for pid in data.get("collected_pickups", []):
		collected_pickup_ids.append(str(pid))

	discovered_whispers.clear()
	for w in data.get("discovered_whispers", []):
		discovered_whispers.append(str(w))

	tutorial_done.clear()
	var tut_raw: Variant = data.get("tutorial_done", {})
	if tut_raw is Dictionary:
		for tk in tut_raw.keys():
			tutorial_done[str(tk)] = bool(tut_raw[tk])

	var obj: Dictionary = data.get("objectives", {})
	bedroom_door_opened = bool(obj.get("bedroom_door_opened", false))
	main_door_opened = bool(obj.get("main_door_opened", false))
	front_boards_removed = bool(obj.get("front_boards_removed", false))
	power_restored = bool(obj.get("power_restored", false))
	front_key_unlocked = bool(obj.get("front_key_unlocked", false))
	yard_gate_unlocked = bool(obj.get("yard_gate_unlocked", false))
	safe_unlocked = bool(obj.get("safe_unlocked", false))
	safe_code = str(obj.get("safe_code", safe_code))
	safe_code_found = bool(obj.get("safe_code_found", false))
	last_ending_id = str(data.get("last_ending_id", ""))
	run_active = true
	state_updated.emit()

func mark_pickup_collected(pickup_id: String) -> void:
	if not pickup_id.is_empty() and not collected_pickup_ids.has(pickup_id):
		collected_pickup_ids.append(pickup_id)

func is_pickup_collected(pickup_id: String) -> bool:
	return not pickup_id.is_empty() and collected_pickup_ids.has(pickup_id)

func mark_tutorial_done(step_key: String) -> void:
	tutorial_done[step_key] = true

func auto_save(player_node: Node3D = null) -> void:
	if run_active and has_node("/root/SaveManager"):
		get_node("/root/SaveManager").call("save_game", player_node)

func _rng_randomize_code() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	safe_code = "%d%d%d" % [rng.randi_range(1, 9), rng.randi_range(0, 9), rng.randi_range(1, 9)]

func get_active_character() -> CharacterData:
	# Cached to prevent allocating 3 new CharacterData resources on every frame!
	if _active_char_cache == null or _active_char_cache.id != selected_character_id:
		_active_char_cache = RosterCatalog.get_character_by_id(selected_character_id)
	return _active_char_cache

func has_item(item_id: String) -> bool:
	return held_item_id == item_id or int(inventory.get(item_id, 0)) > 0

func get_item_count(item_id: String) -> int:
	return 1 if held_item_id == item_id else int(inventory.get(item_id, 0))

func get_held_item_id() -> String:
	return held_item_id

func drop_held_item(drop_pos: Vector3, silent: bool = false) -> String:
	if held_item_id.is_empty():
		return ""
	var dropped := held_item_id
	held_item_id = ""
	inventory.clear()
	dropped_items.append({"id": dropped, "x": drop_pos.x, "y": drop_pos.y, "z": drop_pos.z})
	item_dropped_in_world.emit(dropped, drop_pos)
	if not silent:
		var d := RosterCatalog.make_item(dropped)
		post_message("Dropped %s! The loud clatter echoed through the house..." % d.display_name, 2.8)
		AudioManager.play_sfx("locked", -4.0, 0.72)
	state_updated.emit()
	auto_save(get_tree().get_first_node_in_group("player") as Node3D)
	return dropped

func remove_dropped_record(item_id: String, pos: Vector3) -> void:
	for i in range(dropped_items.size() - 1, -1, -1):
		var di: Dictionary = dropped_items[i]
		if str(di.get("id", "")) == item_id:
			var p := Vector3(float(di.get("x", 0.0)), float(di.get("y", 0.0)), float(di.get("z", 0.0)))
			if p.distance_to(pos) < 0.8:
				dropped_items.remove_at(i)
				return

func add_item(item_id: String, amount: int = 1, world_pos: Vector3 = Vector3.ZERO) -> void:
	var data := RosterCatalog.make_item(item_id)
	if data.item_type == ItemData.ItemType.EVIDENCE:
		# Evidences ALWAYS go safely into your Evidence Bag (never occupy hand, never lost on catch #1/#2)!
		if not collected_evidence.has(item_id):
			collected_evidence.append(item_id)
			host_escalation = mini(4, host_escalation + 1)
			var disc := StoryData.get_evidence_discovery(item_id, selected_character_id)
			discovery_triggered.emit(str(disc["title"]), str(disc["history"]), str(disc["personal"]), str(disc["host_reaction"]))
			host_alert_event.emit("evidence_" + item_id, world_pos, 0)
		AudioManager.play_sfx("evidence", -4.0)
		if item_id == "ev_recorder":
			AudioManager.play_voice("vo_tape_confession", -0.5)
	else:
		# One-item-in-hand rule: if holding something else, drop it loudly right onto the floor!
		if not held_item_id.is_empty():
			var pnode := get_tree().get_first_node_in_group("player") as Node3D
			var dpos := (pnode.global_position + (-pnode.global_transform.basis.z * 0.75) + Vector3(0, 0.06, 0)) if pnode else world_pos
			var old_id := drop_held_item(dpos, true)
			if pnode and pnode.has_method("emit_noise"):
				pnode.emit_noise(dpos, 18.0) # Swapping loudly alerts the Host across floors!
			if not old_id.is_empty():
				post_message("Hand full! Dropped %s to grab %s!" % [RosterCatalog.make_item(old_id).display_name, data.display_name], 3.4)
		inventory.clear()
		held_item_id = item_id
		inventory[item_id] = 1
		var hint := data.short_description
		match item_id:
			"crowbar":
				hint = "Step 1 ready: Use Crowbar to pry the boards off the Front Exit Door."
			"fuse":
				hint = "Step 2: Carry this Fuse down to the Basement Boiler Breaker to kill his mag-lock."
			"main_key":
				hint = "Step 3 done! Return to the Front Exit Door to turn the final deadbolt."
			"bolt_cutters":
				hint = "Final breach tool: Cut the chain padlock on the Exterior Yard Gate!"
		post_message("Holding %s — %s  ([X] Drop)" % [data.display_name, hint], 3.8)
		AudioManager.play_sfx("pickup", -5.0)
	state_updated.emit()
	auto_save(get_tree().get_first_node_in_group("player") as Node3D)

func consume_item(item_id: String, amount: int = 1) -> bool:
	if held_item_id == item_id:
		held_item_id = ""
		inventory.erase(item_id)
		state_updated.emit()
		return true
	var cur := int(inventory.get(item_id, 0))
	if cur < amount:
		return false
	inventory[item_id] = cur - amount
	if inventory[item_id] <= 0:
		inventory.erase(item_id)
	state_updated.emit()
	return true

func trigger_host_event(event_tag: String, world_pos: Vector3, bump: int = 0) -> void:
	if bump > 0:
		host_escalation = mini(4, host_escalation + bump)
	host_alert_event.emit(event_tag, world_pos, bump)
	state_updated.emit()

func try_room_whisper(room_key: String) -> bool:
	if discovered_whispers.has(room_key):
		return false
	var line := StoryData.get_room_whisper(room_key, selected_character_id)
	if line.is_empty():
		return false
	discovered_whispers.append(room_key)
	post_message(line, 4.6)
	return true

func post_message(text: String, duration: float = 2.6) -> void:
	message_posted.emit(text, duration)

func get_visible_safe_code_hint() -> String:
	if safe_code_found:
		return safe_code
	var rev := get_active_character().reveals_safe_code_digits
	if rev <= 0:
		return "??? (Search Master Bedroom)"
	var shown := safe_code.substr(0, rev)
	while shown.length() < 3:
		shown += "?"
	return "%s (%s trait hint)" % [shown, get_active_character().trait_name]

func register_caught() -> bool:
	times_caught += 1
	attempts_left = maxi(0, attempts_left - 1)
	host_escalation = mini(4, host_escalation + 1)
	# Evidences stay SAFELY in the bag on catches #1 & #2!
	# Only after the 3rd catch (Game Over) does everything restore/reset on a new run!
	state_updated.emit()
	return attempts_left > 0

func get_front_door_locks_remaining() -> int:
	var rem := 0
	if not front_boards_removed:
		rem += 1
	if not power_restored:
		rem += 1
	if not front_key_unlocked:
		rem += 1
	return rem

func is_front_door_unlocked() -> bool:
	return get_front_door_locks_remaining() == 0

func get_current_objective_text() -> String:
	## One connected believable lockdown escape plan (Bedroom -> 1 -> 2 -> 3 -> 4 -> Report!)
	if not bedroom_door_opened:
		return "Wake Up: Escape the Locked Bedroom [E]  |  Proof: %d/%d" % [collected_evidence.size(), TOTAL_EVIDENCE_COUNT]
	if not front_boards_removed:
		return "Break Lockdown [1/4]: Grab Crowbar (Kitchen) & pry Front Door boards  |  Proof: %d/%d" % [collected_evidence.size(), TOTAL_EVIDENCE_COUNT]
	if not power_restored:
		return "Break Lockdown [2/4]: Bring Fuse (Dining) to Basement Boiler Breaker  |  Proof: %d/%d" % [collected_evidence.size(), TOTAL_EVIDENCE_COUNT]
	if not front_key_unlocked:
		return "Break Lockdown [3/4]: Find Code (Master) -> Study Safe -> Front Door Key  |  Proof: %d/%d" % [collected_evidence.size(), TOTAL_EVIDENCE_COUNT]
	if not yard_gate_unlocked:
		return "Break Lockdown [4/4]: Exit Foyer & cut Yard Gate (Basement Bolt Cutters)  |  Proof: %d/%d" % [collected_evidence.size(), TOTAL_EVIDENCE_COUNT]
	if collected_evidence.size() < TOTAL_EVIDENCE_COUNT:
		return "Road Reached! Phone Booth ahead (Proof %d/%d — weak case!)" % [collected_evidence.size(), TOTAL_EVIDENCE_COUNT]
	return "All Proof Secured! Reach the Phone Booth & file the case on him!"

func trigger_ending(ending_id: String) -> void:
	run_active = false
	last_ending_id = ending_id
	var c := get_active_character()
	last_ending_summary = {
		"ending_id": ending_id,
		"player_id": c.id,
		"player_name": c.display_name,
		"player_role": c.role_title,
		"evidence_count": collected_evidence.size(),
		"total_evidence": TOTAL_EVIDENCE_COUNT,
		"evidence_ids": collected_evidence.duplicate(),
		"attempts_left": attempts_left,
		"max_attempts": get_max_attempts(),
		"difficulty": get_difficulty_label(),
		"elapsed_sec": run_elapsed_sec,
		"times_caught": times_caught,
	}
	ending_triggered.emit(ending_id)
	if has_node("/root/SaveManager"):
		get_node("/root/SaveManager").call("record_ending", ending_id)

func evaluate_and_file_case() -> void:
	if collected_evidence.size() >= TOTAL_EVIDENCE_COUNT:
		trigger_ending("full_justice")
	else:
		trigger_ending("weak_case")
