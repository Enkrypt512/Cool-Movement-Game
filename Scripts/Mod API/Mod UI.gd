# ============================================================================
#  Mod UI
# ----------------------------------------------------------------------------
# Movement API mods screen: the loader itself lives in the MovementAPI autoload and runs from startup, so this screen only manages mods.
#
# Switching a mod on and off, showing what went wrong, reading the log and listing the hooks a mod can use all happen here, over the loader's public interface.
# ============================================================================

extends Control
class_name ModUI

@onready var Mods_List: VBoxContainer = $"Mod List/Mods"
@onready var Mod_List_Scroll: ScrollContainer = $"Mod List"
@onready var Back_Button: Button = $"Back"

@export var List_Rect: Rect2 = Rect2(16,72,1122,484)

@export var Text_White: Color = Color(1,1,1)
@export var Text_Dim: Color = Color(0.72,0.72,0.72)
@export var Text_Accent: Color = Color(0.55,0.8,1.0)

var Title_Label: Label
var Summary_Label: Label
var Mods_Button: Button
var Log_Button: Button
var Hooks_Button: Button
var Log_View: RichTextLabel
var Log_Scroll: ScrollContainer
var Hooks_View: VBoxContainer
var Hooks_Scroll: ScrollContainer
# Which of the three views the screen is showing,one of "Mods","Log" or "Hooks".
var Showing: String = "Mods"
# True while the mod list is being rebuilt,so a Mods_Changed arriving mid-rebuild cannot start a second one.
var Rebuilding: bool = false

# Sets up the screen's own controls and wires it to the loader,so the list is already full the first time the menu opens it.
func _ready() -> void:
	Build_Chrome()
	if !MovementAPI.Mods_Changed.is_connected(Refresh):
		MovementAPI.Mods_Changed.connect(Refresh)
	Back_Button.pressed.connect(Close)
	Refresh()


# Builds the whole screen in code:the title and summary labels,the log and hook panes,and the row of action buttons at the bottom.
func Build_Chrome() -> void:
	Title_Label = Label.new()
	Title_Label.text = "Movement API"
	Title_Label.add_theme_font_size_override("font_size",24)
	Title_Label.add_theme_color_override("font_color",Text_White)
	Title_Label.position = Vector2(16,10)
	add_child(Title_Label)

	Summary_Label = Label.new()
	Summary_Label.add_theme_color_override("font_color",Text_Dim)
	Summary_Label.position = Vector2(16,44)
	Summary_Label.size = Vector2(900,20)
	add_child(Summary_Label)

	# Log and hook reference,built here and swapped with the mod list.
	Log_Scroll = ScrollContainer.new()
	Log_Scroll.position = List_Rect.position
	Log_Scroll.size = List_Rect.size
	Log_Scroll.visible = false
	add_child(Log_Scroll)
	Log_View = RichTextLabel.new()
	Log_View.bbcode_enabled = true
	Log_View.fit_content = true
	Log_View.scroll_active = true
	Log_View.custom_minimum_size = Vector2(List_Rect.size.x - 16,0)
	Log_View.add_theme_color_override("default_color",Text_White)
	Log_View.add_theme_font_size_override("normal_font_size",12)
	Log_Scroll.add_child(Log_View)

	Hooks_Scroll = ScrollContainer.new()
	Hooks_Scroll.position = List_Rect.position
	Hooks_Scroll.size = List_Rect.size
	Hooks_Scroll.visible = false
	add_child(Hooks_Scroll)
	Hooks_View = VBoxContainer.new()
	Hooks_View.custom_minimum_size = Vector2(List_Rect.size.x - 16,0)
	Hooks_View.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Hooks_Scroll.add_child(Hooks_View)
	Build_Hook_Reference()

	Mods_Button = Make_Button("Mods",Vector2(16,600),60,"Show The Installed Mods")
	Mods_Button.pressed.connect(func(): Set_View("Mods"))
	Log_Button = Make_Button("Log",Vector2(92,600),55,"Show The Movement API Log")
	Log_Button.pressed.connect(func(): Set_View("Log"))
	Hooks_Button = Make_Button("Hooks",Vector2(163,600),65,"List Every Hook A Mod Can Use")
	Hooks_Button.pressed.connect(func(): Set_View("Hooks"))
	Make_Button("Rescan",Vector2(244,600),75,"Read The Mods Folder Again").pressed.connect(Rescan)
	Make_Button("Reload All",Vector2(335,600),105,"Unload Every Mod And Load Them All Again").pressed.connect(Reload)
	Make_Button("Open Folder",Vector2(456,600),115,"Open The Mods Folder").pressed.connect(Open_Mods_Folder)
	Make_Button("Restore Bundled Mods",Vector2(587,600),175,"Write The Bundled Mods Back Out,To Undo Changes Made To Their Files").pressed.connect(Install_Bundled_Mods)


