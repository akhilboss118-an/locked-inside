extends Node3D
## 6-shot Cinematic Lunch-Trap Intro Cutscene:
##   1. Arrival (player walking up street)
##   2. Lunch Table (player seated inside eerie house)
##   3. Host Approaches (Captor using normal WALKING animation)
##   4. Ambush / Beats Character (Captor COMBO_PUNCH -> UPPERCUT, character collapses)
##   5. Carries Character to Locked Room (Captor using distinct CARRY_WALKING with victim held!)
##   6. Leaves Character Inside & Slams Door Shut (Captor backs out with WALKING, slams & locks)

const CAPTOR_FBX := "res://assets/models/captor/captor.glb"
const CAPTOR_ANIM_LIB := "res://assets/models/captor/captor_anims.res"
const NEXT_SCENE := "res://scenes/world/house_world.tscn"

var _cam: Camera3D
var _captor_walk: Node3D
var _captor_walk_anim: AnimationPlayer
var _captor_fight: Node3D
var _captor_fight_anim: AnimationPlayer
var _captor_carry: Node3D
var _captor_carry_anim: AnimationPlayer
var _captor_leave: Node3D
var _captor_leave_anim: AnimationPlayer

var _hero_walk: Node3D
var _hero_sit: Node3D
var _hero_victim_fight: Node3D
var _hero_carried: Node3D
var _hero_dropped: Node3D
var _hero_wakeup: Node3D

var _door_hinge: Node3D
var _caption_lbl: Label
var _fade_rect: ColorRect
var _red_flash: ColorRect
var _t: float = 0.0
var _shot: int = -1
var _uppercut_played: bool = false
var _knockdown_done: bool = false
var _wakeup_stood: bool = false
var _thought_shown: bool = false
var _shake_amp: float = 0.0
var _finished: bool = false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.start_ambience()
	AudioManager.start_cutscene_music()
	_setup_env()
	_build_set()
	_build_cinema_ui()
	_advance_shot(0)

func _setup_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.035, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.30, 0.40)
	env.ambient_light_energy = 0.46
	env.fog_enabled = true
	env.fog_light_color = Color(0.04, 0.05, 0.08)
	env.fog_density = 0.032
	we.environment = env
	add_child(we)

	_cam = Camera3D.new()
	_cam.fov = 52.0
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

func _spawn_captor(pos: Vector3, yaw_deg: float) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw_deg
	add_child(root)
	var ap: AnimationPlayer = null
	if ResourceLoader.exists(CAPTOR_FBX):
		var cps := load(CAPTOR_FBX) as PackedScene
		if cps:
			var ci := cps.instantiate() as Node3D
			ci.scale = Vector3.ONE * 1.92
			ci.position = Vector3.ZERO # Mixamo anims already ground feet at Y=0!
			PlaceholderModels.prepare_imported_model(ci)
			root.add_child(ci)
			var aps := ci.find_children("*", "AnimationPlayer", true, false)
			ap = aps[0] as AnimationPlayer if not aps.is_empty() else AnimationPlayer.new()
			if ap.get_parent() == null:
				ci.add_child(ap)
			if ResourceLoader.exists(CAPTOR_ANIM_LIB):
				var lib := load(CAPTOR_ANIM_LIB) as AnimationLibrary
				if lib:
					if ap.has_animation_library("captor"):
						ap.remove_animation_library("captor")
					ap.add_animation_library("captor", lib)
	else:
		PlaceholderModels.build_captor_placeholder(root)
	return {"node": root, "ap": ap}

