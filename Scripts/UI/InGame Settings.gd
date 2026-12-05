# ============================================================================
#  InGame Settings
# ----------------------------------------------------------------------------
# The in-game settings page: shows every option from the game manager, applies each change straight away and reads and writes the [Settings] section of the file.
#
# Request_Bindings asks the in-game menu to open the bindings screen, and Closed tells the menu this page is finished so it can return to the game menu.
# ============================================================================

extends Control
class_name InGameSettings

# Nodes
@onready var Back: Button = $Main/Bottom/Back
@onready var Main: Control = $Main
@onready var Bindings: Button = $Main/Bottom/Bindings
@onready var Reset_Settings: Button = $Main/Bottom/Reset
@onready var Fullscreen_Check: CheckBox = $"Main/Scroll/Rows/Fullscreen Check Row/Fullscreen Check"
@onready var Frames_Per_Second_Check: CheckBox = $"Main/Scroll/Rows/Frames Per Second Check Row/Frames Per Second Check"
@onready var Volume_Slider: HSlider = $"Main/Scroll/Rows/Volume Slider Row/Volume Slider"
@onready var Sound_Effects_Volume_Slider: HSlider = $"Main/Scroll/Rows/Sound Effects Volume Slider Row/Sound Effects Volume Slider"
@onready var Music_Volume_Slider: HSlider = $"Main/Scroll/Rows/Music Volume Slider Row/Music Volume Slider"
@onready var Field_Of_View_Slider: HSlider = $"Main/Scroll/Rows/Field Of View Slider Row/Field Of View Slider"
@onready var Mouse_Sensitivity_Number: SpinBox = $"Main/Scroll/Rows/Mouse Sensitivity Number Row/Mouse Sensitivity Number"
@onready var VSync_Check: CheckBox = $"Main/Scroll/Rows/VSync Check Row/VSync Check"
@onready var Frames_Per_Second_Lock_Number: SpinBox = $"Main/Scroll/Rows/Frames Per Second Lock Number Row/Frames Per Second Lock Number"
@onready var Toggle_Sprint_Check: CheckBox = $"Main/Scroll/Rows/Toggle Sprint Check Row/Toggle Sprint Check"
@onready var Toggle_Crouch_Check: CheckBox = $"Main/Scroll/Rows/Toggle Crouch Check Row/Toggle Crouch Check"
@onready var No_Shake_Check: CheckBox = $"Main/Scroll/Rows/No Shake Check Row/No Shake Check"
@onready var No_Flash_Check: CheckBox = $"Main/Scroll/Rows/No Flash Check Row/No Flash Check"
@onready var Discord_Rich_Presence_Check: CheckBox = $"Main/Scroll/Rows/Discord Rich Presence Check Row/Discord Rich Presence Check"
@onready var Speedometer_Check: CheckBox = $"Main/Scroll/Rows/Speedometer Check Row/Speedometer Check"
@onready var Minimap_Check: CheckBox = $"Main/Scroll/Rows/Minimap Check Row/Minimap Check"
@onready var Anti_Aliasing_Drop_Down: OptionButton = $"Main/Scroll/Rows/Anti-Aliasing Drop Down Row/Anti-Aliasing Drop Down"
@onready var Renderer_Drop_Down: OptionButton = $"Main/Scroll/Rows/Renderer Drop Down Row/Renderer Drop Down"
@onready var Resolution_Drop_Down: OptionButton = $"Main/Scroll/Rows/Resolution Drop Down Row/Resolution Drop Down"
@onready var Language_Drop_Down: OptionButton = $"Main/Scroll/Rows/Language Drop Down Row/Language Drop Down"
@onready var Force_Monogram_Check: CheckBox = $"Main/Scroll/Rows/Force Monogram Row/Force Monogram Check"


