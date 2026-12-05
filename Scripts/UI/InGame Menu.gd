# ============================================================================
#  InGame Menu
# ----------------------------------------------------------------------------
# The in-game menu: pauses and resumes the game, drives the game menu's buttons and shows the settings, bindings and mods screens.
#
# Those screens live in their own scripts, so this one only opens them, hides the heads up display behind them and reacts to the signals they emit.
# ============================================================================

extends Control
class_name InGameMenu

# Nodes
@onready var Settings: Control = $Settings
@onready var Binds: Control = $Settings/Binds
@onready var Main: Control = $Main
@onready var Resume: Button = $Main/Resume
@onready var Settings_Button: Button = $'Main/Settings Button'
@onready var Mods_Button: Button = $Main/Mods
@onready var Quit: Button = $Main/Quit
@onready var Back_To_Menu: Button = $"Main/Back To Menu"
@onready var Mods: Control = $Mods
@onready var Mods_Back: Button = $Mods/Back
# The Died overlay belongs to the stage scene,not this menu,so it is looked up softly and may be absent in menus that do not have one.
@onready var Died: Control = get_node_or_null("../Died")

# Wires the whole menu up:the settings and bindings screens are brought back to the saved values and every game menu button is connected.
func _ready() -> void:
	# PROCESS_MODE_ALWAYS keeps the menu working while the tree is paused,which is exactly when it is needed.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.Load_Game_Settings()
	Binds.Load_Binds()
	# The bindings screen tells the menu whether it was opened from here or from the settings page,so leaving it comes back to the right screen.
	Binds.Closed.connect(On_Binds_Closed)
	Settings.Request_Bindings.connect(Open_Binds_From_Settings)
	Settings.Closed.connect(On_Settings_Closed)
	Settings_Button.pressed.connect(func(): 
		Settings.visible = true
		Main.hide())
	Mods_Button.pressed.connect(func(): Mods.Open())
	Mods_Back.pressed.connect(func(): Mods.Close())
	Quit.pressed.connect(func(): get_tree().quit())
	Resume.pressed.connect(Paused_By_Player_Resume)
	Back_To_Menu.pressed.connect(func():
		get_tree().paused = false
		Lobby.Reset_Multiplayer()
		LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")
	)
	Mods.hide()

# Handles the Exit key as the universal back button:bindings back to settings,both screens back to the game menu and then unpause;ignored while a bind is being remapped or the death overlay is up.
func _unhandled_input(Event: InputEvent) -> void:
	if Event.is_action_pressed("Exit") && !Event.is_echo() && (Died == null || !Died.visible):
		get_viewport().set_input_as_handled()
		Handle_Exit()

# Steps the menu back one level on the Exit key:the bindings screen,then the settings page,then the mods screen,and finally pauses or resumes;the scene's own input handler calls this so both agree on the order.
func Handle_Exit() -> void:
	if Binds.Remapping():
		return
	if get_tree().paused:
		if Binds.visible:
			Binds.Leave()
		elif Settings.visible:
			Settings.Leave()
		elif Mods.visible:
			Mods.Close()
		else:
			Paused_By_Player_Resume()
	else:
		Paused_By_Player()

# Turns a waiting bind button's next key or mouse press into a new binding,which the bindings screen owns.
func _input(Event: InputEvent) -> void:
	if Binds.Remapping() && Binds.Handle_Remap_Input(Event):
		get_viewport().set_input_as_handled()

# Pauses the game and shows the game menu page,freeing the mouse and hiding the heads up display;in a network game the tree is not paused,because a client pausing locally would desync the match.
func Paused_By_Player() -> void:
	Settings.Save_Game_Settings()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Setup_Cursor()
	var Main_Node: Node = get_tree().current_scene
	if Main_Node && Main_Node.has_method("Set_Heads_Up_Display_Visibility"):
		Main_Node.Set_Heads_Up_Display_Visibility(false)
	Show_Game_Menu_Page()
	Lobby.In_Game_Menu_Open = true
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		get_tree().paused = true

# Hides the menu and returns control to the player,recapturing the mouse and showing the heads up display again;like Paused_By_Player the tree only unpauses in a single-player game.
func Paused_By_Player_Resume() -> void:
	Settings.Save_Game_Settings()
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var Main_Node: Node = get_tree().current_scene
	if Main_Node && Main_Node.has_method("Set_Heads_Up_Display_Visibility"):
		Main_Node.Set_Heads_Up_Display_Visibility(true)
	Show_Game_Menu_Page()
	Lobby.In_Game_Menu_Open = false
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		get_tree().paused = false

# Puts the menu back on its main page with the settings,bindings and mods screens all closed,which the pause and resume paths both start from.
func Show_Game_Menu_Page() -> void:
	Binds.hide()
	Settings.hide()
	Mods.hide()
	Main.visible = true

# Makes the system cursor visible,so the player can click the menu after the mouse was captured by the game.
func Setup_Cursor() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# Opens the bindings screen from the game menu's Keys button,so leaving it returns here rather than to the settings page;the Settings node must be shown for its Binds child to be visible,so its own page is hidden.
func Open_Binds_From_Game_Menu() -> void:
	Settings.visible = true
	Settings.Hide_Main_Page()
	Binds.Open_From_Game_Menu()

# Opens the bindings screen from the settings page,so leaving it comes back to the settings page;the settings page is hidden behind the binds list and put back when the binds are left.
func Open_Binds_From_Settings() -> void:
	Settings.Hide_Main_Page()
	Binds.Open_From_Settings()

# Puts the settings page back together when the bindings screen is left,and drops the whole settings screen when the bindings were opened from the game menu,so Escape and Back both land where the player came from.
func On_Binds_Closed(Return_To_Game_Menu: bool) -> void:
	if Return_To_Game_Menu:
		Settings.visible = false
	else:
		Settings.visible = true
		Settings.Show_Main_Page()

# Puts the game menu's own buttons back when the settings page is left.
func On_Settings_Closed() -> void:
	Main.visible = true

# Saves the settings through the settings page,for callers outside this menu such as the scene's fullscreen shortcut.
func Save_Settings() -> void:
	Settings.Save_Game_Settings()

# Re-applies the saved settings to the controls and the window,for callers outside this menu.
func Apply_Settings() -> void:
	Settings.Apply_Loaded_Settings()

# Applies one resolution through the settings page,for callers outside this menu.
func Change_Resolution(Index: int) -> void:
	Settings.Change_Resolution(Index)
