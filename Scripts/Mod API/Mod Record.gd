# ============================================================================
#  Mod Record
# ----------------------------------------------------------------------------
# What the loader knows about one mod it found, one per Mod.json in the mods folder whether or not it loads.
#
# Status and Status_Detail are what the mods screen shows, and it is its own class so callers can type the Record parameter.
# ============================================================================

extends RefCounted
class_name ModRecord

var Identifier: String = ""
var Name: String = ""
var Version: String = "0.0.0"
var Author: String = ""
var Description: String = ""
# "Code" runs a script,"Stage" is nothing but a stage,which is read from the keys the manifest gave:Script makes a code mod,a Stage on its own makes a stage mod.
var Type: String = ""
# The entry script a Code mod runs,resolved to an absolute path at discovery.
var Script_Path: String = ""
# The scene a Stage mod adds,or a Code mod's optional stage,resolved to an absolute path at discovery.
var Stage_Path: String = ""
var Path: String = ""
var Is_Packed: bool = false
var Dependencies: PackedStringArray = []
var Optional_Dependencies: PackedStringArray = []
var Minimum_Game_Version: String = ""
var Settings: Dictionary = {}
var Metadata: Dictionary = {}
# 0 is the loader's DISCOVERED state,which is where a record starts;the loader sets Status on every path that creates one,so this default is only a safety net.
var Status: int = 0
var Status_Detail: String = ""
var Fail_Retryable: bool = false
var Error_Count: int = 0
# The loaded MovementMod instance for this record,or null while it is switched off,waiting or failed.
var Instance: MovementMod = null


# The name to put in front of a player,falling back to the Identifier when a manifest never gave a display Name.
func Display_Name() -> String:
	return Name if !Name.is_empty() else Identifier
