# ============================================================================
#  Multiplayer Map
# ----------------------------------------------------------------------------
# The multiplayer arena: spawns and despawns players, cars, enemies, health boxes and the flags, keeps the score, and runs capture the flag alongside the server lobby.
#
# Spawning goes through the scene's MultiplayerSpawners so every peer gets the same bodies, while the map itself is a plain scene that the server names when hosting.
# ============================================================================

extends Node3D
class_name MultiplayerMap

# Nodes
@onready var Floor: CSGBox3D = $Stage/Floor
@onready var Spawn_Locations: Node3D = $"Spawn Locations"
@onready var Cars: Node3D = $Cars
@onready var Health_Boxes: Node3D = $"Health Boxes"
@onready var Car_Spawner: MultiplayerSpawner = $"Car Spawner"
@onready var Health_Box_Spawner: MultiplayerSpawner = $"Health Box Spawner"
@onready var Enemies: Node3D = $Enemies
@onready var Enemy_Spawner: MultiplayerSpawner = $"Enemy Spawner"
@onready var Chat_Log: RichTextLabel = $"Heads Up Display/Chat Log"
@onready var Chat_Input: LineEdit = $"Heads Up Display/Chat Input"
@onready var Command_Suggestions: PopupPanel = $"Heads Up Display/Command Suggestions"
@onready var Suggestion_List: ItemList = $"Heads Up Display/Command Suggestions/Suggestion List"
@onready var Emoji_Button: Button = $"Heads Up Display/Emoji Button"
@onready var Emoji_Popup: PopupPanel = $"Heads Up Display/Emoji Popup"
@onready var Emoji_Grid: GridContainer = $"Heads Up Display/Emoji Popup/Emoji Grid"
@onready var Player_List: ItemList = $"Heads Up Display/Player List"
@onready var Time_Label: Label = $"Heads Up Display/Time Left"
@onready var Waiting_Overlay: ColorRect = $"Heads Up Display/Waiting Overlay"
@onready var Waiting_Time_Label: Label = $"Heads Up Display/Waiting Overlay/Waiting VBox/Round Time"
@onready var Waiting_Title: Label = $"Heads Up Display/Waiting Overlay/Waiting VBox/Title"
@onready var Waiting_Information: Label = $"Heads Up Display/Waiting Overlay/Waiting VBox/Info"
@onready var Leave_Match_Button: Button = $"Heads Up Display/Waiting Overlay/Waiting VBox/Leave Match"
@onready var Speedometer_Label: Label = $"Heads Up Display/Speedometer"
@onready var Blue_Flag: Node3D = get_node_or_null("Capture The Flag/Flags/Blue Flag") as Node3D
@onready var Red_Flag: Node3D = get_node_or_null("Capture The Flag/Flags/Red Flag") as Node3D
@onready var Capture_The_Flag_Heads_Up_Display: VBoxContainer = get_node_or_null("Heads Up Display/Capture The Flag Heads Up Display") as VBoxContainer
@onready var Capture_The_Flag_Blue_Label: Label = get_node_or_null("Heads Up Display/Capture The Flag Heads Up Display/Blue") as Label
@onready var Capture_The_Flag_Red_Label: Label = get_node_or_null("Heads Up Display/Capture The Flag Heads Up Display/Red") as Label
@onready var Capture_The_Flag_Status_Label: Label = get_node_or_null("Heads Up Display/Capture The Flag Heads Up Display/Status") as Label
@onready var Round_Results: ColorRect = $"Heads Up Display/Round Results"
@onready var Round_Results_Title: Label = $"Heads Up Display/Round Results/Center/Main VBox/Title"
@onready var Round_Results_Winner: Label = $"Heads Up Display/Round Results/Center/Main VBox/Winner Label"
@onready var Round_Results_Podium: HBoxContainer = $"Heads Up Display/Round Results/Center/Main VBox/Podium"
@onready var Round_Results_Next: Button = $"Heads Up Display/Round Results/Center/Main VBox/Buttons/Next Round"
@onready var Round_Results_Leave: Button = $"Heads Up Display/Round Results/Center/Main VBox/Buttons/Leave"

# Scenes
@export var Car_Scene: PackedScene = preload("res://Scenes/Gameplay/Entities/Car.tscn")
@export var Health_Box_Scene: PackedScene = preload("res://Scenes/Gameplay/Entities/Health Box.tscn")
@export var Enemy_Scene: PackedScene = preload("res://Scenes/Gameplay/Enemies/Enemy.tscn")
@export var Ram_Enemy_Scene: PackedScene = preload("res://Scenes/Gameplay/Enemies/Ram Enemy.tscn")
@export var Bow_Enemy_Scene: PackedScene = preload("res://Scenes/Gameplay/Enemies/Bow Enemy.tscn")

# Capture The Flag
@export var Capture_The_Flag_Hold_Time_To_Win: float = 60.0
@export var Capture_The_Flag_Flag_Return_Timeout: float = 30.0
@export var Capture_The_Flag_Pickup_Radius: float = 4.5
@export var Ghost_Fly_Speed: float = 45.0
@export var Ghost_Fly_Boost_Speed: float = 90.0
@export var Ghost_Move_Lerp: float = 10.0

@export var Spectate_Switch_Interval: float = 4.0
@export var Spectate_Orbit_Radius: float = 5.0
@export var Spectate_Orbit_Height: float = 2.5
@export var Recent_Chat_Duration: float = 6.0
@export var Recent_Chat_Fade_Duration: float = 2.0
@export var Recent_Chat_Count: int = 5
# What the match drops into the world:how many health boxes and enemies are allowed to exist at once,and how often cars,health boxes and enemies arrive.
@export var Maximum_Health_Boxes: int = 5
@export var Car_Spawn_Interval: float = 4.0
@export var Health_Box_Spawn_Interval: float = 10.0
@export var Minimum_Car_Spawn_Distance: float = 3.0
@export var Maximum_Car_Spawn_Attempts: int = 20
@export var Enemy_Spawn_Interval: float = 1.5
@export var Maximum_Enemies: int = 12
@export var Emoji_Columns: int = 8
@export var Emoji_Cell_Size: Vector2 = Vector2(36,36)

var Capture_The_Flag_Blue_Hold_Time: float = 0.0
var Capture_The_Flag_Red_Hold_Time: float = 0.0
var Capture_The_Flag_Flag_Return_Timer: float = 0.0
var Capture_The_Flag_Returning_Flag: Node3D = null
var Capture_The_Flag_Round_Ended: bool = false
var Capture_The_Flag_Sync_Accumulator: float = 0.0
# How often this peer checks whether its own body is standing on a free enemy flag;ten times a second is quicker than a player can run through one and far cheaper than a check every frame.
var Flag_Pickup_Check_Accumulator: float = 0.0
# Misc Variables
var Local_Player: CharacterBody3D = null
var Local_Death_Handled: bool = false
var Ghost_Camera: Camera3D = null
var Ghost_Start_Position: Vector3 = Vector3(0,8,8)
var Respawn_Countdown: float = 0.0
var Spectating: bool = false
var Spectate_Player_Identifier: int = 0
var Spectate_Switch_Timer: float = 0.0
var Spectate_Orbit_Yaw: float = 0.0
var Ghost_Previous_Position: Vector3 = Vector3.ZERO
var Ghost_Yaw: float = 0.0
var Ghost_Pitch: float = 0.0
var Recent_Chat_Timer: float = 0.0
var Emoji_Popup_Size: Vector2i = Vector2i(0,0)
var Suggestion_Index: int = 0
var Chat_History: Array[String] = []
var Chat_History_Index: int = 0
var Ghost_Velocity: Vector3 = Vector3.ZERO
var Possessed_Camera: Camera3D = null
var Last_Car_Spawn_Time: float = 0.0
var Last_Health_Box_Spawn_Time: float = 0.0
var Last_Enemy_Spawn_Time: float = 0.0
# Initializes the match scene: wires the Heads Up Display,registers the spawnable scenes with the spawners and starts either the server spawn pass or the client ready handshake
func _ready() -> void:
	# call_deferred("Give_Portal_Gun_To_Local_Player") The chat flag skips physics and the menu flag kills the speed lines,so entering with either set leaves no movement;both live on the Lobby autoload
	Lobby.Chat_Open = false
	Lobby.In_Game_Menu_Open = false
	get_tree().node_added.connect(On_Node_Added)
	Find_Local_Player()
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(On_Peer_Disconnected)
		# Deferred so the whole scene tree exists before the spawn remote procedure calls fire
		Spawn_All_Players.call_deferred()
	else:
		# No body exists for a remote peer until the server spawns one,so the client announces readiness over remote procedure call 1 and waits
		Client_Ready.rpc_id(1)
	Car_Spawner.add_spawnable_scene("res://Scenes/Gameplay/Entities/Car.tscn")
	Car_Spawner.spawn_function = Spawn_Car
	Health_Box_Spawner.add_spawnable_scene("res://Scenes/Gameplay/Entities/Health Box.tscn")
	Health_Box_Spawner.spawn_function = Spawn_Health_Box
	Enemy_Spawner.add_spawnable_scene("res://Scenes/Gameplay/Enemies/Enemy.tscn")
	Enemy_Spawner.add_spawnable_scene("res://Scenes/Gameplay/Enemies/Ram Enemy.tscn")
	Enemy_Spawner.add_spawnable_scene("res://Scenes/Gameplay/Enemies/Bow Enemy.tscn")
	Enemy_Spawner.spawn_function = Spawn_Enemy
	Lobby.Chat_Changed.connect(Update_Chat)
	Lobby.Player_List_Changed.connect(Update_Player_List)
	Lobby.Round_Time_Changed.connect(Update_Time_Label)
	Lobby.Waiting_Changed.connect(Update_Waiting_Overlay)
	Chat_Log.scroll_following = true
	Chat_Input.text_submitted.connect(On_Chat_Submitted)
	Chat_Input.text_changed.connect(On_Chat_Text_Changed)
	Chat_Input.gui_input.connect(On_Chat_Input)
	Suggestion_List.item_clicked.connect(On_Suggestion_Selected)
	Suggestion_List.item_activated.connect(On_Suggestion_Selected)
	Emoji_Button.pressed.connect(Toggle_Emoji_Popup)
	Populate_Emoji_Grid()
	# call_deferred("Give_Portal_Gun_To_Local_Player")
	if Leave_Match_Button:
		Leave_Match_Button.pressed.connect(On_Leave_Match_Pressed)
		if Leave_Match_Button.visible:
			Leave_Match_Button.visible = false
	if Round_Results_Next:
		Round_Results_Next.pressed.connect(On_Next_Round_Pressed)
	if Round_Results_Leave:
		Round_Results_Leave.pressed.connect(On_Leave_Match_Pressed)
	if Waiting_Overlay:
		Waiting_Overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Waiting_Title:
		Waiting_Title.text = "Spectating"
	if Waiting_Information:
		Waiting_Information.text = "WASD/Arrows to fly - Space up - Ctrl down - Shift to boost\nF3 to chase players (sees through their camera) - Esc to leave"
	Update_Chat()
	Update_Player_List()
	Update_Time_Label()
	Update_Waiting_Overlay()
	if !Lobby.Chat_Open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Setup_Capture_The_Flag()

