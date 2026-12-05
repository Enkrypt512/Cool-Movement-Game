# ============================================================================
#  Multiplayer
# ----------------------------------------------------------------------------
#  The multiplayer lobby scene: handles creating and joining network games.
#
#  The lobby user interface lets players:
#   - Start a new host game
#   - Join an existing game by internet protocol address
#   - Leave the lobby and return to the main menu
#   - Set their username
#   - Refresh the server list
#
# Network state is managed through the Lobby autoload, which persists across scene changes and handles peer connections, match configuration and the synchronisation of game state between all connected clients.
#
#  Modified by MovementAPI hooks for modded network behaviour.
# ============================================================================

extends Control
class_name Multiplayer

@onready var Host: Button = $Host
@onready var Join: Button = $Join
@onready var Main: Control = $"."
@onready var Start: Button = $"../Main/Start"
@onready var Settings_Button: Button = $"../Main/Settings Button"
@onready var Quit: Button = $"../Main/Quit"
@onready var Start_Game_Button: Button = $"Start Game"
@onready var Stop_Hosting: Button = $"Stop Hosting"
@onready var Leave: Button = $Leave
@onready var Username: LineEdit = $Username
@onready var Server_List: ItemList = $"Server List"
@onready var Refresh: Button = $Refresh
@onready var Player_List: ItemList = $"Player List"
@onready var Chat_Log: RichTextLabel = $"Chat Log"
@onready var Chat_Input: LineEdit = $"Chat Input"
@onready var Command_Suggestions: PopupPanel = $"Command Suggestions"
@onready var Suggestion_List: ItemList = $"Command Suggestions/Suggestion List"
@onready var Emoji_Button: Button = $"Emoji Button"
@onready var Emoji_Popup: PopupPanel = $"Emoji Popup"
@onready var Emoji_Grid: GridContainer = $"Emoji Popup/Emoji Grid"
@onready var Status: Label = $"Status"
@onready var Address_Input: LineEdit = $"IP Address"
@onready var Server_Password_Input: LineEdit = $"Server Password"
@onready var Maximum_Players_Spin: SpinBox = $"Max Players Spin"
@onready var Maximum_Players_Label: Label = $"Max Players Label"
@onready var Game_Mode_Label: Label = $"Game Mode Label"
@onready var Game_Mode_Select: OptionButton = $"Game Mode Select"
@onready var Stage_Select_Label: Label = $"Stage Select Label"
@onready var Stage_Select_Dropdown: OptionButton = $"Stage Select Dropdown"
@onready var Back: Button = $"Back"
@onready var Players_In_Menu: Label = $"Players In Menu"

@export var Port: int = 8789
@export var Emoji_Columns: int = 8
@export var Emoji_Cell_Size: Vector2 = Vector2(36,36)

var Emoji_Popup_Size: Vector2i = Vector2i(0,0)
var Suggestion_Index: int = 0
var Chat_History: Array[String] = []
var Chat_History_Index: int = 0
var Peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
var Join_Rejected: bool = false
var Locked_Join_Pending: bool = false

