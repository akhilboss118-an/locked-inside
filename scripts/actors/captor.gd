extends CharacterBody3D
class_name CaptorAI
## Psychotic host AI driven by NavigationAgent3D + real FBX mesh and Mixamo AnimationLibrary.
## States: PATROL (walking), INVESTIGATE (fast walking), CHASE (sprint-paced walking + combo_punch/uppercut),
## SEARCH (throw_object / walking), COOLDOWN (sleeping_idle).
## Note: carry_walking is kept strictly separate for carrying a victim (used in IntroCutscene).

signal player_caught

enum State {
	PATROL,
	INVESTIGATE,
	CHASE,
	SEARCH,
	COOLDOWN,
}

const CAPTOR_FBX := "res://assets/models/captor/captor.glb"
const CAPTOR_ANIM_LIB := "res://assets/models/captor/captor_anims.res"

@export var patrol_speed: float = 1.15
@export var investigate_speed: float = 1.55
@export var chase_speed: float = 2.65
@export var catch_distance: float = 1.65
@export var sight_range: float = 13.0
@export var gravity: float = 16.0

var nav_agent: NavigationAgent3D
var model_slot: Node3D
var anim_player: AnimationPlayer
var state: State = State.PATROL
var patrol_points: Array[Vector3] = []

var _patrol_idx: int = 0
var _state_timer: float = 0.0
var _last_seen_pos: Vector3 = Vector3.ZERO
var _bob_t: float = 0.0
var _player_ref: PlayerController = null
var _home_pos: Vector3 = Vector3(0, 0, -5.0)
var _paused: bool = false
var _using_fbx: bool = false
var _current_anim: String = ""
var _attack_busy: bool = false
var _last_vo_ms: int = -10000
var _door_ray: RayCast3D
var _stuck_check_pos: Vector3 = Vector3.ZERO
var _stuck_timer: float = 0.0
var _chase_stuck_total: float = 0.0
var _noise_heat: float = 0.0
var _last_lure_msg_ms: int = -10000
var _cached_doors: Array[DoorInteractable] = []
var _door_scan_timer: float = 0.0

func _ready() -> void:
	collision_layer = 4  # Captor layer
	collision_mask = 1   # World
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(52.0)
	add_to_group("captor")
	apply_difficulty()

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.95
	col.shape = cap
	col.position = Vector3(0, 0.975, 0)
	add_child(col)

	model_slot = Node3D.new()
	model_slot.name = "ModelSlot"
	add_child(model_slot)
	_build_captor_visual()

	nav_agent = NavigationAgent3D.new()
	nav_agent.path_desired_distance = 0.78
	nav_agent.target_desired_distance = 0.92
	nav_agent.height = 1.95
	nav_agent.radius = 0.42
	nav_agent.avoidance_enabled = false
	add_child(nav_agent)

	# Forward door-detector ray so Host smoothly opens closed interior/bedroom doors instead of getting stuck!
	_door_ray = RayCast3D.new()
	_door_ray.name = "DoorRay"
	_door_ray.position = Vector3(0, 1.05, 0)
	_door_ray.target_position = Vector3(0, 0, -1.55)
	_door_ray.collision_mask = 8 # Interactable layer
	_door_ray.collide_with_areas = false
	_door_ray.collide_with_bodies = true
	add_child(_door_ray)

func _build_captor_visual() -> void:
	if ResourceLoader.exists(CAPTOR_FBX):
		var packed := load(CAPTOR_FBX) as PackedScene
		if packed:
			var inst := packed.instantiate() as Node3D
			if inst:
				inst.name = "CaptorFBX"
				inst.scale = Vector3.ONE * 1.92
				inst.position = Vector3.ZERO # Mixamo animations already place feet at Y=0!
				inst.rotation_degrees = Vector3(0.0, 180.0, 0.0) # Face -Z forward
				_cap_mobile_textures(inst)
				model_slot.add_child(inst)

				var aps := inst.find_children("*", "AnimationPlayer", true, false)
				if not aps.is_empty():
					anim_player = aps[0] as AnimationPlayer
				else:
					anim_player = AnimationPlayer.new()
					inst.add_child(anim_player)

				if ResourceLoader.exists(CAPTOR_ANIM_LIB):
					var lib := load(CAPTOR_ANIM_LIB) as AnimationLibrary
					if lib:
						if anim_player.has_animation_library("captor"):
							anim_player.remove_animation_library("captor")
						anim_player.add_animation_library("captor", lib)
						_attach_pencil_weapon(inst)
						_using_fbx = true
						_play_anim("walking", 1.0)
						return
	PlaceholderModels.build_captor_placeholder(model_slot)

