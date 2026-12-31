extends Node
class_name PlaceholderModels
## Central placeholder mesh builder and future .glb swap table.
## When your final low-poly .glb assets are ready, place them in res://assets/models/
## and set the matching key in MODEL_OVERRIDES below.

const MODEL_OVERRIDES: Dictionary = {
	# Polyfork CC BY 4.0 low-poly props (live!)
	"wardrobe": "res://assets/models/polyfork/wardrobe.glb",
	"bed": "res://assets/models/polyfork/bed.glb",
	"locker": "res://assets/models/polyfork/locker.glb",
	"callbox": "res://assets/models/polyfork/phone_booth.glb",
	"item_crowbar": "res://assets/models/items/crowbar.glb",
	"item_bolt_cutters": "res://assets/models/items/bolt_cutters.glb",
	"item_battery": "res://assets/models/items/battery/source/dry_cell.glb",
	"item_main_key": "res://assets/models/polyfork/key.glb",
	"item_bottle": "res://assets/models/polyfork/bottle.glb",
	"item_ev_ledger": "res://assets/models/polyfork/journal.glb",
	"item_ev_recorder": "res://assets/models/polyfork/radio_recorder.glb",
	"item_ev_newspaper": "res://assets/models/polyfork/clipboard.glb",
	"item_ev_photo": "res://assets/models/polyfork/picture_frame.glb",
	# Drop custom character/captor .glb files here later:
	# "character": "res://assets/models/characters/survivor_base.glb",
	# "captor": "res://assets/models/characters/captor.glb",
}

const MODEL_SCALES: Dictionary = {
	"bed": Vector3(0.95, 0.95, 0.95),
	"locker": Vector3(0.62, 1.05, 0.98),
	"item_crowbar": Vector3(0.50, 0.50, 0.50),
	"item_bolt_cutters": Vector3(0.32, 0.32, 0.32),
	"item_battery": Vector3(0.052, 0.052, 0.052),
	"item_main_key": Vector3(1.8, 1.8, 1.8),
	"item_bottle": Vector3(1.35, 1.35, 1.35),
	"item_ev_ledger": Vector3(1.55, 1.55, 1.55),
	"item_ev_recorder": Vector3(0.62, 0.62, 0.62),
	"item_ev_newspaper": Vector3(1.35, 1.35, 1.35),
	"item_ev_photo": Vector3(0.32, 0.32, 0.32),
}

const MODEL_ROTATIONS: Dictionary = {
	"wardrobe": Vector3(0, 180, 0),
	"locker": Vector3(0, 180, 0),
	"callbox": Vector3(0, 180, 0),
	"item_crowbar": Vector3(-90, 0, 0),
	"item_battery": Vector3(0, 0, 90),
	"item_ev_newspaper": Vector3(-90, 0, 0),
	"item_ev_photo": Vector3(-90, 0, 0),
}

static func make_mat(color: Color, roughness: float = 0.85, emission: Color = Color.BLACK, emission_energy: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	return m

static var _resized_tex_cache: Dictionary = {}

static func cap_mobile_textures(inst: Node3D) -> void:
	# Shared 512px (mobile/Web) / 1024px (desktop) cache so 4K character/captor PNGs
	# are resized ONCE per session instead of 6-10x during cutscenes!
	var max_tex := 512 if (OS.has_feature("mobile") or OS.get_name() == "Web") else 1024
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for s_idx in range(m.mesh.get_surface_count()):
			var mat := m.get_surface_override_material(s_idx)
			if mat == null:
				mat = m.mesh.surface_get_material(s_idx)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				var tex := sm.albedo_texture
				if tex and (tex.get_width() > max_tex or tex.get_height() > max_tex):
					var key := "%s_%d" % [tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_rid()), max_tex]
					var cached: Texture2D = _resized_tex_cache.get(key, null)
					if cached == null:
						var img := tex.get_image()
						if img and not img.is_empty():
							if img.is_compressed():
								img.decompress()
							img.resize(max_tex, max_tex, Image.INTERPOLATE_BILINEAR)
							cached = ImageTexture.create_from_image(img)
							_resized_tex_cache[key] = cached
					if cached:
						var dup := sm.duplicate() as StandardMaterial3D
						dup.albedo_texture = cached
						m.set_surface_override_material(s_idx, dup)

