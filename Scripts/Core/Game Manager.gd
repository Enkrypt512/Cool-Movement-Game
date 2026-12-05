# ============================================================================
#  Game Manager
# ----------------------------------------------------------------------------
# Persistent settings and statistics: video, audio and input options plus highscores, stage progress and stage records, all kept in the user folder.
#
#  This autoload persists across scenes and manages:
#   - All player adjustable settings (video, audio, input)
#   - Run statistics (enemies killed, time, combos, highscore)
#   - Stage progress and records
#   - Game state that survives between level loads
#
#  Settings are saved to and loaded from user://Settings.cfg.
#
#  Settings the player can adjust:
#   Fullscreen - window mode
#   Frames_Per_Second_Counter - frames per second counter toggle
#   Master_Volume / Sound_Effects_Volume / Music_Volume - volumes (0 to 100)
#   Field_Of_View - camera field of view
#   Mouse_Sensitivity - look sensitivity
#   VSync - vertical sync toggle
#   Maximum_Frames_Per_Second - frame cap
#   Toggle_Sprint / Toggle_Crouch - whether those are toggled or held
#   No_Shake / No_Flash - camera shake and screen flash toggles
#
#  Run statistics kept here:
#   Players - dictionary of player info
#   Enemies_Killed - count of enemies killed in the current run
#   Elapsed_Time - time played in the current run
#
#  The game manager dispatches hooks through MovementAPI for modded behaviour.
# ============================================================================

extends Node

# Settings the menu writes and the game reads,loaded from the user config when the game boots.
var Fullscreen: bool
var Frames_Per_Second_Counter: bool
var Master_Volume: int = 100
var Sound_Effects_Volume: int = 100
var Music_Volume: int = 100
var Field_Of_View: float = 75.0
var Mouse_Sensitivity: float = 0.5
var VSync: bool
var Maximum_Frames_Per_Second: int
var Toggle_Sprint: bool
var Toggle_Crouch: bool
var No_Shake: bool
var No_Flash: bool
var Players: Dictionary = {}
var Enemies_Killed: int = 0
var Elapsed_Time: float = 0.0
var Enemies_Spawned: int = 0
var Health_Boxes_Used: int = 0
var Times_Hit: int = 0
var Highscore: int = 0
var Most_Enemies_Killed: int = 0
var Best_Time: float = 0.0
var Total_Lifetime_Hits: int = 0
var Player_Dead: bool = false
var Speedometer: bool
var Minimap: bool = true
var Discord_Rich_Presence: bool
var Current_Combo: int = 0
var Maximum_Combo: int = 0
var Highest_Lifetime_Combo: int = 0
# Combo rules: every landed hit refreshes the window, the combo lapses after Combo_Duration and each point adds Combo_Damage_Bonus_Per_Hit to the next hit up to Maximum_Combo_Damage_Multiplier.
var Combo_Duration: float = 5.0
var Combo_Damage_Bonus_Per_Hit: float = 0.05
var Maximum_Combo_Damage_Multiplier: float = 2.0
var Combo_Time_Left: float = 0.0
var Anti_Aliasing_Mode: int
var Renderer: int
var Resolution: int
var Current_Stage: String = "1-1"
var Stage_Progress: Dictionary = {}
var Stage_Records: Dictionary = {}
# Stages added by mods,each holding Key,Path,Name,Author,Description and Mod_Identifier;the mod loader fills this list.
var Custom_Stages: Array = []
# Emitted whenever the current combo changes so the interface can redraw it.
signal Combo_Changed(New_Combo: int)

# Water:the pool surfaces the map importer marks with a water material name are collected into world
# boxes,so the player and the car can ask whether a point is submerged without the map carrying volumes.
const WATER_MATERIAL_NAME: String = "water"
const MAXIMUM_WATER_DEPTH: float = 8.0
# A pool quad lies flat on the floor,so the surface it marks is exactly where the player's feet rest: this
# band lets someone standing in the water count as wet even though their feet sit a hair above the quad.
const WATER_SURFACE_TOLERANCE: float = 0.5
var Water_Surfaces: Array[AABB] = []
var Water_Scene: Node = null