func _attach_pencil_weapon(inst: Node3D) -> void:
	# Attach the user's low-poly wooden pencil inside Host's right hand (instead of bat/pipe)!
	if not ResourceLoader.exists("res://assets/models/items/pencil.glb"):
		return
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var sk := skels[0] as Skeleton3D
	var rh_idx := sk.find_bone("mixamorig_RightHand")
	if rh_idx < 0:
		return
	var attach := BoneAttachment3D.new()
	attach.name = "RightHandWeapon"
	attach.bone_name = "mixamorig_RightHand"
	attach.bone_idx = rh_idx
	sk.add_child(attach)

	var pps := load("res://assets/models/items/pencil.glb") as PackedScene
	if pps == null:
		return
	var pencil := pps.instantiate() as Node3D
	pencil.name = "HostPencil"
	# pencil.glb is ~13.5 units tall along Y; captor inst is scaled 1.92 -> 0.0155 gives ~0.40m menacing grip!
	pencil.scale = Vector3.ONE * 0.0155
	pencil.position = Vector3(0.0, 0.045, 0.015)
	pencil.rotation_degrees = Vector3(88.0, 0.0, 12.0)
	PlaceholderModels.prepare_imported_model(pencil)
	attach.add_child(pencil)

func _cap_mobile_textures(inst: Node3D) -> void:
	for g in inst.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PlaceholderModels.cap_mobile_textures(inst)

func _play_anim(anim_name: String, speed: float = 1.0, force: bool = false) -> void:
	if not _using_fbx or anim_player == null:
		return
	var full := "captor/" + anim_name
	if not anim_player.has_animation(full):
		return
	if _current_anim == full and not force:
		anim_player.speed_scale = speed
		return
	_current_anim = full
	anim_player.speed_scale = speed
	anim_player.play(full, 0.22)

func play_external_anim(anim_name: String, speed: float = 1.0) -> void:
	_play_anim(anim_name, speed, true)

func apply_difficulty() -> void:
	var cfg := GameManager.get_difficulty_cfg()
	patrol_speed = float(cfg["patrol_speed"])
	investigate_speed = float(cfg["investigate_speed"])
	chase_speed = float(cfg["chase_speed"])
	sight_range = float(cfg["sight_range"])
	catch_distance = float(cfg["catch_distance"])

func setup_ai(player: PlayerController, points: Array[Vector3], home: Vector3) -> void:
	apply_difficulty()
	_player_ref = player
	patrol_points = points
	_home_pos = home
	if _player_ref:
		_player_ref.noise_emitted.connect(on_noise_heard)
	GameManager.host_alert_event.connect(on_story_event)
	_cached_doors.clear()
	for d in get_tree().get_nodes_in_group("interactables"):
		if d is DoorInteractable:
			_cached_doors.append(d as DoorInteractable)
	if not patrol_points.is_empty():
		_set_target(patrol_points[0])

func get_mood_text() -> String:
	return StoryData.get_host_mood_label(GameManager.host_escalation, state == State.CHASE)