@export var Save_Path: String = "user://Settings.cfg"
# The selectable resolutions,keyed by the label the drop down shows;the scale applies to the 3D render,not the window,so the list can go above the desktop size.
@export var Resolutions: Dictionary = {
	"7680x4320": Vector2i(7680,4320),
	"3840x2160": Vector2i(3840,2160),
	"2560x1440": Vector2i(2560,1440),
	"1920x1080": Vector2i(1920,1080),
	"1600x900": Vector2i(1600,900),
	"1366x768": Vector2i(1366,768),
	"1280x720": Vector2i(1280,720),
	"960x540": Vector2i(960,540),
	"854x480": Vector2i(854,480),
	"640x360": Vector2i(640,360),
	"426x240": Vector2i(426,240),
	"284x160": Vector2i(284,160)
}

# The renderer choices offered on this machine: a label plus the rendering method and driver it switches on. Vulkan and OpenGL are always there, DirectX 12 is added on Windows and Metal on macOS, so no other platform is ever offered a driver it cannot run.
var Renderer_Options: Array[Dictionary] = []
signal Request_Bindings()
signal Closed()

# Wires the page up:the resolution names are listed,every control is connected and the white overrides are applied so the controls read against the dark background.
func _ready() -> void:
	Resolution_Drop_Down.clear()
	for Resolution_Name: String in Resolutions.keys():
		Resolution_Drop_Down.add_item(Resolution_Name)
	Back.pressed.connect(Leave)
	Reset_Settings.pressed.connect(Reset_Settings_To_Default)
	Bindings.pressed.connect(func(): Request_Bindings.emit())
	Fullscreen_Check.toggled.connect(On_Fullscreen_Toggled)
	VSync_Check.toggled.connect(On_VSync_Toggled)
	Frames_Per_Second_Lock_Number.value_changed.connect(On_Maximum_Frames_Per_Second_Changed)
	Anti_Aliasing_Drop_Down.item_selected.connect(Change_Anti_Aliasing_Mode)
	Build_Renderer_Options()
	Renderer_Drop_Down.item_selected.connect(Change_Renderer_Mode)
	Resolution_Drop_Down.item_selected.connect(On_Resolution_Selected)
	# The theme does not colour these controls,so they are forced to white here so they stay readable on the dark menu.
	for Check: CheckBox in [
		Fullscreen_Check,Frames_Per_Second_Check,VSync_Check,
		Toggle_Sprint_Check,Toggle_Crouch_Check,No_Shake_Check,No_Flash_Check,
		Speedometer_Check,Minimap_Check,Discord_Rich_Presence_Check,
	]:
		Check.add_theme_color_override("font_color",Color.WHITE)
		Check.add_theme_color_override("font_hover_color",Color.WHITE)
		Check.add_theme_color_override("font_pressed_color",Color.WHITE)
		Check.add_theme_color_override("font_focus_color",Color.WHITE)
	for Drop: OptionButton in [Anti_Aliasing_Drop_Down,Renderer_Drop_Down,Resolution_Drop_Down,Language_Drop_Down]:
		Drop.add_theme_color_override("font_color",Color.WHITE)
		Drop.add_theme_color_override("font_hover_color",Color.WHITE)
		Drop.add_theme_color_override("font_pressed_color",Color.WHITE)
		Drop.add_theme_color_override("font_focus_color",Color.WHITE)
	Build_Language_Drop_Down()
	Force_Monogram_Check.button_pressed = Localization.Force_Monogram_Font
	Force_Monogram_Check.toggled.connect(On_Force_Monogram_Toggled)
	# Nothing is applied here:the menu loads and applies the saved settings from its own ready,which runs straight after this one,so applying the engine defaults first only wrote them over the player's real options.


