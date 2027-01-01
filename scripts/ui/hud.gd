extends Control
## In-game HUD with mobile multi-touch controls (virtual joystick + drag look + thumb buttons),
## Case Journal overlay, Pause menu, and Safe 3-digit keypad overlay.

signal pause_toggled(is_paused: bool)

@onready var obj_label: Label = %ObjectiveLabel
@onready var squad_label: Label = %SquadLabel
@onready var ev_label: Label = %EvidenceLabel
@onready var msg_label: Label = %MessageLabel
@onready var prompt_label: Label = %PromptLabel
@onready var interact_btn: Button = %InteractBtn
@onready var throw_btn: Button = %ThrowBtn
@onready var drop_btn: Button = %DropBtn
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var battery_bar: ProgressBar = %BatteryBar
@onready var joy_base: Control = %JoyBase
@onready var joy_knob: Control = %JoyKnob

@onready var journal_panel: PanelContainer = %JournalPanel
@onready var journal_text: Label = %JournalText
@onready var pause_panel: PanelContainer = %PausePanel
@onready var keypad_panel: PanelContainer = %KeypadPanel
@onready var keypad_display: Label = %KeypadDisplay
@onready var damage_flash: ColorRect = %DamageFlash

const EVIDENCE_GUIDE := {
	"ev_newspaper": {"name": "Newspaper", "room": "Living Room • Ground", "spot": "Coffee Table"},
	"ev_photo": {"name": "Old Photo", "room": "Back Hall • Ground", "spot": "Sideboard"},
	"ev_recorder": {"name": "Recorder", "room": "Master Bed • Upper", "spot": "Desk"},
	"ev_ledger": {"name": "Ledger", "room": "Wine Cellar • Basement", "spot": "Crate"},
}

var _player: PlayerController
var _active_safe: SafeBox = null
var _entered_code: String = ""
var _msg_timer: float = 0.0
var _discovery_panel: PanelContainer
var _discovery_title: Label
var _discovery_body: Label
var _discovery_host: Label
var _discovery_timer: float = 0.0
var _inv_label: Label
var _tutorial_label: Label
var _ev_marker_layer: Control
var _ev_markers: Dictionary = {}
var _ev_nodes: Dictionary = {}
var _vignette_mat: ShaderMaterial
var _last_squad_text: String = ""
var _captor_ref: Node = null
var _hud_tick: float = 0.0
var _is_mobile_ui: bool = false
var _joy_touch_id: int = -1
var _look_touch_id: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_radius: float = 64.0
var _last_look_pos: Vector2 = Vector2.ZERO

func bind_player(p: PlayerController) -> void:
	_player = p
	_player.interact_prompt_changed.connect(_on_prompt_changed)
	_player.stats_changed.connect(_on_stats_changed)
	_player.safe_keypad_requested.connect(_open_keypad)

func _ready() -> void:
	theme = HorrorTheme.get_theme()
	journal_panel.visible = false
	pause_panel.visible = false
	keypad_panel.visible = false
	damage_flash.visible = false
	msg_label.text = ""
	GameManager.state_updated.connect(_refresh_hud)
	GameManager.message_posted.connect(_show_message)
	GameManager.discovery_triggered.connect(_show_discovery_card)
	_build_discovery_card()
	_build_minimal_strips()
	_build_horror_overlay()
	_build_evidence_markers()
	_style_mobile_controls()
	_refresh_hud()