func on_story_event(event_tag: String, origin: Vector3, _bump: int) -> void:
	## Host dynamically reacts to evidence discoveries and broken lockdown steps!
	if _paused or _attack_busy:
		return
	var esc := GameManager.host_escalation
	if event_tag == "yard_gate_cut":
		# Final desperate surge toward the front exit!
		state = State.INVESTIGATE
		_state_timer = 14.0
		_set_target(origin)
		_play_anim("walking", 1.65)
		AudioManager.play_sfx("alert", -2.5, 0.85)
		AudioManager.play_voice("vo_host_gate", -0.5)
		GameManager.post_message("FINAL PURSUIT! He heard the gate chain snap!", 3.2)
		return
	if event_tag.begins_with("evidence_") and event_tag != "evidence_ev_recorder":
		AudioManager.play_voice("vo_host_ev", -2.0)
	if state != State.CHASE and state != State.COOLDOWN:
		state = State.INVESTIGATE
		_state_timer = 8.5 + esc * 1.2
		_set_target(origin)
		_play_anim("walking", 1.25 + esc * 0.08)
		AudioManager.play_sfx("alert", -7.0, 0.78)

func set_paused(p: bool) -> void:
	_paused = p

func did_witness_hide(spot_pos: Vector3) -> bool:
	if state != State.CHASE or global_position.distance_to(spot_pos) >= 6.8:
		return false
	# Ensure Host cannot unfairly witness hiding through walls or closed doors!
	var space := get_world_3d().direct_space_state
	var eye_pos := global_position + Vector3(0, 1.65, 0)
	var tgt := spot_pos + Vector3(0, 1.1, 0)
	var q := PhysicsRayQueryParameters3D.create(eye_pos, tgt, 1)
	var hit := space.intersect_ray(q)
	return hit.is_empty()

func on_noise_heard(origin: Vector3, radius: float) -> void:
	if _paused or _attack_busy or state == State.COOLDOWN:
		return
	var cfg := GameManager.get_difficulty_cfg()
	var n_mult := float(cfg["noise_mult"])
	var dist := global_position.distance_to(origin)
	# Ignore quiet everyday sounds unless Host is practically right beside you!
	if radius < 8.0:
		if dist > 3.2 * n_mult:
			return
	else:
		# Only genuinely LOUD noises (running, bumping objects, dropping/throwing, locks) stack cross-floor lure heat!
		_noise_heat = minf(2.6, _noise_heat + 0.55 * n_mult)
	var effective_radius := (radius + (_noise_heat * 5.2 if radius >= 8.0 else 0.0)) * n_mult
	if dist <= effective_radius:
		var floor_diff := origin.y - global_position.y
		_last_seen_pos = origin
		if state != State.CHASE:
			state = State.INVESTIGATE
			_state_timer = 10.0 + _noise_heat * 2.2
			_set_target(origin)
			_play_anim("walking", 0.88 + float(GameManager.host_escalation) * 0.05)
			var now_ms := Time.get_ticks_msec()
			if radius >= 11.0 and absf(floor_diff) > 1.8 and now_ms - _last_lure_msg_ms > 5500:
				_last_lure_msg_ms = now_ms
				var dir_txt := "downstairs" if floor_diff < 0.0 else "upstairs"
				GameManager.post_message("Loud noise! Footsteps are rushing %s to check!" % dir_txt, 3.0)
				AudioManager.play_sfx("alert", -9.5, 0.72)

func reset_to_patrol(delay_sec: float = 2.6) -> void:
	_attack_busy = false
	global_position = _home_pos
	velocity = Vector3.ZERO
	state = State.COOLDOWN
	_state_timer = delay_sec
	_play_anim("sleeping_idle", 1.0)
	AudioManager.set_captor_danger(0.0)
	AudioManager.set_chase_active(false)