# Makes one of the screen's styled buttons at a fixed spot,so all of them share the same look without a scene file.
func Make_Button(Text: String,Position: Vector2,Width: int,Tooltip: String) -> Button:
	var New_Button: Button = Button.new()
	New_Button.text = Text
	New_Button.tooltip_text = Tooltip
	New_Button.position = Position
	New_Button.size = Vector2(Width,48)
	New_Button.add_theme_color_override("font_color",Text_White)
	New_Button.add_theme_color_override("font_hover_color",Text_Accent)
	add_child(New_Button)
	return New_Button


# Shows one of the three panes and hides the others,refreshing the pane it just switched to so it is never stale.
func Set_View(View_Name: String) -> void:
	Showing = View_Name
	Mod_List_Scroll.visible = View_Name == "Mods"
	Log_Scroll.visible = View_Name == "Log"
	Hooks_Scroll.visible = View_Name == "Hooks"
	if View_Name == "Mods":
		Refresh()
	elif View_Name == "Log":
		Refresh_Log()


# Called by the mods button on the main menu,so the list is current on arrival rather than waiting for a change.
func Open() -> void:
	visible = true
	Set_View("Mods")


# Hides the screen,which is the Back button's job and leaves the loader untouched.
func Close() -> void:
	visible = false


# Rebuilds the mod list from scratch:counts the states for the summary,then makes one panel per record;the Rebuilding flag stops a change arriving mid-rebuild from building a second list on top.
func Refresh() -> void:
	if !is_instance_valid(Mods_List) || Rebuilding:
		return
	Rebuilding = true
	# Taken off the tree before being freed rather than just freed,because Mods_Changed can arrive twice in one frame and a second list would then be built on top of the first and both would be on screen for a frame.
	for Child: Node in Mods_List.get_children():
		Mods_List.remove_child(Child)
		Child.queue_free()
	var Records: Array[ModRecord] = MovementAPI.Get_Records()
	var Loaded: int = 0
	var Failed: int = 0
	var Off: int = 0
	for Record: ModRecord in Records:
		match int(Record.Status):
			MovementAPI.Mod_Status.LOADED: Loaded += 1
			MovementAPI.Mod_Status.FAILED: Failed += 1
			MovementAPI.Mod_Status.DISABLED: Off += 1
	Summary_Label.text = "%d installed   %d loaded   %d switched off   %d failed   game version %s" % [Records.size(),Loaded,Off,Failed,MovementAPI.Game_Version]
	if Records.is_empty():
		Mods_List.add_child(Plain_Label("No mods found in " + MovementAPI.Mod_Directory,Text_White,18))
		Mods_List.add_child(Plain_Label("Put a mod folder there,each with a Mod.json and a Mod.gd. Tweaker and Cool Movement TAS Loader ship with the game and Restore Bundled Mods writes them back out if they are edited or deleted.",Text_Dim,14))
	else:
		for Record: ModRecord in Records:
			Mods_List.add_child(Build_Mod_Entry(Record))
	Rebuilding = false