# Routes the chat toggle,leave,spectate,chat history and fullscreen keys and feeds captured mouse motion into the ghost or orbit camera
func _input(Event: InputEvent) -> void:
	if Event.is_action_pressed("Chat") && !Event.is_echo():
		if !Chat_Input.has_focus():
			Toggle_Chat()
			get_viewport().set_input_as_handled()
	elif Event.is_action_pressed("Exit") && !Event.is_echo() && Lobby.Chat_Open:
		Toggle_Chat()
		get_viewport().set_input_as_handled()
	elif Event.is_action_pressed("Exit") && !Event.is_echo() && Is_Ghost():
		On_Leave_Match_Pressed()
		get_viewport().set_input_as_handled()
	elif Event.is_action_pressed("Spectate") && !Event.is_echo() && Is_Ghost():
		Toggle_Spectate()
		get_viewport().set_input_as_handled()
	elif Event is InputEventKey && Event.pressed && !Event.is_echo() && Chat_Input.has_focus():
		if Event.keycode == KEY_UP || Event.keycode == KEY_DOWN:
			Cycle_Chat_History(Event.keycode == KEY_UP)
			Chat_Input.accept_event()
			get_viewport().set_input_as_handled()
	elif (Event is InputEventMouseMotion && Is_Ghost() && !Lobby.Chat_Open
			&& Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			&& Ghost_Camera != null && is_instance_valid(Ghost_Camera)
			&& (Local_Player == null || !is_instance_valid(Local_Player) || Local_Player.Health <= 0)):
		if Spectating:
			Spectate_Orbit_Yaw -= deg_to_rad(Event.relative.x * GameManager.Mouse_Sensitivity)
			Spectate_Orbit_Height = clampf(Spectate_Orbit_Height - deg_to_rad(Event.relative.y * GameManager.Mouse_Sensitivity),1.0,10.0)
		else:
			Ghost_Yaw += deg_to_rad(-Event.relative.x * GameManager.Mouse_Sensitivity)
			Ghost_Pitch = clampf(Ghost_Pitch + deg_to_rad(-Event.relative.y * GameManager.Mouse_Sensitivity),deg_to_rad(-89),deg_to_rad(89))
			Ghost_Camera.rotation = Vector3(Ghost_Pitch,Ghost_Yaw,0.0)
		get_viewport().set_input_as_handled()
	elif Event.is_action_pressed("Show Player List"):
		get_viewport().set_input_as_handled()
	elif Event.is_action_pressed("Fullscreen"):
		var Is_Fullscreen: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if !Is_Fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		get_viewport().set_input_as_handled()

# Runs the local death check and ghost camera every frame on every peer while only the server drives the world spawners and the capture the flag rules
func _process(delta: float) -> void:
	Check_Local_Death()
	Process_Ghost(delta)
	Player_List.visible = !get_tree().paused && Input.is_action_pressed("Show Player List")
	if Lobby.Chat_Open:
		Chat_Log.visible = true
		Chat_Log.modulate.a = 1.0
	# After the chat closes it lingers and fades out over Recent_Chat_Fade_Duration
	elif Recent_Chat_Timer > 0.0:
		Recent_Chat_Timer = maxf(0.0,Recent_Chat_Timer - delta)
		Chat_Log.visible = true
		Chat_Log.modulate.a = clampf(Recent_Chat_Timer / Recent_Chat_Fade_Duration,0.0,1.0)
	else:
		Chat_Log.visible = false
	# Every peer asks for its own pickup,so the flag changes hands the moment the local body reaches it rather than at whatever latency the server's view of that body has.
	Process_Flag_Pickup_Requests(delta)
	if !multiplayer.is_server():
		return
	# From here down only the server drives the world spawners and the capture the flag rules
	var Current_Time: float = Time.get_ticks_msec() / 1000.0
	if Current_Time - Last_Car_Spawn_Time >= Car_Spawn_Interval:
		Last_Car_Spawn_Time = Current_Time
		Try_Spawning_Car()
	if Current_Time - Last_Health_Box_Spawn_Time >= Health_Box_Spawn_Interval:
		Last_Health_Box_Spawn_Time = Current_Time
		Try_Spawning_Health_Box()
	if Lobby.Game_Mode == "ENEMY_SWARM":
		if Current_Time - Last_Enemy_Spawn_Time >= Enemy_Spawn_Interval:
			Last_Enemy_Spawn_Time = Current_Time
			Try_Spawning_Enemy()
	if Lobby.Game_Mode == "CTF":
		Process_Server_Flag_Pickups()
		Process_Capture_The_Flag(delta)

# Server entry point that assigns teams for team modes and spawns a body for every connected peer that is not waiting to respawn
func Spawn_All_Players() -> void:
	if !multiplayer.is_server():
		return
	if Lobby.Game_Mode != "FFA":
		Lobby.Assign_Teams_For_Match()
	if !Lobby.Dedicated_Server && !Lobby.Waiting_Players.has(1):
		Spawn_Player.rpc(1)
	for Player_Identifier: int in multiplayer.get_peers():
		if !Lobby.Waiting_Players.has(Player_Identifier):
			Spawn_Player.rpc(Player_Identifier)

@rpc("authority","call_local","reliable")
# Remote procedure call that instantiates a player body named after its peer identifier,places it on a team spawn point and hands that peer authority over it
func Spawn_Player(Player_Identifier: int) -> void:
	if has_node(str(Player_Identifier)):
		return
	var Player_Instance: CharacterBody3D = preload("res://Scenes/Gameplay/Player.tscn").instantiate()
	Player_Instance.name = str(Player_Identifier)
	var Spawn_Position: Vector3 = Vector3(0,2,0)
	if Spawn_Locations && Spawn_Locations.get_child_count() > 0:
		var Spawn_Point: Node3D = Get_Team_Spawn_Point(Player_Identifier)
		if Spawn_Point:
			# The 1.5 unit lift drops the feet onto the marker instead of sinking the body into the floor
			Spawn_Position = Spawn_Point.global_position + Vector3(0,1.5,0)
	Player_Instance.position = Spawn_Position
	Player_Instance.velocity = Vector3.ZERO
	Player_Instance.set_multiplayer_authority(Player_Identifier)
	# force_readable_name keeps the node named after the peer identifier so later lookups by node name succeed
	add_child(Player_Instance,true)
	Configure_Spawned_Player(Player_Instance,Player_Identifier)
	if Player_Identifier == multiplayer.get_unique_id():
		Local_Player = Player_Instance
		Local_Death_Handled = false
		Respawn_Countdown = 0.0
		Free_Ghost_Camera()

# Shows the speedometer only on the local player's own overlay and hides the whole Heads Up Display on everyone else's body
func Configure_Spawned_Player(Player_Instance: Node,Player_Identifier: int) -> void:
	if !Player_Instance.has_node("Heads Up Display"):
		return
	var Player_Heads_Up_Display: Control = Player_Instance.get_node("Heads Up Display")
	if Player_Identifier == multiplayer.get_unique_id():
		if Player_Heads_Up_Display.has_node("Speedometer"):
			var Speedometer_Label: Label = Player_Heads_Up_Display.get_node("Speedometer") as Label
			Speedometer_Label.visible = GameManager.Speedometer
	else:
		Player_Heads_Up_Display.visible = false

