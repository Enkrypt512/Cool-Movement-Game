# ============================================================================
#  Localization
# ----------------------------------------------------------------------------
# Loads every language file in Assets/Languages, keeps the chosen language in the settings file and translates the game interface into it.
#
# Each language file is a JSON object holding a display name, a language code and a strings table keyed by the English text exactly as it appears in the scenes, so the interface is translated without rewriting every label: a Control entering the tree has its text, tooltip and drop down items swapped for the translation of that English text, and the English source is remembered so changing language again always starts from it.
#
#  Signals:
#   Language_Changed - emitted after the language has been switched
#
#  Useful calls:
#   Set_Language("fr") - switch language and save it
#   Translate("Settings") - translate a single string from code
#   Get_Language_Options() - the drop down entries, ordered by display name
# ============================================================================

extends Node

var Language_Directory: String = "res://Assets/Languages"
var English_Language: String = "en"
var Save_Path: String = "user://Settings.cfg"
# Metadata keys hold the English source and the last text this script wrote, so a label code has changed since is never overwritten.
var Source_Meta: String = "_localization_source"
var Applied_Meta: String = "_localization_applied"
var Source_Items_Meta: String = "_localization_source_items"
var Applied_Items_Meta: String = "_localization_applied_items"
# Language code to display name, for example "pt-BR" to "Português (Brasil)".
var Language_Names: Dictionary = {}
# Language code to a dictionary of English text and its translation.
var Translations: Dictionary = {}
var Current_Language: String = English_Language
# The pixel font shipped with the game only covers Latin, so every other language draws with one system font instead of mixing pixel letters with much larger fallback glyphs.
var UI_Font: SystemFont = null
var UI_Theme: Theme = null
# The pixel font from the project settings, loaded once so the global fallback can be put back when the interface is drawn with it.
var Pixel_Font: Font = null
# Player choice to keep the pixel font in every language, which looks consistent but leaves accented and non Latin characters to the fallback font.
var Force_Monogram_Font: bool = false
var Force_Monogram_Key: String = "Force Monogram Font"

signal Language_Changed(Language_Code: String)


# Loads the language files, restores the saved language and starts listening for nodes entering the tree, which is what gets every new screen translated.
func _ready() -> void:
	Load_Languages()
	Force_Monogram_Font = Read_Force_Monogram_Font()
	var Saved_Language: String = Read_Saved_Language()
	if !Saved_Language.is_empty() && Saved_Language != Current_Language:
		Set_Language(Saved_Language,false)
	get_tree().node_added.connect(Translate_Node)


# Reads every JSON file in the language folder. A file that cannot be parsed is skipped with a warning instead of breaking the other languages.
func Load_Languages() -> void:
	Language_Names.clear()
	Translations.clear()
	var Directory: DirAccess = DirAccess.open(Language_Directory)
	if Directory == null:
		push_warning("No language folder found at " + Language_Directory)
		return
	var File_Names: PackedStringArray = Directory.get_files()
	File_Names.sort()
	for File_Name: String in File_Names:
		if !File_Name.ends_with(".json"):
			continue
		var Path: String = Language_Directory + "/" + File_Name
		var Contents: String = FileAccess.get_file_as_string(Path)
		var Data: Variant = JSON.parse_string(Contents)
		if !(Data is Dictionary):
			push_warning("Could not read language file " + Path)
			continue
		var Code: String = str(Data.get("code",File_Name.get_basename()))
		if Code.is_empty():
			Code = File_Name.get_basename()
		Language_Names[Code] = str(Data.get("language",Code))
		Translations[Code] = Data.get("strings",{})
	# English is the source language and must always exist, even without a file, so an empty table leaves every string as it is.
	if !Translations.has(English_Language):
		Translations[English_Language] = {}


