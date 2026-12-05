# ============================================================================
#  Die
# ----------------------------------------------------------------------------
# The end of run death screen: watches the local player's Health, shows the finished run's records and rank and offers a retry or a way out.
#
# It is opened by the player when Health reaches zero and hands back to the in-game menu and the run statistics the Game Manager kept.
# ============================================================================

extends Control
class_name Die

@onready var Died: Control = $"."
@onready var Menu: Control = $"../InGame Menu"
@onready var Return_To_Menu: Button = $"Return To Menu"
@onready var Quit: Button = $Quit
@onready var InGame_Menu: Control = $"../InGame Menu"
@onready var Retry: Button = $Retry
@onready var Enemies_Killed_Label: Label = get_node_or_null("Enemies Killed") as Label
@onready var Time_Label: Label = get_node_or_null("Time") as Label
@onready var Score_Label: Label = get_node_or_null("Score") as Label
@onready var Highscore_Label: Label = get_node_or_null("Highscore") as Label
@onready var Most_Enemies_Killed_Label: Label = get_node_or_null("Most Enemies Killed") as Label
@onready var Best_Time_Label: Label = get_node_or_null("Best Time") as Label
@onready var Rank_Label: Label = get_node_or_null("Rank") as Label
@onready var Hits_Label: Label = get_node_or_null("Hits") as Label

# Kills per minute needed for each of the top ranks,and how long the run must last before the two highest tiers are even on the table.
@export var S_Threshold_Kills_Per_Minute: float = 50.0
@export var SS_Threshold_Kills_Per_Minute: float = 80.0
@export var SS_Plus_Threshold_Kills_Per_Minute: float = 100.0
# The cutoffs for the three ranks below S,so the whole ladder tunes from the inspector.
@export var A_Threshold_Kills_Per_Minute: float = 30.0
@export var B_Threshold_Kills_Per_Minute: float = 20.0
@export var C_Threshold_Kills_Per_Minute: float = 10.0
@export var Minimum_Time_For_Top_Ranks: float = 300.0

var Player: CharacterBody3D = null
var Player_Scene: PackedScene = preload("res://Scenes/Gameplay/Player.tscn")
var Crosshair: Sprite2D = null
var Heads_Up_Display: Control = null

# The rank tiers a finished run can earn,from the lowest D up to the perfect P;Calculate_Final_Rank picks one and Update_Rank_UI paints it.
enum Ranks {
	D,
	C,
	B,
	A,
	S,
	SS,
	SS_Plus,
	SS_Double_Plus,
	P
}

# Wires the Retry,Return and Quit buttons,registers the player watcher and finds the local player if it already exists.
func _ready() -> void:
	Retry.pressed.connect(func():
		LoadingScreen.Reload_Scene()
		GameManager.Times_Hit = 0
	)
	Return_To_Menu.pressed.connect(func():
		Lobby.Reset_Multiplayer()
		LoadingScreen.Load_Scene("res://Scenes/Menu.tscn")
	)
	Quit.pressed.connect(func(): get_tree().quit())
	get_tree().node_added.connect(On_Node_Added)
	Find_Local_Player()

# While the death screen is up the Retry action restarts the stage too,because the keyboard has to work even when no button has focus.
func _input(Event: InputEvent) -> void:
	if Died.visible:
		if Event.is_action_pressed("Retry"):
			get_viewport().set_input_as_handled()
			LoadingScreen.Reload_Scene()
			GameManager.Times_Hit = 0

# The finished run's numbers in one Dictionary - stage key,kills,boxes used,times hit,elapsed time and highscore - handed to mods through the Run_Ended hook so they can record the result.
func Build_Run_Statistics() -> Dictionary:
	return {
		"Stage_Key": GameManager.Current_Stage,
		"Enemies_Killed": GameManager.Enemies_Killed,
		"Enemies_Spawned": GameManager.Enemies_Spawned,
		"Health_Boxes_Used": GameManager.Health_Boxes_Used,
		"Times_Hit": GameManager.Times_Hit,
		"Elapsed_Time": GameManager.Elapsed_Time,
		"Highscore": GameManager.Highscore,
	}

