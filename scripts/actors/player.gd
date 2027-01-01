extends CharacterBody3D
class_name PlayerController
## Mobile-first First-Person Survivor controller with desktop mouse/keyboard fallback.

signal noise_emitted(origin: Vector3, radius: float)
signal interact_prompt_changed(prompt: String, has_target: bool)
signal stats_changed(stamina: float, battery: float, crouching: bool, hidden: bool, flashlight_on: bool)
signal safe_keypad_requested(safe_ref: SafeBox)

@export var walk_speed: float = 3.5
@export var sprint_speed: float = 5.6
@export var crouch_speed: float = 2.0
@export var gravity: float = 16.0
@export var look_sens_mouse: float = 0.0024
@export var look_sens_touch: float = 0.0055

var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var ray: RayCast3D
var body_col: CollisionShape3D
var fp_hands: FPHands
var _dust_motes: CPUParticles3D

var touch_move_vec: Vector2 = Vector2.ZERO
var touch_sprint_held: bool = false

var is_crouching: bool = false
var is_hidden: bool = false
var _hiding_spot_ref: Node = null
var _return_pos: Vector3 = Vector3.ZERO
var _caught_entering_spot: bool = false

var flashlight_on: bool = true
var battery: float = 1.0
var stamina: float = 1.0
var _step_timer: float = 0.0
var _bump_cooldown: float = 0.0
var _head_bob_t: float = 0.0
var _pitch: float = 0.0
var _current_target: Interactable = null
var _controls_locked: bool = false

func _ready() -> void:
	collision_layer = 2  # Player layer
	collision_mask = 1   # World
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(52.0)
	add_to_group("player")
	_build_rig()
	apply_quality(SettingsManager.quality)
	SettingsManager.quality_changed.connect(apply_quality)
	GameManager.state_updated.connect(_sync_hand_prop)
	_sync_hand_prop()

func _sync_hand_prop() -> void:
	if fp_hands:
		fp_hands.equip_prop(GameManager.get_held_item_id())

func _build_rig() -> void:
	body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.70
	body_col.shape = cap
	body_col.position = Vector3(0, 0.85, 0)
	add_child(body_col)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.56, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 70.0
	camera.near = 0.1
	camera.far = 34.0
	head.add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	flashlight.position = Vector3(0.18, -0.10, -0.15)
	flashlight.light_color = Color(1.0, 0.91, 0.72)
	flashlight.light_energy = 4.2
	flashlight.spot_range = 20.5
	flashlight.spot_angle = 31.0
	flashlight.spot_attenuation = 1.55
	flashlight.shadow_enabled = false
	head.add_child(flashlight)

	ray = RayCast3D.new()
	ray.name = "InteractRay"
	ray.target_position = Vector3(0, 0, -2.85)
	ray.collision_mask = 8  # Interactable layer
	ray.collide_with_areas = false
	ray.collide_with_bodies = true
	head.add_child(ray)

	fp_hands = FPHands.new()
	fp_hands.name = "FPHands"
	camera.add_child(fp_hands)

	# Ultra-lightweight floating dust motes inside flashlight atmosphere (1 particle node, 24 specks!)
	var dust := CPUParticles3D.new()
	dust.name = "DustMotes"
	dust.position = Vector3(0.0, 0.0, -3.2)
	dust.amount = 22
	dust.lifetime = 5.5
	dust.preprocess = 2.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(2.2, 1.4, 2.2)
	dust.gravity = Vector3(0.0, -0.015, 0.0)
	dust.initial_velocity_min = 0.02
	dust.initial_velocity_max = 0.08
	dust.spread = 180.0
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := SphereMesh.new()
	pm.radius = 0.008
	pm.height = 0.016
	pm.radial_segments = 4
	pm.rings = 2
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.95, 0.90, 0.78, 0.22)
	pm.material = dmat
	dust.mesh = pm
	camera.add_child(dust)
	_dust_motes = dust

func apply_quality(preset: int) -> void:
	if flashlight:
		# Keep shadows OFF on Low & Web/Android for guaranteed low-end PC & mobile performance.
		flashlight.shadow_enabled = (preset == SettingsManager.Quality.MEDIUM and OS.get_name() != "Android" and OS.get_name() != "Web")
	if _dust_motes:
		var enable_dust := (preset == SettingsManager.Quality.MEDIUM)
		_dust_motes.visible = enable_dust
		_dust_motes.emitting = enable_dust

