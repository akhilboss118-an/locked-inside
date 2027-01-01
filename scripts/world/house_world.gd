extends Node3D
class_name HouseWorld
## Builds the large Granny-style 4-level low-poly horror mansion:
##   Level -1: Basement / Cellar (Y = -3.0) — Wine Cellar, Boiler/Breaker, Holding Cell
##   Level  0: Ground Floor (Y = 0.0)       — 9 looping rooms + Grand Entry Foyer
##   Level  1: Upper Floor (Y = 3.0)        — 7 looping rooms + Balcony Gallery
##   Level  2: Attic Loft (Y = 6.0)         — Open Rafters + Hidden Loft Vault
## Plus fenced Yard, Kenney City Builder Road & Buildings, Tiny Treats Props,
## Polyfork Furniture/Hiding Spots/Vehicles, 16 Doors/Gates, and 4-level NavMesh.

const WALL_H := 2.8
const SLAB_T := 0.2
const BASE_Y := -3.0
const FLOOR2_Y := 3.0
const ATTIC_Y := 6.0
const EXT_T := 0.35
const INT_T := 0.25
const DOOR_W := 1.75
const DOOR_H := 2.2

var _nav_region: NavigationRegion3D
var _nav_geo_root: Node3D
var _interact_root: Node3D
var _decor_root: Node3D
var _emergency_lights: Array[OmniLight3D] = []
var _all_omni_lights: Array[OmniLight3D] = []
var _light_cull_t: float = 0.0
var _candle_flames: Array[Node3D] = []
var _flame_t: float = 0.0
var _moonlight: DirectionalLight3D
var _wall_uv_cache: Dictionary = {}
var _slab_uv_cache: Dictionary = {}

var _player: PlayerController
var _captor: CaptorAI
var _hud: Control
var _knock_timer: float = 18.0

var _mat_floor_wood: StandardMaterial3D
var _mat_floor_tile: StandardMaterial3D
var _mat_floor_conc: StandardMaterial3D
var _mat_floor_stone: StandardMaterial3D
var _mat_floor_carpet: StandardMaterial3D
var _mat_floor_ext: StandardMaterial3D
var _mat_wall_int: StandardMaterial3D
var _mat_wall_paper: StandardMaterial3D
var _mat_header_sage: StandardMaterial3D
var _mat_header_burgundy: StandardMaterial3D
var _mat_wall_panel: StandardMaterial3D
var _mat_wall_ext: StandardMaterial3D
var _mat_wall_cell: StandardMaterial3D
var _mat_rug_persian: StandardMaterial3D
var _mat_wood_dark: StandardMaterial3D
var _mat_wood_mid: StandardMaterial3D
var _mat_metal_dark: StandardMaterial3D
var _mat_bulb_off: StandardMaterial3D
var _mat_bulb_on: StandardMaterial3D

var _spawn_pos := Vector3(-1.4, 0.05, -8.2) # Ground-floor Locked Bedroom facing latched South Door!

func _ready() -> void:
	if not GameManager.run_active:
		GameManager.start_new_run()
	_init_materials()
	_setup_environment()

	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "NavigationRegion3D"
	add_child(_nav_region)

	_nav_geo_root = Node3D.new()
	_nav_geo_root.name = "NavGeometry"
	_nav_region.add_child(_nav_geo_root)

	_interact_root = Node3D.new()
	_interact_root.name = "Interactables"
	add_child(_interact_root)

	_decor_root = Node3D.new()
	_decor_root.name = "PropsAndDecor"
	add_child(_decor_root)

	_build_ground_and_yard()
	_build_basement()
	_build_ground_floor()
	_build_upper_floor()
	_build_attic_floor()
	_build_all_stairs()
	_build_doors()
	_build_hiding_spots()
	_build_furniture_and_props()
	_build_horror_atmosphere_details()
	_build_puzzles_and_items()
	_build_lights()
	_build_police_ending_zone()
	_bake_navmesh()
	_all_omni_lights.clear()
	for n in get_children():
		if n is OmniLight3D:
			_all_omni_lights.append(n as OmniLight3D)
	_spawn_actors()
	_attach_hud()

	AudioManager.stop_cutscene_music()
	AudioManager.start_ambience()
	if GameManager.power_restored:
		_turn_on_emergency_lights()
	GameManager.ending_triggered.connect(_on_ending_triggered)
	GameManager.item_dropped_in_world.connect(_on_item_dropped_in_world)
	if not GameManager.bedroom_door_opened:
		var ch_id := GameManager.get_active_character().id
		GameManager.post_message(StoryData.get_character_opening_thought(ch_id), 5.2)
	else:
		GameManager.post_message("Resumed inside the mansion — %s" % GameManager.get_current_objective_text(), 4.2)

func _process(delta: float) -> void:
	# Lightweight flickering candle flames (zero OmniLight cost!)
	_flame_t += delta
	for i in range(_candle_flames.size()):
		var fl := _candle_flames[i]
		if fl:
			var f := 0.88 + 0.22 * sin(_flame_t * 11.5 + float(i) * 2.1) + 0.08 * sin(_flame_t * 23.0 + float(i))
			fl.scale = Vector3(1.0, f, 1.0)
	if _player == null or not GameManager.run_active:
		return
	var p := _player.global_position
	# Dynamic distance light culling (cuts 14 lights -> 2-4 active lights on WebGL2 & low-end PCs!)
	_light_cull_t -= delta
	if _light_cull_t <= 0.0:
		_light_cull_t = 0.15
		for l in _all_omni_lights:
			if is_instance_valid(l):
				l.visible = (p.distance_squared_to(l.global_position) < pow(l.omni_range + 4.0, 2.0))
	# Dim shadowless moonlight indoors for deep warm-vs-shadow contrast; lift it outdoors on the foggy road!
	if _moonlight:
		var inside := (absf(p.x) < 11.4 and absf(p.z) < 12.4 and p.y < 9.5)
		var target_e := 0.03 if inside else 0.18
		_moonlight.light_energy = lerpf(_moonlight.light_energy, target_e, minf(1.0, delta * 3.0))
	# Distant eerie house knocking when Host is away
	if _captor and _captor.state != CaptorAI.State.CHASE:
		_knock_timer -= delta
		if _knock_timer <= 0.0:
			_knock_timer = randf_range(24.0, 40.0)
			if p.distance_to(_captor.global_position) > 7.5:
				AudioManager.play_knock(-13.5)
	# One-shot environmental history whispers in key rooms (zero extra puzzles or bloat!)
	if p.y > -1.0 and p.y < 2.2 and p.x < -4.0 and p.z > -4.0 and p.z < 3.0:
		GameManager.try_room_whisper("dining")
	elif p.y < -1.5 and p.x < -3.0:
		GameManager.try_room_whisper("cellar")
	elif p.y > 4.8 and p.z < -3.5:
		GameManager.try_room_whisper("attic")

