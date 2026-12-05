# ============================================================================
#  Binds
# ----------------------------------------------------------------------------
# The binding screen: one row per bindable action, the keys bound to it painted on, and a remap that takes the next key or mouse button pressed.
#
# Bindings are read from and written to the [Binds] section of user://Settings.cfg. Actions are looked up by display name first and by lower case second, because the input map stores them lower case while the rows carry the pretty spelling.
#
# Closed reports whether the main menu or the settings page should come back, which is how one screen serves both entry points.
# ============================================================================

extends Control
class_name Binds

# Nodes
@onready var Binds_List: VBoxContainer = $'Binds Scroll/Binds List'
@onready var Reset_Bindings: Button = $Reset
@onready var Information_Panel: PanelContainer = $"Information Panel"
@onready var Back: Button = $Back

@export var Bind_Action_List: PackedStringArray = [
	"Forward","Backward","Left","Right","Sprint","Crouch","Jump","Dash","Freelook",
	"Grapple","Brake","Interact","Peek Left","Peek Right","Aim Down Sights","Shoot",
	"Change Gun","Throw Grenade","Throw Flashbang","Throw Smoke Grenade",
	"Exit","Chat","Show Player List","Spectate","Retry","Third Person","Fullscreen"
]
@export var Save_Path: String = "user://Settings.cfg"
# The back button's tooltip differs with where this screen was opened from,so it is not fixed in the scene:Return_To_Main_Menu_Tooltip is used from the main menu and Return_To_Settings_Tooltip from the settings page.
@export var Return_To_Main_Menu_Tooltip: String = "Takes You Back To The Main Menu"
@export var Return_To_Settings_Tooltip: String = "Takes You Back To The Settings Menu"

# Misc Variables The row button waiting for a new key,or null when nothing is being remapped;Menu reads Waiting through Remapping() so Escape is not stolen from a live remap.
var Current_Button: Button
var Binding_Rows: Array[Dictionary] = []
# True when this screen was opened from the main menu's Binds button,so leaving it goes straight back there instead of the settings screen.
var Opened_From_Main_Menu: bool = false


signal Closed(Return_To_Main_Menu: bool)

# Wires the screen up:the rows are built once,the reset and back buttons are connected and the panel asking for a key starts hidden.
func _ready() -> void:
	Create_Binding_Rows()
	Reset_Bindings.pressed.connect(Reset_Bindings_To_Default)
	Back.pressed.connect(Leave)
	Information_Panel.hide()


# True while a bind button is waiting for a key,which is how Menu knows Escape belongs to the remap rather than the screen.
func Remapping() -> bool:
	return Current_Button != null


# True when the main menu's Binds button opened this screen,rather than the Bindings button on the settings page.
func Was_Opened_From_Main_Menu() -> bool:
	return Opened_From_Main_Menu


# Opens the screen from the main menu,which is what makes leaving it come back to the main menu.
func Open_From_Main_Menu() -> void:
	Opened_From_Main_Menu = true
	Back.tooltip_text = Return_To_Main_Menu_Tooltip
	show()


# Opens the screen from the settings page,which is what makes leaving it come back to the settings screen.
func Open_From_Settings() -> void:
	Opened_From_Main_Menu = false
	Back.tooltip_text = Return_To_Settings_Tooltip
	show()


# Leaves the screen,saving the bindings first,and tells whoever is listening whether the main menu or the settings page should come back.
func Leave() -> void:
	Save_Binds()
	hide()
	Closed.emit(Opened_From_Main_Menu)


# Builds one row per bindable action:the button carries the action's name,which is how the remap knows what to rebind,and the label shows the keys currently bound to it.
func Create_Binding_Rows() -> void:
	for Action: String in Bind_Action_List:
		var Row: HBoxContainer = HBoxContainer.new()
		Row.name = Action + " Row"
		var Action_Button: Button = Button.new()
		Action_Button.name = Action
		Action_Button.text = Action
		Action_Button.custom_minimum_size = Vector2(150,32)
		Action_Button.focus_mode = Control.FOCUS_NONE
		Action_Button.pressed.connect(On_Button_Pressed.bind(Action_Button))
		var Action_Label: Label = Label.new()
		Action_Label.name = Action + " Label"
		Action_Label.custom_minimum_size = Vector2(240,28)
		Action_Label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Action_Label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Row.add_child(Action_Button)
		Row.add_child(Action_Label)
		Binds_List.add_child(Row)
		Binding_Rows.append({"button": Action_Button,"label": Action_Label})