# Builds the system font and the theme that carries it, once, on first use.
func Ensure_UI_Theme() -> void:
	if UI_Theme:
		return
	UI_Font = SystemFont.new()
	UI_Font.font_names = PackedStringArray(["Segoe UI","Noto Sans","Arial","DejaVu Sans","sans-serif"])
	UI_Font.allow_system_fallback = true
	UI_Theme = Theme.new()
	UI_Theme.default_font = UI_Font


# Points the whole interface at the font that suits the language: the pixel font for English and a system font for everything else.
func Apply_UI_Font() -> void:
	var Root: Window = get_tree().root
	if Root == null:
		return
	if Current_Language == English_Language || Force_Monogram_Font:
		Root.theme = null
		# A control theme is not everything that draws text:3D name tags,damage numbers and popup windows read the global fallback font,the one the project settings fill with the pixel font,so it is put back here instead of being left on the system font.
		var Pixel: Font = Get_Pixel_Font()
		if Pixel:
			ThemeDB.fallback_font = Pixel
		return
	Ensure_UI_Theme()
	Root.theme = UI_Theme
	# The same fallback is what the text outside the control tree draws with,which is where the pixel font used to stay behind after a switch away from English.
	ThemeDB.fallback_font = UI_Font


# The pixel font shipped with the game,read from the project settings the first time it is needed.
func Get_Pixel_Font() -> Font:
	if Pixel_Font == null:
		Pixel_Font = load("res://Assets/Font/monogram.ttf") as Font
	return Pixel_Font


# Every language as code and name pairs, ordered by the name the player sees in the picker.
func Get_Language_Options() -> Array[Dictionary]:
	var Options: Array[Dictionary] = []
	for Code: String in Language_Names.keys():
		Options.append({"code": Code,"name": str(Language_Names[Code])})
	Options.sort_custom(func(A: Dictionary,B: Dictionary) -> bool:
		return str(A["name"]).naturalnocasecmp_to(str(B["name"])) < 0)
	return Options


# The display name of the current language.
func Get_Current_Language_Name() -> String:
	return str(Language_Names.get(Current_Language,Current_Language))


# Switches language, retranslates everything already on screen and, unless told otherwise, writes the choice to the settings file.
func Set_Language(Code: String,Save: bool = true) -> void:
	if !Translations.has(Code):
		Code = English_Language
	Current_Language = Code
	# The engine locale follows the choice for text shaping and any future translate calls; the files use dashes where Godot expects underscores.
	TranslationServer.set_locale(Code.replace("-","_"))
	Apply_UI_Font()
	Translate_Tree()
	Language_Changed.emit(Code)
	if Save:
		Save_Language(Code)


# Translates one string with the current language, falling back to the text it was given so a key missing from a file still reads correctly.
func Translate(Text: String) -> String:
	if Text.is_empty() || Current_Language == English_Language:
		return Text
	var Table: Dictionary = Translations.get(Current_Language,{})
	if Table.has(Text):
		return str(Table[Text])
	return Text


# Retranslates every node already in the tree, used after a switch because the node_added signal only covers nodes added later.
func Translate_Tree() -> void:
	var Root: Window = get_tree().root
	if Root:
		Translate_Branch(Root)


func Translate_Branch(Branch: Node) -> void:
	Translate_Node(Branch)
	for Child: Node in Branch.get_children():
		Translate_Branch(Child)


# Translates one node's visible text. Only Controls are touched, and a node can be excluded by setting the ignore meta on it.
func Translate_Node(Target: Node) -> void:
	if !(Target is Control):
		return
	if Target.has_meta("_localization_ignore"):
		return
	Translate_Property(Target,"text")
	Translate_Property(Target,"tooltip_text")
	if Target is LineEdit || Target is TextEdit:
		Translate_Property(Target,"placeholder_text")
	if Target is OptionButton:
		Translate_Option_Items(Target)