# Wires every multiplayer signal and menu control,builds the emoji grid and syncs the whole panel to the current connection state
func _ready() -> void:
	multiplayer.peer_connected.connect(Player_Connected)
	multiplayer.peer_disconnected.connect(Player_Disconnected)
	multiplayer.connected_to_server.connect(Connected_To_Server)
	multiplayer.connection_failed.connect(Connection_To_Server_Failed)
	multiplayer.server_disconnected.connect(On_Server_Disconnected)
	Host.pressed.connect(On_Host_Pressed)
	Join.pressed.connect(On_Join_Pressed)
	Start_Game_Button.pressed.connect(On_Start_Game_Pressed)
	Stop_Hosting.pressed.connect(On_Stop_Hosting_Pressed)
	Leave.pressed.connect(On_Leave_Pressed)
	Refresh.pressed.connect(On_Refresh_Pressed)
	Server_Password_Input.text_changed.connect(On_Server_Password_Changed)
	Maximum_Players_Spin.value_changed.connect(On_Maximum_Players_Changed)
	Game_Mode_Select.item_selected.connect(On_Game_Mode_Selected)
	Stage_Select_Dropdown.item_selected.connect(On_Stage_Selected)
	Server_List.item_activated.connect(On_Server_Selected)
	Chat_Input.text_submitted.connect(On_Chat_Submitted)
	Chat_Input.text_changed.connect(On_Chat_Text_Changed)
	Chat_Input.gui_input.connect(On_Chat_Input)
	Suggestion_List.item_clicked.connect(On_Suggestion_Selected)
	Suggestion_List.item_activated.connect(On_Suggestion_Selected)
	Emoji_Button.pressed.connect(Toggle_Emoji_Popup)
	Populate_Emoji_Grid()
	# The name handler keeps every copy in step: Lobby state,local list and the server registration when connected
	Username.text_changed.connect(func(Text: String):
		var Clean: String = Text.strip_edges()
		if Clean.is_empty():
			return
		Lobby.Set_Player_Name(Clean)
		Update_Player_List()
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			Lobby.Register_Name.rpc_id(1,Clean)
		else:
			Lobby.Send_Global_Presence()
	)
	Lobby.Server_List_Changed.connect(Update_Server_List)
	Lobby.Player_List_Changed.connect(Update_Player_List)
	Lobby.Chat_Changed.connect(Update_Chat)
	Lobby.Global_Chat_Changed.connect(Update_Chat)
	Lobby.Global_Participants_Changed.connect(Update_Player_List)
	Lobby.Admin_Changed.connect(Update_Interface_State)
	Lobby.Multiplayer_Reset.connect(Update_Interface_State)
	Lobby.Join_Rejected.connect(On_Join_Rejected)
	Update_Server_List()
	Update_Player_List()
	Update_Chat()
	Update_Interface_State()

# Cycles chat history with the arrow keys while the chat input has focus;everything else belongs to the focused control
func _input(Event: InputEvent) -> void:
	if Event is InputEventKey && Event.pressed && !Event.is_echo() && Chat_Input.has_focus():
		if Event.keycode == KEY_UP || Event.keycode == KEY_DOWN:
			Cycle_Chat_History(Event.keycode == KEY_UP)
			Chat_Input.accept_event()
			get_viewport().set_input_as_handled()

# Logs a newly connected peer and refreshes the menu player list
func Player_Connected(Player_Identifier: int) -> void:
	print("Player Connected To Server Successfully!:",Player_Identifier)
	Update_Player_List()

# Logs a departed peer and refreshes the menu player list
func Player_Disconnected(Player_Identifier: int) -> void:
	print("Player Disconnected From Server:",Player_Identifier)
	Update_Player_List()

# Marks the connection live in the status label and refreshes the panel for the waiting state
func Connected_To_Server() -> void:
	Status.text = "Connected! Waiting for the host to start the game..."
	print("Connected To Server Successfully!")
	Update_Interface_State()

# Drops the failed peer so the menu returns to the joinable state and shows the failure
func Connection_To_Server_Failed() -> void:
	Reset_Peer()
	Status.text = "Failed to connect."
	print("Connection To Server Failed")
	Update_Interface_State()

# Tears down after the host vanished: closes the peer,unadvertises and clears names;the rejection path suppressed its own message
func On_Server_Disconnected() -> void:
	Reset_Peer()
	Lobby.Stop_Advertising()
	Lobby.Player_Names.clear()
	Update_Player_List()
	if !Join_Rejected:
		Status.text = "The host stopped the game."
	Join_Rejected = false
	Update_Interface_State()

# Shows the server's rejection reason such as a wrong password or a full game,tears the connection down and returns the menu to the joinable state
func On_Join_Rejected(Reason: String) -> void:
	Join_Rejected = true
	Reset_Peer()
	Lobby.Stop_Advertising()
	Lobby.Player_Names.clear()
	Update_Player_List()
	Status.text = Reason
	print("PROBE JOIN REJECTED: ",Reason)
	Update_Interface_State()

