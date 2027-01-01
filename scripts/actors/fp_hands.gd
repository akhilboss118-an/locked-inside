extends Node3D
class_name FPHands
## Clean First-Person viewmodel hands using CC0 WRAD Arms (1,200 tris)
## framed from behind the camera near-plane so zero hollow shoulder caps ever show,
## with character-matched jacket sleeves on the forearms and flashlight aimed straight ahead.

const WRAD_PATH := "res://assets/models/characters/wrad_arms.glb"
const TEX_PALE := "res://assets/models/characters/arm_pale.png"

var rig_root: Node3D
var skeleton: Skeleton3D
var left_attach: Node3D
var right_attach: Node3D
var prop_mount: Node3D
var flashlight_lens: MeshInstance3D
var _torch_cone: MeshInstance3D

# Scale 0.095 + position behind near-plane hides open bicep/shoulder caps completely!
const RIG_SCALE := 0.095
var _rig_base_pos := Vector3(0.0, -0.14, 0.05)
var _left_base := Vector3(-0.28, -0.22, -0.44)
var _right_base := Vector3(0.28, -0.23, -0.46)
var _sway_offset := Vector2.ZERO
var _bob_phase: float = 0.0
var _idle_t: float = 0.0
var _action_busy: bool = false
var _action_tween: Tween
var _equipped_id: String = ""
var _using_wrad: bool = false

var _idx_bicep_l: int = -1
var _idx_bicep_r: int = -1
var _idx_fore_l: int = -1
var _idx_fore_r: int = -1
var _idx_wrist_l: int = -1
var _idx_wrist_r: int = -1
var _rest_rot: Dictionary = {}
var _finger_bones_r: Array[int] = []
var _finger_bones_l: Array[int] = []

var _reach_amount: float = 0.0
var _throw_amount: float = 0.0
var _grip_r: float = 0.30

func _ready() -> void:
	if ResourceLoader.exists(WRAD_PATH):
		_build_wrad_hands()
	else:
		_build_fallback_hands()

func _build_wrad_hands() -> void:
	var packed := load(WRAD_PATH) as PackedScene
	if packed == null:
		_build_fallback_hands()
		return
	rig_root = packed.instantiate() as Node3D
	rig_root.name = "WradArmsRig"
	rig_root.scale = Vector3.ONE * RIG_SCALE
	rig_root.position = _rig_base_pos
	add_child(rig_root)

	var c := GameManager.get_active_character()
	var skin_tex: Texture2D = load(TEX_PALE) as Texture2D if ResourceLoader.exists(TEX_PALE) else null
	for mi in rig_root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if skin_tex and m.mesh:
			for s in range(m.mesh.get_surface_count()):
				var mat := m.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					var dup := mat.duplicate() as StandardMaterial3D
					dup.albedo_texture = skin_tex
					dup.albedo_color = Color(0.96, 0.88, 0.84)
					dup.roughness = 0.78
					m.set_surface_override_material(s, dup)

	var skels := rig_root.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	skeleton = skels[0] as Skeleton3D
	_using_wrad = true

	_idx_bicep_l = skeleton.find_bone("bicep.l")
	_idx_bicep_r = skeleton.find_bone("bicep.r")
	_idx_fore_l = skeleton.find_bone("forearm.l")
	_idx_fore_r = skeleton.find_bone("forearm.r")
	_idx_wrist_l = skeleton.find_bone("wrist.l")
	_idx_wrist_r = skeleton.find_bone("wrist.r")
	for bi in [_idx_bicep_l, _idx_bicep_r, _idx_fore_l, _idx_fore_r, _idx_wrist_l, _idx_wrist_r]:
		if bi >= 0:
			_rest_rot[bi] = skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()

	for i in range(skeleton.get_bone_count()):
		var bn := skeleton.get_bone_name(i)
		if bn.begins_with("finger_"):
			_rest_rot[i] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
			if bn.ends_with(".r"):
				_finger_bones_r.append(i)
			elif bn.ends_with(".l"):
				_finger_bones_l.append(i)

	# Natural curled grip on left hand (flashlight) & relaxed right fingers
	_set_fingers_curl(_finger_bones_l, 0.78)
	_set_fingers_curl(_finger_bones_r, _grip_r)

	# Add soft character-matched jacket sleeves on forearms so they seamlessly enter the screen!
	var mat_sleeve := PlaceholderModels.make_mat(c.jacket_color, 0.88)
	for side in ["forearm.l", "forearm.r"]:
		if skeleton.find_bone(side) >= 0:
			var sa := BoneAttachment3D.new()
			sa.bone_name = side
			skeleton.add_child(sa)
			var sleeve := PlaceholderModels.add_cyl(sa, 0.058 / RIG_SCALE, 0.28 / RIG_SCALE, Vector3(0.0, 0.14 / RIG_SCALE, 0.0), mat_sleeve, "Sleeve_" + side, 10)
			sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Attach Flashlight onto left hand socket.l aiming STRAIGHT FORWARD (-Z)!
	var la := BoneAttachment3D.new()
	la.name = "LeftHandSocket"
	la.bone_name = "socket.l" if skeleton.find_bone("socket.l") >= 0 else "wrist.l"
	skeleton.add_child(la)
	left_attach = la

	var fl_holder := Node3D.new()
	fl_holder.name = "FlashlightHolder"
	fl_holder.scale = Vector3.ONE * (1.0 / RIG_SCALE)
	la.add_child(fl_holder)
	_build_flashlight_mesh(fl_holder)

	# Attach HeldPropMount onto right hand socket.r!
	var ra := BoneAttachment3D.new()
	ra.name = "RightHandSocket"
	ra.bone_name = "socket.r" if skeleton.find_bone("socket.r") >= 0 else "wrist.r"
	skeleton.add_child(ra)
	right_attach = ra

	prop_mount = Node3D.new()
	prop_mount.name = "HeldPropMount"
	prop_mount.scale = Vector3.ONE * (1.0 / RIG_SCALE)
	ra.add_child(prop_mount)

	# Orient Flashlight in camera-aligned forward direction after first bone update
	_apply_wrad_pose(0.0, 0.0, false, false, false, true)
	call_deferred("_align_flashlight_forward")