# Refreshes every binding label from the input map.
func Update_Labels() -> void:
	for Binding_Row: Dictionary in Binding_Rows:
		Set_Label_Text(Binding_Row["label"],Binding_Row["button"].name)


# Shows the keys bound to an action on its label,or None when nothing is bound;actions are looked up under their display name and their lower case spelling because the project settings store them lower case.
func Set_Label_Text(label: Label,Action_Name: String) -> void:
	var Actual_Action: String = Action_Name
	if !InputMap.has_action(Actual_Action) && InputMap.has_action(Action_Name.to_lower()):
		Actual_Action = Action_Name.to_lower()
	var Events: Array = InputMap.action_get_events(Actual_Action)
	if !Events.is_empty():
		var Text_List: Array[String] = []
		for Event: InputEvent in Events:
			Text_List.append(Event.as_text())
		label.text = " | ".join(Text_List)
	else:
		label.text = Localization.Translate("None")


# Reloads the input map from the project settings,which is what puts every bind back to how the game ships it.
func Reset_Bindings_To_Default() -> void:
	InputMap.load_from_project_settings()
	Update_Labels()


# Empties one action's bindings and refreshes the labels so the action shows as None.
func Clear_Action_Inputs(Action_Name: String) -> void:
	InputMap.action_erase_events(Action_Name)
	Update_Labels()


# Starts a remap:the button that was pressed is remembered and the panel asking for a new key is shown.
func On_Button_Pressed(button: Button) -> void:
	Current_Button = button
	Information_Panel.show()


# Ends the remap,forgets the waiting button and refreshes every label so the new key shows up.
func Finish_Remapping() -> void:
	Current_Button = null
	Information_Panel.hide()
	Update_Labels()


# Turns the next key or mouse button into the waiting action's binding,taking it from any other action;mouse motion and gestures are ignored so the pointer does not rebind anything by moving.
func Handle_Remap_Input(Event: InputEvent) -> bool:
	if !Current_Button:
		return false
	if Event is InputEventMouseMotion || Event is InputEventPanGesture:
		return false
	var Target_Action: String = Current_Button.name
	# The buttons carry the display name while the project settings store the action lower case,so both spellings are tried.
	if !InputMap.has_action(Target_Action) && InputMap.has_action(Target_Action.to_lower()):
		Target_Action = Target_Action.to_lower()
	# A key already bound to this action just ends the remap rather than being taken away from another action.
	for Existing_Event: InputEvent in InputMap.action_get_events(Target_Action):
		if Existing_Event.is_match(Event):
			Finish_Remapping()
			return true
	for Action: String in InputMap.get_actions():
		if Action != Target_Action:
			for Action_Event: InputEvent in InputMap.action_get_events(Action):
				if Action_Event.is_match(Event):
					InputMap.action_erase_event(Action,Action_Event)
	InputMap.action_add_event(Target_Action,Event)
	Finish_Remapping()
	return true


# Writes just the Binds section of the settings file,reading the file first so the Settings section another screen owns is left untouched.
func Save_Binds() -> void:
	var Config: ConfigFile = ConfigFile.new()
	Config.load(Save_Path)
	for Action: String in Bind_Action_List:
		var Actual_Action: String = Action
		if !InputMap.has_action(Actual_Action) && InputMap.has_action(Action.to_lower()):
			Actual_Action = Action.to_lower()
		var Events: Array = InputMap.action_get_events(Actual_Action)
		Config.set_value("Binds",Action,Events)
	var error: Error = Config.save(Save_Path)
	if error != OK:
		print("Failed to save bindings. Error code: ",error)


# Reads the Binds section back into the input map,falling back to the shipped binds when the file or the section is missing;older saves that stored a single input event instead of a list are still accepted.
func Load_Binds() -> void:
	var Config: ConfigFile = ConfigFile.new()
	var error: Error = Config.load(Save_Path)
	if error != OK:
		return
	for Action: String in Bind_Action_List:
		if Config.has_section_key("Binds",Action):
			var Raw_Data: Variant = Config.get_value("Binds",Action)
			var Actual_Action: String = Action
			if !InputMap.has_action(Actual_Action) && InputMap.has_action(Action.to_lower()):
				Actual_Action = Action.to_lower()
			InputMap.action_erase_events(Actual_Action)
			if Raw_Data is Array:
				for Event: Variant in Raw_Data:
					if Event is InputEvent:
						InputMap.action_add_event(Actual_Action,Event)
			elif Raw_Data is InputEvent:
				InputMap.action_add_event(Actual_Action,Raw_Data)
	Update_Labels()
