# ============================================================================
#  Typewriter Label
# ----------------------------------------------------------------------------
# A typewriter for labels that can also run backwards: text is typed in or untyped out at a fixed seconds per character rate, with an instant skip for players who do not want to wait.
#
#  The stage's triggers wait on Typewriter_Finished before carrying on.
# ============================================================================

extends Label
class_name TypewriterLabel

# Seconds per character,exported so a scene can pick its own pacing for the line.
@export var Typewriter_Speed: float = 0.05

var Full_Text: String = ""
var Current_Index: int = 0
var Is_Typing: bool = false
var Is_Untyping: bool = false
var Accumulator: float = 0.0

# Emitted when the label finishes appearing or finishes disappearing,which the stage triggers wait on before carrying on.
signal Typewriter_Finished

# Processing starts switched off,so a label nobody is typing into costs nothing each frame.
func _ready() -> void:
	set_process(false)

# Begins revealing Text at Typewriter_Speed seconds per character - a Speed of zero or more replaces the current rate - starting from an empty,fully visible label.
func Type(Text: String,Speed: float = -1.0) -> void:
	if Speed >= 0.0:
		Typewriter_Speed = Speed
	Full_Text = Text
	Current_Index = 0
	Is_Typing = true
	Is_Untyping = false
	text = ""
	visible = true
	modulate.a = 1.0
	set_process(true)

# Runs the same effect in reverse,snapshotting whatever is on screen and swallowing it back one character at a time from the end.
func Untype(Speed: float = -1.0) -> void:
	if Speed >= 0.0:
		Typewriter_Speed = Speed
	Full_Text = text
	Current_Index = Full_Text.length()
	Is_Typing = false
	Is_Untyping = true
	set_process(true)

# An impatient keypress should never stall the player: whichever direction is running jumps straight to its end and emits Typewriter_Finished,so anything waiting on it still continues.
func Skip() -> void:
	if !Is_Typing && !Is_Untyping:
		return
	if Is_Untyping:
		Current_Index = 0
		text = ""
		Is_Untyping = false
		set_process(false)
		Typewriter_Finished.emit()
		return
	Current_Index = Full_Text.length()
	text = Full_Text
	Is_Typing = false
	set_process(false)
	Typewriter_Finished.emit()

# Fades the whole label over Duration and restores full alpha once hidden,so the label is left in a clean state to be reused instead of carrying a half transparent one.
func Fade_Out(Duration: float = 0.5) -> void:
	var Tween_Node: Tween = create_tween()
	Tween_Node.tween_property(self,"modulate:a",0.0,Duration)
	await Tween_Node.finished
	visible = false
	modulate.a = 1.0

# Spends accumulated time one character at a time in whichever direction is running,then stops processing itself the moment the text is all there or all gone.
func _process(Delta: float) -> void:
	if Is_Untyping:
		Accumulator += Delta
		# A while rather than an if,so a long frame catches up several characters at once instead of quietly slowing the rate down.
		while Accumulator >= Typewriter_Speed && Current_Index > 0:
			Current_Index -= 1
			text = Full_Text.substr(0,Current_Index)
			Accumulator -= Typewriter_Speed
		# Empty text also counts as finished,so untyping emits the same signal typing does.
		if Current_Index <= 0:
			Is_Untyping = false
			set_process(false)
			text = ""
			Typewriter_Finished.emit()
		return
	Accumulator += Delta
	while Accumulator >= Typewriter_Speed && Current_Index < Full_Text.length():
		Current_Index += 1
		text = Full_Text.substr(0,Current_Index)
		Accumulator -= Typewriter_Speed
	if Current_Index >= Full_Text.length() && Is_Typing:
		Is_Typing = false
		set_process(false)
		Typewriter_Finished.emit()