# Swaps a string property for its translation and remembers the English source. Text code changed after the last translation is left alone, so a live counter is never reset to a stale line.
func Translate_Property(Target: Node,Property: StringName) -> void:
	var Value: Variant = Target.get(Property)
	if Value == null || !(Value is String):
		return
	var Current: String = str(Value)
	var Sources: Dictionary = Target.get_meta(Source_Meta,{})
	var Applied: Dictionary = Target.get_meta(Applied_Meta,{})
	if !Sources.has(Property):
		Sources[Property] = Current
		Applied[Property] = Current
		Target.set_meta(Source_Meta,Sources)
		Target.set_meta(Applied_Meta,Applied)
	var Source: String = str(Sources[Property])
	if Source.is_empty():
		return
	if Current != str(Applied.get(Property,"")):
		return
	var Translated: String = Translate(Source)
	if Translated == Current:
		return
	Target.set(Property,Translated)
	Applied[Property] = Translated
	Target.set_meta(Applied_Meta,Applied)


# Translates the entries of a drop down, such as the renderer list. The source entries are remembered per item so a rebuilt list can be translated again.
func Translate_Option_Items(Drop: OptionButton) -> void:
	var Sources: Array = Drop.get_meta(Source_Items_Meta,[])
	var Applied: Array = Drop.get_meta(Applied_Items_Meta,[])
	# A list that was cleared or rebuilt no longer lines up with the remembered entries, so it starts again from whatever it holds now.
	if Sources.size() != Drop.item_count || Applied.size() != Drop.item_count:
		Sources = []
		Applied = []
		for Index: int in Drop.item_count:
			Sources.append(Drop.get_item_text(Index))
			Applied.append(Drop.get_item_text(Index))
	for Index: int in Drop.item_count:
		var Current: String = Drop.get_item_text(Index)
		var Source: String = str(Sources[Index])
		if Source.is_empty() || Current != str(Applied[Index]):
			continue
		var Translated: String = Translate(Source)
		if Translated == Current:
			continue
		Drop.set_item_text(Index,Translated)
		Applied[Index] = Translated
	Drop.set_meta(Source_Items_Meta,Sources)
	Drop.set_meta(Applied_Items_Meta,Applied)# Switches the pixel font override on or off, redraws the interface with it and stores the choice next to the language.
func Set_Force_Monogram_Font(Enabled: bool,Save: bool = true) -> void:
	Force_Monogram_Font = Enabled
	Apply_UI_Font()
	# Existing screens are walked again so every label swaps font the moment the box is ticked,rather than only the ones added afterwards.
	Translate_Tree()
	if Save:
		Save_Force_Monogram_Font(Enabled)


# True when the settings file asks for the pixel font in every language.
func Read_Force_Monogram_Font() -> bool:
	var Config: ConfigFile = ConfigFile.new()
	if Config.load(Save_Path) != OK:
		return false
	return bool(Config.get_value("Settings",Force_Monogram_Key,false))


# Writes only the font override key,reading the file first so every other setting is kept.
func Save_Force_Monogram_Font(Enabled: bool) -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load(Save_Path)
	Config.set_value("Settings",Force_Monogram_Key,Enabled)
	var Error_Code: Error = Config.save(Save_Path)
	if Error_Code != OK:
		push_warning("Failed to save the font setting. Error code: " + str(Error_Code))


# Reads the saved language from the settings file,returning a blank string when the file or the key is missing.
func Read_Saved_Language() -> String:
	var Config: ConfigFile = ConfigFile.new()
	if Config.load(Save_Path) != OK:
		return ""
	var Saved: String = str(Config.get_value("Settings","Language",English_Language))
	if !Translations.has(Saved):
		return ""
	return Saved


# Writes only the language key, reading the file first so the rest of the settings another screen owns is left untouched.
func Save_Language(Code: String) -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load(Save_Path)
	Config.set_value("Settings","Language",Code)
	var Error_Code: Error = Config.save(Save_Path)
	if Error_Code != OK:
		push_warning("Failed to save the language. Error code: " + str(Error_Code))
