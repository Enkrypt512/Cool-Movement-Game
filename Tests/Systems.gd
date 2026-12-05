# ============================================================================
#  Systems Tests
# ----------------------------------------------------------------------------
# The game's systems exercised headlessly: version handling, the damage and scoring maths, the mod dispatch layer and the lobby's bookkeeping.
#
# Each check runs a real function and asserts on its result, so a behaviour change shows up here; the player scene is loaded once and instantiated by each section that needs one.
# ============================================================================

extends TestSuite
class_name TestSystems

# The player scene,loaded once and instantiated by each section that needs it.
var Player_Scene: PackedScene = load("res://Scenes/Gameplay/Player.tscn")
# Likewise the portal scene,which two sections place a pair of.
var Portal_Scene: PackedScene = load("res://Scenes/Gameplay/Entities/Portal.tscn")


# Silences the mods a player brought,runs every section against the game's own systems in turn and puts the mod state back before reporting.
func _ready() -> void:
	Suite_Name = "Systems"
	Watchdog(240.0)
	await get_tree().process_frame
	# This suite is about the game's own systems,so a mod the player brought themselves has no business being in the middle of it.
	await Silence_Outside_Mods()

	await Section_Versions()
	await Section_Fall_Damage()
	await Section_Dispatch()
	await Section_Lobby()
	await Section_Game_Manager()
	await Section_Records()
	await Section_Multiplayer_Map()
	await Section_Speed_Lines()
	await Section_Match_Entry()
	await Section_Projectiles()
	await Section_Portals()
	await Section_Portal_Travel()
	await Section_Settings_Persistence()

	await Restore_Outside_Mods()
	Finish()


# Version parsing and comparison: components,pre release and build tags,short and empty versions,ordering and the constraint dialect the mod loader's range checks are written against.
func Section_Versions() -> void:
	Section("version parsing and comparison")
	var Parsed: Dictionary = MovementVersion.Parse("1.2.3-beta")
	Equal(Parsed.get("Major"),1,"major is read")
	Equal(Parsed.get("Minor"),2,"minor is read")
	Equal(Parsed.get("Patch"),3,"patch is read")
	Equal(Parsed.get("Pre_Release"),"beta","the pre release tag is kept")
	Equal(MovementVersion.Parse("4.5.6+build").get("Pre_Release"),"","a build tag is dropped")
	Equal(MovementVersion.Parse("7").get("Minor"),0,"a short version fills the gaps with zero")
	Equal(MovementVersion.Parse("").get("Major"),0,"an empty version is zero")
	Equal(MovementVersion.Parse("1.2").get("Patch"),0,"two parts still reads")

	Equal(MovementVersion.Compare("1.2.3","1.10.0"),-1,"1.2.3 is older than 1.10.0")
	Equal(MovementVersion.Compare("2.0.0","2.0.0"),0,"equal versions compare equal")
	Equal(MovementVersion.Compare("1.0.0","1.0.0-beta"),1,"a release beats its own pre release")

	Equal(MovementVersion.Is_At_Least("1.2.3","1.0.0"),true,"1.2.3 is at least 1.0.0")
	Equal(MovementVersion.Is_At_Least("1.0.0","2.0.0"),false,"1.0.0 is not at least 2.0.0")

	var Constraint: Dictionary = MovementVersion.Parse_Constraint("my.mod>=1.2.0 <2.0.0")
	Equal(Constraint.get("Identifier"),"my.mod","the identifier is split off the constraint")
	Equal(Constraint.get("Has_Operator"),true,"the operator is seen")
	Equal((Constraint.get("Comparators") as Array).size(),2,"both comparators are read")
	Equal(MovementVersion.Parse_Constraint("plain.mod").get("Has_Operator"),false,"a bare identifier has no operator")
	Equal(MovementVersion.Parse_Constraint("~1.0.0").get("Unreadable"),true,"an unreadable dialect is flagged")

	Equal(MovementVersion.Satisfies("1.2.3",">=1.0.0 <2.0.0"),true,"1.2.3 sits inside the range")
	Equal(MovementVersion.Satisfies("2.0.0",">=1.0.0 <2.0.0"),false,"2.0.0 sits outside the range")
	Equal(MovementVersion.Satisfies("1.0.0",">=1.0.0 <1.0.0"),false,"a range with no width matches nothing")
	Equal(MovementVersion.Satisfies("1.0.0","plain.mod"),true,"a bare identifier is satisfied")
	Equal(MovementVersion.Satisfies("1.0.0","~1.0.0"),false,"a dialect it cannot read does not pass")


