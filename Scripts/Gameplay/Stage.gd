# ============================================================================
#  Stage
# ----------------------------------------------------------------------------
# Runs one stage scene: the hub where every run starts, the arena, the win shaft, the results screen and the in-stage chat, music and multiplayer plumbing.
#
# The hub door opens on approach and seals the run behind the player, the win trigger ends it, and stage progress and records are handed to the Game Manager when the results board is built.
# ============================================================================

extends Node3D
class_name Stage

@onready var Spawn_Marker: Marker3D = $"Hub/Spawn Marker"
@onready var Door_Body: StaticBody3D = $Hub/Door
@onready var Door_Collision: CollisionShape3D = $"Hub/Door/Collision Shape"
@onready var Door_Trigger: Area3D = $"Hub/Door Trigger"
@onready var Door_Close_Trigger: Area3D = $"Hub/Door Close Trigger"
@onready var Hub_Tunnel: CSGCombiner3D = $"Hub/Tunnel"
@onready var Tunnel_Cover: StaticBody3D = $"Hub/Tunnel Cover"
@onready var Win_Area_Tunnel: CSGCombiner3D = $"Win Area/Tunnel"
@onready var Win_Trigger: Area3D = $"Win Area/Win Trigger"
@onready var Win_Shaft: CSGCylinder3D = $"Win Area/Tunnel/Inner"
@onready var Stage_Label: Label = $"User Interface Layer/Stage Label"
@onready var Results_Panel: Control = $"User Interface Layer/Results"
@onready var Stage_Geometry: Node3D = $"Arena/Stage Geometry"
@onready var Navigation_Region: NavigationRegion3D = $"Arena/Navigation Region"
@onready var Stage_Heads_Up_Display: Control = $"User Interface Layer/Stage Heads Up Display"
@onready var Frames_Per_Second_Counter: Label = $"User Interface Layer/Stage Heads Up Display/Frames Per Second Counter"
@onready var Chat_Log: RichTextLabel = $"User Interface Layer/Stage Heads Up Display/Chat Log"
@onready var Chat_Input: LineEdit = $"User Interface Layer/Stage Heads Up Display/Chat Input"
@onready var Command_Suggestions: PopupPanel = $"User Interface Layer/Stage Heads Up Display/Command Suggestions"
@onready var Suggestion_List: ItemList = $"User Interface Layer/Stage Heads Up Display/Command Suggestions/Suggestion List"
@onready var Stage_Menu: Control = $"User Interface Layer/InGame Menu"
@onready var Emoji_Button: Button = $"User Interface Layer/Stage Heads Up Display/Emoji Button"
@onready var Emoji_Popup: PopupPanel = $"User Interface Layer/Stage Heads Up Display/Emoji Popup"
@onready var Emoji_Grid: GridContainer = $"User Interface Layer/Stage Heads Up Display/Emoji Popup/Emoji Grid"
# The eleven tracks the random pick chooses between when a song finishes.
@onready var Music_Player_List: Array[AudioStreamPlayer] = [
	$"Music/1",$"Music/2",$"Music/3",$"Music/4",$"Music/5",
	$"Music/6",$"Music/7",$"Music/8",$"Music/9",$"Music/10",$"Music/11",
]
@onready var Retry_Button: Button = $"User Interface Layer/Results/Buttons/Retry"
@onready var Quit_Button: Button = $"User Interface Layer/Results/Buttons/Quit"
@onready var Back_To_Menu_Button: Button = $"User Interface Layer/Results/Buttons/Back To Menu"
@onready var Continue_Button: Button = $"User Interface Layer/Results/Buttons/Continue"
@onready var Results_Title_Label: Label = $"User Interface Layer/Results/Title"
@onready var Results_Kills_Label: Label = $"User Interface Layer/Results/Stats/Kills Label"
@onready var Results_Time_Label: Label = $"User Interface Layer/Results/Stats/Time Label"
@onready var Results_Damage_Label: Label = $"User Interface Layer/Results/Stats/Damage Label"
@onready var Results_Rank_Label: Label = $"User Interface Layer/Results/Rank"
@onready var Died_Panel: Control = $"User Interface Layer/Died"
@onready var Died_Retry_Button: Button = $"User Interface Layer/Died/Retry"
@onready var Died_Back_Button: Button = $"User Interface Layer/Died/Return To Menu"
@onready var Died_Quit_Button: Button = $"User Interface Layer/Died/Quit"
@onready var Died_Music: AudioStreamPlayer = $"Music/Died"

@export var Recent_Chat_Count: int = 5
@export var Player_Scene: PackedScene = preload("res://Scenes/Gameplay/Player.tscn")
@export var Chat_Display_Time: float = 5.0
@export var Chat_Fade_Duration: float = 1.0
@export var Emoji_Columns: int = 8
@export var Emoji_Cell_Size: Vector2 = Vector2(36,36)
# The enemies walk on a navigation mesh and stages only exist at load time,so nothing is baked in the editor:these are the bake dimensions,a body wide enough to turn a corner in and short enough for anything the player fits through.
@export var Navigation_Agent_Radius: float = 0.5
@export var Navigation_Agent_Height: float = 2.0
@export var Navigation_Agent_Climb: float = 0.5
@export var Navigation_Cell_Size: float = 0.25
@export var Navigation_Cell_Height: float = 0.25

# How far above the world origin a custom stage starts the player:constructive solid geometry collision is built the frame after the shape enters the tree,so dropping them in from a little height lands them on the floor instead of through it.
@export var Custom_Stage_Spawn_Height: Vector3 = Vector3(0.0,2.0,0.0)
# Ceiling on how long the results wait for the win shaft landing,so a player who never falls cannot hold them back forever.
@export var Win_Drop_Wait_Limit: float = 12.0
# TODO: Both thresholds are hardcoded to the current stage layout;read them from markers in the scene so a new stage cannot silently break the door closing and the win.
@export var Win_Entrance_Z_Position: float = -74.0
@export var Door_Close_Z_Position: float = -13.0
@export var Win_Glide_Speed: float = 7.0
@export var Win_Glide_Stop_Distance: float = 0.75
# States
var Falling_In: bool = true
var In_Hub: bool = false
var Door_Opening: bool = false
var Stage_Active: bool = false
var Win_Tunnel: bool = false
var Results: bool = false
var Current_Phase: String = ""

var Stage_Timer: float = 0.0
var Current_Stage_Key: String = ""
# True when the stage came from a mod rather than the campaign,which is what takes the shipped hub and finish out of the run.
var Is_Custom_Stage: bool = false
var Player: CharacterBody3D = null
var Local_Player: CharacterBody3D = null
var Players: Dictionary = {}
var In_Multiplayer: bool = false
var Enemies_Alive: int = 0
var Door_Opened: bool = false
var Door_Closed: bool = false
var Tunnel_Cover_Closed: bool = false
var Tunnel_Landed: bool = false
var Stage_Scene_Loaded: bool = false
var Damage_Taken: int = 0
var Last_Run_Record_Results: Dictionary = {}
var Previous_Record_Results: Dictionary = {}
# The glide carries the player towards the win shaft at this speed and lets go once they are close enough for the shaft to catch them.
var Win_Glide_Active: bool = false
var Local_Death_Handled: bool = false
var Current_Song: AudioStreamPlayer = null
var Chat_History: Array[String] = []
var Chat_History_Index: int = 0
var Suggestion_Index: int = 0
var Display_Start_Index: int = 0
var Chat_Display_Cooldown: float = 0.0
var Emoji_Popup_Size: Vector2i = Vector2i(0,0)

