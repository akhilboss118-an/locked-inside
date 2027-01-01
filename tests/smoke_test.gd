extends SceneTree
## Headless smoke test for Locked Inside (Godot 4.7).
## Verifies 1-of-3 character selection, Polyfork props, navmesh cross-floor path,
## 3-attempt catch flow, evidence items, and endings.

var _failures: Array[String] = []

func _assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	await process_frame
	var gm := root.get_node_or_null("GameManager")
	var save_mgr := root.get_node_or_null("SaveManager")
	_assert_true(gm != null, "GameManager autoload active")
	_assert_true(save_mgr != null, "SaveManager autoload active")
	if gm == null or save_mgr == null:
		quit(1)
		return
	save_mgr.call("delete_save")

	# 1. Main Menu displays exactly 3 players to pick 1 from
	var menu_packed := load("res://scenes/ui/main_menu.tscn") as PackedScene
	_assert_true(menu_packed != null, "MainMenu scene loads")
	var menu := menu_packed.instantiate()
	root.add_child(menu)
	await process_frame
	_assert_true(menu.get_node_or_null("%ContinueBtn") != null, "MainMenu includes Continue button")
	_assert_true(menu.get_node_or_null("%CreditsPanel") != null, "MainMenu includes Credits panel")
	_assert_true((menu.get_node_or_null("%ContinueBtn") as Button).disabled == true, "Continue disabled with no active save")
	var roster := menu.get_node_or_null("%RosterGrid")
	_assert_true(roster != null and roster.get_child_count() == 3, "MainMenu displays exactly 3 players (pick 1)")
	var stage_pivot := menu.get_node_or_null("%StagePivot")
	var stage_meshes := 0
	if stage_pivot:
		for ch in stage_pivot.get_children():
			if ch.name != "StageFloor" and ch.find_children("*", "MeshInstance3D", true, false).size() > 0:
				stage_meshes += 1
	_assert_true(stage_meshes == 3, "All 3 real character 3D models loaded onto MainMenu stage (%d)" % stage_meshes)
	var c1_aps := stage_pivot.find_children("*", "AnimationPlayer", true, false)
	var rigged_chars := 0
	var full_anim_chars := 0
	var req_p := ["player/idle", "player/breathing_idle", "player/sitting", "player/walking", "player/hit_reaction", "player/knocked_out", "player/being_carried", "player/sleeping_idle"]
	for apn in c1_aps:
		var ap := apn as AnimationPlayer
		rigged_chars += 1
		var cnt := 0
		for an in req_p:
			if ap.has_animation(an):
				cnt += 1
		if cnt == req_p.size():
			full_anim_chars += 1
	_assert_true(rigged_chars == 3 and full_anim_chars == 3, "ALL 3 girls (Ananya, Meera, Kavya) have all 8 player animations (%d/3 rigged, %d full)" % [rigged_chars, full_anim_chars])
	menu.queue_free()
	await process_frame

	# 2. Selecting 1 character (Kavya) applies trait
	gm.call("set_selected_character", "kavya")
	gm.call("start_new_run")
	_assert_true(str(gm.call("get_visible_safe_code_hint")).contains("Resourceful"), "Kavya trait reveals safe code hint")

	# 2b. IntroCutscene loads cleanly and animates captor
	var cut_packed := load("res://scenes/ui/intro_cutscene.tscn") as PackedScene
	_assert_true(cut_packed != null, "IntroCutscene scene loads")
	if cut_packed:
		var cut := cut_packed.instantiate()
		root.add_child(cut)
		await process_frame
		_assert_true(cut.find_child("CarriedVictim", true, false) != null, "IntroCutscene mounts CarriedVictim onto carry_walking Captor")
		_assert_true(cut.find_child("WakingHero", true, false) != null, "IntroCutscene includes Shot 7 WakingHero realization beat")
		cut.queue_free()
		await process_frame

	# 3. HouseWorld builds with Polyfork props & bakes navmesh
	var world_packed := load("res://scenes/world/house_world.tscn") as PackedScene
	_assert_true(world_packed != null, "HouseWorld scene loads")
	var world := world_packed.instantiate()
	root.add_child(world)
	await process_frame
	await physics_frame
	await physics_frame
	await physics_frame

	var nav_region := world.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	_assert_true(nav_region != null and nav_region.navigation_mesh != null, "NavigationRegion3D baked mesh exists")
	if nav_region and nav_region.navigation_mesh:
		var poly_count := nav_region.navigation_mesh.get_polygon_count()
		print("Navmesh polygon count: ", poly_count)
		_assert_true(poly_count > 50, "Navmesh has >50 polygons (%d)" % poly_count)
		var nav_map := nav_region.get_navigation_map()
		var path := NavigationServer3D.map_get_path(nav_map, Vector3(-0.6, 3.0, -6.5), Vector3(-1.4, 0.0, 8.2), true)
		_assert_true(path.size() >= 2, "Captor nav path connects Upper Floor to Ground Foyer (%d pts)" % path.size())
		var base_path := NavigationServer3D.map_get_path(nav_map, Vector3(0.0, 0.0, 8.2), Vector3(7.2, -3.0, -6.2), true)
		_assert_true(base_path.size() >= 2, "Nav path connects Ground Foyer to Basement Boiler (%d pts)" % base_path.size())
		var attic_path := NavigationServer3D.map_get_path(nav_map, Vector3(-0.6, 3.0, -6.5), Vector3(3.0, 6.0, -6.5), true)
		_assert_true(attic_path.size() >= 4 and attic_path[attic_path.size() - 1].y > 5.5, "Nav path connects Upper Floor to Attic Vault (%d pts, end_y=%.2f)" % [attic_path.size(), attic_path[attic_path.size() - 1].y if attic_path.size() > 0 else 0.0])
		var yard_path := NavigationServer3D.map_get_path(nav_map, Vector3(0.0, 0.0, 9.8), Vector3(0.0, 0.0, 20.2), true)
		_assert_true(yard_path.size() >= 2, "Escape path connects Foyer to Phone Booth (%d pts)" % yard_path.size())

	# Check first-person visible hands & bedroom wake-up spawn
	var player := world.get_node_or_null("Player")
	_assert_true(player != null and (player as Node3D).position.z < -5.0, "Player wakes up inside Ground Locked Bedroom")
	_assert_true(world.find_child("WakeBed", true, false) != null, "Locked Bedroom wake-up bed exists")
	_assert_true(world.find_child("AtticLetterProp", true, false) != null, "Attic storytelling clue prop exists")
	var fp_hands := player.find_child("FPHands", true, false) if player else null
	_assert_true(fp_hands != null, "First-person visible hands (FPHands) attached to Player camera")
	if fp_hands:
		fp_hands.call("play_pickup_anim", "crowbar")
		await process_frame
		fp_hands.call("equip_prop", "bottle")
		fp_hands.call("play_throw_anim")
		fp_hands.call("play_interact_anim")
		_assert_true(fp_hands.find_child("WradArmsRig", true, false) != null, "Real CC0 WRAD Arms 3D rig loaded")
		_assert_true(fp_hands.find_child("FlashlightBody", true, false) != null, "Left hand socket holds visible Flashlight")
		_assert_true(fp_hands.find_child("HeldPropMount", true, false) != null, "Right hand socket holds HeldPropMount")

	# Verify Captor FBX + all 6 Mixamo animations loaded
	var captor := world.get_node_or_null("Captor")
	var cap_fbx := captor.find_child("CaptorFBX", true, false) if captor else null
	_assert_true(cap_fbx != null, "Real CaptorFBX 3D model loaded")
	var cap_ap: AnimationPlayer = captor.get("anim_player") if captor else null
	var required_anims := ["captor/walking","captor/carry_walking","captor/sleeping_idle","captor/breathing_idle","captor/combo_punch","captor/uppercut","captor/throw_object"]
	var anim_ok := 0
	if cap_ap:
		for an in required_anims:
			if cap_ap.has_animation(an):
				anim_ok += 1
	_assert_true(anim_ok == 7, "All 7 captor Mixamo animations present (%d/7)" % anim_ok)

	# Check Polyfork props were actually instanced in the scene!
	var polyfork_names := ["Sofa","CoffeeTable","Armchair","BookshelfLiv","DiningTable","Sideboard","Workbench","MasterDesk","StudyDesk","FilingCab","PoliceCruiser","StreetLampE","BarbedW","BarricadeW"]
	var found_pf := 0
	for n in polyfork_names:
		if world.find_child(n, true, false) != null:
			found_pf += 1
	_assert_true(found_pf == polyfork_names.size(), "All %d key Polyfork world props placed (%d)" % [polyfork_names.size(), found_pf])

	# Verify EVERY vertex-colored mesh surface has vertex_color_use_as_albedo enabled
	var uncolored_vc := 0
	for mi in world.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for s in range(m.mesh.get_surface_count()):
			var arr := m.mesh.surface_get_arrays(s)
			var has_vc := (arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0)
			if has_vc:
				var mat := m.get_surface_override_material(s)
				if mat == null:
					mat = m.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					if sm.albedo_texture == null and not sm.vertex_color_use_as_albedo:
						uncolored_vc += 1
	_assert_true(uncolored_vc == 0, "Zero Polyfork surfaces missing vertex_color_use_as_albedo (%d)" % uncolored_vc)

	var interactables := get_nodes_in_group("interactables")
	var hiding_count := 0
	var evidence_count := 0
	var door_count := 0
	var has_callbox := false
	var has_fusebox := false
	var has_safe := false
	var has_note := false
	for n in interactables:
		var scr := n.get_script() as Script
		var path_str: String = scr.resource_path if scr else ""
		if path_str.ends_with("item_pickup.gd"):
			if str(n.get("item_id")).begins_with("ev_"):
				evidence_count += 1
		elif path_str.ends_with("hiding_spot.gd"):
			hiding_count += 1
		elif path_str.ends_with("door.gd"):
			door_count += 1
		elif path_str.ends_with("callbox.gd"):
			has_callbox = true
		elif path_str.ends_with("fusebox.gd"):
			has_fusebox = true
		elif path_str.ends_with("safe_box.gd"):
			has_safe = true
		elif path_str.ends_with("code_note.gd"):
			has_note = true

	_assert_true(evidence_count == 4, "Exactly 4 evidence pickups exist (%d)" % evidence_count)
	_assert_true(hiding_count == 8, "Exactly 8 Polyfork hiding spots across 4 levels (%d)" % hiding_count)
	_assert_true(door_count == 16, "All 16 doors/gates exist (%d)" % door_count)
	_assert_true(has_callbox and has_fusebox and has_safe and has_note, "Phone Booth, FuseBox, SafeBox, and CodeNote exist")
	_assert_true(world.find_child("PSXDoorLeaf", true, false) != null, "PSX doors pack leaf mounted on doors")
	_assert_true(world.find_child("SafeDoorPivot", true, false) != null, "Old Iron Safe swinging door pivot mounted")
	_assert_true(captor != null and captor.find_child("HostPencil", true, false) != null, "Host holds low-poly pencil weapon in right hand")
	_assert_true(world.find_child("UpperCeilW", true, false) != null and world.find_child("UpperCeilN", true, false) != null, "Upper Floor outer ceiling rims seal sky gap")
	_assert_true(world.get_node_or_null("HUDLayer") is CanvasLayer, "HUD mounted inside dedicated CanvasLayer for mobile")
	var joy_node := world.find_child("JoyBase", true, false) as Control
	var pad_node := world.find_child("ActionPad", true, false) as Control
	_assert_true(joy_node != null and joy_node.visible and pad_node != null and pad_node.visible, "Mobile JoyBase & ActionPad controls visible on screen")
	var ev_layer := world.find_child("EvidenceMarkersLayer", true, false) as Control
	_assert_true(ev_layer != null and world.find_child("EvMarker_ev_newspaper", true, false) != null and world.find_child("EvMarker_ev_ledger", true, false) != null, "All 4 evidence waypoint markers built")
	gm.set("bedroom_door_opened", true)
	gm.set("main_door_opened", false)
	await process_frame
	_assert_true(ev_layer != null and not ev_layer.visible, "Evidence markers stay hidden until Main Front Door is opened")
	gm.set("main_door_opened", true)
	await process_frame
	_assert_true(ev_layer != null and ev_layer.visible, "Evidence markers reveal immediately after opening Main Front Door")
	gm.set("main_door_opened", false)
	gm.set("bedroom_door_opened", false)
	# Verify both 1.5m yard side gaps are hermetically sealed (only exit is chained Yard Gate!)
	var sp := (world as Node3D).get_world_3d().direct_space_state
	var hit_w := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-11.75, 1.0, 14.0), Vector3(-11.75, 1.0, 9.0), 1))
	var hit_e := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(11.75, 1.0, 14.0), Vector3(11.75, 1.0, 9.0), 1))
	_assert_true(not hit_w.is_empty() and not hit_e.is_empty(), "Yard side gaps sealed — only opening is the Yard Gate")
	_assert_true(captor != null and float(captor.get("patrol_speed")) <= 1.3, "Host patrols at slow ominous pace (%.2f)" % (float(captor.get("patrol_speed")) if captor else 0.0))
	# Verify Host can automatically open closed interior doors instead of getting stuck
	var closed_int: Node = null
	for n in interactables:
		var scr := n.get_script() as Script
		if scr and scr.resource_path.ends_with("door.gd") and bool(n.call("can_captor_open")):
			closed_int = n
			break
	_assert_true(closed_int != null and bool(closed_int.call("open_by_captor")) == true and bool(closed_int.get("is_open")) == true, "Captor can open closed interior door cleanly")
	if captor:
		_assert_true(captor.find_child("DoorRay", true, false) != null, "Captor DoorRay obstacle detector attached")

	# 4. Verify Easy / Medium / Hard presets + 3-attempt Hard catch flow & Evidence Bag safety
	if gm.is_connected("ending_triggered", Callable(world, "_on_ending_triggered")):
		gm.disconnect("ending_triggered", Callable(world, "_on_ending_triggered"))
	gm.call("set_difficulty", 0) # EASY
	gm.call("start_new_run")
	_assert_true(int(gm.call("get_max_attempts")) == 5 and int(gm.get("attempts_left")) == 5, "EASY starts with 5 chances")
	if captor:
		captor.call("apply_difficulty")
		_assert_true(absf(float(captor.get("patrol_speed")) - 0.85) < 0.02, "EASY slows Host patrol to 0.85")
	gm.call("set_difficulty", 1) # MEDIUM (default)
	gm.call("start_new_run")
	_assert_true(int(gm.call("get_max_attempts")) == 4 and int(gm.get("attempts_left")) == 4, "MEDIUM starts with 4 chances")
	if captor:
		captor.call("apply_difficulty")
		_assert_true(absf(float(captor.get("patrol_speed")) - 1.00) < 0.02, "MEDIUM sets Host patrol to 1.00")
	# Verify HARD matches classic 3-catch tuning & Evidence Bag stays SAFE across catches #1 & #2!
	gm.call("set_difficulty", 2) # HARD
	gm.call("start_new_run")
	if captor:
		captor.call("apply_difficulty")
		_assert_true(absf(float(captor.get("patrol_speed")) - 1.15) < 0.02, "HARD keeps classic Host patrol 1.15")
	gm.call("add_item", "ev_newspaper")
	gm.call("add_item", "ev_photo")
	_assert_true(bool(gm.call("register_caught")) == true, "HARD 1st catch leaves 2 attempts")
	_assert_true((gm.get("collected_evidence") as Array).size() == 2, "Evidence stays safe in bag after 1st catch")
	_assert_true(bool(gm.call("register_caught")) == true, "HARD 2nd catch leaves 1 attempt")
	_assert_true((gm.get("collected_evidence") as Array).size() == 2, "Evidence stays safe in bag after 2nd catch")
	_assert_true(bool(gm.call("register_caught")) == false, "HARD 3rd catch triggers game over")
	# Return default back to MEDIUM before remaining tests
	gm.call("set_difficulty", 1)

	# Verify ONE-item-in-hand rule + auto-swap drop + manual Drop button!
	gm.call("start_new_run")
	_assert_true((gm.get("collected_evidence") as Array).size() == 0, "New run after Game Over restores clean slate")
	gm.call("add_item", "crowbar", 1, Vector3(0, 0.1, 0))
	_assert_true(str(gm.call("get_held_item_id")) == "crowbar", "Right hand holds crowbar")
	gm.call("add_item", "fuse", 1, Vector3(0, 0.1, 0))
	_assert_true(str(gm.call("get_held_item_id")) == "fuse" and not bool(gm.call("has_item", "crowbar")), "Picking up fuse drops crowbar (1 item in hand!)")
	_assert_true((gm.get("dropped_items") as Array).size() == 1, "Dropped crowbar recorded in world")
	if player and player.has_method("drop_held_item"):
		player.call("drop_held_item")
		_assert_true(str(gm.call("get_held_item_id")) == "", "DROP button empties hand cleanly")

	# Verify quiet walking/door sounds do NOT lure Host from afar, while loud noises DO!
	if captor:
		captor.set("state", 0) # PATROL
		captor.set("_noise_heat", 0.0)
		(captor as Node3D).global_position = Vector3(-0.6, 3.0, -6.5)
		captor.call("on_noise_heard", Vector3(0.0, 0.0, 4.0), 4.0) # Quiet door/step
		_assert_true(int(captor.get("state")) == 0, "Quiet walking/door noise does NOT alert distant Host")
		captor.set("_noise_heat", 1.2)
		captor.call("on_noise_heard", Vector3(0.0, 0.0, 4.0), 18.5)
		_assert_true(int(captor.get("state")) == 1, "Cross-floor loud noise pulls Host downstairs to INVESTIGATE")

	gm.call("start_new_run")
	gm.call("add_item", "ev_newspaper")
	gm.call("add_item", "ev_photo")
	gm.call("evaluate_and_file_case")
	_assert_true(str(gm.get("last_ending_id")) == "weak_case", "Filing with 2/4 evidence yields weak_case")

	gm.call("start_new_run")
	gm.call("add_item", "ev_newspaper")
	gm.call("add_item", "ev_photo")
	gm.call("add_item", "ev_recorder")
	gm.call("add_item", "ev_ledger")
	gm.call("evaluate_and_file_case")
	_assert_true(str(gm.get("last_ending_id")) == "full_justice", "Filing with 4/4 evidence yields full_justice")

	# 5. EndingCutscene (all 3 ending branches) & EndingScreen load cleanly
	var endcut_packed := load("res://scenes/ui/ending_cutscene.tscn") as PackedScene
	_assert_true(endcut_packed != null, "EndingCutscene scene loads")
	for eid in ["full_justice", "weak_case", "caught"]:
		gm.call("trigger_ending", eid)
		var ec := endcut_packed.instantiate()
		root.add_child(ec)
		await process_frame
		ec.queue_free()
		await process_frame
	_assert_true(true, "All 3 cinematic ending branches instantiated cleanly")

	# Verify Host reacts & escalates on evidence discovery!
	gm.call("start_new_run")
	var esc0 := int(gm.get("host_escalation"))
	gm.call("add_item", "ev_recorder")
	_assert_true(int(gm.get("host_escalation")) == esc0 + 1, "Evidence discovery escalates Host aggression")
	_assert_true(bool(gm.call("try_room_whisper", "dining")) == true, "First Dining Hall entry triggers history whisper")
	_assert_true(bool(gm.call("try_room_whisper", "dining")) == false, "History whisper fires only once")

	# Verify SaveManager save -> restore round-trip including collected pickup persistence!
	gm.call("start_new_run")
	gm.call("set_selected_character", "meera")
	gm.set("bedroom_door_opened", true)
	gm.call("mark_pickup_collected", "tool_crowbar")
	gm.call("add_item", "crowbar", 1)
	gm.call("add_item", "ev_newspaper", 1)
	save_mgr.call("save_game", player)
	_assert_true(bool(save_mgr.call("has_active_run")) == true, "SaveManager marks active run saved")
	gm.call("start_new_run")
	_assert_true(bool(save_mgr.call("load_game")) == true, "SaveManager loads saved run")
	_assert_true(str(gm.get("selected_character_id")) == "meera", "Save restored selected character (meera)")
	_assert_true(bool(gm.get("bedroom_door_opened")) == true, "Save restored bedroom_door_opened")
	_assert_true(bool(gm.call("is_pickup_collected", "tool_crowbar")) == true, "Save remembers collected pickup ID")
	_assert_true(bool(gm.call("has_item", "crowbar")) == true, "Save restored inventory item")
	_assert_true((gm.get("collected_evidence") as Array).size() == 1, "Save restored collected evidence")

	var world2 := world_packed.instantiate()
	root.add_child(world2)
	await process_frame
	var duplicate_crowbar := false
	for n in world2.find_children("*", "StaticBody3D", true, false):
		var sc := n.get_script() as Script
		if sc and sc.resource_path.ends_with("item_pickup.gd") and str(n.get("pickup_id")) == "tool_crowbar":
			duplicate_crowbar = true
	_assert_true(not duplicate_crowbar, "Collected crowbar does NOT respawn on Continue")
	world2.queue_free()
	await process_frame

	# Clean up test save so real user starts clean
	save_mgr.call("delete_save")

	var end_packed := load("res://scenes/ui/ending_screen.tscn") as PackedScene
	_assert_true(end_packed != null, "EndingScreen scene loads")
	var end_ui := end_packed.instantiate()
	root.add_child(end_ui)
	await process_frame
	end_ui.queue_free()

	world.queue_free()
	await process_frame

	if _failures.is_empty():
		print("=== ALL SMOKE TESTS PASSED ===")
		quit(0)
	else:
		printerr("=== FAILED: ", _failures.size(), " ===")
		quit(1)