# Closes the current peer when it is still open and swaps MultiplayerAPI to the offline peer so the menu works again
func Reset_Peer() -> void:
	if Peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		Peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

# Creates the ENet server on the configured port,marks this peer as the Lobby admin and starts advertising in the lobby browser
func On_Host_Pressed() -> void:
	Locked_Join_Pending = false
	Lobby.Server_Password = Server_Password_Input.text.strip_edges()
	# The 2-32 range matches what the dedicated server accepts
	Lobby.Maximum_Players = clamp(int(Maximum_Players_Spin.value),2,32)
	Lobby.Reset_Game_Rules()
	Reset_Peer()
	# 33 channels with range coder compression keep bandwidth down for every connected peer
	var error: Error = Peer.create_server(Port,33)
	if error != OK:
		Status.text = "Failed to host: " + error_string(error)
		print("Failed to host: ",error)
		return
	Peer.get_host().compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.set_multiplayer_peer(Peer)
	# Godot always hands the server the unique identifier 1
	Lobby.Admin_Peer = 1
	Lobby.Start_Advertising()
	Lobby.Set_Name.rpc(1,Lobby.Player_Name)
	Status.text = "Hosted On:" + Lobby.Get_Local_Address() + ":" + str(Port)
	print("Hosted On:" + Lobby.Get_Local_Address() + ":" + str(Port))
	Update_Interface_State()

# Keeps the Lobby password in step while the host edits the password field
func On_Server_Password_Changed(Text: String) -> void:
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer) || !multiplayer.is_server():
		return
	Lobby.Server_Password = Text.strip_edges()

# Keeps the Lobby player cap in step while the host edits the spin box,clamped to the accepted range
func On_Maximum_Players_Changed(Value: float) -> void:
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer) || !multiplayer.is_server():
		return
	Lobby.Maximum_Players = clampi(int(Value),2,32)

# Applies the chosen game mode to the Lobby when the host picks a row and refreshes the panel
func On_Game_Mode_Selected(Index: int) -> void:
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer) || !multiplayer.is_server():
		return
	if Game_Mode_Select == null || Index < 0 || Index >= Game_Mode_Select.item_count:
		return
	Lobby.Set_Game_Mode(Game_Mode_Select.get_item_text(Index))
	Update_Interface_State()

# Fills the stage dropdown with unlocked stages only and preselects the Lobby choice,falling back to the last entry
func Populate_Stage_Select() -> void:
	if Stage_Select_Dropdown == null:
		return
	Stage_Select_Dropdown.clear()
	var Unlocked_Stages: Array[String] = []
	for Stage_Key: String in GameManager.Get_All_Stages():
		if GameManager.Is_Stage_Unlocked(Stage_Key):
			Unlocked_Stages.append(Stage_Key)
	# Stage mods are offered next to the campaign stages,so a custom stage can be hosted like any other.
	for Entry: Dictionary in GameManager.Get_Custom_Stages():
		var Custom_Key: String = str(Entry.get("Key",""))
		if !Custom_Key.is_empty() && !Unlocked_Stages.has(Custom_Key):
			Unlocked_Stages.append(Custom_Key)
	for Stage_Key: String in Unlocked_Stages:
		Stage_Select_Dropdown.add_item(Stage_Key)
	var Match_Index: int = Stage_Select_Dropdown.get_item_index(maxi(0,Stage_Select_Dropdown.item_count - 1))
	for Match_Index_Iteration: int in range(Unlocked_Stages.size()):
		if Unlocked_Stages[Match_Index_Iteration] == Lobby.Selected_Stage:
			Match_Index = Match_Index_Iteration
			break
	if Stage_Select_Dropdown.item_count > 0:
		Stage_Select_Dropdown.select(Match_Index)
		Lobby.Selected_Stage = Unlocked_Stages[Match_Index]
		GameManager.Current_Stage = Lobby.Selected_Stage

