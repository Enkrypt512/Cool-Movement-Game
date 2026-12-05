# ============================================================================
#  Resources Tests
# ----------------------------------------------------------------------------
# Everything the game is built from: every script parses, every scene loads, builds and survives a moment of running, the autoloads are there and all manifests are readable.
#
# That catches a renamed script or a moved resource without opening the editor, and scenes that cannot be mounted on their own are listed with the reason they are left out.
# ============================================================================

extends TestSuite
class_name TestResources

# Scenes that cannot be mounted on their own in a test,each entry carrying the reason it is left out.
var Scenes_That_Need_Company: Dictionary = {
	"res://Scenes/Server.tscn": "opens a dedicated server socket",
}


# Runs every resource check in order and finishes with the exit code;the watchdog and the mod silencing come first so neither a slow scene nor a player's own mod can skew the results.
func _ready() -> void:
	Suite_Name = "Resources"
	Watchdog(300.0)
	await get_tree().process_frame
	# Every scene is mounted and run for a moment here,so a mod swapping one out from under the check would be reporting on itself.
	await Silence_Outside_Mods()
	# Something mounted below may ask which stage is current,so a real one is set before anything loads.
	GameManager.Current_Stage = "1-1"

	Section("the autoloads are all present")
	Check(GameManager != null,"GameManager is loaded")
	Check(Lobby != null,"Lobby is loaded")
	Check(MovementAPI != null,"MovementAPI is loaded")
	Check(MovementVersion != null,"MovementVersion is available as a class")

	Section("every script loads and is a real script")
	var Scripts: PackedStringArray = []
	Collect("res://Scripts",".gd",Scripts)
	# The suites themselves are resources too,so a broken helper fails here instead of in the middle of somebody's run.
	Collect("res://Tests",".gd",Scripts)
	Greater(float(Scripts.size()),0.0,"there are scripts to check")
	for Path: String in Scripts:
		var Loaded: Resource = load(Path)
		if !Check(Loaded is GDScript,Path + " loads as a script"):
			continue
		Check(!(Loaded as GDScript).get_script_method_list().is_empty(),Path.get_file() + " has functions in it")

	Section("every scene loads and builds")
	var Scenes: PackedStringArray = []
	Collect("res://Scenes",".tscn",Scenes)
	Greater(float(Scenes.size()),0.0,"there are scenes to check")
	var Built: int = 0
	for Path: String in Scenes:
		var Loaded: Resource = load(Path)
		if !Check(Loaded is PackedScene,Path + " loads as a scene"):
			continue
		var Instance: Node = (Loaded as PackedScene).instantiate()
		if Check(Instance != null,Path.get_file() + " builds"):
			Built += 1
			Instance.free()
	Equal(Built,Scenes.size(),"every scene builds (" + str(Built) + " of " + str(Scenes.size()) + ")")

	Section("every scene survives being run for a moment")
	var Ran: int = 0
	var Skipped: int = 0
	for Path: String in Scenes:
		if Scenes_That_Need_Company.has(Path):
			Skipped += 1
			continue
		var Instance: Node = await Mount(Path)
		if Instance == null:
			continue
		# Thirty physics frames is long enough for _ready and the first burst of movement to run,which is where a scene usually falls over.
		await Step(30)
		if Check(is_instance_valid(Instance),Path.get_file() + " is still alive after 30 physics frames"):
			Ran += 1
		await Drop(Instance)
	Equal(Ran + Skipped,Scenes.size(),"every scene ran (" + str(Ran) + " ran," + str(Skipped) + " skipped)")

	Section("every shipped mod manifest is readable")
	# The mods a player gets live in the pack rather than as sources in the project,so the pack is read directly: the manifests it carries are the ones that have to be right.
	var Manifests: PackedStringArray = PackedStringArray()
	var Pack: ZIPReader = ZIPReader.new()
	if Check(Pack.open("res://Bundled Mods.zip") == OK,"the pack opens"):
		for Pack_Entry: String in Pack.get_files():
			if Pack_Entry.ends_with("Mod.json"):
				Manifests.append(Pack_Entry)
		Equal(Manifests.size(),1,"the pack carries the Tweaker manifest")
		for Manifest_Entry: String in Manifests:
			var Text: String = Pack.read_file(Manifest_Entry).get_string_from_utf8()
			var Parsed: Variant = JSON.parse_string(Text)
			if !Check(Parsed is Dictionary,Manifest_Entry + " parses"):
				continue
			Not_Empty(str((Parsed as Dictionary).get("ID","")),Manifest_Entry + " has an ID")
			Not_Empty(str((Parsed as Dictionary).get("Name","")),Manifest_Entry + " has a name")
			Not_Empty(str((Parsed as Dictionary).get("Script","")),Manifest_Entry + " has a Script")
			Check(!(Parsed as Dictionary).has("Type"),Manifest_Entry + " leaves the Type key out")
		Pack.close()

	Section("no script has been left behind")
	# A script that nothing points at is either dead code or was orphaned by a rename:loading scenes catches a scene pointing at a script that is gone,so this checks the opposite direction.
	var Scripts_By_Unique_Identifier: Dictionary = {}
	for Path: String in Scripts:
		var Unique_Identifier_File: String = Path + ".uid"
		if FileAccess.file_exists(Unique_Identifier_File):
			Scripts_By_Unique_Identifier[FileAccess.get_file_as_string(Unique_Identifier_File).strip_edges()] = Path
	# A script is pointed at either by its resource path or by its unique identifier,so the pattern matches both and the uid files above translate one into the other.
	var Mention_Pattern: RegEx = RegEx.create_from_string("(res://Scripts/[^\"'\\n]*?\\.gd|uid://[a-z0-9]+)")
	var Class_Pattern: RegEx = RegEx.create_from_string("(?m)^class_name\\s")
	var Mentioned: Dictionary = {}
	# project.godot counts as a source too,because autoloads and singletons are wired up there.
	var Mention_Sources: PackedStringArray = ["res://project.godot"]
	Mention_Sources.append_array(Scenes)
	Mention_Sources.append_array(Scripts)
	for Path: String in Mention_Sources:
		for Found: RegExMatch in Mention_Pattern.search_all(FileAccess.get_file_as_string(Path)):
			var Token: String = Found.get_string(1)
			Mentioned[Scripts_By_Unique_Identifier.get(Token,Token)] = true
	var Orphans: Array[String] = []
	for Path: String in Scripts:
		if !Path.begins_with("res://Scripts/") || Mentioned.has(Path):
			continue
		# A global class is part of the public interface - other code can name it without ever writing the path down - so it cannot be called orphaned.
		if Class_Pattern.search(FileAccess.get_file_as_string(Path)) != null:
			continue
		Orphans.append(Path)
	# Each orphan is named before the count,so the failure says which script to go and look at.
	for Orphan: String in Orphans:
		print("     nothing points at " + Orphan)
	Equal(Orphans.size(),0,"every script in Scripts is pointed at by something")

	await Restore_Outside_Mods()
	Finish()


# Recursively gathers every file with the given Extension from a Directory into Result,so one walk serves the script,scene and test checks alike.
func Collect(Directory: String,Extension: String,Result: PackedStringArray) -> void:
	var Folder: DirAccess = DirAccess.open(Directory)
	if Folder == null:
		return
	for File_Name: String in Folder.get_files():
		if File_Name.ends_with(Extension):
			Result.append(Directory + "/" + File_Name)
	for Sub: String in Folder.get_directories():
		Collect(Directory + "/" + Sub,Extension,Result)