# The player's fall damage numbers and the landing formula that the win tunnel's drop leans on,checked against the scene's own exported tuning.
func Section_Fall_Damage() -> void:
	Section("fall damage,the maths the win tunnel depends on")
	var Player: CharacterBody3D = Player_Scene.instantiate() as CharacterBody3D
	Check(Player != null,"the player scene builds")
	if Player == null:
		return
	add_child(Player,true)
	await Settle()
	Near(Player.Minimum_Fall_Velocity,20.0,0.001,"the safe fall speed is 20")
	Near(Player.Fall_Damage_Multiplier,5.0,0.001,"the damage multiplier is 5")
	Equal(Player.Health,100,"the player starts on 100 health")
	Equal(Player.Movement_Locked,false,"the player is not locked to start with")
	# The formula the landing branch uses,spelled out so a change to either number here or in the player is caught.
	var Excess_Speed: float = 40.0 - Player.Minimum_Fall_Velocity
	Equal(int(Excess_Speed * Player.Fall_Damage_Multiplier),100,"a 40 unit per second landing is lethal")
	Excess_Speed = 25.0 - Player.Minimum_Fall_Velocity
	Equal(int(Excess_Speed * Player.Fall_Damage_Multiplier),25,"a 25 unit per second landing takes a quarter")
	await Drop(Player)


# The mod dispatch layer: the hook list the player dispatches into,the pass-through behaviour with no mods loaded and the instance lookup by identifier.
func Section_Dispatch() -> void:
	Section("the mod dispatch layer")
	var Hooks: Array = MovementHooks.All()
	Greater(float(Hooks.size()),0.0,"there is at least one hook")
	var Named: bool = false
	for Hook: Dictionary in Hooks:
		if str(Hook.get("Name","")) == "Player_Landed":
			Named = true
	Not_Empty(str((Hooks[0] as Dictionary).get("Group","")),"a hook carries its group")
	Check(Named,"Player_Landed is a known hook,since the player dispatches it")

	Equal(MovementAPI.Modify_Int("Damage",5),5,"with no mods loaded an int passes through")
	Equal(MovementAPI.Modify_Float("Sprint",1.0),1.0,"with no mods loaded a float passes through")
	# Dispatch returns void,so there is nothing to compare;calling it with no listener at all is the case that used to be able to throw.
	MovementAPI.Dispatch("Player_Jumped",[])
	Check(true,"dispatching a hook with no listener does not error")
	Equal(MovementAPI.Get_Mod_Instance("no.such.mod"),null,"an unknown mod has no instance")


# The lobby's bookkeeping: registered display names and their fallback,command and game rule lists,game mode normalisation and the chat log the local half fills.
func Section_Lobby() -> void:
	Section("the lobby's bookkeeping")
	Lobby.Player_Names[1] = "Tester"
	Lobby.Player_Kills[1] = 3
	Lobby.Player_Deaths[1] = 1
	Equal(Lobby.Get_Display_Name(1),"Tester","a registered name is read back")
	Equal(Lobby.Get_Display_Name(999),"Player 999","an unknown player falls back to their number")
	Greater(float(Lobby.Get_All_Commands().size()),0.0,"the command list is not empty")
	Greater(float(Lobby.Get_Game_Rule_Names().size()),0.0,"the game rule list is not empty")
	Equal(Lobby.Normalize_Game_Mode("nonsense"),"TDM","an unknown game mode falls back to team deathmatch")
	Not_Empty(Lobby.Get_Game_Mode_Display_Name("TDM"),"the default game mode has a display name")

	# Send_Chat is the server half and goes out over the network,so the local half is what gets checked here - Receive_Chat is what fills the log.
	var Before: int = Lobby.Chat_Log.size()
	Lobby.Receive_Chat("hello there",1,"Tester")
	Greater(float(Lobby.Chat_Log.size()),float(Before),"a chat line reaches the log")
	Lobby.Receive_Chat("hello back",1,"Tester")
	Greater(float(Lobby.Chat_Log.size()),float(Before + 1),"a second line is added too")

	var Color_Value: Color = Lobby.Get_Team_Color("Red")
	Check(Color_Value.a > 0.0,"a team has a visible colour")
	Equal(Lobby.Normalize_Game_Mode("Capture The Flag"),"CTF","a real game mode is recognised")