# Applies the chosen stage to the Lobby and the GameManager when the host picks a row
func On_Stage_Selected(Index: int) -> void:
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer) || !multiplayer.is_server():
		return
	if Stage_Select_Dropdown == null || Index < 0 || Index >= Stage_Select_Dropdown.item_count:
		return
	Lobby.Selected_Stage = Stage_Select_Dropdown.get_item_text(Index)
	GameManager.Current_Stage = Lobby.Selected_Stage

# Parses the address field into an address and a port,validates the port and starts the ENet client connection
func On_Join_Pressed() -> void:
	Locked_Join_Pending = false
	Lobby.Server_Password = Server_Password_Input.text.strip_edges()
	var Manual: String = Address_Input.text.strip_edges()
	# TODO: the last colon always reads as the port separator,so a bare Internet Protocol v6 address cannot be joined here
	var Parts: PackedStringArray = Manual.rsplit(":",true,1)
	if Parts.size() != 2 || Parts[0].is_empty() || !Parts[1].is_valid_int():
		Status.text = "Enter an IP and Port to join (e.g. 192.168.1.5:8789)."
		return
	var Target_Port: int = Parts[1].to_int()
	if Target_Port < 1 || Target_Port > 65535:
		Status.text = "Invalid port.Use 1-65535 (default 8789)."
		return
	Reset_Peer()
	Lobby.Stop_Advertising()
	var error: Error = Peer.create_client(Parts[0],Target_Port)
	if error != OK:
		Status.text = "Failed to join " + Parts[0] + ":" + str(Target_Port) + " (" + error_string(error) + ")"
		print("Failed to join: ",error)
		return
	Peer.get_host().compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.set_multiplayer_peer(Peer)
	Status.text = "Joining:" + Parts[0] + ":" + str(Target_Port) + "..."
	Update_Interface_State()

# Stops hosting through the Lobby reset and returns the panel to the offline state
func On_Stop_Hosting_Pressed() -> void:
	Lobby.Reset_Multiplayer()
	Locked_Join_Pending = false
	Update_Player_List()
	Status.text = "Stopped hosting."
	Update_Interface_State()

# Leaves the current session through the Lobby reset and returns the panel to the offline state
func On_Leave_Pressed() -> void:
	Lobby.Reset_Multiplayer()
	Locked_Join_Pending = false
	Update_Player_List()
	Status.text = "Left the game."
	Update_Interface_State()

# The host broadcasts the start remote procedure call directly while an admin on another server asks that server to start on their behalf
func On_Start_Game_Pressed() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer && multiplayer.is_server():
		Status.text = ""
		# Only the server peer may broadcast the start remote procedure call;an admin on another server has to ask instead
		Start_Game.rpc()
	elif Lobby.Is_Admin:
		# An admin that is not the server asks the server to start on their behalf
		Lobby.Request_Start.rpc_id(1)

# Handles Enter in the menu chat: applies suggestions,runs /leave and local commands,then routes the message to the server chat or the global chat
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
	var Lower: String = Trimmed.to_lower()
	if Lower == "/leave" || Lower == "/l":
		Chat_Input.clear()
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			if multiplayer.is_server():
				On_Stop_Hosting_Pressed()
			else:
				On_Leave_Pressed()
		return
	if Lobby.Handle_Client_Command(Trimmed):
		Chat_Input.clear()
		return
	# With a live peer the host executes and broadcasts while clients send to the server
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		if multiplayer.is_server():
			if Trimmed.begins_with("/"):
				Lobby.Handle_Command(1,Trimmed)
			else:
				Lobby.Receive_Chat.rpc(Trimmed,1,Lobby.Player_Name)
		else:
			Lobby.Send_Chat.rpc(Trimmed,multiplayer.get_unique_id(),Lobby.Player_Name)
	# Without a peer commands run locally and messages go to the global menu chat
	else:
		if Trimmed.begins_with("/"):
			Lobby.Handle_Command(1,Trimmed)
		else:
			Lobby.Send_Global_Chat(Trimmed)
	Add_To_Chat_History(Trimmed)
	Chat_Input.clear()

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
	var Popup_Height: float = min(float(Completions.size() * 24) + 8.0,150.0)
	var Popup_X: float = maxf(0.0,Chat_Input.global_position.x)
	var Popup_Y: float = maxf(0.0,Chat_Input.global_position.y - Popup_Height - 4.0)
	Command_Suggestions.popup(Rect2i(int(Popup_X),int(Popup_Y),int(Chat_Input.size.x),int(Popup_Height)))
	Suggestion_List.select(Suggestion_Index)

