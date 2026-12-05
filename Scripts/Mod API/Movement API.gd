# ============================================================================
#  Movement API
# ----------------------------------------------------------------------------
# Movement API: a mod loader for Cool Movement Game, inspired by Everest, the Celeste mod loader, driven by Bootstrap on _ready and then by per frame forwarding plus the mods menu, rescan and reload entry points.
#
# Mod folders live in "user://mods/" and two layouts are supported: a source mod folder (My Mod/) holds Mod.json, Mod.gd and Assets/, while a packed mod is a single My Mod.pck holding Mods/My Mod/Mod.json and Mod.gd inside.
#
# Source mods are read straight from user://, so switching one off and on is instant; packed mods mount into res:// and Godot cannot unmount a pack, so a packed mod can only have its code stopped, its files staying until restart.
#
# Mod.json keys, only Name and ID required: the first four show in the mods menu, Script is the entry script of a mod that runs code (Mod.gd by default) and Stage is the scene a mod adds. "Dependencies" are required like ["author.lib","author.other>=2.0.0"], "Optional Dependencies" never block loading, "Minimum Game Version" refuses older builds and "Settings" are mod defaults.
# ============================================================================

extends Node

var Mod_Directory: String = "user://mods/"
var Data_Directory: String = "user://Movement API/"
var State_File: String = "user://Movement API/Mod State.cfg"
var Mod_Settings_File: String = "user://Movement API/Mod Settings.cfg"
var Log_File: String = "user://Movement API/Movement API.log"
var Manifest_File: String = "Mod.json"
var Default_Script: String = "Mod.gd"
# The two kinds a manifest can declare:a Code mod runs a script and may also carry a stage,a Stage mod is nothing but a stage;which one it is comes from the keys it gave,not from a key of its own.
var Code_Type: String = "Code"
var Stage_Type: String = "Stage"
var Packed_Extensions: PackedStringArray = [".pck",".zip"]
var Log_History_Limit: int = 400
var Log_File_Maximum_Bytes: int = 512 * 1024
var Report_Error_Limit: int = 5

# One ModRecord per Mod.json found,made in Discover_Mods;it lives in its own file so that the mods screen can name the type rather than take a Variant.
var Game_Version: String = "0.0.0"
var Records: Array[ModRecord] = []
var Loaded_Order: PackedStringArray = PackedStringArray()
var Loaded_Mods: Dictionary = {}
var Disabled_Mods: Dictionary = {}
var Reported_Mods: Dictionary = {}
var Hook_Cache: Dictionary = {}
var Optional_Warned: Dictionary = {}
var Log_History: Array[Dictionary] = []
# True once Bootstrap has finished,so callers can tell an empty list from a loader that has not started yet;TODO: nothing reads this today,the mods screen could use it to avoid drawing an empty list during the first frame.
var Ready: bool = false
# Set in _exit_tree so Unload_Mod can tell a normal switch-off,where queue_free is fine,from shutdown,where nothing will ever process the deferred free.
var Shutting_Down: bool = false

# Mods_Changed fires whenever the record list changes;Mod_Loaded and Mod_Unloaded fire with the Identifier of the one mod that went in or out,which the mods menu and other mods listen for.
signal Mods_Changed()
signal Mod_Loaded(Mod_Identifier: String)
signal Mod_Unloaded(Mod_Identifier: String)


enum Level { INFO,WARNING,ERROR }
enum Mod_Status { DISCOVERED,DISABLED,WAITING,LOADED,FAILED }

# The autoload entry point,which just hands over to Bootstrap so the whole startup order lives in one place.
func _ready() -> void:
	Bootstrap()


# Runs when the autoload leaves the tree,which is the game quitting,so every mod's On_Unload gets its turn while the tree still exists.
func _exit_tree() -> void:
	Shutting_Down = true
	Unload_All_Mods()


# Startup: makes the folders,rereads the game version,installs the bundled mods,then discovers and loads them and announces that the game has started.
func Bootstrap() -> void:
	Ensure_Directories()
	Game_Version = str(ProjectSettings.get_setting("application/config/version","0.0.0"))
	# The bundled mods go out before anything is looked for,so Tweaker and the TAS loader are on the list from the very first boot;each is only written when its folder is missing,so an edit to one is left alone.
	MovementModBundle.Install_Default_Mods()
	Discover_Mods()
	Load_Enabled_Mods()
	Connect_Scene_Tracking()
	Ready = true
	Dispatch("Game_Started",[])


# Makes the mods folder and the loader's own data folder if they are not there yet,before anything tries to list or write them.
func Ensure_Directories() -> void:
	if !DirAccess.dir_exists_absolute(Mod_Directory):
		DirAccess.make_dir_recursive_absolute(Mod_Directory)
	if !DirAccess.dir_exists_absolute(Data_Directory):
		DirAccess.make_dir_recursive_absolute(Data_Directory)


# Wander the mods folder and turn it into ModRecords:folders become source mods,packed files become packed mods,then the saved switches are read back and the list is sorted.
func Discover_Mods() -> void:
	Records.clear()
	Loaded_Order.clear()
	Loaded_Mods.clear()
	Hook_Cache.clear()
	# A rescan is a deliberate "look again",so warnings earned before it are worth saying again.
	Optional_Warned.clear()
	var Directory: DirAccess = DirAccess.open(Mod_Directory)
	if Directory == null:
		Write_Log(Level.WARNING,"Loader","Could not open " + Mod_Directory)
		return
	Directory.list_dir_begin()
	var Entry_Name: String = Directory.get_next()
	while Entry_Name != "":
		if Entry_Name != "." && Entry_Name != "..":
			if Directory.current_is_dir():
				Discover_Source_Mod(Entry_Name)
			else:
				# A loose file is only a mod if it ends in one of the packed extensions,so stray files in the folder are ignored.
				for Extension: String in Packed_Extensions:
					if Entry_Name.to_lower().ends_with(Extension):
						Discover_Packed_Mod(Entry_Name,Entry_Name.trim_suffix(Extension))
						break
		Entry_Name = Directory.get_next()
	Directory.list_dir_end()
	Load_Mod_State()
	Records.sort_custom(Compare_Records)
	Mods_Changed.emit()