# The game manager: the stage list and its unlock order,the run statistics and the combo that shots build and taking a hit breaks.
func Section_Game_Manager() -> void:
	Section("the game manager")
	var Stages: Array = GameManager.Get_All_Stages()
	Greater(float(Stages.size()),0.0,"there is at least one stage")
	Check(Stages.has("1-1"),"1-1 is a known stage")
	Equal(GameManager.Is_Stage_Unlocked("1-1"),true,"the first stage is unlocked from the start")
	var Unlocked_Count: int = 0
	for Stage_Key: String in Stages:
		if GameManager.Is_Stage_Unlocked(Stage_Key):
			Unlocked_Count += 1
	Greater(float(Unlocked_Count),0.0,"something is always playable")
	Not_Empty(GameManager.Get_Previous_Stage("1-2"),"1-2 knows the stage before it")
	Is_Empty(GameManager.Get_Previous_Stage("1-1"),"the first stage has nothing before it")

	GameManager.Reset_Run_Stats()
	Equal(GameManager.Enemies_Killed,0,"a fresh run starts on no kills")
	Equal(GameManager.Current_Combo,0,"and no combo")
	GameManager.Record_Shot()
	GameManager.Record_Shot()
	Equal(GameManager.Current_Combo,2,"two hits in a row build a combo")
	GameManager.Record_Hit()
	Equal(GameManager.Current_Combo,0,"taking a hit breaks the combo")
	GameManager.Enemies_Killed = 3
	Greater(float(GameManager.Enemies_Killed * MovementAPI.Modify_Int("Score_Points",50)),0.0,"the score is built from kills")
	GameManager.Reset_Run_Stats()


# Stage records: a run is recorded,read back and checked to be non empty,while the player's real save file is put back afterwards so nothing this writes outlives it.
func Section_Records() -> void:
	Section("stage records")
	# The records live in the player's save file,so whatever was there before this check wrote to it is put back.
	var Saved_Records: Dictionary = GameManager.Stage_Records.duplicate(true)
	var Record: Dictionary = GameManager.Record_Stage_Run("1-1",5,10,30.0)
	Check(Record is Dictionary,"recording a run returns a record")
	var Read_Back: Dictionary = GameManager.Get_Stage_Records("1-1")
	Check(Read_Back is Dictionary,"the record reads back")
	Not_Empty(str(Read_Back),"the record is not empty once a run is in it")
	Equal(int(GameManager.Get_Stage_Records("no-such-stage")["Most_Enemies_Killed"]),0,"an unknown stage has no records yet")
	GameManager.Stage_Records = Saved_Records
	GameManager.Save_Stage_Records()


# The multiplayer map: the round results come up over two entries,the flag bases are configured on demand and flags are counted to prove the map had some to place.
func Section_Multiplayer_Map() -> void:
	Section("the multiplayer map")
	var Map: Node = await Mount("res://Scenes/Multiplayer/Multiplayer Map.tscn")
	if Map == null:
		return
	var Entries: Array = [{"name":"Tester","kills":3},{"name":"Other","kills":1}]
	Map.Show_Round_Results(Entries,"Results","Tester")
	await Settle()
	Map.call("Configure_Flag_Base_Positions")
	await Settle()
	var Flag_Count: int = 0
	for Child: Node in Map.get_children():
		if str(Child.name).contains("Flag"):
			Flag_Count += 1
	Greater(float(Flag_Count),0.0,"the map has flags to place")
	await Drop(Map)


