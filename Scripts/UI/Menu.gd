# ============================================================================
#  Menu
# ----------------------------------------------------------------------------
# Runs the main menu: handles the command line, resets a leftover multiplayer session, drives the settings, binds, multiplayer, credits, mods and stage select screens, and plays the music.
#
# Those screens live in their own scripts, so this one only opens and hides them, swaps music with the current page and reacts to the signals they emit.
# ============================================================================

extends Control
class_name Menu

# Nodes
@onready var Settings: Control = $Settings
@onready var Binds: Control = $Settings/Binds
@onready var Settings_Button: Button = $'Main/Settings Button'
@onready var Main_Binds_Button: Button = $"Main/Binds Button"
@onready var Credits: Control = $Credits
@onready var Start: Button = $Main/Start
@onready var Stages: Button = $Main/Stages
@onready var Credits_Button: Button = $"Main/Credits Button"
@onready var Quit: Button = $Main/Quit
@onready var Frames_Per_Second_Counter: Label = $"Main/Frames Per Second Counter"
@onready var Credits_Back: Button = $Credits/Back
@onready var Version: Label = $Main/Version
@onready var Music_1: AudioStreamPlayer = $"Music/1"
@onready var Music_2: AudioStreamPlayer = $"Music/2"
@onready var Music_3: AudioStreamPlayer = $"Music/3"
@onready var Music_4: AudioStreamPlayer = $"Music/4"
@onready var Music_5: AudioStreamPlayer = $"Music/5"
@onready var Music_6: AudioStreamPlayer = $"Music/6"
@onready var Music_7: AudioStreamPlayer = $"Music/7"
@onready var Music_8: AudioStreamPlayer = $"Music/8"
@onready var Music_9: AudioStreamPlayer = $"Music/9"
@onready var Music_10: AudioStreamPlayer = $"Music/10"
@onready var Music_11: AudioStreamPlayer = $"Music/11"
# The tracks the random pick chooses between when a song finishes.
@onready var Music: Array = [
	Music_1,
	Music_2,
	Music_3,
	Music_4,
	Music_5,
	Music_6,
	Music_7,
	Music_8,
	Music_9,
	Music_10,
	Music_11,
]
@onready var Multiplayer_Button: Button = $"Main/Multiplayer Button"
@onready var Multiplayer_Screen: Control = $Multiplayer
@onready var Multiplayer_Back: Button = $"Multiplayer/Back"
@onready var Stages_Select: Control = $"Stage Select"
@onready var Mods_Button: Button = $Main/Mods
@onready var Mods: Control = $Mods
@onready var Mods_Back: Button = $Mods/Back

# Misc Variables
var Current_Song: AudioStreamPlayer = null


# Builds the menu up:it handles the command line,leaves for the server scene when this process is a dedicated server,resets any leftover multiplayer session,loads the saved settings and bindings and wires every menu button.
func _ready() -> void:
	Handle_Global_Command_Line()
	# A dedicated server has no menu,so it leaves for the server scene before anything is built.
	if OS.has_feature("dedicated_server") || OS.get_cmdline_user_args().has("--dedicated") || OS.get_cmdline_args().has("--dedicated"):
		LoadingScreen.Load_Scene.call_deferred("res://Scenes/Server.tscn")
		return
	Lobby.Reset_Multiplayer()
	Setup_Cursor()
	# The settings screen owns the frames per second counter label,even though it lives here in the menu scene.
	Settings.Frames_Per_Second_Counter = Frames_Per_Second_Counter
	Settings.Load_Game_Settings()
	Binds.Load_Binds()
	# The binds screen tells the menu whether it was opened from here or from the settings page,so leaving it comes back to the right screen.
	Binds.Closed.connect(On_Binds_Closed)
	Settings.Request_Bindings.connect(Open_Binds_From_Settings)
	Settings.Closed.connect(func(): Settings.visible = false)
	Settings_Button.pressed.connect(func(): Settings.visible = true)
	Credits_Button.pressed.connect(func(): Credits.visible = true)
	Credits_Back.pressed.connect(func(): Credits.hide())
	Quit.pressed.connect(func(): get_tree().quit())
	Start.pressed.connect(func(): LoadingScreen.Load_Scene("res://Scenes/Main.tscn"))
	Stages.pressed.connect(func(): Stages_Select.visible = true)
	Main_Binds_Button.pressed.connect(Open_Binds_From_Main_Menu)
	Multiplayer_Button.pressed.connect(func():
		Multiplayer_Screen.visible = true
		Lobby.Start_Menu_Presence()
	)
	Multiplayer_Back.pressed.connect(func():
		Multiplayer_Screen.visible = false
		Lobby.Reset_Multiplayer()
		Lobby.Stop_Menu_Presence()
	)
	Mods_Button.pressed.connect(func(): Mods.Open())
	Mods_Back.pressed.connect(func(): Mods.Close())
	Version.text = "Version:" + str(ProjectSettings.get_setting("application/config/version"))
	var Random_Song: AudioStreamPlayer = Music.pick_random()
	Play_Song_With_Fade(Random_Song,2.0)
	for Song: AudioStreamPlayer in Music:
		Song.finished.connect(func():
			# Re-picks until a different track comes up so the same song never plays twice in a row.
			var Next_Song: AudioStreamPlayer = Music.pick_random()
			while Next_Song == Current_Song && Music.size() > 1:
				Next_Song = Music.pick_random()
			Play_Song_With_Fade(Next_Song,2.0)
		)
	# A command line that asked for multiplayer opens that screen straight away.
	if Multiplayer_Screen.Handle_Command_Line():
		Multiplayer_Screen.visible = true