# The screen's heartbeat: opens once Health hits zero and scores the run exactly on that transition,closes again if the player recovers,keeps the live labels ticking every frame.
func _process(_delta: float) -> void:
	if !is_instance_valid(Player) || !("Health" in Player):
		return
	if Player.Health <= 0:
		if !Died.visible:
			Died.visible = true
			GameManager.Player_Dead = true
			MovementAPI.Dispatch("Run_Ended",[Build_Run_Statistics()])
			if is_instance_valid(Crosshair): Crosshair.visible = false
			if is_instance_valid(Heads_Up_Display): Heads_Up_Display.visible = false
			Menu.visible = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if Highscore_Label:
				# Score_Points is the per-kill value mods are allowed to change,then multiplied by this run's kills.
				var Current_Score: int = MovementAPI.Modify_Int("Score_Points",50) * GameManager.Enemies_Killed
				var Record_Results: Dictionary = GameManager.Submit_Score(Current_Score,GameManager.Enemies_Killed,GameManager.Elapsed_Time)
				if Record_Results.get("Is_New_Score",false):
					Highscore_Label.text = Localization.Translate("New Highscore!")
				else:
					Highscore_Label.text = Localization.Translate("Highscore:") + " " + str(GameManager.Highscore)
				if Record_Results.get("Is_New_Kills",false):
					Most_Enemies_Killed_Label.text = Localization.Translate("New Enemies Record!")
				else:
					Most_Enemies_Killed_Label.text = Localization.Translate("Most Enemies Killed:") + " " + str(GameManager.Most_Enemies_Killed)
				if Record_Results.get("Is_New_Time",false):
					Best_Time_Label.text = Localization.Translate("New Best Time!")
				else:
					# The stored seconds are split back out into minutes,seconds and milliseconds for the mm:ss.mmm record line.
					var Best_Microseconds: int = int(GameManager.Best_Time * 1_000_000)
					var Best_Minutes: int = Best_Microseconds / 60_000_000
					var Best_Seconds: int = (Best_Microseconds / 1_000_000) % 60
					var Best_Ms: int = (Best_Microseconds / 1_000) % 1_000
					Best_Time_Label.text = Localization.Translate("Best Time:") + " " + ("%02dm %02ds %03dms" % [Best_Minutes,Best_Seconds,Best_Ms])
				# The rank comes from the whole run - kills per minute plus how clean it was - and goes straight onto the label below.
				var Rank_Data: Dictionary = Calculate_Final_Rank(GameManager.Enemies_Killed,GameManager.Elapsed_Time,Player)
				Update_Rank_Interface(Rank_Data)
	else:
		if Died.visible:
			Died.visible = false
			if is_instance_valid(Crosshair): Crosshair.visible = true
			if is_instance_valid(Heads_Up_Display): Heads_Up_Display.visible = true
			if !InGame_Menu.visible:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Enemies_Killed_Label:
		Enemies_Killed_Label.text = Localization.Translate("Enemies Killed:") + " " + str(GameManager.Enemies_Killed)
	# TODO: the live Score label hardcodes 50 points per kill while the death screen asks MovementAPI for Score_Points,so a mod changing that value leaves the two disagreeing.
	if Score_Label:
		Score_Label.text = Localization.Translate("Score:") + " " + str(GameManager.Enemies_Killed * 50)
	if Time_Label:
		# Elapsed seconds are split into minutes,seconds and milliseconds for the live mm:ss.mmm clock.
		var Total_Microseconds: int = int(GameManager.Elapsed_Time * 1_000_000)
		var Minutes: int = Total_Microseconds / 60_000_000
		var Seconds: int = (Total_Microseconds / 1_000_000) % 60
		var Milliseconds: int = (Total_Microseconds / 1_000) % 1_000
		Time_Label.text = Localization.Translate("Time:") + " " + ("%02dm %02ds %03dms" % [Minutes,Seconds,Milliseconds])
	if Hits_Label:
		Hits_Label.text = Localization.Translate("Hits:") + " " + str(GameManager.Times_Hit)

# Watches the tree being built for the local player,because in a multiplayer game that node can appear after this screen is already running.
func On_Node_Added(node: Node) -> void:
	if node.is_in_group("Player") && node.is_multiplayer_authority():
		Set_Player(node)

# Points the screen at the player and walks on to its Heads Up Display and Crosshair so both can be hidden while the player is dead.
func Set_Player(Player_Node: Node) -> void:
	Player = Player_Node
	Heads_Up_Display = Player.get_node_or_null("Heads Up Display")
	if Heads_Up_Display:
		Crosshair = Heads_Up_Display.get_node_or_null("Crosshair")

# Falls back to scanning the Player group for the multiplayer authority,for the case where the player was already in the scene when this screen loaded.
func Find_Local_Player() -> void:
	for Player_Body: Node in get_tree().get_nodes_in_group("Player"):
		if Player_Body.is_multiplayer_authority():
			Set_Player(Player_Body)
			break