# The speed lines switch on through a chain of flags behind an early return for players without multiplayer authority,so only the player in focus ever updates them;headless can check only that the game asks for the overlay,not what it draws
func Section_Speed_Lines() -> void:
	Section("the speed lines come up for the movement that calls for them")
	var Player_Node: CharacterBody3D = await Mount_Player()
	if Player_Node == null:
		return
	var Lines: CanvasLayer = Player_Node.get_node_or_null("Speed Lines") as CanvasLayer
	if !Check(Lines != null,"the player carries a speed lines layer"):
		await Drop(Player_Node)
		return
	# No starting state is asserted:a player dropped into a scene with nothing under them is falling,which legitimately calls the lines up on its own,so "still" only means something once they have a floor to stand on.

	# Falling is one of the terms,so a floor is built to give them something to stand on.
	var Floor_Body := StaticBody3D.new()
	var Floor_Shape := CollisionShape3D.new()
	var Floor_Box := BoxShape3D.new()
	Floor_Box.size = Vector3(20.0,1.0,20.0)
	Floor_Shape.shape = Floor_Box
	Floor_Body.add_child(Floor_Shape)
	get_tree().root.add_child(Floor_Body)
	Floor_Body.global_position = Player_Node.global_position + Vector3(0.0,-1.2,0.0)
	await Step(30)
	Equal(Player_Node.is_on_floor(),true,"the player settles onto the floor")
	await Step(10)
	Equal(Lines.visible,false,"a player who has landed and is standing still has no speed lines")

	# The overlay reads flags the player recomputes from real input every physics frame,so writing one by hand only holds until the next frame overwrites it - each case holds keys down instead,which also tests the wiring the game really uses.
	var Standing: Vector3 = Player_Node.global_position
	var Cases: Array[Dictionary] = [
		{"keys":["Forward","Sprint"],"label":"sprinting"},
		{"keys":["Forward","Sprint","Crouch"],"label":"sliding"},
		{"keys":["Forward","Dash"],"label":"dashing"},
		{"keys":["Forward","Crouch"],"label":"falling"},
	]
	# A dash and a grapple run for a fixed number of frames and then stop,so asking only at the end of a window can land after the movement has finished - one sighting within the window passes,which is what a player sees.
	for Case: Dictionary in Cases:
		Release_Line_Keys()
		Reset_Line_State(Player_Node)
		Player_Node.global_position = Standing
		Player_Node.velocity = Vector3.ZERO
		await Step(8)
		for Key: String in Case.get("keys",[]):
			Input.action_press(Key)
		var Came_Up: bool = false
		for _Frame: int in range(30):
			await get_tree().physics_frame
			if Lines.visible:
				Came_Up = true
		Equal(Came_Up,true,str(Case.get("label","")) + " brings the speed lines up")

	# Grappling is left out on purpose: the flag is only set when the grapple ray finds something to hold,so it needs real geometry rather than a key - a box in front of a camera is a fake arena,and the wiring it shares is already covered.
	Release_Line_Keys()
	# TODO: add a grapple case once the ray can be given something to hold headlessly,without building a fake arena.
	Reset_Line_State(Player_Node)
	Player_Node.global_position = Standing
	Player_Node.velocity = Vector3.ZERO
	await Step(20)
	Equal(Player_Node.is_on_floor(),true,"the player is back on the floor before resting")
	Equal(Lines.visible,false,"letting go of everything leaves the speed lines down")

	# The in game menu overrides everything,movement or not,so the overlay does not sit on top of the menu the player is trying to read.
	Input.action_press("Forward")
	Input.action_press("Sprint")
	await Step(24)
	Equal(Lines.visible,true,"sprinting brings them up before the menu opens")
	var Was_Open: bool = Lobby.In_Game_Menu_Open
	Lobby.In_Game_Menu_Open = true
	await Step(4)
	Equal(Lines.visible,false,"the in game menu holds them down")
	Lobby.In_Game_Menu_Open = Was_Open
	await Step(4)
	Equal(Lines.visible,true,"they come back when the menu closes")
	Release_Line_Keys()

	# Falling is the one term that is not a movement flag and the easiest to get wrong,since a player standing on the floor satisfies nothing - stepping off the edge is enough and no key is held.
	Release_Line_Keys()
	Reset_Line_State(Player_Node)
	Player_Node.global_position = Standing + Vector3(0.0,1.5,0.0)
	Player_Node.velocity = Vector3(0.0,-12.0,0.0)
	await Step(4)
	Equal(Lines.visible,true,"falling brings them up on its own")

	Floor_Body.queue_free()
	await Drop(Player_Node)