# Picks a random spawn marker: any marker in free for all and only the team's index band in team modes,falling back to the first marker when the band is empty
func Get_Team_Spawn_Point(Player_Identifier: int) -> Node3D:
	if Lobby.Game_Mode == "FFA":
		if Spawn_Locations.get_child_count() > 0:
			return Spawn_Locations.get_child(randi() % Spawn_Locations.get_child_count())
		return null
	var Team: String = Lobby.Player_Teams.get(Player_Identifier,"Blue")
	var Minimum_Index: int
	var Maximum_Index: int
	if Team == "Blue":
		# Markers 0-6 belong to Blue and 7-16 to Red;TODO: derive that split from the scene instead of hardcoding the bands
		Minimum_Index = 0
		Maximum_Index = 6
	else:
		Minimum_Index = 7
		Maximum_Index = 16
	var Candidates: Array[Node3D] = []
	for Child: Node in Spawn_Locations.get_children():
		if Child.name.is_valid_int():
			var Index: int = Child.name.to_int()
			if Index >= Minimum_Index && Index <= Maximum_Index:
				Candidates.append(Child)
	if Candidates.is_empty():
		return Spawn_Locations.get_child(0)
	return Candidates.pick_random()

@rpc("authority","call_local","reliable")
# Remote procedure call that frees the player body named after a peer identifier,used on disconnect,death and round resets
func Despawn_Player(Player_Identifier: int) -> void:
	if has_node(str(Player_Identifier)):
		get_node(str(Player_Identifier)).queue_free()

# Removes the departed player's body and hands their cars plus synchronizers back to the server so nothing is left without authority
func On_Peer_Disconnected(Player_Identifier: int) -> void:
	Despawn_Player(Player_Identifier)
	for Car: Node in Cars.get_children():
		if !is_instance_valid(Car):
			continue
		if Car.get_multiplayer_authority() == Player_Identifier:
			Car.set_multiplayer_authority(1)
			var Sync: Node = Car.get_node_or_null("Synchronizer")
			if Sync:
				# Handing the synchronizer to the server keeps the car replicating after its owner left
				Sync.set_multiplayer_authority(1)
			if "Player" in Car:
				# Clearing the driver reference stops the departed peer lingering in the car state
				Car.Player = null

@rpc("any_peer","call_local","reliable")
# Server side answer to a freshly connected client: spawns their body unless they sit in the respawn queue where the shared respawn delay must have elapsed first
func Client_Ready() -> void:
	if multiplayer.is_server():
		var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
		if has_node(str(Sender_Identifier)):
			return
		if Lobby.Waiting_Players.has(Sender_Identifier):
			# A player in the respawn queue only gets a fresh body once the shared delay has elapsed
			if Time.get_ticks_msec() / 1000.0 - float(Lobby.Waiting_Players[Sender_Identifier]) >= Lobby.Respawn_Delay:
				Lobby.Waiting_Players.erase(Sender_Identifier)
				Lobby.Set_Waiting.rpc_id(Sender_Identifier,false)
				Spawn_Player.rpc(Sender_Identifier)
			return
		Spawn_Player.rpc(Sender_Identifier)

@rpc("authority","call_local","reliable")
# Server driven round reset that despawns every body,clears the respawn queue,waits two frames for the despawns to land and then reruns setup and spawns
func Reset_Round() -> void:
	if !multiplayer.is_server():
		return
	for Player: Node in get_tree().get_nodes_in_group("Player"):
		if Player.name.is_valid_int():
			Despawn_Player.rpc(Player.name.to_int())
	Lobby.Waiting_Players.clear()
	Lobby.Set_Waiting.rpc(false)
	# Two frames give the despawn remote procedure calls time to free the old bodies before fresh ones are spawned
	await get_tree().process_frame
	await get_tree().process_frame
	Setup_Capture_The_Flag()
	Spawn_All_Players()

# Safety net for player nodes added after ready: reapplies multiplayer authority from the node name and records the local player when it is ours
func On_Node_Added(node: Node) -> void:
	if node.is_in_group("Player"):
		if node.name.is_valid_int():
			node.set_multiplayer_authority(node.name.to_int())
		if node.is_multiplayer_authority():
			Local_Player = node

# Scans the player group for the body this peer has authority over and caches it in Local_Player
func Find_Local_Player() -> void:
	for Player: Node in get_tree().get_nodes_in_group("Player"):
		if Player.is_multiplayer_authority():
			Local_Player = Player
			break

# Flips the chat open state,swaps the mouse between visible and captured and shuts the emoji and suggestion popups when closing
func Toggle_Chat() -> void:
	Lobby.Chat_Open = !Lobby.Chat_Open
	Chat_Input.visible = Lobby.Chat_Open
	Emoji_Button.visible = Lobby.Chat_Open
	if !Lobby.Chat_Open:
		Emoji_Popup.hide()
		Command_Suggestions.hide()
	if Lobby.Chat_Open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Chat_Input.grab_focus()
	else:
		Chat_Input.release_focus()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Update_Chat()

# Builds the emoji picker from Lobby.Emojis and precomputes the popup size so the toggle can position it without a layout pass
func Populate_Emoji_Grid() -> void:
	var Rows: int = ceili(float(Lobby.Emojis.size()) / Emoji_Columns)
	Emoji_Grid.columns = Emoji_Columns
	Emoji_Grid.custom_minimum_size = Vector2(Emoji_Columns * Emoji_Cell_Size.x,Rows * Emoji_Cell_Size.y)
	# The 8 pixel inset covers the popup panel margin around the grid
	Emoji_Popup_Size = Vector2i(Emoji_Columns * int(Emoji_Cell_Size.x) + 8,Rows * int(Emoji_Cell_Size.y) + 8)
	for Emoji: String in Lobby.Emojis:
		var Emoji_Button_Item: Button = Button.new()
		Emoji_Button_Item.text = Emoji
		Emoji_Button_Item.custom_minimum_size = Emoji_Cell_Size
		Emoji_Button_Item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Emoji_Button_Item.size_flags_vertical = Control.SIZE_EXPAND_FILL
		Emoji_Button_Item.pressed.connect(On_Emoji_Pressed.bind(Emoji))
		Emoji_Grid.add_child(Emoji_Button_Item)

# Inserts the clicked emoji into the chat input,closes the picker and returns keyboard focus to the input
func On_Emoji_Pressed(Emoji: String) -> void:
	Lobby.Insert_Emoji_Into(Chat_Input,Emoji)
	Emoji_Popup.hide()
	Chat_Input.grab_focus()

# Anchors the emoji popup above the emoji button and clamps it to the screen so it never opens off the edge
func Toggle_Emoji_Popup() -> void:
	if Emoji_Popup.visible:
		Emoji_Popup.hide()
		return
	var Screen_Size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	var X: int = clampi(int(Emoji_Button.global_position.x + Emoji_Button.size.x) - Emoji_Popup_Size.x,0,maxi(0,Screen_Size.x - Emoji_Popup_Size.x))
	# The 4 pixel gap keeps the popup off the button and the clamps keep it on screen
	var Y: int = maxi(0,int(Emoji_Button.global_position.y) - Emoji_Popup_Size.y - 4)
	Emoji_Popup.popup(Rect2i(X,Y,Emoji_Popup_Size.x,Emoji_Popup_Size.y))

# Redraws the chat log from the Lobby history,keeps only the last few messages while the chat is closed and swaps the placeholder when team chat is on
func Update_Chat() -> void:
	var Messages: Array[String] = Lobby.Chat_Log
	if Messages.is_empty():
		Recent_Chat_Timer = 0.0
		Chat_Log.text = ""
		return
	Recent_Chat_Timer = Recent_Chat_Duration
	if !Lobby.Chat_Open && Messages.size() > Recent_Chat_Count:
		Messages = Messages.slice(Messages.size() - Recent_Chat_Count)
	if Lobby.Team_Chat_Enabled:
		Chat_Input.placeholder_text = Localization.Translate("Team Chat - Type A Message And Press Enter....")
	else:
		Chat_Input.placeholder_text = Localization.Translate("Type A Message And Press Enter....")
	Chat_Log.text = "\n".join(Messages)

# Rebuilds the player list and repaints every name tag with its owner's display name and color,falling back to a solo You entry before anyone joins
func Update_Player_List() -> void:
	Player_List.clear()
	if Lobby.Player_Names.size() <= 1:
		Player_List.add_item(Localization.Translate("You"))
		for Player: Node in get_tree().get_nodes_in_group("Player"):
			if Player.name.is_valid_int() && Player.has_node("Name Tag"):
				var Tag_Node: Label3D = Player.get_node("Name Tag")
				Tag_Node.text = Lobby.Get_Display_Name(Player.name.to_int())
				Tag_Node.modulate = Lobby.Get_Player_Color(Player.name.to_int())
		return
	for Player_Identifier: int in Lobby.Player_Names:
		var Display: String
		if Player_Identifier == multiplayer.get_unique_id():
			Display = Localization.Translate("You: ") + Lobby.Player_Names.get(Player_Identifier,Lobby.Player_Name)
		else:
			Display = "%d:%s" % [Player_Identifier,Lobby.Get_Display_Name(Player_Identifier)]
		var Item_Index: int = Player_List.add_item(Display)
		Player_List.set_item_custom_fg_color(Item_Index,Lobby.Get_Player_Color(Player_Identifier))
	for Player: Node in get_tree().get_nodes_in_group("Player"):
		if Player.name.is_valid_int() && Player.has_node("Name Tag"):
			var Player_Identifier: int = Player.name.to_int()
			var Tag_Node: Label3D = Player.get_node("Name Tag")
			Tag_Node.text = Lobby.Get_Display_Name(Player_Identifier)
			Tag_Node.modulate = Lobby.Get_Player_Color(Player_Identifier)