# Switches the stage to New_Phase,keeps every phase flag in step with it and tells the mod API about the change so it can react,but only when the phase actually changed.
func Set_Phase(New_Phase: String) -> void:
	var Phase_Changed: bool = New_Phase != Current_Phase
	Falling_In = New_Phase == "Falling_In"
	In_Hub = New_Phase == "In_Hub"
	Door_Opening = New_Phase == "Door_Opening"
	Stage_Active = New_Phase == "Stage_Active"
	Win_Tunnel = New_Phase == "Win_Tunnel"
	Results = New_Phase == "Results"
	Current_Phase = New_Phase
	if Phase_Changed:
		MovementAPI.Dispatch("Stage_Phase_Changed",[Current_Stage_Key,New_Phase])

# Builds the stage up at run time:loads the stage file,registers the enemies,spawns the player or every multiplayer player,builds the tunnel collisions,bakes the navigation mesh,wires the music and the chat,announces the stage as loaded.
func _ready() -> void:
	Current_Stage_Key = GameManager.Current_Stage
	Is_Custom_Stage = GameManager.Get_Custom_Stage(Current_Stage_Key) != null
	# Anything other than an ENet peer is the offline game,so this one flag picks between the two paths everywhere below.
	In_Multiplayer = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	GameManager.Reset_Run_Stats()
	Lobby.Chat_Open = false
	Lobby.In_Game_Menu_Open = false
	Stage_Label.visible = false
	Results_Panel.visible = false
	Died_Panel.visible = false
	Setup_Results_Buttons()
	Setup_Died_Buttons()
	Door_Trigger.body_entered.connect(On_Door_Trigger_Enter)
	Door_Close_Trigger.body_entered.connect(On_Door_Close_Trigger_Enter)
	Win_Trigger.body_entered.connect(On_Win_Trigger_Enter)
	Command_Suggestions.wrap_controls = true
	if Is_Custom_Stage:
		Setup_Custom_Stage()
	Load_Stage_Content()
	Register_Enemies()
	if In_Multiplayer:
		Spawn_Multiplayer_Players.call_deferred()
	else:
		Spawn_Player()
	if !Is_Custom_Stage:
		Build_Tunnel_Collisions()
	Enable_Heads_Up_Display.call_deferred()
	Setup_Music()
	Lobby.Chat_Changed.connect(Update_Chat)
	Chat_Log.scroll_following = true
	Chat_Input.text_submitted.connect(On_Chat_Submitted)
	Chat_Input.text_changed.connect(On_Chat_Text_Changed)
	Chat_Input.gui_input.connect(On_Chat_Input)
	Suggestion_List.item_clicked.connect(On_Suggestion_Selected)
	Emoji_Button.pressed.connect(Toggle_Emoji_Popup)
	Populate_Emoji_Grid()
	Chat_Log.visible = true
	# Only messages that arrive from now on are shown,so the stage does not open with the lobby's older history in its log.
	Display_Start_Index = Lobby.Chat_Log.size()
	Update_Chat()
	MovementAPI.Dispatch("Stage_Loaded",[Current_Stage_Key])
	# A custom stage has no drop and no door to walk through,so the run is live from the first frame instead of starting in the hub.
	if Is_Custom_Stage:
		Set_Phase("Stage_Active")
		MovementAPI.Dispatch("Stage_Started",[Current_Stage_Key])
	else:
		Falling_In = true
	MovementAPI.Dispatch("Run_Started",[])
	Show_Stage_Name.call_deferred()

# Opens and closes the chat from the Chat and Exit actions:unhandled input means keys typed into the chat field never toggle it,echo repeats are ignored and the input is marked handled so nothing else reacts.
func _unhandled_input(Event: InputEvent) -> void:
	if Event.is_action_pressed("Chat") && !Event.is_echo() && !get_tree().paused && !Lobby.Chat_Open:
		get_viewport().set_input_as_handled()
		Toggle_Chat()
	elif Event.is_action_pressed("Exit") && !Event.is_echo() && Lobby.Chat_Open:
		get_viewport().set_input_as_handled()
		Toggle_Chat()

# Drives the phase machine every physics frame:locks movement during the drop and the win glide,advances the run timer while it is active,closes the door and finishes the stage on their thresholds and shuts the tunnel cover on landing.
func _physics_process(Delta: float) -> void:
	# Only the body this peer controls drives the phases:another peer's landing must not move this one through them.
	var Lock_Target: CharacterBody3D = Local_Player if In_Multiplayer else Player
	if Lock_Target != null:
		Lock_Target.Movement_Locked = Falling_In || Win_Tunnel
	if Win_Tunnel && Win_Glide_Active:
		Glide_Into_Win_Shaft(Delta)
	var Floor_Target: CharacterBody3D = Local_Player if In_Multiplayer else Player
	if Falling_In || In_Hub:
		if Floor_Target != null && Falling_In && Floor_Target.is_on_floor():
			Set_Phase("In_Hub")
			Tunnel_Landed = true
	elif Stage_Active:
		# The mod API can scale how fast the run timer counts,so a mod can slow a run down without touching the timer itself.
		Stage_Timer += Delta * MovementAPI.Modify_Float("Stage_Time_Scale",1.0)
		GameManager.Elapsed_Time = Stage_Timer
		var Controlled_Player: CharacterBody3D = Local_Player if In_Multiplayer else Player
		if Controlled_Player != null && is_instance_valid(Controlled_Player):
			if Door_Opened && !Door_Closed && Controlled_Player.global_position.z <= Door_Close_Z_Position:
				Close_Door()
			# A custom stage has no finish,so walking past where the shipped one would be must not end the run.
			if !Is_Custom_Stage && Enemies_Alive <= 0 && Controlled_Player.global_position.z <= Win_Entrance_Z_Position:
				On_Stage_Completed()
	if Tunnel_Landed && !Tunnel_Cover_Closed:
		# The cover drops the moment the landing is registered,not once the player has walked away from the shaft:standing on the spot you fell in does not leave the way back up open.
		Close_Tunnel_Cover()