func _style_mobile_controls() -> void:
	# High-contrast, neat, clean frosted touch controls always clearly visible on mobile & Web!
	_is_mobile_ui = OS.has_feature("mobile") or OS.get_name() == "Android" or OS.get_name() == "iOS"
	var joy_sb := StyleBoxFlat.new()
	joy_sb.bg_color = Color(0.08, 0.10, 0.14, 0.62)
	joy_sb.border_width_left = 3
	joy_sb.border_width_top = 3
	joy_sb.border_width_right = 3
	joy_sb.border_width_bottom = 3
	joy_sb.border_color = Color(0.95, 0.92, 0.85, 0.72)
	joy_sb.corner_radius_top_left = 75
	joy_sb.corner_radius_top_right = 75
	joy_sb.corner_radius_bottom_right = 75
	joy_sb.corner_radius_bottom_left = 75
	joy_base.add_theme_stylebox_override("panel", joy_sb)
	joy_base.visible = true
	var knob_sb := StyleBoxFlat.new()
	knob_sb.bg_color = Color(0.96, 0.92, 0.82, 0.82)
	knob_sb.corner_radius_top_left = 30
	knob_sb.corner_radius_top_right = 30
	knob_sb.corner_radius_bottom_right = 30
	knob_sb.corner_radius_bottom_left = 30
	joy_knob.add_theme_stylebox_override("panel", knob_sb)

	var pad := get_node_or_null("ActionPad") as GridContainer
	if pad:
		pad.visible = true
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color(0.07, 0.09, 0.13, 0.76)
		bsb.border_width_left = 2
		bsb.border_width_top = 2
		bsb.border_width_right = 2
		bsb.border_width_bottom = 2
		bsb.border_color = Color(0.92, 0.88, 0.78, 0.68)
		bsb.corner_radius_top_left = 10
		bsb.corner_radius_top_right = 10
		bsb.corner_radius_bottom_right = 10
		bsb.corner_radius_bottom_left = 10
		for b in pad.get_children():
			if b is Button:
				(b as Button).add_theme_stylebox_override("normal", bsb)
		if _is_mobile_ui:
			interact_btn.text = "ACT"
			var lb := pad.get_node_or_null("LightBtn") as Button
			if lb: lb.text = "LIGHT"
			drop_btn.text = "DROP"

func _build_horror_overlay() -> void:
	# Ultra-cheap single-pass vignette + film grain matching reference horror screenshots
	var sh_path := "res://assets/ui/shaders/horror_vignette.gdshader"
	if ResourceLoader.exists(sh_path):
		var vig := ColorRect.new()
		vig.name = "HorrorVignette"
		vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vig.set_anchors_preset(Control.PRESET_FULL_RECT)
		_vignette_mat = ShaderMaterial.new()
		_vignette_mat.shader = load(sh_path)
		vig.material = _vignette_mat
		add_child(vig)
		move_child(vig, 0) # Behind UI text & touch buttons!

	# Subtle crisp cinematic outline positioned cleanly ABOVE mobile joystick & ActionPad (zero overlap!)
	msg_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	msg_label.offset_left = 220
	msg_label.offset_right = -220
	msg_label.offset_top = -256
	msg_label.offset_bottom = -192
	msg_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	msg_label.add_theme_color_override("font_color", Color(0.97, 0.96, 0.93))
	msg_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	msg_label.add_theme_constant_override("outline_size", 4)
	msg_label.add_theme_font_size_override("font_size", 18)

	# Refine chunky crosshair square into a sleek minimal horror reticle dot (Ref #3!)
	var cross := get_node_or_null("Crosshair") as ColorRect
	if cross:
		cross.offset_left = -2.0
		cross.offset_top = -2.0
		cross.offset_right = 2.0
		cross.offset_bottom = 2.0
		cross.color = Color(1.0, 0.98, 0.92, 0.62)

func _build_minimal_strips() -> void:
	# Compact live inventory readout directly beneath stamina/light bars
	var top_left := get_node_or_null("TopLeft") as VBoxContainer
	if top_left:
		_inv_label = Label.new()
		_inv_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_inv_label.add_theme_font_size_override("font_size", 12)
		_inv_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.90, 0.92))
		_inv_label.text = "Bag: Empty"
		top_left.add_child(_inv_label)

	# Subtle fading wake-up tutorial prompt (auto-hides once player finishes basic steps!)
	_tutorial_label = Label.new()
	_tutorial_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_tutorial_label.offset_left = 200
	_tutorial_label.offset_right = -200
	_tutorial_label.offset_top = -54
	_tutorial_label.offset_bottom = -20
	_tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_label.add_theme_font_size_override("font_size", 14)
	_tutorial_label.add_theme_color_override("font_color", Color(0.95, 0.91, 0.76, 0.86))
	add_child(_tutorial_label)