# Handles Enter in the chat box: applies a pending suggestion,runs slash commands and otherwise routes the message through the server or the local log
func On_Chat_Submitted(Text: String) -> void:
	if Command_Suggestions.visible && Suggestion_List.item_count > 0:
		var Completed: String = Lobby.Complete_Command(Text,Suggestion_Index)
		if !Completed.is_empty() && Completed.strip_edges() != Text.strip_edges():
			Chat_Input.text = Completed
			Chat_Input.caret_column = Completed.length()
			On_Chat_Text_Changed(Completed)
			return
	Command_Suggestions.hide()
	var Trimmed: String = Text.strip_edges()
	if Trimmed.is_empty():
		return
	var Lower: String = Trimmed.to_lower()
	if Lower == "/leave" || Lower == "/l":
		Chat_Input.clear()
		if Lobby.Chat_Open:
			Toggle_Chat()
		On_Leave_Match_Pressed()
		return
	if Lobby.Handle_Client_Command(Trimmed):
		Chat_Input.clear()
		if Lobby.Chat_Open:
			Toggle_Chat()
		return
	Add_To_Chat_History(Trimmed)
	# Commands and messages travel through the server when a real peer exists so every client sees them
	if Trimmed.begins_with("/"):
		if multiplayer.is_server() && multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			Lobby.Handle_Command(1,Trimmed)
		elif multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			Lobby.Send_Chat.rpc(Trimmed,multiplayer.get_unique_id(),Lobby.Player_Name)
		else:
			Lobby.Handle_Command(1,Trimmed)
	else:
		if multiplayer.is_server() && multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			Lobby.Receive_Chat.rpc(Trimmed,1,Lobby.Player_Name)
		elif multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			Lobby.Send_Chat.rpc(Trimmed,multiplayer.get_unique_id(),Lobby.Player_Name)
		else:
			# Without a peer there is nothing to broadcast to,so the message goes straight to the local log
			Lobby.Receive_Chat(Trimmed,1,Lobby.Player_Name)
	Chat_Input.clear()
	if Lobby.Chat_Open:
		Toggle_Chat()

# Refreshes the command suggestion popup above the chat input whenever the typed text still matches a command prefix
func On_Chat_Text_Changed(New_Text: String) -> void:
	Suggestion_Index = 0
	var Completions: PackedStringArray = Lobby.Get_Completions(New_Text)
	if Completions.is_empty():
		Command_Suggestions.hide()
		return
	Suggestion_List.clear()
	for Completion: String in Completions:
		Suggestion_List.add_item(Completion)
	# 24 pixels per row plus an 8 pixel inset,clamped to 150 so long lists scroll inside the popup
	var Popup_Height: float = min(float(Completions.size() * 24) + 8.0,150.0)
	var Popup_X: float = maxf(0.0,Chat_Input.global_position.x)
	var Popup_Y: float = maxf(0.0,Chat_Input.global_position.y - Popup_Height - 4.0)
	Command_Suggestions.popup(Rect2i(int(Popup_X),int(Popup_Y),int(Chat_Input.size.x),int(Popup_Height)))
	Suggestion_List.select(Suggestion_Index)

# Handles Escape,arrow keys and Tab inside the chat input: closes the chat,cycles history or walks the suggestion list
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
	# The modulo wraps the selection around the suggestion list
	Suggestion_Index = (Suggestion_Index + 1) % Suggestion_List.item_count
	Suggestion_List.select(Suggestion_Index)
	var Completed: String = Lobby.Complete_Command(Chat_Input.text,Suggestion_Index)
	if !Completed.is_empty():
		Chat_Input.text = Completed
		Chat_Input.caret_column = Completed.length()
		On_Chat_Text_Changed(Completed)
	Chat_Input.accept_event()

# Appends a sent message to the local history,caps it at 50 entries and skips duplicates that would repeat back to back
func Add_To_Chat_History(Message: String) -> void:
	if Message.is_empty():
		return
	if !Chat_History.is_empty() && Chat_History[Chat_History.size() - 1] == Message:
		Chat_History_Index = Chat_History.size()
		return
	Chat_History.append(Message)
	# 50 entries is plenty for arrow key recall without the array growing forever
	if Chat_History.size() > 50:
		Chat_History.pop_front()
	Chat_History_Index = Chat_History.size()

# Walks the chat history with the arrow keys,stopping at both ends and clearing the input past the newest entry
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

# Applies the clicked or double-clicked suggestion to the chat input and refreshes the popup from the completed text
func On_Suggestion_Selected(Index: int) -> void:
	Suggestion_Index = Index
	var Completed: String = Lobby.Complete_Command(Chat_Input.text,Index)
	if !Completed.is_empty():
		Chat_Input.text = Completed
		Chat_Input.caret_column = Completed.length()
		On_Chat_Text_Changed(Chat_Input.text)
	Chat_Input.grab_focus()

# Formats the remaining round time as minutes and seconds on the Heads Up Display clock
func Update_Time_Label() -> void:
	if Time_Label == null:
		return
	var Seconds_Left: int = int(ceil(Lobby.Round_Time_Left))
	Time_Label.text = "Time Left: %d:%02d" % [Seconds_Left / 60,Seconds_Left % 60]

# One switch for the whole Heads Up Display: hides every overlay control at once and shows the capture the flag panel only in that mode
func Set_Heads_Up_Display_Visibility(Is_Visible: bool) -> void:
	if is_instance_valid(Local_Player) && Local_Player.has_node("Heads Up Display"):
		var Heads_Up_Display_Node: Control = Local_Player.get_node("Heads Up Display") as Control
		Heads_Up_Display_Node.visible = Is_Visible
	if Chat_Log:
		Chat_Log.visible = Is_Visible
	if Chat_Input:
		Chat_Input.visible = Is_Visible && Lobby.Chat_Open
	if Emoji_Button:
		Emoji_Button.visible = Is_Visible && Lobby.Chat_Open
	if Emoji_Popup:
		Emoji_Popup.visible = false
	if Command_Suggestions:
		Command_Suggestions.visible = false
	if Player_List:
		Player_List.visible = false
	if Time_Label:
		Time_Label.visible = Is_Visible
	if Speedometer_Label:
		Speedometer_Label.visible = Is_Visible
	if Capture_The_Flag_Heads_Up_Display:
		Capture_The_Flag_Heads_Up_Display.visible = Is_Visible && Is_Capture_The_Flag()

# Shows the waiting overlay while this peer waits to respawn,starts the countdown and recaptures the mouse;leaving the queue also stops spectating
func Update_Waiting_Overlay() -> void:
	var Waiting: bool = Is_Ghost()
	if Waiting_Overlay:
		Waiting_Overlay.visible = Waiting
	if Waiting:
		Respawn_Countdown = Lobby.Respawn_Delay
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Spectating = false
		Spectate_Player_Identifier = 0
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# Leaves the match: unpauses the tree,tears the multiplayer session down through the Lobby and loads the menu scene
func On_Leave_Match_Pressed() -> void:
	get_tree().paused = false
	Lobby.Reset_Multiplayer()
	LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")

# Host only: hides the results screen and asks the Lobby to start the next round
func On_Next_Round_Pressed() -> void:
	Hide_Round_Results()
	if multiplayer.is_server():
		Lobby.Command_Start_Round()

# Server side: collects every player's kill count into a sorted list and broadcasts it so all peers can build the results podium
func Build_Round_Results(Title_Text: String,Winner_Text: String) -> void:
	if !multiplayer.is_server():
		return
	var Entries: Array = []
	for Identifier: int in Lobby.Player_Kills:
		var Name: String = Lobby.Player_Names.get(Identifier,"Player %d" % Identifier)
		var Kills: int = Lobby.Player_Kills[Identifier]
		Entries.append({"name": Name,"kills": Kills})
	# Sorted highest kills first so the strongest player reads on the left
	Entries.sort_custom(func(A,B): return int(A["kills"]) > int(B["kills"]))
	Show_Round_Results.rpc(Entries,Title_Text,Winner_Text)

@rpc("authority","call_local","reliable")
# Remote procedure call that rebuilds the podium from the entry list,golds the leading entry as the most valuable player,locks movement and frees the mouse while the screen is up
func Show_Round_Results(Entries: Array,Title_Text: String,Winner_Text: String) -> void:
	for Card: Node in Round_Results_Podium.get_children():
		Card.queue_free()
	Round_Results_Title.text = Title_Text
	Round_Results_Winner.text = Winner_Text
	var Highest_Kills: int = 0
	for Entry: Dictionary in Entries:
		var Kills: int = Entry["kills"]
		if Kills > Highest_Kills:
			Highest_Kills = Kills
	# Only the first entry that ties the highest kill count earns the gold card for the most valuable player
	var Is_MVP: bool = true
	for Entry: Dictionary in Entries:
		var Card_Box: VBoxContainer = VBoxContainer.new()
		Card_Box.alignment = BoxContainer.ALIGNMENT_CENTER
		Card_Box.add_theme_constant_override("separation",8)
		var Name_Label: Label = Label.new()
		Name_Label.text = Entry["name"]
		Name_Label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Name_Label.add_theme_font_size_override("font_size",24)
		Name_Label.add_theme_color_override("font_color",Color(0.9,0.9,0.9))
		Name_Label.add_theme_color_override("font_outline_color",Color(0,0,0))
		Name_Label.add_theme_constant_override("outline_size",6)
		var Kills_Label: Label = Label.new()
		Kills_Label.text = "Kills: %d" % Entry["kills"]
		Kills_Label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Kills_Label.add_theme_font_size_override("font_size",20)
		Kills_Label.add_theme_color_override("font_outline_color",Color(0,0,0))
		Kills_Label.add_theme_constant_override("outline_size",5)
		var Is_Entry_MVP: bool = !Entries.is_empty() && int(Entry["kills"]) == Highest_Kills && Is_MVP
		if Is_Entry_MVP:
			Is_MVP = false
			Name_Label.add_theme_color_override("font_color",Color(1,0.85,0.3))
			Name_Label.text = Name_Label.text + "  (MVP)"
			Card_Box.modulate = Color(1,1,1,1)
			Name_Label.add_theme_font_size_override("font_size",30)
		else:
			# Dim gray pushes the other cards into the background
			Card_Box.modulate = Color(0.75,0.75,0.75)
		Card_Box.add_child(Name_Label)
		Card_Box.add_child(Kills_Label)
		Round_Results_Podium.add_child(Card_Box)
	Round_Results.visible = true
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Round_Results_Next.visible = multiplayer.is_server()
	Round_Results_Next.disabled = false
	Set_Heads_Up_Display_Visibility(false)
	if is_instance_valid(Local_Player):
		Local_Player.Movement_Locked = true