# Turns a path from a manifest into one the loader can open:res:// and user:// are kept as they are,anything else is relative to the folder holding the manifest.
func Resolve_Path(Base_Path: String,Declared_Path: String) -> String:
	if Declared_Path.begins_with("res://") || Declared_Path.begins_with("user://"):
		return Declared_Path
	return Base_Path.path_join(Declared_Path)


# Resolves and checks the files a manifest points at:whatever it named has to be there,so a mod with neither a script nor a stage is failed on the script it defaulted to;Packed_File_Name only changes the wording of the reason.
func Validate_Files(Record: ModRecord,Base_Path: String,Packed_File_Name: String = "") -> void:
	var Where: String = ""
	if !Packed_File_Name.is_empty():
		Where = " inside " + Packed_File_Name
	if !Record.Script_Path.is_empty():
		Record.Script_Path = Resolve_Path(Base_Path,Record.Script_Path)
		if !FileAccess.file_exists(Record.Script_Path):
			Fail_Record(Record,"Script not found" + Where + ": " + Record.Script_Path,true)
			return
	if !Record.Stage_Path.is_empty():
		Record.Stage_Path = Resolve_Path(Base_Path,Record.Stage_Path)
		if !FileAccess.file_exists(Record.Stage_Path):
			Fail_Record(Record,"Stage not found" + Where + ": " + Record.Stage_Path,true)


# Reads one source mod folder:its manifest decides everything,the files it points at are checked on disk,and a folder without a readable manifest is recorded as failed rather than dropped.
func Discover_Source_Mod(Folder_Name: String) -> void:
	var Record: ModRecord = ModRecord.new()
	Record.Path = Mod_Directory.path_join(Folder_Name)
	Record.Is_Packed = false
	var Manifest: Variant = Read_Manifest(Record.Path.path_join(Manifest_File))
	if Manifest == null:
		Fail_Record(Record,"No readable " + Manifest_File + " in " + Folder_Name,true)
		Records.append(Record)
		return
	Apply_Manifest(Record,Manifest)
	if Record.Status == Mod_Status.FAILED:
		Records.append(Record)
		return
	Validate_Files(Record,Record.Path)
	Records.append(Record)


# Reads one packed mod:the pack has to be mounted before its manifest can be read,so failures here are about the mount,the manifest inside,or the entry script inside.
func Discover_Packed_Mod(File_Name: String,Folder_Hint: String) -> void:
	var Record: ModRecord = ModRecord.new()
	Record.Path = Mod_Directory.path_join(File_Name)
	Record.Is_Packed = true
	# A pack has to be mounted before its manifest can be read;all packs share one res:// namespace,so a packed mod should keep its manifest at res://Mods/<folder>/Mod.json,and the flat res://Mod.json is the fallback path.
	if !ProjectSettings.load_resource_pack(Record.Path,false):
		Fail_Record(Record,"Could not mount " + File_Name,true)
		Records.append(Record)
		return
	var Manifest_Path: String = "res://Mods/" + Folder_Hint + "/" + Manifest_File
	if !FileAccess.file_exists(Manifest_Path):
		Manifest_Path = "res://" + Manifest_File
	if !FileAccess.file_exists(Manifest_Path):
		Fail_Record(Record,"No " + Manifest_File + " inside " + File_Name,true)
		Records.append(Record)
		return
	var Manifest: Variant = Read_Manifest(Manifest_Path)
	if Manifest == null:
		Fail_Record(Record,"Unreadable " + Manifest_File + " inside " + File_Name,true)
		Records.append(Record)
		return
	Apply_Manifest(Record,Manifest)
	if Record.Identifier.is_empty():
		Record.Identifier = Sanitize_Identifier(Folder_Hint)
	# A relative path is relative to where the manifest turned out to live,not to the root of the pack.
	if Record.Status != Mod_Status.FAILED:
		Validate_Files(Record,Manifest_Path.get_base_dir(),File_Name)
	Records.append(Record)


# Reads a manifest file into a Dictionary,returning null and pushing a warning for a missing file,malformed JavaScript Object Notation,or a document that is not an object,so callers only have to check for null.
func Read_Manifest(Path: String) -> Variant:
	if !FileAccess.file_exists(Path):
		return null
	var File: FileAccess = FileAccess.open(Path,FileAccess.READ)
	if File == null:
		return null
	var Text: String = File.get_as_text()
	File.close()
	var Parser: JSON = JSON.new()
	if Parser.parse(Text) != OK:
		push_warning("Movement API: bad JSON in " + Path + " -> " + Parser.get_error_message())
		return null
	if typeof(Parser.data) != TYPE_DICTIONARY:
		push_warning("Movement API: " + Path + " must hold a JSON object")
		return null
	return Parser.data


