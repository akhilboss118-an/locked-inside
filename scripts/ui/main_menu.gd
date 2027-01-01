extends Control
## Redesigned Main Menu & Full-Visibility 1-of-3 Character Select.
## No center modal blocks the characters — tap directly on any 3D character
## OR use the sleek bottom bar to switch neatly and clearly.

@onready var main_panel: Control = %MainPanel
@onready var select_overlay: Control = %SelectOverlay
@onready var settings_panel: Control = %SettingsPanel
@onready var credits_panel: Control = %CreditsPanel
@onready var continue_btn: Button = %ContinueBtn
@onready var save_hint_lbl: Label = %SaveHintLabel
@onready var credits_text: Label = %CreditsText
@onready var roster_grid: HBoxContainer = %RosterGrid
@onready var selected_label: Label = %SelectedLabel
@onready var info_label: Label = %InfoLabel
@onready var stage_pivot: Node3D = %StagePivot
@onready var quality_btn: Button = %QualityBtn
@onready var difficulty_btn: Button = %DifficultyBtn
@onready var diff_easy_btn: Button = %DiffEasyBtn
@onready var diff_med_btn: Button = %DiffMedBtn
@onready var diff_hard_btn: Button = %DiffHardBtn
@onready var volume_slider: HSlider = %VolumeSlider
@onready var sens_slider: HSlider = %SensSlider
@onready var stage_cam: Camera3D = %StageCam

var _all_chars: Array[CharacterData] = []
var _selected_id: String = "ananya"
var _char_buttons: Dictionary = {}
var _stage_models: Dictionary = {}
var _pedestal_rings: Dictionary = {}
var _pedestal_bases: Dictionary = {}
var _select_light: OmniLight3D

func _ready() -> void:
	theme = HorrorTheme.get_theme()
	for path in ["MainPanel/VBox/Title", "SelectOverlay/TopBar/HBox/Header", "SettingsPanel/VBox/Header", "CreditsPanel/VBox/Header"]:
		var lbl := get_node_or_null(path) as Label
		if lbl and HorrorTheme.get_title_font():
			lbl.add_theme_font_override("font", HorrorTheme.get_title_font())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.stop_ambience()
	AudioManager.stop_cutscene_music()
	_all_chars = RosterCatalog.get_all_characters()
	_selected_id = GameManager.selected_character_id
	_decorate_menu_stage()
	_build_stage_models()
	_build_roster_tabs()
	_refresh_selection_ui()
	_refresh_continue_ui()
	_populate_credits()
	_sync_settings_ui()
	_add_menu_vignette()
	_show_panel(main_panel)

func _add_menu_vignette() -> void:
	var sh_path := "res://assets/ui/shaders/horror_vignette.gdshader"
	if ResourceLoader.exists(sh_path):
		var vig := ColorRect.new()
		vig.name = "MenuVignette"
		vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vig.set_anchors_preset(Control.PRESET_FULL_RECT)
		var vm := ShaderMaterial.new()
		vm.shader = load(sh_path)
		vm.set_shader_parameter("vignette_strength", 0.62)
		vig.material = vm
		add_child(vig)
		move_child(vig, 1) # Right over ViewportWrap, behind menu panels!

func _process(delta: float) -> void:
	var tt := Time.get_ticks_msec() * 0.0020
	if stage_pivot:
		stage_pivot.rotation.y = sin(tt * 0.22) * 0.08
	if _stage_models.has(_selected_id):
		var sel_node: Node3D = _stage_models[_selected_id]
		sel_node.position.y = absf(sin(tt)) * 0.008
		sel_node.rotation_degrees.y = sin(tt * 0.65) * 6.0
		if _select_light:
			_select_light.position.x = lerpf(_select_light.position.x, sel_node.position.x, delta * 9.0)