func _build_set() -> void:
	var mat_grass := PlaceholderModels.make_mat(Color(0.09, 0.11, 0.09), 0.96)
	var mat_wood := PlaceholderModels.make_mat(Color(0.24, 0.17, 0.12), 0.9)
	var mat_wall := PlaceholderModels.make_mat(Color(0.26, 0.24, 0.22), 0.95)
	var mat_cell := PlaceholderModels.make_mat(Color(0.20, 0.21, 0.24), 0.92)
	if ResourceLoader.exists("res://assets/textures/wood_floor.jpg"):
		mat_wood.albedo_texture = load("res://assets/textures/wood_floor.jpg")
		mat_wood.uv1_triplanar = true
		mat_wood.uv1_scale = Vector3(0.45, 0.45, 0.45)
	if ResourceLoader.exists("res://assets/textures/wall_plaster.jpg"):
		mat_wall.albedo_texture = load("res://assets/textures/wall_plaster.jpg")
		mat_wall.uv1_triplanar = true
		mat_wall.uv1_scale = Vector3(0.4, 0.4, 0.4)
	if ResourceLoader.exists("res://assets/textures/wall_concrete.jpg"):
		mat_cell.albedo_texture = load("res://assets/textures/wall_concrete.jpg")
		mat_cell.uv1_triplanar = true
		mat_cell.uv1_scale = Vector3(0.4, 0.4, 0.4)

	var char_data := GameManager.get_active_character()

	# --- SHOT 1 (X = 0): Arrival ---
	PlaceholderModels.add_box(self, Vector3(40, 0.2, 40), Vector3(0, -0.1, 0), mat_grass, "CutGround")
	for rx in [-16.0, -8.0, 0.0, 8.0, 16.0]:
		_spawn("res://assets/models/city/road-straight-lightposts.glb" if int(rx) == 0 else "res://assets/models/city/road-straight.glb", Vector3(rx, 0.02, 7.5), Vector3(0, 90, 0), Vector3(8, 8, 8))
	_spawn("res://assets/models/homely_house/house.gltf", Vector3(0.0, 0.0, -2.5), Vector3.ZERO, Vector3(1.5, 1.5, 1.5))
	_spawn("res://assets/models/homely_house/mailbox.gltf", Vector3(2.4, 0.0, 3.2), Vector3(0, 180, 0), Vector3(0.75, 0.75, 0.75))
	_spawn("res://assets/models/polyfork/street_lamp.glb", Vector3(-2.6, 0.0, 3.6))
	_spawn("res://assets/models/polyfork/street_lamp.glb", Vector3(2.8, 0.0, 3.6))
	_spawn("res://assets/models/homely_house/tree_large.gltf", Vector3(-6.2, 0.0, -0.8), Vector3(0, 20, 0), Vector3(1.2, 1.2, 1.2))
	_spawn("res://assets/models/homely_house/tree.gltf", Vector3(6.0, 0.0, -0.5), Vector3(0, -35, 0), Vector3(1.2, 1.2, 1.2))
	_spawn("res://assets/models/polyfork/police_cruiser.glb", Vector3(-11.0, 0.04, 7.0), Vector3(0, 88, 0))
	var ext_light := OmniLight3D.new()
	ext_light.position = Vector3(0.0, 3.8, 3.5)
	ext_light.light_color = Color(0.92, 0.85, 0.72)
	ext_light.light_energy = 2.8
	ext_light.omni_range = 16.0
	add_child(ext_light)

	_hero_walk = Node3D.new()
	_hero_walk.position = Vector3(0.0, 0.0, 6.2)
	_hero_walk.rotation_degrees.y = 180.0
	add_child(_hero_walk)
	PlaceholderModels.build_character_by_data(_hero_walk, char_data, "walking")

	# --- SHOT 2 (X = 40): Lunch Table ---
	PlaceholderModels.add_box(self, Vector3(10, 0.2, 10), Vector3(40, -0.1, 0), mat_wood, "DinFloor")
	PlaceholderModels.add_box(self, Vector3(10, 3.2, 0.3), Vector3(40, 1.6, -4.5), mat_wall, "DinWallN")
	PlaceholderModels.add_box(self, Vector3(0.3, 3.2, 10), Vector3(35.2, 1.6, 0), mat_wall, "DinWallW")
	_spawn("res://assets/models/polyfork/dining_table.glb", Vector3(40.0, 0.0, 0.0), Vector3.ZERO, Vector3(1.2, 1.0, 1.2))
	for cx in [39.1, 40.9]:
		_spawn("res://assets/models/polyfork/dining_chair.glb", Vector3(cx, 0.0, -0.9), Vector3.ZERO)
		_spawn("res://assets/models/polyfork/dining_chair.glb", Vector3(cx, 0.0, 0.9), Vector3(0, 180, 0))
	_spawn("res://assets/models/props/candle.gltf", Vector3(40.0, 0.75, 0.0), Vector3.ZERO, Vector3.ONE * 1.1)
	PlaceholderModels.add_cyl(self, 0.025, 0.095, Vector3(40.0, 1.07, 0.0), PlaceholderModels.make_mat(Color(1.0, 0.78, 0.34), 0.1, Color(1.0, 0.70, 0.25), 3.6, true), "DinFlame", 5)
	_spawn("res://assets/models/homely_house/letter.gltf", Vector3(39.4, 0.77, 0.25), Vector3(-90, 24, 0), Vector3.ONE * 0.65)
	_spawn("res://assets/models/kitchen/mug_red.gltf", Vector3(40.5, 0.75, -0.2), Vector3.ZERO, Vector3.ONE * 0.6)
	_spawn("res://assets/models/polyfork/sideboard.glb", Vector3(40.0, 0.0, -3.9))
	var din_light := OmniLight3D.new()
	din_light.position = Vector3(40.0, 1.85, 0.2)
	din_light.light_color = Color(1.0, 0.68, 0.34)
	din_light.light_energy = 2.6
	din_light.omni_range = 9.0
	add_child(din_light)

	# Seated flush on chair seat (0.45m) with feet grounded at Y=0.0 facing table (-Z)!
	_hero_sit = Node3D.new()
	_hero_sit.position = Vector3(39.1, -0.015, 0.94)
	_hero_sit.rotation_degrees.y = 180.0
	add_child(_hero_sit)
	PlaceholderModels.build_character_by_data(_hero_sit, char_data, "sitting")

	# --- SHOT 3 (X = 80): Host Approaches (normal WALKING animation!) ---
	PlaceholderModels.add_box(self, Vector3(8, 0.2, 14), Vector3(80, -0.1, 0), mat_wood, "WalkFloor")
	PlaceholderModels.add_box(self, Vector3(0.3, 3.2, 14), Vector3(76.5, 1.6, 0), mat_wall, "WalkW")
	PlaceholderModels.add_box(self, Vector3(0.3, 3.2, 14), Vector3(83.5, 1.6, 0), mat_wall, "WalkE")
	PlaceholderModels.add_box(self, Vector3(8, 3.2, 0.3), Vector3(80, 1.6, -6.5), mat_wall, "WalkN")
	var w_light := OmniLight3D.new()
	w_light.position = Vector3(80.0, 2.7, -1.5)
	w_light.light_color = Color(0.95, 0.36, 0.32)
	w_light.light_energy = 3.0
	w_light.omni_range = 11.0
	add_child(w_light)
	var cw := _spawn_captor(Vector3(80.0, 0.0, -3.8), 0.0)
	_captor_walk = cw["node"]
	_captor_walk_anim = cw["ap"]

	# --- SHOT 4 (X = 120): Ambush — Beats the Character! (combo_punch -> uppercut) ---
	PlaceholderModels.add_box(self, Vector3(9, 0.2, 10), Vector3(120, -0.1, 0), mat_wood, "FightFloor")
	PlaceholderModels.add_box(self, Vector3(9, 3.2, 0.3), Vector3(120, 1.6, -4.2), mat_wall, "FightN")
	var f_light := OmniLight3D.new()
	f_light.position = Vector3(120.0, 2.5, 1.0)
	f_light.light_color = Color(1.0, 0.45, 0.35)
	f_light.light_energy = 3.0
	f_light.omni_range = 10.0
	add_child(f_light)
	var cf := _spawn_captor(Vector3(119.35, 0.0, 0.0), 90.0) # Faces +X toward victim
	_captor_fight = cf["node"]
	_captor_fight_anim = cf["ap"]

	_hero_victim_fight = Node3D.new()
	_hero_victim_fight.position = Vector3(120.45, 0.0, 0.0)
	_hero_victim_fight.rotation_degrees.y = -90.0 # Faces -X toward Captor
	add_child(_hero_victim_fight)
	PlaceholderModels.build_character_by_data(_hero_victim_fight, char_data, "idle")

	# --- SHOT 5 (X = 160): Carries Unconscious Character down Corridor (CARRY_WALKING!) ---
	PlaceholderModels.add_box(self, Vector3(18, 0.2, 7), Vector3(160, -0.1, 0), mat_wood, "CarryFloor")
	PlaceholderModels.add_box(self, Vector3(18, 3.2, 0.3), Vector3(160, 1.6, -3.2), mat_cell, "CarryBack")
	_spawn("res://assets/models/props/candle.gltf", Vector3(156.0, 0.02, -2.5), Vector3.ZERO, Vector3.ONE * 1.1)
	_spawn("res://assets/models/polyfork/wooden_crate.glb", Vector3(163.5, 0.0, -2.4), Vector3(0, 14, 0), Vector3.ONE * 1.1)
	var c_light := OmniLight3D.new()
	c_light.position = Vector3(160.0, 2.7, 1.4)
	c_light.light_color = Color(0.95, 0.32, 0.28)
	c_light.light_energy = 3.2
	c_light.omni_range = 14.0
	add_child(c_light)

	var cc := _spawn_captor(Vector3(155.5, 0.0, 0.0), 90.0) # Walks East (+X) along corridor
	_captor_carry = cc["node"]
	_captor_carry_anim = cc["ap"]

	# Exact rotated cradle carry: being_carried lies along Z (-Z head, +Z feet) ->
	# rotate +90 deg Y so body rests SIDEWAYS across Captor's lifted arms (LH=+0.24, RH=-0.18, y=0.98, z=0.19)!
	_hero_carried = Node3D.new()
	_hero_carried.name = "CarriedVictim"
	_captor_carry.add_child(_hero_carried)
	PlaceholderModels.build_character_by_data(_hero_carried, char_data, "being_carried")
	if _hero_carried.find_children("*", "AnimationPlayer", true, false).is_empty():
		_hero_carried.position = Vector3(0.0, 1.05, 0.34)
		_hero_carried.rotation_degrees = Vector3(0.0, 90.0, 86.0)
	else:
		_hero_carried.position = Vector3(0.19, 0.13, 0.17)
		_hero_carried.rotation_degrees = Vector3(0.0, 90.0, 0.0)

	# --- SHOT 6 (X = 200): Drops Character Inside Locked Room & Slams Door Shut ---
	PlaceholderModels.add_box(self, Vector3(9, 0.2, 10), Vector3(200, -0.1, 0), mat_cell, "CellFloor")
	PlaceholderModels.add_box(self, Vector3(9, 3.2, 0.35), Vector3(200, 1.6, -4.2), mat_cell, "CellBack")
	PlaceholderModels.add_box(self, Vector3(0.3, 3.2, 10), Vector3(195.6, 1.6, 0), mat_cell, "CellW")
	PlaceholderModels.add_box(self, Vector3(0.3, 3.2, 10), Vector3(204.4, 1.6, 0), mat_cell, "CellE")
	# Barred front frame wall with doorway centered at X = 200, Z = +1.4
	PlaceholderModels.add_box(self, Vector3(3.4, 3.2, 0.3), Vector3(197.4, 1.6, 1.4), mat_cell, "CellDoorL")
	PlaceholderModels.add_box(self, Vector3(3.4, 3.2, 0.3), Vector3(202.6, 1.6, 1.4), mat_cell, "CellDoorR")
	_door_hinge = Node3D.new()
	_door_hinge.position = Vector3(199.1, 0.0, 1.4)
	_door_hinge.rotation_degrees.y = -82.0 # Starts open while Captor leaves!
	add_child(_door_hinge)
	PlaceholderModels.add_box(_door_hinge, Vector3(1.8, 2.3, 0.14), Vector3(0.9, 1.15, 0), PlaceholderModels.make_mat(Color(0.28, 0.12, 0.12), 0.85), "DoorSlab")
	_spawn("res://assets/models/polyfork/padlock.glb", Vector3(200.55, 0.92, 1.56), Vector3.ZERO, Vector3.ONE * 0.55)
	var cell_light := OmniLight3D.new()
	cell_light.position = Vector3(200.0, 2.4, -1.6)
	cell_light.light_color = Color(0.95, 0.24, 0.24)
	cell_light.light_energy = 2.8
	cell_light.omni_range = 10.0
	add_child(cell_light)

	# Victim left unconscious inside locked room playing real SLEEPING_IDLE animation
	_hero_dropped = Node3D.new()
	_hero_dropped.position = Vector3(200.0, 0.0, -1.8)
	add_child(_hero_dropped)
	PlaceholderModels.build_character_by_data(_hero_dropped, char_data, "sleeping_idle")
	if _hero_dropped.find_children("*", "AnimationPlayer", true, false).is_empty():
		_hero_dropped.position = Vector3(200.0, 0.18, -1.8)
		_hero_dropped.rotation_degrees = Vector3(88.0, 22.0, 0.0)

	# Captor backing out through doorway using normal WALKING animation
	var cl := _spawn_captor(Vector3(200.0, 0.0, 0.2), 0.0)
	_captor_leave = cl["node"]
	_captor_leave_anim = cl["ap"]

	# --- SHOT 7 (X = 240): Waking Up & Realizing She/He Needs to File a Case ---
	PlaceholderModels.add_box(self, Vector3(9, 0.2, 10), Vector3(240, -0.1, 0), mat_cell, "WakeFloor")
	PlaceholderModels.add_box(self, Vector3(9, 3.2, 0.35), Vector3(240, 1.6, -4.2), mat_cell, "WakeBack")
	PlaceholderModels.add_box(self, Vector3(0.3, 3.2, 10), Vector3(235.6, 1.6, 0), mat_cell, "WakeW")
	PlaceholderModels.add_box(self, Vector3(0.3, 3.2, 10), Vector3(244.4, 1.6, 0), mat_cell, "WakeE")
	# Locked door silhouette in front of waking character
	PlaceholderModels.add_box(self, Vector3(1.8, 2.3, 0.14), Vector3(240.0, 1.15, -3.98), PlaceholderModels.make_mat(Color(0.28, 0.12, 0.12), 0.85), "WakeDoor")
	_spawn("res://assets/models/polyfork/padlock.glb", Vector3(240.55, 0.92, -3.86), Vector3.ZERO, Vector3.ONE * 0.55)
	var wake_light := OmniLight3D.new()
	wake_light.position = Vector3(240.0, 2.3, 0.8)
	wake_light.light_color = Color(0.88, 0.65, 0.52)
	wake_light.light_energy = 2.6
	wake_light.omni_range = 10.0
	add_child(wake_light)

	_hero_wakeup = Node3D.new()
	_hero_wakeup.name = "WakingHero"
	_hero_wakeup.position = Vector3(240.0, 0.0, -0.6)
	_hero_wakeup.rotation_degrees.y = 180.0 # Faces the locked door (-Z)
	add_child(_hero_wakeup)
	PlaceholderModels.build_character_by_data(_hero_wakeup, char_data, "sleeping_idle")
	if _hero_wakeup.find_children("*", "AnimationPlayer", true, false).is_empty():
		_hero_wakeup.position = Vector3(240.0, 0.18, -0.6)
		_hero_wakeup.rotation_degrees = Vector3(88.0, 180.0, 0.0)