# Copies a manifest's keys onto a Record,defaults the Identifier and Name when they are missing,and rejects a second mod claiming an Identifier already in the list.
func Apply_Manifest(Record: ModRecord,Manifest: Dictionary) -> void:
	Record.Name = str(Manifest.get("Name",""))
	Record.Identifier = str(Manifest.get("ID",""))
	Record.Version = str(Manifest.get("Version","0.0.0"))
	Record.Author = str(Manifest.get("Author",""))
	Record.Description = str(Manifest.get("Description",""))
	Record.Script_Path = str(Manifest.get("Script","")).strip_edges()
	Record.Stage_Path = str(Manifest.get("Stage","")).strip_edges()
	# A manifest that names neither is a code mod with the usual entry script,which is what a mod with only a Mod.gd beside it has always been;giving a Stage alone makes it a stage mod.
	if Record.Script_Path.is_empty() && Record.Stage_Path.is_empty():
		Record.Script_Path = Default_Script
	Record.Type = Code_Type if !Record.Script_Path.is_empty() else Stage_Type
	Record.Minimum_Game_Version = str(Manifest.get("Minimum Game Version",""))
	Record.Dependencies = To_String_Array(Manifest.get("Dependencies",[]))
	Record.Optional_Dependencies = To_String_Array(Manifest.get("Optional Dependencies",[]))
	Record.Metadata = Manifest.duplicate(true)
	var Declared_Settings: Variant = Manifest.get("Settings",{})
	if typeof(Declared_Settings) == TYPE_DICTIONARY:
		Record.Settings = (Declared_Settings as Dictionary).duplicate(true)
	# A manifest with no Identifier still gets one,spun out of the Name or the folder name,so every record has something to show and be depended on by.
	if Record.Identifier.is_empty():
		Record.Identifier = Sanitize_Identifier(Record.Name if !Record.Name.is_empty() else Record.Path.get_file())
	if Record.Name.is_empty():
		Record.Name = Record.Identifier
	# A duplicate Identifier is a failure rather than a rename,so two mods cannot quietly shadow one another.
	for Other: ModRecord in Records:
		if Other.Identifier == Record.Identifier:
			Fail_Record(Record,"Duplicate mod id '" + Record.Identifier + "'",false)
			return
	Record.Status = Mod_Status.DISCOVERED
	Record.Status_Detail = ""


# Turns a manifest value into a PackedStringArray,accepting either a single string or an array of values so "Dependencies": "lib" and "Dependencies": ["lib"] both work.
func To_String_Array(Value: Variant) -> PackedStringArray:
	var Out: PackedStringArray = PackedStringArray()
	if typeof(Value) == TYPE_STRING:
		Out.append(str(Value))
		return Out
	if typeof(Value) == TYPE_ARRAY:
		for Item: Variant in (Value as Array):
			Out.append(str(Item))
	return Out


# Turns a name into something safe to use as a folder name and settings section.
func Sanitize_Identifier(Text: String) -> String:
	var Out: String = Text.strip_edges().to_lower()
	var Forbidden: Array[String] = ["/","\\",":","*","?","\"","<",">","|"," ","."]
	for Character: String in Forbidden:
		Out = Out.replace(Character,"_")
	# Repeated underscores are folded into one so a name with several bad characters still reads cleanly.
	while Out.contains("__"):
		Out = Out.replace("__","_")
	Out = Out.trim_prefix("_").trim_suffix("_")
	return Out if !Out.is_empty() else "mod"


# The sort used on every rescan:by Identifier,so the order never depends on the folder listing.
func Compare_Records(Left: ModRecord,Right: ModRecord) -> bool:
	return Left.Identifier < Right.Identifier


# Marks a record failed with the reason the mods screen shows;the log line is written once per distinct reason,so repeated passes over the same broken mod do not fill the log.
func Fail_Record(Record: ModRecord,Reason: String,Retryable: bool = false) -> void:
	var Already_Failed: bool = Record.Status == Mod_Status.FAILED && Record.Status_Detail == Reason
	Record.Status = Mod_Status.FAILED
	Record.Status_Detail = Reason
	Record.Fail_Retryable = Retryable
	if !Already_Failed:
		Write_Log(Level.ERROR,Record.Identifier if !Record.Identifier.is_empty() else "Loader",Reason)


# Reads the saved switches and error counts back out of the state file,leaving both maps empty when the file or its sections are missing,which is the first-run case.
func Load_Mod_State() -> void:
	Disabled_Mods.clear()
	Reported_Mods.clear()
	var Config: ConfigFile = ConfigFile.new()
	if Config.load(State_File) != OK:
		return
	if !Config.has_section("State"):
		return
	for Key: String in Config.get_section_keys("State"):
		Disabled_Mods[Key] = bool(Config.get_value("State",Key,false))
	if Config.has_section("Reports"):
		for Key: String in Config.get_section_keys("Reports"):
			Reported_Mods[Key] = int(Config.get_value("Reports",Key,0))


# Writes the switches and error counts back to the state file so a mod left off or switched off for errors stays that way across restarts.
func Save_Mod_State() -> void:
	var Config: ConfigFile = ConfigFile.new()
	for Key: String in Disabled_Mods:
		Config.set_value("State",Key,bool(Disabled_Mods[Key]))
	for Key: String in Reported_Mods:
		Config.set_value("Reports",Key,int(Reported_Mods[Key]))
	Config.save(State_File)


# True unless the state file lists the mod as switched off,a missing entry meaning the mod is on by default.
func Is_Mod_Enabled(Mod_Identifier: String) -> bool:
	if !Disabled_Mods.has(Mod_Identifier):
		return true
	return !bool(Disabled_Mods[Mod_Identifier])


# Turns a mod on or off:switching one off also switches off anything that needs it,because those mods cannot run without it.
func Set_Mod_Enabled(Mod_Identifier: String,Enabled: bool) -> bool:
	if Get_Record(Mod_Identifier) == null:
		return false
	if Is_Mod_Enabled(Mod_Identifier) == Enabled:
		return true
	Disabled_Mods[Mod_Identifier] = !Enabled
	Save_Mod_State()
	if Enabled:
		Retry_Failed_Mods()
		Load_Enabled_Mods()
	else:
		Unload_Mod(Mod_Identifier)
		Unload_Dependents_Of(Mod_Identifier)
		# Switching a stage mod off has to take its stage out of the list now,rather than on the next rescan.
		Refresh_Custom_Stages()
	Mods_Changed.emit()
	return true