# Copies every control's value into the game manager each frame,so moving a slider or ticking a box takes effect immediately with no apply button;TODO: this writes all settings every frame,harmless but not the tidiest way to apply a slider.
func _process(_delta: float) -> void:
	GameManager.Frames_Per_Second_Counter = Frames_Per_Second_Check.button_pressed
	GameManager.Fullscreen = Fullscreen_Check.button_pressed
	GameManager.Master_Volume = int(Volume_Slider.value)
	GameManager.Sound_Effects_Volume = int(Sound_Effects_Volume_Slider.value)
	GameManager.Music_Volume = int(Music_Volume_Slider.value)
	GameManager.Field_Of_View = Field_Of_View_Slider.value
	GameManager.Mouse_Sensitivity = Mouse_Sensitivity_Number.value
	GameManager.VSync = VSync_Check.button_pressed
	GameManager.Maximum_Frames_Per_Second = int(Frames_Per_Second_Lock_Number.value)
	GameManager.Toggle_Sprint = Toggle_Sprint_Check.button_pressed
	GameManager.Toggle_Crouch = Toggle_Crouch_Check.button_pressed
	GameManager.No_Shake = No_Shake_Check.button_pressed
	GameManager.No_Flash = No_Flash_Check.button_pressed
	GameManager.Speedometer = Speedometer_Check.button_pressed
	GameManager.Minimap = Minimap_Check.button_pressed
	GameManager.Discord_Rich_Presence = Discord_Rich_Presence_Check.button_pressed
	GameManager.Anti_Aliasing_Mode = Anti_Aliasing_Drop_Down.selected
	GameManager.Renderer = Renderer_Drop_Down.selected


# Hands the pixel font choice to the localization autoload, which redraws the interface and saves it.
func On_Force_Monogram_Toggled(Is_Checked: bool) -> void:
	Localization.Set_Force_Monogram_Font(Is_Checked)


# Hides the settings page and tells the menu to put the game menu's own buttons back.
func Leave() -> void:
	Save_Game_Settings()
	hide()
	Closed.emit()


# Swaps the settings page back to its own contents after the binds screen has been over it,which the menu calls when the binds are left.
func Show_Main_Page() -> void:
	Bindings.visible = true


# Hides the settings page's own contents while the binds screen takes over.
func Hide_Main_Page() -> void:
	Bindings.visible = false


# Puts every setting back to its default value and applies and saves them.
func Reset_Settings_To_Default() -> void:
	GameManager.Master_Volume = 100
	GameManager.Sound_Effects_Volume = 100
	GameManager.Music_Volume = 100
	GameManager.Field_Of_View = 75.0
	GameManager.Fullscreen = false
	GameManager.Frames_Per_Second_Counter = false
	GameManager.VSync = true
	GameManager.Mouse_Sensitivity = 0.5
	GameManager.Maximum_Frames_Per_Second = 0
	GameManager.Toggle_Sprint = false
	GameManager.Toggle_Crouch = false
	GameManager.No_Shake = false
	GameManager.No_Flash = false
	GameManager.Speedometer = false
	GameManager.Minimap = true
	GameManager.Discord_Rich_Presence = false
	GameManager.Anti_Aliasing_Mode = 0
	GameManager.Renderer = 0
	GameManager.Resolution = 3
	Localization.Set_Force_Monogram_Font(false)
	Apply_Loaded_Settings()
	Save_Game_Settings()


# Applies a new frame cap to the engine as soon as the number changes and saves it.
func On_Maximum_Frames_Per_Second_Changed(Value: float) -> void:
	GameManager.Maximum_Frames_Per_Second = int(Value)
	Engine.max_fps = int(Value)
	Save_Game_Settings()


# Applies the fullscreen toggle to the window straight away and re-applies the resolution when leaving fullscreen,which the switch clears.
func On_Fullscreen_Toggled(Is_Checked: bool) -> void:
	GameManager.Fullscreen = Is_Checked
	if Is_Checked:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		Change_Resolution(GameManager.Resolution)


# Applies the VSync toggle and saves immediately,so the choice survives even if the player quits without closing the menu.
func On_VSync_Toggled(Is_Checked: bool) -> void:
	GameManager.VSync = Is_Checked
	if Is_Checked:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Save_Game_Settings()


# Maps the drop down's index onto the matching multi-sample level for both the 3D and 2D viewports.
func Change_Anti_Aliasing_Mode(Selected: int) -> void:
	GameManager.Anti_Aliasing_Mode = Selected
	var Viewport_Node: Viewport = get_viewport()
	if Selected == 0:
		Viewport_Node.msaa_3d = Viewport.MSAA_DISABLED
		Viewport_Node.msaa_2d = Viewport.MSAA_DISABLED
	if Selected == 1:
		Viewport_Node.msaa_3d = Viewport.MSAA_2X
		Viewport_Node.msaa_2d = Viewport.MSAA_2X
	if Selected == 2:
		Viewport_Node.msaa_3d = Viewport.MSAA_4X
		Viewport_Node.msaa_2d = Viewport.MSAA_4X
	if Selected == 3:
		Viewport_Node.msaa_3d = Viewport.MSAA_8X
		Viewport_Node.msaa_2d = Viewport.MSAA_8X