func _align_flashlight_forward() -> void:
	if not _using_wrad or left_attach == null:
		return
	var fl_holder := left_attach.get_node_or_null("FlashlightHolder") as Node3D
	if fl_holder == null or skeleton == null:
		return
	skeleton.force_update_all_bone_transforms()
	# Point Flashlight straight ahead toward camera -Z crosshair target!
	fl_holder.look_at(global_position + (-global_transform.basis.z * 8.0), global_transform.basis.y)

func _build_flashlight_mesh(parent: Node3D) -> void:
	var mat_dark := PlaceholderModels.make_mat(Color(0.14, 0.15, 0.18), 0.50)
	var mat_trim := PlaceholderModels.make_mat(Color(0.32, 0.34, 0.38), 0.40)
	var mat_lens := PlaceholderModels.make_mat(Color(1.0, 0.94, 0.76), 0.2, Color(1.0, 0.90, 0.65), 2.4, true)
	var fl_body := PlaceholderModels.add_cyl(parent, 0.022, 0.20, Vector3(0.0, 0.0, -0.02), mat_dark, "FlashlightBody", 8)
	fl_body.rotation_degrees.x = 90.0
	var fl_ring := PlaceholderModels.add_cyl(parent, 0.028, 0.025, Vector3(0.0, 0.0, -0.105), mat_trim, "FlashlightRing", 8)
	fl_ring.rotation_degrees.x = 90.0
	var fl_head := PlaceholderModels.add_cyl(parent, 0.034, 0.055, Vector3(0.0, 0.0, -0.14), mat_dark, "FlashlightHead", 8)
	fl_head.rotation_degrees.x = 90.0
	flashlight_lens = PlaceholderModels.add_cyl(parent, 0.029, 0.012, Vector3(0.0, 0.0, -0.17), mat_lens, "FlashlightLens", 8)
	flashlight_lens.rotation_degrees.x = 90.0
	# Feather-soft volumetric additive light-cone haze (zero hard triangle edges, 3 ALU ops!)
	_torch_cone = MeshInstance3D.new()
	_torch_cone.name = "TorchCone"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.030
	cm.bottom_radius = 0.52
	cm.height = 2.4
	cm.radial_segments = 16
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	_torch_cone.mesh = cm
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_disabled;\nuniform vec4 cone_color : source_color = vec4(1.0, 0.89, 0.66, 0.11);\nvoid fragment() {\n\tfloat edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.6);\n\tfloat along = smoothstep(0.0, 0.10, UV.y) * pow(1.0 - UV.y, 1.9);\n\tALBEDO = cone_color.rgb;\n\tALPHA = cone_color.a * edge * along;\n}\n"
	var cmat := ShaderMaterial.new()
	cmat.shader = sh
	_torch_cone.material_override = cmat
	_torch_cone.position = Vector3(0.0, 0.0, -1.36)
	_torch_cone.rotation_degrees.x = 90.0
	_torch_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_torch_cone)

