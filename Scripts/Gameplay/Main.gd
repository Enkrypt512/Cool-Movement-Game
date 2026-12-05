# ============================================================================
#  Main
# ----------------------------------------------------------------------------
# Runs the sandbox scene: the endless arena on the main map, with its spawns and the in-game menu.
#
#  The Main node is the root of the sandbox, managing:
#   - The local body,which the scene places on the map's first spawn marker
#   - Enemy and health box spawning
#   - Run timer and statistics tracking
#   - Music playback and volume control
#   - heads up display labels and display management
#
#  Exported variables:
#   Health_Box - scene for health box entities
#   Enemy - scene for melee enemies
#   Ram_Enemy - scene for flying rams
#   Bow_Enemy - scene for archer enemies
#   Car_Scene - scene for cars
#
# A hosted match loads Multiplayer Map.tscn instead,so everything here is local:one player and no peer to sync with.
#
#  Modified by MovementAPI hooks for modded spawning and behaviour.
# ============================================================================

extends Node3D
class_name Main

@onready var Frames_Per_Second_Counter: Label = $"Heads Up Display/Frames Per Second Counter"
@onready var InGame_Menu: Control = $"InGame Menu"
@onready var Floor: CSGBox3D = $"Navigation Region/Floor"
@onready var Enemies_Killed: Label = $"Heads Up Display/Enemies Killed"
@onready var Score: Label = $"Heads Up Display"/Score
# time stays lowercase because capitalising it would shadow Godot's Time singleton.
@onready var time: Label = $"Heads Up Display"/Time
@onready var Hits: Label = $"Heads Up Display"/Hits
@onready var Highscore: Label = $"Heads Up Display"/Highscore
@onready var Best_Time: Label = $"Heads Up Display/Best Time"
@onready var Most_Enemies_Killed: Label = $"Heads Up Display/Most Enemies Killed"
@onready var Enemies: Node3D = $Enemies
@onready var Health_Boxes: Node3D = $"Health Boxes"
@onready var Combo: Label = $"Heads Up Display"/Combo
@onready var Best_Run_Combo: Label = $"Heads Up Display/Best Run Combo"
@onready var Best_Lifetime_Combo: Label = $"Heads Up Display/Best Lifetime Combo"
@onready var Music_1: AudioStreamPlayer = $"Music/1"
@onready var Music_2: AudioStreamPlayer = $"Music/2"
@onready var Music_3: AudioStreamPlayer = $"Music/3"
@onready var Music_4: AudioStreamPlayer = $"Music/4"
@onready var Music_5: AudioStreamPlayer = $"Music/5"
@onready var Music_6: AudioStreamPlayer = $"Music/6"
@onready var Music_7: AudioStreamPlayer = $"Music/7"
@onready var Music_8: AudioStreamPlayer = $"Music/8"
@onready var Music_9: AudioStreamPlayer = $"Music/9"
@onready var Music_10: AudioStreamPlayer = $"Music/10"
@onready var Music_11: AudioStreamPlayer = $"Music/11"
# The tracks the random pick chooses between when a song finishes.
@onready var Music: Array[AudioStreamPlayer] = [
	Music_1,
	Music_2,
	Music_3,
	Music_4,
	Music_5,
	Music_6,
	Music_7,
	Music_8,
	Music_9,
	Music_10,
	Music_11,
]
@onready var Died: Control = $Died
@onready var Died_Music: AudioStreamPlayer = $Music/Died
@onready var Car: VehicleBody3D = $Car
@onready var Player: CharacterBody3D = $Player

# Scenes
@export var Health_Box: PackedScene = preload("res://Scenes/Gameplay/Entities/Health Box.tscn")
@export var Enemy: PackedScene = preload("res://Scenes/Gameplay/Enemies/Enemy.tscn")
@export var Ram_Enemy: PackedScene = preload("res://Scenes/Gameplay/Enemies/Ram Enemy.tscn")
@export var Bow_Enemy: PackedScene = preload("res://Scenes/Gameplay/Enemies/Bow Enemy.tscn")
@export var Car_Scene: PackedScene = preload("res://Scenes/Gameplay/Entities/Car.tscn")