@rpc("authority","call_local","reliable")
# Remote procedure call that dismisses the results screen,restores the Heads Up Display and unlocks player movement
func Hide_Round_Results() -> void:
	Round_Results.visible = false
	Set_Heads_Up_Display_Visibility(true)
	if is_instance_valid(Local_Player):
		Local_Player.Movement_Locked = false

# Watches the local player and,once per death,queues the respawn,reports the kill to the server and despawns or asks for despawn of the body
func Check_Local_Death() -> void:
	if Local_Player == null || !is_instance_valid(Local_Player) || Local_Player.Health > 0:
		return
	if Local_Death_Handled:
		return
	# The once per death guard stops duplicate kill reports while the body lingers
	Local_Death_Handled = true
	Recent_Chat_Timer = 0.0
	Chat_Log.visible = false
	Chat_Log.text = ""
	Ghost_Start_Position = Local_Player.global_position + Vector3(0,2,0)
	Lobby.Waiting_Players[multiplayer.get_unique_id()] = Time.get_ticks_msec() / 1000.0
	Lobby.Waiting_Changed.emit()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var Attacker_Identifier: int = Local_Player.Last_Attacker_Identifier
		var Unique_Identifier: int = multiplayer.get_unique_id()
		# TODO: kill credit comes from the dying client,so a stalled connection can deny a death;the server should detect deaths itself
		if Attacker_Identifier > 0:
			if multiplayer.is_server():
				Lobby.Report_Kill(Attacker_Identifier,Unique_Identifier,Local_Player.Last_Kill_Weapon)
			else:
				Lobby.Report_Kill.rpc_id(1,Attacker_Identifier,Unique_Identifier,Local_Player.Last_Kill_Weapon)
		else:
			var Suicide_Weapon: String = Local_Player.Last_Kill_Weapon if Local_Player.Last_Kill_Weapon != "" else ""
			if multiplayer.is_server():
				Lobby.Report_Kill(Unique_Identifier,Unique_Identifier,Suicide_Weapon)
			else:
				Lobby.Report_Kill.rpc_id(1,Unique_Identifier,Unique_Identifier,Suicide_Weapon)
	if multiplayer.is_server():
		Despawn_Player.rpc(multiplayer.get_unique_id())
	else:
		Lobby.Player_Died.rpc_id(1)

# True while this peer's identifier sits in the Lobby respawn queue,which is also what gates the free camera
func Is_Ghost() -> bool:
	return Lobby.Waiting_Players.has(multiplayer.get_unique_id())

# Creates the free spectator camera on demand and aims it from the death position toward the center of the stage
func Ensure_Ghost_Camera() -> void:
	if Ghost_Camera != null && is_instance_valid(Ghost_Camera):
		return
	Ghost_Camera = Camera3D.new()
	Ghost_Camera.name = "Ghost Camera"
	add_child(Ghost_Camera)
	Ghost_Camera.global_position = Ghost_Start_Position
	var To_Center: Vector3 = Vector3(0,1,0) - Ghost_Start_Position
	Ghost_Yaw = atan2(-To_Center.x,-To_Center.z)
	# Aiming at the stage center with the pitch clamped to 89 degrees so the camera cannot flip over
	Ghost_Pitch = clampf(atan2(To_Center.y,Vector2(To_Center.x,To_Center.z).length()),deg_to_rad(-89),deg_to_rad(89))
	Ghost_Camera.rotation = Vector3(Ghost_Pitch,Ghost_Yaw,0.0)
	Ghost_Camera.current = true
	Ghost_Previous_Position = Ghost_Camera.global_position

# Frees the spectator camera on respawn and releases any player camera this peer had taken over
func Free_Ghost_Camera() -> void:
	if Ghost_Camera != null && is_instance_valid(Ghost_Camera):
		Ghost_Camera.queue_free()
	Ghost_Camera = null
	Release_Possession()

# Hands control back from a taken over camera and restores that player's name tag so it reappears on their screen
func Release_Possession() -> void:
	if Possessed_Camera != null && is_instance_valid(Possessed_Camera):
		Possessed_Camera.current = false
		Set_Name_Tag_Visible_For_Camera(Possessed_Camera,true)
	Possessed_Camera = null

# Switches the active camera to another player's camera for spectating and hides their name tag so it does not block their view
func Possess_Camera(Camera_Object: Camera3D) -> void:
	if Camera_Object == null:
		return
	if Possessed_Camera == Camera_Object:
		return
	if Ghost_Camera != null && is_instance_valid(Ghost_Camera):
		Ghost_Camera.current = false
	Release_Possession()
	Possessed_Camera = Camera_Object
	Possessed_Camera.current = true
	Set_Name_Tag_Visible_For_Camera(Camera_Object,false)

# Walks up the scene tree from a camera to find the player body that owns it,returning null for anything else
func Get_Player_From_Camera(Camera_Object: Camera3D) -> Node3D:
	var Current: Node = Camera_Object
	while Current != null:
		if Current is Node3D && Current.is_in_group("Player"):
			return Current
		Current = Current.get_parent()
	return null

# Shows or hides the name tag of the player owning the given camera,used to keep taken over screens clear
func Set_Name_Tag_Visible_For_Camera(Camera_Object: Camera3D,Is_Visible: bool) -> void:
	var Player_Node: Node3D = Get_Player_From_Camera(Camera_Object)
	if Player_Node == null || !is_instance_valid(Player_Node) || !Player_Node.has_node("Name Tag"):
		return
	var Tag_Node: Node3D = Player_Node.get_node("Name Tag")
	if Tag_Node is Label3D:
		Tag_Node.visible = Is_Visible

# Returns the camera buried in the player's neck and head chain or null when the scene does not provide one
func Get_Player_Camera(Player_Node: Node3D) -> Camera3D:
	# TODO: the camera path is hardcoded to the player scene hierarchy and silently returns null if the chain is ever renamed
	var Camera_Node: Node = Player_Node.get_node("Neck/Head/Eyes/Recoil/Camera")
	if Camera_Node is Camera3D && Camera_Node:
		return Camera_Node
	return null

# Collects and sorts the identifiers of every other living player,which forms the spectate rotation
func Get_Alive_Players() -> Array[int]:
	var Alive_Player_Identifiers: Array[int] = []
	for Player: Node in get_tree().get_nodes_in_group("Player"):
		if !Player.name.is_valid_int():
			continue
		var Player_Identifier: int = Player.name.to_int()
		if Player_Identifier == multiplayer.get_unique_id():
			continue
		if Player.Health <= 0:
			continue
		Alive_Player_Identifiers.append(Player_Identifier)
	Alive_Player_Identifiers.sort()
	return Alive_Player_Identifiers

# Advances the spectate target to the next living player,wrapping around the list and dropping back to free flight when nobody is alive
func Cycle_Spectate_Target() -> void:
	var Alive_Player_Identifiers: Array[int] = Get_Alive_Players()
	if Alive_Player_Identifiers.is_empty():
		Spectating = false
		Spectate_Player_Identifier = 0
		return
	var Index: int = Alive_Player_Identifiers.find(Spectate_Player_Identifier)
	# The modulo wraps the rotation back to the first player after the last one
	Spectate_Player_Identifier = Alive_Player_Identifiers[(Index + 1) % Alive_Player_Identifiers.size()]

# Toggles the ghost between free flight and spectating,restarting the switch timer and syncing the orbit angles on the way out
func Toggle_Spectate() -> void:
	if !Is_Ghost():
		return
	Spectating = !Spectating
	# Restarting the timer keeps the automatic target switch cadence steady across toggles
	Spectate_Switch_Timer = Spectate_Switch_Interval
	if Spectating:
		Cycle_Spectate_Target()
	else:
		Spectate_Player_Identifier = 0
		Sync_Orbit_From_Camera()

# Copies the live camera rotation into the orbit angles so leaving spectating does not snap the view
func Sync_Orbit_From_Camera() -> void:
	if Ghost_Camera == null || !is_instance_valid(Ghost_Camera):
		return
	Ghost_Yaw = Ghost_Camera.rotation.y
	Ghost_Pitch = Ghost_Camera.rotation.x

