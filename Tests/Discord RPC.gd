# ============================================================================
#  Discord RPC Tests
# ----------------------------------------------------------------------------
# Tests the Discord Rich Presence presence builder logic without requiring the Discord software development kit or a running client.
# ============================================================================

extends TestSuite
class_name TestDiscordRichPresence

func _ready() -> void:
	Suite_Name = "Discord RPC"
	Watchdog(60.0)
	await get_tree().process_frame

	await Section_Build_Presence()

	Finish()


# Verifies presence strings and party sizes for menu,sandbox and multiplayer map scenes.
func Section_Build_Presence() -> void:
	Section("presence building")

	var Presence: Node = load("res://Scripts/Core/Discord RPC.gd").new()
	add_child(Presence)

	# Menu scene
	var Old_Scene: Node = get_tree().current_scene
	var Menu_Scene: Node = Node.new()
	Menu_Scene.name = "Menu"
	Menu_Scene.set_script(null)
	Menu_Scene.scene_file_path = "res://Scenes/Menu.tscn"
	get_tree().root.add_child(Menu_Scene)
	get_tree().current_scene = Menu_Scene

	Lobby.Player_Names = {1: "Tester"}
	Lobby.Maximum_Players = 16

	var Menu_Presence: Dictionary = Presence.Build_Presence()
	Equal(Menu_Presence.get("Details"),"Main Menu","menu details are set")
	Not_Empty(str(Menu_Presence.get("State","")),"menu state is set")

	Menu_Scene.queue_free()

	# Multiplayer menu context
	var MMenu_Scene: Node = Node.new()
	MMenu_Scene.name = "Menu"
	MMenu_Scene.scene_file_path = "res://Scenes/Menu.tscn"
	get_tree().root.add_child(MMenu_Scene)
	get_tree().current_scene = MMenu_Scene

	# Simulate multiplayer peer
	var Old_Peer = multiplayer.multiplayer_peer
	var Peer := OfflineMultiplayerPeer.new()
	multiplayer.multiplayer_peer = Peer

	Lobby.Player_Names = {1: "Host",2: "Guest"}
	Lobby.Maximum_Players = 8

	var MMenu_Presence: Dictionary = Presence.Build_Presence()
	Equal(MMenu_Presence.get("Details"),"Multiplayer Menu","multiplayer menu details are set")
	Check(str(MMenu_Presence.get("State","")).contains("2/8"),"multiplayer menu shows player count")
	Equal(int(MMenu_Presence.get("Party_Current",0)),2,"party current is player count")
	Equal(int(MMenu_Presence.get("Party_Maximum",0)),8,"party max is set")

	MMenu_Scene.queue_free()
	multiplayer.multiplayer_peer = Old_Peer

	# Sandbox
	var Main_Scene: Node = Node.new()
	Main_Scene.name = "Main"
	Main_Scene.scene_file_path = "res://Scenes/Main.tscn"
	get_tree().root.add_child(Main_Scene)
	get_tree().current_scene = Main_Scene

	GameManager.Reset_Run_Stats()
	GameManager.Enemies_Killed = 5
	GameManager.Elapsed_Time = 125.5

	var Sandbox_Presence: Dictionary = Presence.Build_Presence()
	Check(str(Sandbox_Presence.get("Details","")).contains("Sandbox"),"sandbox details mention sandbox")
	Check(str(Sandbox_Presence.get("State","")).contains("Kills: 5"),"sandbox state shows kills")
	Check(str(Sandbox_Presence.get("State","")).contains("Score:"),"sandbox state shows score")
	Check(str(Sandbox_Presence.get("State","")).contains("2:"),"sandbox state formats time")
	Equal(int(Sandbox_Presence.get("Party_Maximum",0)),0,"sandbox singleplayer has no party max")

	Main_Scene.queue_free()

	# Multiplayer map
	var Map_Scene: Node = Node.new()
	Map_Scene.name = "Multiplayer Map"
	Map_Scene.scene_file_path = "res://Scenes/Multiplayer/Multiplayer Map.tscn"
	get_tree().root.add_child(Map_Scene)
	get_tree().current_scene = Map_Scene

	Lobby.Player_Names = {1: "A",2: "B",3: "C"}
	Lobby.Maximum_Players = 10
	Lobby.Game_Mode = "TDM"
	GameManager.Enemies_Killed = 7

	var Map_Presence: Dictionary = Presence.Build_Presence()
	Check(str(Map_Presence.get("Details","")).contains("Multiplayer"),"multiplayer map details mention multiplayer")
	Check(str(Map_Presence.get("Details","")).contains("Team Deathmatch"),"multiplayer map shows game mode")
	Check(str(Map_Presence.get("State","")).contains("Kills: 7"),"multiplayer map shows kills")
	Equal(int(Map_Presence.get("Party_Current",0)),3,"party current is player count")
	Equal(int(Map_Presence.get("Party_Maximum",0)),10,"party max is set")

	Map_Scene.queue_free()
	get_tree().current_scene = Old_Scene

	# Format time
	Equal(Presence.Format_Time(65.0),"1:05","time formatting minutes:seconds")
	Equal(Presence.Format_Time(3665.0),"1:01:05","time formatting hours when long")
	Equal(Presence.Format_Time(-10.0),"0:00","time formatting clamps negative")

	Presence.queue_free()
