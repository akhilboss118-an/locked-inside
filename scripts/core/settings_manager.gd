extends Node
## Persists lightweight user settings (quality preset, audio, sensitivity).

signal quality_changed(preset: int)
signal difficulty_changed(preset: int)

enum Quality {
	LOW = 0,
	MEDIUM = 1,
}

enum Difficulty {
	EASY = 0,
	MEDIUM = 1,
	HARD = 2,
}

const SAVE_PATH := "user://settings.cfg"

var quality: int = Quality.LOW
var difficulty: int = Difficulty.MEDIUM
var master_volume: float = 0.85
var look_sensitivity: float = 1.0
var invert_y: bool = false

func _ready() -> void:
	load_settings()
	apply_settings()

func set_difficulty(value: int) -> void:
	difficulty = clampi(value, Difficulty.EASY, Difficulty.HARD)
	save_settings()
	difficulty_changed.emit(difficulty)

func get_difficulty_name(value: int = -1) -> String:
	var v := difficulty if value < 0 else value
	match v:
		Difficulty.EASY:
			return "EASY"
		Difficulty.HARD:
			return "HARD"
		_:
			return "MEDIUM"

func set_quality(value: int) -> void:
	quality = clampi(value, Quality.LOW, Quality.MEDIUM)
	apply_settings()
	save_settings()
	quality_changed.emit(quality)

func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
		AudioServer.set_bus_mute(bus, master_volume <= 0.01)
	save_settings()

func set_look_sensitivity(value: float) -> void:
	look_sensitivity = clampf(value, 0.35, 2.5)
	save_settings()

func apply_settings() -> void:
	var is_light := (OS.has_feature("mobile") or OS.get_name() == "Web")
	var vp := get_viewport()
	if vp:
		if quality == Quality.LOW:
			vp.scaling_3d_scale = 0.56 if is_light else 0.66
		else:
			vp.scaling_3d_scale = 0.78 if is_light else 0.88
	# Avoid burning 120/144 Hz CPU on Web browsers & integrated GPUs
	if OS.get_name() == "Web":
		Engine.max_fps = 60
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
		AudioServer.set_bus_mute(bus, master_volume <= 0.01)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("gfx", "quality", quality)
	cfg.set_value("gameplay", "difficulty", difficulty)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.save(SAVE_PATH)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	quality = int(cfg.get_value("gfx", "quality", Quality.LOW))
	difficulty = clampi(int(cfg.get_value("gameplay", "difficulty", Difficulty.MEDIUM)), Difficulty.EASY, Difficulty.HARD)
	master_volume = float(cfg.get_value("audio", "master_volume", 0.85))
	look_sensitivity = float(cfg.get_value("controls", "look_sensitivity", 1.0))
	invert_y = bool(cfg.get_value("controls", "invert_y", false))