# Drives the dead player state each frame: cleanup when alive again,respawn countdown,spectate rotation and free flight movement
func Process_Ghost(delta: float) -> void:
	if !Is_Ghost():
		if Spectating:
			Spectating = false
			Spectate_Player_Identifier = 0
		Free_Ghost_Camera()
		Respawn_Countdown = 0.0
		if Speedometer_Label:
			Speedometer_Label.visible = false
		return
	if Local_Player != null && is_instance_valid(Local_Player) && Local_Player.Health > 0:
		if Speedometer_Label:
			Speedometer_Label.visible = false
		return
	Ensure_Ghost_Camera()
	if Ghost_Camera == null || !is_instance_valid(Ghost_Camera):
		return
	if Respawn_Countdown <= 0.0:
		Respawn_Countdown = Lobby.Respawn_Delay
	else:
		Respawn_Countdown = maxf(0.0,Respawn_Countdown - delta)
	if Waiting_Time_Label:
		Waiting_Time_Label.text = "Respawn in %.1fs" % Respawn_Countdown
	Update_Ghost_Speedometer(delta)
	if Lobby.Chat_Open:
		return
	if Spectating:
		Spectate_Switch_Timer -= delta
		if Spectate_Switch_Timer <= 0.0:
			Spectate_Switch_Timer = Spectate_Switch_Interval
			Cycle_Spectate_Target()
		var Target: Node3D = null
		for Player: Node in get_tree().get_nodes_in_group("Player"):
			if Player.name.is_valid_int() && Player.name.to_int() == Spectate_Player_Identifier && Player.Health > 0:
				Target = Player
				break
		if Target:
			var Target_Camera: Camera3D = Get_Player_Camera(Target)
			if Target_Camera != null:
				# Taking over the target camera ends the frame here;the orbit below only runs when a player has no camera
				Possess_Camera(Target_Camera)
				return
			var Target_Position: Vector3 = Target.global_position + Vector3(0,1.5,0)
			var Camera_Position: Vector3 = Target_Position + Vector3(cos(Spectate_Orbit_Yaw) * Spectate_Orbit_Radius,Spectate_Orbit_Height,sin(Spectate_Orbit_Yaw) * Spectate_Orbit_Radius)
			Ghost_Camera.global_position = Camera_Position
			Ghost_Camera.look_at(Target_Position,Vector3.UP)
			return
		Spectating = false
		Spectate_Player_Identifier = 0
		Release_Possession()
		Ghost_Camera.current = true
		Sync_Orbit_From_Camera()
	Release_Possession()
	Ghost_Camera.current = true
	var Target_Speed: float = Ghost_Fly_Speed
	if Input.is_action_pressed("Sprint"):
		Target_Speed = Ghost_Fly_Boost_Speed
	var Forward: Vector3 = -Ghost_Camera.global_transform.basis.z
	var Right: Vector3 = Ghost_Camera.global_transform.basis.x
	# Flattening Y keeps strafing horizontal;Jump and Crouch supply the vertical axis
	Forward.y = 0.0
	Right.y = 0.0
	Forward = Forward.normalized()
	Right = Right.normalized()
	var Direction: Vector3 = Vector3.ZERO
	if Input.is_action_pressed("Forward"):
		Direction += Forward
	if Input.is_action_pressed("Backward"):
		Direction -= Forward
	if Input.is_action_pressed("Left"):
		Direction -= Right
	if Input.is_action_pressed("Right"):
		Direction += Right
	if Input.is_action_pressed("Jump"):
		Direction += Vector3.UP
	if Input.is_action_pressed("Crouch"):
		Direction -= Vector3.UP
	var Target_Velocity: Vector3 = Direction.normalized() * Target_Speed if Direction != Vector3.ZERO else Vector3.ZERO
	# Exponential smoothing keeps the acceleration frame rate independent
	Ghost_Velocity = Ghost_Velocity.lerp(Target_Velocity,1.0 - exp(-Ghost_Move_Lerp * delta))
	# The 0.05 threshold stops sub pixel drift while no direction is held
	if Ghost_Velocity.length() > 0.05:
		Ghost_Camera.global_position += Ghost_Velocity * delta

# Measures how far the ghost camera travelled this frame and shows the speed,hiding the label while alive or spectating
func Update_Ghost_Speedometer(delta: float) -> void:
	if Speedometer_Label == null || Ghost_Camera == null || !is_instance_valid(Ghost_Camera):
		return
	if Local_Player != null && is_instance_valid(Local_Player) && Local_Player.Health > 0:
		Speedometer_Label.visible = false
		return
	if Spectating:
		Speedometer_Label.visible = false
		return
	if !GameManager.Speedometer:
		Speedometer_Label.visible = false
		return
	var Ghost_Speed: float = 0.0
	if Ghost_Previous_Position != Vector3.ZERO:
		# Distance travelled this frame over delta,with a 0.001 floor so a stalled frame cannot divide by zero
		Ghost_Speed = Ghost_Camera.global_position.distance_to(Ghost_Previous_Position) / maxf(delta,0.001)
	Ghost_Previous_Position = Ghost_Camera.global_position
	Speedometer_Label.visible = true
	Speedometer_Label.text = str(round(int(Ghost_Speed))) + "m/s"

# Server side: tops the car fleet up toward one car per connected player through the car spawner
func Try_Spawning_Car() -> void:
	# One car per connected player keeps the streets busy without flooding the spawner
	if Cars.get_child_count() >= Lobby.Player_Names.size():
		return
	Car_Spawner.spawn([Find_Car_Spawn_Position(),randf_range(-PI,PI)])

# MultiplayerSpawner callback that builds a car from the packed spawn data: world position plus a random facing angle
func Spawn_Car(Data: Array[Variant]) -> Node:
	var Car_Instance: Node3D = Car_Scene.instantiate()
	Car_Instance.transform.origin = Data[0]
	Car_Instance.rotation.y = Data[1]
	return Car_Instance

# Samples the floor until a spot keeps Minimum_Car_Spawn_Distance from every existing car,falling back to a plain random spot after the attempt budget
func Find_Car_Spawn_Position() -> Vector3:
	var Attempts: int = 0
	while Attempts < Maximum_Car_Spawn_Attempts:
		var Candidate: Vector3 = Random_Floor_Position(1.0)
		Attempts += 1
		# Each candidate must sit at least Minimum_Car_Spawn_Distance from every existing car
		var Clear: bool = true
		for Existing_Car: Node3D in Cars.get_children():
			if !is_instance_valid(Existing_Car):
				continue
			var Offset: Vector3 = Existing_Car.global_position - Candidate
			if Vector2(Offset.x,Offset.z).length() < Minimum_Car_Spawn_Distance:
				Clear = false
				break
		if Clear:
			return Candidate
	return Random_Floor_Position(1.0)

# Server side: drops a health box from above the floor until the map reaches the health box cap
func Try_Spawning_Health_Box() -> void:
	if Health_Boxes.get_child_count() >= Maximum_Health_Boxes:
		return
	# Dropping from 20 units up lets the physics engine settle the box onto the floor
	Health_Box_Spawner.spawn([Random_Floor_Position(1.0) + Vector3(0,20.0,0)])

# MultiplayerSpawner callback that builds a health box at the packed spawn position high enough to fall onto the floor
func Spawn_Health_Box(Data: Array[Variant]) -> Node:
	var Health_Box_Instance: Node3D = Health_Box_Scene.instantiate()
	Health_Box_Instance.transform.origin = Data[0]
	return Health_Box_Instance

# Server side: spawns a random enemy above the floor away from players until the enemy cap is reached
func Try_Spawning_Enemy() -> void:
	if Enemies.get_child_count() >= Maximum_Enemies:
		return
	var Spawn_Position: Vector3 = Random_Floor_Position(1.0)
	# An enemy landing on a player would be unfair,so nudge the spot away first
	Spawn_Position = Far_From_Players(Spawn_Position)
	# The same 20 unit drop as the health box
	Enemy_Spawner.spawn([Spawn_Position + Vector3(0,20.0,0)])

# Resamples the floor until a position keeps Minimum_Distance from every player horizontally,giving up after ten tries and returning the last sample
func Far_From_Players(Position: Vector3,Minimum_Distance: float = 20.0) -> Vector3:
	for Attempt: int in range(10):
		var Too_Close: bool = false
		for Player_Node: Node3D in get_tree().get_nodes_in_group("Player"):
			if !is_instance_valid(Player_Node):
				continue
			# Comparing only the horizontal plane means height never counts as distance
			var Flat_Player: Vector3 = Vector3(Player_Node.global_position.x,0.0,Player_Node.global_position.z)
			var Flat_Position: Vector3 = Vector3(Position.x,0.0,Position.z)
			if Flat_Player.distance_to(Flat_Position) < Minimum_Distance:
				Too_Close = true
				break
		if !Too_Close:
			return Position
		Position = Random_Floor_Position(1.0)
	# Ten resamples then accept the last spot so spawning never stalls
	return Position

# MultiplayerSpawner callback that picks one of the three enemy scenes at random and places it at the packed spawn position
func Spawn_Enemy(Data: Array[Variant]) -> Node:
	var Enemy_Scenes: Array[PackedScene] = [Enemy_Scene,Ram_Enemy_Scene,Bow_Enemy_Scene]
	var Enemy_Instance: Node3D = Enemy_Scenes.pick_random().instantiate()
	Enemy_Instance.transform.origin = Data[0]
	return Enemy_Instance

# True when the current game mode is capture the flag,which gates every flag path in this script
func Is_Capture_The_Flag() -> bool:
	return Lobby.Game_Mode == "CTF"

# Returns the team a flag belongs to,defaulting to Blue when the flag script exposes no Team property
func Get_Flag_Team(Flag: Node3D) -> String:
	if "Team" in Flag:
		return Flag.Team
	return "Blue"

# Returns the opposing team name for the team mode logic
func Other_Team(Team: String) -> String:
	return "Red" if Team == "Blue" else "Blue"