# Stops every track at teardown:Godot reports a still-playing song as a leaked instance and a resource still in use,which is two console red lines for nothing;the scene is being freed anyway so stopping costs nothing.
func _exit_tree() -> void:
	Lobby.Stop_Menu_Presence()
	for Song: AudioStreamPlayer in Music:
		if Song:
			Song.stop()


# Escape backs out of the topmost open screen one level at a time and drops the multiplayer session when it leaves the multiplayer screen;while a bind is being remapped the key belongs to the remap and never to this.
func _unhandled_input(Event: InputEvent) -> void:
	if Event.is_action_pressed("Exit") && !Event.is_echo() && !Binds.Remapping():
		get_viewport().set_input_as_handled()
		if Binds.visible:
			Binds.Leave()
		elif Settings.visible:
			Settings.Leave()
		elif Credits.visible:
			Credits.hide()
		elif Multiplayer_Screen.visible:
			Multiplayer_Screen.visible = false
			Lobby.Reset_Multiplayer()
			Lobby.Stop_Menu_Presence()
		elif Stages_Select.visible:
			Stages_Select.visible = false
		elif Mods.visible:
			Mods.visible = false


# The fullscreen shortcut toggles the window through the settings screen,while a waiting bind button turns any other key or mouse button into a new binding.
func _input(Event: InputEvent) -> void:
	if Event.is_action_pressed("Fullscreen"):
		Settings.Toggle_Fullscreen_From_Shortcut()
		get_viewport().set_input_as_handled()
		Settings.Save_Game_Settings()
		Settings.Apply_Loaded_Settings()
		return
	if Binds.Remapping() && Binds.Handle_Remap_Input(Event):
		get_viewport().set_input_as_handled()


# The menu needs the normal cursor back,unlike the game scenes which capture the mouse.
func Setup_Cursor() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# Opens the binds screen from the main menu,so leaving it comes straight back here rather than to the settings page;the Settings node must be shown for its Binds child to be visible,so its own page is hidden.
func Open_Binds_From_Main_Menu() -> void:
	Settings.visible = true
	Settings.Hide_Main_Page()
	Binds.Open_From_Main_Menu()


# Opens the binds screen from the settings page,so leaving it comes back to the settings screen;the settings page is hidden behind the binds list and put back when the binds are left.
func Open_Binds_From_Settings() -> void:
	Settings.Hide_Main_Page()
	Binds.Open_From_Settings()


# Puts the settings page back together when the binds screen is left,and drops the whole settings screen when the binds were opened from the main menu,so Escape and Back both land where the player came from.
func On_Binds_Closed(Return_To_Main_Menu: bool) -> void:
	if Return_To_Main_Menu:
		Settings.visible = false
	else:
		Settings.visible = true
		Settings.Show_Main_Page()


# Crossfades to the next track by fading the current one out and the new one in from silence,so a track change never cuts.
func Play_Song_With_Fade(Next_Song: AudioStreamPlayer,Fade_Duration: float = 1.5) -> void:
	var Target_Decibels: float = GameManager.Get_Music_Volume_Decibels()
	if Current_Song && Current_Song != Next_Song && Current_Song.playing:
		var Fade_Out_Tween: Tween = create_tween()
		Fade_Out_Tween.tween_property(Current_Song,"volume_db",-80.0,Fade_Duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		Fade_Out_Tween.tween_callback(Current_Song.stop)
	Current_Song = Next_Song
	# -80 decibels is effectively silence,so the track starts from nothing and only the fade in is heard.
	Current_Song.volume_db = -80.0
	Current_Song.play()
	var Fade_In_Tween: Tween = create_tween()
	Fade_In_Tween.tween_property(Current_Song,"volume_db",Target_Decibels,Fade_Duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


# Reads --width,-w,--height,-h,--fullscreen and --windowed out of the command line so the window is already right when the menu appears.
func Handle_Global_Command_Line() -> void:
	var Arguments: PackedStringArray = OS.get_cmdline_user_args()
	for Argument: String in OS.get_cmdline_args():
		if !Arguments.has(Argument):
			Arguments.append(Argument)
	var Target_Width: int = 0
	var Target_Height: int = 0
	var Width_Index: int = Arguments.find("--width")
	if Width_Index < 0:
		Width_Index = Arguments.find("-w")
	if Width_Index >= 0 && Width_Index + 1 < Arguments.size() && Arguments[Width_Index + 1].is_valid_int():
		Target_Width = Arguments[Width_Index + 1].to_int()
	# TODO: -h doubles as the usual help flag in other tools;pick a different short flag before something else grows a --help this would swallow.
	var Height_Index: int = Arguments.find("--height")
	if Height_Index < 0:
		Height_Index = Arguments.find("-h")
	if Height_Index >= 0 && Height_Index + 1 < Arguments.size() && Arguments[Height_Index + 1].is_valid_int():
		Target_Height = Arguments[Height_Index + 1].to_int()
	if Target_Width > 0 && Target_Height > 0:
		DisplayServer.window_set_size(Vector2i(Target_Width,Target_Height))
	elif Target_Width > 0:
		var Current_Size: Vector2i = DisplayServer.window_get_size()
		DisplayServer.window_set_size(Vector2i(Target_Width,Current_Size.y))
	elif Target_Height > 0:
		var Current_Size: Vector2i = DisplayServer.window_get_size()
		DisplayServer.window_set_size(Vector2i(Current_Size.x,Target_Height))
	if Arguments.has("--fullscreen"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif Arguments.has("--windowed"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
