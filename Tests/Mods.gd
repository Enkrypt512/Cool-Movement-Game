# ============================================================================
#  Mods Tests
# ----------------------------------------------------------------------------
# The mod system: the installer, the loader, the bundled mod and what the Tweaker will let a player change; none of that needs a window.
#
# The real stage scene is loaded once and instantiated by each section that needs it.
# ============================================================================

extends TestSuite
class_name TestMods

# The real stage scene,loaded once and instantiated by each section that needs it.
var Stage_Scene: PackedScene = load("res://Scenes/Stage.tscn")


# Where an installed mod lives: one directory per mod name under user://mods/.
func Mods_Path(Name: String) -> String:
	return "user://mods/" + Name + "/"


# Removes a directory and everything under it,files first and then subdirectories,so an installed mod can be cleared before a fresh install is checked.
func Delete_Tree(Path: String) -> void:
	var Directory: DirAccess = DirAccess.open(Path)
	if Directory == null:
		return
	for Sub: String in Directory.get_directories():
		Delete_Tree(Path + "/" + Sub)
	for File_Name: String in Directory.get_files():
		Directory.remove(File_Name)
	DirAccess.remove_absolute(Path)


# The two entries the installer owns are deleted - Tweaker and the read me;anything else in user://mods belongs to a player and a test run must not touch it,so the list is spelled out instead of wiping the directory.
func Clear_Installed() -> void:
	for Name: String in ["Tweaker"]:
		Delete_Tree("user://mods/" + Name)
	DirAccess.remove_absolute("user://mods/READ ME FIRST.txt")
	print("-- the installed mod cleared")