# Loads saved statistics and stage progress when the game boots so the menu can show them immediately.
func _ready() -> void:
	Load_Stats()
	Load_Stage_Progress()
	Load_Stage_Records()

# Runs the combo clock: a streak that lands no hit inside Combo_Duration lapses back to zero.
func _process(delta: float) -> void:
	if Current_Combo <= 0 || get_tree().paused:
		return
	Combo_Time_Left = maxf(0.0,Combo_Time_Left - delta)
	if Combo_Time_Left <= 0.0:
		Current_Combo = 0
		Combo_Changed.emit(Current_Combo)

# Converts the master volume slider to decibels,with a floor above silence so the logarithmic conversion never divides by zero.
func Get_Master_Volume_Decibels() -> float:
	return linear_to_db(max(Master_Volume,0.001) / 100.0)

# The sound effects bus is master multiplied by the effects slider,with both converted together to decibels.
func Get_Sound_Effects_Volume_Decibels() -> float:
	return linear_to_db(max(Master_Volume,0.001) / 100.0 * max(Sound_Effects_Volume,0.001) / 100.0)

# The music bus is master multiplied by the music slider,with both converted together to decibels.
func Get_Music_Volume_Decibels() -> float:
	return linear_to_db(max(Master_Volume,0.001) / 100.0 * max(Music_Volume,0.001) / 100.0)

# Clears the counters that belong to a single attempt so a new run starts from zero.
func Reset_Run_Stats() -> void:
	Enemies_Killed = 0
	Elapsed_Time = 0.0
	Enemies_Spawned = 0
	Health_Boxes_Used = 0
	Times_Hit = 0
	Current_Combo = 0
	Maximum_Combo = 0
	Combo_Time_Left = 0.0
	Player_Dead = false
	Combo_Changed.emit(Current_Combo)

# Advances the combo,restarts its clock and remembers the best value for both the current run and the lifetime record.
func Record_Shot() -> void:
	Current_Combo += 1
	Combo_Time_Left = Combo_Duration
	if Current_Combo > Maximum_Combo:
		Maximum_Combo = Current_Combo
	if Current_Combo > Highest_Lifetime_Combo:
		Highest_Lifetime_Combo = Current_Combo
	Combo_Changed.emit(Current_Combo)

# Every point of combo adds a slice of damage to the next hit,so a long streak hits harder until it lapses or takes a hit.
func Get_Combo_Damage_Multiplier() -> float:
	var Bonus: float = float(maxi(0,Current_Combo - 1)) * Combo_Damage_Bonus_Per_Hit
	return minf(1.0 + Bonus,Maximum_Combo_Damage_Multiplier)

# Scales a hit by the attacker's own combo,leaving a shot from another peer alone since this machine's streak is not theirs.
func Scale_Player_Damage_By_Combo(Amount: int,Attacker: Node) -> int:
	if Attacker != null && !Attacker.is_multiplayer_authority():
		return Amount
	return maxi(1,int(round(float(Amount) * Get_Combo_Damage_Multiplier())))

# Taking damage resets the combo,while hits after death do not count so the counter cannot run while the player is out.
func Record_Hit() -> void:
	if Player_Dead:
		return
	Times_Hit += 1
	Total_Lifetime_Hits += 1
	Current_Combo = 0
	Combo_Time_Left = 0.0
	Combo_Changed.emit(Current_Combo)