func _physics_process(delta: float) -> void:
	if _paused or _attack_busy or _player_ref == null:
		return
	_noise_heat = maxf(0.0, _noise_heat - delta * 0.22)

	var can_see := _check_player_sight()
	var dist_to_player := global_position.distance_to(_player_ref.global_position)

	var danger := clampf(1.0 - (dist_to_player / 16.0), 0.0, 1.0)
	if state == State.CHASE:
		danger = maxf(danger, 0.72)
	AudioManager.set_captor_danger(danger)
	AudioManager.set_chase_active(state == State.CHASE)

	match state:
		State.COOLDOWN:
			_state_timer -= delta
			velocity = Vector3.ZERO
			_play_anim("sleeping_idle", 1.0)
			if _state_timer <= 0.0:
				state = State.PATROL
				_advance_patrol()
				_play_anim("walking", 0.68)
			return
		State.PATROL:
			_play_anim("walking", 0.68)
			if can_see:
				_enter_chase()
			elif nav_agent.is_navigation_finished():
				_state_timer += delta
				if _state_timer >= 1.5:
					_state_timer = 0.0
					_advance_patrol()
		State.INVESTIGATE:
			_play_anim("walking", 0.85 + float(GameManager.host_escalation) * 0.05)
			if can_see:
				_enter_chase()
			elif nav_agent.is_navigation_finished() or _state_timer <= 0.0:
				state = State.SEARCH
				_state_timer = float(GameManager.get_difficulty_cfg()["search_dur"])
				_play_anim("breathing_idle", 1.1, true)
				AudioManager.play_enemy_breath(-10.0)
			else:
				_state_timer -= delta
		State.CHASE:
			_play_anim("walking", 1.18)
			if can_see:
				_last_seen_pos = _player_ref.global_position
				_set_target(_last_seen_pos)
				_state_timer = float(GameManager.get_difficulty_cfg()["chase_lose_dur"])
			else:
				_state_timer -= delta
				if nav_agent.is_navigation_finished() or _state_timer <= 0.0:
					state = State.SEARCH
					_state_timer = float(GameManager.get_difficulty_cfg()["search_dur"])
					_play_anim("breathing_idle", 1.1, true)
					AudioManager.play_enemy_breath(-9.0)
			if dist_to_player <= catch_distance and not _player_ref.is_effectively_hidden():
				_trigger_catch_attack()
				return
		State.SEARCH:
			if can_see:
				_enter_chase()
			else:
				_state_timer -= delta
				rotate_y(delta * 1.1)
				velocity.x = 0.0
				velocity.z = 0.0
				if _state_timer <= 0.0:
					state = State.PATROL
					_advance_patrol()
					_play_anim("walking", 0.68)
				return

	var esc_mult := 1.0 + float(GameManager.host_escalation) * float(GameManager.get_difficulty_cfg()["esc_speed_mult"])
	var spd := patrol_speed
	if state == State.INVESTIGATE:
		spd = investigate_speed
	elif state == State.CHASE:
		spd = chase_speed
	spd *= esc_mult

	if not nav_agent.is_navigation_finished():
		var next_pos := nav_agent.get_next_path_position()
		var to_next := next_pos - global_position
		to_next.y = 0.0
		if to_next.length_squared() > 0.04:
			var move_dir := to_next.normalized()
			velocity.x = move_dir.x * spd
			velocity.z = move_dir.z * spd
			var target_yaw := atan2(-move_dir.x, -move_dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, delta * 7.5)
	else:
		velocity.x = move_toward(velocity.x, 0.0, spd * delta * 6.0)
		velocity.z = move_toward(velocity.z, 0.0, spd * delta * 6.0)

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	_check_and_open_blocking_door(delta)
	move_and_slide()
	_update_unstuck(delta)

	# Only run procedural sway if FBX fallback is active
	if not _using_fbx and model_slot:
		var flat_spd := Vector2(velocity.x, velocity.z).length()
		if flat_spd > 0.2:
			_bob_t += delta * flat_spd * 3.0
			model_slot.position.y = absf(sin(_bob_t)) * 0.06
		else:
			model_slot.position.y = lerpf(model_slot.position.y, 0.0, delta * 6.0)

func _check_and_open_blocking_door(delta: float = 0.1) -> void:
	if _door_ray and _door_ray.is_colliding():
		var col := _door_ray.get_collider()
		if col and col.has_method("open_by_captor"):
			col.call("open_by_captor")
			return
	# Throttled cached-door scan (5 Hz instead of scanning scene group every physics tick!)
	_door_scan_timer -= delta
	if _door_scan_timer > 0.0:
		return
	_door_scan_timer = 0.22
	for d in _cached_doors:
		if is_instance_valid(d) and d.can_captor_open():
			var dpos := d.global_position
			if absf(dpos.y - global_position.y) < 1.3 and global_position.distance_to(dpos) < 1.90:
				d.open_by_captor()
				return

