# ============================================================================
#  Discord RPC
# ----------------------------------------------------------------------------
# Publishes what the player is doing to Discord Rich Presence: the menu, the sandbox and stages, single or multiplayer, plus the run statistics.
#
# Discord is optional: a missing library or a closed client is reported once and the game carries on without presence.
# ============================================================================

extends Node

@export var Application_Identifier: int = 123456789012345678
@export var Update_Interval: float = 5.0
@export var Large_Image_Key: String = "icon"
@export var Large_Image_Text: String = "Cool Movement Game"

var Client = null
var Started: bool = false
var Start_Attempted: bool = false
var Update_Timer: float = 0.0
var Session_Start_Milliseconds: int = 0
var Last_Details: String = ""
var Last_State: String = ""
var Last_Party_Current: int = 0
var Last_Party_Maximum: int = 0
var Missing_Identifier_Reported: bool = false
var Missing_Extension_Reported: bool = false
var Update_Failure_Reported: bool = false

# Reads the application identifier from the autoload export when the game boots.
func _ready() -> void:
	set_process(true)

# Keeps the client connected while the setting is on,calls back into Discord every frame and refreshes the activity on the update interval.
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	Synchronise_Setting()
	if Client != null:
		if ClassDB.class_exists("Discord"):
			ClassDB.call("class_call_static","Discord","run_callbacks")
		elif Engine.has_singleton("Discord"):
			var D = Engine.get_singleton("Discord")
			if D != null && D.has_method("run_callbacks"):
				D.run_callbacks()
	if !Started:
		return
	Update_Timer += delta
	if Update_Timer >= Update_Interval:
		Update_Timer = 0.0
		Refresh_Presence()

# Starts or stops presence when the setting changes,so the menu and the in-game settings can both switch it without talking to Discord directly.
func Synchronise_Setting() -> void:
	if GameManager.Discord_Rich_Presence:
		if !Started && !Start_Attempted:
			Start_Presence()
	elif Started:
		Stop_Presence()
	elif Start_Attempted:
		Start_Attempted = false
		Missing_Identifier_Reported = false

# Creates the Discord client and points it at the application,reporting a missing identifier or extension rather than failing silently.
func Start_Presence() -> void:
	Start_Attempted = true
	if Application_Identifier <= 0:
		if !Missing_Identifier_Reported:
			print("Discord Rich Presence is on but no application ID is set. Set it on the DiscordRPC autoload.")
			Missing_Identifier_Reported = true
		return
	if !ClassDB.class_exists("DiscordClient"):
		if !Missing_Extension_Reported:
			print("Discord Rich Presence is on but the Discord Social SDK extension is not loaded.")
			Missing_Extension_Reported = true
		return
	Client = ClassDB.instantiate("DiscordClient")
	if Client == null:
		return
	var Set_OK: bool = false
	if Client.has_method("set_application_id"):
		Client.set_application_id(Application_Identifier)
		Set_OK = true
	elif Client.has_method("application_id"):
		Client.application_id(Application_Identifier)
		Set_OK = true
	if !Set_OK && "application_id" in Client:
		Client.application_id = Application_Identifier
	Started = true
	Start_Attempted = false
	Update_Timer = 0.0
	Session_Start_Milliseconds = int(Time.get_unix_time_from_system() * 1000.0)
	Last_Details = ""
	Last_State = ""
	Last_Party_Current = 0
	Last_Party_Maximum = 0
	Update_Failure_Reported = false
	call_deferred("Refresh_Presence")

# Stops and restarts so a new client is created cleanly when possible.
func Stop_Presence() -> void:
	if Client != null:
		if Client.has_method("clear_rich_presence"):
			Client.clear_rich_presence()
	Client = null
	Started = false
	Start_Attempted = false
	Update_Timer = 0.0
	Last_Details = ""
	Last_State = ""
	Last_Party_Current = 0
	Last_Party_Maximum = 0

# Builds the activity from the current scene and sends it,skipping the call when nothing about it has changed.
func Refresh_Presence() -> void:
	if !Started || Client == null:
		return
	var Presence: Dictionary = Build_Presence()
	var Details: String = str(Presence.get("Details","Cool Movement Game")).substr(0,128)
	var State: String = str(Presence.get("State","")).substr(0,128)
	var Party_Current: int = int(Presence.get("Party_Current",0))
	var Party_Maximum: int = int(Presence.get("Party_Maximum",0))
	if Details == Last_Details && State == Last_State && Party_Current == Last_Party_Current && Party_Maximum == Last_Party_Maximum:
		return
	Last_Details = Details
	Last_State = State
	Last_Party_Current = Party_Current
	Last_Party_Maximum = Party_Maximum
	var Activity = ClassDB.instantiate("DiscordActivity")
	if Activity == null:
		return
	Activity.set_type(Get_Integer_Constant("DiscordActivityTypes","PLAYING"))
	Activity.set_details(Details)
	Activity.set_state(State)
	var Assets = ClassDB.instantiate("DiscordActivityAssets")
	if Assets != null && Large_Image_Key != "":
		if Assets.has_method("set_large_image"):
			Assets.set_large_image(Large_Image_Key)
		if Assets.has_method("set_large_text") && Large_Image_Text != "":
			Assets.set_large_text(Large_Image_Text)
		if Activity.has_method("set_assets"):
			Activity.set_assets(Assets)
	var Timestamps = ClassDB.instantiate("DiscordActivityTimestamps")
	if Timestamps != null:
		Timestamps.set_start(Session_Start_Milliseconds)
		Activity.set_timestamps(Timestamps)
	Client.update_rich_presence(Activity,Callable(self,"On_Rich_Presence_Updated"))