func set_controls_locked(locked: bool) -> void:
	_controls_locked = locked
	if locked:
		touch_move_vec = Vector2.ZERO
		touch_sprint_held = false

func add_look_delta(dx: float, dy: float, is_touch: bool = false) -> void:
	if _controls_locked:
		return
	var sens := (look_sens_touch if is_touch else look_sens_mouse) * SettingsManager.look_sensitivity
	var y_sign := -1.0 if SettingsManager.invert_y else 1.0
	rotate_y(-dx * sens)
	_pitch = clampf(_pitch - dy * sens * y_sign, deg_to_rad(-72.0), deg_to_rad(72.0))
	if head:
		head.rotation.x = _pitch
	if fp_hands:
		fp_hands.add_look_sway(dx, dy)

func _unhandled_input(event: InputEvent) -> void:
	if _controls_locked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look_delta(event.relative.x, event.relative.y, false)
	elif event is InputEventMouseButton and event.pressed and OS.get_name() != "Android":
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("interact"):
		do_interact()
	elif event.is_action_pressed("crouch"):
		toggle_crouch()
	elif event.is_action_pressed("flashlight"):
		toggle_flashlight()
	elif event.is_action_pressed("throw_item"):
		throw_distraction()
	elif event.is_action_pressed("drop_item"):
		drop_held_item()

func _physics_process(delta: float) -> void:
	_update_flashlight(delta)
	_update_interact_ray()

	if _controls_locked:
		velocity = Vector3.ZERO
		if fp_hands:
			fp_hands.update_motion(delta, 0.0, false, is_crouching, is_hidden, flashlight_on and battery > 0.0)
		stats_changed.emit(stamina, battery, is_crouching, is_hidden, flashlight_on)
		return

	if is_hidden:
		velocity = Vector3.ZERO
		stamina = minf(1.0, stamina + delta * 0.28)
		if fp_hands:
			fp_hands.update_motion(delta, 0.0, false, true, true, flashlight_on and battery > 0.0)
		stats_changed.emit(stamina, battery, is_crouching, is_hidden, flashlight_on)
		return

	var char_data := GameManager.get_active_character()
	var move_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if touch_move_vec.length_squared() > 0.01:
		move_input = touch_move_vec
	var dir := (transform.basis * Vector3(move_input.x, 0.0, move_input.y))
	if dir.length() > 1.0:
		dir = dir.normalized()

	var moving := dir.length_squared() > 0.02
	if moving:
		GameManager.mark_tutorial_done("moved")
	var wants_sprint := (Input.is_action_pressed("sprint") or touch_sprint_held) and not is_crouching and moving and stamina > 0.05
	if wants_sprint:
		GameManager.mark_tutorial_done("sprinted")
	var diff_cfg := GameManager.get_difficulty_cfg()
	var spd := walk_speed
	if is_crouching:
		spd = crouch_speed
	elif wants_sprint:
		spd = sprint_speed
		stamina = maxf(0.0, stamina - delta * 0.24 * char_data.stamina_drain_multiplier * float(diff_cfg["stamina_drain_mult"]))
	else:
		stamina = minf(1.0, stamina + delta * float(diff_cfg["stamina_regen"]))
	spd *= char_data.speed_multiplier * float(diff_cfg["player_speed_mult"])

	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# Smooth head height & footsteps + noise emission (0.48m crouch crawls straight under ALL beds!)
	_bump_cooldown = maxf(0.0, _bump_cooldown - delta)
	var target_h := 0.48 if is_crouching else 1.56
	if moving and is_on_floor():
		var freq := 11.5 if wants_sprint else (5.0 if is_crouching else 8.0)
		_head_bob_t += delta * freq
		head.position.y = lerpf(head.position.y, target_h + sin(_head_bob_t) * (0.05 if wants_sprint else 0.028), delta * 10.0)
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.30 if wants_sprint else (0.62 if is_crouching else 0.44)
			var vol := -7.0 if wants_sprint else (-18.0 if is_crouching else -12.0)
			AudioManager.play_sfx("step", vol, randf_range(0.88, 1.12))
			# Only RUNNING emits loud footsteps that attract the Host! Walking & crouching stay quiet!
			if wants_sprint:
				emit_noise(global_position, 13.0 * char_data.noise_multiplier)
		# Colliding into furniture/props while moving alerts the Host with a bump sound!
		if _bump_cooldown <= 0.0 and not is_crouching:
			for ci in range(get_slide_collision_count()):
				var col := get_slide_collision(ci)
				var nrm := col.get_normal()
				if absf(nrm.y) > 0.55:
					continue
				var collider := col.get_collider() as Node
				if collider and collider.name.ends_with("Col"):
					_bump_cooldown = 1.8
					AudioManager.play_sfx("locked", -6.0, randf_range(0.62, 0.78))
					emit_noise(global_position, (15.5 if wants_sprint else 11.5) * char_data.noise_multiplier)
					GameManager.post_message("You bumped into something! He might hear that...", 2.2)
					break
	else:
		head.position.y = lerpf(head.position.y, target_h, delta * 10.0)
		_step_timer = 0.12

	# Dynamic sprint FOV kick + visible first-person arm/prop animation
	var target_fov := 76.0 if wants_sprint else (66.0 if is_crouching else 70.0)
	camera.fov = lerpf(camera.fov, target_fov, delta * 8.0)
	if fp_hands:
		var flat_spd := Vector2(velocity.x, velocity.z).length()
		fp_hands.update_motion(delta, flat_spd, wants_sprint, is_crouching, is_hidden, flashlight_on and battery > 0.0)

	stats_changed.emit(stamina, battery, is_crouching, is_hidden, flashlight_on)

