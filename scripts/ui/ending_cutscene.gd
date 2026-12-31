extends Node3D
## Short emotional 3D cinematic ending sequence (3 branches: full_justice, weak_case, caught)
## before transitioning to the Case Report summary screen.

const CAPTOR_FBX := "res://assets/models/captor/captor.glb"
const CAPTOR_ANIM_LIB := "res://assets/models/captor/captor_anims.res"
const NEXT_SCENE := "res://scenes/ui/ending_screen.tscn"

var _cam: Camera3D
var _siren_r: OmniLight3D
var _siren_b: OmniLight3D
var _caption_lbl: Label
var _title_lbl: Label
var _fade_rect: ColorRect
var _ending_id: String = "full_justice"
var _t: float = 0.0
var _finished: bool = false
var _stage2_shown: bool = false
var _invitation_cut: bool = false
var _epilogue: Dictionary = {}

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.set_captor_danger(0.0)
	AudioManager.set_chase_active(false)
	AudioManager.stop_ambience()
	AudioManager.start_cutscene_music()
	_ending_id = str(GameManager.last_ending_summary.get("ending_id", GameManager.last_ending_id))
	if _ending_id.is_empty():
		_ending_id = "caught"
	var c := GameManager.get_active_character()
	var ev_count := int(GameManager.last_ending_summary.get("evidence_count", GameManager.collected_evidence.size()))
	_epilogue = StoryData.get_ending_epilogue(_ending_id, c.id, ev_count)

	_setup_env()
	_build_set(c)
	_build_ui()

func _setup_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.07) if _ending_id != "caught" else Color(0.025, 0.02, 0.028)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.48) if _ending_id == "full_justice" else Color(0.24, 0.24, 0.30)
	env.ambient_light_energy = 0.55 if _ending_id == "full_justice" else 0.38
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.06, 0.10)
	env.fog_density = 0.032
	we.environment = env
	add_child(we)

	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)