# Fills the language drop down from the files in Assets/Languages and hands a choice to the localization autoload, which saves it straight away.
func Build_Language_Drop_Down() -> void:
	Language_Drop_Down.clear()
	var Options: Array[Dictionary] = Localization.Get_Language_Options()
	for Index: int in Options.size():
		Language_Drop_Down.add_item(str(Options[Index]["name"]),Index)
		if str(Options[Index]["code"]) == Localization.Current_Language:
			Language_Drop_Down.select(Index)
	Language_Drop_Down.item_selected.connect(func(Selected: int) -> void:
		if Selected >= 0 && Selected < Options.size():
			Localization.Set_Language(str(Options[Selected]["code"])))
	# Thirty odd languages are taller than the screen,so the popup is capped and scrolls inside that height instead of running off the bottom.
	var Popup: PopupMenu = Language_Drop_Down.get_popup()
	Popup.max_size = Vector2i(480,420)


# Fills the renderer list for the machine the game is running on: DirectX 12 is a Windows driver and Metal is a macOS one,so a Linux, web or mobile player never sees an option their machine has no use for. The first two entries keep the order older saves were written with,so a stored renderer index still means the same thing after an update.
func Build_Renderer_Options() -> void:
	Renderer_Options = [
		{"label": "Vulkan","method": "forward_plus","driver": ""},
		{"label": "OpenGL","method": "gl_compatibility","driver": ""},
	]
	if OS.has_feature("windows"):
		Renderer_Options.append({"label": "DirectX 12","method": "forward_plus","driver": "d3d12"})
	if OS.has_feature("macos"):
		Renderer_Options.append({"label": "Metal","method": "forward_plus","driver": "metal"})
	Renderer_Drop_Down.clear()
	for Option: Dictionary in Renderer_Options:
		Renderer_Drop_Down.add_item(Option["label"])


# Switches the rendering method and driver in the project settings and restarts the game with the matching command line flags,which Godot can only apply on the next launch;inside the editor only a message is printed.
func Change_Renderer_Mode(Index: int) -> void:
	if Index < 0 || Index >= Renderer_Options.size():
		return
	var Option: Dictionary = Renderer_Options[Index]
	var Rendering_Method: String = Option["method"]
	var Rendering_Driver: String = Option["driver"]
	ProjectSettings.set_setting("rendering/renderer/rendering_method",Rendering_Method)
	ProjectSettings.set_setting("rendering/renderer/rendering_method.mobile",Rendering_Method)
	Save_Game_Settings()
	# In the editor the restart trick does not work,so it just says so and leaves the choice saved for the next run.
	if OS.has_feature("editor"):
		print("Renderer changes require an exported build to restart automatically.")
		return
	# Both flags are stripped before the new ones are added,so switching between Vulkan, DirectX, Metal and OpenGL never stacks a stale driver onto the next launch.
	var Arguments: PackedStringArray = OS.get_cmdline_args()
	for Argument: int in range(Arguments.size() - 1,-1,-1):
		if Arguments[Argument].begins_with("--rendering-method") || Arguments[Argument].begins_with("--rendering-driver"):
			Arguments.remove_at(Argument)
	Arguments.append("--rendering-method")
	Arguments.append(Rendering_Method)
	if !Rendering_Driver.is_empty():
		Arguments.append("--rendering-driver")
		Arguments.append(Rendering_Driver)
	OS.set_restart_on_exit(true,Arguments)
	get_tree().quit()


# Handles the resolution drop down by storing the index,applying it and saving.
func On_Resolution_Selected(Index: int) -> void:
	GameManager.Resolution = Index
	Change_Resolution(Index)
	Save_Game_Settings()