# Handles arrow keys and Tab inside the menu chat input: cycling history or walking the suggestion list
func On_Chat_Input(Event: InputEvent) -> void:
	if !(Event is InputEventKey) || !Event.pressed:
		return
	var Key: int = Event.keycode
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

# Builds the emoji picker from Lobby.Emojis and precomputes the popup size so the toggle can position it without a layout pass
func Populate_Emoji_Grid() -> void:
	var Rows: int = ceili(float(Lobby.Emojis.size()) / Emoji_Columns)
	Emoji_Grid.columns = Emoji_Columns
	Emoji_Grid.custom_minimum_size = Vector2(Emoji_Columns * Emoji_Cell_Size.x,Rows * Emoji_Cell_Size.y)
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
	var Y: int = maxi(0,int(Emoji_Button.global_position.y) - Emoji_Popup_Size.y - 4)
	Emoji_Popup.popup(Rect2i(X,Y,Emoji_Popup_Size.x,Emoji_Popup_Size.y))

# Rebuilds the lobby browser from the advertised servers,tagging each row with its state,lock and remaining round time
func Update_Server_List() -> void:
	Server_List.clear()
	# TODO: rows are rebuilt from the advertised dictionary on every refresh,so a click landing after a refresh joins whatever moved into that row
	for Server_Data: Dictionary in Lobby.Servers.values():
		var Maximum_Players: int = int(Server_Data.get("Max Players",17))
		var State_Marker: String
		if Server_Data.get("Playing",false):
			State_Marker = " [IN MATCH]"
		else:
			State_Marker = " [LOBBY]"
		var Lock_Marker: String
		if Server_Data.get("Has Password",false):
			Lock_Marker = " [Locked]"
		else:
			Lock_Marker = ""
		var Time_Text: String = ""
		if Server_Data.get("Playing",false):
			var Seconds_Left: int = int(Server_Data.get("Time Left",0))
			Time_Text = "  [%d:%02d left]" % [Seconds_Left / 60,Seconds_Left % 60]
		Server_List.add_item("%s (%d/%d%s)%s  %s:%d%s" % [Server_Data["Name"],Server_Data["Players"],Maximum_Players,State_Marker,Time_Text,Server_Data["IP"],Server_Data["Port"],Lock_Marker])

# Clears any pending locked join and asks the Lobby for a fresh lobby browser snapshot
func On_Refresh_Pressed() -> void:
	Locked_Join_Pending = false
	Update_Interface_State()
	Lobby.Refresh_Now()

# Double click join from the browser: fills the address,notes password requirements and starts the connection
func On_Server_Selected(Index: int) -> void:
	var Server_Data: Dictionary = Lobby.Servers.values()[Index]
	# Remembering the locked join keeps the password field visible until a password is typed
	Locked_Join_Pending = Server_Data.get("Has Password",false)
	Update_Interface_State()
	Address_Input.text = "%s:%d" % [Server_Data["IP"],Server_Data["Port"]]
	if Server_Data.get("Has Password",false) && Server_Password_Input.text.strip_edges().is_empty():
		Status.text = "This server requires a password - enter it in the Server Password field,then double-click again."
		return
	if Server_Data.get("Playing",false):
		# A server already in a match still accepts the connection;the player waits for the next round
		Status.text = "Joining - you'll be sent in at the next round."
	On_Join_Pressed()