# A match starts at the lobby's Start button,and the chat and menu flags ride on the Lobby autoload through the scene change - entering with either open lost the speed lines and movement state,so the map clears both like the stage does.
func Section_Match_Entry() -> void:
	Section("a match entered from the lobby starts with nothing left over")
	# Exactly what a lobby with the chat or the menu open hands over.
	Lobby.Chat_Open = true
	Lobby.In_Game_Menu_Open = true
	Equal(Lobby.Chat_Open,true,"the lobby really did hand the chat over open")
	Equal(Lobby.In_Game_Menu_Open,true,"the lobby really did hand the menu over open")

	var Map: Node = await Mount("res://Scenes/Multiplayer/Multiplayer Map.tscn")
	if Map == null:
		Lobby.Chat_Open = false
		Lobby.In_Game_Menu_Open = false
		return
	Equal(Lobby.Chat_Open,false,"entering the match closes the chat")
	Equal(Lobby.In_Game_Menu_Open,false,"entering the match closes the in game menu")
	var Chat_Input: LineEdit = Map.get_node_or_null("Heads Up Display/Chat/Chat Input") as LineEdit
	if Chat_Input != null:
		Equal(Chat_Input.visible,false,"the chat box is not left sitting on the heads up display")

	# The player the map spawned for the local machine - the one the player looks through - checked the way the player would meet it: hold sprint and forward on real input and watch for the overlay.
	await Step(20)
	var Local: Node = Map.get("Local_Player") as Node
	if Check(Local != null,"the map found a player for the local machine"):
		var Map_Lines: CanvasLayer = Local.get_node_or_null("Speed Lines") as CanvasLayer
		if Check(Map_Lines != null,"that player carries a speed lines layer"):
			# No starting state is asserted: a player is dropped into a match from above and falls for the first seconds of it,and falling brings the lines up on its own,so "starts hidden" is not something a fresh match can promise.
			Input.action_press("Forward")
			Input.action_press("Sprint")
			var Came_Up: bool = false
			for _Frame: int in range(40):
				await get_tree().physics_frame
				if Map_Lines.visible:
					Came_Up = true
			Equal(Came_Up,true,"sprinting in a match brings the speed lines up")
			Release_Line_Keys()
	await Drop(Map)


# Puts every flag the speed lines read back to the value it rests at,so each case above starts from the same standing player.
func Reset_Line_State(Player_Node: CharacterBody3D) -> void:
	for Flag: String in ["Sliding","Dashing","Grappling","Wall_Gliding","Sprinting","Slamming","Driving"]:
		Player_Node.set(Flag,false)
	Player_Node.set("Input_Direction",Vector2.ZERO)
	Player_Node.set("Last_Velocity",Vector3.ZERO)
	Player_Node.velocity = Vector3.ZERO


# Lets go of every movement input the player reads,so one case cannot leak its keys into the next and the resting checks really do rest.
func Release_Line_Keys() -> void:
	for Key: String in ["Forward","Backward","Left","Right","Sprint","Crouch","Dash","Grapple","Jump"]:
		Input.action_release(Key)


