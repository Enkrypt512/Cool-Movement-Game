# ============================================================================
#  Test Suite
# ----------------------------------------------------------------------------
# Shared base of every headless suite in Tests/: suites run checks in _ready and call Finish, which sets the exit code so "Test game" separates pass from failure.
#
# Each suite arms a Watchdog, so a hang fails instead of reading like a pass.
# ============================================================================

extends Node
class_name TestSuite

var Suite_Name: String = "suite"
var Checks: int = 0
var Failures: Array[String] = []
var Outside_On: Array[String] = []


# A player's own mods are on by default and can change the game the moment a scene loads - what these suites measure - so everything running is switched off and restored at the end;a suite testing one switches it back on for the run.
func Silence_Outside_Mods() -> void:
	Outside_On.clear()
	for Record: ModRecord in MovementAPI.Records:
		if MovementAPI.Is_Mod_Enabled(Record.Identifier):
			Outside_On.append(Record.Identifier)
			MovementAPI.Set_Mod_Enabled(Record.Identifier,false)
	# Whatever was held down is printed,so the run's output explains any behaviour difference it caused.
	if !Outside_On.is_empty():
		print("-- outside mods held quiet for this run: " + str(Outside_On))
	# One frame lets the change take effect before any check measures the game.
	await get_tree().process_frame


# Puts back exactly what Silence_Outside_Mods switched off,so a test run leaves the player's own mod setup the way it found it.
func Restore_Outside_Mods() -> void:
	for Mod_Identifier: String in Outside_On:
		MovementAPI.Set_Mod_Enabled(Mod_Identifier,true)
	Outside_On.clear()
	await get_tree().process_frame


# Prints a heading,so a suite's output reads as groups of related checks when someone is scanning the log.
func Section(Title: String) -> void:
	print("")
	print("== " + Title + " ==")


# The one place a pass or a failure is counted and printed,so every helper reports through the same counter and the same wording.
func Check(Condition: bool,Label: String) -> bool:
	Checks += 1
	if Condition:
		print("  ok   " + Label)
	else:
		Failures.append(Label)
		print("  FAIL " + Label)
	return Condition


# Shorthand for a check known to have gone wrong,so it lands in the same failure list as everything else.
func Fail(Label: String) -> void:
	Check(false,Label)


# Reports both values on a mismatch,which is the difference between knowing a check failed and knowing why it failed.
func Equal(Actual: Variant,Expected: Variant,Label: String) -> bool:
	if Actual == Expected:
		return Check(true,Label)
	return Check(false,Label + " (got " + str(Actual) + ",wanted " + str(Expected) + ")")


# The inverse of Equal,for two values that have to stay distinct from each other.
func Not_Equal(Actual: Variant,Other: Variant,Label: String) -> bool:
	if Actual != Other:
		return Check(true,Label)
	return Check(false,Label + " (both were " + str(Actual) + ")")


# Floats never compare exactly,so this passes when Actual sits within Tolerance of Expected and names both values otherwise.
func Near(Actual: float,Expected: float,Tolerance: float,Label: String) -> bool:
	if absf(Actual - Expected) <= Tolerance:
		return Check(true,Label)
	return Check(false,Label + " (got " + str(Actual) + ",wanted " + str(Expected) + ")")


# Passes when Actual is strictly above the floor;used to prove a scan or a list actually found something.
func Greater(Actual: float,Floor: float,Label: String) -> bool:
	if Actual > Floor:
		return Check(true,Label)
	return Check(false,Label + " (got " + str(Actual) + ",wanted more than " + str(Floor) + ")")


# Passes when Actual is strictly below the ceiling;used for geometry checks such as a floor sitting under an opening.
func Less(Actual: float,Ceiling: float,Label: String) -> bool:
	if Actual < Ceiling:
		return Check(true,Label)
	return Check(false,Label + " (got " + str(Actual) + ",wanted less than " + str(Ceiling) + ")")


# Substring check for text that must appear,used on printed output and loaded sources alike.
func Contains(Haystack: String,Needle: String,Label: String) -> bool:
	if Haystack.contains(Needle):
		return Check(true,Label)
	return Check(false,Label + " (" + Needle + " was not in the text)")


# Substring check for text that must not appear,such as embedded source a pack is supposed to replace.
func Not_Contains(Haystack: String,Needle: String,Label: String) -> bool:
	if !Haystack.contains(Needle):
		return Check(true,Label)
	return Check(false,Label + " (found " + Needle + " in the text)")


# Proves the text has something in it beyond whitespace,so blank output cannot masquerade as content.
func Not_Empty(Text: String,Label: String) -> bool:
	if !Text.strip_edges().is_empty():
		return Check(true,Label)
	return Check(false,Label + " (it was empty)")


# The inverse,for output that is expected to come back blank,printing what it actually held when it was not.
func Is_Empty(Text: String,Label: String) -> bool:
	if Text.strip_edges().is_empty():
		return Check(true,Label)
	return Check(false,Label + " (it was " + Text + ")")


# A suite that never finishes is a failure,not a hang;long suites call this again at the end of each stage so the deadline moves with them.
func Watchdog(Seconds: float) -> void:
	var Watch_Timer: SceneTreeTimer = get_tree().create_timer(Seconds)
	Watch_Timer.timeout.connect(On_Watchdog_Timeout)


# Names the suite that overran and quits with 1,so a hung run fails loudly instead of sitting there looking like a pass.
func On_Watchdog_Timeout() -> void:
	print("  FAIL " + Suite_Name + " did not finish in time")
	get_tree().quit(1)


# Awaits a number of physics frames,the standard way for a check to let movement and collisions actually happen.
func Step(Frames: int) -> void:
	for _Index: int in range(Frames):
		await get_tree().physics_frame


# Two process frames: one for a freshly mounted scene to finish setting itself up and one for whatever that scheduled.
func Settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


# Loads a scene,attaches it as the tree's current scene the way the game would and lets it settle;records a failure and returns null if the path does not load.
func Mount(Scene_Path: String) -> Node:
	var Scene: PackedScene = load(Scene_Path)
	if Scene == null:
		Fail("the scene " + Scene_Path + " loads")
		return null
	var Instance: Node = Scene.instantiate()
	get_tree().root.add_child(Instance,true)
	get_tree().current_scene = Instance
	# The game's own scene_changed listeners must see a test mount as a real level change,so the signal is fired by hand here.
	get_tree().emit_signal("scene_changed")
	await Settle()
	return Instance


# Clears the current scene pointer and tears a mounted scene down,so the next Mount starts from a clean tree instead of inheriting a freed node.
func Drop(Instance: Node) -> void:
	if Instance == null || !is_instance_valid(Instance):
		return
	if get_tree().current_scene == Instance:
		get_tree().current_scene = null
	get_tree().root.remove_child(Instance)
	Instance.free()
	await get_tree().process_frame


# Prints the tally - every check run plus each failure spelled out - and quits with 0 or 1,which is the process exit code the test runner reads.
func Finish() -> void:
	print("")
	print("----------------------------------------------------------------")
	if Failures.is_empty():
		print(Suite_Name + ": " + str(Checks) + " checks,ALL PASSED")
	else:
		print(Suite_Name + ": " + str(Checks) + " checks," + str(Failures.size()) + " FAILED")
		for Failure: String in Failures:
			print("  - " + Failure)
	get_tree().quit(0 if Failures.is_empty() else 1)