func _build_fallback_hands() -> void:
	var c := GameManager.get_active_character()
	var mat_skin := PlaceholderModels.make_mat(c.skin_color, 0.78)
	var mat_sleeve := PlaceholderModels.make_mat(c.jacket_color, 0.88)
	var l := Node3D.new()
	l.name = "LeftArm"
	l.position = _left_base
	add_child(l)
	left_attach = l
	PlaceholderModels.add_cyl(l, 0.048, 0.34, Vector3(0, -0.04, 0.16), mat_sleeve, "LSleeve", 8).rotation_degrees.x = 90.0
	PlaceholderModels.add_box(l, Vector3(0.075, 0.072, 0.10), Vector3.ZERO, mat_skin, "LHand")
	_build_flashlight_mesh(l)

	var r := Node3D.new()
	r.name = "RightArm"
	r.position = _right_base
	add_child(r)
	right_attach = r
	PlaceholderModels.add_cyl(r, 0.048, 0.34, Vector3(0, -0.04, 0.16), mat_sleeve, "RSleeve", 8).rotation_degrees.x = 90.0
	PlaceholderModels.add_box(r, Vector3(0.075, 0.068, 0.10), Vector3.ZERO, mat_skin, "RHand")
	prop_mount = Node3D.new()
	prop_mount.name = "HeldPropMount"
	prop_mount.position = Vector3(-0.015, 0.045, -0.08)
	r.add_child(prop_mount)

func _set_fingers_curl(bones: Array[int], curl: float) -> void:
	if not _using_wrad or skeleton == null:
		return
	for bi in bones:
		var rest: Quaternion = _rest_rot.get(bi, Quaternion.IDENTITY)
		skeleton.set_bone_pose_rotation(bi, rest * Quaternion.from_euler(Vector3(curl * 0.85, 0.0, 0.0)))

func _set_bone_euler_offset(bi: int, euler_deg: Vector3) -> void:
	if bi < 0 or skeleton == null:
		return
	var rest: Quaternion = _rest_rot.get(bi, Quaternion.IDENTITY)
	var offs := Quaternion.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z)))
	skeleton.set_bone_pose_rotation(bi, rest * offs)

func _apply_wrad_pose(bob_sin: float, bob_cos: float, sprinting: bool, crouching: bool, hidden: bool, fl_on: bool) -> void:
	if not _using_wrad or skeleton == null:
		return
	var swing := 8.0 if sprinting else (2.0 if crouching else 4.2)
	# Lift forearms forward & slightly inward so ONLY clean forearms + hands appear at lower screen corners!
	var l_pitch := (-10.0 if not fl_on else 22.0) + bob_sin * swing
	var r_pitch := 18.0 - bob_sin * swing + _reach_amount * 28.0 + _throw_amount * -36.0
	if hidden:
		l_pitch -= 28.0
		r_pitch -= 28.0
	_set_bone_euler_offset(_idx_bicep_l, Vector3(l_pitch, 10.0, -4.0))
	_set_bone_euler_offset(_idx_bicep_r, Vector3(r_pitch, -10.0, 4.0))
	_set_bone_euler_offset(_idx_fore_l, Vector3(36.0 + bob_cos * 2.0, -6.0, 0.0))
	_set_bone_euler_offset(_idx_fore_r, Vector3(32.0 - bob_cos * 2.0 - _reach_amount * 18.0, 6.0, 0.0))
	_set_bone_euler_offset(_idx_wrist_l, Vector3(6.0 if fl_on else -16.0, 0.0, 0.0))
	_set_bone_euler_offset(_idx_wrist_r, Vector3(-_reach_amount * 14.0 + _throw_amount * 24.0, 0.0, 0.0))

func add_look_sway(dx: float, dy: float) -> void:
	_sway_offset.x = clampf(_sway_offset.x - dx * 0.00045, -0.036, 0.036)
	_sway_offset.y = clampf(_sway_offset.y + dy * 0.00038, -0.030, 0.030)