func _build_discovery_card() -> void:
	_discovery_panel = PanelContainer.new()
	_discovery_panel.visible = false
	_discovery_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_discovery_panel.offset_left = 120
	_discovery_panel.offset_right = -120
	_discovery_panel.offset_top = 132
	_discovery_panel.offset_bottom = 286
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.038, 0.06, 0.90)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.95, 0.76, 0.30, 0.90)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_right = 6
	sb.corner_radius_bottom_left = 6
	sb.content_margin_left = 18.0
	sb.content_margin_top = 10.0
	sb.content_margin_right = 18.0
	sb.content_margin_bottom = 10.0
	_discovery_panel.add_theme_stylebox_override("panel", sb)
	add_child(_discovery_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_discovery_panel.add_child(vb)

	var row := HBoxContainer.new()
	vb.add_child(row)
	_discovery_title = Label.new()
	_discovery_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_discovery_title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.38))
	_discovery_title.add_theme_font_size_override("font_size", 17)
	row.add_child(_discovery_title)

	var xbtn := Button.new()
	xbtn.text = "CLOSE"
	xbtn.custom_minimum_size = Vector2(72, 26)
	xbtn.pressed.connect(func(): _discovery_panel.visible = false)
	row.add_child(xbtn)

	_discovery_body = Label.new()
	_discovery_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_discovery_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_discovery_body.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
	_discovery_body.add_theme_font_size_override("font_size", 14)
	vb.add_child(_discovery_body)

	_discovery_host = Label.new()
	_discovery_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_discovery_host.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_discovery_host.add_theme_color_override("font_color", Color(0.95, 0.38, 0.34))
	_discovery_host.add_theme_font_size_override("font_size", 13)
	vb.add_child(_discovery_host)

func _show_discovery_card(title: String, history: String, personal: String, host_reaction: String) -> void:
	if _discovery_panel == null:
		return
	_discovery_title.text = "CLUE DISCOVERED: %s  (%d/%d)" % [title, GameManager.collected_evidence.size(), GameManager.TOTAL_EVIDENCE_COUNT]
	_discovery_body.text = "%s\n\"%s\"" % [history, personal]
	_discovery_host.text = "⚠  " + host_reaction
	_discovery_panel.visible = true
	_discovery_timer = 7.5

func _build_evidence_markers() -> void:
	_ev_marker_layer = Control.new()
	_ev_marker_layer.name = "EvidenceMarkersLayer"
	_ev_marker_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ev_marker_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ev_marker_layer)
	move_child(_ev_marker_layer, 1) # Above vignette, cleanly behind HUD text/menus/buttons!

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.06, 0.72)
	sb.border_width_left = 2
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.98, 0.80, 0.28, 0.88)
	sb.corner_radius_top_left = 5
	sb.corner_radius_top_right = 5
	sb.corner_radius_bottom_right = 5
	sb.corner_radius_bottom_left = 5
	sb.content_margin_left = 7.0
	sb.content_margin_top = 3.0
	sb.content_margin_right = 7.0
	sb.content_margin_bottom = 3.0

	for eid in EVIDENCE_GUIDE.keys():
		var card := PanelContainer.new()
		card.name = "EvMarker_" + str(eid)
		card.visible = false
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", sb)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 0)
		card.add_child(vb)

		var t_lbl := Label.new()
		t_lbl.name = "Title"
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_lbl.add_theme_font_size_override("font_size", 11)
		t_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42, 0.96))
		vb.add_child(t_lbl)

		var s_lbl := Label.new()
		s_lbl.name = "Sub"
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_lbl.add_theme_font_size_override("font_size", 10)
		s_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96, 0.84))
		vb.add_child(s_lbl)

		_ev_marker_layer.add_child(card)
		_ev_markers[eid] = card

func _cache_evidence_nodes() -> void:
	_ev_nodes.clear()
	for n in get_tree().get_nodes_in_group("interactables"):
		if n is ItemPickup:
			var ip := n as ItemPickup
			if EVIDENCE_GUIDE.has(ip.item_id):
				_ev_nodes[ip.item_id] = ip