# Builds one mod's row:the on/off switch,its name,version and status,then its Identifier,author,packed note,description,dependencies and any failure reason.
func Build_Mod_Entry(Record: ModRecord) -> Control:
	var Entry_Panel: PanelContainer = PanelContainer.new()
	var Row: VBoxContainer = VBoxContainer.new()
	Row.add_theme_constant_override("separation",2)
	Entry_Panel.add_child(Row)

	# Title row: the switch,then the name,version and status.
	var Header: HBoxContainer = HBoxContainer.new()
	Header.add_theme_constant_override("separation",8)
	Row.add_child(Header)

	var Toggle: CheckBox = CheckBox.new()
	Toggle.button_pressed = MovementAPI.Is_Mod_Enabled(Record.Identifier)
	Toggle.tooltip_text = "Switch " + Record.Display_Name() + " on or off"
	# Identifies the row,so the switch can be found again from outside.
	Toggle.set_meta("mod_identifier",Record.Identifier)
	Toggle.custom_minimum_size = Vector2(0,28)
	Toggle.toggled.connect(func(Is_On: bool): MovementAPI.Set_Mod_Enabled(Record.Identifier,Is_On))
	for Colour: String in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		Toggle.add_theme_color_override(Colour,Text_White)
	Header.add_child(Toggle)

	var Name_Label: Label = Label.new()
	Name_Label.text = str(Record.Display_Name())
	Name_Label.add_theme_font_size_override("font_size",18)
	Name_Label.add_theme_color_override("font_color",Text_White)
	Header.add_child(Name_Label)

	var Version_Label: Label = Label.new()
	Version_Label.text = "v" + str(Record.Version)
	Version_Label.add_theme_color_override("font_color",Text_Dim)
	Header.add_child(Version_Label)

	# The spacer pushes the status label to the right edge of the header row.
	var Spacer: Control = Control.new()
	Spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Header.add_child(Spacer)

	var Status_Label: Label = Label.new()
	Status_Label.text = MovementAPI.Get_Status_Text(Record)
	Status_Label.add_theme_color_override("font_color",MovementAPI.Get_Status_Color(Record))
	Header.add_child(Status_Label)

	# Identity line: id,author,and how it is packed.
	var Identity: String = str(Record.Identifier)
	if !str(Record.Author).is_empty():
		Identity += "   by " + str(Record.Author)
	if bool(Record.Is_Packed):
		Identity += "   packed,needs a restart to fully unload"
	Row.add_child(Plain_Label(Identity,Text_Dim,12))

	if !str(Record.Description).is_empty():
		var Description: Label = Plain_Label(str(Record.Description),Text_White,14)
		Description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Row.add_child(Description)

	if !Record.Dependencies.is_empty():
		Row.add_child(Plain_Label("Needs: " + ",".join(PackedStringArray(Record.Dependencies)),Text_Accent,12))
	if !Record.Optional_Dependencies.is_empty():
		Row.add_child(Plain_Label("Optional: " + ",".join(PackedStringArray(Record.Optional_Dependencies)),Text_Accent,12))

	if !str(Record.Status_Detail).is_empty():
		var Detail: Label = Plain_Label(str(Record.Status_Detail),MovementAPI.Get_Status_Color(Record),13)
		Detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Row.add_child(Detail)

	Row.add_child(Spacer(6))
	return Entry_Panel


# Makes a plain coloured label in one call,used heavily by the rows and the hook reference.
func Plain_Label(Text: String,Colour: Color,Size: int) -> Label:
	var New_Label: Label = Label.new()
	New_Label.text = Text
	New_Label.add_theme_color_override("font_color",Colour)
	New_Label.add_theme_font_size_override("font_size",Size)
	return New_Label


# A control of a given height,used to put vertical gaps between parts of a row.
func Spacer(Height: int) -> Control:
	var Spacer: Control = Control.new()
	Spacer.custom_minimum_size = Vector2(0,Height)
	return Spacer


