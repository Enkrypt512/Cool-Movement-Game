# ============================================================================
#  Custom Stages
# ----------------------------------------------------------------------------
# The custom stage list: one row per stage a mod added, showing the stage's name, author, mod and description with a Play button.
#
# The rows are built in code and laid out like the bindings screen, so a new stage needs no scene edit here.
# ============================================================================

extends Control
class_name CustomStages

@onready var Stage_List: VBoxContainer = $Scroll/List
@onready var Empty_Label: Label = $Empty
@onready var Back_Button: Button = $Back
@onready var Refresh_Button: Button = $Refresh


# Wires the back and refresh buttons and leaves the list empty until the screen is opened.
func _ready() -> void:
	Back_Button.pressed.connect(Close)
	Refresh_Button.pressed.connect(On_Refresh_Pressed)
	visible = false


# Rebuilds the list from the stage registry and shows the screen on top of the stage select it lives in.
func Open() -> void:
	Refresh_List()
	visible = true


# Hides the screen,which puts the stage select underneath back in view.
func Close() -> void:
	visible = false


# Rescans the mods folder,so a stage dropped in while the game is running shows up without a restart.
func On_Refresh_Pressed() -> void:
	MovementAPI.Rescan_Mods()
	Refresh_List()


# Empties the list and builds one row per custom stage,or shows the empty text when no mod adds one.
func Refresh_List() -> void:
	for Child: Node in Stage_List.get_children():
		Child.queue_free()
	var Stages: Array = GameManager.Get_Custom_Stages()
	Empty_Label.visible = Stages.is_empty()
	for Entry: Dictionary in Stages:
		Stage_List.add_child(Build_Row(Entry))


# One stage's row:the Play button on the left,then the name,the author and mod,and the description under them.
func Build_Row(Entry: Dictionary) -> Control:
	var Row: HBoxContainer = HBoxContainer.new()
	Row.name = str(Entry.get("Key","Row"))
	# The path is the only place the actual file shows,which is what an author needs when two stages have the same name.
	Row.tooltip_text = str(Entry.get("Path",""))
	var Play_Button: Button = Button.new()
	Play_Button.name = "Play"
	Play_Button.text = Localization.Translate("Play")
	Play_Button.custom_minimum_size = Vector2(120,64)
	Play_Button.add_theme_font_size_override("font_size",24)
	Play_Button.pressed.connect(Play_Stage.bind(str(Entry.get("Key",""))))
	Row.add_child(Play_Button)
	var Text_Box: VBoxContainer = VBoxContainer.new()
	Text_Box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var Name_Label: Label = Label.new()
	Name_Label.name = "Name"
	Name_Label.text = str(Entry.get("Name",""))
	Name_Label.add_theme_font_size_override("font_size",26)
	Text_Box.add_child(Name_Label)
	var Author_Line_Text: String = Author_Line(Entry)
	if !Author_Line_Text.is_empty():
		var Author_Label: Label = Label.new()
		Author_Label.name = "Author"
		Author_Label.text = Author_Line_Text
		Author_Label.add_theme_font_size_override("font_size",18)
		Author_Label.add_theme_color_override("font_color",Color(0.7,0.7,0.7))
		Text_Box.add_child(Author_Label)
	var Description: String = str(Entry.get("Description",""))
	if !Description.is_empty():
		var Description_Label: Label = Label.new()
		Description_Label.name = "Description"
		Description_Label.text = Description
		Description_Label.add_theme_font_size_override("font_size",16)
		Description_Label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Text_Box.add_child(Description_Label)
	Row.add_child(Text_Box)
	return Row


# The line under a stage's name:who made it,or nothing at all when the manifest left the author out.
func Author_Line(Entry: Dictionary) -> String:
	var Author: String = str(Entry.get("Author",""))
	if Author.is_empty():
		return ""
	return "By " + Author


# Loads the stage the same way the campaign buttons do,so the stage scene builds its hub,arena and navigation mesh itself.
func Play_Stage(Stage_Key: String) -> void:
	if Stage_Key.is_empty():
		return
	GameManager.Current_Stage = Stage_Key
	visible = false
	LoadingScreen.Load_Scene("res://Scenes/Stage.tscn")