# Misc Variables:enemies and health boxes are dropped in from above the tallest thing on the map so that nothing ever appears inside a wall,the map is measured to top out a little over 160,so this clears it.
@export var Spawn_Height: float = 175.0
@export var Health_Box_Spawn_Interval: float = 10.0
@export var Enemy_Spawn_Interval: float = 1.5
@export var Points_Per_Kill: int = 50
# How many frames pass between label refreshes:about ten times a second is faster than the numbers can change.
@export var Hud_Update_Interval: int = 6
var Health_Box_Instances: int = 0
var Enemy_Box_Instances: int = 0
var Health_Box_Spawn_Cap: int = 100
var Enemy_Box_Spawn_Cap: int = 50
var Last_Spawn_Time: float = 0.0
var Last_Enemy_Spawn_Time: float = 0.0
var Local_Player: CharacterBody3D = null
var Elapsed_Time: float = 0.0
var Current_Song: AudioStreamPlayer = null
# Counts frames for that interval.
var Hud_Frame: int = 0

# Sets the scene up:it resets the run statistics,takes the body that sits on the map's first spawn marker,starts a random track and captures the mouse.
func _ready() -> void:
	# Give the player the portal gun immediately when starting in Main (singleplayer)
	call_deferred("Give_Portal_Gun_To_Local_Player")
	GameManager.Reset_Run_Stats()
	Local_Player = Player
	var Random_Song: AudioStreamPlayer = Music.pick_random()
	Play_Song_With_Fade(Random_Song,2.0)
	for Song: AudioStreamPlayer in Music:
		Song.finished.connect(func():
			# Re-picks until a different track comes up so the same song never plays twice in a row.
			var Next_Song: AudioStreamPlayer = Music.pick_random()
			while Next_Song == Current_Song && Music.size() > 1:
				Next_Song = Music.pick_random()
			Play_Song_With_Fade(Next_Song,2.0)
		)
	Died.visibility_changed.connect(On_Died)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# Scene input:Exit pauses and resumes the game and Fullscreen toggles the window mode.
func _input(Event: InputEvent) -> void:
	if Event.is_action_pressed("Exit") && !Event.is_echo():
		if Died == null || !Died.visible:
			InGame_Menu.Handle_Exit()
			get_viewport().set_input_as_handled()
	elif Event.is_action_pressed("Fullscreen"):
		var Is_Fullscreen: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		On_Fullscreen_Toggled(!Is_Fullscreen)
		get_viewport().set_input_as_handled()

