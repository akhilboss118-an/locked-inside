extends Node
class_name RosterCatalog
## Central definitions for the 3 selectable characters (pick 1 of 3) and game items.

static func get_all_characters() -> Array[CharacterData]:
	var list: Array[CharacterData] = []

	var ananya := CharacterData.new()
	ananya.id = "ananya"
	ananya.display_name = "Ananya"
	ananya.role_title = "The Reporter"
	ananya.past_secret = "Buried an incident report three years ago to save her career."
	ananya.trait_name = "Sharp Eye"
	ananya.trait_description = "Spots evidence shimmer from farther away."
	ananya.jacket_color = Color(0.22, 0.31, 0.44)
	ananya.skin_color = Color(0.71, 0.51, 0.39)
	ananya.model_scene_path = "res://assets/models/characters/character_1.glb"
	ananya.evidence_highlight_bonus = 6.0
	list.append(ananya)

	var meera := CharacterData.new()
	meera.id = "meera"
	meera.display_name = "Meera"
	meera.role_title = "The Runner"
	meera.past_secret = "Drove away from the scene the night everything went wrong."
	meera.trait_name = "Silent Steps"
	meera.trait_description = "35% quieter footsteps and +12% faster sprint."
	meera.jacket_color = Color(0.55, 0.22, 0.24)
	meera.skin_color = Color(0.73, 0.54, 0.42)
	meera.model_scene_path = "res://assets/models/characters/character_2.glb"
	meera.noise_multiplier = 0.65
	meera.speed_multiplier = 1.12
	list.append(meera)

	var kavya := CharacterData.new()
	kavya.id = "kavya"
	kavya.display_name = "Kavya"
	kavya.role_title = "The Mechanic"
	kavya.past_secret = "Tampered with the basement lock years ago and kept quiet."
	kavya.trait_name = "Resourceful"
	kavya.trait_description = "Knows 2 digits of the Safe code, plus longer battery & stamina."
	kavya.jacket_color = Color(0.32, 0.41, 0.25)
	kavya.skin_color = Color(0.67, 0.48, 0.36)
	kavya.model_scene_path = "res://assets/models/characters/character_3.glb"
	kavya.battery_drain_multiplier = 0.72
	kavya.stamina_drain_multiplier = 0.75
	kavya.reveals_safe_code_digits = 2
	list.append(kavya)

	return list

static func get_character_by_id(char_id: String) -> CharacterData:
	for c in get_all_characters():
		if c.id == char_id:
			return c
	return get_all_characters()[0]

static func make_item(id: String) -> ItemData:
	var item := ItemData.new()
	item.id = id
	match id:
		"crowbar":
			item.display_name = "Crowbar"
			item.item_type = ItemData.ItemType.TOOL
			item.short_description = "Pries wooden barricade boards off the Front Door."
			item.accent_color = Color(0.78, 0.26, 0.24)
		"fuse":
			item.display_name = "Fuse Cartridge"
			item.item_type = ItemData.ItemType.FUSE
			item.short_description = "Restores power at the Basement Boiler Breaker Box."
			item.accent_color = Color(0.28, 0.82, 0.88)
		"main_key":
			item.display_name = "Main Door Key"
			item.item_type = ItemData.ItemType.KEY
			item.short_description = "Unlocks the brass deadbolt on the Front Exit Door."
			item.accent_color = Color(0.92, 0.76, 0.28)
		"bolt_cutters":
			item.display_name = "Bolt Cutters"
			item.item_type = ItemData.ItemType.TOOL
			item.short_description = "Cuts the chain lock on the Exterior Yard Gate."
			item.accent_color = Color(0.86, 0.45, 0.19)
		"battery":
			item.display_name = "Battery Cell"
			item.item_type = ItemData.ItemType.BATTERY
			item.short_description = "Recharges flashlight battery by 55%."
			item.accent_color = Color(0.45, 0.88, 0.42)
		"bottle":
			item.display_name = "Glass Bottle"
			item.item_type = ItemData.ItemType.DISTRACTION
			item.short_description = "Throw to create a loud noise and lure the captor."
			item.accent_color = Color(0.55, 0.78, 0.65)
		"ev_newspaper":
			item.display_name = "Torn Newspaper"
			item.item_type = ItemData.ItemType.EVIDENCE
			item.short_description = "Evidence #1: Old clipping linking the house cover-up."
			item.case_note = "Missing persons article tied directly to your past incident."
			item.accent_color = Color(0.96, 0.84, 0.34)
		"ev_photo":
			item.display_name = "Old Photograph"
			item.item_type = ItemData.ItemType.EVIDENCE
			item.short_description = "Evidence #2: Captor photographed outside the house."
			item.case_note = "Proves the captor tracked you for years."
			item.accent_color = Color(0.96, 0.84, 0.34)
		"ev_recorder":
			item.display_name = "Voice Recorder"
			item.item_type = ItemData.ItemType.EVIDENCE
			item.short_description = "Evidence #3: Recorded confession by the captor."
			item.case_note = "Audio confirms unlawful confinement and intent to trap you."
			item.accent_color = Color(0.96, 0.84, 0.34)
		"ev_ledger":
			item.display_name = "Marked Ledger"
			item.item_type = ItemData.ItemType.EVIDENCE
			item.short_description = "Evidence #4: Notebook listing dates, locks, and names."
			item.case_note = "Physical timeline connecting the past crime to the captor."
			item.accent_color = Color(0.96, 0.84, 0.34)
		_:
			item.display_name = id.capitalize()
	return item
