# ============================================================================
#  Server
# ----------------------------------------------------------------------------
# The dedicated server: parses the command line and its command file, opens the ENet server, advertises it in the lobby browser and prints the startup banner.
#
# Commands are polled from the file named by Command_File_Path, which is how a headless host changes the map and game mode without a console.
# ============================================================================

extends Node
class_name Server

@export var Port: int = 8789
@export var Server_Name: String = "Server"
@export var Command_File_Path: String = "server_command.txt"
var Poll_Accumulator: float = 0.0

# Boots the dedicated server: parses the command line options,opens the ENet server,advertises it in the lobby browser and prints the startup banner
func _ready() -> void:
	# User arguments are merged with the engine arguments so the flags work with or without the -- separator
	var Arguments: PackedStringArray = OS.get_cmdline_user_args()
	for Argument: String in OS.get_cmdline_args():
		if !Arguments.has(Argument):
			Arguments.append(Argument)
	# The help path prints usage and quits before any socket is opened
	if Arguments.has("-h") || Arguments.has("--help"):
		print("Cool Movement Game Dedicated Server")
		print("Usage: godot --server [options]")
		print("Options:")
		print("  --port <port>          Port to listen on (default: 8789)")
		print("  --password <pass>      Server password")
		print("  --name <name>          Server name")
		print("  --max-players <num>    Max players (2-32)")
		print("  -h,--help             Displays this help message")
		get_tree().quit()
		return
	# Options are consumed in pairs and the index skips each value after its flag
	var Index: int = 0
	while Index < Arguments.size():
		var Argument: String = Arguments[Index]
		if Argument == "--port" && Index + 1 < Arguments.size():
			var New_Port: int = Arguments[Index + 1].to_int()
			if New_Port >= 1 && New_Port <= 65535:
				Port = New_Port
			Index += 1
		elif Argument == "--password" && Index + 1 < Arguments.size():
			Lobby.Server_Password = Arguments[Index + 1]
			Index += 1
		elif Argument == "--name" && Index + 1 < Arguments.size():
			Server_Name = Arguments[Index + 1]
			Index += 1
		elif Argument == "--max-players" && Index + 1 < Arguments.size():
			var Maximum_Players: int = Arguments[Index + 1].to_int()
			if Maximum_Players >= 2 && Maximum_Players <= 32:
				Lobby.Maximum_Players = Maximum_Players
			else:
				print("--max-players must be between 2 and 32; keeping ",Lobby.Maximum_Players)
			Index += 1
		Index += 1
	Lobby.Set_Player_Name(Server_Name)
	Lobby.Dedicated_Server = true
	# The socket opens one slot above the advertised player cap
	var Peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: Error = Peer.create_server(Port,Lobby.Maximum_Players + 1)
	if error != OK:
		print("[%s] [Server thread/ERROR]: Dedicated server failed to start: %s" % [Time.get_time_string_from_system(),error_string(error)])
		get_tree().quit()
		return
	Peer.get_host().compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.set_multiplayer_peer(Peer)
	Lobby.Start_Advertising()
	# Lets movement API consumers such as server tooling react to the socket coming up
	MovementAPI.Dispatch("Server_Started",[Port])
	Lobby.Set_Name.rpc(1,Lobby.Player_Name)
	# One timestamp for the whole banner keeps the startup lines grouped
	var Time_String: String = Time.get_time_string_from_system()
	print("[%s] [Server thread/INFO]: Starting dedicated server on port %d..." % [Time_String,Port])
	print("[%s] [Server thread/INFO]: Server name: %s" % [Time_String,Server_Name])
	print("[%s] [Server thread/INFO]: Max players: %d" % [Time_String,Lobby.Maximum_Players])
	print("[%s] [Server thread/INFO]: Password protected: %s" % [Time_String,"yes" if !Lobby.Server_Password.is_empty() else "no"])
	print("[%s] [Server thread/INFO]: Server console ready. Type /help for commands." % [Time_String])

# Polls the command file a few times a second: drains it into Lobby commands,clears it so each line runs once and broadcasts plain lines as server chat
func _process(delta: float) -> void:
	Poll_Accumulator += delta
	# Polling five times a second keeps the file check off the frame budget without noticeable console lag
	if Poll_Accumulator < 0.2:
		return
	Poll_Accumulator = 0.0
	if !FileAccess.file_exists(Command_File_Path):
		return
	var File: FileAccess = FileAccess.open(Command_File_Path,FileAccess.READ)
	if File == null:
		return
	var Content: String = File.get_as_text()
	File.close()
	# TODO: truncating the file after reading can swallow a line that lands between the two file operations;write to a temporary file and rename instead
	var WriteFile: FileAccess = FileAccess.open(Command_File_Path,FileAccess.WRITE)
	if WriteFile != null:
		WriteFile.store_string("")
		WriteFile.close()
	var Lines: PackedStringArray = Content.split("\n")
	for Line: String in Lines:
		var Trimmed: String = Line.strip_edges()
		if Trimmed.is_empty():
			continue
		var Time_String: String = Time.get_time_string_from_system()
		var Lower: String = Trimmed.to_lower()
		# Team chat needs a team context the console does not have,so it is refused with a warning
		if Lower == "/teamchat" || Lower.begins_with("/teamchat ") || Lower == "/teamsg" || Lower.begins_with("/teamsg "):
			print("[%s] [Server thread/WARN]: Team chat is not supported on the dedicated server console." % Time_String)
			continue
		if Trimmed.begins_with("/"):
			print("[%s] [Server thread/COMMAND]: Executing: %s" % [Time_String,Trimmed])
			# Commands execute with the server's own authority,identifier 1
			Lobby.Handle_Command(1,Trimmed)
		else:
			print("[%s] [Server]: %s" % [Time_String,Trimmed])
			# Plain lines are broadcast to every connected player as server chat
			Lobby.Server_Chat.rpc(Trimmed)