# Every frame:advances the run timer while unpaused,refreshes every statistic label,drops health boxes and enemies on their intervals and applies the music volume.
func _process(delta: float) -> void:
	if !get_tree().paused && !GameManager.Player_Dead:
		Elapsed_Time += delta
		GameManager.Elapsed_Time = Elapsed_Time
	if Frames_Per_Second_Counter:
		Frames_Per_Second_Counter.visible = GameManager.Frames_Per_Second_Counter && !get_tree().paused
		if GameManager.Frames_Per_Second_Counter:
			Frames_Per_Second_Counter.text = "FPS:" + str(int(Engine.get_frames_per_second()))
	# The sandbox drops its own spawns on their intervals;nothing is synced, because there is no second peer here.
	if !get_tree().paused && !GameManager.Player_Dead:
		var Current_Time: float = Time.get_ticks_msec() / 1000.0
		if Current_Time - Last_Spawn_Time >= Health_Box_Spawn_Interval * MovementAPI.Modify_Float("Health_Box_Spawn_Interval",1.0) && Health_Box_Instances <= Health_Box_Spawn_Cap:
			Last_Spawn_Time = Current_Time
			Spawn_Health_Box()
		if Current_Time - Last_Enemy_Spawn_Time >= MovementAPI.Modify_Float("Enemy_Spawn_Interval",Enemy_Spawn_Interval )&& Enemy_Box_Instances <= Enemy_Box_Spawn_Cap:
			Last_Enemy_Spawn_Time = Current_Time
			Spawn_Enemy()
			GameManager.Enemies_Spawned += 1
	# The labels and the music volume are refreshed on an interval:they change a few times a second at most,so rebuilding nine strings every frame only ever cost the frame it ran on.
	Hud_Frame += 1
	if Hud_Frame % maxi(1,Hud_Update_Interval) != 0:
		return
	Enemies_Killed.text = Localization.Translate("Enemies Killed:") + " " + str(GameManager.Enemies_Killed)
	Score.text = Localization.Translate("Score:") + " " + str(GameManager.Enemies_Killed * MovementAPI.Modify_Int("Score_Points",Points_Per_Kill))
	# The run timer is kept in microseconds so minutes,seconds and milliseconds all come out of one number without rounding drift.
	var Total_Microseconds: int = int(Elapsed_Time * 1_000_000)
	var Minutes: int = Total_Microseconds / 60_000_000
	var Seconds: int = (Total_Microseconds / 1_000_000) % 60
	var Milliseconds: int = (Total_Microseconds / 1_000) % 1_000
	time.text = Localization.Translate("Time:") + " " + ("%02dm %02ds %03dms" % [Minutes,Seconds,Milliseconds])
	Hits.text = Localization.Translate("Hits:") + " " + str(GameManager.Times_Hit)
	# The multiplier beside the streak shows what the combo is doing to damage,so the bonus is not invisible.
	var Combo_Multiplier_Suffix: String = ""
	if GameManager.Current_Combo > 0:
		Combo_Multiplier_Suffix = " (" + str(snappedf(GameManager.Get_Combo_Damage_Multiplier(),0.01)) + "x)"
	Combo.text = Localization.Translate("Combo:") + " " + str(GameManager.Current_Combo) + "x" + Combo_Multiplier_Suffix
	Best_Run_Combo.text = Localization.Translate("Best Run Combo:") + " " + str(GameManager.Maximum_Combo) + "x"
	Best_Lifetime_Combo.text = Localization.Translate("Best Lifetime Combo:") + " " + str(GameManager.Highest_Lifetime_Combo) + "x"
	Highscore.text = Localization.Translate("Highscore:") + " " + str(GameManager.Highscore)
	Most_Enemies_Killed.text = Localization.Translate("Most Kills:") + " " + str(GameManager.Most_Enemies_Killed)
	var Best_Microseconds: int = int(GameManager.Best_Time * 1_000_000)
	var Best_Minutes: int = Best_Microseconds / 60_000_000
	var Best_Seconds: int = (Best_Microseconds / 1_000_000) % 60
	var Best_Milliseconds: int = (Best_Microseconds / 1_000) % 1_000
	Best_Time.text = Localization.Translate("Best Time:") + " " + ("%02dm %02ds %03dms" % [Best_Minutes,Best_Seconds,Best_Milliseconds])
	for Song: AudioStreamPlayer in Music:
		Song.volume_db = GameManager.Get_Music_Volume_Decibels()

# Drops a health box at a random spot over the floor,kept a margin away from the edge so it lands on the map rather than off it.
func Spawn_Health_Box() -> void:
	var Health_Box_Instance: Node3D = Health_Box.instantiate()
	var Margin: float = 1.0
	var Half_X: float = Floor.size.x / 2.0
	var Half_Z: float = Floor.size.z / 2.0
	var Random_X_Position: float = randf_range(Floor.global_position.x - Half_X + Margin,Floor.global_position.x + Half_X - Margin)
	var Random_Z_Position: float = randf_range(Floor.global_position.z - Half_Z + Margin,Floor.global_position.z + Half_Z - Margin)
	Health_Boxes.add_child(Health_Box_Instance,true)
	Health_Box_Instance.global_position = Vector3(Random_X_Position,Spawn_Height,Random_Z_Position)
	Health_Box_Instances += 1