static func prepare_imported_model(inst: Node3D) -> void:
	## Mobile optimization + Polyfork vertex-color fix:
	## 1) Turns off dynamic shadow casting on decorative imported meshes.
	## 2) Enables vertex_color_use_as_albedo on surfaces carrying COLOR_0 without a texture.
	## 3) Caps oversized 4K textures via shared session cache.
	cap_mobile_textures(inst)
	for g in inst.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for s_idx in range(m.mesh.get_surface_count()):
			var arr := m.mesh.surface_get_arrays(s_idx)
			var has_vc := (arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0)
			if not has_vc:
				continue
			var mat := m.get_surface_override_material(s_idx)
			if mat == null:
				mat = m.mesh.surface_get_material(s_idx)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				if sm.albedo_texture == null and not sm.vertex_color_use_as_albedo:
					var dup := sm.duplicate() as StandardMaterial3D
					dup.vertex_color_use_as_albedo = true
					dup.vertex_color_is_srgb = false
					m.set_surface_override_material(s_idx, dup)
			elif mat == null:
				var nm := StandardMaterial3D.new()
				nm.vertex_color_use_as_albedo = true
				nm.vertex_color_is_srgb = false
				m.set_surface_override_material(s_idx, nm)

static func try_instantiate_override(key: String, parent: Node3D) -> bool:
	if not MODEL_OVERRIDES.has(key):
		return false
	var path: String = MODEL_OVERRIDES[key]
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return false
	if MODEL_SCALES.has(key):
		inst.scale = MODEL_SCALES[key]
	if MODEL_ROTATIONS.has(key):
		inst.rotation_degrees = MODEL_ROTATIONS[key]
	prepare_imported_model(inst)
	parent.add_child(inst)
	return true

static func add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, node_name: String = "Box") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func add_cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, node_name: String = "Cyl", radial_segments: int = 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = radial_segments
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

const PLAYER_MIXAMO_ANIMS := "res://assets/models/characters/player_mixamo_anims.res"