# Compares a finished run against the stored records,saves anything that improved and reports which records fell.
func Submit_Score(Current_Score: int,Current_Enemies: int,Current_Time: float) -> Dictionary:
	var New_Highscore_Set: bool = false
	var New_Most_Kills_Set: bool = false
	var New_Best_Time_Set: bool = false
	if Current_Score > Highscore:
		Highscore = Current_Score
		New_Highscore_Set = true
	if Current_Enemies > Most_Enemies_Killed:
		Most_Enemies_Killed = Current_Enemies
		New_Most_Kills_Set = true
	# A longer survival is the better result here,unlike the stage records where the fastest run wins.
	if Current_Time > Best_Time:
		Best_Time = Current_Time
		New_Best_Time_Set = true
	Save_Stats()
	return {
		"Is_New_Score": New_Highscore_Set,
		"Is_New_Kills": New_Most_Kills_Set,
		"Is_New_Time": New_Best_Time_Set,
	}

# Writes the lifetime statistics to the user config file and reports a failure in the log.
func Save_Stats() -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load("user://Stats.cfg") 
	Config.set_value("Stats","Highscore",Highscore)
	Config.set_value("Stats","Most Enemies Killed",Most_Enemies_Killed)
	Config.set_value("Stats","Best Time",Best_Time)
	Config.set_value("Stats","Total Lifetime Hits",Total_Lifetime_Hits)
	Config.set_value("Stats","Highest Lifetime Combo",Highest_Lifetime_Combo)
	var error := Config.save("user://Stats.cfg")
	if error != OK:
		print("Failed to save stats. Error code: ",error)

# Reads the lifetime statistics back,leaving the built in defaults when the file does not exist yet.
func Load_Stats() -> void:
	var Config: ConfigFile = ConfigFile.new()
	if Config.load("user://Stats.cfg") == OK:
		Highscore = Config.get_value("Stats","Highscore",0)
		Most_Enemies_Killed = Config.get_value("Stats","Most Enemies Killed",0)
		Best_Time = Config.get_value("Stats","Best Time",0.0)
		Total_Lifetime_Hits = Config.get_value("Stats","Total Lifetime Hits",0)
		Highest_Lifetime_Combo = Config.get_value("Stats","Highest Lifetime Combo",0)

# Writes which stages are cleared along with the currently selected stage to the user config file.
func Save_Stage_Progress() -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load("user://Stage Progress.cfg")
	Config.set_value("Progress","Current Stage",Current_Stage)
	for Stage_Key: String in Stage_Progress:
		Config.set_value("Progress",Stage_Key,bool(Stage_Progress[Stage_Key]))
	var Error_Code: Error = Config.save("user://Stage Progress.cfg")
	if Error_Code != OK:
		print("Failed to save stage progress. Error code: ",Error_Code)

# Reads stage progress back from the user config file.
func Load_Stage_Progress() -> void:
	var Config: ConfigFile = ConfigFile.new()
	if Config.load("user://Stage Progress.cfg") != OK:
		return
	Current_Stage = str(Config.get_value("Progress","Current Stage","1-1"))
	# Every other key in the section is a stage clearance flag rather than a position.
	for Stage_Key: String in Config.get_section_keys("Progress"):
		if Stage_Key == "Current Stage":
			continue
		Stage_Progress[Stage_Key] = bool(Config.get_value("Progress",Stage_Key,false))

# Marks a stage cleared and saves immediately so the progress survives a quit right after the win.
func Stage_Beaten(Stage_Key: String) -> void:
	Stage_Progress[Stage_Key] = true
	Save_Stage_Progress()

# The first stage is always open;every other stage opens once the one before it has been cleared.
func Is_Stage_Unlocked(Stage_Key: String) -> bool:
	# The first stage needs no progress behind it to be open.
	if Stage_Key == "1-1":
		return true
	# A custom stage is not part of the campaign,so there is no earlier stage to clear first.
	if Get_Custom_Stage(Stage_Key) != null:
		return true
	return Stage_Progress.get(Get_Previous_Stage(Stage_Key),false)