func _update_unstuck(delta: float) -> void:
	if state != State.PATROL and state != State.INVESTIGATE and state != State.CHASE:
		_stuck_timer = 0.0
		_chase_stuck_total = 0.0
		_stuck_check_pos = global_position
		return
	if nav_agent == null or nav_agent.is_navigation_finished():
		_stuck_timer = 0.0
		return
	var moved := Vector2(global_position.x - _stuck_check_pos.x, global_position.z - _stuck_check_pos.z).length()
	if moved > 0.22:
		_stuck_check_pos = global_position
		_stuck_timer = 0.0
		_chase_stuck_total = 0.0
		return
	_stuck_timer += delta
	var limit := 1.15 if state == State.CHASE else 2.0
	if _stuck_timer >= limit:
		_stuck_timer = 0.0
		_stuck_check_pos = global_position
		_check_and_open_blocking_door()
		if state == State.CHASE:
			_chase_stuck_total += limit
			# Lateral wall-slide nudge + fresh path query so he rounds corners & rails instead of freezing!
			var side := global_transform.basis.x * (1.0 if int(Time.get_ticks_msec() / 1000) % 2 == 0 else -1.0)
			velocity.x = side.x * 2.8
			velocity.z = side.z * 2.8
			move_and_slide()
			_set_target(_player_ref.global_position if _check_player_sight() else _last_seen_pos)
			if _chase_stuck_total >= 3.4:
				_chase_stuck_total = 0.0
				state = State.PATROL
				_advance_patrol()
		elif state == State.PATROL:
			_advance_patrol()
		elif state == State.INVESTIGATE:
			state = State.SEARCH
			_state_timer = 2.5

func _trigger_catch_attack() -> void:
	_attack_busy = true
	velocity = Vector3.ZERO
	var atk := "uppercut" if GameManager.attempts_left <= 1 else "combo_punch"
	_play_anim(atk, 1.5, true)
	AudioManager.play_sfx("alert", -2.5, 0.72)
	AudioManager.play_voice("vo_host_caught", -0.5)
	var tw := create_tween()
	tw.tween_interval(0.55)
	tw.tween_callback(func(): player_caught.emit())

func _enter_chase() -> void:
	if state != State.CHASE:
		AudioManager.play_sfx("alert", -4.5)
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_vo_ms > 9000:
			_last_vo_ms = now_ms
			AudioManager.play_voice("vo_host_seen", -1.5)
		GameManager.post_message("HE SAW YOU! Run or hide!", 2.0)
	AudioManager.set_chase_active(true)
	state = State.CHASE
	_state_timer = float(GameManager.get_difficulty_cfg()["chase_lose_dur"])
	_last_seen_pos = _player_ref.global_position
	_set_target(_last_seen_pos)

func _advance_patrol() -> void:
	if patrol_points.is_empty():
		return
	_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
	_set_target(patrol_points[_patrol_idx])

func _set_target(pos: Vector3) -> void:
	if nav_agent:
		nav_agent.target_position = pos

func _check_player_sight() -> bool:
	if _player_ref == null or _player_ref.is_effectively_hidden():
		return false
	var eye_pos := global_position + Vector3(0, 1.65, 0)
	var target_pos := _player_ref.global_position + Vector3(0, 1.20, 0)
	var diff := target_pos - eye_pos
	var dist := diff.length()
	var cfg := GameManager.get_difficulty_cfg()
	var effective_range := sight_range + float(GameManager.host_escalation) * float(cfg["esc_sight_bonus"])
	if _player_ref.is_crouching and not _player_ref.flashlight_on:
		effective_range = float(cfg["crouch_dark_sight"])
	elif _player_ref.is_crouching:
		effective_range = float(cfg["crouch_light_sight"])
	if dist > effective_range:
		return false
	var flat_dir := Vector3(diff.x, 0, diff.z).normalized()
	var forward := -global_transform.basis.z
	if forward.dot(flat_dir) < 0.25 and dist > 2.6:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye_pos, target_pos, 1)
	var hit := space.intersect_ray(q)
	return hit.is_empty()