func _build_cinema_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var root_ui := Control.new()
	root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ui.theme = HorrorTheme.get_theme()
	canvas.add_child(root_ui)

	var top_bar := ColorRect.new()
	top_bar.color = Color(0, 0, 0, 0.94)
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = 66
	root_ui.add_child(top_bar)

	var bot_bar := ColorRect.new()
	bot_bar.color = Color(0, 0, 0, 0.94)
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_top = -98
	root_ui.add_child(bot_bar)

	_caption_lbl = Label.new()
	_caption_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_caption_lbl.offset_top = -86
	_caption_lbl.offset_bottom = -14
	_caption_lbl.offset_left = 48
	_caption_lbl.offset_right = -48
	_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_lbl.add_theme_font_size_override("font_size", 21)
	_caption_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	root_ui.add_child(_caption_lbl)

	var skip_btn := Button.new()
	skip_btn.text = "SKIP  ▶▶"
	skip_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip_btn.offset_left = -152
	skip_btn.offset_right = -24
	skip_btn.offset_top = 12
	skip_btn.offset_bottom = 54
	skip_btn.pressed.connect(_finish_cutscene)
	root_ui.add_child(skip_btn)

	_red_flash = ColorRect.new()
	_red_flash.color = Color(0.65, 0.05, 0.05, 0.0)
	_red_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(_red_flash)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 1.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(_fade_rect)