func _decorate_menu_stage() -> void:
	var world_node := get_node_or_null("ViewportWrap/SubViewport/World") as Node3D
	if not world_node:
		return
	var props := [
		["res://assets/models/homely_house/house.gltf", Vector3(0.0, -0.05, -8.5), Vector3(0, 180, 0), 1.15],
		["res://assets/models/homely_house/tree_large.gltf", Vector3(-5.2, -0.05, -5.0), Vector3(0, 35, 0), 1.05],
		["res://assets/models/homely_house/tree.gltf", Vector3(5.2, -0.05, -4.6), Vector3(0, -40, 0), 1.08],
		["res://assets/models/homely_house/fence_straight_long.gltf", Vector3(-3.0, 0.0, -4.0), Vector3(0, 0, 0), 1.1],
		["res://assets/models/homely_house/fence_straight_long.gltf", Vector3(3.0, 0.0, -4.0), Vector3(0, 0, 0), 1.1],
		["res://assets/models/polyfork/street_lamp.glb", Vector3(-4.2, 0.0, -1.6), Vector3(0, 0, 0), 0.95],
		["res://assets/models/polyfork/street_lamp.glb", Vector3(4.2, 0.0, -1.6), Vector3(0, 0, 0), 0.95],
	]
	for item in props:
		if ResourceLoader.exists(item[0]):
			var ps := load(item[0]) as PackedScene
			if ps:
				var inst := ps.instantiate() as Node3D
				inst.position = item[1]
				inst.rotation_degrees = item[2]
				inst.scale = Vector3.ONE * float(item[3])
				PlaceholderModels.prepare_imported_model(inst)
				world_node.add_child(inst)

	# Upgrade stage floor with wet dark cobblestone texture!
	var sf := get_node_or_null("ViewportWrap/SubViewport/World/StagePivot/StageFloor") as MeshInstance3D
	if sf and ResourceLoader.exists("res://assets/textures/floor_stone.jpg"):
		var fm := StandardMaterial3D.new()
		fm.albedo_texture = load("res://assets/textures/floor_stone.jpg")
		fm.albedo_color = Color(0.42, 0.44, 0.48)
		fm.roughness = 0.60
		fm.uv1_triplanar = true
		fm.uv1_scale = Vector3(0.45, 0.45, 0.45)
		sf.material_override = fm

	# Subtle creepy Host silhouette lurking behind the wooden fence in the fog!
	if ResourceLoader.exists("res://assets/models/captor/captor.glb"):
		var stalker := (load("res://assets/models/captor/captor.glb") as PackedScene).instantiate() as Node3D
		stalker.name = "MenuStalker"
		stalker.position = Vector3(2.8, 0.0, -5.2)
		stalker.rotation_degrees.y = -22.0
		stalker.scale = Vector3.ONE * 1.92
		PlaceholderModels.prepare_imported_model(stalker)
		world_node.add_child(stalker)
		var s_ap := stalker.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if s_ap:
			var pick := ""
			for nm in s_ap.get_animation_list():
				if nm == "RESET":
					continue
				if "idle" in nm.to_lower():
					pick = nm
					break
				if pick == "":
					pick = nm
			if pick != "":
				var anim := s_ap.get_animation(pick)
				if anim:
					anim.loop_mode = Animation.LOOP_LINEAR
				s_ap.play(pick)

func _build_stage_models() -> void:
	if not stage_pivot:
		return
	for m in _stage_models.values():
		m.queue_free()
	for r in _pedestal_rings.values():
		r.queue_free()
	for pb in _pedestal_bases.values():
		pb.queue_free()
	_stage_models.clear()
	_pedestal_rings.clear()
	_pedestal_bases.clear()

	var offsets := [-2.05, 0.0, 2.05]
	var mat_ped := PlaceholderModels.make_mat(Color(0.11, 0.12, 0.16), 0.85)
	for i in range(_all_chars.size()):
		var c := _all_chars[i]
		# Dark stone pedestal + sleek hollow glowing halo ring (never covers shoes!)
		var ped := PlaceholderModels.add_cyl(stage_pivot, 0.62, 0.14, Vector3(offsets[i], -0.11, 0.0), mat_ped, "Ped_%s" % c.id, 24)
		var ring := MeshInstance3D.new()
		ring.name = "Ring_%s" % c.id
		var tm := TorusMesh.new()
		tm.inner_radius = 0.56
		tm.outer_radius = 0.66
		tm.rings = 28
		tm.ring_segments = 8
		ring.mesh = tm
		ring.scale = Vector3(1.0, 0.42, 1.0)
		ring.position = Vector3(offsets[i], -0.025, 0.0)
		ring.material_override = PlaceholderModels.make_mat(Color(0.25, 0.28, 0.36), 0.4)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage_pivot.add_child(ring)
		_pedestal_rings[c.id] = ring
		_pedestal_bases[c.id] = ped
		ped.visible = true

		var slot := Node3D.new()
		slot.position = Vector3(offsets[i], 0.0, 0.0)
		slot.rotation_degrees.y = 0.0
		PlaceholderModels.build_character_by_data(slot, c)
		stage_pivot.add_child(slot)
		_stage_models[c.id] = slot

	if _select_light == null:
		_select_light = OmniLight3D.new()
		_select_light.position = Vector3(0.0, 2.75, 2.4)
		_select_light.light_color = Color(1.0, 0.90, 0.72)
		_select_light.light_energy = 3.2
		_select_light.omni_range = 7.5
		_select_light.shadow_enabled = false
		stage_pivot.add_child(_select_light)