static func build_character_by_data(slot: Node3D, char_data: CharacterData, initial_anim: String = "breathing_idle") -> void:
	## Loads the real uploaded 3D model for a selectable character, normalized to ~1.75m tall,
	## feet sitting flush on Y=0, facing +Z. Auto-attaches retargeted/Mixamo AnimationLibrary
	## when a Skeleton3D is present (character_1.glb now; character_2/3 once Mixamo-rigged).
	if char_data and not char_data.model_scene_path.is_empty() and ResourceLoader.exists(char_data.model_scene_path):
		var packed := load(char_data.model_scene_path) as PackedScene
		if packed:
			var inst := packed.instantiate() as Node3D
			if inst:
				var min_y := 0.0
				var max_y := 1.0
				var found := false
				for g in inst.find_children("*", "GeometryInstance3D", true, false):
					(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# Share cached 512px/1024px textures instead of resizing 4K PNGs on every spawn!
				cap_mobile_textures(inst)
				for mi in inst.find_children("*", "MeshInstance3D", true, false):
					var m := mi as MeshInstance3D
					if m.mesh == null:
						continue
					var xf := Transform3D.IDENTITY
					var cur: Node = m
					while cur != inst and cur != null:
						if cur is Node3D:
							xf = (cur as Node3D).transform * xf
						cur = cur.get_parent()
					var b: AABB = xf * m.get_aabb()
					if not found:
						min_y = b.position.y
						max_y = b.position.y + b.size.y
						found = true
					else:
						min_y = minf(min_y, b.position.y)
						max_y = maxf(max_y, b.position.y + b.size.y)
				var raw_h := maxf(0.01, max_y - min_y)
				var scl := 1.75 / raw_h
				inst.scale = Vector3.ONE * scl
				# Mixamo-rigged characters face +Z natively; apply small shoe-sole lift so sneakers sit cleanly above Y=0
				var skels := inst.find_children("*", "Skeleton3D", true, false)
				var is_mixamo := (not skels.is_empty() and (skels[0] as Skeleton3D).find_bone("mixamorig_Hips") >= 0)
				if is_mixamo:
					var y_lift := 0.12 if char_data.id == "ananya" else (0.13 if char_data.id == "kavya" else 0.08)
					inst.position = Vector3(0.0, y_lift, 0.0)
				else:
					inst.position = Vector3(0.0, -min_y * scl, 0.0)
				inst.rotation_degrees = Vector3(0.0, 0.0 if is_mixamo else -90.0, 0.0)
				slot.add_child(inst)
				_attach_player_animations(inst, initial_anim)
				return
	build_character_placeholder(slot, char_data.jacket_color, char_data.skin_color)

static func _attach_player_animations(inst: Node3D, initial_anim: String) -> void:
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var sk := skels[0] as Skeleton3D
	var lib_path := ""
	if sk.find_bone("mixamorig_Hips") >= 0:
		lib_path = PLAYER_MIXAMO_ANIMS
	if lib_path.is_empty() or not ResourceLoader.exists(lib_path):
		return
	var lib := load(lib_path) as AnimationLibrary
	if lib == null:
		return
	var aps := inst.find_children("*", "AnimationPlayer", true, false)
	var ap: AnimationPlayer = aps[0] as AnimationPlayer if not aps.is_empty() else null
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "PlayerAnimPlayer"
		inst.add_child(ap)
	if ap.has_animation_library("player"):
		ap.remove_animation_library("player")
	ap.add_animation_library("player", lib)
	var full := "player/" + initial_anim
	if ap.has_animation(full):
		ap.play(full)

static func play_character_anim(slot: Node3D, anim_name: String, speed: float = 1.0) -> void:
	var aps := slot.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty():
		return
	var ap := aps[0] as AnimationPlayer
	var full := "player/" + anim_name
	if ap.has_animation(full):
		ap.speed_scale = speed
		ap.play(full, 0.25)

static func build_character_placeholder(slot: Node3D, jacket_color: Color, skin_color: Color) -> void:
	## Low-poly humanoid (~1.75m tall), bottom-center pivot at (0,0,0), faces -Z.
	if try_instantiate_override("character", slot):
		return
	var mat_jacket := make_mat(jacket_color, 0.85)
	var mat_pants := make_mat(Color(0.14, 0.15, 0.18), 0.9)
	var mat_skin := make_mat(skin_color, 0.78)
	var mat_hair := make_mat(Color(0.1, 0.08, 0.07), 0.9)
	var mat_shoe := make_mat(Color(0.08, 0.08, 0.09), 0.8)

	# Legs
	add_box(slot, Vector3(0.16, 0.72, 0.18), Vector3(-0.12, 0.42, 0.0), mat_pants, "LegL")
	add_box(slot, Vector3(0.16, 0.72, 0.18), Vector3(0.12, 0.42, 0.0), mat_pants, "LegR")
	# Shoes
	add_box(slot, Vector3(0.17, 0.10, 0.28), Vector3(-0.12, 0.05, -0.04), mat_shoe, "ShoeL")
	add_box(slot, Vector3(0.17, 0.10, 0.28), Vector3(0.12, 0.05, -0.04), mat_shoe, "ShoeR")
	# Torso
	add_box(slot, Vector3(0.46, 0.62, 0.26), Vector3(0.0, 1.07, 0.0), mat_jacket, "Torso")
	# Arms
	add_box(slot, Vector3(0.13, 0.56, 0.14), Vector3(-0.31, 1.05, 0.0), mat_jacket, "ArmL")
	add_box(slot, Vector3(0.13, 0.56, 0.14), Vector3(0.31, 1.05, 0.0), mat_jacket, "ArmR")
	# Head + Hair
	add_box(slot, Vector3(0.28, 0.30, 0.28), Vector3(0.0, 1.54, 0.0), mat_skin, "Head")
	add_box(slot, Vector3(0.30, 0.11, 0.30), Vector3(0.0, 1.66, 0.01), mat_hair, "Hair")
	# Subtle eye dots on -Z front
	var mat_eye := make_mat(Color(0.06, 0.06, 0.08), 0.5)
	add_box(slot, Vector3(0.04, 0.04, 0.02), Vector3(-0.06, 1.56, -0.145), mat_eye, "EyeL")
	add_box(slot, Vector3(0.04, 0.04, 0.02), Vector3(0.06, 1.56, -0.145), mat_eye, "EyeR")

static func build_captor_placeholder(slot: Node3D) -> void:
	## Tall, hunched psychotic captor silhouette (~2.02m tall), faces -Z.
	if try_instantiate_override("captor", slot):
		return
	var mat_coat := make_mat(Color(0.12, 0.09, 0.10), 0.92)
	var mat_apron := make_mat(Color(0.38, 0.10, 0.11), 0.85)
	var mat_mask := make_mat(Color(0.76, 0.72, 0.66), 0.7)
	var mat_eye := make_mat(Color(0.95, 0.12, 0.10), 0.2, Color(1.0, 0.15, 0.1), 2.8, true)
	var mat_metal := make_mat(Color(0.42, 0.45, 0.48), 0.4)

	# Legs
	add_box(slot, Vector3(0.20, 0.82, 0.22), Vector3(-0.14, 0.41, 0.0), mat_coat, "LegL")
	add_box(slot, Vector3(0.20, 0.82, 0.22), Vector3(0.14, 0.41, 0.0), mat_coat, "LegR")
	# Hunched broad torso & apron
	var torso := add_box(slot, Vector3(0.62, 0.78, 0.36), Vector3(0.0, 1.20, -0.04), mat_coat, "Torso")
	torso.rotation_degrees.x = -12.0
	add_box(slot, Vector3(0.40, 0.86, 0.05), Vector3(0.0, 1.05, -0.22), mat_apron, "Apron")
	# Long arms
	var arm_l := add_box(slot, Vector3(0.16, 0.74, 0.17), Vector3(-0.40, 1.12, -0.08), mat_coat, "ArmL")
	arm_l.rotation_degrees.x = -16.0
	var arm_r := add_box(slot, Vector3(0.16, 0.74, 0.17), Vector3(0.40, 1.14, -0.18), mat_coat, "ArmR")
	arm_r.rotation_degrees.x = -38.0
	# Creepy blunt wrench/bat silhouette prop
	add_box(slot, Vector3(0.07, 0.56, 0.07), Vector3(0.40, 1.04, -0.52), mat_metal, "Weapon")
	# Head + pale mask + glowing eyes
	add_box(slot, Vector3(0.32, 0.36, 0.32), Vector3(0.0, 1.78, -0.12), mat_coat, "Head")
	add_box(slot, Vector3(0.28, 0.32, 0.06), Vector3(0.0, 1.76, -0.28), mat_mask, "Mask")
	add_box(slot, Vector3(0.06, 0.04, 0.03), Vector3(-0.07, 1.80, -0.31), mat_eye, "EyeL")
	add_box(slot, Vector3(0.06, 0.04, 0.03), Vector3(0.07, 1.80, -0.31), mat_eye, "EyeR")

static func build_item_placeholder(slot: Node3D, item_id: String, accent: Color) -> void:
	if try_instantiate_override("item_" + item_id, slot):
		return
	var mat := make_mat(accent, 0.45, accent, 0.55)
	var mat_dark := make_mat(Color(0.22, 0.22, 0.25), 0.75)
	match item_id:
		"crowbar":
			add_box(slot, Vector3(0.06, 0.06, 0.65), Vector3(0, 0.06, 0), mat, "Shaft")
			add_box(slot, Vector3(0.16, 0.06, 0.08), Vector3(0.06, 0.06, -0.31), mat, "Hook")
		"fuse":
			add_cyl(slot, 0.07, 0.28, Vector3(0, 0.14, 0), mat, "Core")
			add_cyl(slot, 0.08, 0.05, Vector3(0, 0.03, 0), mat_dark, "CapB")
			add_cyl(slot, 0.08, 0.05, Vector3(0, 0.25, 0), mat_dark, "CapT")
		"main_key":
			add_cyl(slot, 0.08, 0.04, Vector3(0, 0.08, 0.12), mat, "Ring")
			add_box(slot, Vector3(0.04, 0.03, 0.26), Vector3(0, 0.08, -0.06), mat, "Blade")
			add_box(slot, Vector3(0.08, 0.03, 0.06), Vector3(0.04, 0.08, -0.15), mat, "Teeth")
		"bolt_cutters":
			add_box(slot, Vector3(0.05, 0.05, 0.52), Vector3(-0.07, 0.06, 0.06), mat, "HandleL")
			add_box(slot, Vector3(0.05, 0.05, 0.52), Vector3(0.07, 0.06, 0.06), mat, "HandleR")
			add_box(slot, Vector3(0.16, 0.07, 0.18), Vector3(0, 0.07, -0.25), mat_dark, "Jaw")
		"battery":
			add_cyl(slot, 0.07, 0.22, Vector3(0, 0.11, 0), mat, "Body")
			add_cyl(slot, 0.03, 0.04, Vector3(0, 0.24, 0), mat_dark, "Tip")
		"bottle":
			add_cyl(slot, 0.07, 0.22, Vector3(0, 0.11, 0), mat, "Base")
			add_cyl(slot, 0.035, 0.12, Vector3(0, 0.28, 0), mat, "Neck")
		"ev_newspaper":
			add_box(slot, Vector3(0.32, 0.03, 0.40), Vector3(0, 0.04, 0), make_mat(Color(0.84, 0.80, 0.68), 0.9, accent, 0.25), "Paper")
		"ev_photo":
			add_box(slot, Vector3(0.28, 0.025, 0.22), Vector3(0, 0.04, 0), make_mat(Color(0.90, 0.87, 0.78), 0.8, accent, 0.25), "Frame")
			add_box(slot, Vector3(0.22, 0.03, 0.16), Vector3(0, 0.042, 0), make_mat(Color(0.22, 0.24, 0.28), 0.85), "Image")
		"ev_recorder":
			add_box(slot, Vector3(0.18, 0.08, 0.28), Vector3(0, 0.05, 0), mat_dark, "Body")
			add_box(slot, Vector3(0.12, 0.02, 0.10), Vector3(0, 0.095, -0.02), mat, "Tape")
		"ev_ledger":
			add_box(slot, Vector3(0.28, 0.07, 0.36), Vector3(0, 0.05, 0), make_mat(Color(0.45, 0.16, 0.14), 0.85, accent, 0.25), "Cover")
			add_box(slot, Vector3(0.24, 0.05, 0.32), Vector3(0.02, 0.05, 0), make_mat(Color(0.88, 0.83, 0.70), 0.9), "Pages")
		_:
			add_box(slot, Vector3(0.22, 0.22, 0.22), Vector3(0, 0.12, 0), mat, "DefaultItem")

static func build_hiding_spot_placeholder(slot: Node3D, style: String) -> void:
	var mat_wood := make_mat(Color(0.28, 0.19, 0.13), 0.9)
	var mat_metal := make_mat(Color(0.24, 0.28, 0.26), 0.65)
	var mat_sheet := make_mat(Color(0.32, 0.34, 0.38), 0.95)
	match style:
		"wardrobe":
			if try_instantiate_override("wardrobe", slot):
				return
			add_box(slot, Vector3(1.15, 2.05, 0.72), Vector3(0, 1.025, 0), mat_wood, "Cabinet")
			add_box(slot, Vector3(0.04, 1.88, 0.05), Vector3(-0.04, 1.0, -0.37), make_mat(Color(0.08, 0.06, 0.05)), "Gap")
			add_box(slot, Vector3(0.05, 0.12, 0.05), Vector3(-0.14, 1.0, -0.39), make_mat(Color(0.75, 0.62, 0.28)), "HandleL")
			add_box(slot, Vector3(0.05, 0.12, 0.05), Vector3(0.06, 1.0, -0.39), make_mat(Color(0.75, 0.62, 0.28)), "HandleR")
		"locker":
			if try_instantiate_override("locker", slot):
				return
			add_box(slot, Vector3(0.95, 2.0, 0.68), Vector3(0, 1.0, 0), mat_metal, "LockerBody")
			for i in range(4):
				add_box(slot, Vector3(0.6, 0.04, 0.03), Vector3(0, 1.45 + i * 0.1, -0.35), make_mat(Color(0.06, 0.07, 0.07)), "Vent%d" % i)
			add_box(slot, Vector3(0.05, 0.14, 0.05), Vector3(0.32, 1.05, -0.36), make_mat(Color(0.72, 0.74, 0.75)), "Handle")
		"bed":
			if try_instantiate_override("bed", slot):
				return
			# Hollow frame leaving 0.45m clearance visually underneath
			add_box(slot, Vector3(1.55, 0.18, 2.1), Vector3(0, 0.56, 0), mat_wood, "Frame")
			add_box(slot, Vector3(1.48, 0.24, 2.0), Vector3(0, 0.77, 0), mat_sheet, "Mattress")
			add_box(slot, Vector3(1.55, 1.05, 0.12), Vector3(0, 0.525, 1.02), mat_wood, "Headboard")
			add_box(slot, Vector3(0.95, 0.14, 0.36), Vector3(0, 0.94, 0.74), make_mat(Color(0.72, 0.70, 0.66)), "Pillow")
			for lx in [-0.70, 0.70]:
				for lz in [-0.95, 0.95]:
					add_box(slot, Vector3(0.11, 0.48, 0.11), Vector3(lx, 0.24, lz), mat_wood, "Leg")