# Applies one resolution from the drop down:the window is resized only when not fullscreen,while the 3D render scale is always set from the chosen width against a 1920 base.
func Change_Resolution(Index: int) -> void:
	var Resolution_Name: String = Resolution_Drop_Down.get_item_text(Index)
	if Resolutions.has(Resolution_Name):
		var Target_Size: Vector2i = Resolutions[Resolution_Name]
		GameManager.Resolution = Index
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_size(Target_Size)
		# Scaling the 3D render rather than the window keeps the heads up display crisp while still cutting the pixel load.
		var Base_Width: float = 1920.0
		var Scale_Factor: float = float(Target_Size.x) / Base_Width
		get_viewport().scaling_3d_scale = Scale_Factor
		# Saving is left to the player actions that pick a resolution:applying the loaded one must not touch the file,or the defaults it is applied with land there first.


# Writes just the Settings section of the settings file,reading the file first so the Binds section another screen owns is left untouched.
func Save_Game_Settings() -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load(Save_Path)
	Config.set_value("Settings","Volume",GameManager.Master_Volume)
	Config.set_value("Settings","Sound Effects Volume",GameManager.Sound_Effects_Volume)
	Config.set_value("Settings","Music Volume",GameManager.Music_Volume)
	Config.set_value("Settings","Field Of View",GameManager.Field_Of_View)
	Config.set_value("Settings","Fullscreen",GameManager.Fullscreen)
	Config.set_value("Settings","Frames Per Second Counter",GameManager.Frames_Per_Second_Counter)
	Config.set_value("Settings","Mouse Sensitivity",GameManager.Mouse_Sensitivity)
	Config.set_value("Settings","VSync",GameManager.VSync)
	Config.set_value("Settings","Max Frames Per Second",GameManager.Maximum_Frames_Per_Second)
	Config.set_value("Settings","Toggle Sprint",GameManager.Toggle_Sprint)
	Config.set_value("Settings","Toggle Crouch",GameManager.Toggle_Crouch)
	Config.set_value("Settings","No Shake",GameManager.No_Shake)
	Config.set_value("Settings","No Flash",GameManager.No_Flash)
	Config.set_value("Settings","Speedometer",GameManager.Speedometer)
	Config.set_value("Settings","Minimap",GameManager.Minimap)
	Config.set_value("Settings","Discord Rich Presence",GameManager.Discord_Rich_Presence)
	Config.set_value("Settings","Anti-Aliasing Mode",GameManager.Anti_Aliasing_Mode)
	Config.set_value("Settings","Renderer",GameManager.Renderer)
	Config.set_value("Settings","Resolution",GameManager.Resolution)
	var error: Error = Config.save(Save_Path)
	if error != OK:
		print("Failed to save settings. Error code: ",error)


