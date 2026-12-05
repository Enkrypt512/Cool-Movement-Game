# ============================================================================
#  Lobby
# ----------------------------------------------------------------------------
# Multiplayer lobby: server discovery on the local network, peer connections, chat, commands, round state and game rules for every peer in the session.
#
# Discovery runs on a User Datagram Protocol socket so hosts are found without typing an address, and a host heartbeats while clients poll; the same socket carries the menu chat and its participant list.
#
# Round state is authoritative on the server: the clock, the kills and deaths, the respawns and the game rules are kept here and synced out, while every screen reaction to a change is a signal rather than a poll.
# ============================================================================

extends Node

# Inspector tunables for ports,timeouts,respawn delays,chat limits and the allowed emoji list.
@export var Port: int = 8789
@export var Pending_Player_Timeout: float = 8.0
@export var Respawn_Delay: float = 10.0
@export var Global_Presence_Interval: float = 2.0
@export var Global_Participant_Time_To_Live: float = 8.0
@export var Global_Seen_Time_To_Live: float = 30.0
@export var Maximum_Name_Length: int = 40
@export var Maximum_Chat_Length: int = 200
@export var Damage_Number: Script = preload("res://Scripts/UI/Damage Number.gd")
@export var Emojis: PackedStringArray = [
	"😀","😄","😁","😂","😅","🤣","😉","😊",
	"😍","😇","🤔","😮","😴","😢","😭","😡",
	"😱","💀","🔥","⚡","💯","✅","❌","⭐",
	"👍","👎","👏","🙏","🤝","🎉","🎮","🏆",
	"❤","💙","💚","💛","💜","👋","🤟","🫡",
	"⚔","☠","🎯","🚀",
]

# Everything the lobby tracks at runtime:discovery,session state,chat logs,round state,statistics and ping bookkeeping.
var Chat_Log_Cap: int = 100
var Socket: PacketPeerUDP = PacketPeerUDP.new()
var Heartbeat_Targets: PackedStringArray = ["255.255.255.255:8790"]
var Servers: Dictionary = {}
var Player_Names: Dictionary = {}
var Chat_Log: Array[String] = []
var Player_Name: String = ""
var Host_Identifier: String = ""
var Advertising: bool = false
var Is_Admin: bool = false
var Admin_Peer: int = 0
var Dedicated_Server: bool = false
var Player_Teams: Dictionary = {}
var Server_Password: String = ""
var Pending_Players: Dictionary = {}
var Chat_Open: bool = false
var Team_Chat_Enabled: bool = false
var Maximum_Players: int = 32
var Round_Time: float = 300.0
var Match_In_Progress: bool = false
var Round_Ended: bool = false
var Round_Time_Left: float = 0.0
var Round_Time_Accumulator: float = 0.0
var Game_Mode: String = "TDM"
var Game_Modes: PackedStringArray = ["Team Deathmatch (TDM)","Free For All (FFA)","Capture The Flag (CTF)","Enemy Swarm","Stages"]
var Selected_Stage: String = ""
var Waiting_Players: Dictionary = {}
var Heartbeat_Accumulator: float = 0.0
var Request_Accumulator: float = 0.0
var Request_Interval: float = 3.0
var Discovery_Port: int = 8790
var Canonical_Discovery_Port: int = 8790
var Server_Time_To_Live: float = 5.0
var Heartbeat_Interval: float = 2.0
var Global_Chat_Log: Array[String] = []
var Global_Participants: Dictionary = {}
var Global_Seen: Dictionary = {}
var Menu_Open: bool = false
var In_Game_Menu_Open: bool = false
var Global_Chat_Seq: int = 0
var Global_Presence_Accumulator: float = 0.0
var Game_Rules: Dictionary = {}
var Rule_Defaults: Dictionary = {}
var Ignored_Node_Names: PackedStringArray = ["Lobby","GameManager","ButtonClick"]
var Cached_Rule_Names: PackedStringArray = []
var Rule_Scan_Exclusions: PackedStringArray = ["res://Scripts/Multiplayer/Lobby.gd","res://Scripts/Core/Game Manager.gd","res://Scripts/Core/Button Click.gd"]
var Multiplayer_Only_Commands: PackedStringArray = ["/changeteam","/gamemode","/kick","/message","/msg","/teamchat","/teamsg","/t","/setmaxplayers","/setpassword","/setroundtimer","/say","/start","/leave"]
var Available_Offline_Commands: PackedStringArray = ["/gamerule","/tp","/teleport"]
var Player_Kills: Dictionary = {}
var Player_Deaths: Dictionary = {}
var Kill_Feed: Array[String] = []
var Ping_Milliseconds: int = 0
var Ping_Pending: bool = false
var Ping_Accumulator: float = 0.0
var Ping_Interval: float = 1.0
var Ping_Sent_Timestamp: int = 0
var Ping_Timeout_Milliseconds: int = 4000

# Signals emitted whenever the matching piece of lobby state changes so menus and overlays can redraw themselves.
signal Server_List_Changed
signal Player_List_Changed
signal Chat_Changed
signal Admin_Changed
signal Multiplayer_Reset
signal Join_Rejected(Reason: String)
signal Round_Time_Changed
signal Waiting_Changed
signal Global_Chat_Changed
signal Global_Participants_Changed
signal Kill_Feed_Changed

# Builds a unique identity for this machine,binds the discovery socket and hooks up the multiplayer and scene tree signals the lobby runs on.
func _ready() -> void:
	Host_Identifier = OS.get_unique_id() + ":" + str(Time.get_ticks_usec()) + ":" + str(randi())
	if Player_Name.is_empty():
		Player_Name = "Player" + str(randi_range(100,999))
	Socket.set_broadcast_enabled(true)
	Update_Discovery_Targets()
	var error: Error = Socket.bind(Discovery_Port,"*")
	if error != OK:
		print("Discovery bind failed on port:",Discovery_Port," (",error,"),trying an ephemeral port.")
		error = Socket.bind(0,"*")
	if error != OK:
		print("Discovery disabled (could not bind any port):",error)
	else:
		Discovery_Port = Socket.get_local_port()
		print("Discovery listening on UDP port:",Discovery_Port)
	multiplayer.peer_connected.connect(On_Player_Connected)
	multiplayer.peer_disconnected.connect(On_Player_Disconnected)
	multiplayer.connected_to_server.connect(func(): Register_Name.rpc_id(1,Player_Name,Server_Password))
	get_tree().node_added.connect(Apply_Game_Rules_To_Node)