# Rebuilds the menu player list: match peers tinted by team when connected,otherwise everyone lingering in the menu
func Update_Player_List() -> void:
	if multiplayer == null:
		return
	Player_List.clear()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		if Lobby.Player_Names.size() <= 1:
			Player_List.add_item(Localization.Translate("You"))
		else:
			for Player_Identifier: int in Lobby.Player_Names:
				var Display: String
				if Player_Identifier == multiplayer.get_unique_id():
					Display = Localization.Translate("You: ") + Lobby.Player_Names.get(Player_Identifier,Lobby.Player_Name)
				else:
					Display = "%d: %s" % [Player_Identifier,Lobby.Get_Display_Name(Player_Identifier)]
				var Item_Index: int = Player_List.add_item(Display)
				# Team colors only exist once the server has assigned teams
				if Lobby.Player_Teams.has(Player_Identifier):
					Player_List.set_item_custom_fg_color(Item_Index,Lobby.Get_Team_Color(Lobby.Player_Teams[Player_Identifier]))
	else:
		Player_List.add_item(Localization.Translate("You"))
		# Without a match peer the list shows everyone lingering in the menu
		for Sender_Identifier: String in Lobby.Global_Participants:
			Player_List.add_item(Lobby.Global_Participants[Sender_Identifier]["Name"])

# Shows the match chat when connected and the global menu chat otherwise,adjusting the input placeholder to match
func Update_Chat() -> void:
	if multiplayer == null:
		return
	var In_Server: bool = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	if In_Server:
		# Connected players read the match chat
		Chat_Log.text = "\n".join(Lobby.Chat_Log)
		if Lobby.Team_Chat_Enabled:
			Chat_Input.placeholder_text = Localization.Translate("Team Chat - Type A Message And Press Enter....")
		else:
			Chat_Input.placeholder_text = Localization.Translate("Type A Message And Press Enter....")
	else:
		# Offline the menu reads the global chat shared by everyone in the lobby browser
		Chat_Log.text = "\n".join(Lobby.Global_Chat_Log)
		Chat_Input.placeholder_text = Localization.Translate("Global Chat - Type A Message And Press Enter....")
	Update_Presence_Label()

# Shows how many people sit in the menu global chat whenever no match is joined
func Update_Presence_Label() -> void:
	var In_Server: bool = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	Players_In_Menu.visible = !In_Server
	if !In_Server:
		Players_In_Menu.text = Localization.Translate("Players in menu:") + " " + str(Lobby.Global_Participants.size() + 1)

# One switch for the whole menu: offline shows host and join controls,while connected it splits into host only or client only controls
func Update_Interface_State() -> void:
	if multiplayer == null:
		return
	var Connected: bool = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	var Is_Host: bool = Connected && multiplayer.is_server()
	var Is_Client: bool = Connected && !multiplayer.is_server()
	Host.visible = !Connected
	Join.visible = !Connected
	Username.visible = !Connected
	Server_List.visible = !Connected
	Refresh.visible = !Connected
	Address_Input.visible = !Connected
	# Hosts always see the password field;joiners only see it for a locked server so they can type before retrying
	Server_Password_Input.visible = Is_Host || (!Connected && Locked_Join_Pending)
	Maximum_Players_Spin.visible = Is_Host
	Maximum_Players_Label.visible = Is_Host
	Game_Mode_Select.visible = Is_Host
	Game_Mode_Label.visible = Is_Host
	Back.visible = !Connected
	Start_Game_Button.visible = Connected && (Is_Host || Lobby.Is_Admin)
	Stop_Hosting.visible = Is_Host
	Leave.visible = Is_Client
	if Is_Host:
		Maximum_Players_Spin.set_value_no_signal(Lobby.Maximum_Players)
		Game_Mode_Select.select(Get_Game_Mode_Index(Lobby.Game_Mode))
		# Stage selection exists only in the stages mode and only the host controls it
		var Is_Stages_Mode: bool = Lobby.Game_Mode == "STAGES"
		if Is_Stages_Mode && Stage_Select_Dropdown.item_count == 0:
			Populate_Stage_Select()
		Stage_Select_Label.visible = Is_Stages_Mode
		Stage_Select_Dropdown.visible = Is_Stages_Mode
	else:
		Stage_Select_Label.visible = false
		Stage_Select_Dropdown.visible = false
	Update_Chat()

