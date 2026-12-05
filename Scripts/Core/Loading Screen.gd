# ============================================================================
#  Loading Screen
# ----------------------------------------------------------------------------
# The loading screen every scene change goes through: the next scene and everything it needs are loaded on a worker thread while a bar fills, so the game never holds still halfway through a change and never stalls on a resource it is meeting for the first time.
#
# Every call site uses `LoadingScreen.Load_Scene("res://Scenes/Main.tscn")` in place of a direct scene change, and `LoadingScreen.Reload_Scene()` in place of a scene reload.
#
# The overlay is built in code and hides itself when nothing is loading, so no scene has to carry it and no scene can forget it.
#
# Loading is a resource request rather than a bare scene change: the loader pulls in the models, textures, scripts and audio the scene references, which is the work that used to happen the first time the new scene drew a frame and showed up as a freeze.
# ============================================================================

extends CanvasLayer

# The tips line, picked at random so the screen reads as part of the game rather than a placeholder.
@export var Tips: PackedStringArray = [
	"Hold crouch and sprint on landing to slide.",
	"Dashing keeps your momentum, so dash into a jump.",
	"Portals keep your speed, both ways.",
]
# How long a load may take before it is replaced by a plain scene change instead of holding the player on the cover forever.
@export var Load_Timeout: float = 20.0
# The cover stays up at least this long even when the next scene is already cached,so a fast change still reads as a load instead of a single flickered frame.
@export var Minimum_Display_Time: float = 0.45

# The scene currently being loaded, empty when nothing is.
var Target_Path: String = ""
# True from the moment a load starts until the new scene is in the tree.
var Loading: bool = false
# The status array the loader writes its progress into, as a fraction from 0 to 1.
var Progress: Array = []

var Background: ColorRect
var Bar: ProgressBar
var Title_Label: Label
var Tip_Label: Label
# When the current load started,used by the watchdog that gives up on a thread that never reports back.
var Load_Start_Time: int = 0

# Builds the overlay once, at boot, and leaves it hidden until a scene is on its way.
func _ready() -> void:
	# ALWAYS so the bar keeps filling while a menu has the tree paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 128
	Build_Overlay()
	hide()
	set_process(true)


# Creates the dark cover, the title, the bar and the tip: plain Controls, so the screen exists in any scene without an asset.
func Build_Overlay() -> void:
	var Root: Control = Control.new()
	Root.name = "Cover"
	Root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(Root)
	# Stopping the mouse here is what keeps a click from reaching the menu underneath while the next scene is coming.
	Background = ColorRect.new()
	Background.name = "Background"
	Background.color = Color(0.04,0.04,0.05,1.0)
	Background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Root.add_child(Background)
	var Column: VBoxContainer = VBoxContainer.new()
	Column.name = "Column"
	Column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	Column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	Column.grow_vertical = Control.GROW_DIRECTION_BOTH
	Column.custom_minimum_size = Vector2(420,0)
	Column.add_theme_constant_override("separation",14)
	Root.add_child(Column)
	Title_Label = Label.new()
	Title_Label.name = "Title"
	Title_Label.text = Localization.Translate("Loading")
	Title_Label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Title_Label.add_theme_font_size_override("font_size",32)
	Column.add_child(Title_Label)
	Bar = ProgressBar.new()
	Bar.name = "Bar"
	Bar.custom_minimum_size = Vector2(420,18)
	Bar.max_value = 1.0
	Bar.step = 0.0
	Bar.show_percentage = false
	Column.add_child(Bar)
	Tip_Label = Label.new()
	Tip_Label.name = "Tip"
	Tip_Label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Tip_Label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Tip_Label.modulate = Color(0.75,0.78,0.85,1.0)
	Column.add_child(Tip_Label)


# Starts loading a scene in the background and covers the screen while it happens; a request made while another is running is ignored, so two buttons pressed at once cannot start two loads.
func Load_Scene(Path: String) -> void:
	if Loading || Path.is_empty():
		return
	Loading = true
	Target_Path = Path
	Load_Start_Time = Time.get_ticks_msec()
	Progress = []
	Bar.value = 0.0
	Title_Label.text = Localization.Translate("Loading")
	Tip_Label.text = Localization.Translate(Tips[randi() % Tips.size()]) if !Tips.is_empty() else ""
	show()
	# A paused tree would stop the scene change from taking effect, so the overlay unpauses on the way in.
	get_tree().paused = false
	# Sub threads are left off on purpose: a scene that pulls in scripts and shaders hands some of that work back to the frame thread, and the poll that reports progress then waits on it, which freezes the window at a part filled bar instead of finishing the load.
	# CACHE_MODE_REUSE means a scene loaded once is instant the second time, which is what makes a retry or a revisit free.
	var Result: Error = ResourceLoader.load_threaded_request(Path,"",false,ResourceLoader.CACHE_MODE_REUSE)
	if Result != OK:
		print("Loading Screen: could not start loading ",Path," (",Result,"), falling back to a direct change.")
		Finish_With_Direct_Change()


