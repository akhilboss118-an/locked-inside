extends Resource
class_name CharacterData
## Data resource for a selectable survivor character.

@export var id: String = ""
@export var display_name: String = ""
@export var role_title: String = ""
@export var past_secret: String = ""
@export var trait_name: String = ""
@export var trait_description: String = ""
@export var jacket_color: Color = Color(0.25, 0.35, 0.45)
@export var skin_color: Color = Color(0.76, 0.59, 0.47)
@export var model_scene_path: String = ""

## Gameplay passive modifiers
@export var noise_multiplier: float = 1.0
@export var speed_multiplier: float = 1.0
@export var interact_speed_multiplier: float = 1.0
@export var battery_drain_multiplier: float = 1.0
@export var stamina_drain_multiplier: float = 1.0
@export var evidence_highlight_bonus: float = 0.0
@export var reveals_safe_code_digits: int = 0
