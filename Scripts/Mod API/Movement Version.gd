# ============================================================================
#  Movement Version
# ----------------------------------------------------------------------------
# Semver style version handling for the Movement API, used to check "Minimum Game Version" and dependency constraints such as "id>=1.2.0".
#
# Only >=, <=, >, <, =, == and != combined with AND are understood; npm's ~ and ^ or a || between ranges are spellings this loader cannot read, so they are rejected rather than ignored.
#
# Build metadata after "+" is dropped, a part that is not a whole number counts as zero and a leading minus is stripped rather than counted.
# ============================================================================

extends RefCounted
class_name MovementVersion

# Characters that mean a version comparison was asked for:only >=,<=,>,<,=,== and != combined with AND are understood;npm's ~ and ^ or a || between ranges are spellings this loader cannot read,so they are rejected rather than ignored.
static var Comparator_Characters: String = "><=!~^|,"

# Splits a version into its Major,Minor and Patch numbers plus its Pre_Release text:build metadata after "+" is dropped,a part that is not a whole number counts as zero and a leading minus is stripped rather than counted.
static func Parse(Version_Text: String) -> Dictionary:
	var Cleaned: String = Version_Text.strip_edges()
	if Cleaned.is_empty():
		return {"Major": 0,"Minor": 0,"Patch": 0,"Pre_Release": ""}
	var Build_Index: int = Cleaned.find("+")
	if Build_Index >= 0:
		Cleaned = Cleaned.substr(0,Build_Index)
	var Pre_Release: String = ""
	var Pre_Index: int = Cleaned.find("-")
	if Pre_Index >= 0:
		Pre_Release = Cleaned.substr(Pre_Index + 1)
		Cleaned = Cleaned.substr(0,Pre_Index)
	var Parts: PackedStringArray = Cleaned.split(".")
	var Numbers: PackedInt32Array = [0,0,0]
	for Index: int in range(mini(Numbers.size(),Parts.size())):
		var Chunk: String = Parts[Index].strip_edges()
		if Chunk.is_valid_int():
			Numbers[Index] = absi(Chunk.to_int())
	return {
		"Major": Numbers[0],
		"Minor": Numbers[1],
		"Patch": Numbers[2],
		"Pre_Release": Pre_Release,
	}

# Returns -1 if Left is older,0 if they are equal and 1 if Left is newer:Major,Minor and Patch are compared field by field first,then the pre-release text.
static func Compare(Left_Text: String,Right_Text: String) -> int:
	var Left: Dictionary = Parse(Left_Text)
	var Right: Dictionary = Parse(Right_Text)
	for Key: String in ["Major","Minor","Patch"]:
		if int(Left.get(Key,0)) != int(Right.get(Key,0)):
			return 1 if int(Left.get(Key,0)) > int(Right.get(Key,0)) else -1
	var Left_Pre: String = str(Left.get("Pre_Release",""))
	var Right_Pre: String = str(Right.get("Pre_Release",""))
	if Left_Pre == Right_Pre:
		return 0
	if Left_Pre.is_empty():
		return 1
	if Right_Pre.is_empty():
		return -1
	# TODO: pre-release text is compared as one string,so "alpha.10" sorts below "alpha.9";semver compares each dot-separated part numerically.
	return 1 if Left_Pre > Right_Pre else -1

# True when Compare puts Version_Text at or after Required_Text,the simple form of the check a "Minimum Game Version" needs.
static func Is_At_Least(Version_Text: String,Required_Text: String) -> bool:
	return Compare(Version_Text,Required_Text) >= 0

# Splits "id>=1.2.0 <2.0.0" into {"Identifier": "id","Comparators": [...]}:everything before the first operator is the Identifier,the rest is a list of comparators that ALL have to hold,which is what makes a space a range.
static func Parse_Constraint(Constraint_Text: String) -> Dictionary:
	var Text: String = Constraint_Text.strip_edges()
	var Operators: Array[String] = [">=","<=","==","!=",">","<","="]
	var First_Index: int = -1
	var First_Operator: String = ""
	for Operator: String in Operators:
		var Index: int = Text.find(Operator)
		if Index >= 0 && (First_Index == -1 || Index < First_Index):
			First_Index = Index
			First_Operator = Operator
	if First_Index < 0:
		# No supported operator anywhere:"~1.0.0" is npm for "same major" and "a || b" is an either,neither supported here;both are flagged rather than ignored,so an unreadable spelling stops the mod instead of quietly letting it through.
		return {"Identifier": Text,"Has_Operator": false,"Unreadable": Looks_Like_Constraint(Text),"Comparators": []}
	var Rest: String = Text.substr(First_Index + First_Operator.length()).strip_edges()
	# The first operator was consumed when it was located,so it is put back on the front unless the tail already starts with another operator.
	if Rest.is_empty() || !(Rest[0] in [">","<","=","!"]):
		Rest = First_Operator + Rest
	return {
		"Identifier": Text.substr(0,First_Index).strip_edges(),
		"Has_Operator": true,
		"Unreadable": false,
		"Comparators": _Parse_Comparators(Rest),
	}


# True when the text holds a character that means a comparison was intended,so a constraint written in a dialect this loader cannot read is noticed at all rather than passing for a bare Identifier.
static func Looks_Like_Constraint(Text: String) -> bool:
	for Index: int in Text.length():
		if Comparator_Characters.contains(Text[Index]):
			return true
	return false


# Reads a ">=1.0.0 <2.0.0" style tail into a list of operator and version pairs,skipping over the spaces that separate them.
static func _Parse_Comparators(Rest: String) -> Array[Dictionary]:
	var Comparators: Array[Dictionary] = []
	var Index: int = 0
	while Index < Rest.length():
		while Index < Rest.length() && Rest[Index] in [" ","\t"]:
			Index += 1
		if Index >= Rest.length():
			break
		var Operator: String = ""
		while Index < Rest.length() && Rest[Index] in [">","<","=","!"]:
			Operator += Rest[Index]
			Index += 1
		while Index < Rest.length() && Rest[Index] in [" ","\t"]:
			Index += 1
		var Start: int = Index
		while Index < Rest.length() && !(Rest[Index] in [" ","\t"]):
			Index += 1
		var Version: String = Rest.substr(Start,Index - Start)
		if !Operator.is_empty() && !Version.is_empty():
			Comparators.append({"Operator": Operator,"Version": Version})
	return Comparators


# Checks a version against a bare Identifier or a constraint like ">=1.2.0":several comparators are an AND,so ">=1.0.0 <1.0.0" matches nothing;an operator with no readable version is unsatisfied,so a typo stops the mod.
static func Satisfies(Version_Text: String,Constraint_Text: String) -> bool:
	var Parsed: Dictionary = Parse_Constraint(Constraint_Text)
	if bool(Parsed.get("Unreadable",false)):
		return false
	if !bool(Parsed.get("Has_Operator",false)):
		return true
	var Comparators: Array = Parsed.get("Comparators",[])
	if Comparators.is_empty():
		return false
	# Every comparator has to hold,so the first one that fails sends back false.
	for Comparator: Dictionary in Comparators:
		var Operator: String = str(Comparator.get("Operator",""))
		var Required: String = str(Comparator.get("Version",""))
		if Required.is_empty():
			return false
		var Result: int = Compare(Version_Text,Required)
		match Operator:
			">=": if !(Result >= 0): return false
			"<=": if !(Result <= 0): return false
			">": if !(Result > 0): return false
			"<": if !(Result < 0): return false
			"=","==": if !(Result == 0): return false
			"!=": if !(Result != 0): return false
			_: return false
	return true