# Reads one integer constant from a Discord class,which keeps the script loadable when the extension is missing.
func Get_Integer_Constant(Class_Name: String,Constant_Name: String) -> int:
	if !ClassDB.class_exists(Class_Name):
		return 0
	return ClassDB.class_get_integer_constant(Class_Name,Constant_Name)

# Picks the details and state line for the scene that is running,so the whole presence lives in one place instead of every scene reporting for itself.
func Build_Presence() -> Dictionary:
	var Scene_Node: Node = get_tree().current_scene
	var Scene_Path: String = ""
	if Scene_Node != null:
		Scene_Path = Scene_Node.scene_file_path
	if Scene_Path.ends_with("Stage.tscn"):
		return Build_Stage_Presence(Scene_Node)
	var In_Multiplayer: bool = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	var Player_Count: int = maxi(1,Lobby.Player_Names.size())
	var Party_Maximum: int = maxi(Player_Count,Lobby.Maximum_Players) if In_Multiplayer else 0
	if Scene_Path.ends_with("Main.tscn"):
		var Sandbox_Details: String = "Enemy swarm"
		var Sandbox_State: String = "Kills: %d | Score: %d | %s" % [GameManager.Enemies_Killed,GameManager.Enemies_Killed * 50,Format_Time(GameManager.Elapsed_Time)]
		if In_Multiplayer:
			Sandbox_State = "%d/%d players | %s" % [Player_Count,Party_Maximum,Sandbox_State]
		return {"Details": Sandbox_Details,"State": Sandbox_State,"Party_Current": Player_Count,"Party_Maximum": Party_Maximum}
	if Scene_Path.ends_with("Multiplayer Map.tscn"):
		var Map_Details: String = Lobby.Get_Game_Mode_Display_Name(Lobby.Game_Mode) + " - Multiplayer"
		var Map_State: String = "%d/%d players | Kills: %d" % [Player_Count,Party_Maximum,GameManager.Enemies_Killed]
		return {"Details": Map_Details,"State": Map_State,"Party_Current": Player_Count,"Party_Maximum": Party_Maximum}
	var Menu_Details: String = "Main Menu"
	var Menu_State: String = "Choosing a mode"
	if In_Multiplayer:
		Menu_Details = "Multiplayer Menu"
		Menu_State = "%d/%d players" % [Player_Count,Party_Maximum]
	return {"Details": Menu_Details,"State": Menu_State,"Party_Current": Player_Count,"Party_Maximum": Party_Maximum}

# Describes a stage run:the stage key and mode in the details line,then the phase,kills and elapsed time in the state line.
func Build_Stage_Presence(Scene_Node: Node) -> Dictionary:
	var Stage_Key: String = str(Get_Scene_Value(Scene_Node,"Current_Stage_Key",GameManager.Current_Stage))
	var In_Multiplayer: bool = bool(Get_Scene_Value(Scene_Node,"In_Multiplayer",false))
	var Phase: String = str(Get_Scene_Value(Scene_Node,"Current_Phase",""))
	var Enemies_Alive: int = int(Get_Scene_Value(Scene_Node,"Enemies_Alive",0))
	var Player_Count: int = maxi(1,Lobby.Player_Names.size())
	var Party_Maximum: int = maxi(Player_Count,Lobby.Maximum_Players) if In_Multiplayer else 0
	var Details: String = "Stage " + Stage_Key + " - " + ("Multiplayer" if In_Multiplayer else "Singleplayer")
	var Phase_Text: String = "Playing Stage" + Stage_Key
	if GameManager.Player_Dead:
		Phase_Text = "Died"
	elif Phase == "Stage_Active":
		Phase_Text += " (%d left)" % Enemies_Alive
	var State: String = "%s | Kills: %d/%d | %s" % [Phase_Text,GameManager.Enemies_Killed,GameManager.Enemies_Spawned,Format_Time(GameManager.Elapsed_Time)]
	return {"Details": Details,"State": State,"Party_Current": Player_Count,"Party_Maximum": Party_Maximum}

# Reads a property from the current scene when it has one,which is how the stage state is picked up without a direct dependency on its script.
func Get_Scene_Value(Scene_Node: Node,Property_Name: String,Default: Variant) -> Variant:
	if Scene_Node == null || !(Property_Name in Scene_Node):
		return Default
	return Scene_Node.get(Property_Name)

# Formats seconds as minutes and seconds,adding hours only once a run is long enough to need them.
func Format_Time(Seconds: float) -> String:
	var Total_Seconds: int = int(maxf(Seconds,0.0))
	var Minutes: int = Total_Seconds / 60
	var Remainder: int = Total_Seconds % 60
	if Minutes >= 60:
		return "%d:%02d:%02d" % [Minutes / 60,Minutes % 60,Remainder]
	return "%d:%02d" % [Minutes,Remainder]

# Reports a failed upload once,which usually means the application identifier is wrong or Discord is not running.
func On_Rich_Presence_Updated(Result: Variant) -> void:
	if Update_Failure_Reported || Result == null:
		return
	if Result.has_method("successful") && !Result.successful():
		Update_Failure_Reported = true
		print("Discord Rich Presence could not be updated. Check the application ID and that Discord is running.")