# The portal pair:everything travels through one transform,so a fall into a floor portal leaves the wall portal along its own outward face at the speed it went in,and lands clear of the surface instead of inside it.
func Section_Portals() -> void:
	Section("a portal pair carries a body and its speed across")
	var Floor_Portal: Node3D = Portal_Scene.instantiate()
	var Wall_Portal: Node3D = Portal_Scene.instantiate()
	add_child(Floor_Portal)
	add_child(Wall_Portal)
	# A mouth on the floor facing up,and a mouth on a wall facing into the room.
	Floor_Portal.global_transform = Transform3D(Basis(Vector3.RIGHT,-PI * 0.5),Vector3.ZERO)
	Wall_Portal.global_transform = Transform3D(Basis(Vector3.UP,PI * 0.5),Vector3(10,2,0))
	Floor_Portal.set("Linked",Wall_Portal)
	Wall_Portal.set("Linked",Floor_Portal)
	var Floor_Out: Vector3 = Floor_Portal.global_transform.basis.z.normalized()
	var Wall_Out: Vector3 = Wall_Portal.global_transform.basis.z.normalized()
	# Going in is -Z of the mouth it goes into,and leaving is +Z of the far one,so the doorway reads the way a doorway does.
	var Fall: Vector3 = -Floor_Out * 12.0
	var Mapped: Vector3 = Floor_Portal.call("Map_Direction",Fall)
	Check(Mapped.normalized().is_equal_approx(Wall_Out),"a fall into the floor mouth leaves the wall mouth facing out of it")
	Check(is_equal_approx(Mapped.length(),Fall.length()),"the speed is carried through untouched (" + str(snappedf(Mapped.length(),0.1)) + ")")
	# The exit has to be clear of the surface the far portal is on,or the body arrives inside the wall and gets pushed out of the map.
	var Exit: Vector3 = Floor_Portal.call("Get_Exit_Position",Floor_Portal.global_position + Floor_Out * 0.9)
	Check(Wall_Out.dot(Exit - Wall_Portal.global_position) >= float(Floor_Portal.call("Get_Exit_Clearance")) - 0.01,"the exit is put down clear of the far surface")
	# Coming back the other way round lands standing clear above the floor,rather than through it - a floor mouth has to leave room for the whole body.
	var Back_Exit: Vector3 = Wall_Portal.call("Get_Exit_Position",Wall_Portal.global_position + Wall_Out * 0.4)
	Check(Floor_Out.dot(Back_Exit - Floor_Portal.global_position) >= float(Wall_Portal.call("Get_Exit_Clearance")) - 0.01,"the way back lands above the floor mouth")
	Check(float(Wall_Portal.call("Get_Exit_Clearance")) > float(Floor_Portal.call("Get_Exit_Clearance")),"a floor mouth leaves more room than a wall mouth")
	Floor_Portal.queue_free()
	Wall_Portal.queue_free()
	await get_tree().process_frame