# Switches off everything that was running because it needs Mod_Identifier,repeating until nothing new is stopped so chains (C needs B,B needs A) all come down;the dependents stay enabled and just go back to waiting for their dependency.
func Unload_Dependents_Of(Mod_Identifier: String) -> void:
	var Pending: Array[String] = [Mod_Identifier]
	var Visited: Array[String] = []
	while !Pending.is_empty():
		var Current_Identifier: String = Pending.pop_back()
		for Record: ModRecord in Records:
			if Record.Status != Mod_Status.LOADED || Record.Instance == null:
				continue
			if !Depends_On(Record,Current_Identifier) || Visited.has(Record.Identifier):
				continue
			Visited.append(Record.Identifier)
			Write_Log(Level.WARNING,Record.Identifier,"Switched off because '" + Current_Identifier + "' was switched off.")
			Unload_Mod(Record.Identifier)
			Record.Status = Mod_Status.WAITING
			Record.Status_Detail = "Waiting for '" + Current_Identifier + "'."
			# The dependents are queued in turn,so a chain of three or more is followed all the way down.
			Pending.append(Record.Identifier)


# True when a record lists Mod_Identifier among its hard dependencies,unwrapping each constraint first so "author.lib>=2.0.0" still counts as the same Identifier.
func Depends_On(Record: ModRecord,Mod_Identifier: String) -> bool:
	for Constraint: String in Record.Dependencies:
		if str(MovementVersion.Parse_Constraint(Constraint).get("Identifier","")) == Mod_Identifier:
			return true
	return false


# Clears failures that a change to the mod set might have fixed,such as a dependency that has since been installed,so the retryable ones get another look.
func Retry_Failed_Mods() -> void:
	for Record: ModRecord in Records:
		if Record.Status == Mod_Status.FAILED && Record.Fail_Retryable:
			Record.Status = Mod_Status.DISCOVERED
			Record.Status_Detail = ""
			Record.Fail_Retryable = false


# Loads every switched-on mod whose dependencies are satisfied,dependencies first;already-loaded mods are left alone,so this doubles as the "switch one more mod on" path.
func Load_Enabled_Mods() -> void:
	# A record whose instance died underneath it is wound back to DISCOVERED so the sweep below can rebuild it.
	for Record: ModRecord in Records:
		if Record.Status == Mod_Status.LOADED && (Record.Instance == null || !is_instance_valid(Record.Instance)):
			Record.Status = Mod_Status.DISCOVERED
			Record.Instance = null
	# Repeating the sweep lets a mod load in the same pass as its dependency,rather than needing another full rescan.
	var Waiting_Reasons: Dictionary = {}
	for _Pass: int in range(Records.size() + 1):
		var Loadable: Array[ModRecord] = []
		Waiting_Reasons.clear()
		for Record: ModRecord in Records:
			if Record.Status == Mod_Status.LOADED:
				continue
			if Record.Status == Mod_Status.FAILED:
				continue
			if !Is_Mod_Enabled(Record.Identifier):
				Record.Status = Mod_Status.DISABLED
				Record.Status_Detail = ""
				continue
			var Verdict: Dictionary = Check_Record(Record)
			if bool(Verdict.get("Ready",false)):
				Loadable.append(Record)
			elif bool(Verdict.get("Waiting",false)):
				Waiting_Reasons[Record.Identifier] = str(Verdict.get("Reason",""))
		if Loadable.is_empty():
			break
		for Record: ModRecord in Loadable:
			Instantiate_Mod(Record)
	# Anything still waiting after the sweeps gets the reason it is waiting on,so the mods screen can say so.
	for Record: ModRecord in Records:
		if Record.Status == Mod_Status.DISCOVERED:
			Record.Status = Mod_Status.WAITING
			Record.Status_Detail = str(Waiting_Reasons.get(Record.Identifier,"waiting on another mod"))
	Rebuild_Hook_Cache()
	Report_Mismatched_Optionals()
	Refresh_Custom_Stages()
	Mods_Changed.emit()


# Decides whether a mod may load right now,returning {"Ready": bool,"Waiting": bool,"Reason": String},where Waiting means a dependency is simply not there yet and Ready means it can be built.
func Check_Record(Record: ModRecord) -> Dictionary:
	if !Record.Minimum_Game_Version.is_empty() && !MovementVersion.Is_At_Least(Game_Version,Record.Minimum_Game_Version):
		Fail_Record(Record,"Needs game version " + Record.Minimum_Game_Version + " or newer,this game is " + Game_Version)
		return {"Ready": false,"Waiting": false,"Reason": ""}
	for Constraint: String in Record.Dependencies:
		var Dependency_Identifier: String = str(MovementVersion.Parse_Constraint(Constraint).get("Identifier",""))
		var Dependency: ModRecord = Get_Record(Dependency_Identifier)
		if Dependency == null:
			Fail_Record(Record,"Missing dependency '" + Dependency_Identifier + "'",true)
			return {"Ready": false,"Waiting": false,"Reason": ""}
		if Dependency.Status == Mod_Status.FAILED:
			Fail_Record(Record,"Dependency '" + Dependency_Identifier + "' failed to load",true)
			return {"Ready": false,"Waiting": false,"Reason": ""}
		if !MovementVersion.Satisfies(Dependency.Version,Constraint):
			Fail_Record(Record,"Needs '" + Constraint + "' but found " + Dependency_Identifier + " " + Dependency.Version,true)
			return {"Ready": false,"Waiting": false,"Reason": ""}
		if Dependency.Status == Mod_Status.DISABLED:
			return {"Ready": false,"Waiting": true,"Reason": "'" + Dependency_Identifier + "' is switched off"}
		if Dependency.Status != Mod_Status.LOADED:
			return {"Ready": false,"Waiting": true,"Reason": "waiting on '" + Dependency_Identifier + "'"}
	for Constraint: String in Record.Optional_Dependencies:
		var Optional_Identifier: String = str(MovementVersion.Parse_Constraint(Constraint).get("Identifier",""))
		var Optional: ModRecord = Get_Record(Optional_Identifier)
		# An optional dependency never stops the mod loading,but when it is there and the version fits it has to go first;waiting here is the same mechanism a hard dependency uses,without the failure paths,so a missing optional is ignored.
		if Optional == null || Optional.Status == Mod_Status.DISABLED || Optional.Status == Mod_Status.FAILED:
			continue
		if !MovementVersion.Satisfies(Optional.Version,Constraint):
			continue
		if Optional.Status != Mod_Status.LOADED:
			return {"Ready": false,"Waiting": true,"Reason": "waiting on optional '" + Optional_Identifier + "'"}
	return {"Ready": true,"Waiting": false,"Reason": ""}


