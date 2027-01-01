extends Control
## Ending / Police Case Report screen showing outcome of escaping and filing the case.

@onready var title_label: Label = %TitleLabel
@onready var subtitle_label: Label = %SubtitleLabel
@onready var report_label: Label = %ReportLabel

func _ready() -> void:
	theme = HorrorTheme.get_theme()
	if HorrorTheme.get_title_font():
		title_label.add_theme_font_override("font", HorrorTheme.get_title_font())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.set_captor_danger(0.0)
	AudioManager.stop_ambience()
	var s := GameManager.last_ending_summary
	var ending_id: String = str(s.get("ending_id", "caught"))
	var ev_count := int(s.get("evidence_count", 0))
	var total_ev := int(s.get("total_evidence", GameManager.TOTAL_EVIDENCE_COUNT))
	var secs := int(s.get("elapsed_sec", 0.0))
	var mins := secs / 60
	var rem := secs % 60
	var p_id := str(s.get("player_id", GameManager.get_active_character().id))
	var p_name := str(s.get("player_name", GameManager.get_active_character().display_name))
	var p_role := str(s.get("player_role", GameManager.get_active_character().role_title))
	var epilogue := StoryData.get_ending_epilogue(ending_id, p_id, ev_count)

	match ending_id:
		"full_justice":
			title_label.text = str(epilogue.get("headline", "CASE FILED — ARREST WARRANT ISSUED"))
			title_label.modulate = Color(0.55, 0.92, 0.58)
			subtitle_label.text = "\"Now I understand what really happened.\" — %s" % str(epilogue.get("line2", ""))
		"weak_case":
			title_label.text = str(epilogue.get("headline", "ESCAPED — INSUFFICIENT EVIDENCE"))
			title_label.modulate = Color(0.95, 0.78, 0.35)
			subtitle_label.text = str(epilogue.get("line2", "You escaped alive, but the case needs all %d evidence items to convict him." % total_ev))
		_:
			title_label.text = str(epilogue.get("headline", "CAPTURED — CASE NEVER FILED"))
			title_label.modulate = Color(0.92, 0.32, 0.32)
			subtitle_label.text = str(epilogue.get("line2", "The captor stopped you after all %d attempts before you could escape." % int(s.get("max_attempts", GameManager.get_max_attempts()))))

	var lines: Array[String] = [
		"Player: %s (%s)" % [p_name, p_role],
		"Difficulty: %s" % str(s.get("difficulty", GameManager.get_difficulty_label())),
		"Time Elapsed: %02d:%02d" % [mins, rem],
		"Evidence Submitted: %d / %d" % [ev_count, total_ev],
		"Times Caught: %d / %d" % [int(s.get("times_caught", 0)), int(s.get("max_attempts", GameManager.get_max_attempts()))],
		"",
		"Case Notes — What Really Happened:",
	]
	var ev_ids: Array = s.get("evidence_ids", [])
	if ev_ids.is_empty():
		lines.append("- No physical evidence recovered from the house.")
	else:
		for eid in ev_ids:
			var eid_s := str(eid)
			var item := RosterCatalog.make_item(eid_s)
			var disc := StoryData.get_evidence_discovery(eid_s, p_id)
			lines.append("- %s (%s): %s" % [item.display_name, str(disc.get("title", "")), str(disc.get("personal", item.case_note))])

	report_label.text = "\n".join(lines)

func _on_retry_pressed() -> void:
	AudioManager.play_sfx("click", -5.0)
	GameManager.start_new_run()
	get_tree().change_scene_to_file("res://scenes/world/house_world.tscn")

func _on_menu_pressed() -> void:
	AudioManager.play_sfx("click", -5.0)
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