# Drives every piece of periodic lobby work each frame:socket polling,ping,heartbeats or server requests,global presence,expiry sweeps and the round clock.
func _process(delta: float) -> void:
	Poll_Socket()
	Update_Ping(delta)
	# Hosts announce themselves on a heartbeat while clients poll for servers,so only one of the two accumulators ever runs.
	if Advertising:
		Heartbeat_Accumulator += delta
		if Heartbeat_Accumulator >= Heartbeat_Interval:
			Heartbeat_Accumulator = 0.0
			Send_Heartbeat()
	else:
		Request_Accumulator += delta
		if Request_Accumulator >= Request_Interval:
			Request_Accumulator = 0.0
			Refresh_Now()
	# Presence only goes out while the menu chat is open and no match connection is active,so an ongoing game is left alone.
	if Menu_Open && !(multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		Global_Presence_Accumulator += delta
		if Global_Presence_Accumulator >= Global_Presence_Interval:
			Global_Presence_Accumulator = 0.0
			Send_Global_Presence()
	Update_Global_Participants()
	# Servers are stamped with the moment they were last heard from;anything older than the time to live is dropped from the list.
	var time: float = Time.get_ticks_msec() / 1000.0
	var Changed: bool = false
	for Server_Identifier: String in Servers.keys():
		if time - Servers[Server_Identifier]["Last Seen"] > Server_Time_To_Live:
			Servers.erase(Server_Identifier)
			Changed = true
	if Changed:
		Server_List_Changed.emit()
	var Net_Peer: MultiplayerPeer = multiplayer.multiplayer_peer
	# A peer that connects but never completes registration within the timeout is disconnected so it cannot hold a slot forever.
	if Net_Peer is ENetMultiplayerPeer && !Pending_Players.is_empty():
		for Player_Identifier: int in Pending_Players.keys():
			if time - Pending_Players[Player_Identifier] > Pending_Player_Timeout:
				print("Kicking unverified peer:",Player_Identifier)
				(Net_Peer as ENetMultiplayerPeer).disconnect_peer(Player_Identifier)
				Pending_Players.erase(Player_Identifier)
	# The round clock only ticks on the server;clients follow the time the server syncs to them.
	if Net_Peer is ENetMultiplayerPeer && multiplayer.is_server():
		Update_Round(delta)

# Maps any accepted spelling of a mode onto the one label shown in menus so commands and settings always agree on the wording.
func Get_Game_Mode_Display_Name(Mode: String) -> String:
	if Mode.to_upper().contains("STAGE"):
		return "Stages"
	if Mode.to_upper().contains("SWARM") || Mode.to_upper().contains("ENEMY"):
		return "Enemy Swarm"
	if Mode.to_upper().contains("CTF") || Mode.to_upper().contains("FLAG"):
		return "Capture The Flag (CTF)"
	if Mode.to_upper().contains("FFA") || Mode.to_upper().contains("FREE"):
		return "Free For All (FFA)"
	return "Team Deathmatch (TDM)"

# Folds whatever the player typed into the canonical mode key used everywhere else,matching on keywords rather than exact text.
func Normalize_Game_Mode(Mode: String) -> String:
	if Mode.to_upper().contains("STAGE"):
		return "STAGES"
	if Mode.to_upper().contains("SWARM") || Mode.to_upper().contains("ENEMY"):
		return "ENEMY_SWARM"
	if Mode.to_upper().contains("CTF") || Mode.to_upper().contains("FLAG"):
		return "CTF"
	if Mode.to_upper().contains("FFA") || Mode.to_upper().contains("FREE"):
		return "FFA"
	return "TDM"

# Rebuilds the heartbeat target list from the current discovery port plus every broadcast address the machine's network interfaces offer.
func Update_Discovery_Targets() -> void:
	Heartbeat_Targets.clear()
	Heartbeat_Targets.append("255.255.255.255:" + str(Discovery_Port))
	Heartbeat_Targets.append("255.255.255.255:" + str(Canonical_Discovery_Port))
	Heartbeat_Targets.append("127.0.0.1:" + str(Canonical_Discovery_Port))
	# Every interface's own broadcast address is targeted as well as the global one,so servers are still found where the global broadcast is filtered.
	for Interface: Dictionary in IP.get_local_interfaces():
		var Broadcast: String = str(Interface.get("broadcast",""))
		if !Broadcast.is_empty() && !Heartbeat_Targets.has(Broadcast + ":" + str(Discovery_Port)):
			Heartbeat_Targets.append(Broadcast + ":" + str(Discovery_Port))

# Returns the first non loopback Internet Protocol version 4 address for the hosting screen,falling back to the local host address when there is none.
func Get_Local_Address() -> String:
	for Address: String in IP.get_local_addresses():
		if Address.is_valid_ip_address() && !Address.begins_with("127.") && !Address.contains(":"):
			return Address
	return "127.0.0.1"

# Clients ask the server for a round trip time stamp once a second and treat an answer that never arrives within the timeout as a lost ping.
func Update_Ping(delta: float) -> void:
	var Net_Peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if !(Net_Peer is ENetMultiplayerPeer) || multiplayer.is_server():
		return
	Ping_Accumulator += delta
	if Ping_Accumulator < Ping_Interval:
		return
	Ping_Accumulator = 0.0
	# A request that has been out longer than the timeout is abandoned and the ping reads as zero until the next one goes out.
	if Ping_Pending && int(Time.get_ticks_msec()) - Ping_Sent_Timestamp >= Ping_Timeout_Milliseconds:
		Ping_Milliseconds = 0
		Ping_Pending = false
		return
	if Ping_Pending:
		return
	Ping_Sent_Timestamp = int(Time.get_ticks_msec())
	Ping_Pending = true
	Ping_Request.rpc_id(1,Ping_Sent_Timestamp)

# Reads every pending discovery packet and routes it by type:heartbeats,server requests,global chat messages and menu presence.
func Poll_Socket() -> void:
	while Socket.get_available_packet_count() > 0:
		var Packet: PackedByteArray = Socket.get_packet()
		var Sending_Address: String = Socket.get_packet_ip()
		var Sending_Port: int = Socket.get_packet_port()
		var Data: Variant = JSON.parse_string(Packet.get_string_from_utf8())
		if Data is Dictionary:
			if Data.get("Type") == "H":
				Handle_Heartbeat(Data,Sending_Address)
			elif Data.get("Type") == "L":
				if Advertising:
					Send_Heartbeat_To(Sending_Address,Sending_Port)
			elif Data.get("Type") == "C":
				# This machine's own packets are skipped so the loopback copy of a broadcast is not handled twice.
				if str(Data.get("ID","")) != Host_Identifier:
					Handle_Global_Chat(Data)
			elif Data.get("Type") == "J":
				if Menu_Open:
					Handle_Global_Presence(Data,Sending_Address,Sending_Port)

# Records or refreshes one server in the discovery list from an incoming heartbeat and tells the server browser to redraw.
func Handle_Heartbeat(Data: Dictionary,Sending_Address: String) -> void:
	var Server_Identifier: String = str(Data.get("ID",""))
	if Server_Identifier.is_empty() || Server_Identifier == Host_Identifier:
		return
	# TODO: The fallback player cap of 17 matches no other default in the game;use the configured cap when a heartbeat leaves the field out.
	Servers[Server_Identifier] = {
		"Name": str(Data.get("Name","Unknown")),
		"IP": str(Data.get("IP",Sending_Address)),
		"Port": int(Data.get("Port",Port)),
		"Players": int(Data.get("Players",1)),
		"Max Players": int(Data.get("Max Players",17)),
		"Playing": bool(Data.get("Playing",false)),
		"Time Left": int(Data.get("Time Left",0)),
		"Has Password": bool(Data.get("Has Password",false)),
		"Last Seen": Time.get_ticks_msec() / 1000.0,
	}
	Server_List_Changed.emit()

# Sends one heartbeat to every configured discovery target,splitting each target into address and port first.
func Send_Heartbeat() -> void:
	for Target: String in Heartbeat_Targets:
		var Parts: PackedStringArray = Target.split(":")
		if Parts.size() == 2:
			Send_Heartbeat_To(Parts[0],int(Parts[1]))

# Builds the heartbeat describing this game and sends it to a single address;the player count includes the host except on a dedicated server.
func Send_Heartbeat_To(To_Address: String,Destination_Port: int) -> void:
	# With no connection running the game counts as a single player,while a dedicated server never counts itself among the peers.
	var Player_Count: int = 1
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		Player_Count = multiplayer.get_peers().size() + 1
		if Dedicated_Server:
			Player_Count = multiplayer.get_peers().size()
	var Game_Name: String = Player_Name
	if !Dedicated_Server:
		Game_Name = Player_Name + "'s Game"
	var Payload: String = JSON.stringify({
		"Type": "H",
		"ID": Host_Identifier,
		"Name": Game_Name,
		"Port": Port,
		"Players": Player_Count,
		"Max Players": Maximum_Players,
		"Playing": Match_In_Progress,
		"Time Left": int(Round_Time_Left),
		"Has Password": !Server_Password.is_empty(),
	})
	var Packet: PackedByteArray = Payload.to_utf8_buffer()
	Socket.set_dest_address(To_Address,Destination_Port)
	Socket.put_packet(Packet)

# Sends a menu chat line to every discovery target and known participant,then handles it locally so it appears without waiting for a round trip.
func Send_Global_Chat(Message: String) -> void:
	var Trimmed: String = Message.strip_edges()
	if Trimmed.is_empty() || Trimmed.length() > Maximum_Chat_Length:
		return
	Global_Chat_Seq += 1
	var Payload: PackedByteArray = JSON.stringify({
		"Type": "C",
		"ID": Host_Identifier,
		"Seq": Global_Chat_Seq,
		"Name": Player_Name,
		"Message": Trimmed,
	}).to_utf8_buffer()
	Broadcast_Global_Packet(Payload)
	Unicast_Global_Packet(Payload)
	Socket.set_dest_address("127.0.0.1",Canonical_Discovery_Port)
	Socket.put_packet(Payload)
	# The line is handled right away so it shows without waiting for the loopback copy;the sequence stamp stops that copy adding it a second time.
	Handle_Global_Chat({"Type":"C","ID":Host_Identifier,"Seq":Global_Chat_Seq,"Name":Player_Name,"Message":Trimmed})

# Adds a global chat line to the log after dropping duplicates by sender and sequence number,keeping the log at its cap.
func Handle_Global_Chat(Data: Dictionary) -> void:
	var Sender_Identifier: String = str(Data.get("ID",""))
	if Sender_Identifier.is_empty():
		return
	var Seen_Key: String = Sender_Identifier + ":" + str(Data.get("Seq",0))
	if Global_Seen.has(Seen_Key):
		return
	Global_Seen[Seen_Key] = Time.get_ticks_msec() / 1000.0
	var Name: String = str(Data.get("Name","Unknown"))
	var Message: String = str(Data.get("Message","")).strip_edges()
	if Message.is_empty():
		return
	# Messages this machine sent are labelled as the local player rather than by its own name.
	if Sender_Identifier == Host_Identifier:
		Name = Localization.Translate("You")
	Global_Chat_Log.append("[%s]: %s" % [Name,Message])
	if Global_Chat_Log.size() > Chat_Log_Cap:
		Global_Chat_Log.pop_front()
	Global_Chat_Changed.emit()

# Announces this player to the menu chat so every other open menu can list them as a participant.
func Send_Global_Presence() -> void:
	var Payload: PackedByteArray = JSON.stringify({
		"Type": "J",
		"ID": Host_Identifier,
		"Name": Player_Name,
	}).to_utf8_buffer()
	Broadcast_Global_Packet(Payload)
	Unicast_Global_Packet(Payload)
	Socket.set_dest_address("127.0.0.1",Canonical_Discovery_Port)
	Socket.put_packet(Payload)

# The same presence announcement sent to one address,used to answer a participant that has just appeared.
func Send_Global_Presence_To(To_Address: String,Destination_Port: int) -> void:
	var Payload: PackedByteArray = JSON.stringify({
		"Type": "J",
		"ID": Host_Identifier,
		"Name": Player_Name,
	}).to_utf8_buffer()
	Socket.set_dest_address(To_Address,Destination_Port)
	Socket.put_packet(Payload)

# Sends a packet to every discovery target so participants that are not known yet still receive it.
func Broadcast_Global_Packet(Payload: PackedByteArray) -> void:
	for Target: String in Heartbeat_Targets:
		var Parts: PackedStringArray = Target.split(":")
		if Parts.size() == 2:
			Socket.set_dest_address(Parts[0],int(Parts[1]))
			Socket.put_packet(Payload)

# Sends a packet straight to every participant already known,which covers machines on other subnets that broadcasts never reach.
func Unicast_Global_Packet(Payload: PackedByteArray) -> void:
	for Participant_Identifier: String in Global_Participants.keys():
		Socket.set_dest_address(Global_Participants[Participant_Identifier]["IP"],Global_Participants[Participant_Identifier]["Port"])
		Socket.put_packet(Payload)

# Adds or refreshes a menu chat participant and answers a new one with our own presence so both sides list each other.
func Handle_Global_Presence(Data: Dictionary,Sending_Address: String,Sending_Port: int) -> void:
	var Sender_Identifier: String = str(Data.get("ID",""))
	if Sender_Identifier.is_empty() || Sender_Identifier == Host_Identifier:
		return
	var Name: String = str(Data.get("Name","Unknown")).substr(0,Maximum_Name_Length)
	var Current_Time: float = Time.get_ticks_msec() / 1000.0
	if !Global_Participants.has(Sender_Identifier):
		Global_Participants[Sender_Identifier] = {"Name": Name,"IP": Sending_Address,"Port": Sending_Port,"Last Seen": Current_Time}
		Global_Chat_Log.append("%s joined the chat" % Name)
		if Global_Chat_Log.size() > Chat_Log_Cap:
			Global_Chat_Log.pop_front()
		Global_Chat_Changed.emit()
		Send_Global_Presence_To(Sending_Address,Sending_Port)
		Global_Participants_Changed.emit()
	else:
		var Old_Name: String = Global_Participants[Sender_Identifier]["Name"]
		Global_Participants[Sender_Identifier]["Name"] = Name
		Global_Participants[Sender_Identifier]["Last Seen"] = Current_Time
		if Old_Name != Name:
			Global_Participants_Changed.emit()

# Drops participants and duplicate stamps that have not been seen within their time to live and logs the departures.
func Update_Global_Participants() -> void:
	var Current_Time: float = Time.get_ticks_msec() / 1000.0
	var Changed: bool = false
	for Sender_Identifier: String in Global_Participants.keys():
		if Current_Time - Global_Participants[Sender_Identifier]["Last Seen"] > Global_Participant_Time_To_Live:
			Global_Chat_Log.append("%s left the chat" % Global_Participants[Sender_Identifier]["Name"])
			Global_Participants.erase(Sender_Identifier)
			Changed = true
	if Global_Chat_Log.size() > Chat_Log_Cap:
		Global_Chat_Log.pop_front()
	if Changed:
		Global_Chat_Changed.emit()
		Global_Participants_Changed.emit()
	for Key: String in Global_Seen.keys():
		if Current_Time - Global_Seen[Key] > Global_Seen_Time_To_Live:
			Global_Seen.erase(Key)

# Turns menu chat presence on and announces immediately so the first list does not have to wait a full interval.
func Start_Menu_Presence() -> void:
	if Menu_Open:
		return
	Menu_Open = true
	Global_Presence_Accumulator = 0.0
	Send_Global_Presence()

# Turns presence off and clears the participant list so a closed menu does not keep stale players around.
func Stop_Menu_Presence() -> void:
	if !Menu_Open:
		return
	Menu_Open = false
	Global_Participants.clear()
	Global_Chat_Changed.emit()
	Global_Participants_Changed.emit()

# Asks every discovery target for servers by sending the list request packet once per target.
func Refresh_Now() -> void:
	for Target: String in Heartbeat_Targets:
		var Parts: PackedStringArray = Target.split(":")
		if Parts.size() == 2:
			Socket.set_dest_address(Parts[0],int(Parts[1]))
			Socket.put_packet(JSON.stringify({"Type": "L"}).to_utf8_buffer())

# Starts the heartbeat loop so other players can find this game in their server browser.
func Start_Advertising() -> void:
	Advertising = true

# Stops the heartbeat loop,used when hosting ends so the game disappears from every browser.
func Stop_Advertising() -> void:
	Advertising = false

# Server side round clock:starts a round when the first player appears,ticks the timer,announces it once a second and ends the round at zero.
func Update_Round(delta: float) -> void:
	if !multiplayer.is_server():
		return
	# The first player to arrive starts a round on their own so a fresh host is playable without typing the start command.
	if !Match_In_Progress && !Round_Ended && !get_tree().get_nodes_in_group("Player").is_empty():
		Start_Round()
	if !Match_In_Progress:
		return
	Round_Time_Left -= delta
	Round_Time_Accumulator += delta
	# The clock is rebroadcast once a second rather than every frame,which is close enough for the time bar and far cheaper on the wire.
	if Round_Time_Accumulator >= 1.0:
		Round_Time_Accumulator = 0.0
		Sync_Round_Time.rpc(Round_Time_Left)
	Check_Ghost_Respawns()
	if Round_Time_Left <= 0.0:
		End_Round()

# Respawns dead players once their delay is up by asking the map to spawn them again and clearing their waiting entry.
func Check_Ghost_Respawns() -> void:
	if !multiplayer.is_server() || Waiting_Players.is_empty():
		return
	var Current_Time: float = Time.get_ticks_msec() / 1000.0
	var Map_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
	if Map_Node == null || !Map_Node.has_method("Spawn_Player"):
		return
	for Player_Identifier: int in Waiting_Players.keys():
		if Current_Time - float(Waiting_Players[Player_Identifier]) >= Respawn_Delay:
			print("Respawned ghost player:",Player_Identifier)
			Waiting_Players.erase(Player_Identifier)
			Set_Waiting.rpc_id(Player_Identifier,false)
			Map_Node.Spawn_Player.rpc(Player_Identifier)

# Marks a round as running,refills the clock and tells listeners the remaining time changed.
func Start_Round() -> void:
	if Match_In_Progress:
		return
	Match_In_Progress = true
	Round_Time_Left = Round_Time
	Round_Time_Accumulator = 0.0
	Round_Time_Changed.emit()
	print("Round started:(",Round_Time," seconds)")

# Ends the round when the clock runs out,finds the player with the most kills for the results line and puts the results board up on the map.
func End_Round() -> void:
	Round_Time_Left = maxf(0.0,Round_Time_Left)
	Sync_Round_Time.rpc(Round_Time_Left)
	var Best_Identifier: int = 0
	var Most_Kills: int = -1
	for Identifier: int in Player_Kills:
		if Player_Kills[Identifier] > Most_Kills:
			Most_Kills = Player_Kills[Identifier]
			Best_Identifier = Identifier
	# The round's best player is whoever has the most kills,or nobody at all when the round produced none.
	var MVP_Name: String
	if Best_Identifier != 0:
		MVP_Name = Player_Names.get(Best_Identifier,"None")
	else:
		MVP_Name = "None"
	Server_Chat.rpc("Round Ended!")
	Match_In_Progress = false
	Round_Ended = true
	var Results_Map_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
	if Results_Map_Node && Results_Map_Node.has_method("Build_Round_Results"):
		var Winner_Line: String = "MVP: %s - %d kills" % [MVP_Name,Most_Kills] if Best_Identifier != 0 else "No kills this round"
		Results_Map_Node.Build_Round_Results("Round Over",Winner_Line)

# Ends the round early when the flag condition is met,showing the winning team on the results board instead of a most kills line.
func End_Capture_The_Flag_Round(Winning_Team: String) -> void:
	if !multiplayer.is_server():
		return
	Round_Time_Left = maxf(0.0,Round_Time_Left)
	Sync_Round_Time.rpc(Round_Time_Left)
	Server_Chat.rpc("Round Ended!")
	Match_In_Progress = false
	Round_Ended = true
	var Results_Map_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
	if Results_Map_Node && Results_Map_Node.has_method("Build_Round_Results"):
		Results_Map_Node.Build_Round_Results("Round Over","%s Team Wins!" % Winning_Team)

# Remote procedure call from the authority that pushes the authoritative remaining time to every peer.
@rpc("authority","call_local","reliable")
func Sync_Round_Time(Time_Left: float) -> void:
	Round_Time_Left = Time_Left
	Round_Time_Changed.emit()

# Remote procedure call that switches this peer's waiting state on or off and notifies the interface.
@rpc("authority","call_local","reliable")
func Set_Waiting(Active: bool) -> void:
	var Player_Identifier: int = multiplayer.get_unique_id()
	if Active:
		Waiting_Players[Player_Identifier] = Time.get_ticks_msec() / 1000.0
	else:
		Waiting_Players.erase(Player_Identifier)
	Waiting_Changed.emit()

# Reports a death to the server,which starts the respawn timer and despawns the player on the map for everyone.
@rpc("any_peer","reliable")
func Player_Died() -> void:
	if !multiplayer.is_server():
		return
	var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
	Waiting_Players[Sender_Identifier] = Time.get_ticks_msec() / 1000.0
	Set_Waiting.rpc_id(Sender_Identifier,true)
	var Map_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
	if Map_Node && Map_Node.has_method("Despawn_Player"):
		Map_Node.Despawn_Player.rpc(Sender_Identifier)

# Server side half of the ping:echoes the caller's time stamp straight back so the round trip can be measured.
@rpc("any_peer","reliable")
func Ping_Request(Timestamp: int) -> void:
	if !multiplayer.is_server() || !(multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		return
	var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
	Ping_Response.rpc_id(Sender_Identifier,Timestamp)

# Client side half of the ping:records the elapsed milliseconds only when the echo matches the request still in flight.
@rpc("any_peer","reliable")
func Ping_Response(Timestamp: int) -> void:
	if multiplayer.is_server():
		return
	if Ping_Pending && Timestamp == Ping_Sent_Timestamp:
		Ping_Milliseconds = maxi(0,int(Time.get_ticks_msec()) - Timestamp)
		Ping_Pending = false

# Lets a player claim a vehicle;the server grants it and hands the synchronizer over along with the car.
@rpc("any_peer","reliable")
func Request_Car_Authority(Car_Path: NodePath) -> void:
	if !multiplayer.is_server() || !(multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		return
	var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
	Set_Car_Authority(Car_Path,Sender_Identifier)

# Returns a vehicle to the server when the driver lets go so idle cars are authoritative on the host again.
@rpc("any_peer","reliable")
func Release_Car_Authority(Car_Path: NodePath) -> void:
	if !multiplayer.is_server() || !(multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		return
	Set_Car_Authority(Car_Path,1)

# Moves a vehicle and its synchronizer to a new authority and fires the entered or left movement event for the driver change.
func Set_Car_Authority(Car_Path: NodePath,New_Authority: int) -> void:
	var Car: Node = get_tree().root.get_node_or_null(Car_Path)
	if Car == null:
		return
	Car.set_multiplayer_authority(New_Authority)
	var Sync: Node = Car.get_node_or_null("Synchronizer")
	if Sync:
		Sync.set_multiplayer_authority(New_Authority)
	var Driver: Node3D = Car.get("Player") if "Player" in Car else null
	# Handing a car to a peer announces the entry while handing it back to the server announces the exit,so gameplay listeners see both directions.
	if New_Authority > 1:
		MovementAPI.Dispatch("Vehicle_Entered",[Find_Player_Node(New_Authority),Car as Node3D])
	else:
		MovementAPI.Dispatch("Vehicle_Left",[Driver as Node3D,Car as Node3D])

# Tears the connection down and clears every piece of session state,then emits the signals the menus need to redraw from scratch.
func Reset_Multiplayer() -> void:
	var Peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if Peer is ENetMultiplayerPeer:
		Peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	Stop_Advertising()
	Player_Names.clear()
	Player_Teams.clear()
	Pending_Players.clear()
	Waiting_Players.clear()
	Chat_Log.clear()
	Global_Chat_Log.clear()
	Player_Kills.clear()
	Player_Deaths.clear()
	Kill_Feed.clear()
	Server_Password = ""
	Is_Admin = false
	Admin_Peer = 0
	Dedicated_Server = false
	Team_Chat_Enabled = false
	Match_In_Progress = false
	Round_Time_Left = 0.0
	Round_Time_Accumulator = 0.0
	Player_List_Changed.emit()
	Ping_Milliseconds = 0
	Ping_Pending = false
	Ping_Accumulator = 0.0
	Round_Time_Changed.emit()
	Chat_Changed.emit()
	Global_Chat_Changed.emit()
	Multiplayer_Reset.emit()

# Stores the local player's name with the edges trimmed and capped at the maximum length.
func Set_Player_Name(Name: String) -> void:
	Player_Name = Name.strip_edges().substr(0,Maximum_Name_Length)

# Server side join handshake:validates the name and password,checks the player cap,then broadcasts the newcomer to everyone and catches them up on state.
@rpc("any_peer","call_local","reliable")
func Register_Name(Name: String,Password: String = "") -> void:
	if multiplayer.is_server() && multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
		Name = Name.strip_edges().substr(0,Maximum_Name_Length)
		if Name.is_empty():
			return
		if Player_Names.has(Sender_Identifier):
			Set_Name(Sender_Identifier,Name)
			Set_Name.rpc(Sender_Identifier,Name)
			return
		# A dedicated server registers itself too,so its own entry is subtracted before the cap is compared.
		var Real_Player_Count: int = Player_Names.size()
		if Dedicated_Server && Player_Names.has(multiplayer.get_unique_id()):
			Real_Player_Count -= 1
		if !Player_Names.has(Sender_Identifier):
			# The password is checked before the player is recorded,so a refused peer never appears in the player list.
			if !Server_Password.is_empty() && Password != Server_Password:
				print("Peer:",Sender_Identifier," rejected:wrong password")
				Reject_Join.rpc_id(Sender_Identifier,"Wrong password!")
				return
			if Real_Player_Count >= Maximum_Players:
				print("Peer:",Sender_Identifier," rejected: server full (",Real_Player_Count,"/",Maximum_Players,")")
				Reject_Join.rpc_id(Sender_Identifier,"Server is full!(Max " + str(Maximum_Players) + " players)")
				return
			if Pending_Players.has(Sender_Identifier):
				Pending_Players.erase(Sender_Identifier)
			Set_Name(Sender_Identifier,Name)
			Set_Name.rpc(Sender_Identifier,Name)
			Sync_Game_Mode.rpc_id(Sender_Identifier,Game_Mode)
			var Time_String: String = Time.get_time_string_from_system()
			print("[%s] [Server thread/INFO]: %s joined the server (ID: %d)" % [Time_String,Name,Sender_Identifier])
			Server_Chat.rpc("%s joined the server" % Name)
			MovementAPI.Dispatch("Player_Joined",[Sender_Identifier,Name])
			for Existing_Identifier: int in Player_Names.keys():
				if Existing_Identifier != Sender_Identifier:
					Set_Name.rpc_id(Sender_Identifier,Existing_Identifier,Player_Names[Existing_Identifier])
			# A player joining after the match started still gets a team so the scoreboard stays complete.
			if Match_In_Progress && !Player_Teams.has(Sender_Identifier):
				Assign_Team(Sender_Identifier)
			# Someone joining mid match goes to the waiting room instead of straight into the running fight,so they spawn on the next respawn tick.
			if Match_In_Progress:
				print("[%s] [Server thread/INFO]: Peer %d joined mid-match - sent to waiting room" % [Time_String,Sender_Identifier])
				Waiting_Players[Sender_Identifier] = Time.get_ticks_msec() / 1000.0
				Set_Waiting.rpc_id(Sender_Identifier,true)
				Start_Match.rpc_id(Sender_Identifier)
	elif Name == Player_Name:
		Set_Name(multiplayer.get_unique_id(),Name)

# Puts the player on the smaller team,or a random one when the counts match,then announces it to every peer.
func Assign_Team(Player_Identifier: int) -> void:
	var Blue_Count: int = 0
	var Red_Count: int = 0
	for Existing_Identifier: int in Player_Teams:
		if Player_Teams[Existing_Identifier] == "Blue":
			Blue_Count += 1
		elif Player_Teams[Existing_Identifier] == "Red":
			Red_Count += 1
	var Team: String
	if Blue_Count != Red_Count:
		if Blue_Count < Red_Count:
			Team = "Blue"
		else:
			Team = "Red"
	else:
		if randi() % 2 == 0:
			Team = "Blue"
		else:
			Team = "Red"
	Player_Teams[Player_Identifier] = Team
	Set_Team.rpc(Player_Identifier,Team)

# Remote procedure call that stores a player's team,notifies gameplay listeners and refreshes the player list.
@rpc("authority","call_local","reliable")
func Set_Team(Player_Identifier: int,Team: String) -> void:
	Player_Teams[Player_Identifier] = Team
	MovementAPI.Dispatch("Team_Changed",[Player_Identifier,Team])
	Player_List_Changed.emit()

# Formats a player's name with the team prefix for lists and chat whenever they are on a team.
func Get_Display_Name(Player_Identifier: int) -> String:
	var Raw_Name: String = Player_Names.get(Player_Identifier,"Player %d" % Player_Identifier)
	if Player_Teams.has(Player_Identifier):
		return "[%s] %s" % [Player_Teams[Player_Identifier],Raw_Name]
	return Raw_Name

# The team colour used for chat names and the scoreboard,with blue as the fallback for an unknown team.
func Get_Team_Color(Team: String) -> Color:
	if Team == "Red":
		return Color(1.0,0.35,0.35)
	return Color(0.3,0.6,1.0)

# Remote procedure call that tells a refused client why it was not allowed in so the reason can be shown.
@rpc("authority","reliable")
func Reject_Join(Reason: String) -> void:
	Join_Rejected.emit(Reason)

# Remote procedure call that records a player's display name and refreshes the list.
@rpc("authority","call_local","reliable")
func Set_Name(Player_Identifier: int,Name: String) -> void:
	Player_Names[Player_Identifier] = Name
	Player_List_Changed.emit()

# Remote procedure call that forgets a player's name,only emitting when there was something to remove.
@rpc("authority","call_local","reliable")
func Remove_Name(Player_Identifier: int) -> void:
	if Player_Names.has(Player_Identifier):
		Player_Names.erase(Player_Identifier)
		Player_List_Changed.emit()

# Starts the verification clock for a new peer and,on a dedicated server,grants admin to the first connection so commands work headless.
func On_Player_Connected(Player_Identifier: int) -> void:
	if multiplayer.is_server() && multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		Pending_Players[Player_Identifier] = Time.get_ticks_msec() / 1000.0
		if Dedicated_Server && Admin_Peer == 0:
			Admin_Peer = Player_Identifier
			Set_Admin.rpc_id(Player_Identifier,true)

# Cleans up everything belonging to a peer that left:names,teams,pending and waiting entries,admin rights and the round when the server empties.
func On_Player_Disconnected(Player_Identifier: int) -> void:
	if multiplayer.is_server() && multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var Name: String = Player_Names.get(Player_Identifier,"Player %d" % Player_Identifier)
		var Time_String: String = Time.get_time_string_from_system()
		print("[%s] [Server thread/INFO]: %s left the server" % [Time_String,Name])
		Server_Chat.rpc("%s left the server" % Name)
		MovementAPI.Dispatch("Player_Left",[Player_Identifier])
		Remove_Name.rpc(Player_Identifier)
		if Player_Teams.has(Player_Identifier):
			Player_Teams.erase(Player_Identifier)
			Player_List_Changed.emit()
		if Pending_Players.has(Player_Identifier):
			Pending_Players.erase(Player_Identifier)
		if Waiting_Players.has(Player_Identifier):
			Waiting_Players.erase(Player_Identifier)
		if Admin_Peer == Player_Identifier:
			Admin_Peer = 0
		# Once the last player is gone the match state resets so the next session starts on a clean round.
		if multiplayer.get_peers().is_empty():
				Match_In_Progress = false
				Round_Ended = false
				Round_Time_Left = 0.0
				Round_Time_Accumulator = 0.0
				Round_Time_Changed.emit()

# Server side chat entry point:runs commands,validates the message,records unknown senders' names and relays the line to every peer.
@rpc("any_peer","reliable")
func Send_Chat(Message: String,Sender_Identifier: int = 0,Sender: String = "") -> void:
	if !multiplayer.is_server():
		return
	Sender_Identifier = multiplayer.get_remote_sender_identifier()
	# A missing sender means the server itself,which takes the reserved host identifier.
	if Sender_Identifier == 0:
		Sender_Identifier = 1
	var Trimmed: String = Message.strip_edges()
	if Trimmed.is_empty() || Trimmed.length() > Maximum_Chat_Length:
		return
	# Commands are executed on the server only,so a client cannot fake its own admin checks.
	if Trimmed.begins_with("/"):
		Handle_Command(Sender_Identifier,Trimmed)
		return
	var Sender_Name: String = Sender.strip_edges()
	if Sender_Name.is_empty():
		Sender_Name = Player_Names.get(Sender_Identifier,Player_Name)
	if !Player_Names.has(Sender_Identifier) && !Sender_Name.is_empty():
		Set_Name(Sender_Identifier,Sender_Name)
	var Display_Name: String
	if Player_Names.has(Sender_Identifier):
		Display_Name = Get_Display_Name(Sender_Identifier)
	else:
		Display_Name = Sender_Name
	var Time_String: String = Time.get_time_string_from_system()
	print("[%s] [CHAT]: [%s]: %s" % [Time_String,Display_Name,Trimmed])
	Receive_Chat.rpc(Trimmed,Sender_Identifier,Sender_Name)

# Displays an incoming chat line in the sender's team colour when they have one and passes it to gameplay listeners.
@rpc("authority","call_local","reliable")
func Receive_Chat(Message: String,Sender_Identifier: int,Sender: String) -> void:
	var Trimmed: String = Message.strip_edges()
	if Trimmed.is_empty():
		return
	var Sender_Name: String = Sender.strip_edges()
	if Sender_Name.is_empty():
		Sender_Name = Player_Names.get(Sender_Identifier,Sender_Name)
	var Display_Name: String
	if Sender_Identifier == multiplayer.get_unique_id() || Sender_Identifier == 0:
		Display_Name = Localization.Translate("You")
	elif Player_Names.has(Sender_Identifier):
		Display_Name = Get_Display_Name(Sender_Identifier)
	else:
		Display_Name = Sender_Name
	if Player_Teams.has(Sender_Identifier):
		Chat_Log.append("[color=#%s]%s[/color]: %s" % [Get_Team_Color(Player_Teams[Sender_Identifier]).to_html(false),Display_Name,Trimmed])
	else:
		Chat_Log.append("[%s]: %s" % [Display_Name,Trimmed])
	if Chat_Log.size() > Chat_Log_Cap:
		Chat_Log.pop_front()
	Chat_Changed.emit()
	MovementAPI.Dispatch("Chat_Message",[Sender_Identifier,Sender_Name,Trimmed])

# Appends a system line to the local chat log only,without telling any peer.
func Server_Chat_Local(Message: String) -> void:
	Chat_Log.append(Message)
	if Chat_Log.size() > Chat_Log_Cap:
		Chat_Log.pop_front()
	Chat_Changed.emit()

# Remote procedure call that broadcasts a system chat line to every peer including this one.
@rpc("authority","call_local","reliable")
func Server_Chat(Message: String) -> void:
	Server_Chat_Local(Message)

# Sends a system line to one player,showing it locally when that player is this peer.
func Server_Chat_To_Player(Player_Identifier: int,Message: String) -> void:
	if Player_Identifier == 0 || Player_Identifier == multiplayer.get_unique_id():
		Server_Chat_Local(Message)
	else:
		Server_Chat_To.rpc_id(Player_Identifier,Message)

# Remote procedure call delivering a private system line to the addressed peer.
@rpc("authority","reliable")
func Server_Chat_To(Message: String) -> void:
	Server_Chat_Local(Message)

# Broadcasts a system line when connected and falls back to the local log when playing offline.
func Chat_Server_Message(Text: String) -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		Server_Chat.rpc(Text)
	else:
		Server_Chat_Local(Text)

# Reapplies every active game rule across the tree over the network when connected,or locally when offline.
func Apply_Game_Rules_Now() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		Apply_Game_Rules.rpc()
	else:
		Apply_Game_Rules()

# Reapplies a single game rule over the network when connected,or locally when offline.
func Apply_Game_Rule_Now(Rule: String,Value: Variant) -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		Apply_Game_Rule.rpc(Rule,Value)
	else:
		Apply_Game_Rule(Rule,Value)

# Builds the command list for autocomplete and help based on whether a match connection is active.
func Get_Available_Commands() -> PackedStringArray:
	var In_Server: bool = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	var Commands: PackedStringArray = ["/help","/h","/quit","/q","/leave","/l"]
	if In_Server:
		Commands.append_array(Multiplayer_Only_Commands)
		Commands.append_array(Available_Offline_Commands)
	else:
		Commands.append_array(["/host","/join","/j"])
		Commands.append_array(Available_Offline_Commands)
	return Commands

# Every command the game knows about,used where filtering by context is not wanted.
func Get_All_Commands() -> PackedStringArray:
	var Commands: PackedStringArray = ["/help","/h","/quit","/q","/leave","/l","/host","/join","/j"]
	Commands.append_array(Multiplayer_Only_Commands)
	Commands.append_array(Available_Offline_Commands)
	return Commands

# The help line shown by the help command,joining the available commands together.
func Get_Help_Text() -> String:
	return "Commands: " + ",".join(Get_Available_Commands())

# Runs a slash command typed in chat on the server,checking admin rights for each privileged command before dispatching it.
func Handle_Command(Sender_Identifier: int,Full: String) -> void:
	var Parts: PackedStringArray = Full.split(" ")
	if Parts.is_empty():
		return
	var Command: String = Parts[0].to_lower()
	# Gameplay listeners see every command before dispatch,so other scripts can hook their own ones.
	MovementAPI.Dispatch("Command",[Sender_Identifier,Command])
	# Commands that need a server are refused locally when offline instead of being sent nowhere.
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer) && Multiplayer_Only_Commands.has(Command):
		Server_Chat_To_Player(Sender_Identifier,"This command is only available in multiplayer.")
		return
	if Command == "/changeteam":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Change_Team(Sender_Identifier,Parts)
	elif Command == "/gamemode":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Game_Mode(Sender_Identifier,Parts)
	elif Command == "/kick":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Kick(Sender_Identifier,Parts)
	elif Command == "/gamerule":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Game_Rule(Parts)
	elif Command == "/tp" || Command == "/teleport":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Teleport(Sender_Identifier,Parts)
	elif Command == "/setmaxplayers":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Set_Maximum_Players(Sender_Identifier,Parts)
	elif Command == "/setpassword":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Set_Password(Sender_Identifier,Parts)
	elif Command == "/setroundtimer":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Set_Round_Timer(Sender_Identifier,Parts)
	elif Command == "/message" || Command == "/msg":
		Command_Message(Sender_Identifier,Parts)
	elif Command == "/teamchat" || Command == "/teamsg" || Command == "/t":
		Command_Team_Chat(Sender_Identifier,Parts)
	elif Command == "/leave" || Command == "/l":
		Command_Leave(Sender_Identifier)
	elif Command == "/help" || Command == "/h":
		Command_Help(Sender_Identifier)
	elif Command == "/say":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Say(Sender_Identifier,Parts)
	elif Command == "/start":
		if !Is_Admin_Command(Sender_Identifier):
			return
		Command_Start_Round()
	else:
		Server_Chat_To_Player(Sender_Identifier,"Not A Real Command!")

# Whether the sender may run a privileged command:always yes offline and on the dedicated server console,and otherwise only the admin peer.
func Is_Admin_Command(Sender_Identifier: int) -> bool:
	var In_Server: bool = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	if !In_Server:
		return true
	if Dedicated_Server && Sender_Identifier == 1:
		return true
	if Admin_Peer == 0 || Sender_Identifier != Admin_Peer:
		# The sender is told why,so a swallowed command does not look like the game simply ignored them.
		Server_Chat_To_Player(Sender_Identifier,"Only the admin can use that command.")
		return false
	return true

# Replies to the sender with the commands available in the current context.
func Command_Help(Sender_Identifier: int) -> void:
	Server_Chat_To_Player(Sender_Identifier,Get_Help_Text())

# Announces a message to every peer as a server line and mirrors it to the console.
func Command_Say(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 2:
		Server_Chat_To_Player(Sender_Identifier,"Usage: /say <message>")
		return
	var Message: String = " ".join(Parts.slice(1)).strip_edges()
	if Message.is_empty():
		return
	Server_Chat.rpc("[Announcement]: " + Message)
	print("[%s] [Announcement]: %s" % [Time.get_time_string_from_system(),Message])

# Server side kill bookkeeping:updates deaths and kills,keeps the feed to five entries,announces the kill and syncs the statistics to everyone.
@rpc("any_peer","call_local","reliable")
func Report_Kill(Killer_Identifier: int,Victim_Identifier: int,Weapon: String = "Weapon") -> void:
	if !multiplayer.is_server():
		return
	Player_Deaths[Victim_Identifier] = Player_Deaths.get(Victim_Identifier,0) + 1
	var Killer_Name: String = Player_Names.get(Killer_Identifier,"Player %d" % Killer_Identifier)
	var Victim_Name: String = Player_Names.get(Victim_Identifier,"Player %d" % Victim_Identifier)
	# A kill credited to nobody or to the victim themselves counts as a death only,so no kill is added.
	var Is_Suicide: bool = Killer_Identifier <= 0 || Killer_Identifier == Victim_Identifier
	MovementAPI.Dispatch("Kill",[Find_Player_Node(Killer_Identifier),Find_Player_Node(Victim_Identifier),Weapon])
	if !Is_Suicide:
		Player_Kills[Killer_Identifier] = Player_Kills.get(Killer_Identifier,0) + 1
		if Weapon == "Car":
			Kill_Feed.append("%s was rammed by %s" % [Victim_Name,Killer_Name])
		else:
			Kill_Feed.append("%s [%s] %s" % [Killer_Name,Weapon,Victim_Name])
	else:
		if Weapon == "Gravity":
			Kill_Feed.append("%s was slain by gravity" % Victim_Name)
		else:
			Kill_Feed.append("%s died" % Victim_Name)
	# The feed keeps the five most recent entries and drops the oldest beyond that.
	if Kill_Feed.size() > 5:
		Kill_Feed.pop_front()
	Sync_Kill_Feed.rpc(Kill_Feed.duplicate())
	var Kill_Message: String
	if Is_Suicide:
		if Weapon == "Gravity":
			Kill_Message = "%s was slain by gravity!" % Victim_Name
		else:
			Kill_Message = "%s died!" % Victim_Name
	else:
		if Weapon == "Car":
			Kill_Message = "%s was rammed by %s!" % [Victim_Name,Killer_Name]
		else:
			Kill_Message = "%s Was Killed By %s!" % [Victim_Name,Killer_Name]
	Server_Chat.rpc(Kill_Message)
	print("[%s] [KILL]: %s" % [Time.get_time_string_from_system(),Kill_Message])
	Sync_Stats.rpc(Player_Kills.duplicate(),Player_Deaths.duplicate())

# Remote procedure call that replaces the local kill feed with the server's copy and refreshes the display.
@rpc("authority","call_local","reliable")
func Sync_Kill_Feed(New_Feed: Array[String]) -> void:
	Kill_Feed.clear()
	for Item: String in New_Feed:
		Kill_Feed.append(str(Item))
	Kill_Feed_Changed.emit()

# Remote procedure call that replaces the local kill and death tables with the server's copies.
@rpc("authority","call_local","reliable")
func Sync_Stats(Kills: Dictionary,Deaths: Dictionary) -> void:
	Player_Kills.clear()
	Player_Deaths.clear()
	for Identifier: int in Kills:
		Player_Kills[int(Identifier)] = int(Kills[Identifier])
	for Identifier: int in Deaths:
		Player_Deaths[int(Identifier)] = int(Deaths[Identifier])
	Player_List_Changed.emit()

# Sets the player cap from chat,clamping to the supported range and announcing the new value.
func Command_Set_Maximum_Players(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 2 || !Parts[1].is_valid_int():
		Server_Chat_To_Player(Sender_Identifier,"Usage: /setmaxplayers <2-32>")
		return
	var Number: int = clamp(Parts[1].to_int(),2,32)
	Maximum_Players = Number
	Server_Chat.rpc("Max players set to " + str(Number))

# Sets or clears the server password;an empty argument removes it so anyone can join.
func Command_Set_Password(_Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 2:
		Server_Password = ""
		Server_Chat.rpc("Server password removed.")
		return
	Server_Password = Parts[1]
	Server_Chat.rpc("Server password updated.")

# Sets the round length in seconds with a floor of ten,refills the clock and syncs it to every peer.
func Command_Set_Round_Timer(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 2 || !Parts[1].is_valid_float():
		Server_Chat_To_Player(Sender_Identifier,"Usage: /setroundtimer <seconds>")
		return
	# Ten seconds is the shortest round the command accepts,so the timer cannot be set to something meaningless.
	var Seconds: float = maxf(10.0,Parts[1].to_float())
	Round_Time = Seconds
	Round_Time_Left = Round_Time
	Sync_Round_Time.rpc(Round_Time_Left)
	Server_Chat.rpc("Round timer set to " + str(Seconds) + " seconds.")

# Sends a private message by name or player identifier,echoing it to the sender and delivering it to the target.
func Command_Message(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 3:
		Server_Chat_To_Player(Sender_Identifier,"Usage: /message <player> <message>")
		return
	var Target_Identifier: int = Find_Player_Identifier(Parts[1])
	if Target_Identifier == 0:
		Server_Chat_To_Player(Sender_Identifier,"Player '" + Parts[1] + "' not found.")
		return
	var Message: String = " ".join(Parts.slice(2)).substr(0,Maximum_Chat_Length)
	var Sender_Name: String = Player_Names.get(Sender_Identifier,"Player %d" % Sender_Identifier)
	var Target_Name: String = Player_Names.get(Target_Identifier,"Player %d" % Target_Identifier)
	print("[Private] [%s -> %s]: %s" % [Sender_Name,Target_Name,Message])
	if Target_Identifier == Sender_Identifier:
		Private_Chat_To(Sender_Identifier,Sender_Identifier,Sender_Name,Message,false)
		return
	Private_Chat_To(Sender_Identifier,Sender_Identifier,Target_Name,Message,true)
	Private_Chat_To(Target_Identifier,Sender_Identifier,Sender_Name,Message,false)

# Delivers one side of a private message,showing it locally when the recipient is this peer instead of going over the network.
func Private_Chat_To(Player_Identifier: int,Sender_Identifier: int,Other_Name: String,Message: String,Is_Echo: bool) -> void:
	# A message addressed to this peer is shown directly rather than sent out over the network.
	if Player_Identifier == 0 || Player_Identifier == multiplayer.get_unique_id():
		Receive_Private_Message(Sender_Identifier,Other_Name,Message,Is_Echo)
	else:
		Receive_Private_Message.rpc_id(Player_Identifier,Sender_Identifier,Other_Name,Message,Is_Echo)
	
# Remote procedure call that appends a private message to the chat log in the right direction for whoever is reading it.
@rpc("authority","call_local","reliable")
func Receive_Private_Message(_Sender_Identifier: int,Other_Name: String,Message: String,Is_Echo: bool) -> void:
	var Trimmed: String = Message.strip_edges().substr(0,Maximum_Chat_Length)
	if Trimmed.is_empty():
		return
	if Is_Echo:
		Chat_Log.append("[You -> %s]: %s" % [Other_Name,Trimmed])
	else:
		Chat_Log.append("[%s -> You]: %s" % [Other_Name,Trimmed])
	if Chat_Log.size() > Chat_Log_Cap:
		Chat_Log.pop_front()
	Chat_Changed.emit()

# Relays a team chat command line from a player who is already on a team.
func Command_Team_Chat(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 2:
		return
	if !Player_Teams.has(Sender_Identifier):
		Server_Chat_To_Player(Sender_Identifier,"You're not on a team yet.")
		return
	var Message: String = " ".join(Parts.slice(1)).substr(0,Maximum_Chat_Length)
	var Sender_Name: String = Player_Names.get(Sender_Identifier,"Player %d" % Sender_Identifier)
	Receive_Team_Chat.rpc(Sender_Identifier,Sender_Name,Message)

# Server side team chat:verifies the sender is on a team,logs the line and relays it to every peer.
@rpc("any_peer","call_local","reliable")
func Send_Team_Chat(Message: String) -> void:
	if !multiplayer.is_server():
		return
	var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
	if Sender_Identifier == 0:
		Sender_Identifier = 1
	var Trimmed: String = Message.strip_edges()
	if Trimmed.is_empty() || Trimmed.length() > Maximum_Chat_Length:
		return
	if !Player_Teams.has(Sender_Identifier):
		Server_Chat_To_Player(Sender_Identifier,"You're not on a team yet.")
		return
	var Sender_Name: String = Player_Names.get(Sender_Identifier,"Player %d" % Sender_Identifier)
	var Player_Team: String = Player_Teams[Sender_Identifier]
	print("[Team] [%s] %s: %s" % [Player_Team,Get_Display_Name(Sender_Identifier),Trimmed])
	Receive_Team_Chat.rpc(Sender_Identifier,Sender_Name,Trimmed)

# Remote procedure call that shows a team line only to players who share the sender's team.
@rpc("authority","call_local","reliable")
func Receive_Team_Chat(Sender_Identifier: int,Sender_Name: String,Message: String) -> void:
	var Player_Team: String = Player_Teams.get(multiplayer.get_unique_id(),"")
	if Player_Team.is_empty():
		return
	if Player_Teams.get(Sender_Identifier,"") != Player_Team:
		return
	var Display_Name: String
	if Sender_Identifier == multiplayer.get_unique_id():
		Display_Name = Localization.Translate("You")
	elif Player_Names.has(Sender_Identifier):
		Display_Name = Get_Display_Name(Sender_Identifier)
	else:
		Display_Name = Sender_Name
	Chat_Log.append("[Team] [color=#%s]%s[/color]: %s" % [Get_Team_Color(Player_Team).to_html(false),Display_Name,Message])
	if Chat_Log.size() > Chat_Log_Cap:
		Chat_Log.pop_front()
	Chat_Changed.emit()

# Handles commands typed into chat before they reach the server:quitting,hosting,joining,help,team chat mode and the plain text that falls through.
func Handle_Client_Command(Text: String) -> bool:
	var Trimmed: String = Text.strip_edges()
	var Lower: String = Trimmed.to_lower()
	var In_Server: bool = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	if In_Server && (Lower == "/host" || Lower.begins_with("/host ") || Lower == "/join" || Lower.begins_with("/join ") || Lower == "/j" || Lower.begins_with("/j ")):
		Server_Chat_Local("You are already in a server.")
		return true
	if Lower == "/leave" || Lower == "/l":
		return false
	if Lower == "/quit" || Lower == "/q":
		get_tree().quit()
		return true
	if Lower == "/host" || Lower.begins_with("/host "):
		# TODO: This default port duplicates the exported Port value;use the export so the inspector stays the only place the number is set.
		var Port_Value: int = 8789
		var Parts: PackedStringArray = Trimmed.split(" ")
		if Parts.size() > 1 && Parts[1].is_valid_int():
			Port_Value = clamp(Parts[1].to_int(),1,65535)
		var Peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		var error: Error = Peer.create_server(Port_Value,33)
		if error != OK:
			Server_Chat_Local("Failed to host on port " + str(Port_Value) + ": " + error_string(error))
			return true
		# The range coder is switched on before the peer is installed so every packet from the very first one is compressed.
		Peer.get_host().compress(ENetConnection.COMPRESS_RANGE_CODER)
		multiplayer.multiplayer_peer = Peer
		Admin_Peer = 1
		Start_Advertising()
		Set_Name.rpc(1,Player_Name)
		Server_Chat_Local("Hosting server on port " + str(Port_Value))
		LoadingScreen.Load_Scene("res://Scenes/Multiplayer/Multiplayer Map.tscn")
		return true
	if Lower == "/join" || Lower.begins_with("/join ") || Lower == "/j" || Lower.begins_with("/j "):
		var Parts: PackedStringArray = Trimmed.split(" ")
		if Parts.size() < 2:
			Server_Chat_Local("Usage: /join <ip:port>")
			return true
		var Target: String = Parts[1].strip_edges()
		var Target_Port: int = 8789
		var Address_String: String = Target
		# The address may carry a port after a colon;without one the default join port is used.
		if Target.contains(":"):
			var Split: PackedStringArray = Target.split(":")
			Address_String = Split[0]
			if Split[1].is_valid_int():
				Target_Port = Split[1].to_int()
		var Peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		var Error_Code: Error = Peer.create_client(Address_String,Target_Port)
		if Error_Code != OK:
			Server_Chat_Local("Failed to connect to " + Target + ": " + error_string(Error_Code))
			return true
		# The range coder is switched on before the peer is installed so every packet from the very first one is compressed.
		Peer.get_host().compress(ENetConnection.COMPRESS_RANGE_CODER)
		multiplayer.multiplayer_peer = Peer
		Server_Chat_Local("Connecting to " + Address_String + ":" + str(Target_Port) + "...")
		LoadingScreen.Load_Scene("res://Scenes/Multiplayer/Multiplayer Map.tscn")
		return true
	if Lower == "/help" || Lower == "/h":
		Server_Chat_Local(Get_Help_Text())
		return true
	if Lower == "/teamchat" || Lower.begins_with("/teamchat ") || Lower == "/teamsg" || Lower.begins_with("/teamsg ") || Lower == "/t" || Lower.begins_with("/t "):
		if !In_Server:
			Server_Chat_Local("You must be in a server to use team chat.")
			return true
		var Space_Index: int = Trimmed.find(" ")
		# With no argument the command toggles team chat mode on and off instead of sending a line.
		if Space_Index == -1:
			Team_Chat_Enabled = !Team_Chat_Enabled
			Server_Chat_Local("Team chat: " + ("ON" if Team_Chat_Enabled else "OFF"))
		else:
			Send_Team_Chat.rpc(Trimmed.substr(Space_Index + 1).strip_edges())
		return true
	if Lower == "/message" || Lower.begins_with("/message ") || Lower == "/msg" || Lower.begins_with("/msg "):
		# Private messages are routed by the server,so this branch only catches the offline case and otherwise falls through.
		if !In_Server:
			Server_Chat_Local("You must be in a server to use /message.")
			return true
		return false
	# While team chat mode is on every plain line becomes a team message,which is the point of the toggle.
	if Team_Chat_Enabled && In_Server && !Lower.begins_with("/"):
		Send_Team_Chat.rpc(Trimmed)
		return true
	return false

# Admin command that moves a named player to a team and announces the move in the server chat.
func Command_Change_Team(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 3:
		Server_Chat.rpc("Usage: /changeteam <player> <red|blue>")
		return
	var Target_Identifier: int = Find_Player_Identifier(Parts[1])
	if Target_Identifier == 0:
		Server_Chat.rpc("Player '" + Parts[1] + "' not found.")
		return
	var Team: String = Parts[2].to_lower()
	if Team != "red" && Team != "blue":
		Server_Chat.rpc("Usage: /changeteam <player> <red|blue>")
		return
	Set_Team(Target_Identifier,Team.capitalize())
	Server_Chat.rpc("%s moved %s to %s." % [Player_Names.get(Sender_Identifier,"Host"),Player_Names.get(Target_Identifier,"Player"),Team.capitalize()])

# Admin command that changes the game mode,showing usage and the current mode when no argument is given.
func Command_Game_Mode(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 2:
		Server_Chat_To_Player(Sender_Identifier,"Usage: /gamemode <Team Deathmatch (TDM) | Free For All (FFA) | Capture The Flag (CTF)>")
		Server_Chat_To_Player(Sender_Identifier,"Current mode: " + Get_Game_Mode_Display_Name(Game_Mode))
		return
	var Mode: String = " ".join(Parts.slice(1))
	Set_Game_Mode(Mode)

# Applies a new mode everywhere:canonicalises it,notifies gameplay,ends a running match and syncs the choice to every peer.
func Set_Game_Mode(New_Mode: String) -> void:
	Game_Mode = Normalize_Game_Mode(New_Mode)
	MovementAPI.Dispatch("Game_Mode_Changed",[Game_Mode])
	if Match_In_Progress:
		Reset_Match_For_Mode_Change()
	Sync_Game_Mode.rpc(Game_Mode)
	Server_Chat.rpc("Game mode set to " + Get_Game_Mode_Display_Name(Game_Mode) + ".")

# Ends the current match and asks the map to reset the round so the new mode starts from a clean state.
func Reset_Match_For_Mode_Change() -> void:
	if !multiplayer.is_server():
		return
	Match_In_Progress = false
	Round_Time_Left = 0.0
	Round_Time_Accumulator = 0.0
	var Map_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
	if Map_Node && Map_Node.has_method("Reset_Round"):
		Map_Node.rpc("Reset_Round")
	Round_Time_Changed.emit()

# Remote procedure call that stores the canonical mode on this peer and refreshes the lists that show it.
@rpc("authority","call_local","reliable")
func Sync_Game_Mode(New_Mode: String) -> void:
	Game_Mode = Normalize_Game_Mode(New_Mode)
	MovementAPI.Dispatch("Game_Mode_Changed",[Game_Mode])
	Player_List_Changed.emit()
	Round_Time_Changed.emit()

# Remote procedure call that tells every peer which stage the match will load.
@rpc("authority","call_local","reliable")
func Sync_Selected_Stage(Stage_Key: String) -> void:
	Selected_Stage = Stage_Key
	GameManager.Current_Stage = Stage_Key
	Player_List_Changed.emit()

# In Free For All every player identifier gets its own hue;otherwise the team colour is used.
func Get_Player_Color(Player_Identifier: int) -> Color:
	if Game_Mode == "FFA":
		return Color.from_hsv(float(Player_Identifier * 37 % 100) / 100.0,0.65,0.95)
	return Get_Team_Color(Player_Teams.get(Player_Identifier,"Blue"))

# Admin command that disconnects a named player after announcing the kick and refusing to remove the host.
func Command_Kick(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 2:
		Server_Chat.rpc("Usage: /kick <player> [reason]")
		return
	var Target_Identifier: int = Find_Player_Identifier(Parts[1])
	if Target_Identifier == 0:
		Server_Chat.rpc("Player '" + Parts[1] + "' not found.")
		return
	if Target_Identifier == 1:
		Server_Chat.rpc("You cannot kick the host.")
		return
	var Net_Peer: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if Net_Peer == null:
		return
	var Reason: String = " ".join(Parts.slice(2)).strip_edges()
	var Target_Name: String = Player_Names.get(Target_Identifier,"Player")
	var Sender_Name: String = Player_Names.get(Sender_Identifier,"Host")
	if Reason.is_empty():
		Server_Chat.rpc("%s kicked %s." % [Sender_Name,Target_Name])
	else:
		Server_Chat.rpc("%s kicked %s (Reason: %s)." % [Sender_Name,Target_Name,Reason])
	Net_Peer.disconnect_peer(Target_Identifier)

# The gamerule command:lists rules with no arguments,resets one with a single argument and sets it from a value with two.
func Command_Game_Rule(Parts: PackedStringArray) -> void:
	if Parts.size() < 2:
		List_Game_Rules()
		return
	var Rule: String = Parts[1]
	if Parts.size() < 3:
		if Game_Rules.has(Rule):
			Game_Rules.erase(Rule)
			Apply_Game_Rule_Now(Rule,Rule_Defaults.get(Rule,null))
			Chat_Server_Message("Game rule '" + Rule + "' reset.")
		else:
			Chat_Server_Message("Game rule '" + Rule + "' is not set.")
		return
	if !Parts[2].is_valid_float():
		Chat_Server_Message("Usage: /gamerule <Rule> <Value>")
		return
	# The untouched value is captured the first time a rule changes so a reset can put it back.
	if !Rule_Defaults.has(Rule):
		Rule_Defaults[Rule] = Find_Rule_Default(Rule)
	Game_Rules[Rule] = Parse_Game_Rule_Value(Parts[2])
	Apply_Game_Rules_Now()
	Chat_Server_Message("Game rule '" + Rule + "' set to " + Parts[2] + ".")

# Prints every active rule and its value,or a hint when nothing has been set.
func List_Game_Rules() -> void:
	if Game_Rules.is_empty():
		Chat_Server_Message("No game rules set. Try /gamerule Sprinting_Speed 20")
		return
	var Lines: PackedStringArray = []
	for Rule: String in Game_Rules:
		Lines.append(Rule + ": " + str(Game_Rules[Rule]))
	Chat_Server_Message("Game rules: " + ",".join(Lines))

# Resolves a name or numeric player identifier typed in chat,returning zero when nothing matches.
func Find_Player_Identifier(Argument: String) -> int:
	if Argument.is_valid_int():
		var As_Integer: int = Argument.to_int()
		if Player_Names.has(As_Integer):
			return As_Integer
		return 0
	for Identifier: int in Player_Names:
		if str(Player_Names[Identifier]).to_lower() == Argument.to_lower():
			return Identifier
	return 0

# Teleport command with an optional player target:coordinates alone move the sender and a name first moves that player.
func Command_Teleport(Sender_Identifier: int,Parts: PackedStringArray) -> void:
	if Parts.size() < 3:
		Chat_Server_Message("Usage: /tp X Y Z")
		return
	var Target_Identifier: int = Sender_Identifier
	var Coordinate_Index: int = 1
	if !Parts[1].is_valid_float():
		Target_Identifier = Find_Player_Identifier(Parts[1])
		if Target_Identifier == 0:
			Server_Chat_To_Player(Sender_Identifier,"Player not found.")
			return
		Coordinate_Index = 2
	if Parts.size() < Coordinate_Index + 3 || !Parts[Coordinate_Index].is_valid_float() || !Parts[Coordinate_Index + 1].is_valid_float() || !Parts[Coordinate_Index + 2].is_valid_float():
		Chat_Server_Message("Usage: /tp X Y Z or /tp <Player> X Y Z")
		return
	var Position: Vector3 = Vector3(float(Parts[Coordinate_Index]),float(Parts[Coordinate_Index + 1]),float(Parts[Coordinate_Index + 2]))
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		if Target_Identifier == Sender_Identifier:
			Teleport_Player(Position)
		else:
			Teleport_Player.rpc_id(Target_Identifier,Position)
	else:
		var Local_Player: Node3D = Find_Player_Node(1)
		if Local_Player:
			Local_Player.global_position = Position
	Server_Chat_To_Player(Target_Identifier,"Teleported to " + str(Position))

# Remote procedure call that moves the calling player's own body to the requested position.
@rpc("any_peer","reliable")
func Teleport_Player(Position: Vector3) -> void:
	var Player_Node: Node3D = Find_Player_Node(multiplayer.get_unique_id())
	if Player_Node:
		Player_Node.global_position = Position

# Finds a player's scene node by name;offline the single local player is any node in the player group whose name is not a number.
func Find_Player_Node(Identifier: int) -> Node3D:
	if !(multiplayer.multiplayer_peer is ENetMultiplayerPeer) && Identifier == 1:
		# TODO: Offline the local player is recognised only by having a name that is not a number,so renaming that node would break every lookup.
		for Player: Node in get_tree().get_nodes_in_group("Player"):
			if Player is Node3D && !Player.name.is_valid_int():
				return Player
		return null
	for Player: Node in get_tree().get_nodes_in_group("Player"):
		if Player is Node3D && Player.name.is_valid_int() && Player.name.to_int() == Identifier:
			return Player
	return null

# Remote procedure call that applies every active rule across the whole scene tree.
@rpc("authority","call_local","reliable")
func Apply_Game_Rules() -> void:
	for Rule: String in Game_Rules:
		Apply_Game_Rule_In(get_tree().root,Rule,Game_Rules[Rule])

# Remote procedure call that applies one rule across the whole scene tree.
@rpc("authority","call_local","reliable")
func Apply_Game_Rule(Rule: String,Value: Variant) -> void:
	Apply_Game_Rule_In(get_tree().root,Rule,Value)

# Walks the tree applying one rule to any node that exposes a property of that name,skipping the protected scripts.
func Apply_Game_Rule_In(Target_Node: Node,Rule: String,Value: Variant) -> void:
	if Target_Node == get_tree().root:
		for Child: Node in Target_Node.get_children():
			Apply_Game_Rule_In(Child,Rule,Value)
		return
	# The lobby,manager and button scripts are skipped so a rule sharing one of their property names cannot overwrite real state.
	if Ignored_Node_Names.has(Target_Node.name):
		return
	if Rule in Target_Node:
		Set_Game_Rule_On_Node(Target_Node,Rule,Value)
	for Child: Node in Target_Node.get_children():
		Apply_Game_Rule_In(Child,Rule,Value)

# Applies every active rule to a node that has just entered the tree so newly spawned objects match the current settings.
func Apply_Game_Rules_To_Node(Target_Node: Node) -> void:
	if Is_Ignored_Node(Target_Node) || Game_Rules.is_empty():
		return
	for Rule: String in Game_Rules:
		if Rule in Target_Node:
			Set_Game_Rule_On_Node(Target_Node,Rule,Game_Rules[Rule])

# Sets a rule value on one node,coercing it to the property's existing type and loading resources from paths for resource properties.
func Set_Game_Rule_On_Node(Target_Node: Node,Rule: String,Value: Variant) -> void:
	var Current: Variant = Target_Node.get(Rule)
	if Current is int:
		Target_Node.set(Rule,int(Value))
	elif Current is float:
		Target_Node.set(Rule,float(Value))
	elif Current is String:
		Target_Node.set(Rule,str(Value))
	elif Current is bool:
		var Parsed: Variant = Parse_Game_Rule_Value(str(Value))
		if Parsed is bool:
			Target_Node.set(Rule,Parsed)
	# Resource properties take a path string that is loaded,which is how a rule can swap a scene,a texture or a sound.
	elif Current is PackedScene || Current is Texture2D || Current is AudioStream:
		var Loaded_Resource: Resource = load(str(Value))
		if Loaded_Resource:
			Target_Node.set(Rule,Loaded_Resource)

# Turns typed command text into the closest typed value:integer,decimal,boolean or plain string.
func Parse_Game_Rule_Value(Text: String) -> Variant:
	if Text.is_valid_int():
		return Text.to_int()
	if Text.is_valid_float():
		return Text.to_float()
	if Text.to_lower() == "true":
		return true
	if Text.to_lower() == "false":
		return false
	return Text

# Finds the untouched value of a rule anywhere in the tree so it can be restored later.
func Find_Rule_Default(Rule: String) -> Variant:
	return Find_Rule_Default_In(get_tree().root,Rule)

# Recursive search for a rule's default value,returning null when no node exposes it.
func Find_Rule_Default_In(Target_Node: Node,Rule: String) -> Variant:
	if Target_Node == get_tree().root:
		for Child: Node in Target_Node.get_children():
			var Found: Variant = Find_Rule_Default_In(Child,Rule)
			if Found != null:
				return Found
		return null
	if Ignored_Node_Names.has(Target_Node.name):
		return null
	if Rule in Target_Node:
		return Target_Node.get(Rule)
	for Child: Node in Target_Node.get_children():
		var Found: Variant = Find_Rule_Default_In(Child,Rule)
		if Found != null:
			return Found
	return null

# Whether a node is one that rules must never be written to:the tree root and the protected script nodes.
func Is_Ignored_Node(Target_Node: Node) -> bool:
	return Target_Node == get_tree().root || Ignored_Node_Names.has(Target_Node.name)

# Forgets every active rule and its recorded default,returning the game to its natural settings.
func Reset_Game_Rules() -> void:
	Game_Rules.clear()
	Rule_Defaults.clear()

# Tab completion for chat:offers commands for a bare slash and per command argument suggestions once a space has been typed.
func Get_Completions(Text: String) -> PackedStringArray:
	if !Text.begins_with("/"):
		return []
	var Lower: String = Text.to_lower()
	if !Lower.contains(" "):
		var Matches: PackedStringArray = []
		for Command: String in Get_Available_Commands():
			var Command_Lower: String = Command.to_lower()
			if Command_Lower.begins_with(Lower) && Command_Lower.length() > Lower.length():
				Matches.append(Command)
		if Matches.is_empty():
			for Command: String in Get_Available_Commands():
				if Command.to_lower() == Lower:
					Matches.append(Command)
		return Matches
	var Parts: PackedStringArray = Text.split(" ",true)
	if Parts.is_empty():
		return []
	# Only the last word is completed,so arguments already typed earlier are left alone.
	var Partial: String = Parts[Parts.size() - 1].to_lower()
	if Text.ends_with(" "):
		Partial = ""
	var Command: String = Parts[0].to_lower()
	if Command == "/gamerule":
		if Parts.size() <= 2:
			return Get_Rule_Name_Matches(Partial)
		# Rule completion offers true and false plus the default and current values once a rule has been named.
		var Rule_Candidates: PackedStringArray = ["true","false"]
		var Default_Value: Variant = Rule_Defaults.get(Parts[1])
		if Default_Value == null:
			Default_Value = Find_Rule_Default(Parts[1])
			if Default_Value != null:
				Rule_Defaults[Parts[1]] = Default_Value
		if Default_Value != null:
			Rule_Candidates.append(str(Default_Value))
		var Current_Value: Variant = Game_Rules.get(Parts[1])
		if Current_Value != null:
			Rule_Candidates.append(str(Current_Value))
		return Get_String_Matches(Rule_Candidates,Partial)
	if Command == "/gamemode":
		return Get_String_Matches(Game_Modes,Partial)
	if Command == "/setmaxplayers":
		# TODO: These suggestions duplicate the clamp range in the setmaxplayers command;keep the numbers in one place.
		return Get_String_Matches(["2","4","8","12","16","24","32"],Partial)
	if Command == "/setroundtimer":
		return Get_String_Matches(["60","120","180","300","600","900","1800"],Partial)
	if Command == "/host":
		return Get_String_Matches(["8789"],Partial)
	if Command == "/tp" || Command == "/teleport":
		if Parts.size() == 2 && !Partial.is_empty() && !Partial.is_valid_float():
			return Get_Player_Name_Matches(Partial)
		return []
	if Command == "/join":
		# The local address first and then every server discovered so far,so a join target can be completed instead of typed.
		var Join_Candidates: PackedStringArray = ["127.0.0.1:8789"]
		for Server_Identifier: String in Servers.keys():
			var Server_Data: Dictionary = Servers[Server_Identifier]
			Join_Candidates.append(str(Server_Data.get("IP","")) + ":" + str(Server_Data.get("Port",8789)))
		return Get_String_Matches(Join_Candidates,Partial)
	if Command == "/changeteam":
		return Get_Player_And_Team_Matches(Partial,true)
	if Command == "/kick":
		return Get_Player_And_Team_Matches(Partial,false)
	if Command == "/message" || Command == "/msg":
		return Get_Player_And_Team_Matches(Partial,false)
	return []

# Case insensitive prefix matches over a completion list,leaving out an exact match that is already complete.
func Get_String_Matches(Candidates: PackedStringArray,Partial: String) -> PackedStringArray:
	var Matches: PackedStringArray = []
	for Candidate: String in Candidates:
		var Candidate_Lower: String = Candidate.to_lower()
		if Candidate_Lower.begins_with(Partial) && Candidate_Lower.length() > Partial.length():
			Matches.append(Candidate)
	return Matches

# Prefix matches against the cached game rule names for the gamerule argument.
func Get_Rule_Name_Matches(Partial: String) -> PackedStringArray:
	var Matches: PackedStringArray = []
	for Rule: String in Get_Game_Rule_Names():
		var Rule_Lower: String = Rule.to_lower()
		if Rule_Lower.begins_with(Partial) && Rule_Lower.length() > Partial.length():
			Matches.append(Rule)
	return Matches

# Player name completions with the team names offered too when the command accepts one.
func Get_Player_And_Team_Matches(Partial: String,With_Teams: bool) -> PackedStringArray:
	var Matches: PackedStringArray = Get_Player_Name_Matches(Partial)
	if With_Teams:
		if "red".begins_with(Partial) && Partial.length() < 3:
			Matches.append("red")
		if "blue".begins_with(Partial) && Partial.length() < 4:
			Matches.append("blue")
	return Matches

# Prefix matches against known player names,returning nothing when the text already names one exactly.
func Get_Player_Name_Matches(Partial: String) -> PackedStringArray:
	for Identifier: int in Player_Names:
		if str(Player_Names[Identifier]).to_lower() == Partial:
			return []
	var Matches: PackedStringArray = []
	for Identifier: int in Player_Names:
		var Name: String = str(Player_Names[Identifier])
		var Name_Lower: String = Name.to_lower()
		if Name_Lower.begins_with(Partial) && Name_Lower.length() > Partial.length():
			Matches.append(Name)
	return Matches

# Applies one completion to the current text,adding the separating space after a command word.
func Complete_Command(Text: String,Index: int = 0) -> String:
	var Completions: PackedStringArray = Get_Completions(Text)
	if Completions.is_empty():
		return ""
	Index = clampi(Index,0,Completions.size() - 1)
	if !Text.contains(" "):
		return Completions[Index] + " "
	var Space_Index: int = Text.rfind(" ")
	return Text.left(Space_Index + 1) + Completions[Index]

# Recursively gathers every script under Directory,so the rule scan still finds the ones grouped into subfolders.
func Collect_Script_Paths(Directory: String) -> PackedStringArray:
	var Paths: PackedStringArray = []
	var Folder: DirAccess = DirAccess.open(Directory)
	if Folder == null:
		return Paths
	for File_Name: String in Folder.get_files():
		if File_Name.ends_with(".gd"):
			Paths.append(Directory + "/" + File_Name)
	for Sub: String in Folder.get_directories():
		Paths.append_array(Collect_Script_Paths(Directory + "/" + Sub))
	return Paths

# Scans the scripts folder for exported numeric or boolean properties that make good game rules,caching the list after the first call.
func Get_Game_Rule_Names() -> PackedStringArray:
	if Cached_Rule_Names.is_empty():
		for Script_Path: String in Collect_Script_Paths("res://Scripts"):
			if Rule_Scan_Exclusions.has(Script_Path):
				continue
			var Loaded_Script: Script = load(Script_Path)
			if Loaded_Script == null:
				continue
			for Property: Dictionary in Loaded_Script.get_script_property_list():
				# Only inspector visible properties are offered,so working variables cannot be set from a chat command.
				if (Property.get("usage",0) & PROPERTY_USAGE_EDITOR) == 0:
					continue
				var Property_Name: String = str(Property.get("name",""))
				var Type: int = Property.get("type",TYPE_NIL)
				if (Type == TYPE_INT || Type == TYPE_FLOAT || Type == TYPE_BOOL) && !Cached_Rule_Names.has(Property_Name):
					Cached_Rule_Names.append(Property_Name)
		Cached_Rule_Names.sort()
	return Cached_Rule_Names

# Inserts an emoji at the caret in the chat line without losing the rest of the text or exceeding the length limit.
func Insert_Emoji_Into(input: LineEdit,Emoji: String) -> void:
	if input == null || Emoji.is_empty():
		return
	var Caret: int = input.caret_column
	var Current: String = input.text
	input.text = (Current.left(Caret) + Emoji + Current.substr(Caret)).substr(0,Maximum_Chat_Length)
	input.caret_column = min(Caret + Emoji.length(),Maximum_Chat_Length)

# Server relays a thrown object to every other peer and then spawns it locally with the thrower's authority and motion.
@rpc("any_peer","call_local","reliable")
func Spawn_Throwable(Scene_Path: String,Position: Vector3,Basis_Value: Basis,Linear_Velocity: Vector3,Angular_Velocity: Vector3,Thrower_Identifier: int) -> void:
	if multiplayer.is_server() && multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
		if Sender_Identifier == 0:
			Sender_Identifier = 1
		# Every peer except the one that sent the request gets the relay,as the sender has already spawned its own copy.
		for Peer_Identifier: int in multiplayer.get_peers():
			if Peer_Identifier != Sender_Identifier:
				Spawn_Throwable.rpc_id(Peer_Identifier,Scene_Path,Position,Basis_Value,Linear_Velocity,Angular_Velocity,Thrower_Identifier)
	# TODO: The path arrives from a remote peer and is loaded as given;an allowlist of throwable scenes would stop a client requesting any resource.
	var Scene: PackedScene = load(Scene_Path)
	if Scene == null:
		return
	var Instance: RigidBody3D = Scene.instantiate()
	Instance.set_multiplayer_authority(Thrower_Identifier)
	var Current_Scene: Node = get_tree().current_scene
	if Current_Scene == null:
		return
	Current_Scene.add_child(Instance)
	Instance.global_transform = Transform3D(Basis_Value,Position)
	Instance.linear_velocity = Linear_Velocity
	Instance.angular_velocity = Angular_Velocity
	var Thrower_Node: Node = Current_Scene.get_node_or_null(str(Thrower_Identifier))
	if Thrower_Node:
		# The thrown object ignores its thrower so it never collides with the player who released it.
		Instance.add_collision_exception_with(Thrower_Node)

# Remote procedure call that grants or revokes admin commands on this peer and notifies the interface.
@rpc("any_peer","reliable")
func Set_Admin(Is_Admin: bool) -> void:
	self.Is_Admin = Is_Admin
	Admin_Changed.emit()

# The admin's request to begin the match;the server checks the caller before broadcasting the start.
@rpc("any_peer","call_local","reliable")
func Request_Start() -> void:
	if multiplayer.is_server() && multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var Sender_Identifier: int = multiplayer.get_remote_sender_identifier()
		if Admin_Peer == 0 || Sender_Identifier != Admin_Peer:
			return
		Start_Match.rpc()

# Starts the match on every peer:assigns teams,syncs the mode and changes to the stage or map scene when it is not already loaded.
@rpc("authority","call_local","reliable")
func Start_Match() -> void:
	Assign_Teams_For_Match()
	Sync_Game_Mode.rpc(Game_Mode)
	if Game_Mode == "STAGES":
		if Selected_Stage.is_empty():
			# A host that never picked a stage falls back to the first stage this player has unlocked.
			var Unlocked: Array[String] = []
			for Stage_Key: String in GameManager.Get_All_Stages():
				if GameManager.Is_Stage_Unlocked(Stage_Key):
					Unlocked.append(Stage_Key)
			if !Unlocked.is_empty():
				Selected_Stage = Unlocked[0]
		Sync_Selected_Stage.rpc(Selected_Stage)
		if get_tree().root.has_node("Stage"):
			return
		LoadingScreen.Load_Scene("res://Scenes/Stage.tscn")
		return
	if get_tree().root.has_node("Multiplayer Map"):
		return
	LoadingScreen.Load_Scene("res://Scenes/Multiplayer/Multiplayer Map.tscn")

# Gives every teamless player a team when the match begins,skipped entirely for Free For All.
func Assign_Teams_For_Match() -> void:
	if !multiplayer.is_server():
		return
	if Game_Mode == "FFA":
		return
	for Player_Identifier: int in Player_Names.keys():
		if !Player_Teams.has(Player_Identifier):
			Assign_Team(Player_Identifier)

# Remote procedure call that asks the damage number script to show a number at the hit position.
@rpc("any_peer","call_local","reliable")
func Spawn_Damage_Number(Target_Path: NodePath,Position: Vector3,Amount: int) -> void:
	Damage_Number.Spawn_At(get_tree(),Target_Path,Position,Amount)

# Admin command that begins a fresh round after one has ended,resetting the map and hiding the old results board.
func Command_Start_Round() -> void:
	if !multiplayer.is_server():
		return
	if !Round_Ended:
		Server_Chat.rpc("No round to start.")
		return
	Round_Ended = false
	Round_Time_Left = Round_Time
	Round_Time_Accumulator = 0.0
	var Map_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
	if Map_Node && Map_Node.has_method("Reset_Round"):
		Map_Node.rpc("Reset_Round")
	if Map_Node && Map_Node.has_method("Hide_Round_Results"):
		Map_Node.rpc("Hide_Round_Results")
	Server_Chat.rpc("=== NEW ROUND ===")
	Start_Round()

# Leave command:shuts the server down when the host quits,disconnects a single player otherwise,or just returns to the menu offline.
func Command_Leave(Sender_Identifier: int) -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		if multiplayer.is_server():
			# The host leaving ends the session for everyone rather than handing hosting to another peer.
			if Sender_Identifier == 1:
				Server_Chat.rpc("Host left. Server shutting down.")
				multiplayer.multiplayer_peer = null
				LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")
			else:
				var Leaving_Name: String = Player_Names.get(Sender_Identifier,"Player")
				Server_Chat.rpc("Server: %s left." % Leaving_Name)
				if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
					multiplayer.multiplayer_peer.disconnect_peer(Sender_Identifier)
					On_Player_Disconnected(Sender_Identifier)
		else:
			multiplayer.multiplayer_peer = null
			LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")
	else:
		LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")