func _spawn(path: String, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees = rot
	inst.scale = scl
	PlaceholderModels.prepare_imported_model(inst)
	add_child(inst)
	return inst

func _spawn_captor(pos: Vector3, yaw_deg: float, anim_name: String) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw_deg
	add_child(root)
	if ResourceLoader.exists(CAPTOR_FBX):
		var ci := (load(CAPTOR_FBX) as PackedScene).instantiate() as Node3D
		ci.scale = Vector3.ONE * 1.92
		ci.position = Vector3.ZERO
		PlaceholderModels.prepare_imported_model(ci)
		root.add_child(ci)
		var aps := ci.find_children("*", "AnimationPlayer", true, false)
		var ap := aps[0] as AnimationPlayer if not aps.is_empty() else AnimationPlayer.new()
		if ap.get_parent() == null:
			ci.add_child(ap)
		if ResourceLoader.exists(CAPTOR_ANIM_LIB):
			var lib := load(CAPTOR_ANIM_LIB) as AnimationLibrary
			if lib:
				ap.add_animation_library("captor", lib)
				if ap.has_animation("captor/" + anim_name):
					ap.play("captor/" + anim_name)
	else:
		PlaceholderModels.build_captor_placeholder(root)

func _build_set(char_data: CharacterData) -> void:
	var mat_grass := PlaceholderModels.make_mat(Color(0.09, 0.11, 0.09), 0.96)
	var mat_cell := PlaceholderModels.make_mat(Color(0.20, 0.21, 0.24), 0.92)

	if _ending_id == "caught":
		# Dark locked cell ending
		PlaceholderModels.add_box(self, Vector3(9, 0.2, 10), Vector3(0, -0.1, 0), mat_cell, "Floor")
		PlaceholderModels.add_box(self, Vector3(9, 3.2, 0.35), Vector3(0, 1.6, -4.0), mat_cell, "Back")
		var red := OmniLight3D.new()
		red.position = Vector3(0, 2.5, 0.5)
		red.light_color = Color(0.95, 0.22, 0.22)
		red.light_energy = 2.6
		red.omni_range = 10.0
		add_child(red)
		var hero := Node3D.new()
		hero.position = Vector3(0.0, 0.0, -0.8)
		add_child(hero)
		PlaceholderModels.build_character_by_data(hero, char_data, "sleeping_idle")
		_spawn_captor(Vector3(0.0, 0.0, -2.8), 0.0, "breathing_idle")
		# Second final shot (X = 40): Another invitation waiting on the candle-lit dining table!
		PlaceholderModels.add_box(self, Vector3(10, 0.2, 10), Vector3(40, -0.1, 0), PlaceholderModels.make_mat(Color(0.24, 0.17, 0.12), 0.9), "InvFloor")
		PlaceholderModels.add_box(self, Vector3(10, 3.2, 0.3), Vector3(40, 1.6, -4.5), PlaceholderModels.make_mat(Color(0.22, 0.20, 0.18), 0.95), "InvWall")
		_spawn("res://assets/models/polyfork/dining_table.glb", Vector3(40.0, 0.0, 0.0), Vector3.ZERO, Vector3(1.2, 1.0, 1.2))
		_spawn("res://assets/models/polyfork/dining_chair.glb", Vector3(39.1, 0.0, 0.9), Vector3(0, 180, 0))
		_spawn("res://assets/models/props/candle.gltf", Vector3(40.0, 0.75, 0.0), Vector3.ZERO, Vector3.ONE * 1.1)
		_spawn("res://assets/models/homely_house/letter.gltf", Vector3(39.4, 0.77, 0.25), Vector3(-90, 22, 0), Vector3.ONE * 0.85)
		var inv_light := OmniLight3D.new()
		inv_light.position = Vector3(40.0, 1.75, 0.2)
		inv_light.light_color = Color(1.0, 0.68, 0.34)
		inv_light.light_energy = 2.6
		inv_light.omni_range = 8.5
		add_child(inv_light)
		_cam.position = Vector3(1.6, 1.15, 2.6)
		_cam.look_at(Vector3(0.0, 0.85, -1.6))
		AudioManager.play_sfx("caught", -4.0, 0.72)
		AudioManager.play_voice("vo_end_caught", -1.0)
		return

	# Escape endings (full_justice & weak_case): Moonlit road + Phone Booth + Police Cruiser
	PlaceholderModels.add_box(self, Vector3(44, 0.2, 44), Vector3(0, -0.1, 0), mat_grass, "Ground")
	for rx in [-16.0, -8.0, 0.0, 8.0, 16.0]:
		_spawn("res://assets/models/city/road-straight-lightposts.glb" if int(rx) == 0 else "res://assets/models/city/road-straight.glb", Vector3(rx, 0.02, 2.5), Vector3(0, 90, 0), Vector3(8, 8, 8))
	_spawn("res://assets/models/homely_house/house.gltf", Vector3(0.0, 0.0, -10.5), Vector3.ZERO, Vector3(1.5, 1.5, 1.5))
	_spawn("res://assets/models/polyfork/phone_booth.glb", Vector3(1.4, 0.0, -0.8), Vector3(0, 180, 0))
	_spawn("res://assets/models/polyfork/police_cruiser.glb", Vector3(-3.2, 0.05, 2.6), Vector3(0, 86, 0))
	_spawn("res://assets/models/polyfork/street_lamp.glb", Vector3(4.0, 0.0, -0.8))

	var hero_e := Node3D.new()
	hero_e.position = Vector3(0.2, 0.0, -0.2)
	add_child(hero_e)
	PlaceholderModels.build_character_by_data(hero_e, char_data, "breathing_idle")

	if _ending_id == "full_justice":
		_spawn_captor(Vector3(-0.2, 0.0, -6.2), 0.0, "sleeping_idle") # Defeated in police glow
	else:
		_spawn_captor(Vector3(0.0, 0.0, -6.0), 0.0, "breathing_idle") # Still standing free in shadow!

	_siren_r = OmniLight3D.new()
	_siren_r.position = Vector3(-3.4, 2.0, 2.4)
	_siren_r.light_color = Color(1.0, 0.18, 0.18)
	_siren_r.light_energy = 3.2
	_siren_r.omni_range = 13.0
	add_child(_siren_r)

	_siren_b = OmniLight3D.new()
	_siren_b.position = Vector3(-2.6, 2.0, 2.4)
	_siren_b.light_color = Color(0.22, 0.58, 1.0)
	_siren_b.light_energy = 3.2
	_siren_b.omni_range = 13.0
	add_child(_siren_b)

	_cam.position = Vector3(2.8, 1.55, 4.4)
	_cam.look_at(Vector3(0.0, 1.15, -1.0))
	AudioManager.play_sfx("unlock", -5.0, 0.95)
	AudioManager.play_voice("vo_end_justice" if _ending_id == "full_justice" else "vo_end_weak", -1.0)

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root_ui := Control.new()
	root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ui.theme = HorrorTheme.get_theme()
	canvas.add_child(root_ui)

	var top_bar := ColorRect.new()
	top_bar.color = Color(0, 0, 0, 0.94)
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = 68
	root_ui.add_child(top_bar)

	var bot_bar := ColorRect.new()
	bot_bar.color = Color(0, 0, 0, 0.94)
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_top = -112
	root_ui.add_child(bot_bar)

	_title_lbl = Label.new()
	_title_lbl.text = str(_epilogue.get("headline", "THE END"))
	_title_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title_lbl.offset_top = 12
	_title_lbl.offset_bottom = 56
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 26)
	_title_lbl.add_theme_color_override("font_color", Color(0.56, 0.92, 0.62) if _ending_id == "full_justice" else (Color(0.96, 0.80, 0.36) if _ending_id == "weak_case" else Color(0.94, 0.30, 0.30)))
	if HorrorTheme.get_title_font():
		_title_lbl.add_theme_font_override("font", HorrorTheme.get_title_font())
	root_ui.add_child(_title_lbl)

	_caption_lbl = Label.new()
	_caption_lbl.text = str(_epilogue.get("line1", ""))
	_caption_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_caption_lbl.offset_top = -98
	_caption_lbl.offset_bottom = -16
	_caption_lbl.offset_left = 48
	_caption_lbl.offset_right = -48
	_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_lbl.add_theme_font_size_override("font_size", 20)
	_caption_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	root_ui.add_child(_caption_lbl)

	var skip_btn := Button.new()
	skip_btn.text = "REPORT  ▶▶"
	skip_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip_btn.offset_left = -152
	skip_btn.offset_right = -24
	skip_btn.offset_top = 12
	skip_btn.offset_bottom = 54
	skip_btn.pressed.connect(_finish)
	root_ui.add_child(skip_btn)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 1.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(_fade_rect)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.8)