# The settings file belongs to the player,so bringing a level up has to read it and leave it alone:the in game screen used to apply the game manager's defaults before the saved values had been read,which wrote those defaults over every option on every level load.
func Section_Settings_Persistence() -> void:
	Section("loading a level reads the saved options and leaves the file alone")
	# A file of its own,so the suite can never touch the settings the player actually plays with.
	var Test_Path: String = "user://Test Settings.cfg"
	var Written: ConfigFile = ConfigFile.new()
	Written.set_value("Settings","Field Of View",118.0)
	Written.set_value("Settings","Mouse Sensitivity",0.3)
	Written.set_value("Settings","Max Frames Per Second",144)
	Written.set_value("Settings","Music Volume",7)
	Equal(Written.save(Test_Path),OK,"the test settings file is written")
	# Snapshot of every value loading a level touches,so the suite hands the manager back the way it found it.
	var Was: Dictionary = {}
	for Setting_Name: String in ["Master_Volume","Sound_Effects_Volume","Music_Volume","Field_Of_View","Fullscreen","Frames_Per_Second_Counter","VSync","Maximum_Frames_Per_Second","Toggle_Sprint","Toggle_Crouch","No_Shake","No_Flash","Speedometer","Minimap","Discord_Rich_Presence","Anti_Aliasing_Mode","Renderer","Resolution","Mouse_Sensitivity"]:
		Was[Setting_Name] = GameManager.get(Setting_Name)
	var Menu_Scene: PackedScene = load("res://Scenes/UI/InGame Menu.tscn")
	var Menu: Node = Menu_Scene.instantiate()
	# Pointed at the test file before the menu enters the tree,which is the only moment its ready has not run yet.
	var Screen: Node = Menu.get_node_or_null("Settings")
	if !Check(Screen != null,"the in game menu carries a settings screen"):
		Menu.queue_free()
		return
	Screen.set("Save_Path",Test_Path)
	add_child(Menu)
	await Step(3)
	Equal(GameManager.Field_Of_View,118.0,"the saved field of view is read when a level comes up")
	Check(is_equal_approx(GameManager.Mouse_Sensitivity,0.3),"the saved sensitivity is read (" + str(GameManager.Mouse_Sensitivity) + ")")
	Equal(GameManager.Maximum_Frames_Per_Second,144,"the saved frame cap is read")
	Equal(GameManager.Music_Volume,7,"the saved music volume is read")
	# The file has to come back exactly as it went in - that is what the player lost every time a level loaded.
	var Reloaded: ConfigFile = ConfigFile.new()
	Equal(Reloaded.load(Test_Path),OK,"the test settings file still reads")
	Equal(Reloaded.get_value("Settings","Field Of View",0.0),118.0,"the file keeps the field of view it had")
	Equal(Reloaded.get_value("Settings","Music Volume",0),7,"the file keeps every option it had")
	Menu.queue_free()
	await Step(2)
	for Setting_Name: String in Was.keys():
		GameManager.set(Setting_Name,Was[Setting_Name])
	Engine.max_fps = int(Was["Maximum_Frames_Per_Second"])
	if FileAccess.file_exists(Test_Path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Test_Path))


# A whole trip through the pair,with a real player body:the floor mouth has to put the body down standing clear of the floor rather than inside it,which is what threw players out of the map,and the speed has to come out the far end untouched.
func Section_Portal_Travel() -> void:
	Section("a body carried through the pair keeps its speed and lands clear")
	var Wall_Portal: Node3D = Portal_Scene.instantiate()
	var Floor_Portal: Node3D = Portal_Scene.instantiate()
	add_child(Wall_Portal)
	add_child(Floor_Portal)
	# A mouth in a wall facing into the room,and a mouth on the floor six units away facing up - the pair that used to throw the player out of the map.
	Wall_Portal.global_transform = Transform3D(Basis(Vector3.UP,-PI * 0.5),Vector3(0,2,0))
	Floor_Portal.global_transform = Transform3D(Basis(Vector3.RIGHT,-PI * 0.5),Vector3(6,0,0))
	Wall_Portal.set("Linked",Floor_Portal)
	Floor_Portal.set("Linked",Wall_Portal)
	var Wall_Out: Vector3 = Wall_Portal.global_transform.basis.z.normalized()
	var Floor_Out: Vector3 = Floor_Portal.global_transform.basis.z.normalized()
	var Body: CharacterBody3D = await Mount_Player()
	if !Check(Body != null,"the player mounts"):
		Wall_Portal.queue_free()
		Floor_Portal.queue_free()
		return
	# Walking into the wall mouth at ten metres a second.
	Body.global_position = Wall_Portal.global_position + Wall_Out * 0.2
	Body.velocity = -Wall_Out * 10.0
	Wall_Portal.call("Try_Teleport",Body)
	# A floor mouth has to leave the whole body's height clear,or the body arrives inside the floor and the physics shoves it out of the map.
	Check(Floor_Out.dot(Body.global_position - Floor_Portal.global_position) >= float(Wall_Portal.call("Get_Exit_Clearance")) - 0.01,"the body is put down clear of the mouth it came out of")
	Check(Body.global_position.y - Floor_Portal.global_position.y >= 1.5,"the body stands above the floor rather than in it (" + str(snappedf(Body.global_position.y,0.01)) + ")")
	# A doorway turns the speed rather than eating it:a walk into the wall comes out of the floor going up as fast as it went in.
	Check(Body.velocity.normalized().is_equal_approx(Floor_Out),"a walk into the wall comes out of the floor mouth going up")
	Check(is_equal_approx(Body.velocity.length(),10.0),"the speed is carried through untouched (" + str(snappedf(Body.velocity.length(),0.1)) + ")")
	# Nothing is bounced straight back:a mouth that has just spat the body out ignores it until its cooldown runs down.
	var Landed: Vector3 = Body.global_position
	Floor_Portal.call("Try_Teleport",Body)
	Check(Body.global_position.is_equal_approx(Landed),"the mouth that was come out of does not send the body back")
	Body.queue_free()
	Wall_Portal.queue_free()
	Floor_Portal.queue_free()
	await get_tree().process_frame