func _update_flashlight(delta: float) -> void:
	if flashlight_on and battery > 0.0:
		var drain := GameManager.get_active_character().battery_drain_multiplier * float(GameManager.get_difficulty_cfg()["battery_drain_mult"])
		battery = maxf(0.0, battery - delta * 0.0055 * drain)
		if battery <= 0.0:
			flashlight_on = false
	if flashlight:
		flashlight.visible = flashlight_on and battery > 0.0
		var low_flicker := 1.0
		if battery < 0.15 and flashlight_on:
			low_flicker = 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() * 0.02))
		flashlight.light_energy = 4.2 * low_flicker

func _update_interact_ray() -> void:
	if is_hidden and _hiding_spot_ref is Interactable:
		_current_target = _hiding_spot_ref
		interact_prompt_changed.emit(_current_target.get_prompt(self), true)
		return
	var found: Interactable = null
	if ray and ray.is_colliding():
		var col := ray.get_collider()
		if col is Interactable:
			found = col
	_current_target = found
	if found:
		interact_prompt_changed.emit(found.get_prompt(self), true)
	else:
		interact_prompt_changed.emit("", false)

func do_interact() -> void:
	if _controls_locked:
		return
	if is_hidden and _hiding_spot_ref is Interactable:
		_hiding_spot_ref.interact(self)
		return
	if _current_target:
		if _current_target is SafeBox:
			play_interact_anim()
			safe_keypad_requested.emit(_current_target)
		else:
			if not (_current_target is ItemPickup):
				play_interact_anim()
			_current_target.interact(self)

func toggle_crouch() -> void:
	if is_hidden:
		do_interact()
		return
	if is_crouching and _is_under_low_cover():
		GameManager.post_message("Crawl out from under the bed before standing up.", 1.8)
		return
	is_crouching = not is_crouching
	if is_crouching:
		GameManager.mark_tutorial_done("crouched")
	if body_col and body_col.shape is CapsuleShape3D:
		var cap := body_col.shape as CapsuleShape3D
		cap.height = 0.56 if is_crouching else 1.70
		body_col.position.y = 0.28 if is_crouching else 0.85

func _is_under_low_cover() -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.42, 0), global_position + Vector3(0, 1.48, 0), 1)
	var hit := space.intersect_ray(q)
	return not hit.is_empty()