# Rebuilds the log pane from the loader's newest history lines,colouring error and warning lines so they stand out,and scrolls to the bottom;TODO: the one-frame wait before scrolling works around the label not knowing its line count yet.
func Refresh_Log() -> void:
	var Lines: PackedStringArray = MovementAPI.Get_Log_Text(300)
	var Text: String = ""
	for Line: String in Lines:
		var Colour: String = "#cfcfcf"
		if Line.contains("[ERROR]"):
			Colour = "#ff7070"
		elif Line.contains("[WARNING]"):
			Colour = "#ffd75f"
		Text += "[color=" + Colour + "]" + Line + "[/color]\n"
	if Text.is_empty():
		Text = "[color=#cfcfcf]Nothing logged yet.[/color]"
	Log_View.text = Text
	# Waiting a frame lets the label measure the new text,so the scroll lands on the last line rather than the old one.
	await get_tree().process_frame
	Log_View.scroll_to_line(Log_View.get_line_count() - 1)


# Fills the hook pane from the MovementHooks list,one group heading then one signature and description per hook,so a modder can read what is available without leaving the game.
func Build_Hook_Reference() -> void:
	Hooks_View.add_child(Plain_Label("Hooks a mod can override. Notification hooks do something; modifier hooks receive the current value last and return the replacement.",Text_White,14))
	Hooks_View.add_child(Spacer(8))
	var Current_Group: String = ""
	for Hook: Dictionary in MovementHooks.All():
		var Group: String = str(Hook.get("Group",""))
		# A new heading is only added when the group changes,so the list comes out grouped without needing the data in separate lists.
		if Group != Current_Group:
			Current_Group = Group
			Hooks_View.add_child(Spacer(8))
			var Group_Label: Label = Plain_Label(Group,Text_Accent,17)
			Hooks_View.add_child(Group_Label)
		var Line: HBoxContainer = HBoxContainer.new()
		Line.add_theme_constant_override("separation",6)
		var Signature: String = "On_" + str(Hook.get("Name","")) + "(" + ",".join(PackedStringArray(Hook.get("Parameters",[])))
		if bool(Hook.get("Modifies",false)):
			Signature += ") -> new value"
		else:
			Signature += ")"
		Line.add_child(Plain_Label(Signature,Text_White,12))
		Hooks_View.add_child(Line)
		var Description: Label = Plain_Label("    " + str(Hook.get("Description","")),Text_Dim,12)
		Hooks_View.add_child(Description)


# Re-reads the mods folder through the loader and shows the result,which is the button for picking up a newly added or removed mod.
func Rescan() -> void:
	MovementAPI.Rescan_Mods()
	Refresh()


# Unloads and reloads every mod through the loader,which is how an edit to a mod's own script gets picked up without restarting the game.
func Reload() -> void:
	MovementAPI.Reload_All_Mods()
	Refresh()


# Opens the mods folder in the system file manager,so a player can drop a mod in without hunting for the user data path.
func Open_Mods_Folder() -> void:
	var Folder: String = ProjectSettings.globalize_path(MovementAPI.Mod_Directory)
	if OS.has_method("shell_show_in_file_manager"):
		OS.shell_show_in_file_manager(Folder)
	elif OS.has_method("shell_open"):
		OS.shell_open(Folder)


# Writes both bundled mods back through the bundle and rescans;on failure the summary turns red and says to check the log.
func Install_Bundled_Mods() -> void:
	# Only worth offering if a folder has been emptied or edited into a state that will not load,since a fresh install already has them.
	if !MovementModBundle.Install_Bundled_Mods():
		Summary_Label.text = "Could not write the bundled mods,check the log."
		Summary_Label.add_theme_color_override("font_color",Color(1,0.5,0.5))
		return
	MovementAPI.Rescan_Mods()
	Refresh()