# The stage before a key:one earlier within the world,or stage nine of the previous world when it is a world's first stage.
func Get_Previous_Stage(Stage_Key: String) -> String:
	var Parts: PackedStringArray = Stage_Key.split("-")
	if Parts.size() != 2 || !Parts[0].is_valid_int() || !Parts[1].is_valid_int():
		return ""
	var World: int = Parts[0].to_int()
	var Stage: int = Parts[1].to_int()
	if Stage > 1:
		return str(World) + "-" + str(Stage - 1)
	# Stage one of a world follows stage nine of the world before it,which is why worlds run to nine stages.
	if World > 1:
		return str(World - 1) + "-9"
	return ""

# The full stage list in play order.
func Get_All_Stages() -> Array:
	# TODO: This list is hardcoded while the stage scenes live elsewhere;deriving it from the stage files would mean a new stage needs no edit here.
	var Stages: Array = ["1-1","1-2","1-3","1-4","1-5","1-6","1-7","1-8","1-9","2-1"]
	return Stages


# Replaces the stage list the mod loader hands over,so a rescan or a mod being switched off is reflected without a restart.
func Set_Custom_Stages(Stages: Array) -> void:
	Custom_Stages = Stages


# Every stage a mod adds,each holding Key,Path,Name,Author,Description and Mod_Identifier.
func Get_Custom_Stages() -> Array:
	return Custom_Stages


# The entry for a custom stage key,or null when the key belongs to the campaign.
func Get_Custom_Stage(Stage_Key: String) -> Variant:
	for Entry: Dictionary in Custom_Stages:
		if str(Entry.get("Key","")) == Stage_Key:
			return Entry
	return null


# Where a stage's scene lives:the path a mod registered for a custom key,or the shipped stage folder for a campaign key.
func Get_Stage_Path(Stage_Key: String) -> String:
	var Entry: Variant = Get_Custom_Stage(Stage_Key)
	if Entry != null:
		return str((Entry as Dictionary).get("Path",""))
	return "res://Scenes/Stages/" + Stage_Key + ".tscn"

# Updates a stage's personal records for kills,damage and time and saves them,reporting which records improved.
func Record_Stage_Run(Stage_Key: String,Kills: int,Damage_Taken: int,Time_Seconds: float) -> Dictionary:
	# A stage with no sheet yet starts with no kills,nothing beaten on damage and no time recorded.
	if !Stage_Records.has(Stage_Key):
		Stage_Records[Stage_Key] = {
			"Most_Enemies_Killed": 0,
			"Least_Damage_Taken": 2147483647,
			"Lowest_Time": 0.0,
		}
	var Records: Dictionary = Stage_Records[Stage_Key]
	var New_Kills: bool = Kills > int(Records.get("Most_Enemies_Killed",0))
	var New_Damage: bool = Damage_Taken < int(Records.get("Least_Damage_Taken",2147483647))
	var New_Time: bool = false
	var Lowest_Time: float = float(Records.get("Lowest_Time",0.0))
	# A missing or zero recorded time always counts as new,so the first timed run becomes the record.
	if Lowest_Time <= 0.0 || (Time_Seconds > 0.0 && Time_Seconds < Lowest_Time):
		Lowest_Time = Time_Seconds
		New_Time = true
	if New_Kills:
		Records["Most_Enemies_Killed"] = Kills
	if New_Damage:
		Records["Least_Damage_Taken"] = Damage_Taken
	Records["Lowest_Time"] = Lowest_Time
	Save_Stage_Records()
	return {
		"Is_New_Kills": New_Kills,
		"Is_New_Damage": New_Damage,
		"Is_New_Time": New_Time,
	}

# The stored records for a stage,or a blank sheet when it has never been finished.
func Get_Stage_Records(Stage_Key: String) -> Dictionary:
	return Stage_Records.get(Stage_Key,{
		"Most_Enemies_Killed": 0,
		"Least_Damage_Taken": 2147483647,
		"Lowest_Time": 0.0,
	})