func _advance_shot(idx: int) -> void:
	_shot = idx
	# Low-end mobile optimization: ONLY animate/render the active shot's characters!
	var groups := [
		[_hero_walk],
		[_hero_sit],
		[_captor_walk],
		[_captor_fight, _hero_victim_fight],
		[_captor_carry, _hero_carried],
		[_captor_leave, _hero_dropped],
		[_hero_wakeup],
	]
	for gi in range(groups.size()):
		var act := (gi == idx)
		for nd in groups[gi]:
			if nd != null and is_instance_valid(nd):
				(nd as Node3D).visible = act
				(nd as Node).process_mode = Node.PROCESS_MODE_INHERIT if act else Node.PROCESS_MODE_DISABLED

	var p_name := GameManager.get_active_character().display_name
	var ftw := create_tween()
	_fade_rect.color.a = 0.85
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.45)

	match idx:
		0:
			_caption_lbl.text = "%s accepted his invitation for lunch — unaware of the trap inside." % p_name
			AudioManager.play_voice("vo_intro_0", -1.5)
			_cam.position = Vector3(-4.5, 2.4, 9.8)
			_cam.look_at(Vector3(0, 1.5, -1.5))
		1:
			_caption_lbl.text = "The lunch table was already set… yet every window was boarded shut."
			AudioManager.play_sfx("door", -8.0, 0.72)
			_cam.position = Vector3(37.4, 1.9, 3.2)
			_cam.look_at(Vector3(39.8, 0.9, 0.1))
		2:
			_caption_lbl.text = "Something felt terribly wrong. Footsteps echoed down the dark hall…"
			if _captor_walk_anim and _captor_walk_anim.has_animation("captor/walking"):
				_captor_walk_anim.speed_scale = 1.0
				_captor_walk_anim.play("captor/walking", 0.15)
			_cam.position = Vector3(80.0, 1.15, 3.4)
			_cam.look_at(Vector3(80.0, 1.35, -2.5))
		3:
			_caption_lbl.text = "Before %s could escape, he attacked without warning!" % p_name
			AudioManager.play_sfx("alert", -4.0)
			AudioManager.play_voice("vo_intro_3", -1.5)
			if _captor_fight_anim and _captor_fight_anim.has_animation("captor/combo_punch"):
				_captor_fight_anim.speed_scale = 1.35
				_captor_fight_anim.play("captor/combo_punch", 0.1)
			PlaceholderModels.play_character_anim(_hero_victim_fight, "hit_reaction", 1.15)
			_cam.position = Vector3(120.0, 1.55, 3.9)
			_cam.look_at(Vector3(120.0, 1.25, 0.0))
		4:
			_caption_lbl.text = "He lifted the unconscious body and carried %s down the corridor…" % p_name
			if _captor_carry_anim and _captor_carry_anim.has_animation("captor/carry_walking"):
				_captor_carry_anim.speed_scale = 1.0
				_captor_carry_anim.play("captor/carry_walking", 0.0)
				_captor_carry_anim.seek(0.0, true)
			# Restart being_carried right at frame 0 as Shot 5 begins!
			var vaps := _hero_carried.find_children("*", "AnimationPlayer", true, false)
			if not vaps.is_empty():
				var vap := vaps[0] as AnimationPlayer
				if vap.has_animation("player/being_carried"):
					vap.play("player/being_carried", 0.0)
					vap.seek(0.0, true)
			_cam.position = Vector3(157.8, 1.50, 3.65)
			_cam.look_at(Vector3(156.0, 1.15, 0.15))
		5:
			_caption_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
			_caption_lbl.text = "…left %s locked inside, and bolted every exit." % p_name
			AudioManager.play_voice("vo_intro_5", -1.5)
			if _captor_leave_anim and _captor_leave_anim.has_animation("captor/walking"):
				_captor_leave_anim.speed_scale = 1.0
				_captor_leave_anim.play("captor/walking", 0.15)
			_cam.position = Vector3(201.6, 1.65, 3.8)
			_cam.look_at(Vector3(200.0, 0.85, -1.2))
			var dtw := create_tween()
			dtw.tween_interval(1.65)
			dtw.tween_property(_door_hinge, "rotation_degrees:y", 0.0, 0.28).set_trans(Tween.TRANS_EXPO)
			dtw.tween_callback(func():
				AudioManager.play_sfx("caught", -2.0, 0.92)
				_red_flash.color.a = 0.45
				var rtw := create_tween()
				rtw.tween_property(_red_flash, "color:a", 0.0, 0.7)
			)
		6:
			# Shot 7: Waking up in the locked room & inner realization
			_caption_lbl.add_theme_color_override("font_color", Color(0.94, 0.91, 0.86))
			_caption_lbl.text = "Hours later… %s finally wakes up on the cold floor, trapped inside." % p_name
			AudioManager.play_sfx("heartbeat", -6.0, 0.85)
			_cam.position = Vector3(241.6, 0.75, 1.6)
			_cam.look_at(Vector3(240.0, 0.45, -0.8))