# Says which optional dependencies were present but the wrong version,since the mod runs anyway and this is the only hint it is running without the feature it asked for;each pair is reported once per rescan rather than on every load pass.
func Report_Mismatched_Optionals() -> void:
	for Record: ModRecord in Records:
		if Record.Status != Mod_Status.LOADED:
			continue
		for Constraint: String in Record.Optional_Dependencies:
			var Optional_Identifier: String = str(MovementVersion.Parse_Constraint(Constraint).get("Identifier",""))
			var Optional: ModRecord = Get_Record(Optional_Identifier)
			if Optional == null:
				continue
			if MovementVersion.Satisfies(Optional.Version,Constraint):
				continue
			var Pair: String = Record.Identifier + "|" + Constraint
			if Optional_Warned.has(Pair):
				continue
			Optional_Warned[Pair] = true
			Write_Log(Level.WARNING,Record.Identifier,"Optional dependency '" + Constraint + "' did not match,found " + Optional_Identifier + " " + Optional.Version + ". Running without it.")


# Marks a stage mod loaded:it has no script to run,so it only joins the load order and announces itself,which is what lets its stage show on the Custom Stages screen.
func Load_Stage_Mod(Record: ModRecord) -> void:
	Record.Status = Mod_Status.LOADED
	Record.Status_Detail = ""
	Record.Fail_Retryable = false
	Record.Error_Count = 0
	Record.Instance = null
	Loaded_Mods.erase(Record.Identifier)
	if !Loaded_Order.has(Record.Identifier):
		Loaded_Order.append(Record.Identifier)
	Write_Log(Level.INFO,Record.Identifier,"Loaded stage " + Record.Name)
	Mod_Loaded.emit(Record.Identifier)
	Dispatch("Mod_Loaded",[Record.Identifier])


# Builds one record's mod object:validates the entry script,refuses anything that will not instantiate or does not extend MovementMod,then calls On_Load;Stage mods skip to Load_Stage_Mod.
func Instantiate_Mod(Record: ModRecord) -> void:
	Record.Status_Detail = ""
	if Record.Type == Stage_Type:
		Load_Stage_Mod(Record)
		return
	if !FileAccess.file_exists(Record.Script_Path):
		Fail_Record(Record,"Script missing: " + Record.Script_Path,true)
		return
	# A script with a parse error still loads as an object,but instantiating it hangs the engine,so can_instantiate() is the check that actually matters.
	var Loaded_Script: GDScript = ResourceLoader.load(Record.Script_Path,"GDScript",ResourceLoader.CACHE_MODE_IGNORE) as GDScript
	if Loaded_Script == null:
		Fail_Record(Record,"Could not read " + Record.Script_Path,true)
		return
	if !Loaded_Script.can_instantiate():
		Fail_Record(Record,Record.Script_Path + " has a script error and cannot run",true)
		return
	var Created: Variant = Loaded_Script.new()
	if Created == null:
		Fail_Record(Record,"Entry script produced no object",true)
		return
	if !(Created is MovementMod):
		Fail_Record(Record,"Entry script has to start with 'extends MovementMod'",true)
		# A wrong-typed script can still be a Node,so it is freed here rather than left orphaned in memory.
		if Created is Node:
			(Created as Node).free()
		return
	var Mod_Instance: MovementMod = Created
	Mod_Instance.name = "Mod_" + Record.Identifier
	Mod_Instance.Mod_Identifier = Record.Identifier
	Mod_Instance.Mod_Name = Record.Name
	Mod_Instance.Mod_Version = Record.Version
	Mod_Instance.Mod_Author = Record.Author
	Mod_Instance.Mod_Description = Record.Description
	Mod_Instance.Mod_Path = Record.Path
	Mod_Instance.Mod_Is_Packed = Record.Is_Packed
	Mod_Instance.Mod_Load_Index = Loaded_Order.size()
	Mod_Instance.Metadata = Record.Metadata
	Mod_Instance.Settings = Load_Mod_Settings(Record)
	add_child(Mod_Instance)
	Record.Instance = Mod_Instance
	Record.Status = Mod_Status.LOADED
	Record.Error_Count = 0
	Record.Fail_Retryable = false
	Reported_Mods.erase(Record.Identifier)
	Loaded_Order.append(Record.Identifier)
	Loaded_Mods[Record.Identifier] = Mod_Instance
	Write_Log(Level.INFO,Record.Identifier,"Loaded " + Record.Name + " " + Record.Version)
	Mod_Loaded.emit(Record.Identifier)
	if Mod_Instance.has_method("On_Load"):
		Mod_Instance.On_Load()
	# Other mods are told after this one has finished On_Load,so their reaction sees it fully set up.
	Dispatch("Mod_Loaded",[Record.Identifier])