func _update_evidence_markers() -> void:
	if _ev_marker_layer == null:
		return
	var show_markers := (
		GameManager.bedroom_door_opened
		and _player != null
		and _player.camera != null
		and not pause_panel.visible
		and not journal_panel.visible
		and not keypad_panel.visible
	)
	if not show_markers:
		_ev_marker_layer.visible = false
		return
	_ev_marker_layer.visible = true
	if _ev_nodes.is_empty():
		_cache_evidence_nodes()

	var cam := _player.camera
	var vp := get_viewport_rect().size
	var sharper := GameManager.get_active_character().evidence_highlight_bonus > 0.0
	var ppos := _player.global_position

	for eid in EVIDENCE_GUIDE.keys():
		var card := _ev_markers.get(eid) as PanelContainer
		if card == null:
			continue
		if GameManager.collected_evidence.has(eid):
			card.visible = false
			continue
		var node := _ev_nodes.get(eid) as Node3D
		if node == null or not is_instance_valid(node):
			card.visible = false
			continue

		var info: Dictionary = EVIDENCE_GUIDE[eid]
		var target := node.global_position + Vector3(0, 0.50, 0)
		var dist_m := int(round(ppos.distance_to(target)))
		var dy := target.y - (ppos.y + 0.8)
		var floor_arrow := " ↑" if dy > 1.8 else (" ↓" if dy < -1.8 else "")
		var local_p := cam.to_local(target)
		var in_front := local_p.z < -0.15
		var scr := cam.unproject_position(target) if in_front else Vector2(
			vp.x * 0.96 if local_p.x >= 0.0 else vp.x * 0.04,
			clampf(vp.y * 0.48 - local_p.y * 42.0, 120.0, vp.y - 210.0)
		)

		var on_screen := in_front and scr.x >= 18.0 and scr.x <= vp.x - 18.0 and scr.y >= 100.0 and scr.y <= vp.y - 185.0
		var t_lbl := card.find_child("Title", true, false) as Label
		var s_lbl := card.find_child("Sub", true, false) as Label
		if on_screen:
			t_lbl.text = "◆ %s (%dm%s)" % [str(info["name"]), dist_m, floor_arrow]
			s_lbl.text = str(info["room"])
			s_lbl.visible = true
		else:
			if scr.x > vp.x * 0.5:
				t_lbl.text = "◆ %s %dm%s ▶" % [str(info["name"]), dist_m, floor_arrow]
			else:
				t_lbl.text = "◀ ◆ %s %dm%s" % [str(info["name"]), dist_m, floor_arrow]
			s_lbl.visible = false

		card.modulate.a = 0.96 if (on_screen or sharper) else 0.78
		var sz := card.get_combined_minimum_size()
		card.size = sz
		var half := sz * 0.5
		card.position = Vector2(
			clampf(scr.x - half.x, 14.0, vp.x - sz.x - 14.0),
			clampf(scr.y - half.y, 92.0, vp.y - sz.y - 196.0)
		)
		card.visible = true

func _process(delta: float) -> void:
	if _msg_timer > 0.0:
		_msg_timer -= delta
		if _msg_timer <= 0.0:
			msg_label.text = ""
	if _discovery_timer > 0.0:
		_discovery_timer -= delta
		if _discovery_timer <= 0.0 and _discovery_panel:
			_discovery_panel.visible = false
	_update_evidence_markers()
	# Throttle HUD mood & vignette updates to ~10 Hz (eliminates per-frame group scans on mobile!)
	_hud_tick -= delta
	if _hud_tick > 0.0:
		return
	_hud_tick = 0.10
	if _captor_ref == null or not is_instance_valid(_captor_ref):
		_captor_ref = get_tree().get_first_node_in_group("captor")
	if _captor_ref and _captor_ref.has_method("get_mood_text"):
		var mood := str(_captor_ref.call("get_mood_text"))
		var c := GameManager.get_active_character()
		var next_text := "%s (%s)  |  Chances: %d/%d  |  %s  |  Host: %s" % [c.display_name, c.trait_name, GameManager.attempts_left, GameManager.get_max_attempts(), GameManager.get_difficulty_label(), mood]
		if next_text != _last_squad_text:
			_last_squad_text = next_text
			squad_label.text = next_text
	if _vignette_mat and _player and _captor_ref:
		var d := _player.global_position.distance_to((_captor_ref as Node3D).global_position)
		var danger := clampf(1.0 - (d / 13.0), 0.0, 1.0)
		if int(_captor_ref.get("state")) == 2: # CHASE
			danger = maxf(danger, 0.78)
		_vignette_mat.set_shader_parameter("danger_amount", danger)

	# Contextual bedroom tutorial prompt — fades away cleanly once player steps out & learns controls
	if _tutorial_label:
		var t := GameManager.tutorial_done
		if not GameManager.bedroom_door_opened:
			if not bool(t.get("moved", false)):
				_tutorial_label.text = "WASD / Left Stick: Move   •   Mouse / Drag Right: Look"
			elif not bool(t.get("flashlight_used", false)):
				_tutorial_label.text = "Press [F] or LIGHT to toggle your Flashlight"
			else:
				_tutorial_label.text = "Approach the bedroom door & press [E] / ACT to unlatch it"
			_tutorial_label.visible = true
		elif not bool(t.get("crouched", false)) or not bool(t.get("sprinted", false)):
			_tutorial_label.text = "[C] Crouch (Quieter)   •   [Shift] Run   •   Wardrobes / Beds: Hide"
			_tutorial_label.visible = true
		else:
			_tutorial_label.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if keypad_panel.visible:
			_close_keypad()
		elif journal_panel.visible:
			_toggle_journal()
		else:
			_toggle_pause()
	elif event.is_action_pressed("journal") and not pause_panel.visible and not keypad_panel.visible:
		_toggle_journal()