func _show_panel(target: Control) -> void:
	main_panel.visible = (target == main_panel)
	select_overlay.visible = (target == select_overlay)
	settings_panel.visible = (target == settings_panel)
	if credits_panel:
		credits_panel.visible = (target == credits_panel)
	# Frame camera neatly: shift right slightly on Main Menu so characters show clear of left title!
	if stage_cam:
		var tw := create_tween()
		if target == main_panel:
			tw.tween_property(stage_cam, "position", Vector3(-1.35, 1.45, 5.8), 0.35).set_trans(Tween.TRANS_SINE)
		elif target == select_overlay:
			tw.tween_property(stage_cam, "position", Vector3(0.0, 1.18, 5.35), 0.35).set_trans(Tween.TRANS_SINE)

func _build_roster_tabs() -> void:
	for child in roster_grid.get_children():
		child.queue_free()
	_char_buttons.clear()
	for c in _all_chars:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 74)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_on_character_selected.bind(c.id))

		# Stylized portrait badge inside each selection card!
		var badge := PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2(10, 10)
		badge.custom_minimum_size = Vector2(54, 54)
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = c.jacket_color.darkened(0.18)
		bsb.border_width_left = 2
		bsb.border_width_top = 2
		bsb.border_width_right = 2
		bsb.border_width_bottom = 2
		bsb.border_color = c.jacket_color.lightened(0.45)
		bsb.corner_radius_top_left = 27
		bsb.corner_radius_top_right = 27
		bsb.corner_radius_bottom_right = 27
		bsb.corner_radius_bottom_left = 27
		badge.add_theme_stylebox_override("panel", bsb)
		var init_lbl := Label.new()
		init_lbl.text = c.display_name.substr(0, 1).to_upper()
		init_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		init_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		init_lbl.add_theme_font_size_override("font_size", 24)
		init_lbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86))
		if HorrorTheme.get_title_font():
			init_lbl.add_theme_font_override("font", HorrorTheme.get_title_font())
		badge.add_child(init_lbl)
		btn.add_child(badge)

		var txt_box := VBoxContainer.new()
		txt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_box.position = Vector2(74, 12)
		txt_box.size = Vector2(260, 50)
		txt_box.add_theme_constant_override("separation", 1)
		var nm_lbl := Label.new()
		nm_lbl.name = "CardName"
		nm_lbl.text = "%s — %s" % [c.display_name.to_upper(), c.role_title]
		nm_lbl.add_theme_font_size_override("font_size", 17)
		txt_box.add_child(nm_lbl)
		var tr_lbl := Label.new()
		tr_lbl.name = "CardTrait"
		tr_lbl.text = "Ability: " + c.trait_name
		tr_lbl.add_theme_font_size_override("font_size", 13)
		tr_lbl.add_theme_color_override("font_color", Color(0.92, 0.82, 0.44))
		txt_box.add_child(tr_lbl)
		btn.add_child(txt_box)

		roster_grid.add_child(btn)
		_char_buttons[c.id] = btn

func _on_character_selected(char_id: String) -> void:
	AudioManager.play_sfx("click", -6.0)
	_selected_id = char_id
	_refresh_selection_ui()