# Turns a finished run into a rank: kills per minute picks the base tier,then a clean run of sufficient length earns SS++ and a clean full clear earns P.
func Calculate_Final_Rank(Kills: int,Total_Seconds: float,Player_Node: CharacterBody3D) -> Dictionary:
	if Total_Seconds <= 0:
		return {"Tier": Ranks.D,"String": "D"}
	var Minutes: float = Total_Seconds / 60.0
	var Kills_Per_Minute: float = float(Kills) / Minutes
	var Final_Tier: Ranks = Ranks.D
	# The ladder: exported cutoffs for S and above,exported 30/20/10 kills per minute for A,B and C,anything slower stays D.
	if Kills_Per_Minute >= SS_Plus_Threshold_Kills_Per_Minute:
		Final_Tier = Ranks.SS_Plus
	elif Kills_Per_Minute >= SS_Threshold_Kills_Per_Minute:
		Final_Tier = Ranks.SS
	elif Kills_Per_Minute >= S_Threshold_Kills_Per_Minute:
		Final_Tier = Ranks.S
	elif Kills_Per_Minute >= A_Threshold_Kills_Per_Minute:
		Final_Tier = Ranks.A
	elif Kills_Per_Minute >= B_Threshold_Kills_Per_Minute:
		Final_Tier = Ranks.B
	elif Kills_Per_Minute >= C_Threshold_Kills_Per_Minute:
		Final_Tier = Ranks.C
	else:
		Final_Tier = Ranks.D
	var Boxes_Used: int = GameManager.Health_Boxes_Used
	var Total_Enemies_Spawned: int = GameManager.Enemies_Spawned
	var Actual_Enemies_Killed: int = GameManager.Enemies_Killed
	# Clean means both things at once: never hit and never spent a health box,so the top ranks cannot be farmed by healing through the damage.
	var No_Hit: bool = (Boxes_Used == 0 && GameManager.Times_Hit == 0)
	# Every spawned enemy dead - and at least one spawned - so an empty map cannot hand out a free full clear.
	var Killed_All_Enemies: bool = (Actual_Enemies_Killed >= Total_Enemies_Spawned) && (Total_Enemies_Spawned > 0)
	# Both top tiers demand that clean run:SS++ additionally needs at least Minimum_Time_For_Top_Ranks seconds so a rushed map cannot qualify,P additionally needs the full clear.
	var Qualifies_For_SS_Double_Plus: bool = (Final_Tier >= Ranks.SS_Plus) && (Total_Seconds >= Minimum_Time_For_Top_Ranks) && No_Hit
	if Qualifies_For_SS_Double_Plus:
		Final_Tier = Ranks.SS_Double_Plus
	var Qualifies_For_P_Rank: bool = (Final_Tier >= Ranks.SS_Plus) && No_Hit && Killed_All_Enemies
	if Qualifies_For_P_Rank:
		Final_Tier = Ranks.P
	# The display spelling of each tier,including the plus signs the enum itself cannot carry.
	var Rank_String: String = "D"
	match Final_Tier:
		Ranks.D: Rank_String = "D"
		Ranks.C: Rank_String = "C"
		Ranks.B: Rank_String = "B"
		Ranks.A: Rank_String = "A"
		Ranks.S: Rank_String = "S"
		Ranks.SS: Rank_String = "SS"
		Ranks.SS_Plus: Rank_String = "SS+"
		Ranks.SS_Double_Plus: Rank_String = "SS++"
		Ranks.P: Rank_String = "P"
	return {"Tier": Final_Tier,"String": Rank_String}

# Prints the rank and tints its label - gold for P,cyan for SS++,yellow through orange to red for the tiers below - so the result reads at a glance.
func Update_Rank_Interface(Rank_Data: Dictionary) -> void:
	if !Rank_Label:
		return
	Rank_Label.text = Localization.Translate("RANK:") + " " + Rank_Data["String"]
	match Rank_Data["Tier"]:
		Ranks.P:
			Rank_Label.add_theme_color_override("font_color",Color(0.915,0.6,0.0,1.0))
		Ranks.SS_Double_Plus:
			Rank_Label.add_theme_color_override("font_color",Color(0.0,1.0,1.0))
		Ranks.SS_Plus:
			Rank_Label.add_theme_color_override("font_color",Color(1.0,0.84,0.0))
		Ranks.SS:
			Rank_Label.add_theme_color_override("font_color",Color(1.0,0.5,0.0))
		Ranks.S:
			Rank_Label.add_theme_color_override("font_color",Color(0.85,0.0,0.0))