func _input(event: InputEvent) -> void:
	# Multi-touch virtual joystick (left 40%) + camera drag look (right 60%)
	if pause_panel.visible or journal_panel.visible or keypad_panel.visible:
		return
	if event is InputEventScreenTouch:
		var vp_w := get_viewport_rect().size.x
		if event.pressed:
			if event.position.x < vp_w * 0.42 and _joy_touch_id == -1:
				_joy_touch_id = event.index
				_joy_origin = joy_base.global_position + joy_base.size * 0.5
				_update_joystick(event.position)
			elif event.position.x >= vp_w * 0.42 and _look_touch_id == -1:
				_look_touch_id = event.index
				_last_look_pos = event.position
		else:
			if event.index == _joy_touch_id:
				_joy_touch_id = -1
				_reset_joystick()
			elif event.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_id:
			_update_joystick(event.position)
		elif event.index == _look_touch_id and _player:
			var diff: Vector2 = event.position - _last_look_pos
			_last_look_pos = event.position
			_player.add_look_delta(diff.x, diff.y, true)

func _update_joystick(pos: Vector2) -> void:
	var offset := pos - _joy_origin
	if offset.length() > _joy_radius:
		offset = offset.normalized() * _joy_radius
	joy_knob.position = joy_base.size * 0.5 - joy_knob.size * 0.5 + offset
	if _player:
		_player.touch_move_vec = offset / _joy_radius

func _reset_joystick() -> void:
	joy_knob.position = joy_base.size * 0.5 - joy_knob.size * 0.5
	if _player:
		_player.touch_move_vec = Vector2.ZERO

func _refresh_hud() -> void:
	obj_label.text = GameManager.get_current_objective_text()
	ev_label.text = "Evidence: %d / %d" % [GameManager.collected_evidence.size(), GameManager.TOTAL_EVIDENCE_COUNT]
	var c := GameManager.get_active_character()
	_last_squad_text = "%s (%s)  |  Chances: %d/%d  |  %s" % [c.display_name, c.trait_name, GameManager.attempts_left, GameManager.get_max_attempts(), GameManager.get_difficulty_label()]
	squad_label.text = _last_squad_text
	if _inv_label:
		var held := GameManager.get_held_item_id()
		var hand_txt := RosterCatalog.make_item(held).display_name if not held.is_empty() else "Empty"
		_inv_label.text = "Hand: %s   |   Evidence Bag: %d/%d (Safe)" % [hand_txt, GameManager.collected_evidence.size(), GameManager.TOTAL_EVIDENCE_COUNT]
	if drop_btn:
		drop_btn.disabled = GameManager.get_held_item_id().is_empty()
		drop_btn.modulate = Color(1.0, 0.86, 0.50) if not drop_btn.disabled else Color(0.65, 0.65, 0.70, 0.70)
	throw_btn.text = "THROW (%d)" % GameManager.get_item_count("bottle")

func _show_message(text: String, duration: float) -> void:
	msg_label.text = text
	_msg_timer = duration

func flash_caught() -> void:
	damage_flash.visible = true
	damage_flash.modulate.a = 0.85
	var tw := create_tween()
	tw.tween_property(damage_flash, "modulate:a", 0.0, 0.85)
	tw.tween_callback(func(): damage_flash.visible = false)

func _on_prompt_changed(prompt: String, has_target: bool) -> void:
	prompt_label.text = prompt
	interact_btn.modulate = Color(1.0, 0.92, 0.52) if has_target else Color(0.85, 0.85, 0.85, 0.72)

func _on_stats_changed(stamina: float, battery: float, _crouching: bool, _hidden: bool, _fl_on: bool) -> void:
	stamina_bar.value = stamina * 100.0
	battery_bar.value = battery * 100.0

func _on_interact_pressed() -> void:
	if _player:
		_player.do_interact()

func _on_crouch_pressed() -> void:
	if _player:
		_player.toggle_crouch()

func _on_sprint_down() -> void:
	if _player:
		_player.touch_sprint_held = true

