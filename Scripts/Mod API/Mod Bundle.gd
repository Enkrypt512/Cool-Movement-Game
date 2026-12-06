# ============================================================================
#  Mod Bundle
# ----------------------------------------------------------------------------
# Mod Bundle: the mods that ship inside the game, written out of the zip that sits beside them in the project.
#
# The pack holds the two tools the game ships: Tweaker, which changes any exported variable while the game runs, and Cool Movement TAS Loader, which plays .cmt files and keeps nine state slots.
#
# Neither one puts anything on the stage or changes how the game plays, so writing them out takes nothing away from the player, and either can still be switched off on the Mods screen.
#
# The pack is a zip rather than a folder of scripts because an export stores scripts as binary tokens, so the text of a .gd file cannot be read back out of a packed game, while the bytes of a zip are left exactly as they were written.
# ============================================================================

extends RefCounted
class_name MovementModBundle

static var Pack_Path: String = "res://Bundled Mods.zip"
static var Mod_Directory: String = "user://mods/"
static var Tweaker_Folder: String = "user://mods/Tweaker/"
static var Tas_Loader_Folder: String = "user://mods/Cool Movement TAS Loader/"


# Runs before the first discovery so both bundled mods are already there to be picked up,writing only the ones that are missing so a player who edits one does not find their changes overwritten on the next start.
static func Install_Default_Mods() -> bool:
	var Installed: bool = true
	if !Tweaker_Installed():
		Installed = Install_Tweaker() && Installed
	if !Tas_Loader_Installed():
		Installed = Install_TAS_Loader() && Installed
	return Installed


# Writes both bundled mods back,which is the restore used after their files have been edited or deleted;the read me comes with them,so the folder explains itself.
static func Install_Bundled_Mods() -> bool:
	return Unpack(["Tweaker","Cool Movement TAS Loader","READ ME FIRST.txt"])


# Writes just the Tweaker mod back;the read me comes with it,so the folder explains itself.
static func Install_Tweaker() -> bool:
	return Unpack(["Tweaker","READ ME FIRST.txt"])


# Writes just the TAS loader back,which is the same restore for the second tool.
static func Install_TAS_Loader() -> bool:
	return Unpack(["Cool Movement TAS Loader","READ ME FIRST.txt"])


# True when Tweaker's entry script is present on disk,which is how the loader avoids rewriting it on every start.
static func Tweaker_Installed() -> bool:
	return FileAccess.file_exists(Tweaker_Folder + "Mod.gd")


# True when the TAS loader's entry script is present on disk,on the same rule.
static func Tas_Loader_Installed() -> bool:
	return FileAccess.file_exists(Tas_Loader_Folder + "Mod.gd")


# Writes out every entry of the pack whose top level folder,or whose own name,is one of the names asked for;an entry is skipped rather than half written when anything goes wrong,so an unreadable pack leaves the mods folder as it was.
static func Unpack(Wanted: PackedStringArray) -> bool:
	var Reader: ZIPReader = ZIPReader.new()
	if Reader.open(Pack_Path) != OK:
		push_error("Mod Bundle: could not open " + Pack_Path)
		return false
	var Ok: bool = true
	for Entry: String in Reader.get_files():
		# A directory entry has nothing to write,and an entry outside the wanted folders is skipped so the pack can carry things that are not mods.
		if Entry.ends_with("/") || !Wanted.has(Entry.get_slice("/",0)):
			continue
		var Contents: PackedByteArray = Reader.read_file(Entry)
		if Contents.is_empty() || !Write_Entry(Mod_Directory + Entry,Contents):
			Ok = false
	Reader.close()
	return Ok


# Writes one file of the pack to its place on disk,making the folders above it first;false means the file could not be written,so the caller can report a half-done install.
static func Write_Entry(Path: String,Contents: PackedByteArray) -> bool:
	var Folder: String = Path.get_base_dir()
	if !DirAccess.dir_exists_absolute(Folder):
		if DirAccess.make_dir_recursive_absolute(Folder) != OK:
			return false
	var Output: FileAccess = FileAccess.open(Path,FileAccess.WRITE)
	if Output == null:
		return false
	Output.store_buffer(Contents)
	Output.close()
	return true
