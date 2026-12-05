# ============================================================================
#  Stage Select
# ----------------------------------------------------------------------------
# The stage selection panel: builds one button per stage from the saved progress and loads the one the player picks.
#
# The panel also holds the custom stage screen, built once and kept as a child so a mod's stage can be played from the same place.
# ============================================================================

extends Control
class_name StageSelect

@onready var Back_Button: Button = $Back
@onready var Custom_Stages_Button: Button = $"Custom Stages"
# The panel itself,kept as a reference so the back button can hide it from inside.
@onready var Stage_Select: Control = $"."
@onready var Stage_Grid: GridContainer = $Scroll/Grid

var Stage_Buttons: Array[Button] = []
# The custom stage screen,built once and kept as a child so it draws over the stage grid when it opens.
var Custom_Stage_Panel: CustomStages

# Hides the panel when the back button is pressed,builds the stage buttons for the current progress and adds the custom stage screen.
func _ready() -> void:
	Back_Button.pressed.connect(func(): Stage_Select.visible = false)
	Custom_Stages_Button.pressed.connect(Show_Custom_Stages)
	Build_Custom_Stages()
	Populate_Stages()


# Adds the custom stage screen over the grid and leaves it hidden until its button is pressed,so switching a mod on and opening it again shows the new stage.
func Build_Custom_Stages() -> void:
	var Panel_Scene: PackedScene = load("res://Scenes/UI/Custom Stages.tscn")
	Custom_Stage_Panel = Panel_Scene.instantiate() as CustomStages
	add_child(Custom_Stage_Panel)


# Opens the custom stage list on top of the stage grid. #TODO: the panel is rebuilt every time it opens;reusing its rows would be cheaper.
func Show_Custom_Stages() -> void:
	if Custom_Stage_Panel != null:
		Custom_Stage_Panel.Open()

# Rebuilds the stage grid from the full stage list,marking each button locked or cleared from the saved progress.
func Populate_Stages() -> void:
	for Child: Node in Stage_Grid.get_children():
		Child.queue_free()
	Stage_Buttons.clear()
	var All_Stages: Array = GameManager.Get_All_Stages()
	for Stage_Key: String in All_Stages:
		# TODO: The whole grid is rebuilt every time the panel opens;reusing the buttons and refreshing their labels would be cheaper.
		var button: Button = Button.new()
		button.name = Stage_Key
		button.text = Stage_Key
		button.custom_minimum_size = Vector2(240,60)
		button.add_theme_font_size_override("font_size",24)
		var Unlocked: bool = GameManager.Is_Stage_Unlocked(Stage_Key)
		button.disabled = !Unlocked
		# Locked stages are disabled and greyed out so the worlds have to be played through in order.
		if !Unlocked:
			button.text = Stage_Key + " [LOCKED]"
			button.modulate = Color(0.5,0.5,0.5)
		elif GameManager.Stage_Progress.get(Stage_Key,false):
			button.text = Stage_Key + " [CLEAR]"
		button.pressed.connect(On_Stage_Pressed.bind(Stage_Key))
		Stage_Grid.add_child(button)
		Stage_Buttons.append(button)

# Rebuilds the grid and opens the panel so progress changes are reflected since it was last seen.
func Show_Selection() -> void:
	Populate_Stages()
	visible = true

# Stores the chosen stage as the current one and loads the stage scene.
func On_Stage_Pressed(Stage_Key: String) -> void:
	GameManager.Current_Stage = Stage_Key
	visible = false
	LoadingScreen.Load_Scene("res://Scenes/Stage.tscn")