# Reads the saved settings back,falling back to the shipped defaults when there is no file.
func Load_Game_Settings() -> void:
	var Config: ConfigFile = ConfigFile.new()
	var error: Error = Config.load(Save_Path)
	if error != OK:
		print("No save file found. Using default values.")
		GameManager.Master_Volume = 100
		GameManager.Sound_Effects_Volume = 100
		GameManager.Music_Volume = 100
		GameManager.Field_Of_View = 75.0
		GameManager.Fullscreen = false
		GameManager.Frames_Per_Second_Counter = false
		GameManager.VSync = true
		GameManager.Mouse_Sensitivity = 0.5
		GameManager.Maximum_Frames_Per_Second = 0
		GameManager.Toggle_Sprint = false
		GameManager.Toggle_Crouch = false
		GameManager.No_Shake = false
		GameManager.No_Flash = false
		GameManager.Speedometer = false
		GameManager.Minimap = true
		GameManager.Discord_Rich_Presence = false
		GameManager.Anti_Aliasing_Mode = 0
		GameManager.Renderer = 0
		GameManager.Resolution = 3
	else:
		GameManager.Master_Volume = int(Config.get_value("Settings","Volume",100.0))
		GameManager.Sound_Effects_Volume = int(Config.get_value("Settings","Sound Effects Volume",100.0))
		GameManager.Music_Volume = int(Config.get_value("Settings","Music Volume",100.0))
		GameManager.Field_Of_View = Config.get_value("Settings","Field Of View",75.0)
		GameManager.Fullscreen = Config.get_value("Settings","Fullscreen",false)
		GameManager.Frames_Per_Second_Counter = Config.get_value("Settings","Frames Per Second Counter",false)
		GameManager.VSync = Config.get_value("Settings","VSync",true)
		GameManager.Maximum_Frames_Per_Second = Config.get_value("Settings","Max Frames Per Second",0)
		GameManager.Toggle_Sprint = Config.get_value("Settings","Toggle Sprint",false)
		GameManager.Toggle_Crouch = Config.get_value("Settings","Toggle Crouch",false)
		GameManager.No_Shake = Config.get_value("Settings","No Shake",false)
		GameManager.No_Flash = Config.get_value("Settings","No Flash",false)
		GameManager.Speedometer = Config.get_value("Settings","Speedometer",false)
		GameManager.Minimap = Config.get_value("Settings","Minimap",true)
		GameManager.Discord_Rich_Presence = Config.get_value("Settings","Discord Rich Presence",false)
		GameManager.Anti_Aliasing_Mode = Config.get_value("Settings","Anti-Aliasing Mode",0)
		GameManager.Renderer = Config.get_value("Settings","Renderer",0)
		GameManager.Resolution = Config.get_value("Settings","Resolution",3)
		var Loaded_Mouse_Sensitivity: float = Config.get_value("Settings","Mouse Sensitivity",0.5)
		# A missing or null sensitivity falls back to the default rather than leaving the player unable to look around.
		if Loaded_Mouse_Sensitivity == null:
			GameManager.Mouse_Sensitivity = 0.5
		else:
			GameManager.Mouse_Sensitivity = Loaded_Mouse_Sensitivity
	Apply_Loaded_Settings()


# Pushes the loaded settings onto the controls and the display server,so the sliders,checks and window all match what was saved.
func Apply_Loaded_Settings() -> void:
	Volume_Slider.value = GameManager.Master_Volume
	Sound_Effects_Volume_Slider.value = GameManager.Sound_Effects_Volume
	Music_Volume_Slider.value = GameManager.Music_Volume
	Field_Of_View_Slider.value = GameManager.Field_Of_View
	Fullscreen_Check.button_pressed = GameManager.Fullscreen
	Frames_Per_Second_Check.button_pressed = GameManager.Frames_Per_Second_Counter
	Mouse_Sensitivity_Number.value = GameManager.Mouse_Sensitivity
	VSync_Check.button_pressed = GameManager.VSync
	Force_Monogram_Check.button_pressed = Localization.Force_Monogram_Font
	Frames_Per_Second_Lock_Number.value = GameManager.Maximum_Frames_Per_Second
	Toggle_Sprint_Check.button_pressed = GameManager.Toggle_Sprint
	Toggle_Crouch_Check.button_pressed = GameManager.Toggle_Crouch
	No_Shake_Check.button_pressed = GameManager.No_Shake
	No_Flash_Check.button_pressed = GameManager.No_Flash
	Speedometer_Check.button_pressed = GameManager.Speedometer
	Minimap_Check.button_pressed = GameManager.Minimap
	Discord_Rich_Presence_Check.button_pressed = GameManager.Discord_Rich_Presence
	Anti_Aliasing_Drop_Down.selected = GameManager.Anti_Aliasing_Mode
	# A renderer saved on another platform can point past this machine's shorter list,so it falls back to Vulkan.
	if GameManager.Renderer < 0 || GameManager.Renderer >= Renderer_Drop_Down.item_count:
		GameManager.Renderer = 0
	Renderer_Drop_Down.selected = GameManager.Renderer
	# Guarded because a saved resolution index from an older build could be past the end of the current list.
	if GameManager.Resolution >= 0 && GameManager.Resolution < Resolution_Drop_Down.item_count:
		Resolution_Drop_Down.selected = GameManager.Resolution
	if GameManager.Fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	if GameManager.VSync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = GameManager.Maximum_Frames_Per_Second
	Change_Anti_Aliasing_Mode(GameManager.Anti_Aliasing_Mode)
	Change_Resolution(GameManager.Resolution)