# Per frame housekeeping:applies the music volume,keeps the frames per second counter in step,raises the death panel when the controlled player's health runs out and fades the chat log once its display time has passed.
func _process(Delta: float) -> void:
	for Song: AudioStreamPlayer in Music_Player_List:
		Song.volume_db = GameManager.Get_Music_Volume_Decibels()
	if Frames_Per_Second_Counter:
		Frames_Per_Second_Counter.visible = GameManager.Frames_Per_Second_Counter && !Lobby.In_Game_Menu_Open
		if GameManager.Frames_Per_Second_Counter:
			Frames_Per_Second_Counter.text = "FPS:" + str(int(Engine.get_frames_per_second()))
	var Death_Target: CharacterBody3D = Local_Player if In_Multiplayer else Player
	# Not every candidate body is guaranteed to carry health,so the property is checked before it is read.
	if Death_Target != null && is_instance_valid(Death_Target) && !Died_Panel.visible && !Results && !Win_Tunnel:
		if "Health" in Death_Target && float(Death_Target.Health) <= 0.0:
			Show_Died(Death_Target)
	# The cooldown keeps a fresh message readable for its full display time before the fade over the fade duration starts.
	if !Lobby.Chat_Open && !Chat_Log.text.is_empty():
		if Chat_Display_Cooldown > 0.0:
			Chat_Display_Cooldown -= Delta
		elif Chat_Log.modulate.a > 0.0:
			Chat_Log.modulate.a = maxf(0.0,Chat_Log.modulate.a - Delta / Chat_Fade_Duration)

# Raises the death panel for the local player exactly once:it flags the run as failed for the mod API,marks the player dead,swaps the music for the death theme and hides the player's heads up display so it cannot sit on top of the panel.
func Show_Died(Death_Target: CharacterBody3D) -> void:
	if Local_Death_Handled || Died_Panel.visible:
		return
	Local_Death_Handled = true
	MovementAPI.Dispatch("Stage_Failed",[Current_Stage_Key])
	GameManager.Player_Dead = true
	Died_Panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for Song: AudioStreamPlayer in Music_Player_List:
		Song.stop()
	if Current_Song != null && Current_Song.playing:
		Current_Song.stop()
	if Died_Music:
		Play_Song_With_Fade(Died_Music,0.5)
	if is_instance_valid(Death_Target) && Death_Target.has_node("Heads Up Display"):
		var Heads_Up_Display_Node: Control = Death_Target.get_node("Heads Up Display") as Control
		Heads_Up_Display_Node.visible = false

# Wires the death panel's buttons:retry restarts the stage,return to menu drops the multiplayer connection before going back to the menu scene and quit closes the game.
func Setup_Died_Buttons() -> void:
	Died_Retry_Button.pressed.connect(On_Died_Retry_Pressed)
	Died_Back_Button.pressed.connect(func():
		Lobby.Reset_Multiplayer()
		var Scene_Tree: SceneTree = get_tree()
		if Scene_Tree != null:
			LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")
	)
	Died_Quit_Button.pressed.connect(func():
		var Scene_Tree: SceneTree = get_tree()
		if Scene_Tree != null:
			Scene_Tree.quit()
	)

# Clears the run statistics and reloads the stage scene,which starts the run over from the spawn marker.
func On_Died_Retry_Pressed() -> void:
	GameManager.Reset_Run_Stats()
	LoadingScreen.Reload_Scene()


# Takes the shipped hub and finish out of the run for a stage a mod adds:the map is the whole stage,so its own floor is what the player stands on and there is nothing to fall into or reach.
func Setup_Custom_Stage() -> void:
	for Node_Path: String in ["Hub","Win Area","Arena/Arena Floor"]:
		var Piece: Node = get_node_or_null(Node_Path)
		if Piece != null:
			Piece.free()


# Where a run starts:a campaign stage drops the player into the hub,while a custom stage has no hub and puts them over the world origin instead,high enough that the map's floor has collision by the time they land on it.
func Get_Spawn_Position() -> Vector3:
	if Is_Custom_Stage:
		return Custom_Stage_Spawn_Height
	return Spawn_Marker.global_position


# Spawns the single player body at the stage's spawn point and puts it into stage mode,which switches off the open world tools like the throwables and makes its damage report back to this script.
func Spawn_Player() -> void:
	Player = Player_Scene.instantiate()
	Player.name = "Player"
	add_child(Player)
	Player.global_position = Get_Spawn_Position()
	if Player.has_method("Enable_Stage_Mode"):
		Player.Enable_Stage_Mode()

# The server asks for a body for every peer,peer 1 being the host's own player,skipping anyone who already has one waiting.
func Spawn_Multiplayer_Players() -> void:
	if !multiplayer.is_server():
		return
	if !Lobby.Waiting_Players.has(1):
		Spawn_Multiplayer_Player.rpc(1)
	for Player_Identifier: int in multiplayer.get_peers():
		if !Lobby.Waiting_Players.has(Player_Identifier):
			Spawn_Multiplayer_Player.rpc(Player_Identifier)

# Remote procedure call that builds a player body for one peer on every machine at once;the body is named after its peer Identifier so it can be found again and despawned on disconnect,and the peer it names holds authority over it.
@rpc("authority","call_local","reliable")
func Spawn_Multiplayer_Player(Player_Identifier: int) -> void:
	if Players.has(Player_Identifier) && is_instance_valid(Players[Player_Identifier]):
		return
	var Player_Instance: CharacterBody3D = Player_Scene.instantiate()
	Player_Instance.name = str(Player_Identifier)
	Player_Instance.set_multiplayer_authority(Player_Identifier)
	add_child(Player_Instance,true)
	Player_Instance.global_position = Get_Spawn_Position()
	if Player_Instance.has_method("Enable_Stage_Mode"):
		Player_Instance.Enable_Stage_Mode()
	Players[Player_Identifier] = Player_Instance
	if Player_Identifier == multiplayer.get_unique_id():
		Local_Player = Player_Instance
		Player = Player_Instance

# Turns the stage heads up display on for the controlled player,deferred so the body exists by the time it is asked.
func Enable_Heads_Up_Display() -> void:
	var Display_Target: CharacterBody3D = Local_Player if In_Multiplayer else Player
	if Display_Target && Display_Target.has_method("Set_Heads_Up_Display_Visibility"):
		Display_Target.Set_Heads_Up_Display_Visibility(true)

# Shows or hides the stage heads up display and closes the emoji popup;the emoji button only shows while the chat is open so it cannot sit over the game on its own.
func Set_Heads_Up_Display_Visibility(Is_Visible: bool) -> void:
	if Stage_Heads_Up_Display:
		Stage_Heads_Up_Display.visible = Is_Visible
	if Emoji_Popup:
		Emoji_Popup.visible = false
	if Emoji_Button:
		Emoji_Button.visible = Is_Visible && Lobby.Chat_Open

# Starts a random track and connects every track to swap to another one when it finishes,the re-pick loop making sure the same song never plays twice in a row.
func Setup_Music() -> void:
	Current_Song = Music_Player_List.pick_random()
	Play_Song_With_Fade(Current_Song,2.0)
	for Song: AudioStreamPlayer in Music_Player_List:
		Song.finished.connect(func():
			var Next_Song: AudioStreamPlayer = Music_Player_List.pick_random()
			while Music_Player_List.size() > 1 && Next_Song == Current_Song:
				Next_Song = Music_Player_List.pick_random()
			Play_Song_With_Fade(Next_Song,2.0)
		)