func update_motion(delta: float, move_speed: float, sprinting: bool, crouching: bool, hidden: bool, fl_on: bool) -> void:
	_idle_t += delta
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, delta * 9.0)

	if flashlight_lens:
		flashlight_lens.material_override = (
			PlaceholderModels.make_mat(Color(1.0, 0.94, 0.76), 0.2, Color(1.0, 0.90, 0.65), 2.4, true)
			if fl_on else PlaceholderModels.make_mat(Color(0.28, 0.28, 0.30), 0.5)
		)
	if _torch_cone:
		_torch_cone.visible = fl_on and not hidden

	var hide_drop := -0.36 if hidden else 0.0
	var crouch_drop := -0.04 if crouching else 0.0
	var bob_sin := 0.0
	var bob_cos := 0.0
	var bob_y := sin(_idle_t * 1.9) * 0.005
	var bob_x := 0.0

	if move_speed > 0.25 and not hidden:
		var freq := 11.8 if sprinting else (5.5 if crouching else 8.2)
		var amp_y := 0.022 if sprinting else (0.007 if crouching else 0.013)
		var amp_x := 0.016 if sprinting else (0.006 if crouching else 0.010)
		_bob_phase += delta * freq
		bob_sin = sin(_bob_phase)
		bob_cos = cos(_bob_phase * 0.5)
		bob_y = absf(bob_sin) * amp_y
		bob_x = bob_cos * amp_x
	else:
		_bob_phase = lerpf(_bob_phase, 0.0, delta * 3.0)

	if _using_wrad and rig_root:
		var target := _rig_base_pos + Vector3(_sway_offset.x + bob_x, _sway_offset.y + bob_y + crouch_drop + hide_drop, -_reach_amount * 0.12)
		rig_root.position = rig_root.position.lerp(target, delta * 12.0)
		_apply_wrad_pose(bob_sin, bob_cos, sprinting, crouching, hidden, fl_on)
		if left_attach:
			var fl_holder := left_attach.get_node_or_null("FlashlightHolder") as Node3D
			if fl_holder:
				fl_holder.look_at(global_position + (-global_transform.basis.z * 8.0), global_transform.basis.y)
	else:
		if left_attach:
			left_attach.position = left_attach.position.lerp(_left_base + Vector3(_sway_offset.x + bob_x * 0.6, _sway_offset.y + bob_y + crouch_drop + hide_drop, 0.0), delta * 12.0)
		if right_attach and not _action_busy:
			right_attach.position = right_attach.position.lerp(_right_base + Vector3(_sway_offset.x - bob_x, _sway_offset.y + bob_y + crouch_drop + hide_drop, 0.0), delta * 12.0)

func equip_prop(item_id: String) -> void:
	if item_id == _equipped_id:
		return
	_equipped_id = item_id
	for ch in prop_mount.get_children():
		ch.queue_free()
	if item_id.is_empty():
		_grip_r = 0.30
		_set_fingers_curl(_finger_bones_r, _grip_r)
		return
	var data := RosterCatalog.make_item(item_id)
	var holder := Node3D.new()
	prop_mount.add_child(holder)
	PlaceholderModels.build_item_placeholder(holder, item_id, data.accent_color)
	holder.scale = Vector3.ONE * 0.66
	match item_id:
		"crowbar":
			holder.rotation_degrees = Vector3(68, 0, -10)
			holder.position = Vector3(0.0, -0.02, -0.09)
		"bolt_cutters":
			holder.rotation_degrees = Vector3(72, 0, 8)
			holder.position = Vector3(0.0, -0.03, -0.08)
		"main_key":
			holder.rotation_degrees = Vector3(25, 90, 0)
			holder.position = Vector3(0.0, 0.02, -0.05)
		"bottle":
			holder.position = Vector3(0.0, -0.05, -0.04)
		"ev_ledger", "ev_recorder":
			holder.scale = Vector3.ONE * 0.56
			holder.rotation_degrees = Vector3(30, -18, 0)
	_grip_r = 0.78
	_set_fingers_curl(_finger_bones_r, _grip_r)

func play_pickup_anim(item_id: String) -> void:
	_stop_action()
	_action_busy = true
	_action_tween = create_tween()
	_action_tween.tween_property(self, "_reach_amount", 1.0, 0.14).set_trans(Tween.TRANS_SINE)
	_action_tween.parallel().tween_method(func(v: float): _set_fingers_curl(_finger_bones_r, v), _grip_r, 0.05, 0.12)
	_action_tween.tween_callback(func(): equip_prop(item_id))
	_action_tween.tween_property(self, "_reach_amount", 0.0, 0.24).set_trans(Tween.TRANS_BACK)
	_action_tween.tween_callback(func(): _action_busy = false)

func play_interact_anim() -> void:
	_stop_action()
	_action_busy = true
	_action_tween = create_tween()
	_action_tween.tween_property(self, "_reach_amount", 0.85, 0.11).set_trans(Tween.TRANS_QUAD)
	_action_tween.tween_property(self, "_reach_amount", 0.0, 0.18).set_trans(Tween.TRANS_SINE)
	_action_tween.tween_callback(func(): _action_busy = false)

func play_throw_anim() -> void:
	_stop_action()
	_action_busy = true
	_action_tween = create_tween()
	_action_tween.tween_property(self, "_throw_amount", -0.8, 0.11)
	_action_tween.tween_property(self, "_throw_amount", 1.0, 0.10).set_trans(Tween.TRANS_EXPO)
	_action_tween.tween_callback(func():
		_set_fingers_curl(_finger_bones_r, 0.05)
		if GameManager.get_item_count("bottle") <= 0 and _equipped_id == "bottle":
			equip_prop("")
	)
	_action_tween.tween_property(self, "_throw_amount", 0.0, 0.22)
	_action_tween.tween_callback(func():
		_set_fingers_curl(_finger_bones_r, _grip_r)
		_action_busy = false
	)

func _stop_action() -> void:
	if _action_tween and _action_tween.is_valid():
		_action_tween.kill()
