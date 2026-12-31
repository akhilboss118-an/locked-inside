extends Node
class_name StoryData
## Central narrative definitions tying the 3 playable characters, 4 evidence items,
## 4 connected lockdown steps, room history whispers, and emotional ending epilogues.

static func get_character_opening_thought(char_id: String) -> String:
	match char_id:
		"ananya":
			return "Three years ago I buried that story to save my career… now he wants me inside it. I need proof before I run."
		"meera":
			return "I drove away that night and never looked back. He tracked me down anyway. I have to escape — and expose him."
		"kavya":
			return "I still remember tampering with his cellar latch… He built this house around that secret. I have to get proof."
		_:
			return "I have to get out of here… collect proof of what he did… and file a case on him."

static func get_evidence_discovery(ev_id: String, char_id: String) -> Dictionary:
	## Returns title, house_history (shared mystery), personal_clue (unique to chosen girl),
	## and host_reaction (tells player why the Host reacts!).
	match ev_id:
		"ev_newspaper":
			var personal := {
				"ananya": "That's the exact front-page draft my editor forced me to kill three years ago. My initials are still in the margin.",
				"meera": "Read the bottom paragraph — 'silver sedan seen speeding off.' He kept the clipping waiting for me.",
				"kavya": "The police report says the cellar bolt 'failed on its own.' Only I know it didn't.",
			}
			return {
				"title": "THE BURIED HEADLINE",
				"history": "Three years ago, someone went missing after a Sunday lunch inside this mansion. The case vanished overnight.",
				"personal": str(personal.get(char_id, personal["ananya"])),
				"host_reaction": "Downstairs floorboards creak — he noticed the clipping is gone.",
			}
		"ev_photo":
			var personal := {
				"ananya": "I'm standing outside my newsroom in the corner of this photo. He was watching me for years.",
				"meera": "That's my car parked in the fog behind this house. The date is the exact night I ran.",
				"kavya": "He circled my hands near the basement frame in red ink. He kept a file on every one of us.",
			}
			return {
				"title": "THE STALKER'S PHOTOGRAPH",
				"history": "The lunch invitation wasn't forgiveness. He spent years collecting photos of the three witnesses who stayed silent.",
				"personal": str(personal.get(char_id, personal["ananya"])),
				"host_reaction": "A sudden heavy sigh echoes through the hall — he's growing uneasy.",
			}
		"ev_recorder":
			var personal := {
				"ananya": "His own voice quotes my old article word for word: 'If reporters bury the truth, I'll bury the witnesses.'",
				"meera": "He says: 'She ran once already. This time the doors stay shut until she listens.'",
				"kavya": "He laughs on the tape: 'The mechanic thought she fixed the lock. I rebuilt the whole cage around it.'",
			}
			return {
				"title": "THE CONFESSION TAPE",
				"history": "On tape, he admits to luring past guests here under the guise of a friendly meal — and locking them inside to 'rewrite' the past.",
				"personal": str(personal.get(char_id, personal["ananya"])),
				"host_reaction": "HE HEARD THE TAPE CLICK! Footsteps race upstairs!",
			}
		"ev_ledger":
			var personal := {
				"ananya": "My name sits on the final blank page — right beneath the crossed-out reporters who asked too many questions.",
				"meera": "The license plate, my address, today's lunch time… he planned every minute of my arrival.",
				"kavya": "Every lock diagram in this notebook is copied from the cellar door I touched years ago.",
			}
			return {
				"title": "THE LOCKDOWN LEDGER",
				"history": "Four dates. Four locks. Four names. The entire mansion is a staged archive built to trap anyone tied to the missing-person cover-up.",
				"personal": str(personal.get(char_id, personal["ananya"])),
				"host_reaction": "HE IS FURIOUS — he knows you hold everything needed to convict him!",
			}
	return {"title": "CLUE FOUND", "history": "", "personal": "", "host_reaction": ""}

static func get_room_whisper(room_key: String, char_id: String) -> String:
	match room_key:
		"dining":
			match char_id:
				"ananya":
					return "The candle is still warm… he set places for guests who never left. The relay Fuse must be here."
				"meera":
					return "A single set lunch table. I shouldn't have sat down. Something glints near the centerpiece — a Fuse?"
				_:
					return "He even wired this dining room to cut the exit power. Check the table for the Fuse cartridge."
		"cellar":
			return "Scratch marks line the cellar concrete. This is where he kept the truth buried — and where his lockdown Breaker sits."
		"attic":
			return "Dusty crates filled with old suitcases and keys. He has been staging these 'lunches' for years."
	return ""

static func get_ending_epilogue(ending_id: String, char_id: String, ev_count: int) -> Dictionary:
	match ending_id:
		"full_justice":
			var personal_end := {
				"ananya": "By sunrise, Ananya's headline finally ran — not buried this time. Every door he built stood open as police led him away.",
				"meera": "For the first time in three years, Meera didn't drive away. She stood under the flashing lights until the handcuffs clicked shut.",
				"kavya": "Kavya handed over the ledger and watched officers snap his final padlock open. The basement would never trap anyone again.",
			}
			return {
				"headline": "TRUTH EXPOSED — ARREST MADE",
				"line1": "From the glowing phone booth, you handed the police every piece of proof.",
				"line2": str(personal_end.get(char_id, personal_end["ananya"])),
			}
		"weak_case":
			return {
				"headline": "FREE… BUT NOT SAFE",
				"line1": "You escaped alive and reached the phone booth — carrying only %d of %d pieces of proof." % [ev_count, GameManager.TOTAL_EVIDENCE_COUNT],
				"line2": "Police took your statement, but without full evidence he walked free before dawn… and the lights inside his house are still on.",
			}
		_:
			return {
				"headline": "SILENCE IN THE HOUSE",
				"line1": "The front door never opened. The phone booth light faded into the morning fog.",
				"line2": "Another chair waits quietly at his lunch table for the next guest.",
			}

static func get_host_mood_label(escalation: int, is_chasing: bool) -> String:
	if is_chasing:
		return "HUNTING!"
	match clampi(escalation, 0, 4):
		0: return "Calm"
		1: return "Uneasy"
		2: return "Suspicious"
		3: return "Agitated"
		_: return "Furious"