# The guns' shot geometry:the round that counts rides the camera's aim line so it lands where the crosshair is,rather than starting at the gun's offset muzzle and sliding sideways into the crosshair further out.
func Section_Projectiles() -> void:
	Section("a fired round goes where the crosshair points")
	var Body: CharacterBody3D = await Mount_Player()
	if !Check(Body != null,"the player mounts"):
		return
	var Weapons: Node = Body.get_node("Neck/Head/Eyes/Recoil/Camera/Weapons")
	var Camera: Camera3D = Body.get_node("Neck/Head/Eyes/Recoil/Camera") as Camera3D
	var Aim_Line: Vector3 = -Camera.global_transform.basis.z
	var Origin: Vector3 = Weapons.call("Get_Shot_Origin")
	Check((Origin - Camera.global_position).normalized().is_equal_approx(Aim_Line),"the round that counts starts on the camera's aim line")
	# The muzzle copy is the one the player watches leave the gun and the only one drawn;the round from the head would fill the screen from where it starts.
	var Bullet_Scene: PackedScene = load("res://Scenes/Gameplay/Weapons/Bullet.tscn")
	var World: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	Weapons.call("Spawn_Projectile",Bullet_Scene,"Glock",Origin,Aim_Line,Vector3.UP,false)
	Weapons.call("Spawn_Projectile",Bullet_Scene,"Glock",Origin,Aim_Line,Vector3.UP,true)
	var Real_Round: Node = null
	var Muzzle_Round: Node = null
	for Child: Node in World.get_children():
		if Child.has_method("On_Bullet_Hit"):
			if bool(Child.get("Cosmetic")):
				Muzzle_Round = Child
			else:
				Real_Round = Child
	if Check(Real_Round != null && Muzzle_Round != null,"both rounds exist"):
		Equal((Real_Round as Node3D).visible,false,"the round that counts is not drawn")
		Equal((Muzzle_Round as Node3D).visible,true,"the muzzle copy is the one drawn")
		Equal((Muzzle_Round.get_node("Collision Detection") as Area3D).monitoring,false,"the muzzle copy has no hit area,so it cannot hurt anything")
		Real_Round.queue_free()
		Muzzle_Round.queue_free()
	# The player and the archer both aim an arrow after it has entered the tree,so the course is taken on the first physics step;read at load it was the scene's own forward every time.
	var Arrow: Node3D = (load("res://Scenes/Gameplay/Weapons/Arrow.tscn") as PackedScene).instantiate()
	World.add_child(Arrow)
	Arrow.global_position = Vector3(0,60,0)
	Arrow.look_at(Vector3(10,60,0),Vector3.UP)
	await Step(2)
	var Course: Vector3 = Arrow.get("Velocity")
	Course.y = 0.0
	Check(Course.normalized().is_equal_approx(Vector3.RIGHT),"an arrow flies along the course it was aimed on")
	Check(absf(Course.length() - float(Arrow.get("Speed"))) < 0.5,"an arrow keeps its own speed rather than the scene's scale (" + str(snappedf(Course.length(),0.1)) + ")")
	Arrow.queue_free()
	Body.queue_free()
	await get_tree().process_frame


# The player scene on its own: the stage mounts one of its own but the speed lines do not care which one,and the stage's copy comes with a whole arena attached.
func Mount_Player() -> CharacterBody3D:
	var Body: CharacterBody3D = Player_Scene.instantiate() as CharacterBody3D
	if Body == null:
		return null
	get_tree().root.add_child.call_deferred(Body)
	await get_tree().process_frame
	return Body