# Shows the flag stand only in capture the flag:every other mode leaves the flags out of sight with their triggers off,so a team deathmatch or free for all match never has a flag standing in the map to walk into.
func Apply_Capture_The_Flag_Visibility() -> void:
	var In_Mode: bool = Is_Capture_The_Flag()
	var Root: Node3D = get_node_or_null("Capture The Flag")
	if Root:
		Root.visible = In_Mode
	for Flag: Node3D in [Blue_Flag,Red_Flag]:
		if Flag == null:
			continue
		Flag.visible = In_Mode
		if "Collision Detection" in Flag:
			Flag.Collision_Detection.set_deferred("monitoring",In_Mode)
		if Flag.has_method("Set_Collision_Enabled"):
			Flag.Set_Collision_Enabled(In_Mode)

# Resets every capture the flag field for a fresh round,reparks both flags home with collisions on and refreshes the panel
func Setup_Capture_The_Flag() -> void:
	Capture_The_Flag_Round_Ended = false
	Capture_The_Flag_Flag_Return_Timer = 0.0
	Capture_The_Flag_Returning_Flag = null
	Capture_The_Flag_Blue_Hold_Time = 0.0
	Capture_The_Flag_Red_Hold_Time = 0.0
	Configure_Flag_Base_Positions()
	Apply_Capture_The_Flag_Visibility()
	# A mode that is not capture the flag has no flags to reset and no panel to show
	if !Is_Capture_The_Flag():
		if Capture_The_Flag_Heads_Up_Display:
			Capture_The_Flag_Heads_Up_Display.visible = false
		return
	if Blue_Flag && Red_Flag:
		for Flag: Node3D in [Blue_Flag,Red_Flag]:
			Flag.Held = false
			Flag.Held_By = null
			Flag.At_Base = true
			Flag.global_position = Flag.Home_Position
			if "Collision Detection" in Flag:
				Flag.Collision_Detection.monitoring = true
			if Flag.has_method("Set_Collision_Enabled"):
				Flag.Set_Collision_Enabled(true)
			Flag.visible = true
	Apply_Flag_Colors()
	if Capture_The_Flag_Heads_Up_Display:
		Capture_The_Flag_Heads_Up_Display.visible = Is_Capture_The_Flag()
		Update_Capture_The_Flag_Heads_Up_Display()

# Reads the base markers so each flag knows its home position,falling back to the authored scene position when a marker is missing
func Configure_Flag_Base_Positions() -> void:
	if !Blue_Flag || !Red_Flag:
		return
	var Blue_Base: Marker3D = get_node_or_null("Capture The Flag/Blue Base")
	var Red_Base: Marker3D = get_node_or_null("Capture The Flag/Red Base")
	if Blue_Base:
		Blue_Flag.Home_Position = Blue_Base.global_position
	if Red_Base:
		Red_Flag.Home_Position = Red_Base.global_position
	# Without base markers fall back to wherever the flag was authored in the scene
	if Blue_Flag.Home_Position == Vector3.ZERO:
		Blue_Flag.Home_Position = Blue_Flag.global_position
	if Red_Flag.Home_Position == Vector3.ZERO:
		Red_Flag.Home_Position = Red_Flag.global_position

# Paints both flags with their team colors taken from the Lobby palette
func Apply_Flag_Colors() -> void:
	if !Blue_Flag || !Red_Flag:
		return
	Set_Flag_Color(Blue_Flag,Lobby.Get_Team_Color("Blue"))
	Set_Flag_Color(Red_Flag,Lobby.Get_Team_Color("Red"))

# Applies the team color to the flag body and a translucent glowing ring to the base,creating override materials when the scene has none
func Set_Flag_Color(Flag: Node3D,Flag_Color: Color) -> void:
	if !Flag || !Flag.has_node("Model"):
		return
	var Model: Node3D = Flag.get_node("Model")
	var Flag_Body: MeshInstance3D = Model.get_node_or_null("Flag Body")
	if Flag_Body:
		var material: StandardMaterial3D = Flag_Body.material_override
		if material == null:
			material = StandardMaterial3D.new()
		material.albedo_color = Flag_Color
		Flag_Body.material_override = material
	var Base: MeshInstance3D = Model.get_node_or_null("Base")
	if Base:
		var Base_Material: StandardMaterial3D = Base.material_override
		if Base_Material == null:
			Base_Material = StandardMaterial3D.new()
		# A 40 percent opaque emissive ring glows without hiding the floor and TRANSPARENCY_ALPHA below makes the alpha take effect
		Base_Material.albedo_color = Color(Flag_Color.r,Flag_Color.g,Flag_Color.b,0.4)
		Base_Material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		Base_Material.emission_enabled = true
		Base_Material.emission = Flag_Color
		Base.material_override = Base_Material

@rpc("any_peer","reliable")
# Remote procedure call a client fires when it believes it reached a flag;the server revalidates everything before any flag actually changes hands
func Request_Flag_Pickup(Flag_Path: NodePath) -> void:
	# Only the server resolves pickups and only while the round is still live
	if !multiplayer.is_server() || !Is_Capture_The_Flag() || Capture_The_Flag_Round_Ended:
		return
	var Flag: Node3D = get_node_or_null(Flag_Path)
	if Flag == null || !Flag.is_in_group("Flag"):
		return
	var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
	# A local call reports sender zero,so fall back to this peer's own identifier
	if Sender_Identifier == 0:
		Sender_Identifier = multiplayer.get_unique_id()
	var Body: Node3D = Get_Player_Node(Sender_Identifier)
	if Body == null:
		return
	On_Flag_Pickup(Flag,Body)

# Finds a player body by the peer identifier encoded in its node name,returning null while that player is not in the tree
func Get_Player_Node(Identifier: int) -> Node3D:
	for Player: Node in get_tree().get_nodes_in_group("Player"):
		if Player is Node3D && Player.name.is_valid_int() && Player.name.to_int() == Identifier:
			return Player
	return null

# Server only flag handover: verifies the flag is free,the carrier is on the enemy team and close enough,then marks it held and synchronizes the state
func On_Flag_Pickup(Flag: Node3D,Body: Node3D) -> void:
	if !multiplayer.is_server() || !Is_Capture_The_Flag() || Capture_The_Flag_Round_Ended:
		return
	if Flag.Held || Flag != Blue_Flag && Flag != Red_Flag:
		return
	if !Body.name.is_valid_int():
		return
	var Carrier_Identifier: int = Body.name.to_int()
	var Carrier_Team: String = Lobby.Player_Teams.get(Carrier_Identifier,"")
	# A player who joined after the teams were drawn still gets one before their first pickup is judged
	if Carrier_Team.is_empty():
		Lobby.Assign_Team(Carrier_Identifier)
		Carrier_Team = Lobby.Player_Teams.get(Carrier_Identifier,"")
	if Carrier_Team.is_empty() || Carrier_Team == Get_Flag_Team(Flag):
		return
	if Body.global_position.distance_to(Flag.global_position) > Capture_The_Flag_Pickup_Radius:
		return
	Flag.Held = true
	Flag.Held_By = Body
	Flag.At_Base = false
	# Lets movement API consumers such as challenges react to the pickup
	MovementAPI.Dispatch("Flag_Captured",[Flag,Body])
	if "Collision Detection" in Flag:
		Flag.Collision_Detection.set_deferred("monitoring",false)
	if Flag.has_method("Set_Collision_Enabled"):
		Flag.Set_Collision_Enabled(false)
	var Carrier_Name: String = Lobby.Player_Names.get(Carrier_Identifier,str(Carrier_Identifier))
	Lobby.Server_Chat.rpc("%s took the %s flag!" % [Carrier_Name,Get_Flag_Team(Flag)])
	Update_Capture_The_Flag_Heads_Up_Display()
	Sync_Capture_The_Flag_State.rpc(Capture_The_Flag_Blue_Hold_Time,Capture_The_Flag_Red_Hold_Time,Get_Flag_Holder_Identifier(Blue_Flag),Get_Flag_Holder_Identifier(Red_Flag))

# Climbs the local body onto a free enemy flag:the check runs on the peer that owns the body,so a grab happens where the player actually is,and the request it sends is revalidated by the server before the flag moves.
func Process_Flag_Pickup_Requests(delta: float) -> void:
	if !Is_Capture_The_Flag() || Capture_The_Flag_Round_Ended:
		return
	Flag_Pickup_Check_Accumulator += delta
	if Flag_Pickup_Check_Accumulator < 0.1:
		return
	Flag_Pickup_Check_Accumulator = 0.0
	var Body: Node3D = Local_Player
	if Body == null || !is_instance_valid(Body) || !Body.is_multiplayer_authority():
		return
	if "Health" in Body && Body.Health <= 0:
		return
	if !Body.name.is_valid_int():
		return
	# Teams can still be missing on a fresh peer,so an empty team only skips the own flag check and leaves the verdict to the server
	var Carrier_Team: String = Lobby.Player_Teams.get(Body.name.to_int(),"")
	for Flag: Node3D in [Blue_Flag,Red_Flag]:
		# A dropped flag is free to grab again,so only a held flag is skipped here and the server has the final say
		if Flag == null || !is_instance_valid(Flag) || Flag.Held:
			continue
		# A team never picks up its own flag
		if Carrier_Team == Get_Flag_Team(Flag):
			continue
		if Body.global_position.distance_to(Flag.global_position) > Capture_The_Flag_Pickup_Radius:
			continue
		if multiplayer.has_multiplayer_peer():
			Request_Flag_Pickup.rpc_id(1,Flag.get_path())
		else:
			On_Flag_Pickup(Flag,Body)
		return