# Maps a game mode key to its dropdown row through the display name,falling back to the first row
func Get_Game_Mode_Index(Mode: String) -> int:
	var Target: String = Lobby.Get_Game_Mode_Display_Name(Mode).to_lower()
	for Index: int in range(Game_Mode_Select.item_count):
		var Item_Text: String = Game_Mode_Select.get_item_text(Index)
		if Item_Text.to_lower() == Target:
			return Index
	return 0

@rpc("authority","call_local","reliable")
# Remote procedure call that hides the menu and loads the scene that matches the game mode,choosing a default stage when none was selected
func Start_Game() -> void:
	Main.hide()
	Start.hide()
	Quit.hide()
	Settings_Button.hide()
	if Lobby.Game_Mode == "STAGES":
		if Lobby.Selected_Stage.is_empty():
			var Unlocked: Array[String] = []
			for Stage_Key: String in GameManager.Get_All_Stages():
				if GameManager.Is_Stage_Unlocked(Stage_Key):
					Unlocked.append(Stage_Key)
			if !Unlocked.is_empty():
				Lobby.Selected_Stage = Unlocked[0]
		Lobby.Sync_Selected_Stage.rpc(Lobby.Selected_Stage)
		# The guard stops a second start remote procedure call loading the scene twice
		if get_tree().root.has_node("Stage"):
			return
		LoadingScreen.Load_Scene("res://Scenes/Stage.tscn")
		return
	# The guard stops a second start remote procedure call loading the scene twice
	if get_tree().root.has_node("Multiplayer Map"):
		return
	LoadingScreen.Load_Scene("res://Scenes/Multiplayer/Multiplayer Map.tscn")

# Reads the --host and --connect style flags from the command line,pre-fills the menu fields and starts hosting or joining automatically
func Handle_Command_Line() -> bool:
	# User arguments are merged with the engine arguments so the flags work with or without the -- separator
	var Arguments: PackedStringArray = OS.get_cmdline_user_args()
	if Arguments.is_empty():
		Arguments = OS.get_cmdline_args()
	var Should_Host: bool = Arguments.has("--host")
	var Should_Connect: bool = Arguments.has("--connect") || Arguments.has("--join")
	if !Should_Host && !Should_Connect:
		return false
	var Name_Index: int = Arguments.find("--name")
	if Name_Index >= 0 && Name_Index + 1 < Arguments.size():
		Username.text = Arguments[Name_Index + 1]
	var Password_Index: int = Arguments.find("--password")
	if Password_Index >= 0 && Password_Index + 1 < Arguments.size():
		Server_Password_Input.text = Arguments[Password_Index + 1]
	if Should_Host:
		var Port_Index: int = Arguments.find("--port")
		if Port_Index >= 0 && Port_Index + 1 < Arguments.size() && Arguments[Port_Index + 1].is_valid_int():
			Port = clamp(Arguments[Port_Index + 1].to_int(),1,65535)
		var Maximum_Index: int = Arguments.find("--max-players")
		if Maximum_Index >= 0 && Maximum_Index + 1 < Arguments.size() && Arguments[Maximum_Index + 1].is_valid_int():
			Maximum_Players_Spin.value = clamp(Arguments[Maximum_Index + 1].to_int(),2,32)
		On_Host_Pressed()
	else:
		var Connect_Index: int = Arguments.find("--connect")
		if Connect_Index < 0:
			Connect_Index = Arguments.find("--join")
		if Connect_Index >= 0 && Connect_Index + 1 < Arguments.size():
			var Target: String = Arguments[Connect_Index + 1].strip_edges()
			if !Target.contains(":"):
				# TODO: the 8789 default duplicates the Port export and the join handler;read the export instead
				Target += ":8789"
			Address_Input.text = Target
		On_Join_Pressed()
	return true