# Takes one mod out of the tree,after firing On_Unload and saving its settings;the record goes back to DISCOVERED so it can be rebuilt,the hook cache is refreshed and false means there was nothing to unload.
func Unload_Mod(Mod_Identifier: String) -> bool:
	var Record: ModRecord = Get_Record(Mod_Identifier)
	if Record == null:
		return false
	# A stage mod has no object to free,so it only has to leave the load order and stop offering its stage.
	if Record.Instance == null:
		if Record.Status != Mod_Status.LOADED:
			return false
		Record.Status = Mod_Status.DISCOVERED
		Record.Status_Detail = ""
		Loaded_Order.erase(Mod_Identifier)
		Loaded_Mods.erase(Mod_Identifier)
		Write_Log(Level.INFO,Mod_Identifier,"Unloaded")
		Mod_Unloaded.emit(Mod_Identifier)
		Rebuild_Hook_Cache()
		Mods_Changed.emit()
		return true
	var Mod_Instance: MovementMod = Record.Instance
	Record.Instance = null
	Record.Status = Mod_Status.DISCOVERED
	Record.Status_Detail = ""
	Loaded_Order.erase(Mod_Identifier)
	Loaded_Mods.erase(Mod_Identifier)
	if Mod_Instance.has_method("On_Unload"):
		Mod_Instance.On_Unload()
	Save_Mod_Settings(Mod_Identifier,Mod_Instance.Settings)
	Dispatch("Mod_Unloaded",[Mod_Identifier])
	# queue_free is deferred and the frame it waits for never comes once the game is quitting,which leaves the mod node alive and reported as an ObjectDB leak at exit;during shutdown it is freed here on the spot instead.
	if Shutting_Down:
		if is_instance_valid(Mod_Instance):
			Mod_Instance.free()
	else:
		Mod_Instance.queue_free()
	Write_Log(Level.INFO,Mod_Identifier,"Unloaded")
	Mod_Unloaded.emit(Mod_Identifier)
	Rebuild_Hook_Cache()
	Mods_Changed.emit()
	return true


# Hands the loaded stage mods to the game manager,which is the list the Custom Stages screen reads;there is no order key,so the list is sorted by name and then by mod id to keep it stable.
func Refresh_Custom_Stages() -> void:
	var Stages: Array = []
	for Record: ModRecord in Records:
		if Record.Status != Mod_Status.LOADED || Record.Stage_Path.is_empty():
			continue
		Stages.append({
			"Key": "custom:" + Record.Identifier,
			"Path": Record.Stage_Path,
			"Name": Record.Display_Name(),
			"Author": Record.Author,
			"Description": Record.Description,
			"Mod_Identifier": Record.Identifier,
		})
	Stages.sort_custom(Compare_Stage_Entries)
	GameManager.Set_Custom_Stages(Stages)


# Keeps the custom stage list in a fixed order:name first,then mod id,so two mods naming their stage the same still line up the same way every time.
func Compare_Stage_Entries(Left: Dictionary,Right: Dictionary) -> bool:
	var Left_Name: String = str(Left.get("Name",""))
	var Right_Name: String = str(Right.get("Name",""))
	if Left_Name != Right_Name:
		return Left_Name < Right_Name
	return str(Left.get("Mod_Identifier","")) < str(Right.get("Mod_Identifier",""))


# Unloads every loaded mod in reverse load order,so a mod is always gone before the mods it depends on,and clears the hook cache at the end.
func Unload_All_Mods() -> void:
	# Reverse load order,so a mod is always gone before the mods it depends on.
	var Reverse_Order: Array[String] = []
	for Mod_Identifier: String in Loaded_Order:
		Reverse_Order.push_front(Mod_Identifier)
	for Mod_Identifier: String in Reverse_Order:
		Unload_Mod(Mod_Identifier)
	Hook_Cache.clear()


# Reads the mod folder again from scratch and loads whatever is switched on;Mod_Loaded and Mod_Unloaded cover the change and Game_Started is not repeated.
func Rescan_Mods() -> void:
	Unload_All_Mods()
	Discover_Mods()
	Load_Enabled_Mods()


# Unloads everything and loads it all again,picking up edits to Mod.gd,which a plain rescan would not because the script is cached.
func Reload_All_Mods() -> void:
	Rescan_Mods()


# Rebuilds the hook cache that Dispatch and the modifier calls read:it stores each loaded mod under every On_ method it declares,skipping non-hooks and the duplicated declaration that get_method_list reports for an overridden hook.
func Rebuild_Hook_Cache() -> void:
	Hook_Cache.clear()
	for Mod_Identifier: String in Loaded_Order:
		var Record: ModRecord = Get_Record(Mod_Identifier)
		if Record == null || Record.Instance == null || !is_instance_valid(Record.Instance):
			continue
		# A mod that overrides a hook is reported twice by get_method_list(),once for the base declaration and once for its own,so each name is only taken once;without this an overriding hook would run twice.
		var Seen: Dictionary = {}
		for Method_Info: Dictionary in Record.Instance.get_method_list():
			var Method_Name: String = str(Method_Info.get("name",""))
			if !Method_Name.begins_with("On_") || Seen.has(Method_Name):
				continue
			Seen[Method_Name] = true
			if !Hook_Cache.has(Method_Name):
				Hook_Cache[Method_Name] = []
			(Hook_Cache[Method_Name] as Array).append(Record.Instance)


# Forwards the frame to every loaded mod that opted in with Wants_Process;the empty check keeps the cost at nothing when no mod wants per-frame work.
func _process(delta: float) -> void:
	if Loaded_Mods.is_empty():
		return
	for Mod_Identifier: String in Loaded_Order:
		var Mod_Instance: MovementMod = Loaded_Mods.get(Mod_Identifier,null)
		if Mod_Instance == null || !is_instance_valid(Mod_Instance):
			continue
		if Mod_Instance.Wants_Process:
			Mod_Instance.On_Process(delta)