# Server side sweep that hands a free enemy flag to any body standing on it,so a pickup never depends on the owning client noticing it first
func Process_Server_Flag_Pickups() -> void:
	if !multiplayer.is_server():
		return
	for Player: Node in get_tree().get_nodes_in_group("Player"):
		if !(Player is Node3D) || !Player.name.is_valid_int():
			continue
		if "Health" in Player && Player.Health <= 0:
			continue
		var Player_Team: String = Lobby.Player_Teams.get(Player.name.to_int(),"")
		if Player_Team.is_empty():
			continue
		for Flag: Node3D in [Blue_Flag,Red_Flag]:
			if Flag == null || !is_instance_valid(Flag) || Flag.Held:
				continue
			if Player_Team == Get_Flag_Team(Flag):
				continue
			if Player.global_position.distance_to(Flag.global_position) > Capture_The_Flag_Pickup_Radius:
				continue
			On_Flag_Pickup(Flag,Player)

# Returns the peer identifier of the player carrying the flag,or 0 when the flag is unheld or its carrier has left
func Get_Flag_Holder_Identifier(Flag: Node3D) -> int:
	if Flag && Flag.Held && Flag.Held_By && is_instance_valid(Flag.Held_By) && Flag.Held_By.name.is_valid_int():
		return Flag.Held_By.name.to_int()
	return 0

# Server side: releases a held flag where it fell,resets that team's progress,restores collision and starts the return timeout
func Drop_Flag(Flag: Node3D) -> void:
	if !multiplayer.is_server() || Flag == null:
		return
	var Holding_Team: String = Other_Team(Get_Flag_Team(Flag))
	if Holding_Team == "Blue":
		Capture_The_Flag_Blue_Hold_Time = 0.0
	else:
		Capture_The_Flag_Red_Hold_Time = 0.0
	Flag.Held = false
	Flag.Held_By = null
	Flag.At_Base = false
	Flag.Collision_Detection.monitoring = true
	if Flag.has_method("Set_Collision_Enabled"):
		Flag.Set_Collision_Enabled(true)
	# TODO: only one flag can be pending return at a time,so dropping the second flag overwrites the first return timer
	Capture_The_Flag_Returning_Flag = Flag
	Capture_The_Flag_Flag_Return_Timer = Capture_The_Flag_Flag_Return_Timeout
	Lobby.Server_Chat.rpc("The %s flag was dropped!" % Get_Flag_Team(Flag))
	Update_Capture_The_Flag_Heads_Up_Display()

# Snaps a flag back to its base,re-enables collision,clears the return timer and announces it in the match chat
func Return_Flag(Flag: Node3D) -> void:
	if Flag == null:
		return
	Flag.Held = false
	Flag.Held_By = null
	Flag.At_Base = true
	Flag.global_position = Flag.Home_Position
	Flag.Collision_Detection.monitoring = true
	if Flag.has_method("Set_Collision_Enabled"):
		Flag.Set_Collision_Enabled(true)
	Flag.visible = true
	if Capture_The_Flag_Returning_Flag == Flag:
		Capture_The_Flag_Returning_Flag = null
		Capture_The_Flag_Flag_Return_Timer = 0.0
	Lobby.Server_Chat.rpc("The %s flag has returned to base!" % Get_Flag_Team(Flag))
	Update_Capture_The_Flag_Heads_Up_Display()

# Server side rules each frame: counts down abandoned flags,rides held flags on their carrier,accumulates hold time and broadcasts the state four times a second
func Process_Capture_The_Flag(delta: float) -> void:
	if !multiplayer.is_server():
		return
	if Capture_The_Flag_Round_Ended:
		return
	if Capture_The_Flag_Returning_Flag != null && is_instance_valid(Capture_The_Flag_Returning_Flag):
		Capture_The_Flag_Flag_Return_Timer = maxf(0.0,Capture_The_Flag_Flag_Return_Timer - delta)
		if Capture_The_Flag_Flag_Return_Timer <= 0.0:
			Return_Flag(Capture_The_Flag_Returning_Flag)
	for Flag: Node3D in [Blue_Flag,Red_Flag]:
		if Flag == null:
			continue
		if Flag.Held && Flag.Held_By && is_instance_valid(Flag.Held_By):
			var Carrier: Node3D = Flag.Held_By
			if !Carrier.name.is_valid_int() || "Health" in Carrier && Carrier.Health <= 0:
				Drop_Flag(Flag)
				continue
			# The flag rides the carrier's shoulder using their facing direction so it reads as carried
			Flag.global_position = Carrier.global_position + Carrier.transform.basis * Vector3(-0.75,0.9,0.2)
			var Holding_Team: String = Other_Team(Get_Flag_Team(Flag))
			if Holding_Team == "Blue":
				Capture_The_Flag_Blue_Hold_Time += delta
				if Capture_The_Flag_Blue_Hold_Time >= Capture_The_Flag_Hold_Time_To_Win:
					Declare_Capture_The_Flag_Win("Blue")
			else:
				Capture_The_Flag_Red_Hold_Time += delta
				if Capture_The_Flag_Red_Hold_Time >= Capture_The_Flag_Hold_Time_To_Win:
					Declare_Capture_The_Flag_Win("Red")
	Capture_The_Flag_Sync_Accumulator += delta
	# Broadcasting four times a second keeps the hold bars smooth without chattering the network
	if Capture_The_Flag_Sync_Accumulator >= 0.25:
		Capture_The_Flag_Sync_Accumulator = 0.0
		Sync_Capture_The_Flag_State.rpc(Capture_The_Flag_Blue_Hold_Time,Capture_The_Flag_Red_Hold_Time,Get_Flag_Holder_Identifier(Blue_Flag),Get_Flag_Holder_Identifier(Red_Flag))
		Update_Capture_The_Flag_Heads_Up_Display()

# Ends the round once for the winning team and hands the result to the Lobby to broadcast
func Declare_Capture_The_Flag_Win(Team: String) -> void:
	if Capture_The_Flag_Round_Ended:
		return
	# The ended flag stops a second win landing before the round tears down
	Capture_The_Flag_Round_Ended = true
	Lobby.End_Capture_The_Flag_Round(Team)

@rpc("authority","call_local","reliable")
# Remote procedure call that mirrors the server's hold timers onto every client so the panel counts up without each client simulating the rules
func Sync_Capture_The_Flag_State(Blue_Hold: float,Red_Hold: float,_Blue_Holder: int,_Red_Holder: int) -> void:
	# TODO: the holder identifiers reach every client but nothing draws them;add a carrier marker on the map or drop them from this remote procedure call
	Capture_The_Flag_Blue_Hold_Time = Blue_Hold
	Capture_The_Flag_Red_Hold_Time = Red_Hold
	Update_Capture_The_Flag_Heads_Up_Display()

# Refreshes the capture the flag panel: each team's hold progress and the mode explanation
func Update_Capture_The_Flag_Heads_Up_Display() -> void:
	if Capture_The_Flag_Heads_Up_Display == null || !Capture_The_Flag_Heads_Up_Display.visible:
		return
	if Capture_The_Flag_Blue_Label:
		Capture_The_Flag_Blue_Label.text = "Blue %s: %.1fs / %.0fs" % [Get_Holder_Text(Blue_Flag),Capture_The_Flag_Blue_Hold_Time,Capture_The_Flag_Hold_Time_To_Win]
	if Capture_The_Flag_Red_Label:
		Capture_The_Flag_Red_Label.text = "Red %s: %.1fs / %.0fs" % [Get_Holder_Text(Red_Flag),Capture_The_Flag_Red_Hold_Time,Capture_The_Flag_Hold_Time_To_Win]
	if Capture_The_Flag_Status_Label:
		Capture_The_Flag_Status_Label.text = "CTF - Hold the enemy flag %.0f seconds to win!" % Capture_The_Flag_Hold_Time_To_Win

# Describes a flag for the panel: who holds it,that it was dropped or that it sits at its base
func Get_Holder_Text(Flag: Node3D) -> String:
	if Flag == null:
		return ""
	if Flag.Held && Flag.Held_By && is_instance_valid(Flag.Held_By):
		var Identifier: int = Flag.Held_By.name.to_int() if Flag.Held_By.name.is_valid_int() else 0
		var Name: String = Lobby.Player_Names.get(Identifier,"")
		return "held by " + (Name if !Name.is_empty() else str(Identifier))
	if !Flag.At_Base:
		return "dropped"
	return "at base"

# Samples a random point on the stage floor,inset by Margin from every edge and held just above the surface
func Random_Floor_Position(Margin: float) -> Vector3:
	var Random_X_Position: float = randf_range(Floor.global_position.x - (Floor.size.x / 2.0) + Margin,Floor.global_position.x + (Floor.size.x / 2.0) - Margin)
	var Random_Z_Position: float = randf_range(Floor.global_position.z - (Floor.size.z / 2.0) + Margin,Floor.global_position.z + (Floor.size.z / 2.0) - Margin)
	# 0.3 hovers just above the floor surface so spawned things are not stuck in it
	return Vector3(Random_X_Position,0.3,Random_Z_Position)
func Give_Portal_Gun_To_Local_Player() -> void:
	await get_tree().create_timer(0.3).timeout
	var Players = get_tree().get_nodes_in_group("Player")
	for P in Players:
		if P.is_multiplayer_authority() && P.has_method("Give_Portal_Gun") && !P.Has_Portal_Gun:
			P.Give_Portal_Gun()
			return