func _process(delta: float) -> void:
	if _finished:
		return
	_t += delta
	if _siren_r and _siren_b:
		var pulse := sin(_t * 6.0) > 0.0
		_siren_r.light_energy = 4.0 if pulse else 0.5
		_siren_b.light_energy = 0.5 if pulse else 4.0

	if _ending_id == "caught":
		if _t < 4.8:
			_cam.position = _cam.position.lerp(Vector3(0.4, 1.85, 3.8), delta * 0.25)
			_cam.look_at(Vector3(0.0, 0.9, -1.8))
		else:
			if not _invitation_cut:
				_invitation_cut = true
				_fade_rect.color.a = 1.0
				var ftw := create_tween()
				ftw.tween_property(_fade_rect, "color:a", 0.0, 0.85)
				_cam.position = Vector3(38.6, 1.55, 1.9)
				AudioManager.play_sfx("door", -9.0, 0.7)
			_cam.position = _cam.position.lerp(Vector3(39.4, 1.28, 1.15), delta * 0.28)
			_cam.look_at(Vector3(39.65, 0.78, 0.1))
	elif _ending_id == "full_justice":
		if _t < 5.5:
			_cam.position = _cam.position.lerp(Vector3(1.2, 1.4, 2.2), delta * 0.35)
			_cam.look_at(Vector3(0.2, 1.25, -0.2))
		else:
			_cam.position = _cam.position.lerp(Vector3(-0.8, 1.75, 4.0), delta * 0.30)
			_cam.look_at(Vector3(0.0, 1.1, -6.0))
	else:
		if _t < 5.0:
			_cam.position = _cam.position.lerp(Vector3(1.8, 1.5, 2.9), delta * 0.30)
			_cam.look_at(Vector3(0.2, 1.2, -0.2))
		else:
			# Pull eerily toward the free Host standing silently in front of the house!
			_cam.position = _cam.position.lerp(Vector3(0.6, 1.35, -2.5), delta * 0.40)
			_cam.look_at(Vector3(0.0, 1.3, -6.0))

	if _t >= 4.8 and not _stage2_shown:
		_stage2_shown = true
		_caption_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48) if _ending_id == "full_justice" else Color(0.95, 0.86, 0.80))
		var second_line := str(_epilogue.get("line2", ""))
		if _ending_id == "full_justice":
			second_line += "\n\"Now I understand what really happened.\""
		_caption_lbl.text = second_line

	if _t >= 11.4:
		_finish()

func _finish() -> void:
	if _finished:
		return
	_finished = true
	AudioManager.stop_voice()
	AudioManager.stop_cutscene_music()
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.5)
	tw.tween_callback(func(): get_tree().change_scene_to_file(NEXT_SCENE))