func _process(delta: float) -> void:
	if _finished:
		return
	_t += delta
	_shake_amp = maxf(0.0, _shake_amp - delta * 0.4)

	match _shot:
		0:
			if _hero_walk:
				_hero_walk.position.z = maxf(2.1, _hero_walk.position.z - delta * 0.95)
			_cam.position = _cam.position.lerp(Vector3(0.4, 2.0, 4.6), delta * 0.45)
			_cam.look_at(Vector3(0, 1.4, -1.5))
			if _t >= 3.8:
				_advance_shot(1)
		1:
			_cam.position = _cam.position.lerp(Vector3(41.8, 1.65, 1.8), delta * 0.42)
			_cam.look_at(Vector3(39.8, 0.95, 0.2))
			if _t >= 7.4:
				_advance_shot(2)
		2:
			if _captor_walk:
				_captor_walk.position.z = minf(1.2, _captor_walk.position.z + delta * 1.15)
			_cam.position = _cam.position.lerp(Vector3(80.4, 1.25, 2.7), delta * 0.35)
			_cam.look_at(_captor_walk.position + Vector3(0, 1.25, 0))
			if _t >= 10.6:
				_advance_shot(3)
		3:
			# Uppercut knockout halfway through shot 4 + collapse victim!
			if _t >= 12.1 and not _uppercut_played:
				_uppercut_played = true
				AudioManager.play_sfx("caught", -2.5, 1.05)
				_shake_amp = 0.14
				_red_flash.color.a = 0.55
				var rtw := create_tween()
				rtw.tween_property(_red_flash, "color:a", 0.0, 0.55)
				if _captor_fight_anim and _captor_fight_anim.has_animation("captor/uppercut"):
					_captor_fight_anim.speed_scale = 1.4
					_captor_fight_anim.play("captor/uppercut", 0.08)
			if _t >= 12.25 and not _knockdown_done:
				_knockdown_done = true
				if not _hero_victim_fight.find_children("*", "AnimationPlayer", true, false).is_empty():
					PlaceholderModels.play_character_anim(_hero_victim_fight, "knocked_out", 1.35)
				else:
					var ktw := create_tween()
					ktw.tween_property(_hero_victim_fight, "rotation_degrees:z", -88.0, 0.42).set_trans(Tween.TRANS_BOUNCE)
					ktw.parallel().tween_property(_hero_victim_fight, "position", Vector3(120.75, 0.22, 0.0), 0.42)
			var shk := Vector3(randf_range(-_shake_amp, _shake_amp), randf_range(-_shake_amp, _shake_amp), 0.0)
			_cam.position = Vector3(120.0, 1.55, 3.6).lerp(Vector3(120.0, 1.38, 3.1), clampf((_t - 10.6) / 3.2, 0.0, 1.0)) + shk
			_cam.look_at(Vector3(120.0, 1.15, 0.0))
			if _t >= 14.0:
				_advance_shot(4)
		4:
			# Front-3/4 tracking + LIVE bone lock keeping victim cradled right inside Captor's palms!
			if _captor_carry:
				_captor_carry.position.x = minf(164.8, _captor_carry.position.x + delta * 1.40)
				_pin_victim_to_captor_hands()
				_cam.position = _cam.position.lerp(Vector3(_captor_carry.position.x + 2.35, 1.55, 3.45), delta * 3.2)
				_cam.look_at(_captor_carry.position + Vector3(0.0, 1.12, 0.15))
			if _t >= 19.0:
				_advance_shot(5)
		5:
			# Captor exits locked room with normal WALKING animation
			if _captor_leave:
				_captor_leave.position.z = minf(2.9, _captor_leave.position.z + delta * 1.45)
			_cam.position = _cam.position.lerp(Vector3(201.0, 1.45, 3.4), delta * 0.45)
			_cam.look_at(Vector3(200.0, 0.78, -1.3))
			if _t >= 22.8:
				_advance_shot(6)
		6:
			# Shot 7: Wakes up -> stands up looking at locked door -> thinks about filing a case!
			if _t >= 24.4 and not _wakeup_stood:
				_wakeup_stood = true
				if not _hero_wakeup.find_children("*", "AnimationPlayer", true, false).is_empty():
					PlaceholderModels.play_character_anim(_hero_wakeup, "idle", 1.0)
				else:
					var stw := create_tween()
					stw.tween_property(_hero_wakeup, "rotation_degrees:x", 0.0, 0.65)
					stw.parallel().tween_property(_hero_wakeup, "position:y", 0.0, 0.65)
			if _t >= 25.8 and not _thought_shown:
				_thought_shown = true
				_caption_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.46))
				_caption_lbl.text = "\"I have to get out of here… collect proof of what he did… and file a case on him.\""
				AudioManager.play_voice("vo_wake_" + GameManager.get_active_character().id, -1.0)
			_cam.position = _cam.position.lerp(Vector3(241.35, 1.55, 1.85), delta * 0.55)
			_cam.look_at(Vector3(240.0, 1.25, -1.6))
			if _t >= 29.8:
				_finish_cutscene()