# Forwards the physics frame to every loaded mod that opted in with Wants_Physics_Process,so movement mods can run alongside the player's own physics.
func _physics_process(delta: float) -> void:
	if Loaded_Mods.is_empty():
		return
	for Mod_Identifier: String in Loaded_Order:
		var Mod_Instance: MovementMod = Loaded_Mods.get(Mod_Identifier,null)
		if Mod_Instance == null || !is_instance_valid(Mod_Instance):
			continue
		if Mod_Instance.Wants_Physics_Process:
			Mod_Instance.On_Physics_Process(delta)


# Hook_Name is the part after "On_",so Dispatch("Player_Jumped",[player]) calls On_Player_Jumped(player) on every loaded mod in load order,skipping any whose object has since been freed.
func Dispatch(Hook_Name: String,Arguments: Array = []) -> void:
	if Hook_Cache.is_empty():
		return
	var Targets: Array = Hook_Cache.get("On_" + Hook_Name,[])
	for Target: Object in Targets:
		if Target is Object && !is_instance_valid(Target):
			continue
		Target.callv("On_" + Hook_Name,Arguments)


# The int modifier hook:each mod is handed the running value as its last argument and any number it returns replaces it,so several mods stack in load order.
func Modify_Int(Hook_Name: String,Current_Value: int,Arguments: Array = []) -> int:
	if Hook_Cache.is_empty():
		return Current_Value
	var Targets: Array = Hook_Cache.get("On_" + Hook_Name,[])
	if Targets.is_empty():
		return Current_Value
	var Value: int = Current_Value
	for Target: Object in Targets:
		if Target is Object && !is_instance_valid(Target):
			continue
		var Result: Variant = Target.callv("On_" + Hook_Name,Arguments + [Value])
		# Numbers are converted rather than dropped,so a mod that does "return Current * 1.5" in an int hook still works.
		if typeof(Result) == TYPE_INT || typeof(Result) == TYPE_FLOAT:
			Value = int(Result)
	return Value


# The float modifier hook,identical to Modify_Int but keeping the value a float so fractional speeds and cooldowns survive the trip through the mods.
func Modify_Float(Hook_Name: String,Current_Value: float,Arguments: Array = []) -> float:
	if Hook_Cache.is_empty():
		return Current_Value
	var Targets: Array = Hook_Cache.get("On_" + Hook_Name,[])
	if Targets.is_empty():
		return Current_Value
	var Value: float = Current_Value
	for Target: Object in Targets:
		if Target is Object && !is_instance_valid(Target):
			continue
		var Result: Variant = Target.callv("On_" + Hook_Name,Arguments + [Value])
		if typeof(Result) == TYPE_FLOAT || typeof(Result) == TYPE_INT:
			Value = float(Result)
	return Value


# The Vector3 modifier hook,used for positions and directions;a result that is not a Vector3 is ignored rather than converted,so a wrong return type leaves the value alone.
func Modify_Vector3(Hook_Name: String,Current_Value: Vector3,Arguments: Array = []) -> Vector3:
	if Hook_Cache.is_empty():
		return Current_Value
	var Targets: Array = Hook_Cache.get("On_" + Hook_Name,[])
	if Targets.is_empty():
		return Current_Value
	var Value: Vector3 = Current_Value
	for Target: Object in Targets:
		if Target is Object && !is_instance_valid(Target):
			continue
		var Result: Variant = Target.callv("On_" + Hook_Name,Arguments + [Value])
		if typeof(Result) == TYPE_VECTOR3:
			Value = Result
	return Value


# How many mods are loaded right now,a small convenience for the mods screen and for other mods checking how busy the loader is.
func Get_Loaded_Count() -> int:
	return Loaded_Order.size()


# Connects the scene-change signal once,so a rescan or reload does not stack duplicate connections and fire Scene_Loaded twice.
func Connect_Scene_Tracking() -> void:
	if !get_tree().scene_changed.is_connected(On_Scene_Changed):
		get_tree().scene_changed.connect(On_Scene_Changed)


# Deferred so current_scene already points at the new scene when Scene_Loaded is announced,rather than at the scene being replaced.
func On_Scene_Changed() -> void:
	# Deferred so current_scene already points at the new scene.
	Dispatch_Scene_Loaded.call_deferred()


# Announces Scene_Loaded with the current scene,guarded against a null scene during start-up or teardown.
func Dispatch_Scene_Loaded() -> void:
	var Scene: Node = get_tree().current_scene
	if Scene != null:
		Dispatch("Scene_Loaded",[Scene])


# Looks up a loaded mod's object by Identifier,returning null when it is missing or its node has been freed,which is what mods use to reach each other.
func Get_Mod_Instance(Mod_Identifier: String) -> MovementMod:
	var Mod_Instance: MovementMod = Loaded_Mods.get(Mod_Identifier,null)
	if Mod_Instance == null || !is_instance_valid(Mod_Instance):
		return null
	return Mod_Instance


# True when a mod with this Identifier is currently loaded,for a caller deciding whether an optional partner is available.
func Is_Mod_Loaded(Mod_Identifier: String) -> bool:
	return Get_Mod_Instance(Mod_Identifier) != null


# A copy of the loaded Identifiers so a caller cannot change the loader's own order by editing the array it is handed.
func Get_Loaded_Mod_Identifiers() -> PackedStringArray:
	return Loaded_Order.duplicate()


# Calls a method on another mod;a mod that is missing,or missing the method,is reported and skipped,which keeps optional dependencies safe to use.
func Call_Other_Mod(Caller_Identifier: String,Target_Identifier: String,Method_Name: String,Arguments: Array = []) -> Variant:
	var Target: MovementMod = Get_Mod_Instance(Target_Identifier)
	if Target == null:
		Write_Log(Level.WARNING,Caller_Identifier,"Tried to call '" + Method_Name + "' on '" + Target_Identifier + "',which is not loaded")
		return null
	if !Target.has_method(Method_Name):
		Write_Log(Level.WARNING,Caller_Identifier,"'" + Target_Identifier + "' has no method '" + Method_Name + "'")
		return null
	return Target.callv(Method_Name,Arguments)