func _make_textured_mat(tex_path: String, tint: Color, uv_scale: float = 0.42, roughness: float = 0.90, use_triplanar: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = roughness
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex:
			m.albedo_texture = tex
			if use_triplanar:
				m.uv1_triplanar = true
				m.uv1_world_triplanar = false # Local triplanar avoids world matrix cost per pixel on WebGL2!
				m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
			else:
				m.uv1_scale = Vector3(uv_scale, uv_scale, 1.0)
	return m

func _slab_mat_for(base_mat: Material, w: float, d: float) -> Material:
	if not (base_mat is StandardMaterial3D):
		return base_mat
	var sm := base_mat as StandardMaterial3D
	if sm.albedo_texture == null or sm.uv1_triplanar:
		return base_mat
	# Bucket UV repeats to whole numbers so huge slabs share cached non-triplanar materials (3x faster on WebGL2!)
	var rx := maxi(1, int(round(w * sm.uv1_scale.x)))
	var rz := maxi(1, int(round(d * sm.uv1_scale.y)))
	var key := "%s_%d_%d" % [str(sm.get_rid()), rx, rz]
	if not _slab_uv_cache.has(key):
		var dup := sm.duplicate() as StandardMaterial3D
		dup.uv1_scale = Vector3(float(rx), float(rz), 1.0)
		_slab_uv_cache[key] = dup
	return _slab_uv_cache[key] as Material

func _spawn_gltf(path: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, node_name: String = "Model", parent: Node3D = null) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.name = node_name
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = scl
	PlaceholderModels.prepare_imported_model(inst)
	(parent if parent != null else _decor_root).add_child(inst)
	return inst

func _init_materials() -> void:
	# Rich reference-inspired horror palette with crisp glossy-vs-matte roughness contrast!
	# Varnished dark mahogany wood floor (0.50 roughness catches flashlight sheen like Ref #1/#2)
	# Non-triplanar floor/ceiling materials save 3x texture fetches per pixel across 70% of the screen!
	_mat_floor_wood = _make_textured_mat("res://assets/textures/wood_floor.jpg", Color(0.46, 0.36, 0.28), 0.48, 0.50, false)
	_mat_floor_tile = _make_textured_mat("res://assets/textures/floor_tile.jpg", Color(0.52, 0.54, 0.55), 0.50, 0.55, false)
	_mat_floor_conc = _make_textured_mat("res://assets/textures/wall_concrete.jpg", Color(0.42, 0.44, 0.47), 0.36, 0.90, false)
	_mat_floor_stone = _make_textured_mat("res://assets/textures/floor_stone.jpg", Color(0.46, 0.47, 0.49), 0.42, 0.88, false)
	# Deep crimson-oxblood mansion carpet (Ref #5)
	_mat_floor_carpet = _make_textured_mat("res://assets/textures/floor_carpet.jpg", Color(0.42, 0.14, 0.15), 0.60, 0.98, false)
	_mat_floor_ext = _make_textured_mat("res://assets/textures/ground_grass.jpg", Color(0.32, 0.38, 0.32), 0.32, 0.98, false)
	# Ground Floor sage-blue plaster + dark walnut wainscoting (BoxMesh UVs lock baseboard to floor, 3x faster!)
	_mat_wall_int = StandardMaterial3D.new()
	_mat_wall_int.albedo_color = Color(0.95, 0.96, 0.96)
	_mat_wall_int.roughness = 0.88
	if ResourceLoader.exists("res://assets/textures/wall_sage_wainscot.jpg"):
		_mat_wall_int.albedo_texture = load("res://assets/textures/wall_sage_wainscot.jpg")
	# Upper Floor deep burgundy Victorian stripes + mahogany wainscoting!
	_mat_wall_paper = StandardMaterial3D.new()
	_mat_wall_paper.albedo_color = Color(0.95, 0.92, 0.92)
	_mat_wall_paper.roughness = 0.86
	if ResourceLoader.exists("res://assets/textures/wall_burgundy_wainscot.jpg"):
		_mat_wall_paper.albedo_texture = load("res://assets/textures/wall_burgundy_wainscot.jpg")
	# Matching plain upper-wall lintel colors so doorway headers blend seamlessly into walls!
	_mat_header_sage = PlaceholderModels.make_mat(Color(0.22, 0.27, 0.29), 0.92)
	_mat_header_burgundy = PlaceholderModels.make_mat(Color(0.20, 0.10, 0.10), 0.90)
	# Aged dark walnut timber paneling in Attic (Ref #1/#2!)
	_mat_wall_panel = _make_textured_mat("res://assets/textures/wall_woodpanel.jpg", Color(0.42, 0.32, 0.24), 0.42, 0.72)
	_mat_wall_ext = _make_textured_mat("res://assets/textures/wall_brick.jpg", Color(0.44, 0.38, 0.36), 0.40, 0.94)
	_mat_wall_cell = _make_textured_mat("res://assets/textures/wall_concrete.jpg", Color(0.42, 0.45, 0.49), 0.40, 0.90)
	_mat_rug_persian = StandardMaterial3D.new()
	_mat_rug_persian.roughness = 0.98
	if ResourceLoader.exists("res://assets/textures/rug_persian.jpg"):
		_mat_rug_persian.albedo_texture = load("res://assets/textures/rug_persian.jpg")
	_mat_wood_dark = PlaceholderModels.make_mat(Color(0.14, 0.09, 0.06), 0.56)
	_mat_wood_mid = PlaceholderModels.make_mat(Color(0.26, 0.17, 0.11), 0.62)
	_mat_metal_dark = PlaceholderModels.make_mat(Color(0.14, 0.15, 0.17), 0.48)
	_mat_bulb_off = PlaceholderModels.make_mat(Color(0.35, 0.33, 0.28), 0.6)
	_mat_bulb_on = PlaceholderModels.make_mat(Color(1.0, 0.88, 0.60), 0.2, Color(1.0, 0.82, 0.45), 2.4, true)

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.024, 0.032, 0.056)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Deep moody horror darkness with slight warm umber fill (matches Ref #1-#5!)
	env.ambient_light_color = Color(0.28, 0.25, 0.23)
	env.ambient_light_energy = 0.16
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.14
	env.adjustment_enabled = false # Disabled on mobile for extra FPS (ACES already gives crisp contrast!)
	env.fog_enabled = true
	env.fog_light_color = Color(0.026, 0.034, 0.052)
	env.fog_density = 0.030
	we.environment = env
	add_child(we)

	# Subtle pale moonlight (zero shadow cost!) — dimmed indoors & boosted outdoors in _process()
	var moon := DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
	moon.light_color = Color(0.66, 0.76, 0.96)
	moon.light_energy = 0.03
	moon.shadow_enabled = false
	add_child(moon)
	_moonlight = moon

func _add_solid_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, node_name: String, nav_source: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	if nav_source:
		body.add_to_group("nav_source")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	PlaceholderModels.add_box(body, size, Vector3.ZERO, mat, "Mesh")
	parent.add_child(body)
	return body

func _add_col_only(size: Vector3, pos: Vector3, node_name: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	_decor_root.add_child(body)

func _add_slab_rect(x1: float, x2: float, z1: float, z2: float, top_y: float, mat: Material, slab_name: String, nav_source: bool = true) -> void:
	var w := x2 - x1
	var d := z2 - z1
	if w <= 0.05 or d <= 0.05:
		return
	_add_solid_box(_nav_geo_root, Vector3(w, SLAB_T, d), Vector3((x1 + x2) * 0.5, top_y - SLAB_T * 0.5, (z1 + z2) * 0.5), _slab_mat_for(mat, w, d), slab_name, nav_source)

func _add_slab_with_hole(x1: float, x2: float, z1: float, z2: float, hx1: float, hx2: float, hz1: float, hz2: float, top_y: float, mat: Material, prefix: String) -> void:
	## Exact 4-rectangle watertight slab leaving a staircase opening [hx1..hx2, hz1..hz2]
	_add_slab_rect(x1, hx1, z1, z2, top_y, mat, prefix + "_W")
	_add_slab_rect(hx2, x2, z1, z2, top_y, mat, prefix + "_E")
	_add_slab_rect(hx1, hx2, z1, hz1, top_y, mat, prefix + "_N")
	_add_slab_rect(hx1, hx2, hz2, z2, top_y, mat, prefix + "_S")

func _wall_mat_for(base_mat: Material, seg_len: float, is_header: bool) -> Material:
	if base_mat != _mat_wall_int and base_mat != _mat_wall_paper:
		return base_mat
	if is_header:
		return _mat_header_sage if base_mat == _mat_wall_int else _mat_header_burgundy
	var rep := maxi(1, int(round(seg_len / 2.8)))
	var key := "%s_%d" % ["sage" if base_mat == _mat_wall_int else "burg", rep]
	if not _wall_uv_cache.has(key):
		var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		dup.uv1_scale = Vector3(float(rep), 1.0, 1.0)
		_wall_uv_cache[key] = dup
	return _wall_uv_cache[key] as Material

func _add_wall_segment(x1: float, z1: float, x2: float, z2: float, y_base: float, height: float, thick: float, mat: Material, wall_name: String, door_center_t: float = -1.0, door_w: float = DOOR_W, door_h: float = DOOR_H) -> void:
	var p1 := Vector3(x1, 0, z1)
	var p2 := Vector3(x2, 0, z2)
	var delta := p2 - p1
	var length := delta.length()
	if length < 0.05:
		return
	var dir := delta / length
	var angle_y := atan2(-dir.z, dir.x)

	# Lightweight mansion trim: keep doorway casings only (cuts ~85 extra mesh draw calls on mobile!)
	if door_center_t < 0.0:
		var mid := (p1 + p2) * 0.5 + Vector3(0, y_base + height * 0.5, 0)
		var b := _add_solid_box(_nav_geo_root, Vector3(length, height, thick), mid, _wall_mat_for(mat, length, false), wall_name, true)
		b.rotation.y = angle_y
		return

	var hole_start := maxf(0.0, door_center_t - door_w * 0.5)
	var hole_end := minf(length, door_center_t + door_w * 0.5)
	# Thick Victorian doorway casing molding framing every door opening (Ref #3!)
	var cas_l := PlaceholderModels.add_box(_decor_root, Vector3(0.14, door_h + 0.12, thick + 0.09), p1 + dir * hole_start + Vector3(0, y_base + door_h * 0.5, 0), _mat_wood_dark, wall_name + "_CasL")
	cas_l.rotation.y = angle_y
	var cas_r := PlaceholderModels.add_box(_decor_root, Vector3(0.14, door_h + 0.12, thick + 0.09), p1 + dir * hole_end + Vector3(0, y_base + door_h * 0.5, 0), _mat_wood_dark, wall_name + "_CasR")
	cas_r.rotation.y = angle_y
	var cas_t := PlaceholderModels.add_box(_decor_root, Vector3(door_w + 0.28, 0.18, thick + 0.11), p1 + dir * ((hole_start + hole_end) * 0.5) + Vector3(0, y_base + door_h + 0.07, 0), _mat_wood_dark, wall_name + "_CasT")
	cas_t.rotation.y = angle_y
	if hole_start > 0.05:
		var pos1 := p1 + dir * (hole_start * 0.5) + Vector3(0, y_base + height * 0.5, 0)
		var b1 := _add_solid_box(_nav_geo_root, Vector3(hole_start, height, thick), pos1, _wall_mat_for(mat, hole_start, false), wall_name + "_A", true)
		b1.rotation.y = angle_y
	if length - hole_end > 0.05:
		var seg2 := length - hole_end
		var pos2 := p1 + dir * (hole_end + seg2 * 0.5) + Vector3(0, y_base + height * 0.5, 0)
		var b2 := _add_solid_box(_nav_geo_root, Vector3(seg2, height, thick), pos2, _wall_mat_for(mat, seg2, false), wall_name + "_B", true)
		b2.rotation.y = angle_y
	var header_h := height - door_h
	if header_h > 0.05:
		var posh := p1 + dir * ((hole_start + hole_end) * 0.5) + Vector3(0, y_base + door_h + header_h * 0.5, 0)
		var bh := _add_solid_box(_nav_geo_root, Vector3(hole_end - hole_start, header_h, thick), posh, _wall_mat_for(mat, hole_end - hole_start, true), wall_name + "_Top", true)
		bh.rotation.y = angle_y

func _add_open_guardrail(p1: Vector3, p2: Vector3, y_base: float, node_name: String) -> void:
	## Open post-and-rail barrier WITH nav_source=true collider so Host NEVER walks into or clips over railings!
	var diff := p2 - p1
	var length := diff.length()
	if length < 0.1:
		return
	var mid := (p1 + p2) * 0.5
	var angle_y := atan2(-diff.z, diff.x)
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(mid.x, y_base + 0.5, mid.z)
	body.rotation.y = angle_y
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("nav_source")
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(length, 1.05, 0.16)
	col.shape = sh
	body.add_child(col)
	_nav_geo_root.add_child(body)

	# Visual slim open rails & posts (so sightlines stay clear up & down stairs!)
	var rail_top := PlaceholderModels.add_box(_decor_root, Vector3(length, 0.08, 0.09), Vector3(mid.x, y_base + 0.94, mid.z), _mat_wood_mid, node_name + "_Top")
	rail_top.rotation.y = angle_y
	var rail_mid := PlaceholderModels.add_box(_decor_root, Vector3(length, 0.06, 0.07), Vector3(mid.x, y_base + 0.50, mid.z), _mat_wood_dark, node_name + "_Mid")
	rail_mid.rotation.y = angle_y
	var posts := maxi(2, int(round(length / 0.85)) + 1)
	for i in range(posts):
		var t := float(i) / float(posts - 1)
		var pp := p1.lerp(p2, t)
		PlaceholderModels.add_box(_decor_root, Vector3(0.08, 0.98, 0.08), Vector3(pp.x, y_base + 0.49, pp.z), _mat_wood_dark, "%s_P%d" % [node_name, i])

func _build_stair_flight(x_center: float, z_bot: float, y_bot: float, z_top: float, y_top: float, width: float, stair_name: String) -> void:
	## Wide, smooth collision ramp topped with flush non-colliding textured treads (zero snagging!).
	var run := z_bot - z_top
	var rise := y_top - y_bot
	var length := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var thick := 0.20
	var ramp := StaticBody3D.new()
	ramp.name = stair_name
	ramp.add_to_group("nav_source")
	ramp.collision_layer = 1
	ramp.position = Vector3(
		x_center,
		(y_bot + y_top) * 0.5 - cos(angle) * (thick * 0.5),
		(z_bot + z_top) * 0.5 - sin(angle) * (thick * 0.5)
	)
	ramp.rotation.x = angle
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, thick, length + 0.16)
	col.shape = shape
	ramp.add_child(col)
	PlaceholderModels.add_box(ramp, Vector3(width, thick, length + 0.16), Vector3.ZERO, _mat_wood_dark, "RampMesh")
	_nav_geo_root.add_child(ramp)

	var steps := 14
	for i in range(steps):
		var t := (float(i) + 0.5) / steps
		var sz := lerpf(z_bot, z_top, t)
		var sy := lerpf(y_bot, y_top, t)
		PlaceholderModels.add_box(_decor_root, Vector3(width - 0.04, 0.09, (run / steps) + 0.05), Vector3(x_center, sy - 0.08, sz), _mat_wood_mid, "%s_T%d" % [stair_name, i])

func _build_ground_and_yard() -> void:
	# Exterior grass ground split around mansion footprint so basement stays unobstructed below Y=0!
	_add_slab_rect(-42.0, 42.0, 12.0, 46.0, -0.02, _mat_floor_ext, "GroundSouth")
	_add_slab_rect(-42.0, -11.0, -32.0, 12.0, -0.02, _mat_floor_ext, "GroundWest")
	_add_slab_rect(11.0, 42.0, -32.0, 12.0, -0.02, _mat_floor_ext, "GroundEast")
	_add_slab_rect(-11.0, 11.0, -32.0, -12.0, -0.02, _mat_floor_ext, "GroundNorth")

	# Asphalt road backing + Kenney City Builder Road & Buildings (Z = +24.5)
	var mat_road := _make_textured_mat("res://assets/textures/road_asphalt.jpg", Color(0.55, 0.56, 0.58), 0.28, 0.96)
	PlaceholderModels.add_box(_decor_root, Vector3(72.0, 0.04, 8.2), Vector3(0, 0.005, 24.5), mat_road, "RoadBase")
	var road_xs := [-28.0, -20.0, -12.0, -4.0, 4.0, 12.0, 20.0, 28.0]
	for i in range(road_xs.size()):
		var rx: float = road_xs[i]
		var model_path := "res://assets/models/city/road-straight-lightposts.glb" if (i % 2 == 1) else "res://assets/models/city/road-straight.glb"
		if int(rx) == -20 or int(rx) == 20:
			model_path = "res://assets/models/city/road-intersection.glb"
		_spawn_gltf(model_path, Vector3(rx, 0.02, 24.5), Vector3(0, 90, 0), Vector3(8.0, 8.0, 8.0), "Road_%d" % i)
		_spawn_gltf("res://assets/models/city/pavement.glb", Vector3(rx, 0.02, 19.5), Vector3.ZERO, Vector3(8.0, 1.4, 2.2), "SidewalkN_%d" % i)
		_spawn_gltf("res://assets/models/city/pavement.glb", Vector3(rx, 0.02, 29.5), Vector3.ZERO, Vector3(8.0, 1.4, 2.2), "SidewalkS_%d" % i)

	# Neighboring Buildings & Houses across the road & flanking the mansion
	_spawn_gltf("res://assets/models/city/building-small-a.glb", Vector3(-18.0, 0.0, 35.5), Vector3(0, 180, 0), Vector3(8.5, 8.5, 8.5), "BldgAcrossA")
	_spawn_gltf("res://assets/models/city/building-small-b.glb", Vector3(-6.0, 0.0, 36.0), Vector3(0, 180, 0), Vector3(8.8, 8.8, 8.8), "BldgAcrossB")
	_spawn_gltf("res://assets/models/city/building-small-c.glb", Vector3(6.0, 0.0, 36.0), Vector3(0, 180, 0), Vector3(8.8, 8.8, 8.8), "BldgAcrossC")
	_spawn_gltf("res://assets/models/city/building-small-d.glb", Vector3(18.0, 0.0, 35.5), Vector3(0, 180, 0), Vector3(8.5, 8.5, 8.5), "BldgAcrossD")
	_spawn_gltf("res://assets/models/city/building-garage.glb", Vector3(-19.5, 0.0, 12.0), Vector3(0, 90, 0), Vector3(7.5, 7.5, 7.5), "SideGarageW")
	_spawn_gltf("res://assets/models/homely_house/house.gltf", Vector3(20.5, 0.0, 4.0), Vector3(0, -90, 0), Vector3(1.5, 1.5, 1.5), "NeighborHouseE")
	_spawn_gltf("res://assets/models/homely_house/house.gltf", Vector3(-20.8, 0.0, -5.0), Vector3(0, 90, 0), Vector3(1.45, 1.45, 1.45), "NeighborHouseW")

	# Cobblestone walkway, porch, bench, mailbox, trees, bushes
	for cz in [13.8, 15.8, 17.6]:
		_spawn_gltf("res://assets/models/homely_house/cobblestones.gltf", Vector3(0.0, -0.05, cz), Vector3.ZERO, Vector3(1.3, 0.9, 1.15), "Cobble_%d" % int(cz))
	_spawn_gltf("res://assets/models/homely_house/doormat.gltf", Vector3(0.0, 0.02, 12.9), Vector3.ZERO, Vector3(1.3, 1.0, 1.15), "Doormat")
	_spawn_gltf("res://assets/models/homely_house/bench_A.gltf", Vector3(-4.8, 0.0, 14.6), Vector3.ZERO, Vector3(0.75, 0.75, 0.75), "YardBench")
	_spawn_gltf("res://assets/models/homely_house/mailbox.gltf", Vector3(2.3, 0.0, 19.1), Vector3(0, 180, 0), Vector3(0.72, 0.72, 0.72), "Mailbox")
	_spawn_gltf("res://assets/models/homely_house/tree_large.gltf", Vector3(-8.8, 0.0, 15.2), Vector3(0, 20, 0), Vector3.ONE * 1.35, "YardTreeL")
	_spawn_gltf("res://assets/models/homely_house/tree_large.gltf", Vector3(9.0, 0.0, 15.2), Vector3(0, -45, 0), Vector3.ONE * 1.30, "YardTreeR")
	_spawn_gltf("res://assets/models/homely_house/tree.gltf", Vector3(-14.0, 0.0, 17.2), Vector3(0, 15, 0), Vector3.ONE * 1.35, "StreetTreeW")
	_spawn_gltf("res://assets/models/homely_house/tree.gltf", Vector3(14.0, 0.0, 17.2), Vector3(0, -25, 0), Vector3.ONE * 1.30, "StreetTreeE")
	_spawn_gltf("res://assets/models/homely_house/foliage_A.gltf", Vector3(-3.2, 0.0, 17.5), Vector3.ZERO, Vector3.ONE * 1.4, "Bush1")
	_spawn_gltf("res://assets/models/homely_house/foliage_B.gltf", Vector3(3.3, 0.0, 17.5), Vector3.ZERO, Vector3.ONE * 1.4, "Bush2")
	_spawn_gltf("res://assets/models/city/grass-trees-tall.glb", Vector3(-26.0, 0.0, 14.0), Vector3.ZERO, Vector3(6.5, 6.5, 6.5), "FarTreesW")
	_spawn_gltf("res://assets/models/city/grass-trees-tall.glb", Vector3(26.0, 0.0, 14.0), Vector3.ZERO, Vector3(6.5, 6.5, 6.5), "FarTreesE")

	# Hermetically sealed yard perimeter — ONLY opening to the street is the chained Yard Gate!
	_add_wall_segment(-12.5, 11.85, -12.5, 18.65, 0.0, 2.5, 0.28, _mat_wall_ext, "FenceW")
	_add_wall_segment(12.5, 11.85, 12.5, 18.65, 0.0, 2.5, 0.28, _mat_wall_ext, "FenceE")
	# Seal both 1.5m side gaps between the mansion corners (±11.0) and side fences (±12.5)!
	_add_wall_segment(-12.64, 12.0, -10.85, 12.0, 0.0, 2.5, 0.34, _mat_wall_ext, "FenceSealW")
	_add_wall_segment(10.85, 12.0, 12.64, 12.0, 0.0, 2.5, 0.34, _mat_wall_ext, "FenceSealE")
	_add_wall_segment(-12.64, 18.5, 12.64, 18.5, 0.0, 2.5, 0.28, _mat_wall_ext, "FenceS", 12.64, 2.05, 2.22)
	# Invisible upper-bound barrier sealing all perimeter walls & corners up to Y=4.5
	_add_col_only(Vector3(0.35, 4.5, 7.2), Vector3(-12.5, 2.25, 15.25), "FenceSealColW")
	_add_col_only(Vector3(0.35, 4.5, 7.2), Vector3(12.5, 2.25, 15.25), "FenceSealColE")
	_add_col_only(Vector3(2.2, 4.5, 0.4), Vector3(-11.75, 2.25, 12.0), "FenceGapColW")
	_add_col_only(Vector3(2.2, 4.5, 0.4), Vector3(11.75, 2.25, 12.0), "FenceGapColE")
	_add_col_only(Vector3(11.6, 4.5, 0.35), Vector3(-6.85, 2.25, 18.5), "FenceFrontColW")
	_add_col_only(Vector3(11.6, 4.5, 0.35), Vector3(6.85, 2.25, 18.5), "FenceFrontColE")
	for fx in [-10.8, -8.4, -6.0, -3.6, -2.0, 2.0, 3.6, 6.0, 8.4, 10.8]:
		if absf(fx) >= 2.2:
			_spawn_gltf("res://assets/models/homely_house/fence_straight_long.gltf", Vector3(fx, 0.0, 18.72), Vector3.ZERO, Vector3(0.96, 1.35, 1.0), "DecFence_%d" % int(fx))
	_spawn_gltf("res://assets/models/polyfork/barbed_fence.glb", Vector3(-12.5, 1.9, 15.2), Vector3(0, 90, 0), Vector3(1.5, 0.65, 0.65), "BarbedW")
	_spawn_gltf("res://assets/models/polyfork/barbed_fence.glb", Vector3(12.5, 1.9, 15.2), Vector3(0, 90, 0), Vector3(1.5, 0.65, 0.65), "BarbedE")
	_spawn_gltf("res://assets/models/polyfork/police_barricade.glb", Vector3(-15.5, 0.02, 24.5), Vector3(0, 90, 0), Vector3(1.5, 1.0, 1.0), "BarricadeW")
	_spawn_gltf("res://assets/models/polyfork/police_barricade.glb", Vector3(15.5, 0.02, 24.5), Vector3(0, 90, 0), Vector3(1.5, 1.0, 1.0), "BarricadeE")

func _build_basement() -> void:
	# Level -1 (Y = -3.0): X=[-11..11], Z=[-12..0] — Wine Cellar, Tunnel/Cell, Boiler/Breaker (Stone floor!)
	_add_slab_rect(-11.0, 11.0, -12.0, 0.0, BASE_Y, _mat_floor_stone, "BaseFloor")
	_add_wall_segment(-11.0, -12.0, 11.0, -12.0, BASE_Y, WALL_H, EXT_T, _mat_wall_cell, "BaseN")
	_add_wall_segment(-11.0, 0.0, 11.0, 0.0, BASE_Y, WALL_H, EXT_T, _mat_wall_cell, "BaseS")
	_add_wall_segment(-11.0, -12.0, -11.0, 0.0, BASE_Y, WALL_H, EXT_T, _mat_wall_cell, "BaseW")
	_add_wall_segment(11.0, -12.0, 11.0, 0.0, BASE_Y, WALL_H, EXT_T, _mat_wall_cell, "BaseE")
	# Interior partitions creating looping basement corridors (Wine Cellar <-> Tunnel <-> Boiler)
	_add_wall_segment(-3.0, -12.0, -3.0, 0.0, BASE_Y, WALL_H, INT_T, _mat_wall_cell, "BaseDivW1", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(-3.0, -6.0, -3.0, 0.0, BASE_Y, WALL_H, INT_T, _mat_wall_cell, "BaseDivW2", 3.0, DOOR_W, DOOR_H)
	_add_wall_segment(3.0, -12.0, 3.0, 0.0, BASE_Y, WALL_H, INT_T, _mat_wall_cell, "BaseDivE", 9.0, DOOR_W, DOOR_H)
	_add_wall_segment(3.0, -6.0, 3.0, 0.0, BASE_Y, WALL_H, INT_T, _mat_wall_cell, "BaseDivE2", 3.0, DOOR_W, DOOR_H)

func _build_ground_floor() -> void:
	# Floor 0 slab with wide, wall-cleared Basement stairwell cutout: X=[5.2..7.2], Z=[-9.8..-4.8]
	_add_slab_with_hole(-11.0, 11.0, -12.0, 12.0, 5.2, 7.2, -9.8, -4.8, 0.0, _mat_floor_wood, "Floor1")
	# Visual tile & carpet overlays for distinct room identity
	PlaceholderModels.add_box(_decor_root, Vector3(6.8, 0.02, 13.8), Vector3(7.5, 0.006, 5.0), _slab_mat_for(_mat_floor_tile, 6.8, 13.8), "KitchenTileOverlay")
	# Non-tiling woven Persian crimson/gold rugs (Ref #2 & #5!)
	_add_persian_rug(Vector3(-7.6, 0.014, 7.8), Vector2(5.2, 5.4), "LivingRug")
	_add_persian_rug(Vector3(-0.6, 0.014, 8.2), Vector2(3.2, 5.8), "FoyerRunner")
	PlaceholderModels.add_box(_decor_root, Vector3(4.6, 0.015, 3.0), Vector3(0.0, 0.008, 13.8), _slab_mat_for(_mat_floor_stone, 4.6, 3.0), "PorchStone")
	# Exterior walls (Y = 0..2.8)
	_add_wall_segment(-11.0, -12.0, 11.0, -12.0, 0.0, WALL_H, EXT_T, _mat_wall_ext, "ExtN_G")
	_add_wall_segment(-11.0, -12.0, -11.0, 12.0, 0.0, WALL_H, EXT_T, _mat_wall_ext, "ExtW_G")
	_add_wall_segment(11.0, -12.0, 11.0, 12.0, 0.0, WALL_H, EXT_T, _mat_wall_ext, "ExtE_G")
	_add_wall_segment(-11.0, 12.0, 11.0, 12.0, 0.0, WALL_H, EXT_T, _mat_wall_ext, "ExtS_G", 11.0, 1.85, 2.2)

	# Spine West (X = -4.0): Library (-8), Dining (-0.5), Living (+7.5)
	_add_wall_segment(-4.0, -12.0, -4.0, -4.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_SpW1", 4.0, DOOR_W, DOOR_H)
	_add_wall_segment(-4.0, -4.0, -4.0, 3.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_SpW2", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(-4.0, 3.0, -4.0, 12.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_SpW3", 4.5, DOOR_W, DOOR_H)

	# Spine East (X = +4.0): Back Hall (-5.0), Bathroom (+0.5), Kitchen (+7.5)
	_add_wall_segment(4.0, -12.0, 4.0, -2.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_SpE1", 7.0, DOOR_W, DOOR_H)
	_add_wall_segment(4.0, -2.0, 4.0, 3.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_SpE2", 2.5, DOOR_W, DOOR_H)
	_add_wall_segment(4.0, 3.0, 4.0, 12.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_SpE3", 4.5, DOOR_W, DOOR_H)

	# West Wing cross-walls (loop: Living <-> Dining <-> Library!)
	_add_wall_segment(-11.0, 3.0, -4.0, 3.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_LivDin", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(-11.0, -4.0, -4.0, -4.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_DinLib", 3.5, DOOR_W, DOOR_H)
	# East Wing cross-walls (loop: Kitchen <-> Bath <-> Utility!)
	_add_wall_segment(4.0, 3.0, 11.0, 3.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_KitBath", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(4.0, -2.0, 11.0, -2.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_BathUtil", 4.2, DOOR_W, DOOR_H)
	# Center dividers (west of Main Stair X=[1.4..3.4])
	_add_wall_segment(-4.0, 4.0, 4.0, 4.0, 0.0, WALL_H, INT_T, _mat_wall_int, "G_FoyHall", 2.6, 2.2, DOOR_H)
	_add_wall_segment(-4.0, -4.0, 4.0, -4.0, 0.0, WALL_H, INT_T, _mat_wall_cell, "G_HoldWall", 2.6, DOOR_W, DOOR_H)

	# Open post-and-rail guardrails WITH nav_source=true (keep South entry Z=-4.8 open!)
	_add_open_guardrail(Vector3(5.12, 0.0, -9.8), Vector3(5.12, 0.0, -4.8), 0.0, "BRailW")
	_add_open_guardrail(Vector3(7.28, 0.0, -9.8), Vector3(7.28, 0.0, -4.8), 0.0, "BRailE")
	_add_open_guardrail(Vector3(5.12, 0.0, -9.88), Vector3(7.28, 0.0, -9.88), 0.0, "BRailN")

	# Porch roof, pillars & boarded windows
	PlaceholderModels.add_box(_decor_root, Vector3(5.4, 0.18, 2.8), Vector3(0, 2.72, 13.3), _mat_wall_ext, "PorchRoof")
	for px in [-2.3, 2.3]:
		PlaceholderModels.add_box(_decor_root, Vector3(0.24, 2.7, 0.24), Vector3(px, 1.35, 14.4), _mat_wood_dark, "PorchPost")
	for wx in [-7.6, 7.6]:
		PlaceholderModels.add_box(_decor_root, Vector3(1.8, 1.3, 0.14), Vector3(wx, 1.5, 12.16), PlaceholderModels.make_mat(Color(0.08, 0.09, 0.12)), "WinGlass")
		PlaceholderModels.add_box(_decor_root, Vector3(2.0, 0.16, 0.08), Vector3(wx, 1.72, 12.25), _mat_wood_mid, "WinB1")
		PlaceholderModels.add_box(_decor_root, Vector3(2.0, 0.16, 0.08), Vector3(wx, 1.30, 12.25), _mat_wood_mid, "WinB2")

func _build_upper_floor() -> void:
	# Floor 1 slab with wide, wall-cleared Main Stairwell cutout: X=[0.8..2.8], Z=[-2.6..2.2] (carpeted!)
	_add_slab_with_hole(-11.0, 11.0, -12.0, 12.0, 0.8, 2.8, -2.6, 2.2, FLOOR2_Y, _mat_floor_carpet, "Floor2")
	# Exterior walls (Y = 3.0..5.8)
	_add_wall_segment(-11.0, -12.0, 11.0, -12.0, FLOOR2_Y, WALL_H, EXT_T, _mat_wall_ext, "ExtN_U")
	_add_wall_segment(-11.0, -12.0, -11.0, 12.0, FLOOR2_Y, WALL_H, EXT_T, _mat_wall_ext, "ExtW_U")
	_add_wall_segment(11.0, -12.0, 11.0, 12.0, FLOOR2_Y, WALL_H, EXT_T, _mat_wall_ext, "ExtE_U")
	_add_wall_segment(-11.0, 12.0, 11.0, 12.0, FLOOR2_Y, WALL_H, EXT_T, _mat_wall_ext, "ExtS_U")

	# Spine West (X = -4.0) — Vintage Wallpaper walls!
	_add_wall_segment(-4.0, -12.0, -4.0, -3.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_SpW1", 4.5, DOOR_W, DOOR_H)
	_add_wall_segment(-4.0, -3.0, -4.0, 3.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_SpW2", 3.0, DOOR_W, DOOR_H)
	_add_wall_segment(-4.0, 3.0, -4.0, 12.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_SpW3", 4.5, DOOR_W, DOOR_H)
	# Spine East (X = +4.0)
	_add_wall_segment(4.0, -12.0, 4.0, -4.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_SpE1", 4.0, DOOR_W, DOOR_H)
	_add_wall_segment(4.0, -4.0, 4.0, 3.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_SpE2", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(4.0, 3.0, 4.0, 12.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_SpE3", 4.5, DOOR_W, DOOR_H)
	# Wing cross-walls (full upstairs loops!)
	_add_wall_segment(-11.0, -3.0, -4.0, -3.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_MastGal", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(-11.0, 3.0, -4.0, 3.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_GalStud", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(4.0, -4.0, 11.0, -4.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_KidArch", 3.5, DOOR_W, DOOR_H)
	_add_wall_segment(4.0, 3.0, 11.0, 3.0, FLOOR2_Y, WALL_H, INT_T, _mat_wall_paper, "U_ArchGuest", 3.5, DOOR_W, DOOR_H)

	# Open post-and-rail guardrails WITH nav_source=true (keep North landing Z=-2.6 open!)
	_add_open_guardrail(Vector3(0.72, 0.0, -2.6), Vector3(0.72, 0.0, 2.2), FLOOR2_Y, "MRailW")
	_add_open_guardrail(Vector3(2.88, 0.0, -2.6), Vector3(2.88, 0.0, 2.2), FLOOR2_Y, "MRailE")
	_add_open_guardrail(Vector3(0.72, 0.0, 2.28), Vector3(2.88, 0.0, 2.28), FLOOR2_Y, "MRailS")

func _build_attic_floor() -> void:
	# Level 2 Attic Loft (Y = 6.0): Timber paneling! Mirror-symmetric stairwell hole: X=[-2.8..-0.8], Z=[-2.6..2.2]
	_add_slab_with_hole(-8.5, 8.5, -9.5, 5.5, -2.8, -0.8, -2.6, 2.2, ATTIC_Y, _mat_wall_panel, "Attic")
	# Watertight Upper Floor ceiling rim covering outer walls [-11.2..11.2, -12.2..12.2] so zero sky leaks!
	_add_slab_rect(-11.2, -8.5, -12.2, 12.2, ATTIC_Y, _mat_wall_panel, "UpperCeilW", false)
	_add_slab_rect(8.5, 11.2, -12.2, 12.2, ATTIC_Y, _mat_wall_panel, "UpperCeilE", false)
	_add_slab_rect(-8.5, 8.5, -12.2, -9.5, ATTIC_Y, _mat_wall_panel, "UpperCeilN", false)
	_add_slab_rect(-8.5, 8.5, 5.5, 12.2, ATTIC_Y, _mat_wall_panel, "UpperCeilS", false)
	# Upper Floor ceiling outer cap / Attic walls + Roof
	_add_solid_box(_decor_root, Vector3(22.8, 0.25, 24.8), Vector3(0.0, ATTIC_Y + WALL_H + 0.125, 0.0), _mat_wall_ext, "MansionRoof", false)
	_add_wall_segment(-8.5, -9.5, 8.5, -9.5, ATTIC_Y, WALL_H, EXT_T, _mat_wall_panel, "AttN")
	_add_wall_segment(-8.5, 5.5, 8.5, 5.5, ATTIC_Y, WALL_H, EXT_T, _mat_wall_panel, "AttS")
	_add_wall_segment(-8.5, -9.5, -8.5, 5.5, ATTIC_Y, WALL_H, EXT_T, _mat_wall_panel, "AttW")
	_add_wall_segment(8.5, -9.5, 8.5, 5.5, ATTIC_Y, WALL_H, EXT_T, _mat_wall_panel, "AttE")
	# Hidden Loft Vault divider pushed north to Z=-4.9 for a huge 2.3m Attic stair landing! Doorway centered straight ahead at X=-1.8!
	_add_wall_segment(-8.5, -4.9, 8.5, -4.9, ATTIC_Y, WALL_H, INT_T, _mat_wall_panel, "AttDiv", 6.7, 2.0, DOOR_H)
	# Open post-and-rail guardrails WITH nav_source=true (keep North landing Z=-2.6 open!)
	_add_open_guardrail(Vector3(-2.96, 0.0, -2.6), Vector3(-2.96, 0.0, 2.2), ATTIC_Y, "ARailW")
	_add_open_guardrail(Vector3(-0.64, 0.0, -2.6), Vector3(-0.64, 0.0, 2.2), ATTIC_Y, "ARailE")
	_add_open_guardrail(Vector3(-2.96, 0.0, 2.28), Vector3(-0.64, 0.0, 2.28), ATTIC_Y, "ARailS")

func _build_all_stairs() -> void:
	# 1. Basement (-3.0) -> Ground (0.0): X=6.2, Z=-9.8 (bottom, 2.2m clear of north wall!) -> Z=-4.8 (top)
	var run := 5.0
	var rise := 3.0
	var length := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var thick := 0.20
	var bramp := StaticBody3D.new()
	bramp.name = "StairBasement"
	bramp.add_to_group("nav_source")
	bramp.collision_layer = 1
	bramp.position = Vector3(6.2, -rise * 0.5 - cos(angle) * (thick * 0.5), -7.3 + sin(angle) * (thick * 0.5))
	bramp.rotation.x = -angle # local +Z rises UP toward Ground Floor at Z=-4.8!
	var bcol := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(1.86, thick, length + 0.16)
	bcol.shape = bsh
	bramp.add_child(bcol)
	PlaceholderModels.add_box(bramp, Vector3(1.86, thick, length + 0.16), Vector3.ZERO, _mat_floor_stone, "BRampMesh")
	_nav_geo_root.add_child(bramp)
	for i in range(14):
		var t := (float(i) + 0.5) / 14.0
		PlaceholderModels.add_box(_decor_root, Vector3(1.82, 0.09, 0.40), Vector3(6.2, lerpf(-3.0, 0.0, t) - 0.08, lerpf(-9.8, -4.8, t)), _mat_floor_conc, "BStep%d" % i)

	# 2. Ground (0.0) -> Upper Floor (3.0): X=1.8, Z=+2.2 -> Z=-2.6 (wide open landings & clear of walls!)
	_build_stair_flight(1.8, 2.2, 0.0, -2.6, FLOOR2_Y, 1.86, "StairMain")

	# 3. Upper Floor (3.0) -> Attic Loft (6.0): X=-1.8, Z=+2.2 -> Z=-2.6 (mirror-symmetric, 1.6m bridge!)
	_build_stair_flight(-1.8, 2.2, FLOOR2_Y, -2.6, ATTIC_Y, 1.86, "StairAttic")

func _spawn_door(pos: Vector3, yaw_deg: float, kind: DoorInteractable.DoorKind, width: float = DOOR_W, open_angle: float = 95.0, starts_open: bool = false) -> DoorInteractable:
	var d := DoorInteractable.new()
	d.setup_door(kind, width, DOOR_H, open_angle)
	d.starts_open = starts_open
	d.position = pos
	d.rotation_degrees.y = yaw_deg
	_interact_root.add_child(d)
	return d

func _build_doors() -> void:
	# Main 3-Lock Front Exit Door & Exterior Chained Yard Gate
	_spawn_door(Vector3(0.0, 0.0, 12.0), 0.0, DoorInteractable.DoorKind.FRONT_EXIT, 1.85, 95.0, false)
	_spawn_door(Vector3(0.0, 0.0, 18.5), 0.0, DoorInteractable.DoorKind.YARD_GATE, 2.05, 98.0, false)
	# Holding Cell Barred Door (Ground Back Hall)
	_spawn_door(Vector3(-1.4, 0.0, -4.0), 0.0, DoorInteractable.DoorKind.HOLDING_CELL, DOOR_W, 95.0, false)
	# Ground Floor doors
	_spawn_door(Vector3(-4.0, 0.0, -8.0), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, false)
	_spawn_door(Vector3(-4.0, 0.0, -0.5), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, true)
	_spawn_door(Vector3(-4.0, 0.0, 7.5), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, true)
	_spawn_door(Vector3(4.0, 0.0, 0.5), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, -90.0, false)
	_spawn_door(Vector3(4.0, 0.0, 7.5), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, -90.0, true)
	_spawn_door(Vector3(-7.5, 0.0, 3.0), 0.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, true)
	_spawn_door(Vector3(-7.5, 0.0, -4.0), 0.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, false)
	# Basement doors
	_spawn_door(Vector3(-3.0, BASE_Y, -3.0), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, true)
	_spawn_door(Vector3(3.0, BASE_Y, -3.0), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, -90.0, false)
	# Upper Floor doors
	_spawn_door(Vector3(-4.0, FLOOR2_Y, -7.5), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, false)
	_spawn_door(Vector3(-4.0, FLOOR2_Y, 7.5), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, 90.0, true)
	_spawn_door(Vector3(4.0, FLOOR2_Y, -8.0), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, -90.0, false)
	_spawn_door(Vector3(4.0, FLOOR2_Y, 7.5), 90.0, DoorInteractable.DoorKind.INTERIOR, DOOR_W, -90.0, true)

func _spawn_hiding_spot(pos: Vector3, yaw_deg: float, style: String) -> void:
	var h := HidingSpot.new()
	h.setup_spot(style)
	h.position = pos
	h.rotation_degrees.y = yaw_deg
	_interact_root.add_child(h)

func _build_hiding_spots() -> void:
	# 8 hiding spots spanning ALL 4 levels!
	_spawn_hiding_spot(Vector3(-10.1, BASE_Y, -8.2), -90.0, "locker")       # Basement Wine Cellar
	_spawn_hiding_spot(Vector3(-10.2, 0.0, 5.2), -90.0, "wardrobe")          # Ground Living Room
	_spawn_hiding_spot(Vector3(10.2, 0.0, 9.8), 90.0, "locker")              # Ground Kitchen Pantry
	_spawn_hiding_spot(Vector3(-9.2, FLOOR2_Y, -8.2), -90.0, "bed")          # Upper Master Bed
	_spawn_hiding_spot(Vector3(-10.2, FLOOR2_Y, 9.6), -90.0, "wardrobe")     # Upper Study Wardrobe
	_spawn_hiding_spot(Vector3(9.2, FLOOR2_Y, 8.8), 90.0, "bed")             # Upper Guest Bed
	_spawn_hiding_spot(Vector3(10.2, FLOOR2_Y, -8.2), 90.0, "wardrobe")      # Upper Kid's Room
	_spawn_hiding_spot(Vector3(-7.6, ATTIC_Y, -7.2), -90.0, "wardrobe")      # Attic Loft Vault

func _build_furniture_and_props() -> void:
	# Ground Living Room
	_add_col_only(Vector3(2.0, 0.92, 1.0), Vector3(-7.8, 0.46, 9.8), "SofaCol")
	_spawn_gltf("res://assets/models/polyfork/sofa.glb", Vector3(-7.8, 0.0, 9.8), Vector3(0, 180, 0), Vector3.ONE, "Sofa")
	_add_col_only(Vector3(1.2, 0.40, 0.6), Vector3(-7.8, 0.20, 7.6), "CoffeeTableCol")
	_spawn_gltf("res://assets/models/polyfork/coffee_table.glb", Vector3(-7.8, 0.0, 7.6), Vector3.ZERO, Vector3.ONE, "CoffeeTable")
	_add_col_only(Vector3(0.88, 0.90, 0.80), Vector3(-5.8, 0.45, 9.8), "ArmchairCol")
	_spawn_gltf("res://assets/models/polyfork/armchair.glb", Vector3(-5.8, 0.0, 9.8), Vector3(0, -145, 0), Vector3.ONE, "Armchair")
	_add_col_only(Vector3(1.58, 1.68, 0.44), Vector3(-8.5, 0.84, 3.6), "BookshelfCol")
	_spawn_gltf("res://assets/models/polyfork/bookshelf.glb", Vector3(-8.5, 0.0, 3.6), Vector3.ZERO, Vector3(3.6, 4.2, 2.2), "BookshelfLiv")
	# Dining Hall (Lunch Trap!)
	_add_col_only(Vector3(2.1, 0.75, 1.05), Vector3(-7.6, 0.375, -0.5), "DiningTableCol")
	_spawn_gltf("res://assets/models/polyfork/dining_table.glb", Vector3(-7.6, 0.0, -0.5), Vector3.ZERO, Vector3(1.15, 1.0, 1.15), "DiningTable")
	for cx in [-8.2, -7.0]:
		for cz in [-1.35, 0.35]:
			_spawn_gltf("res://assets/models/polyfork/dining_chair.glb", Vector3(cx, 0.0, cz), Vector3(0, (0.0 if cz < -0.5 else 180.0), 0), Vector3.ONE, "Chair")
	_spawn_gltf("res://assets/models/props/candle.gltf", Vector3(-7.0, 0.75, -0.5), Vector3.ZERO, Vector3.ONE * 0.95, "CandleDin")
	# Library
	_add_col_only(Vector3(1.58, 1.68, 0.44), Vector3(-8.8, 0.84, -11.3), "LibShelfCol")
	_spawn_gltf("res://assets/models/polyfork/bookshelf.glb", Vector3(-8.8, 0.0, -11.3), Vector3.ZERO, Vector3(3.6, 4.2, 2.2), "LibShelf")
	_add_col_only(Vector3(1.4, 0.75, 0.70), Vector3(-6.2, 0.375, -8.2), "LibDeskCol")
	_spawn_gltf("res://assets/models/polyfork/office_desk.glb", Vector3(-6.2, 0.0, -8.2), Vector3.ZERO, Vector3.ONE, "LibDesk")
	# Kitchen (Tiny Treats)
	_add_col_only(Vector3(0.85, 0.88, 3.6), Vector3(10.2, 0.44, 6.2), "KitCounterCol")
	_spawn_gltf("res://assets/models/kitchen/countertop_straight_A.gltf", Vector3(10.2, 0.0, 7.4), Vector3(0, -90, 0), Vector3(0.58, 0.86, 0.54), "CounterA")
	_spawn_gltf("res://assets/models/kitchen/countertop_sink.gltf", Vector3(10.2, 0.0, 6.2), Vector3(0, -90, 0), Vector3(0.58, 0.86, 0.54), "CounterSink")
	_spawn_gltf("res://assets/models/kitchen/stove.gltf", Vector3(10.2, 0.0, 5.0), Vector3(0, -90, 0), Vector3(0.58, 0.68, 0.52), "Stove")
	_spawn_gltf("res://assets/models/kitchen/wall_cabinet_straight.gltf", Vector3(10.55, 1.85, 6.2), Vector3(0, -90, 0), Vector3(0.62, 0.62, 0.52), "WallCab1")
	_spawn_gltf("res://assets/models/kitchen/pot.gltf", Vector3(10.18, 0.88, 5.0), Vector3.ZERO, Vector3.ONE * 0.55, "Pot")
	_spawn_gltf("res://assets/models/kitchen/kettle.gltf", Vector3(10.18, 0.88, 7.65), Vector3.ZERO, Vector3.ONE * 0.55, "Kettle")
	_spawn_gltf("res://assets/models/kitchen/mug_red.gltf", Vector3(10.08, 0.88, 7.15), Vector3.ZERO, Vector3.ONE * 0.50, "Mug")
	_add_col_only(Vector3(0.95, 1.88, 0.92), Vector3(10.15, 0.94, 3.8), "FridgeCol")
	_spawn_gltf("res://assets/models/kitchen/fridge.gltf", Vector3(10.15, 0.0, 3.8), Vector3(0, -90, 0), Vector3(0.54, 0.63, 0.54), "Fridge")
	# Ground Bathroom & Back Hall
	_spawn_gltf("res://assets/models/props/cabinet_bathroom.gltf", Vector3(10.2, 0.0, 0.4), Vector3(0, -90, 0), Vector3.ONE * 0.72, "BathCab")
	_spawn_gltf("res://assets/models/props/mirror.gltf", Vector3(10.72, 1.65, 0.4), Vector3(0, -90, 0), Vector3.ONE * 0.72, "BathMirror")
	_spawn_gltf("res://assets/models/props/plant.gltf", Vector3(-9.8, 0.0, 10.8), Vector3.ZERO, Vector3.ONE * 0.9, "PlantLiv")
	_spawn_gltf("res://assets/models/props/mat.gltf", Vector3(0.0, 0.02, 8.6), Vector3.ZERO, Vector3(1.4, 0.6, 1.4), "FoyerMat")
	# Locked Wake-Up Bedroom bed (raised with open mattress collider so you can CROUCH UNDER WakeBed too!)
	_add_col_only(Vector3(1.5, 0.34, 2.05), Vector3(-1.4, 0.90, -10.35), "WakeBedCol")
	_spawn_gltf("res://assets/models/polyfork/bed.glb", Vector3(-1.4, 0.0, -10.35), Vector3(0, 180, 0), Vector3(0.95, 1.32, 0.95), "WakeBed")
	_add_col_only(Vector3(0.60, 0.60, 0.60), Vector3(-2.85, 0.30, -10.1), "WakeStandCol")
	_spawn_gltf("res://assets/models/polyfork/wooden_crate.glb", Vector3(-2.85, 0.0, -10.1), Vector3.ZERO, Vector3.ONE * 0.95, "WakeStand")
	_spawn_gltf("res://assets/models/props/candle.gltf", Vector3(-2.85, 0.58, -10.1), Vector3.ZERO, Vector3.ONE * 0.95, "WakeCandle")
	# Central Back Hall sideboard holding Evidence #2 (Old Photograph) cleanly outside bedroom!
	_add_col_only(Vector3(0.55, 0.85, 1.55), Vector3(-3.45, 0.425, -2.6), "SideboardCol")
	_spawn_gltf("res://assets/models/polyfork/sideboard.glb", Vector3(-3.45, 0.0, -2.6), Vector3(0, 90, 0), Vector3.ONE, "Sideboard")
	# Basement Props (Wine Cellar & Boiler Workbench shifted cleanly away from new Basement Stair!)
	_add_col_only(Vector3(2.0, 0.90, 0.68), Vector3(9.6, BASE_Y + 0.45, -9.6), "WorkbenchCol")
	_spawn_gltf("res://assets/models/polyfork/workbench.glb", Vector3(9.6, BASE_Y, -9.6), Vector3.ZERO, Vector3.ONE, "Workbench")
	_spawn_gltf("res://assets/models/polyfork/wrench.glb", Vector3(9.25, BASE_Y + 0.90, -9.55), Vector3(0, 28, 0), Vector3.ONE * 2.1, "BenchWrench")
	_spawn_gltf("res://assets/models/polyfork/hammer.glb", Vector3(10.02, BASE_Y + 0.90, -9.58), Vector3(90, -18, 0), Vector3.ONE * 1.35, "BenchHammer")
	_add_col_only(Vector3(0.84, 0.84, 0.84), Vector3(8.8, BASE_Y + 0.42, -3.2), "CrateBaseUtilCol")
	_spawn_gltf("res://assets/models/polyfork/wooden_crate.glb", Vector3(8.8, BASE_Y, -3.2), Vector3(0, 14, 0), Vector3.ONE * 1.4, "CrateBaseUtil")
	_add_col_only(Vector3(0.84, 0.84, 0.84), Vector3(-6.2, BASE_Y + 0.42, -8.2), "CellarCrateCol")
	_spawn_gltf("res://assets/models/polyfork/wooden_crate.glb", Vector3(-6.2, BASE_Y, -8.2), Vector3(0, -12, 0), Vector3.ONE * 1.4, "CellarCrate")
	_spawn_gltf("res://assets/models/homely_house/package.gltf", Vector3(-7.4, BASE_Y, -3.2), Vector3(0, 15, 0), Vector3.ONE * 0.95, "CellarParcel")
	# Upper Floor Rooms (Master, Study, Archive, Guest, Kid's)
	_add_col_only(Vector3(0.60, 0.60, 0.60), Vector3(-9.2, FLOOR2_Y + 0.30, -4.8), "NightstandCol")
	_spawn_gltf("res://assets/models/polyfork/wooden_crate.glb", Vector3(-9.2, FLOOR2_Y, -4.8), Vector3.ZERO, Vector3.ONE, "Nightstand")
	_add_col_only(Vector3(1.4, 0.75, 0.70), Vector3(-6.2, FLOOR2_Y + 0.375, -10.2), "MasterDeskCol")
	_spawn_gltf("res://assets/models/polyfork/office_desk.glb", Vector3(-6.2, FLOOR2_Y, -10.2), Vector3.ZERO, Vector3.ONE, "MasterDesk")
	_add_col_only(Vector3(1.4, 0.75, 0.70), Vector3(-6.5, FLOOR2_Y + 0.375, 5.2), "StudyDeskCol")
	_spawn_gltf("res://assets/models/polyfork/office_desk.glb", Vector3(-6.5, FLOOR2_Y, 5.2), Vector3.ZERO, Vector3.ONE, "StudyDesk")
	_add_col_only(Vector3(0.58, 1.16, 0.62), Vector3(-10.1, FLOOR2_Y + 0.58, 4.4), "FilingCabCol")
	_spawn_gltf("res://assets/models/polyfork/filing_cabinet.glb", Vector3(-10.1, FLOOR2_Y, 4.4), Vector3(0, 90, 0), Vector3(1.25, 1.65, 1.0), "FilingCab")
	_add_col_only(Vector3(0.84, 0.84, 0.84), Vector3(7.6, FLOOR2_Y + 0.42, -0.5), "ArchCrateCol")
	_spawn_gltf("res://assets/models/polyfork/wooden_crate.glb", Vector3(7.6, FLOOR2_Y, -0.5), Vector3(0, 10, 0), Vector3.ONE * 1.4, "ArchCrate")
	_add_col_only(Vector3(1.4, 0.75, 0.70), Vector3(8.5, FLOOR2_Y + 0.375, 5.6), "GuestDeskCol")
	_spawn_gltf("res://assets/models/polyfork/office_desk.glb", Vector3(8.5, FLOOR2_Y, 5.6), Vector3(0, 180, 0), Vector3.ONE, "GuestDesk")
	_spawn_gltf("res://assets/models/props/candle.gltf", Vector3(7.8, FLOOR2_Y + 0.02, -8.5), Vector3.ZERO, Vector3.ONE * 0.9, "KidCandle")
	# Attic Loft Vault Crates & Storytelling clues
	_add_col_only(Vector3(0.90, 0.90, 0.90), Vector3(4.5, ATTIC_Y + 0.45, -6.5), "AtticCrate1Col")
	_spawn_gltf("res://assets/models/polyfork/wooden_crate.glb", Vector3(4.5, ATTIC_Y, -6.5), Vector3(0, -18, 0), Vector3.ONE * 1.5, "AtticCrate1")
	_spawn_gltf("res://assets/models/homely_house/package.gltf", Vector3(-4.2, ATTIC_Y, -6.8), Vector3(0, 22, 0), Vector3.ONE, "AtticParcel")
	_spawn_gltf("res://assets/models/homely_house/letter.gltf", Vector3(-4.2, ATTIC_Y + 0.52, -6.8), Vector3(-90, 15, 0), Vector3.ONE * 0.72, "AtticLetterProp")
	_spawn_gltf("res://assets/models/props/candle.gltf", Vector3(0.8, ATTIC_Y + 0.02, -6.8), Vector3.ZERO, Vector3.ONE * 0.9, "AtticCandle")

func _spawn_pickup(item_id: String, pos: Vector3, pickup_id: String = "") -> void:
	if not pickup_id.is_empty() and GameManager.is_pickup_collected(pickup_id):
		return
	var p := ItemPickup.new()
	p.setup_item(item_id, pickup_id)
	p.position = pos
	_interact_root.add_child(p)

func _add_persian_rug(pos: Vector3, sz: Vector2, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var pm := PlaneMesh.new()
	pm.size = sz
	mi.mesh = pm
	mi.material_override = _mat_rug_persian
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_decor_root.add_child(mi)

func _add_candle_flame(pos: Vector3, node_name: String) -> void:
	var mat_f := PlaceholderModels.make_mat(Color(1.0, 0.78, 0.34), 0.1, Color(1.0, 0.70, 0.25), 3.4, true)
	var fl := PlaceholderModels.add_cyl(_decor_root, 0.022, 0.085, pos + Vector3(0, 0.28, 0), mat_f, node_name, 5)
	_candle_flames.append(fl)

func _build_horror_atmosphere_details() -> void:
	## Reference-style mansion storytelling props: REAL vintage paintings, glowing flickering candles,
	## warm wall sconces, and dark ceiling fans (shadowless & ultra-lightweight for mobile!).
	var art_paths := [
		"res://assets/textures/art/art_portrait.png",
		"res://assets/textures/art/art_mansion.png",
		"res://assets/textures/art/art_botanical.png",
		"res://assets/textures/art/art_witness.png",
	]
	var art_mats: Array[StandardMaterial3D] = []
	for ap in art_paths:
		var m := StandardMaterial3D.new()
		m.roughness = 0.85
		if ResourceLoader.exists(ap):
			m.albedo_texture = load(ap)
		else:
			m.albedo_color = Color(0.18, 0.15, 0.14)
		art_mats.append(m)

	var paintings := [
		[Vector3(-3.82, 1.55, 10.1), Vector3(0, 90, 0), 0.78],   # Foyer West
		[Vector3(-3.82, 1.55, -2.5), Vector3(0, 90, 0), 0.82],   # Back Hall
		[Vector3(-10.75, 1.60, 7.6), Vector3(0, 90, 0), 0.92],   # Living Room
		[Vector3(-10.75, 1.60, -0.5), Vector3(0, 90, 0), 0.95],  # Dining Hall
		[Vector3(-1.4, 1.55, -11.72), Vector3(0, 0, 0), 0.88],   # Locked Bedroom
		[Vector3(-3.82, FLOOR2_Y + 1.58, -9.2), Vector3(0, 90, 0), 0.86], # Upper Hall
		[Vector3(-10.75, FLOOR2_Y + 1.58, -7.2), Vector3(0, 90, 0), 0.95], # Master Bedroom (Ref #4!)
		[Vector3(-10.75, FLOOR2_Y + 1.58, 7.5), Vector3(0, 90, 0), 0.88],  # Study
	]
	for i in range(paintings.size()):
		var pt: Array = paintings[i]
		var pos: Vector3 = pt[0]
		var rot: Vector3 = pt[1]
		var scl: float = pt[2]
		_spawn_gltf("res://assets/models/polyfork/picture_frame.glb", pos, rot, Vector3.ONE * scl, "WallArt_%d" % i)
		var c_back := PlaceholderModels.add_box(_decor_root, Vector3(0.46 * scl, 0.78 * scl, 0.045), pos + Vector3(0, 0.04, 0), art_mats[i % art_mats.size()], "ArtCanvas_%d" % i)
		c_back.rotation_degrees = rot

	# Flickering warm candle flames on every candle in the mansion!
	_add_candle_flame(Vector3(-7.0, 0.75, -0.5), "FlameDin")
	_add_candle_flame(Vector3(-2.85, 0.58, -10.1), "FlameWake")
	_add_candle_flame(Vector3(7.8, FLOOR2_Y + 0.02, -8.5), "FlameKid")
	_add_candle_flame(Vector3(0.8, ATTIC_Y + 0.02, -6.8), "FlameAttic")

	# Warm tungsten wall sconces casting moody golden pools onto sage/burgundy walls (Ref #1/#3/#5!)
	var sconce_spots := [
		[Vector3(-3.75, 1.85, 6.2), Vector3(0, 90, 0)],          # Foyer
		[Vector3(-3.75, 1.85, -1.5), Vector3(0, 90, 0)],         # Back Hall
		[Vector3(-3.75, 1.85, -9.8), Vector3(0, 90, 0)],         # Bedroom
		[Vector3(-3.75, FLOOR2_Y + 1.85, -5.2), Vector3(0, 90, 0)], # Upper Hall N
		[Vector3(-3.75, FLOOR2_Y + 1.85, 5.2), Vector3(0, 90, 0)],  # Upper Hall S
	]
	var mat_shade := PlaceholderModels.make_mat(Color(1.0, 0.78, 0.46), 0.45, Color(1.0, 0.66, 0.28), 1.45, true)
	for i in range(sconce_spots.size()):
		var sp: Array = sconce_spots[i]
		var spos: Vector3 = sp[0]
		PlaceholderModels.add_box(_decor_root, Vector3(0.10, 0.24, 0.10), spos, _mat_metal_dark, "SconceArm_%d" % i)
		PlaceholderModels.add_cyl(_decor_root, 0.09, 0.16, spos + Vector3(0.08, 0.12, 0), mat_shade, "SconceShade_%d" % i, 6)
		# Keep only 2 warm sconce lights live on Ground/Upper to keep total lights ultra-fast on mobile!
		if i == 0 or i == 3:
			var sl := OmniLight3D.new()
			sl.position = spos + Vector3(0.32, 0.06, 0)
			sl.light_color = Color(1.0, 0.72, 0.38)
			sl.light_energy = 1.35
			sl.omni_range = 7.5
			sl.shadow_enabled = false
			add_child(sl)

	# Dark vintage ceiling fan silhouettes in Living, Dining & Bedroom (Ref #2!)
	for fp in [Vector3(-7.6, 2.74, 7.6), Vector3(-7.6, 2.74, -0.5), Vector3(-1.4, 2.74, -7.8)]:
		PlaceholderModels.add_cyl(_decor_root, 0.05, 0.28, fp - Vector3(0, 0.12, 0), _mat_metal_dark, "FanRod", 6)
		PlaceholderModels.add_cyl(_decor_root, 0.18, 0.10, fp - Vector3(0, 0.28, 0), _mat_wood_dark, "FanHub", 8)
		for b in range(4):
			var blade := PlaceholderModels.add_box(_decor_root, Vector3(1.15, 0.025, 0.16), fp - Vector3(0, 0.28, 0), _mat_wood_dark, "FanBlade_%d" % b)
			blade.rotation_degrees.y = b * 90.0 + 25.0

func _build_puzzles_and_items() -> void:
	# Core Escape Tools spread across Basement, Ground & Upper Floors!
	_spawn_pickup("crowbar", Vector3(10.2, 0.88, 6.4), "tool_crowbar")                 # Kitchen counter (Ground)
	_spawn_pickup("fuse", Vector3(-7.6, 0.76, -0.5), "tool_fuse")                       # Dining Hall lunch table (Ground)
	_spawn_pickup("bolt_cutters", Vector3(8.8, BASE_Y + 0.85, -3.2), "tool_cutters")    # Boiler Room crate (Basement!)

	# 4 Case Evidence Items across the mansion!
	_spawn_pickup("ev_newspaper", Vector3(-7.8, 0.41, 7.6), "ev_newspaper")             # Living coffee table (Ground)
	_spawn_pickup("ev_photo", Vector3(-3.45, 0.86, -2.6), "ev_photo")                   # Back Hall sideboard (Ground)
	_spawn_pickup("ev_recorder", Vector3(-6.2, FLOOR2_Y + 0.76, -10.2), "ev_recorder")  # Master desk (Upper Floor)
	_spawn_pickup("ev_ledger", Vector3(-6.2, BASE_Y + 0.85, -8.2), "ev_ledger")         # Wine Cellar crate (Basement!)

	# Generous Survival Supplies across all 4 levels (incl. Attic!)
	_spawn_pickup("battery", Vector3(-5.8, 0.02, 10.6), "bat_living")
	_spawn_pickup("battery", Vector3(8.5, FLOOR2_Y + 0.76, 5.6), "bat_guest")
	_spawn_pickup("battery", Vector3(8.2, FLOOR2_Y + 0.02, -10.0), "bat_kid")
	_spawn_pickup("battery", Vector3(4.5, ATTIC_Y + 0.91, -6.5), "bat_attic")
	_spawn_pickup("bottle", Vector3(6.8, 0.02, 9.8), "bot_kitchen")
	_spawn_pickup("bottle", Vector3(9.4, 0.02, -0.6), "bot_bath")
	_spawn_pickup("bottle", Vector3(7.6, FLOOR2_Y + 0.85, -0.5), "bot_archive")
	_spawn_pickup("bottle", Vector3(-4.2, ATTIC_Y + 0.52, -6.8), "bot_attic")

	# Restore any physical items previously dropped onto the floor during a saved run!
	for di in GameManager.dropped_items:
		var dp := ItemPickup.new()
		dp.is_dropped_copy = true
		dp.setup_item(str(di.get("id", "crowbar")), "")
		dp.position = Vector3(float(di.get("x", 0.0)), float(di.get("y", 0.05)), float(di.get("z", 0.0)))
		_interact_root.add_child(dp)

	# Fuse Box in BASEMENT Boiler Room (east wall X = +10.65)
	var fb := FuseBox.new()
	fb.position = Vector3(10.65, BASE_Y + 1.0, -6.2)
	fb.rotation_degrees.y = 90.0
	fb.power_restored.connect(_turn_on_emergency_lights)
	_interact_root.add_child(fb)

	# Safe Code Note (Master Bedroom nightstand crate)
	var note := CodeNote.new()
	note.position = Vector3(-9.2, FLOOR2_Y + 0.61, -4.8)
	_interact_root.add_child(note)

	# Locked Safe (Upper Study) holding Main Door Key
	var safe := SafeBox.new()
	safe.position = Vector3(-9.8, FLOOR2_Y, 6.2)
	safe.rotation_degrees.y = -90.0
	_interact_root.add_child(safe)

func _build_lights() -> void:
	# Lean mobile light budget (6 ceiling lights instead of 10 -> big GLES3 speedup!)
	var bulb_spots := [
		Vector3(0.0, 2.55, 8.2),                # Ground Foyer
		Vector3(-7.6, 2.55, -0.5),              # Ground Dining Hall
		Vector3(7.2, 2.55, 6.2),                # Ground Kitchen
		Vector3(0.0, BASE_Y + 2.55, -6.2),      # Basement Center
		Vector3(-0.6, FLOOR2_Y + 2.55, 0.0),    # Upper Hall Center
		Vector3(0.0, ATTIC_Y + 2.55, -4.0),     # Attic Vault
	]
	for bp in bulb_spots:
		PlaceholderModels.add_cyl(_decor_root, 0.09, 0.22, bp + Vector3(0, 0.14, 0), _mat_metal_dark, "Fixture", 6)
		var b := PlaceholderModels.add_box(_decor_root, Vector3(0.16, 0.16, 0.16), bp, _mat_bulb_off, "Bulb")
		b.add_to_group("house_bulbs")
		var light := OmniLight3D.new()
		light.position = bp - Vector3(0, 0.22, 0)
		light.light_color = Color(1.0, 0.76, 0.44)
		light.light_energy = 0.42
		light.omni_range = 7.8
		light.shadow_enabled = false
		add_child(light)
		_emergency_lights.append(light)

	# Atmospheric eerie red bulbs in Holding Cell & Attic Vault
	for rp in [Vector3(-1.4, 2.2, -7.8), Vector3(0.0, ATTIC_Y + 2.2, -6.5)]:
		var rl := OmniLight3D.new()
		rl.position = rp
		rl.light_color = Color(0.95, 0.24, 0.24)
		rl.light_energy = 0.85
		rl.omni_range = 8.0
		rl.shadow_enabled = false
		add_child(rl)

	# Exterior Polyfork street lamps guiding to Phone Booth
	_spawn_gltf("res://assets/models/polyfork/street_lamp.glb", Vector3(3.0, 0.0, 19.9), Vector3.ZERO, Vector3.ONE, "StreetLampE")
	_spawn_gltf("res://assets/models/polyfork/street_lamp.glb", Vector3(-3.0, 0.0, 19.9), Vector3.ZERO, Vector3.ONE, "StreetLampW")
	var street := OmniLight3D.new()
	street.position = Vector3(3.0, 3.8, 19.9)
	street.light_color = Color(1.0, 0.80, 0.50)
	street.light_energy = 2.4
	street.omni_range = 16.0
	street.shadow_enabled = false
	add_child(street)

func _turn_on_emergency_lights() -> void:
	for light in _emergency_lights:
		light.light_energy = 1.65
	for b in get_tree().get_nodes_in_group("house_bulbs"):
		if b is MeshInstance3D:
			b.material_override = _mat_bulb_on

func _build_police_ending_zone() -> void:
	# Polyfork Phone Booth trigger on the paved sidewalk right outside Yard Gate
	var callbox := PoliceCallbox.new()
	callbox.position = Vector3(0.0, 0.0, 20.2)
	_interact_root.add_child(callbox)

	# Polyfork Police Cruiser parked cleanly on the asphalt road!
	_add_col_only(Vector3(4.8, 1.68, 1.95), Vector3(-4.8, 0.84, 23.2), "CruiserCol")
	_spawn_gltf("res://assets/models/polyfork/police_cruiser.glb", Vector3(-4.8, 0.05, 23.2), Vector3(0, 88, 0), Vector3.ONE, "PoliceCruiser")

	var blue_light := OmniLight3D.new()
	blue_light.position = Vector3(0.0, 2.6, 20.6)
	blue_light.light_color = Color(0.35, 0.68, 1.0)
	blue_light.light_energy = 1.8
	blue_light.omni_range = 12.0
	blue_light.shadow_enabled = false
	add_child(blue_light)

func _bake_navmesh() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	nav_mesh.geometry_source_group_name = &"nav_source"
	# Exact voxel multiple of cell_size=0.25 (zero quantization warning!)
	nav_mesh.agent_radius = 0.50
	nav_mesh.agent_height = 2.00
	nav_mesh.agent_max_climb = 0.50
	nav_mesh.agent_max_slope = 50.0
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25
	_nav_region.navigation_mesh = nav_mesh
	_nav_region.bake_navigation_mesh(false)

func _spawn_actors() -> void:
	_player = PlayerController.new()
	_player.name = "Player"
	_player.position = _spawn_pos
	_player.rotation_degrees.y = 180.0 # Face South toward the latched bedroom door!
	add_child(_player)

	# Restore saved position/yaw/battery when resuming via Continue Game
	if has_node("/root/SaveManager"):
		var saved_p: Dictionary = get_node("/root/SaveManager").call("consume_pending_player_state")
		if not saved_p.is_empty():
			_player.position = Vector3(float(saved_p.get("x", _spawn_pos.x)), float(saved_p.get("y", _spawn_pos.y)), float(saved_p.get("z", _spawn_pos.z)))
			_player.rotation.y = float(saved_p.get("yaw", PI))
			_player.battery = clampf(float(saved_p.get("battery", 1.0)), 0.05, 1.0)

	# 26-point Granny-style patrol spanning ALL 4 LEVELS (Basement, Ground, Upper, Attic)!
	var patrol_pts: Array[Vector3] = [
		# Upper Floor
		Vector3(-0.6, FLOOR2_Y, -6.5),
		Vector3(-7.5, FLOOR2_Y, -7.5),
		Vector3(-7.5, FLOOR2_Y, 0.0),
		Vector3(-7.5, FLOOR2_Y, 7.5),
		Vector3(-0.6, FLOOR2_Y, 7.5),
		Vector3(7.5, FLOOR2_Y, 7.5),
		Vector3(7.5, FLOOR2_Y, -0.5),
		Vector3(7.5, FLOOR2_Y, -8.0),
		# Attic Loft (landing at Z=-3.7, straight through Vault door at Z=-4.9!)
		Vector3(-1.8, ATTIC_Y, -3.7),
		Vector3(-1.8, ATTIC_Y, -6.5),
		Vector3(3.0, ATTIC_Y, -6.5),
		Vector3(3.0, ATTIC_Y, 1.5),
		Vector3(-1.8, ATTIC_Y, -3.7),
		# Back down to Ground Floor
		Vector3(1.8, 0.0, 3.0),
		Vector3(-1.4, 0.0, 8.2),
		Vector3(-7.5, 0.0, 7.5),
		Vector3(-7.5, 0.0, -0.5),
		Vector3(-7.5, 0.0, -8.0),
		Vector3(-1.4, 0.0, -7.5),
		Vector3(7.5, 0.0, 7.5),
		Vector3(7.5, 0.0, 0.5),
		Vector3(6.2, 0.0, -3.8),
		# Down into Basement!
		Vector3(6.2, BASE_Y, -10.8),
		Vector3(0.0, BASE_Y, -3.5),
		Vector3(-7.5, BASE_Y, -3.5),
		Vector3(-7.5, BASE_Y, -8.5),
		Vector3(0.0, BASE_Y, -8.5),
	]
	_captor = CaptorAI.new()
	_captor.name = "Captor"
	_captor.position = Vector3(-0.6, FLOOR2_Y + 0.05, -6.5)
	add_child(_captor)
	_captor.setup_ai(_player, patrol_pts, Vector3(-0.6, FLOOR2_Y + 0.05, -6.5))
	_captor.player_caught.connect(_on_player_caught)

func _attach_hud() -> void:
	# Dedicated CanvasLayer keeps mobile touch controls crisp & reliably rendered on ALL GPUs!
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "HUDLayer"
	hud_layer.layer = 10
	add_child(hud_layer)
	var hud_scene := load("res://scenes/ui/hud.tscn") as PackedScene
	_hud = hud_scene.instantiate()
	hud_layer.add_child(_hud)
	_hud.call("bind_player", _player)

func _on_player_caught() -> void:
	AudioManager.play_sfx("caught", -2.0)
	if _hud and _hud.has_method("flash_caught"):
		_hud.call("flash_caught")
	_player.force_exit_hide()

	var can_continue := GameManager.register_caught()
	if not can_continue:
		GameManager.trigger_ending("caught")
		return

	_captor.reset_to_patrol(float(GameManager.get_difficulty_cfg()["catch_cooldown"]))
	_play_wakeup_on_bed_cinematic()

func _play_wakeup_on_bed_cinematic() -> void:
	# Haunting in-world wake-up animation right on the bedroom bed (zero reload lag!)
	_player.set_controls_locked(true)
	var wake_layer := CanvasLayer.new()
	wake_layer.layer = 20
	add_child(wake_layer)
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 1.0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wake_layer.add_child(black)
	var cap_lbl := Label.new()
	cap_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap_lbl.offset_top = -120
	cap_lbl.offset_bottom = -50
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lbl.add_theme_font_size_override("font_size", 22)
	cap_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	var max_ch := GameManager.get_max_attempts()
	var ch_num := max_ch - GameManager.attempts_left + 1
	cap_lbl.text = "Attempt %d / %d…  You wake up back on the bed." % [ch_num, max_ch] if GameManager.attempts_left > 1 else "FINAL CHANCE (%d / %d)…  Get out before he returns." % [ch_num, max_ch]
	wake_layer.add_child(cap_lbl)

	# Place player lying sideways on WakeBed looking up toward the dark ceiling & candle!
	_player.global_position = Vector3(-1.4, 0.65, -10.35)
	_player.rotation_degrees = Vector3(0.0, 155.0, 0.0)
	_player.head.position.y = 0.72
	_player.head.rotation_degrees = Vector3(36.0, 0.0, -28.0)
	AudioManager.play_enemy_breath(-12.0)

	var tw := create_tween()
	tw.tween_interval(0.75)
	tw.tween_property(black, "color:a", 0.15, 0.85) # First groggy eyelid open
	tw.tween_property(black, "color:a", 0.78, 0.32) # Blink shut
	tw.tween_property(black, "color:a", 0.0, 0.95)  # Wake up clear!
	tw.parallel().tween_property(_player.head, "rotation_degrees", Vector3.ZERO, 1.35).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_player, "global_position", _spawn_pos, 0.95).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(_player.head, "position:y", 1.56, 0.85)
	tw.parallel().tween_property(_player, "rotation_degrees:y", 180.0, 0.85)
	tw.tween_callback(func():
		wake_layer.queue_free()
		_player.set_controls_locked(false)
		GameManager.post_message("Your Evidence Bag is still safe (%d/%d). Stay low!" % [GameManager.collected_evidence.size(), GameManager.TOTAL_EVIDENCE_COUNT], 3.8)
		GameManager.auto_save(_player)
	)

func _on_item_dropped_in_world(item_id: String, world_pos: Vector3) -> void:
	var dp := ItemPickup.new()
	dp.is_dropped_copy = true
	dp.setup_item(item_id, "")
	dp.position = world_pos
	_interact_root.add_child(dp)

func _on_ending_triggered(_ending_id: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/ui/ending_cutscene.tscn")