func _pin_victim_to_captor_hands() -> void:
	if _captor_carry == null or _hero_carried == null:
		return
	var csks := _captor_carry.find_children("*", "Skeleton3D", true, false)
	var vsks := _hero_carried.find_children("*", "Skeleton3D", true, false)
	if csks.is_empty() or vsks.is_empty():
		return
	var csk := csks[0] as Skeleton3D
	var vsk := vsks[0] as Skeleton3D
	var lh_i := csk.find_bone("mixamorig_LeftHand")
	var rh_i := csk.find_bone("mixamorig_RightHand")
	var vh_i := vsk.find_bone("mixamorig_Hips")
	if vh_i < 0:
		vh_i = vsk.find_bone("Hips")
	if lh_i < 0 or rh_i < 0 or vh_i < 0:
		return
	var lh := _captor_carry.to_local(csk.to_global(csk.get_bone_global_pose(lh_i).origin))
	var rh := _captor_carry.to_local(csk.to_global(csk.get_bone_global_pose(rh_i).origin))
	var hand_mid := (lh + rh) * 0.5 + Vector3(0.0, 0.055, 0.03)
	var vic_hips := _captor_carry.to_local(vsk.to_global(vsk.get_bone_global_pose(vh_i).origin))
	_hero_carried.position += (hand_mid - vic_hips)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_finish_cutscene()

func _finish_cutscene() -> void:
	if _finished:
		return
	_finished = true
	AudioManager.stop_voice()
	AudioManager.stop_cutscene_music()
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
	tw.tween_callback(func(): get_tree().change_scene_to_file(NEXT_SCENE))