# Writes every stage record to the user config file,one section per stage.
func Save_Stage_Records() -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load("user://Stage Records.cfg")
	for Stage_Key: String in Stage_Records:
		var Records: Dictionary = Stage_Records[Stage_Key]
		Config.set_value(Stage_Key,"Most Enemies Killed",int(Records.get("Most_Enemies_Killed",0)))
		Config.set_value(Stage_Key,"Least Damage Taken",int(Records.get("Least_Damage_Taken",2147483647)))
		Config.set_value(Stage_Key,"Lowest Time",float(Records.get("Lowest_Time",0.0)))
	var Error_Code: Error = Config.save("user://Stage Records.cfg")
	if Error_Code != OK:
		print("Failed to save stage records. Error code: ",Error_Code)

# Collects every surface whose material name marks it as water and keeps its world box;the scan is
# redone whenever the current scene changes,so a new map starts with its own pools.
func Refresh_Water_Surfaces() -> void:
	Water_Surfaces.clear()
	Water_Scene = get_tree().current_scene
	if Water_Scene == null:
		return
	for Node_Found: Node in Water_Scene.find_children("*","MeshInstance3D",true,false):
		var Instance: MeshInstance3D = Node_Found
		if Instance.mesh == null:
			continue
		for Surface: int in Instance.mesh.get_surface_count():
			var Surface_Material: Material = Instance.get_active_material(Surface)
			if Surface_Material == null || !Surface_Material.resource_name.to_lower().contains(WATER_MATERIAL_NAME):
				continue
			var Surface_Box: AABB = Get_Water_Surface_Box(Instance,Surface)
			if Surface_Box.size != Vector3.ZERO:
				Water_Surfaces.append(Surface_Box)

# The world box of one surface,built from its own vertices so a pool quad gives exactly its footprint
# instead of the bounds of every surface sharing the same mesh.
func Get_Water_Surface_Box(Instance: MeshInstance3D,Surface: int) -> AABB:
	var Arrays: Array = Instance.mesh.surface_get_arrays(Surface)
	var Vertices: PackedVector3Array = Arrays[Mesh.ARRAY_VERTEX]
	if Vertices.is_empty():
		return AABB()
	var Box: AABB = AABB(Vertices[0],Vector3.ZERO)
	for Vertex: Vector3 in Vertices:
		Box = Box.expand(Vertex)
	return Instance.global_transform * Box

# True when a body standing at Position is in the water:Base_Offset is how far its feet or wheels sit below
# that origin,so a body whose origin rides above the water line still counts as wet. The depth limit keeps a
# floor under the same pool from counting as wet when the player is walking in the space beneath it.
func Is_In_Water(Position: Vector3,Base_Offset: float = 0.0) -> bool:
	if get_tree().current_scene != Water_Scene:
		Refresh_Water_Surfaces()
	var Base: float = Position.y - Base_Offset
	for Box: AABB in Water_Surfaces:
		if Position.x < Box.position.x || Position.x > Box.end.x || Position.z < Box.position.z || Position.z > Box.end.z:
			continue
		if Base <= Box.end.y + WATER_SURFACE_TOLERANCE && Base >= Box.end.y - MAXIMUM_WATER_DEPTH:
			return true
	return false

# Reads every stage record back,treating each config section as one stage's sheet.
func Load_Stage_Records() -> void:
	var Config: ConfigFile = ConfigFile.new()
	if Config.load("user://Stage Records.cfg") != OK:
		return
	for Stage_Key: String in Config.get_sections():
		Stage_Records[Stage_Key] = {
			"Most_Enemies_Killed": int(Config.get_value(Stage_Key,"Most Enemies Killed",0)),
			"Least_Damage_Taken": int(Config.get_value(Stage_Key,"Least Damage Taken",2147483647)),
			"Lowest_Time": float(Config.get_value(Stage_Key,"Lowest Time",0.0)),
		}