# Crossfades to the next track by fading the current one out over the fade duration and the new one in from silence,so a track change never cuts.
func Play_Song_With_Fade(Next_Song: AudioStreamPlayer,Fade_Duration: float = 1.5) -> void:
	var Target_Decibels: float = GameManager.Get_Music_Volume_Decibels()
	if Current_Song != null && Current_Song != Next_Song && Current_Song.playing:
		var Fade_Out_Tween: Tween = create_tween()
		Fade_Out_Tween.tween_property(Current_Song,"volume_db",-80.0,Fade_Duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		Fade_Out_Tween.tween_callback(Current_Song.stop)
	Current_Song = Next_Song
	# -80 decibels is effectively silence,so the track starts from nothing and only the fade in is heard.
	Current_Song.volume_db = -80.0
	Current_Song.play()
	var Fade_In_Tween: Tween = create_tween()
	Fade_In_Tween.tween_property(Current_Song,"volume_db",Target_Decibels,Fade_Duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

# Opens and closes the chat:opening shows the input and the emoji button and frees the mouse so it can be used,while closing hides the suggestions and recaptures the mouse for looking and aiming.
func Toggle_Chat() -> void:
	Lobby.Chat_Open = !Lobby.Chat_Open
	Chat_Input.visible = Lobby.Chat_Open
	Emoji_Button.visible = Lobby.Chat_Open
	Emoji_Popup.visible = false
	if Lobby.Chat_Open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Chat_Input.grab_focus()
	else:
		Chat_Input.release_focus()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Command_Suggestions.hide()
	Update_Chat()

# Rebuilds the chat log from the lobby messages that arrived after this stage was loaded,keeping only the last few while the chat is closed so the log cannot cover the game.
func Update_Chat() -> void:
	var All_Messages: Array[String] = Lobby.Chat_Log
	var Messages: Array[String] = All_Messages.slice(Display_Start_Index)
	if Messages.is_empty():
		Chat_Log.text = ""
		return
	if !Lobby.Chat_Open && Messages.size() > Recent_Chat_Count:
		Messages = Messages.slice(Messages.size() - Recent_Chat_Count)
	Chat_Log.text = "\n".join(Messages)
	if !Lobby.Chat_Open:
		Chat_Log.modulate.a = 1.0
		Chat_Display_Cooldown = Chat_Display_Time

# Builds the emoji popup's grid of buttons from the lobby's emoji list and works out the popup size from the column count and cell size,which is what lets the popup be positioned later.
func Populate_Emoji_Grid() -> void:
	var Rows: int = ceili(float(Lobby.Emojis.size()) / Emoji_Columns)
	Emoji_Grid.columns = Emoji_Columns
	Emoji_Grid.custom_minimum_size = Vector2(Emoji_Columns * Emoji_Cell_Size.x,Rows * Emoji_Cell_Size.y)
	# The eight pixels of padding keep the buttons off the popup's own edge.
	Emoji_Popup_Size = Vector2i(Emoji_Columns * int(Emoji_Cell_Size.x) + 8,Rows * int(Emoji_Cell_Size.y) + 8)
	for Emoji: String in Lobby.Emojis:
		var Emoji_Button_Item: Button = Button.new()
		Emoji_Button_Item.text = Emoji
		Emoji_Button_Item.custom_minimum_size = Emoji_Cell_Size
		Emoji_Button_Item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Emoji_Button_Item.size_flags_vertical = Control.SIZE_EXPAND_FILL
		Emoji_Button_Item.pressed.connect(On_Emoji_Pressed.bind(Emoji))
		Emoji_Grid.add_child(Emoji_Button_Item)

# Drops the chosen emoji into the chat input at the cursor and closes the popup.
func On_Emoji_Pressed(Emoji: String) -> void:
	Lobby.Insert_Emoji_Into(Chat_Input,Emoji)
	Emoji_Popup.hide()

# Toggles the emoji popup,opening it just above and to the left of the emoji button and clamped to the screen so it never opens off the edge.
func Toggle_Emoji_Popup() -> void:
	if Emoji_Popup.visible:
		Emoji_Popup.hide()
		return
	var Screen_Size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	var X: int = clampi(int(Emoji_Button.global_position.x + Emoji_Button.size.x) - Emoji_Popup_Size.x,0,maxi(0,Screen_Size.x - Emoji_Popup_Size.x))
	var Y: int = maxi(0,int(Emoji_Button.global_position.y) - Emoji_Popup_Size.y - 4)
	Emoji_Popup.popup(Rect2i(X,Y,Emoji_Popup_Size.x,Emoji_Popup_Size.y))

# Sends whatever was typed:client commands run locally,slash commands and messages go over the network in multiplayer or straight to the lobby in a single player game,and the chat closes afterwards either way.
func On_Chat_Submitted(Text: String) -> void:
	var Trimmed: String = Text.strip_edges()
	if Trimmed.is_empty():
		return
	if Lobby.Handle_Client_Command(Trimmed):
		Chat_Input.clear()
		if Lobby.Chat_Open:
			Toggle_Chat()
		return
	Add_To_Chat_History(Trimmed)
	if Trimmed.begins_with("/"):
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			Lobby.Send_Chat.rpc(Trimmed,multiplayer.get_unique_id(),Lobby.Player_Name)
		else:
			Lobby.Handle_Command(1,Trimmed)
	else:
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			Lobby.Send_Chat.rpc(Trimmed,multiplayer.get_unique_id(),Lobby.Player_Name)
		else:
			Lobby.Receive_Chat(Trimmed,1,Lobby.Player_Name)
	Chat_Input.clear()
	if Lobby.Chat_Open:
		Toggle_Chat()

# Handles the keys pressed inside the chat input:Escape closes the chat,the up and down arrows walk the local command history and Tab cycles through the visible suggestions and completes the selected one.
func On_Chat_Input(Event: InputEvent) -> void:
	if !(Event is InputEventKey) || !Event.pressed:
		return
	var Key: int = Event.keycode
	if Key == KEY_ESCAPE:
		if Lobby.Chat_Open:
			Toggle_Chat()
		Chat_Input.accept_event()
		return
	if Key == KEY_UP || Key == KEY_DOWN:
		Cycle_Chat_History(Key == KEY_UP)
		Chat_Input.accept_event()
		return
	if Key != KEY_TAB:
		return
	if !Command_Suggestions.visible || Suggestion_List.item_count == 0:
		return
	Suggestion_Index = (Suggestion_Index + 1) % Suggestion_List.item_count
	Suggestion_List.select(Suggestion_Index)
	var Completed: String = Lobby.Complete_Command(Chat_Input.text,Suggestion_Index)
	if !Completed.is_empty():
		Chat_Input.text = Completed
		Chat_Input.caret_column = Completed.length()
		On_Chat_Text_Changed(Chat_Input.text)
	Chat_Input.accept_event()

# Refreshes the command suggestion popup as the player types,putting every completion in the list and clamping the popup height so a long list cannot cover the screen.
func On_Chat_Text_Changed(New_Text: String) -> void:
	Suggestion_Index = 0
	var Completions: PackedStringArray = Lobby.Get_Completions(New_Text)
	if Completions.is_empty():
		Command_Suggestions.hide()
		return
	Suggestion_List.clear()
	for Completion: String in Completions:
		Suggestion_List.add_item(Completion)
	# Twenty four pixels is one suggestion row and the popup is capped at a hundred and fifty,so the list scrolls rather than grows over the game.
	var Popup_Height: float = min(float(Completions.size() * 24) + 8.0,150.0)
	var Popup_X: float = maxf(0.0,Chat_Input.global_position.x)
	var Popup_Y: float = maxf(0.0,Chat_Input.global_position.y - Popup_Height - 4.0)
	Command_Suggestions.popup(Rect2i(int(Popup_X),int(Popup_Y),int(Chat_Input.size.x),int(Popup_Height)))
	Suggestion_List.select(Suggestion_Index)

# Completes the typed command with the suggestion that was clicked and hands the focus straight back to the chat input so typing can continue.
func On_Suggestion_Selected(Index: int,_At_Position: Vector2,_Mouse_Button: int) -> void:
	Suggestion_Index = Index
	var Completed: String = Lobby.Complete_Command(Chat_Input.text,Index)
	if !Completed.is_empty():
		Chat_Input.text = Completed
		Chat_Input.caret_column = Completed.length()
		On_Chat_Text_Changed(Chat_Input.text)
	Chat_Input.grab_focus()

# Remembers a sent message for the up and down history,skipping a repeat of the very last one and trimming the list to the last fifty so it cannot grow without bound.
func Add_To_Chat_History(Message: String) -> void:
	if Message.is_empty():
		return
	if !Chat_History.is_empty() && Chat_History[Chat_History.size() - 1] == Message:
		Chat_History_Index = Chat_History.size()
		return
	Chat_History.append(Message)
	if Chat_History.size() > 50:
		Chat_History.pop_front()
	Chat_History_Index = Chat_History.size()

# Walks the chat history backwards or forwards,past either end meaning an empty line so the player can always get back to a blank input.
func Cycle_Chat_History(Previous: bool) -> void:
	if Chat_History.is_empty():
		return
	if Previous:
		if Chat_History_Index <= 0:
			return
		Chat_History_Index -= 1
	else:
		if Chat_History_Index >= Chat_History.size():
			return
		Chat_History_Index += 1
	if Chat_History_Index >= Chat_History.size():
		Chat_Input.text = ""
	else:
		Chat_Input.text = Chat_History[Chat_History_Index]
		Chat_Input.caret_column = Chat_Input.text.length()

# Both tunnels get wedge rings for walls but only the win shaft gets a floor:it is ninety units of nothing below,while the hub shaft is a drop in whose bottom is the hub floor,so a floor here would trap the player above the door for good.
func Build_Tunnel_Collisions() -> void:
	var Tunnels: Array[Dictionary] = [
		{"Node": Hub_Tunnel,"Floor": false},
		{"Node": Win_Area_Tunnel,"Floor": true},
	]
	for Entry: Dictionary in Tunnels:
		var Each_Tunnel: CSGCombiner3D = Entry.get("Node")
		var Outer: CSGCylinder3D = Each_Tunnel.get_node("Outer")
		var Inner: CSGCylinder3D = Each_Tunnel.get_node("Inner")
		# The ring is one static body carrying a separate collision shape per wedge,so the tunnel walls are solid without any mesh import.
		var Body := StaticBody3D.new()
		Body.name = Each_Tunnel.name + " Collision"
		for Wedge: ConvexPolygonShape3D in Generate_Annulus_Wedges(Outer.radius,Inner.radius,Outer.height):
			Wedge.margin = 0.05
			var Collision: CollisionShape3D = CollisionShape3D.new()
			Collision.shape = Wedge
			Body.add_child(Collision)
		Each_Tunnel.get_parent().add_child(Body)
		Body.global_transform = Outer.global_transform
		if !bool(Entry.get("Floor",false)):
			continue
		var Floor_Body := StaticBody3D.new()
		Floor_Body.name = Each_Tunnel.name + " Floor"
		var Floor_Shape := CylinderShape3D.new()
		Floor_Shape.radius = minf(Inner.radius,Outer.radius) - 0.1
		Floor_Shape.height = 1.0
		var Floor_Collision: CollisionShape3D = CollisionShape3D.new()
		Floor_Collision.shape = Floor_Shape
		Floor_Body.add_child(Floor_Collision)
		Each_Tunnel.get_parent().add_child(Floor_Body)
		# The floor sits at the very bottom of the cylinder so the fall ends exactly where the shaft ends.
		var Tunnel_Bottom: float = Outer.global_position.y - Outer.height * 0.5
		Floor_Body.global_position = Vector3(Outer.global_position.x,Tunnel_Bottom,Outer.global_position.z)

# Splits the ring between the two cylinder radii into forty eight convex wedges,one per slice of the circle,which is how both tunnels get collision without importing a mesh.
func Generate_Annulus_Wedges(Outer_R: float,Inner_R: float,Height: float) -> Array[ConvexPolygonShape3D]:
	# Forty eight slices round the circle is close enough to a cylinder for walls the player slides along and small enough to stay cheap.
	var Segments: int = 48
	var Half_Height: float = Height * 0.5
	var Result: Array[ConvexPolygonShape3D] = []
	for Segment_Index: int in range(Segments):
		var Angle_A: float = TAU * float(Segment_Index) / float(Segments)
		var Angle_B: float = TAU * float(Segment_Index + 1) / float(Segments)
		var Direction_A: Vector3 = Vector3(cos(Angle_A),0.0,sin(Angle_A))
		var Direction_B: Vector3 = Vector3(cos(Angle_B),0.0,sin(Angle_B))
		var Up: Vector3 = Vector3(0,Half_Height,0)
		var Points := PackedVector3Array([
			Direction_A * Outer_R + Up,
			Direction_B * Outer_R + Up,
			Direction_B * Inner_R + Up,
			Direction_A * Inner_R + Up,
			Direction_A * Outer_R - Up,
			Direction_B * Outer_R - Up,
			Direction_B * Inner_R - Up,
			Direction_A * Inner_R - Up,
		])
		var Wedge := ConvexPolygonShape3D.new()
		Wedge.points = Points
		Result.append(Wedge)
	return Result

# Loads the current stage scene under the arena geometry and asks for the navigation mesh to be baked once the tree has taken it;the path comes from the game manager,so a mod's stage loads like a shipped one.
func Load_Stage_Content() -> void:
	var Stage_Path: String = GameManager.Get_Stage_Path(Current_Stage_Key)
	if !ResourceLoader.exists(Stage_Path):
		push_warning("Stage: no scene for " + Current_Stage_Key + " at " + Stage_Path)
		if Stage_Label != null:
			Stage_Label.text = "Stage not found: " + Current_Stage_Key
		return
	var Stage_Content: PackedScene = load(Stage_Path)
	# A scene that cannot be read is reported rather than left as an empty arena,which is what a stage pointing at a file that needs something res:// does not have turns into.
	if Stage_Content == null:
		push_warning("Stage: could not load " + Stage_Path)
		if Stage_Label != null:
			Stage_Label.text = "Stage failed to load: " + Get_Stage_Display_Name()
		return
	var Loaded: Node = Stage_Content.instantiate()
	var Instance: Node3D = Loaded as Node3D
	if Instance == null:
		Loaded.free()
		push_warning("Stage: " + Stage_Path + " does not start with a Node3D")
		if Stage_Label != null:
			Stage_Label.text = "Stage is not a 3D scene: " + Get_Stage_Display_Name()
		return
	Stage_Geometry.add_child(Instance)
	Stage_Scene_Loaded = true
	Bake_Navigation.call_deferred()


# An enemy agent with no navigation mesh stands still forever,never getting a next path position;the stage file only exists at run time,so the mesh is baked here from the loaded geometry and a new stage needs only a floor with collision.
func Bake_Navigation() -> void:
	if Navigation_Region == null:
		return
	# Constructive solid geometry shapes do not build their collision until the frame after they enter the tree and baking before that leaves the floor out of the mesh,so two physics frames are given for the shapes to settle.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var Nav_Mesh: NavigationMesh = NavigationMesh.new()
	Nav_Mesh.agent_radius = Navigation_Agent_Radius
	Nav_Mesh.agent_height = Navigation_Agent_Height
	Nav_Mesh.agent_max_climb = Navigation_Agent_Climb
	Nav_Mesh.cell_size = Navigation_Cell_Size
	Nav_Mesh.cell_height = Navigation_Cell_Height
	# A radius that is not a whole number of cells is rounded up,which loses precision and warns on every stage load:landing it on a cell boundary instead makes the mesh exactly the size that was asked for.
	if Navigation_Cell_Size > 0.0:
		Nav_Mesh.agent_radius = snappedf(Navigation_Agent_Radius,Navigation_Cell_Size)
	# The geometry is constructive solid geometry and the collision it generates cannot be voxelised by the navmesh generator:parsing it gives stray triangles and no path,while the mesh each shape draws from the same geometry bakes properly.
	Nav_Mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_MESH_INSTANCES
	Nav_Mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	var Source_Data: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(Nav_Mesh,Source_Data,Stage_Geometry)
	NavigationServer3D.bake_from_source_geometry_data(Nav_Mesh,Source_Data)
	if Nav_Mesh.get_polygon_count() == 0:
		# TODO: A stage with no floor mesh bakes nothing;report it in the log once there is somewhere for the game itself to log to.
		return
	# The region is emptied first:assigning a mesh to a region that never held one is not reliably taken by the map,and a map without it leaves every enemy standing still;clearing,waiting a frame and setting it is what makes the map take it.
	Navigation_Region.navigation_mesh = null
	await get_tree().physics_frame
	Navigation_Region.navigation_mesh = Nav_Mesh
	await get_tree().physics_frame
	await get_tree().physics_frame


# Whether the map really has the mesh rather than the region merely holding a reference to it:a point from the baked mesh is looked up on the map and if the map knows the mesh it hands that point straight back.
func Navigation_Took_The_Mesh() -> bool:
	if Navigation_Region == null:
		return false
	var Nav_Mesh: NavigationMesh = Navigation_Region.navigation_mesh
	if Nav_Mesh == null || Nav_Mesh.get_polygon_count() == 0:
		return false
	var Probe_Point: Vector3 = Nav_Mesh.get_vertices()[0]
	var Map: RID = get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(Map,Probe_Point).distance_to(Probe_Point) < 1.0

# What the stage calls itself on screen:a campaign stage goes by its key,while a stage a mod adds goes by the name in its manifest rather than the key the loader made for it.
func Get_Stage_Display_Name() -> String:
	var Entry: Variant = GameManager.Get_Custom_Stage(Current_Stage_Key)
	if Entry != null:
		return str((Entry as Dictionary).get("Name",Current_Stage_Key))
	return Current_Stage_Key


# Types the stage name onto the stage label,waits for the typewriter and a two second pause,then erases it again so the run does not start under a title.
func Show_Stage_Name() -> void:
	Stage_Label.Type("STAGE " + Get_Stage_Display_Name(),0.12)
	await Stage_Label.Typewriter_Finished
	await get_tree().create_timer(2.0).timeout
	if is_instance_valid(Stage_Label):
		Stage_Label.Untype(0.12)

# Opens the hub door when a body reaches the door trigger:in a single player game the player's own body opens it directly,while in multiplayer only the server accepts it and then tells every peer to open it together.
func On_Door_Trigger_Enter(Body: Node3D) -> void:
	if !In_Multiplayer:
		if Body != Player || !In_Hub || Door_Opened:
			return
		Animate_Door_Open()
		return
	if !multiplayer.is_server():
		return
	if !In_Hub || Door_Opened:
		return
	if !Is_Controlled_Player(Body):
		return
	Open_Door.rpc()

# Whether the body is one of the spawned player bodies,so enemies and anything else in the arena cannot open doors or finish the stage by touching a trigger.
func Is_Controlled_Player(Body: Node3D) -> bool:
	for Player_Node: Variant in Players.values():
		if is_instance_valid(Player_Node) && Body == Player_Node:
			return true
	return false

# Lifts the door out of the way with an overshoot tween so it reads as weight,disables its collision once it is up,starts the run timer at zero and tells the mod API the stage has started.
func Animate_Door_Open() -> void:
	Door_Opened = true
	Set_Phase("Door_Opening")
	var Tween_Node: Tween = create_tween()
	Tween_Node.set_ease(Tween.EASE_OUT)
	Tween_Node.set_trans(Tween.TRANS_BACK)
	Tween_Node.tween_property(Door_Body,"position:y",Door_Body.position.y + 6.0,1.2)
	await Tween_Node.finished
	Door_Collision.set_deferred("disabled",true)
	Set_Phase("Stage_Active")
	MovementAPI.Dispatch("Stage_Started",[Current_Stage_Key])
	Stage_Timer = 0.0

# Closes the door behind whichever player body walks back into the close trigger,so nobody can stroll back into the hub once their run has started.
func On_Door_Close_Trigger_Enter(Body: Node3D) -> void:
	if !Door_Opened || Door_Closed || !Stage_Active:
		return
	if !In_Multiplayer:
		if Body != Player:
			return
	else:
		if !Is_Controlled_Player(Body):
			return
	Close_Door()

# Drops the door back down and puts its collision back on the same frame the tween starts,so the way back to the hub is sealed for the whole way down.
func Close_Door() -> void:
	Door_Closed = true
	var Tween_Node: Tween = create_tween()
	Tween_Node.set_ease(Tween.EASE_IN)
	Tween_Node.set_trans(Tween.TRANS_BACK)
	# TODO: The resting height is a hardcoded number;store Door_Body's starting height once at load so reworking the door cannot leave it floating or sunk.
	Tween_Node.tween_property(Door_Body,"position:y",0.4024353,1.0)
	Door_Collision.set_deferred("disabled",false)

# Slides the cover shut over the hub drop shaft so the way back up a run is closed off for good once the player has landed.
func Close_Tunnel_Cover() -> void:
	if Tunnel_Cover_Closed:
		return
	Tunnel_Cover_Closed = true
	Tunnel_Cover.set_deferred("disabled",true)
	var Tween_Node: Tween = create_tween()
	Tween_Node.set_ease(Tween.EASE_IN)
	Tween_Node.set_trans(Tween.TRANS_BACK)
	Tween_Node.tween_property(Tunnel_Cover,"position:x",0.69,1.0)
	await Tween_Node.finished
	Tunnel_Cover.set_deferred("disabled",false)

# Remote procedure call from the server that plays the door opening on every peer at once,guarded so a repeated call cannot open the door a second time.
@rpc("authority","call_local","reliable")
func Open_Door() -> void:
	if Door_Opened:
		return
	Animate_Door_Open()

# Counts every enemy under the stage geometry and connects each one's Died signal,which is what arms the clear the arena threshold for the win.
func Register_Enemies() -> void:
	Enemies_Alive = 0
	var Found_Enemies: Array[Node] = []
	Collect_Enemies(Stage_Geometry,Found_Enemies)
	GameManager.Enemies_Spawned = Found_Enemies.size()
	for Enemy_Node: Node in Found_Enemies:
		Enemies_Alive += 1
		if Enemy_Node.has_signal("Died"):
			Enemy_Node.Died.connect(On_Enemy_Died)

# Recurses through the stage geometry collecting every CharacterBody3D whose script lives in an enemy script,building the list Register_Enemies counts down.
func Collect_Enemies(Current: Node,Result: Array[Node]) -> void:
	if Current == null:
		return
	var Script_Path: String = Current.get_script().resource_path if Current.get_script() else ""
	# TODO: Enemies are found by matching a substring of their script path,which breaks the moment an enemy script is renamed;an enemy group on the scene would be sturdier.
	if Current is CharacterBody3D && "Enemy" in Script_Path:
		Result.append(Current)
	for Child: Node in Current.get_children():
		Collect_Enemies(Child,Result)

# Drops the live enemy count each time one dies,which is what lets the win thresholds notice the arena has been cleared.
func On_Enemy_Died() -> void:
	Enemies_Alive -= 1

# The threshold at z -74 stops short of the hole at z -80,so a player finishing on the end platform was frozen a step from a lethal ninety unit drop;the glide carries them over the hole so the shaft catches them wherever they finished.
func Glide_Into_Win_Shaft(Delta: float) -> void:
	var Drop_Target: CharacterBody3D = Local_Player if In_Multiplayer else Player
	if Drop_Target == null || !is_instance_valid(Drop_Target) || Win_Shaft == null:
		Win_Glide_Active = false
		return
	var Axis := Vector2(Win_Shaft.global_position.x,Win_Shaft.global_position.z)
	var Current := Vector2(Drop_Target.global_position.x,Drop_Target.global_position.z)
	var Offset: Vector2 = Axis - Current
	var Distance: float = Offset.length()
	if Distance <= Win_Glide_Stop_Distance:
		Win_Glide_Active = false
		return
	# The body itself is carried rather than a camera offset,so the view the player is looking down rides the slide into the tunnel and then the fall.
	var Step: Vector2 = Offset / Distance * minf(Win_Glide_Speed * Delta,Distance)
	Drop_Target.global_position = Vector3(Current.x + Step.x,Drop_Target.global_position.y,Current.y + Step.y)

# Runs the whole finish:starts the win shaft glide,marks the phase,saves the run into the records after reading what the record was before it,points the game manager at the next stage and waits for the drop before the results go up.
func On_Stage_Completed() -> void:
	Win_Glide_Active = true
	Set_Phase("Win_Tunnel")
	Stage_Timer = GameManager.Elapsed_Time
	GameManager.Stage_Beaten(Current_Stage_Key)
	# The run being recorded now becomes the record,so the previous record is read before it:the results screen shows that as the best to beat and on a first run there is nothing to show next to the value.
	Previous_Record_Results = GameManager.Get_Stage_Records(Current_Stage_Key)
	Last_Run_Record_Results = GameManager.Record_Stage_Run(Current_Stage_Key,GameManager.Enemies_Killed,Damage_Taken,Stage_Timer)
	MovementAPI.Dispatch("Stage_Completed",[Current_Stage_Key,Last_Run_Record_Results])
	var Next_Stage: String = Get_Next_Stage_Key()
	if !Next_Stage.is_empty():
		GameManager.Current_Stage = Next_Stage
	GameManager.Save_Stage_Progress()
	await Wait_For_The_Drop_To_Finish()
	if Win_Tunnel:
		Show_Results()


# The fall down the win shaft takes longer than any fixed wait and unlocking the player early means a lethal ninety unit drop,so the results are held back until they are genuinely standing at the bottom of it.
func Wait_For_The_Drop_To_Finish() -> void:
	var Drop_Target: CharacterBody3D = Local_Player if In_Multiplayer else Player
	if Drop_Target == null:
		return
	# The player is standing on the arena when the win area is entered,so being on a floor to begin with means nothing:only a landing that follows a fall counts,and the wait limit covers a player who never leaves the floor.
	var Left_A_Floor: bool = false
	var Waited: float = 0.0
	while Waited < Win_Drop_Wait_Limit:
		await get_tree().physics_frame
		Waited += get_physics_process_delta_time()
		if !is_instance_valid(Drop_Target):
			return
		if !Drop_Target.is_on_floor():
			Left_A_Floor = true
		elif Left_A_Floor:
			return

# The stage after the current one in the game manager's list,or an empty string when the current stage is the last one.
func Get_Next_Stage_Key() -> String:
	var All_Stages: Array = GameManager.Get_All_Stages()
	var Index: int = All_Stages.find(Current_Stage_Key)
	if Index >= 0 && Index < All_Stages.size() - 1:
		return All_Stages[Index + 1]
	return ""

# Puts up the results panel and types each line in turn,showing the best from before this run beside the current value and a record marker wherever one was beaten.
func Show_Results() -> void:
	Set_Phase("Results")
	Win_Glide_Active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Results_Panel.visible = true
	Results_Title_Label.visible = false
	Results_Kills_Label.visible = false
	Results_Time_Label.visible = false
	Results_Damage_Label.visible = false
	Results_Rank_Label.visible = false
	# The current run is already in the records by now,so the best to show is the copy taken before it was recorded:an empty string means there was no earlier run and Build_Record_Line then prints the value on its own.
	var Records: Dictionary = Previous_Record_Results
	var Best_Kills: int = int(Records.get("Most_Enemies_Killed",0))
	# The largest signed integer stands in for no damage record at all,since less damage is better and no run can ever reach that number.
	var Best_Damage: int = int(Records.get("Least_Damage_Taken",2147483647))
	var Best_Time: float = float(Records.get("Lowest_Time",0.0))
	var Time_String: String = Format_Time(Stage_Timer)
	var Best_Kills_String: String = str(Best_Kills) if Best_Kills > 0 else ""
	var Best_Damage_String: String = str(Best_Damage) if Best_Damage < 2147483647 else ""
	var Best_Time_String: String = Format_Time(Best_Time) if Best_Time > 0.0 else ""
	await Type_Stat_Line(Results_Title_Label,"STAGE COMPLETE")
	await Type_Stat_Line(Results_Kills_Label,Build_Record_Line("Enemies Killed","%d / %d" % [GameManager.Enemies_Killed,GameManager.Enemies_Spawned],Best_Kills_String,bool(Last_Run_Record_Results.get("Is_New_Kills",false))))
	await Type_Stat_Line(Results_Damage_Label,Build_Record_Line("Damage Taken",str(Damage_Taken),Best_Damage_String,bool(Last_Run_Record_Results.get("Is_New_Damage",false))))
	await Type_Stat_Line(Results_Time_Label,Build_Record_Line("Time",Time_String,Best_Time_String,bool(Last_Run_Record_Results.get("Is_New_Time",false))))
	# The rank is coloured before a letter of it is typed,so it is the rank's colour from the first frame instead of only once the line has finished typing.
	var Rank: String = Calculate_Rank()
	Apply_Rank_Color(Rank)
	await Type_Stat_Line(Results_Rank_Label,Rank)

# Gives the rank label the colour that belongs to the rank,from the white of D up through the table to the gold of P.
func Apply_Rank_Color(Rank: String) -> void:
	if !Results_Rank_Label:
		return
	if Rank == "P":
		Results_Rank_Label.add_theme_color_override("font_color",Color(0.915,0.6,0.0,1.0))
	elif Rank == "SS++":
		Results_Rank_Label.add_theme_color_override("font_color",Color(0.0,1.0,1.0,1.0))
	elif Rank == "SS+":
		Results_Rank_Label.add_theme_color_override("font_color",Color(1.0,0.84,0.0,1.0))
	elif Rank == "SS":
		Results_Rank_Label.add_theme_color_override("font_color",Color(1.0,0.5,0.0,1.0))
	elif Rank == "S":
		Results_Rank_Label.add_theme_color_override("font_color",Color(0.85,0.0,0.0,1.0))
	elif Rank == "A":
		Results_Rank_Label.add_theme_color_override("font_color",Color(1.0,0.2,0.8,1.0))
	elif Rank == "B":
		Results_Rank_Label.add_theme_color_override("font_color",Color(0.5,1.0,0.4,1.0))
	elif Rank == "C":
		Results_Rank_Label.add_theme_color_override("font_color",Color(1.0,1.0,0.5,1.0))
	elif Rank == "D":
		Results_Rank_Label.add_theme_color_override("font_color",Color(1.0,1.0,1.0,1.0))

# Formats a run time as minutes and seconds with two decimal places,so a hundredth of a second is the smallest difference the results can show.
func Format_Time(Seconds: float) -> String:
	var Minutes: int = int(Seconds) / 60
	var Remainder: float = fmod(Seconds,60.0)
	return "%d:%05.2f" % [Minutes,Remainder]

# Builds one results line:the stat and its value,with the best shown in brackets when there is one and a new record marker when this run beat it.
func Build_Record_Line(Stat_Name: String,Current_Value: String,Best_Value: String,Is_New: bool) -> String:
	if Best_Value.is_empty():
		return Stat_Name + ": " + Current_Value
	var Line: String = Stat_Name + ": " + Current_Value + "   (Best: " + Best_Value + ")"
	if Is_New:
		return Line + "  NEW RECORD!"
	return Line

# Types a results line one character at a time so the results build up rather than appear at once.
func Type_Stat_Line(Label_Node: Label,Text: String) -> void:
	Label_Node.visible = true
	Label_Node.text = ""
	for Character: String in Text:
		Label_Node.text += Character
		# Four hundredths of a second a character is the pacing of the whole results screen.
		await get_tree().create_timer(0.04).timeout
	await get_tree().create_timer(0.3).timeout

# Scores the run out of a hundred and turns the total into a rank letter,so a player who is strong in two areas but weak in the third can still place well.
func Calculate_Rank() -> String:
	# The score is up to forty for the time,thirty for the kills and thirty for the damage taken.
	var Score: float = 0.0
	if Stage_Timer <= 40.0:
		Score += 40.0
	elif Stage_Timer <= 80.0:
		Score += 30.0
	elif Stage_Timer <= 120.0:
		Score += 20.0
	else:
		Score += 10.0
	var Kills: int = GameManager.Enemies_Killed
	if Kills >= 8:
		Score += 30.0
	elif Kills >= 5:
		Score += 25.0
	elif Kills >= 3:
		Score += 18.0
	elif Kills >= 1:
		Score += 10.0
	if Damage_Taken <= 0:
		Score += 30.0
	elif Damage_Taken == 1:
		Score += 25.0
	elif Damage_Taken <= 3:
		Score += 18.0
	elif Damage_Taken <= 6:
		Score += 10.0
	Score = clampf(Score,0.0,100.0)
	if Score >= 95.0:
		return "P"
	if Score >= 90.0:
		return "SS++"
	if Score >= 85.0:
		return "SS+"
	if Score >= 80.0:
		return "SS"
	if Score >= 70.0:
		return "S"
	if Score >= 60.0:
		return "A"
	if Score >= 45.0:
		return "B"
	if Score >= 30.0:
		return "C"
	return "D"

# Wires the results buttons:retry restarts this stage,quit closes the game,back returns to the menu and continue moves on to the next stage.
func Setup_Results_Buttons() -> void:
	Retry_Button.pressed.connect(func():
		GameManager.Current_Stage = Current_Stage_Key
		LoadingScreen.Reload_Scene()
	)
	Quit_Button.pressed.connect(func(): get_tree().quit())
	Back_To_Menu_Button.pressed.connect(func(): LoadingScreen.Load_Scene("res://Scenes/Menu.tscn"))
	Continue_Button.pressed.connect(On_Continue_Pressed)

# Moves on to the next stage by pointing the game manager at it and reloading,or goes back to the menu when the current stage was the last one.
func On_Continue_Pressed() -> void:
	var Next_Stage: String = Get_Next_Stage_Key()
	if Next_Stage.is_empty():
		LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")
	else:
		GameManager.Current_Stage = Next_Stage
		LoadingScreen.Reload_Scene()

# The physical win trigger at the bottom of the shaft:in single player the player's body reaching it finishes the stage,while in multiplayer only the server accepts it from a player body and then tells every peer to finish together.
func On_Win_Trigger_Enter(Body: Node3D) -> void:
	if !In_Multiplayer:
		if Body == Player && Stage_Active && Enemies_Alive <= 0:
			On_Stage_Completed()
		return
	if !multiplayer.is_server():
		return
	if !Stage_Active:
		return
	if Enemies_Alive > 0:
		return
	if !Is_Controlled_Player(Body):
		return
	Complete_Stage.rpc()

# Remote procedure call the server uses to tell every peer that the stage is complete,so all of them run the completion flow and put the results up.
@rpc("authority","call_local","reliable")
func Complete_Stage() -> void:
	On_Stage_Completed()

# Called by the player script whenever damage lands,so the results can show how much of it this run took.
func Player_Took_Damage(Amount: int) -> void:
	Damage_Taken += Amount