# Reloads the current scene through the same screen, which is what the retry and restart paths ask for.
func Reload_Scene() -> void:
	var Scene: Node = get_tree().current_scene
	if Scene == null || Scene.scene_file_path.is_empty():
		return
	Load_Scene(Scene.scene_file_path)


# Polls the worker thread every frame: the bar follows the reported progress and the new scene is swapped in the moment it is ready.
func _process(_delta: float) -> void:
	if !Loading:
		return
	# A worker thread that never reports back must not leave the cover up forever,so a slow load falls back to a direct change.
	if (Time.get_ticks_msec() - Load_Start_Time) / 1000.0 > Load_Timeout:
		print("Loading Screen: loading ",Target_Path," timed out,falling back to a direct change.")
		Finish_With_Direct_Change()
		return
	var Status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(Target_Path,Progress)
	if Status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var Fraction: float = float(Progress[0]) if Progress.size() > 0 else 0.0
		Bar.value = clampf(Fraction,0.0,1.0)
		return
	if Status == ResourceLoader.THREAD_LOAD_LOADED:
		var Packed: PackedScene = ResourceLoader.load_threaded_get(Target_Path) as PackedScene
		if Packed == null:
			print("Loading Screen: " + Target_Path + " did not load as a scene,falling back to a direct change.")
			Finish_With_Direct_Change()
			return
		Finish_With_Scene(Packed)
		return
	# A failed or cancelled request still has to get the player somewhere, so the direct change is the fallback.
	print("Loading Screen: loading ",Target_Path," failed (",Status,"), falling back to a direct change.")
	Finish_With_Direct_Change()


# Swaps in the scene that finished loading and drops the cover once it is in the tree.
func Finish_With_Scene(Packed: PackedScene) -> void:
	Loading = false
	var Path: String = Target_Path
	Target_Path = ""
	Bar.value = 1.0
	await Hold_Minimum_Time()
	# Another load may have started while the finished bar was being held,so the scene it asked for wins.
	if Loading:
		return
	var Result: Error = get_tree().change_scene_to_packed(Packed)
	if Result != OK:
		print("Loading Screen: could not change to ",Path," (",Result,").")
	# The cover stays up for one more frame so the swap itself is never seen,and dropping it after the change also survives the window losing focus mid load.
	await get_tree().process_frame
	if !Loading:
		hide()


# Waits out whatever is left of Minimum_Display_Time,so a scene that loads faster than the eye can catch still shows the cover for a moment.
# A load that already took longer than that still gets one frame, because the swap can hold the frame thread while the new scene comes up and a frame drawn first is what keeps the full bar on screen instead of a stale partial one.
func Hold_Minimum_Time() -> void:
	var Elapsed: float = (Time.get_ticks_msec() - Load_Start_Time) / 1000.0
	var Remaining: float = Minimum_Display_Time - Elapsed
	if Remaining > 0.0:
		await get_tree().create_timer(Remaining).timeout
	else:
		await get_tree().process_frame


# Puts the cover back when the window regains focus during a load,so alt tabbing away and back never returns to the game underneath.
func _notification(What: int) -> void:
	if What == NOTIFICATION_APPLICATION_FOCUS_IN && Loading:
		show()


# The last resort used when the threaded request cannot be made or fails: change scene the old way, still through the cover so no caller has to know which path ran.
func Finish_With_Direct_Change() -> void:
	Loading = false
	var Path: String = Target_Path
	Target_Path = ""
	Bar.value = 1.0
	await Hold_Minimum_Time()
	if Loading:
		return
	var Result: Error = get_tree().change_scene_to_file(Path)
	if Result != OK:
		print("Loading Screen: could not change to ",Path," (",Result,").")
	await get_tree().process_frame
	if !Loading:
		hide()
