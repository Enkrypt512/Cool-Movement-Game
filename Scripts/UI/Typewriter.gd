# ============================================================================
#  Typewriter
# ----------------------------------------------------------------------------
# A Label that reveals its text one character at a time and can dissolve it again, for anywhere a line should arrive on screen rather than simply appear.
#
# Characters are released from an accumulator so the typing speed holds on uneven frames, and Finished fires exactly once per effect so a caller can chain a pause or the next line.
# ============================================================================

extends Label
class_name Typewriter

@export var Characters_Per_Second: float = 32.0
@export var Hold_Time: float = 0.0
@export var Fade_Duration: float = 0.6
var Full_Text: String = ""
var Visible_Characters: int = 0
var Effect_Type: Effect = Effect.Hold
var Typing: bool = false
var Hold_Remaining: float = 0.0
var Fade_Remaining: float = 0.0
var Character_Accumulator: float = 0.0

# Fired exactly once per effect - when the last character has appeared or the fade has fully drained - so callers can chain a pause or the next line.
signal Finished

# What the label does once the text is out: Hold keeps it on screen,Fade dissolves it.
enum Effect {
	Hold,
	Fade
}

# Starts a fresh line: the text is uppercased and every counter reset so revealing begins at the first character with full opacity and the label visible.
func Type(Text: String,_Characters_Per_Second: float = 32.0,_Hold_Time: float = 0.0,_Fade_Duration: float = 0.6) -> void:
	Full_Text = Text.to_upper()
	# TODO: the _Characters_Per_Second,_Hold_Time and _Fade_Duration arguments are never read - the lines below work on members only,two of them assigning each to itself - so every caller is stuck with the defaults;assign from the arguments.
	Characters_Per_Second = maxf(Characters_Per_Second,1.0)
	Hold_Time = Hold_Time
	Fade_Duration = Fade_Duration
	Visible_Characters = 0
	Character_Accumulator = 0.0
	Hold_Remaining = maxf(Hold_Time,0.0)
	Fade_Remaining = 0.0
	Effect_Type = Effect.Hold
	Typing = true
	modulate.a = 1.0
	text = ""
	visible = true

# Clears and hides the label at once without emitting Finished,for when the current line should simply be abandoned.
func Stop() -> void:
	Typing = false
	text = ""
	visible = false

# Switches from typing to the fade effect: what is on screen dissolves over Fade_Duration and _process hides the label for good once the time runs out.
func Fade_Out() -> void:
	if !visible:
		return
	Typing = false
	Effect_Type = Effect.Fade
	Hold_Remaining = 0.0
	Fade_Remaining = maxf(Fade_Duration,0.01)

# Runs whichever effect is active: characters are released from an accumulator so the typing speed holds on uneven frames,Finished fires when the text completes or the fade drains and the hold pause counts down between them.
func _process(delta: float) -> void:
	if Effect_Type != Effect.Fade:
		if Typing:
			# Accumulating a fraction of a character every frame keeps the rate in characters per second instead of one character per frame.
			Character_Accumulator += delta * Characters_Per_Second
			if Character_Accumulator >= 1.0:
				var Amount: int = int(Character_Accumulator)
				Visible_Characters = mini(Visible_Characters + Amount,Full_Text.length())
				Character_Accumulator -= float(Amount)
				text = Full_Text.left(Visible_Characters)
				if Visible_Characters >= Full_Text.length():
					Typing = false
					Character_Accumulator = 0.0
					Finished.emit()
		if !Typing && Hold_Remaining > 0.0:
			# The hold pause simply burns down after typing finishes;with the default Hold_Time of zero it is over in the same instant.
			Hold_Remaining -= delta
	if Effect_Type == Effect.Fade:
		if Fade_Remaining > 0.0:
			Fade_Remaining -= delta
			# Alpha tracks the time left against the whole fade duration,so the last frame always lands exactly at zero rather than snapping.
			modulate.a = clampf(Fade_Remaining / Fade_Duration,0.0,1.0)
		else:
			visible = false
			Finished.emit()