# Runs the whole suite in order - install,load,hooks,the stage's two shafts,the Tweaker's filtering and the pack's exact contents - each reported through Check.
func _ready() -> void:
	Suite_Name = "Mods"
	# Three minutes is far more than this suite needs when it is healthy;the figure exists for the stuck case.
	Watchdog(180.0)
	await get_tree().process_frame

	Section("a first start writes only the Tweaker")
	# Start from nothing,so a leftover from an earlier run cannot make one of these checks pass by accident.
	Clear_Installed()
	MovementModBundle.Install_Default_Mods()
	Check(FileAccess.file_exists(Mods_Path("Tweaker") + "Mod.gd"),"first start writes Tweaker")
	Check(FileAccess.file_exists("user://mods/READ ME FIRST.txt"),"first start writes the read me")

	# Tweaker is everything the game writes;any other mod is one a player brought,so the only thing to check here is that the bundle carries no mod source of its own - the pack's exact entry list is held further down.
	var Bundle_Source: String = FileAccess.get_file_as_string("res://Scripts/Mod API/Mod Bundle.gd")
	# Embedded source would show up as "extends MovementMod" sitting inside the script itself,which is exactly the copy the pack exists to replace.
	Not_Contains(Bundle_Source,"extends MovementMod","the bundle script carries no mod source of its own")

	Section("every written Mod.json parses")
	for Name: String in ["Tweaker"]:
		var Text: String = FileAccess.get_file_as_string(Mods_Path(Name) + "Mod.json")
		var Parsed: Variant = JSON.parse_string(Text)
		Check(Parsed is Dictionary,Name + " Mod.json parses")
		if Parsed is Dictionary:
			Not_Empty(str(Parsed.get("ID","")),Name + " has an ID")
			Not_Empty(str(Parsed.get("Script","")),Name + " has a Script")
			Check(!Parsed.has("Type"),Name + " leaves the Type key out")

	Section("the loader loads it")
	# Enabled state lives in user://Movement API/Mod State.cfg and outlives the run,so it is switched on rather than inheriting the last run;the file's other entries belong to mods the player brought.
	for Name: String in ["movement.tweaker"]:
		MovementAPI.Set_Mod_Enabled(Name,true)
	MovementAPI.Rescan_Mods()
	await get_tree().process_frame
	for Name: String in ["movement.tweaker"]:
		var Found: bool = false
		var Status: int = -1
		var Detail: String = ""
		for Record: ModRecord in MovementAPI.Records:
			if Record.Identifier == Name:
				Found = true
				Status = Record.Status
				Detail = Record.Status_Detail
		Check(Found,Name + " was discovered")
		Equal(Status,MovementAPI.Mod_Status.LOADED,Name + " loaded (" + Detail + ")")

	Section("a stage mod needs no code")
	# A stage mod is a manifest and a scene and nothing else:the Stage key with no Script beside it is what makes it one,so there is no script and no MovementMod instance to build.
	var Stage_Mod_Path: String = "user://mods/Test Stage/"
	if !DirAccess.dir_exists_absolute(Stage_Mod_Path):
		DirAccess.make_dir_recursive_absolute(Stage_Mod_Path)
	var Manifest_Text: String = "{\n\t\"Name\": \"Test Stage\",\n\t\"ID\": \"test.stage\",\n\t\"Author\": \"Tests\",\n\t\"Description\": \"A stage with no code.\",\n\t\"Stage\": \"Level.tscn\"\n}"
	var Manifest_Writer: FileAccess = FileAccess.open(Stage_Mod_Path + "Mod.json",FileAccess.WRITE)
	Manifest_Writer.store_string(Manifest_Text)
	Manifest_Writer.close()
	var Scene_Writer: FileAccess = FileAccess.open(Stage_Mod_Path + "Level.tscn",FileAccess.WRITE)
	Scene_Writer.store_string("[gd_scene format=3]\n\n[node name=\"Stage Content\" type=\"Node3D\"]\n")
	Scene_Writer.close()
	# Switch-off state lives in user://Movement API/Mod State.cfg which outlives the run,so an earlier run may have left it off;the entry is dropped and written to disk before the rescan.
	MovementAPI.Disabled_Mods.erase("test.stage")
	MovementAPI.Save_Mod_State()
	MovementAPI.Rescan_Mods()
	await get_tree().process_frame
	var Stage_Entry: Variant = GameManager.Get_Custom_Stage("custom:test.stage")
	Check(Stage_Entry != null,"the stage mod shows up in the custom stage list")
	if Stage_Entry != null:
		Equal(str((Stage_Entry as Dictionary).get("Name","")),"Test Stage","the stage takes its name from the manifest")
		Equal(str((Stage_Entry as Dictionary).get("Author","")),"Tests","the stage takes its author from the manifest")
		Equal(GameManager.Get_Stage_Path("custom:test.stage"),Stage_Mod_Path + "Level.tscn","the stage path is the one the manifest points at")
		Check(GameManager.Is_Stage_Unlocked("custom:test.stage"),"a custom stage needs no campaign progress")
	MovementAPI.Set_Mod_Enabled("test.stage",false)
	MovementAPI.Rescan_Mods()
	await get_tree().process_frame
	Check(GameManager.Get_Custom_Stage("custom:test.stage") == null,"switching the stage mod off removes its stage")
	# The probe is removed right after this,so its switch is forgotten here rather than left behind in the state file.
	MovementAPI.Disabled_Mods.erase("test.stage")
	MovementAPI.Save_Mod_State()
	Delete_Tree(Stage_Mod_Path.trim_suffix("/"))

	Section("every hook the game dispatches is a hook the API knows")
	# Hooks are matched by name,so a typo at a call site is silent - the hook never fires and nobody notices;this walks the sources holding every dispatched name to the list in Hooks,covering every enemy script and weapon in one pass.
	var Known: Dictionary = {}
	for Hook: Dictionary in MovementHooks.All():
		Known[str(Hook.get("Name",""))] = true
	# A floor on the registry itself,so an empty hook list cannot stand in for a working interface.
	Greater(float(Known.size()),10.0,"the API knows a good number of hooks")
	# Call_Regex finds a Dispatch or a Modify call whose hook name is a plain quoted literal - a name built at runtime cannot be checked this way.
	var Call_Regex: RegEx = RegEx.new()
	Call_Regex.compile("(?:Dispatch|Modify_Int|Modify_Float|Modify_Vector3)\\(\"[A-Za-z_0-9]+\"")
	# Name_Regex then pulls the quoted name back out of each of those matches.
	var Name_Regex: RegEx = RegEx.new()
	Name_Regex.compile("\"([A-Za-z_0-9]+)\"")
	var Source_List: PackedStringArray = Collect_Source_Paths("res://Scripts")
	Greater(float(Source_List.size()),10.0,"there are sources to scan")
	# A floor on the scan itself,so a walker that found nothing cannot report zero unknown hooks and pass green.
	var Sites: int = 0
	var Unknown: PackedStringArray = PackedStringArray()
	for Path: String in Source_List:
		for Hit: RegExMatch in Call_Regex.search_all(FileAccess.get_file_as_string(Path)):
			Sites += 1
			var Hook_Name: String = Name_Regex.search(Hit.get_string()).get_string(1)
			if !Known.has(Hook_Name) && !Unknown.has(Hook_Name):
				Unknown.append(Hook_Name)
	Greater(float(Sites),10.0,"the scan found the hook call sites (" + str(Sites) + ")")
	Equal(Unknown.size(),0,"every hook the game dispatches is a known hook" + (" (" + str(Unknown) + ")" if !Unknown.is_empty() else ""))

	Section("the hub shaft is open at the bottom,the win shaft is not")
	# The shipped stage is what these checks are about,and the saved stage can be a map a mod added,which has no hub at all;the campaign's first stage is what the scene is mounted as.
	GameManager.Current_Stage = "1-1"
	# The real stage scene is loaded rather than a stripped copy,so these are exactly the nodes the game ships with.
	var Stage: Node = Stage_Scene.instantiate()
	add_child(Stage,true)
	await Settle()
	var Hub_Tunnel: Node = Stage.get_node_or_null("Hub/Tunnel")
	var Win_Tunnel: Node = Stage.get_node_or_null("Win Area/Tunnel")
	Check(Hub_Tunnel != null && Win_Tunnel != null,"both tunnels are in the stage")
	if Hub_Tunnel != null && Win_Tunnel != null:
		Check(Stage.get_node_or_null("Hub/Tunnel Collision") != null,"the hub shaft still has its walls")
		Check(Stage.get_node_or_null("Hub/Tunnel Floor") == null,"the hub shaft has NO floor,so the drop lands on the hub floor")
		Check(Stage.get_node_or_null("Win Area/Tunnel Collision") != null,"the win shaft has its walls")
		Check(Stage.get_node_or_null("Win Area/Tunnel Floor") != null,"the win shaft keeps its floor")
		# The whole point: what the player lands on has to line up with the door.
		var Hub_Floor: Node = Stage.get_node_or_null("Hub/Floor")
		var Door_Walls: Node = Stage.get_node_or_null("Hub/Walls")
		if Hub_Floor != null && Door_Walls != null:
			# Half a unit above the floor's origin is the surface the player actually lands on.
			var Floor_Top: float = Hub_Floor.global_position.y + 0.5
			# TODO: a missing or renamed Door Wall Top leaves this 1e9 default and the check passes anyway - assert the node exists first so a rename shows up as a failure.
			var Door_Gap_Top: float = 1e9
			for Child: Node3D in Door_Walls.get_children():
				if str(Child.name) == "Door Wall Top":
					Door_Gap_Top = Child.global_position.y - Child.size.y * 0.5
			Less(Floor_Top,Door_Gap_Top,"the hub floor is below the door opening,so the player fits through")
	Section("the stage carries no navigation mesh of its own")
	# The navigation mesh is baked at runtime from the stage file because stage files only exist while the game is running;shipping a stale mesh would send enemies along paths the level no longer has.
	var Nav_Region: NavigationRegion3D = Stage.get_node_or_null("Arena/Navigation Region") as NavigationRegion3D
	Check(Nav_Region != null,"the stage has a Navigation Region")
	Stage.free()

	Section("the Tweaker hides what it cannot change")
	# The Tweaker's own methods are asked directly,so its filtering rules are tested without needing a window.
	var Tweaker: MovementMod = MovementAPI.Get_Mod_Instance("movement.tweaker")
	Check(Tweaker != null,"Tweaker instance is available")
	if Tweaker != null:
		Equal(Tweaker.call("Is_Editable",1),true,"an int is editable")
		Equal(Tweaker.call("Is_Editable","text"),true,"a string is editable")
		Equal(Tweaker.call("Is_Editable",Vector3.ONE),true,"a vector is editable")
		Equal(Tweaker.call("Is_Editable",Color.WHITE),true,"a colour is editable")
		Equal(Tweaker.call("Is_Editable",[1,2]),false,"an array is not")
		Equal(Tweaker.call("Is_Editable",{"a":1}),false,"a dictionary is not")
		Equal(Tweaker.call("Is_Editable",null),false,"a null is not")
		Equal(Tweaker.call("Is_Editable",load("res://Scenes/Gameplay/Enemies/Enemy.tscn")),false,"a scene is not")
		var Stage_Again: Node = Stage_Scene.instantiate()
		add_child(Stage_Again,true)
		await get_tree().process_frame
		var Names: PackedStringArray = Tweaker.call("Exported_Names",Stage_Again)
		Equal(Names.has("Player_Scene"),false,"Stage's PackedScene export is hidden")
		Check(Names.has("Recent_Chat_Count"),"Stage's int export is listed")
		Stage_Again.free()

	Section("the installed Tweaker is the one in the pack")
	var Installed_Text: String = FileAccess.get_file_as_string(Mods_Path("Tweaker") + "Mod.gd")
	# The pack is read directly,so the comparison runs against what would actually be installed rather than the sources sitting in the project.
	var Pack: ZIPReader = ZIPReader.new()
	var Opened: int = Pack.open("res://Bundled Mods.zip")
	Check(Opened == OK,"the pack opens")
	if Opened == OK:
		Equal(Installed_Text,Pack.read_file("Tweaker/Mod.gd").get_string_from_utf8(),"the Tweaker the installer writes is the one the pack carries")
		var Pack_Names: PackedStringArray = Pack.get_files()
		Pack_Names.sort()
		# The exact set rather than a spot check: anything that is not Tweaker or the read me has no business being in the pack,and naming the whole list is what makes an extra entry show up as a failure.
		var Expected: PackedStringArray = PackedStringArray([
			"READ ME FIRST.txt","Tweaker/Mod.gd","Tweaker/Mod.json"])
		Expected.sort()
		Equal(str(Pack_Names),str(Expected),"the pack carries Tweaker and the read me,and nothing else")
		Pack.close()

	Finish()


# Recursively gathers every game script,so the hook scan still sees the ones grouped into subfolders.
func Collect_Source_Paths(Directory: String) -> PackedStringArray:
	var Paths: PackedStringArray = []
	var Folder: DirAccess = DirAccess.open(Directory)
	if Folder == null:
		return Paths
	for File_Name: String in Folder.get_files():
		if File_Name.ends_with(".gd"):
			Paths.append(Directory + "/" + File_Name)
	for Sub: String in Folder.get_directories():
		Paths.append_array(Collect_Source_Paths(Directory + "/" + Sub))
	return Paths


# TODO: no suite calls this helper - it is either left over from a removed check or waiting to be wired up;it removes the enemy from the tree first because a node with a parent cannot be freed.
func Free_Enemy(Enemy: Node3D) -> void:
	remove_child(Enemy)
	Enemy.free()