func _on_stage_slot_clicked(index: int) -> void:
	if index >= 0 and index < _all_chars.size():
		_on_character_selected(_all_chars[index].id)

func _refresh_selection_ui() -> void:
	var active_c := RosterCatalog.get_character_by_id(_selected_id)
	var offsets := [-2.05, 0.0, 2.05]
	for i in range(_all_chars.size()):
		var c := _all_chars[i]
		var picked: bool = (c.id == _selected_id)
		var btn: Button = _char_buttons[c.id]
		btn.set_pressed_no_signal(picked)
		var mark := "✓  " if picked else ""
		var cn := btn.find_child("CardName", true, false) as Label
		if cn:
			cn.text = "%s%s — %s" % [mark, c.display_name.to_upper(), c.role_title]
			cn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.65) if picked else Color(0.90, 0.90, 0.92))
		btn.modulate = Color(1.0, 0.96, 0.84) if picked else Color(0.82, 0.85, 0.90)

		if _stage_models.has(c.id):
			var node: Node3D = _stage_models[c.id]
			var tw := create_tween()
			tw.tween_property(node, "position:z", (0.72 if picked else -0.35), 0.28).set_trans(Tween.TRANS_SINE)
			tw.parallel().tween_property(node, "position:x", offsets[i], 0.28)
			tw.parallel().tween_property(node, "scale", Vector3.ONE * (1.08 if picked else 0.94), 0.28).set_trans(Tween.TRANS_BACK)
			if not picked:
				tw.parallel().tween_property(node, "rotation_degrees:y", 0.0, 0.22)

		if _pedestal_rings.has(c.id):
			var ring: MeshInstance3D = _pedestal_rings[c.id]
			var ring_col := Color(0.95, 0.72, 0.22) if picked else Color(0.22, 0.25, 0.33)
			ring.material_override = PlaceholderModels.make_mat(ring_col, 0.35, ring_col, (1.8 if picked else 0.0), picked)
			var rtw := create_tween()
			rtw.tween_property(ring, "position:z", (0.72 if picked else -0.35), 0.28).set_trans(Tween.TRANS_SINE)
		if _pedestal_bases.has(c.id):
			var ped_b: Node3D = _pedestal_bases[c.id]
			var ptw := create_tween()
			ptw.tween_property(ped_b, "position:z", (0.72 if picked else -0.35), 0.28).set_trans(Tween.TRANS_SINE)

	selected_label.text = "%s  •  TRAIT: %s" % [active_c.display_name.to_upper(), active_c.trait_name.to_upper()]
	info_label.text = "%s   |   Past: %s" % [active_c.trait_description, active_c.past_secret]

func _refresh_continue_ui() -> void:
	var has_run := SaveManager.has_active_run()
	continue_btn.disabled = not has_run
	if has_run:
		var meta := SaveManager.get_save_summary()
		var c := RosterCatalog.get_character_by_id(str(meta.get("character_id", "ananya")))
		save_hint_lbl.text = "Saved: %s  |  %s  |  Proof %d/%d  |  Chances %d/%d" % [
			c.display_name,
			SettingsManager.get_difficulty_name(int(meta.get("difficulty", SettingsManager.difficulty))),
			int(meta.get("evidence_count", 0)),
			GameManager.TOTAL_EVIDENCE_COUNT,
			int(meta.get("attempts_left", 4)),
			int(meta.get("max_attempts", 4))
		]
	else:
		save_hint_lbl.text = "Endings Unlocked: %d / 3" % SaveManager.unlocked_endings.size()

func _populate_credits() -> void:
	if credits_text == null:
		return
	credits_text.text = "\n".join([
		"LOCKED INSIDE — Psychological Horror Escape",
		"Built in Godot 4.7 (GL Compatibility — Mobile & Desktop)",
		"",
		"Unlocked Endings: %d / 3  (%s)" % [
			SaveManager.unlocked_endings.size(),
			", ".join(SaveManager.unlocked_endings) if not SaveManager.unlocked_endings.is_empty() else "None yet"
		],
		"",
		"THIRD-PARTY ASSETS & ATTRIBUTION",
		"• WRAD Arms (FPS Hands) — wwwriks/wrad-arms (CC0-1.0)",
		"• Polyfork Low-Poly Props (24 GLBs) — polyfork.dev (CC BY 4.0)",
		"• Tiny Treats House, Kitchen & Bathroom — CC0",
		"• Kenney Starter Kit City Builder — MIT / CC0",
		"• ambientCG Textures (512×512) — CC0",
		"• Fonts: Oswald & Rajdhani — Godot Asset Library (MIT / OFL)",
		"• Character & Captor Rigs — Custom / Mixamo",
	])