# Counts a mod's reported error and,at the limit,switches it off for good and unloads whatever depended on it,so one broken mod cannot spam the log forever.
func Report_Mod_Error(Mod_Identifier: String,Message: String) -> void:
	var Record: ModRecord = Get_Record(Mod_Identifier)
	if Record == null:
		return
	Record.Error_Count += 1
	Reported_Mods[Mod_Identifier] = Record.Error_Count
	Save_Mod_State()
	if Record.Error_Count < Report_Error_Limit:
		return
	Write_Log(Level.ERROR,Mod_Identifier,"Reported " + str(Record.Error_Count) + " errors,switching it off.")
	Disabled_Mods[Mod_Identifier] = true
	Save_Mod_State()
	Unload_Mod(Mod_Identifier)
	Unload_Dependents_Of(Mod_Identifier)
	Record.Status = Mod_Status.DISABLED
	Record.Status_Detail = "switched off after too many errors"
	Mods_Changed.emit()


# Builds a mod's settings by starting from the defaults in its manifest and letting any values saved in the settings file override them,so an unset mod still gets its declared defaults.
func Load_Mod_Settings(Record: ModRecord) -> Dictionary:
	var Settings: Dictionary = Record.Settings.duplicate(true)
	var Config: ConfigFile = ConfigFile.new()
	if Config.load(Mod_Settings_File) == OK && Config.has_section(Record.Identifier):
		for Key: String in Config.get_section_keys(Record.Identifier):
			Settings[Key] = Config.get_value(Record.Identifier,Key)
	return Settings


# Writes one mod's settings back under its own Identifier section,so mods cannot overwrite each other's keys.
func Save_Mod_Settings(Mod_Identifier: String,Settings: Dictionary) -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load(Mod_Settings_File)
	for Key: String in Settings:
		Config.set_value(Mod_Identifier,Key,Settings[Key])
	Config.save(Mod_Settings_File)


# Writes one line to the in-memory history,the console and the log file,choosing push_error,push_warning or print by level so a problem shows up in the editor where it should.
func Write_Log(Level_Of_Message: Level,Mod_Identifier: String,Message: String) -> void:
	var Level_Text: String = ["INFO","WARNING","ERROR"][Level_Of_Message]
	var Line: String = "[" + Time.get_datetime_string_from_system() + "] [" + Level_Text + "] [" + Mod_Identifier + "] " + Message
	Log_History.append({"Level": Level_Of_Message,"Mod": Mod_Identifier,"Message": Message,"Text": Line})
	# The history is capped,so a long session cannot grow it without bound.
	while Log_History.size() > Log_History_Limit:
		Log_History.pop_front()
	if Level_Of_Message == Level.ERROR:
		push_error(Line)
	elif Level_Of_Message == Level.WARNING:
		push_warning(Line)
	else:
		print(Line)
	Append_To_Log_File(Line)


# Appends a line to the rolling log file,trimming it down to the newest entries once it grows past its limit,so the file stays small across many sessions.
func Append_To_Log_File(Line: String) -> void:
	var File: FileAccess = FileAccess.open(Log_File,FileAccess.READ_WRITE)
	if File == null:
		File = FileAccess.open(Log_File,FileAccess.WRITE)
		if File == null:
			return
	# Keep the log from growing forever.
	if File.get_length() > Log_File_Maximum_Bytes:
		File.close()
		var Trimmed: FileAccess = FileAccess.open(Log_File,FileAccess.WRITE)
		if Trimmed == null:
			return
		# Only the newest entries are kept when the file is rewritten,so the trim is a chop rather than a fresh,empty log.
		for Entry: Dictionary in Log_History.slice(maxi(0,Log_History.size() - 200)):
			Trimmed.store_line(str(Entry.get("Text","")))
		Trimmed.close()
		return
	File.seek_end()
	File.store_line(Line)
	File.close()


# The newest lines of the in-memory history,newest last,which is exactly what the mods screen's log view shows.
func Get_Log_Text(Limit: int = 200) -> PackedStringArray:
	var Lines: PackedStringArray = PackedStringArray()
	var Start: int = maxi(0,Log_History.size() - Limit)
	for Index: int in range(Start,Log_History.size()):
		Lines.append(str(Log_History[Index].get("Text","")))
	return Lines


# Finds a record by Identifier,or null when no mod claims it;the list is short so a linear walk is fine and avoids keeping a second map in step with Records.
func Get_Record(Mod_Identifier: String) -> ModRecord:
	for Record: ModRecord in Records:
		if Record.Identifier == Mod_Identifier:
			return Record
	return null


# Hands the whole record list to the mods screen so it can draw one row per mod.
func Get_Records() -> Array[ModRecord]:
	return Records


# The short human wording for a record's state,shown next to its name on the mods screen.
func Get_Status_Text(Record: ModRecord) -> String:
	match Record.Status:
		Mod_Status.LOADED: return "Loaded"
		Mod_Status.DISABLED: return "Switched off"
		Mod_Status.WAITING: return "Waiting"
		Mod_Status.FAILED: return "Failed"
	return "Not loaded"


# The colour that matches that wording,green for loaded,grey for off,amber for waiting and red for failed.
func Get_Status_Color(Record: ModRecord) -> Color:
	match Record.Status:
		Mod_Status.LOADED: return Color(0.45,1.0,0.45)
		Mod_Status.DISABLED: return Color(0.7,0.7,0.7)
		Mod_Status.WAITING: return Color(1.0,0.9,0.4)
		Mod_Status.FAILED: return Color(1.0,0.4,0.4)
	return Color.WHITE