func _on_sprint_up() -> void:
	if _player:
		_player.touch_sprint_held = false

func _on_flashlight_pressed() -> void:
	if _player:
		_player.toggle_flashlight()

func _on_throw_pressed() -> void:
	if _player:
		_player.throw_distraction()

func _on_drop_pressed() -> void:
	if _player:
		_player.drop_held_item()

func _on_journal_btn_pressed() -> void:
	_toggle_journal()

func _toggle_journal() -> void:
	var open := not journal_panel.visible
	journal_panel.visible = open
	msg_label.visible = not open
	if open:
		_populate_journal()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _player:
			_player.set_controls_locked(true)
	else:
		if OS.get_name() != "Android":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if _player:
			_player.set_controls_locked(false)

func _populate_journal() -> void:
	var c := GameManager.get_active_character()
	var lines: Array[String] = [
		"OBJECTIVE: " + GameManager.get_current_objective_text(),
		"STUDY SAFE CODE: " + GameManager.get_visible_safe_code_hint(),
		"",
		"--- EVIDENCE LOCATIONS (%d / %d FOUND) ---" % [GameManager.collected_evidence.size(), GameManager.TOTAL_EVIDENCE_COUNT],
	]
	var ch_id := GameManager.get_active_character().id
	for eid in ["ev_newspaper", "ev_photo", "ev_recorder", "ev_ledger"]:
		var info: Dictionary = EVIDENCE_GUIDE[eid]
		if GameManager.collected_evidence.has(eid):
			var d := StoryData.get_evidence_discovery(eid, ch_id)
			lines.append("✓ %s (%s)\n   %s\n   \"%s\"" % [str(d["title"]), str(info["room"]), str(d["history"]), str(d["personal"])])
		elif GameManager.bedroom_door_opened:
			lines.append("○ %s — %s (%s)" % [str(info["name"]), str(info["room"]), str(info["spot"])])
		else:
			lines.append("○ ??? — Open the Locked Bedroom door to reveal locations")
	lines.append("")
	lines.append("--- YOUR CHARACTER ---")
	lines.append("• %s — %s" % [c.display_name, c.role_title])
	lines.append("  Trait (%s): %s" % [c.trait_name, c.trait_description])
	lines.append("  Past Secret: %s" % c.past_secret)
	lines.append("  Difficulty: %s  |  Chances: %d / %d" % [GameManager.get_difficulty_label(), GameManager.attempts_left, GameManager.get_max_attempts()])
	lines.append("")
	lines.append("--- INVENTORY ---")
	if GameManager.inventory.is_empty():
		lines.append("(Empty)")
	else:
		for k in GameManager.inventory.keys():
			var item := RosterCatalog.make_item(str(k))
			lines.append("• %s x%d — %s" % [item.display_name, int(GameManager.inventory[k]), item.short_description])
	journal_text.text = "\n".join(lines)

func _toggle_pause() -> void:
	var open := not pause_panel.visible
	pause_panel.visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else (Input.MOUSE_MODE_CAPTURED if OS.get_name() != "Android" else Input.MOUSE_MODE_VISIBLE)
	pause_toggled.emit(open)

func _on_resume_pressed() -> void:
	_toggle_pause()

func _on_menu_pressed() -> void:
	GameManager.auto_save(_player)
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")

func _open_keypad(safe_ref: SafeBox) -> void:
	_active_safe = safe_ref
	_entered_code = ""
	keypad_display.text = "_ _ _"
	keypad_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player:
		_player.set_controls_locked(true)

func _close_keypad() -> void:
	keypad_panel.visible = false
	_active_safe = null
	if OS.get_name() != "Android":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _player:
		_player.set_controls_locked(false)

func _on_digit_pressed(d: String) -> void:
	if _entered_code.length() >= 3:
		return
	AudioManager.play_sfx("click", -6.0, 1.0 + _entered_code.length() * 0.1)
	_entered_code += d
	var padded := _entered_code
	while padded.length() < 3:
		padded += "_"
	keypad_display.text = "%s %s %s" % [padded[0], padded[1], padded[2]]
	if _entered_code.length() == 3 and _active_safe:
		var ok := _active_safe.try_code(_entered_code)
		if ok:
			_close_keypad()
		else:
			_entered_code = ""
			keypad_display.text = "_ _ _"

func _on_keypad_clear_pressed() -> void:
	_entered_code = ""
	keypad_display.text = "_ _ _"