func toggle_flashlight() -> void:
	if battery <= 0.01 and not flashlight_on:
		GameManager.post_message("Flashlight battery dead! Find a Battery Cell.", 2.2)
		AudioManager.play_sfx("click", -6.0, 0.7)
		return
	flashlight_on = not flashlight_on
	GameManager.mark_tutorial_done("flashlight_used")
	AudioManager.play_sfx("flashlight", -5.0, 1.12 if flashlight_on else 0.86)

func recharge_flashlight(amount: float) -> void:
	battery = clampf(battery + amount, 0.0, 1.0)
	if not flashlight_on:
		flashlight_on = true

func toggle_hide(spot: Node, hide_pos: Vector3, exit_pos: Vector3, look_dir: Vector3) -> bool:
	if is_hidden:
		is_hidden = false
		_hiding_spot_ref = null
		_caught_entering_spot = false
		global_position = _return_pos if _return_pos != Vector3.ZERO else exit_pos
		body_col.disabled = false
		head.position.y = 1.56
		return false
	is_hidden = true
	_hiding_spot_ref = spot
	_return_pos = exit_pos
	body_col.disabled = true
	global_position = Vector3(hide_pos.x, hide_pos.y - 1.15, hide_pos.z)
	head.position.y = 1.15
	look_at(global_position + Vector3(look_dir.x, 0, look_dir.z), Vector3.UP)
	_pitch = 0.0
	head.rotation.x = 0.0
	# If captor was already actively chasing right nearby, mark spot as witnessed!
	var captor := get_tree().get_first_node_in_group("captor")
	_caught_entering_spot = (captor != null and captor.has_method("did_witness_hide") and captor.did_witness_hide(global_position))
	return true

func force_exit_hide() -> void:
	if is_hidden:
		is_hidden = false
		_hiding_spot_ref = null
		_caught_entering_spot = false
		if body_col:
			body_col.disabled = false
		head.position.y = 1.56

func is_hiding_in(spot: Node) -> bool:
	return is_hidden and _hiding_spot_ref == spot

func is_effectively_hidden() -> bool:
	if is_hidden and not _caught_entering_spot:
		return true
	# Physically crouching under ANY bed also hides you from the Host!
	return is_crouching and _is_under_low_cover()

func emit_noise(origin: Vector3, radius: float) -> void:
	noise_emitted.emit(origin, radius)

func play_interact_anim() -> void:
	if fp_hands:
		fp_hands.play_interact_anim()

func on_item_picked_up(item_id: String) -> void:
	if fp_hands:
		var equip_id := item_id
		if item_id.begins_with("ev_") or item_id == "battery":
			equip_id = GameManager.get_held_item_id()
		fp_hands.play_pickup_anim(equip_id)

func drop_held_item() -> void:
	if is_hidden or _controls_locked:
		return
	if GameManager.get_held_item_id().is_empty():
		GameManager.post_message("Your hand is empty.", 1.6)
		return
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var drop_pos := global_position + forward * 0.82
	drop_pos.y = global_position.y + 0.05
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.8, 0), global_position + Vector3(0, 0.8, 0) + forward * 0.9, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var hp: Vector3 = hit["position"]
		drop_pos = Vector3(hp.x, global_position.y + 0.05, hp.z) - forward * 0.25
	var dropped := GameManager.drop_held_item(drop_pos, false)
	if not dropped.is_empty():
		if fp_hands:
			fp_hands.equip_prop("")
		# Loud clatter attracts the Host even from another floor!
		emit_noise(drop_pos, 18.5)

func throw_distraction() -> void:
	if is_hidden:
		return
	if not GameManager.consume_item("bottle", 1):
		GameManager.post_message("Hold a Glass Bottle first to throw it!", 1.8)
		return
	if fp_hands:
		fp_hands.play_throw_anim()
	var forward := -camera.global_transform.basis.z
	var impact := global_position + forward * 7.5
	impact.y = global_position.y + 0.1
	# Short ray check so bottle shatters against wall instead of passing through
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position + forward * 8.0, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		impact = hit["position"]
	AudioManager.play_sfx("bottle", -2.0, randf_range(0.92, 1.1))
	emit_noise(impact, 24.0) # Loud shatter pulls Host across floors!
	GameManager.post_message("Bottle shattered! He heard that from afar...", 2.6)