func _sync_settings_ui() -> void:
	quality_btn.text = "Graphics: LOW (Best for Mobile)" if SettingsManager.quality == SettingsManager.Quality.LOW else "Graphics: MEDIUM"
	var d := SettingsManager.difficulty
	var d_desc := "EASY (Relaxed • 5 Chances)"
	if d == SettingsManager.Difficulty.MEDIUM:
		d_desc = "MEDIUM (Balanced • 4 Chances)"
	elif d == SettingsManager.Difficulty.HARD:
		d_desc = "HARD (Classic • 3 Chances)"
	if difficulty_btn:
		difficulty_btn.text = "Difficulty: " + d_desc
	var btns := [diff_easy_btn, diff_med_btn, diff_hard_btn]
	var cols := [Color(0.55, 0.92, 0.62), Color(0.98, 0.84, 0.36), Color(0.96, 0.42, 0.38)]
	for i in range(btns.size()):
		var b: Button = btns[i]
		if b:
			var active := (i == d)
			b.set_pressed_no_signal(active)
			b.modulate = cols[i] if active else Color(0.76, 0.78, 0.84, 0.85)
	volume_slider.value = SettingsManager.master_volume
	sens_slider.value = SettingsManager.look_sensitivity
	if stage_cam:
		stage_cam.far = 22.0
	var svp := get_node_or_null("ViewportWrap/SubViewport") as SubViewport
	if svp:
		var is_light := (OS.has_feature("mobile") or OS.get_name() == "Web")
		if SettingsManager.quality == SettingsManager.Quality.LOW:
			svp.scaling_3d_scale = 0.52 if is_light else 0.62
		else:
			svp.scaling_3d_scale = 0.76 if is_light else 0.84

func _on_play_pressed() -> void:
	AudioManager.play_sfx("click", -5.0)
	_show_panel(select_overlay)

func _on_continue_pressed() -> void:
	if not SaveManager.load_game():
		return
	AudioManager.play_sfx("door", -4.0)
	get_tree().change_scene_to_file("res://scenes/world/house_world.tscn")

func _on_settings_pressed() -> void:
	AudioManager.play_sfx("click", -5.0)
	_show_panel(settings_panel)

func _on_credits_pressed() -> void:
	AudioManager.play_sfx("click", -5.0)
	_populate_credits()
	_show_panel(credits_panel)

func _on_back_pressed() -> void:
	AudioManager.play_sfx("click", -5.0)
	_refresh_continue_ui()
	_show_panel(main_panel)

func _on_quit_pressed() -> void:
	get_tree().quit()

func _on_start_run_pressed() -> void:
	AudioManager.play_sfx("door", -4.0)
	GameManager.set_selected_character(_selected_id)
	GameManager.start_new_run()
	SaveManager.pending_restore_player_state.clear()
	SaveManager.save_game(null)
	get_tree().change_scene_to_file("res://scenes/ui/intro_cutscene.tscn")

func _on_quality_btn_pressed() -> void:
	var nxt := SettingsManager.Quality.MEDIUM if SettingsManager.quality == SettingsManager.Quality.LOW else SettingsManager.Quality.LOW
	SettingsManager.set_quality(nxt)
	_sync_settings_ui()

func _on_difficulty_selected(preset: int) -> void:
	AudioManager.play_sfx("click", -5.0)
	GameManager.set_difficulty(preset)
	_sync_settings_ui()

func _on_difficulty_btn_pressed() -> void:
	var nxt := (SettingsManager.difficulty + 1) % 3
	_on_difficulty_selected(nxt)

func _on_volume_changed(val: float) -> void:
	SettingsManager.set_master_volume(val)

func _on_sens_changed(val: float) -> void:
	SettingsManager.set_look_sensitivity(val)