# Drops a randomly chosen enemy type over the floor,re-rolling while the spot is within twenty units of a player so nothing ever spawns on top of someone.
func Spawn_Enemy() -> void:
	var Selected_Enemy_Scene: PackedScene = [Enemy,Ram_Enemy,Bow_Enemy].pick_random()
	var Enemy_Instance: Node3D = Selected_Enemy_Scene.instantiate()
	var Margin: float = 1.0
	var Half_X: float = Floor.size.x / 2.0
	var Half_Z: float = Floor.size.z / 2.0
	var Random_X_Position: float = randf_range(Floor.global_position.x - Half_X + Margin,Floor.global_position.x + Half_X - Margin)
	var Random_Z_Position: float = randf_range(Floor.global_position.z - Half_Z + Margin,Floor.global_position.z + Half_Z - Margin)
	# TODO: The twenty unit clear radius and the ten attempts are hardcoded;make them exports so the spawn rule can be tuned without editing this.
	for Attempt: int in range(10):
		var Too_Close: bool = false
		# Height is ignored when measuring,so a player on a walkway above does not block spawns on the floor below.
		var Flat_Position: Vector3 = Vector3(Random_X_Position,0.0,Random_Z_Position)
		for Player_Node: Node3D in get_tree().get_nodes_in_group("Player"):
			if !is_instance_valid(Player_Node):
				continue
			var Flat_Player: Vector3 = Vector3(Player_Node.global_position.x,0.0,Player_Node.global_position.z)
			if Flat_Player.distance_to(Flat_Position) < 20.0:
				Too_Close = true
				break
		if !Too_Close:
			break
		Random_X_Position = randf_range(Floor.global_position.x - Half_X + Margin,Floor.global_position.x + Half_X - Margin)
		Random_Z_Position = randf_range(Floor.global_position.z - Half_Z + Margin,Floor.global_position.z + Half_Z - Margin)
	Enemies.add_child(Enemy_Instance,true)
	Enemy_Instance.global_position = Vector3(Random_X_Position,Spawn_Height,Random_Z_Position)
	Enemy_Box_Instances += 1

# Shows or hides the whole heads up display together with every label and panel on it,which is how the in-game menu gets a clear screen to sit on.
func Set_Heads_Up_Display_Visibility(Is_Visible: bool) -> void:
	if !is_instance_valid(Local_Player):
		return    
	var Heads_Up_Display_Node: Control = Local_Player.get_node("Heads Up Display")
	Heads_Up_Display_Node.visible = Is_Visible
	var Crosshair_Node: Sprite2D = Heads_Up_Display_Node.get_node("Crosshair")
	Crosshair_Node.visible = Is_Visible
	if Most_Enemies_Killed:
		Most_Enemies_Killed.visible = Is_Visible
	if time:
		time.visible = Is_Visible
	if Enemies_Killed:
		Enemies_Killed.visible = Is_Visible
	if Score:
		Score.visible = Is_Visible
	if Highscore:
		Highscore.visible = Is_Visible
	if Best_Time:
		Best_Time.visible = Is_Visible
	if Frames_Per_Second_Counter:
		Frames_Per_Second_Counter.visible = Is_Visible

# Applies the fullscreen check box to the window and pushes the setting through the menu's save and apply so it survives a restart.
func On_Fullscreen_Toggled(Is_Checked: bool) -> void:
	GameManager.Fullscreen = Is_Checked
	if Is_Checked:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	InGame_Menu.Save_Settings()
	InGame_Menu.Apply_Settings()
	InGame_Menu.Change_Resolution(GameManager.Resolution)

func Give_Portal_Gun_To_Local_Player() -> void:
	await get_tree().create_timer(0.3).timeout
	var Players = get_tree().get_nodes_in_group("Player")
	for P in Players:
		if P.has_method("Give_Portal_Gun") && !P.Has_Portal_Gun:
			P.Give_Portal_Gun()
			return

# Crossfades to the next track by fading the current one out and the new one in from silence,so a track change never cuts;the death theme is stopped first so it cannot play over the new song.
func Play_Song_With_Fade(Next_Song: AudioStreamPlayer,Fade_Duration: float = 1.5) -> void:
	if Died_Music && Died_Music.playing:
		Died_Music.stop()
	var Target_Decibels: float = GameManager.Get_Music_Volume_Decibels()
	if Current_Song && Current_Song != Next_Song && Current_Song.playing:
		var Fade_Out_Tween: Tween = create_tween()
		Fade_Out_Tween.tween_property(Current_Song,"volume_db",-80.0,Fade_Duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		Fade_Out_Tween.tween_callback(Current_Song.stop)
	Current_Song = Next_Song
	# -80 decibels is effectively silence,so the track starts from nothing and only the fade in is heard.
	Current_Song.volume_db = -80.0
	Current_Song.play()
	var Fade_In_Tween: Tween = create_tween()
	Fade_In_Tween.tween_property(Current_Song,"volume_db",Target_Decibels,Fade_Duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

# When the death panel appears every track is stopped and the death theme fades in,which is what tells the player the run is over.
func On_Died() -> void:
	if Died.visible:
		for Song: AudioStreamPlayer in Music:
			Song.stop()
		Play_Song_With_Fade(Died_Music)
