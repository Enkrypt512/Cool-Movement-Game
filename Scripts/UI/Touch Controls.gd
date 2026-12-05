# ============================================================================
#  Touch Controls
# ----------------------------------------------------------------------------
# The on screen controls a phone or a tablet needs: a stick under the left thumb for movement and a cluster of buttons under the right thumb, all built in code so no scene edit is needed to try them.
#
# Nothing here reaches into the player. Every touch becomes a real action in the input map, so the movement and combat code reads a touch exactly the way it reads a key, and a control added later only has to name its action.
#
# The stick drives Forward, Backward, Left and Right together, which is what Input.get_axis reads; the look drag is taken by the player script from the right side of the screen, because the camera turning is not an action.
#
#  Force_Show lets the layer be opened on a desktop for testing.
# ============================================================================

extends Control
class_name TouchControls

# How far the knob travels from the centre, as a fraction of the stick's radius.
@export var Knob_Travel: float = 0.7
# How far the stick has to be pushed before it counts as a direction,so a resting thumb does not creep forward.
@export var Dead_Zone: float = 0.2
@export var Stick_Size: float = 220.0
@export var Button_Size: Vector2 = Vector2(104.0,88.0)
@export var Panel_Color: Color = Color(0.1,0.1,0.12,0.35)
@export var Knob_Color: Color = Color(0.85,0.88,0.95,0.8)

# The stick base and the knob that follows the thumb.
var Stick_Base: Panel
var Stick_Knob: Panel
# Which finger is holding the stick, or -1 while it is free;a second finger then looks around instead of dragging the stick.
var Stick_Touch_Index: int = -1
var Stick_Center: Vector2 = Vector2.ZERO

# The actions the stick is holding right now,so a direction is only sent when it actually changes.
var Held_Directions: Array[String] = []

# The buttons and the action each one holds or taps.
var Buttons: Array[Dictionary] = []


# Fills the layer with the stick and the buttons and leaves it out of the way of everything else on screen.
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Pass rather than ignore:the layer has to see the touches to run the stick,but a drag it does not claim still reaches the player,which is what turns the right side of the screen into the camera.
	mouse_filter = Control.MOUSE_FILTER_PASS
	Build_Stick()
	Build_Buttons()


# Builds the stick in the bottom left corner: a translucent base with a knob that the drag moves.
func Build_Stick() -> void:
	Stick_Base = Make_Panel(Panel_Color)
	Stick_Base.name = "Stick Base"
	Stick_Base.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	Stick_Base.offset_left = 48.0
	Stick_Base.offset_top = -Stick_Size - 48.0
	Stick_Base.offset_right = 48.0 + Stick_Size
	Stick_Base.offset_bottom = -48.0
	add_child(Stick_Base)

	Stick_Knob = Make_Panel(Knob_Color)
	Stick_Knob.name = "Stick Knob"
	var Knob_Radius: float = Stick_Size * 0.3
	Stick_Knob.anchor_left = 0.5
	Stick_Knob.anchor_top = 0.5
	Stick_Knob.anchor_right = 0.5
	Stick_Knob.anchor_bottom = 0.5
	Stick_Knob.offset_left = -Knob_Radius
	Stick_Knob.offset_top = -Knob_Radius
	Stick_Knob.offset_right = Knob_Radius
	Stick_Knob.offset_bottom = Knob_Radius
	Stick_Base.add_child(Stick_Knob)


# Builds the buttons in the bottom right corner, three to a row: the tap actions on the top row and the held actions under them,so the thumb writes movement and fire without ever leaving the cluster.
func Build_Buttons() -> void:
	var Columns: GridContainer = GridContainer.new()
	Columns.name = "Buttons"
	Columns.columns = 3
	Columns.add_theme_constant_override("h_separation",12)
	Columns.add_theme_constant_override("v_separation",12)
	Columns.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	Columns.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	Columns.grow_vertical = Control.GROW_DIRECTION_BEGIN
	Columns.offset_right = -48.0
	Columns.offset_bottom = -48.0
	add_child(Columns)

	Add_Button(Columns,"Jump","Jump",true)
	Add_Button(Columns,"Dash","Dash",true)
	Add_Button(Columns,"Crouch","Crouch",true)
	Add_Button(Columns,"Shoot","Shoot",false)
	Add_Button(Columns,"Sprint","Sprint",false)
	Add_Button(Columns,"Grenade","Throw Grenade",true)


# Adds one round-ish button to the cluster: Tap presses and releases the action on its own,while a held button keeps it down until the finger lifts,which is what automatic fire and sprinting need.
func Add_Button(Parent: Control,Label_Text: String,Action: String,Tap: bool) -> void:
	if !InputMap.has_action(Action):
		return
	var Button_Node: Button = Button.new()
	Button_Node.name = Label_Text
	Button_Node.text = Label_Text
	Button_Node.focus_mode = Control.FOCUS_NONE
	Button_Node.custom_minimum_size = Button_Size
	Button_Node.add_theme_font_size_override("font_size",18)
	Button_Node.modulate = Color(1,1,1,0.85)
	Button_Node.add_theme_stylebox_override("normal",Make_Style(Panel_Color))
	Button_Node.add_theme_stylebox_override("pressed",Make_Style(Knob_Color))
	Button_Node.add_theme_stylebox_override("hover",Make_Style(Panel_Color))
	Button_Node.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	if Tap:
		Button_Node.button_down.connect(func(): Tap_Action(Action))
	else:
		Button_Node.button_down.connect(func(): Set_Action(Action,true))
		Button_Node.button_up.connect(func(): Set_Action(Action,false))
	Parent.add_child(Button_Node)
	Buttons.append({"button": Button_Node,"action": Action,"tap": Tap})


# Makes a plain rounded panel in the given colour,which is the whole look of both the stick and the buttons.
func Make_Panel(Fill: Color) -> Panel:
	var New_Panel: Panel = Panel.new()
	New_Panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	New_Panel.add_theme_stylebox_override("panel",Make_Style(Fill))
	return New_Panel


# Builds the rounded translucent style the layer draws everything with.
func Make_Style(Fill: Color) -> StyleBoxFlat:
	var Style: StyleBoxFlat = StyleBoxFlat.new()
	Style.bg_color = Fill
	Style.set_corner_radius_all(int(minf(Button_Size.x,Button_Size.y) * 0.4))
	Style.anti_aliasing = true
	return Style


# Starts the stick when a finger lands anywhere in the left half of the screen,which is wider than the stick itself so a thumb does not have to find it exactly,and remembers that finger.
func _gui_input(Event: InputEvent) -> void:
	if Event is InputEventScreenTouch:
		if Event.pressed && Stick_Touch_Index < 0 && Event.position.x < get_viewport_rect().size.x * 0.5:
			Stick_Touch_Index = Event.index
			Stick_Center = Stick_Base.get_global_rect().get_center()
			Push_Stick(Event.position)
			accept_event()
		elif !Event.pressed && Event.index == Stick_Touch_Index:
			Stick_Touch_Index = -1
			Release_Directions()
			Stick_Knob.position = Stick_Knob.position.lerp(Vector2.ZERO,1.0)
			accept_event()
	elif Event is InputEventScreenDrag && Event.index == Stick_Touch_Index:
		Push_Stick(Event.position)
		accept_event()


# Turns one touch position into a pull on the stick: the knob is placed along the direction of the thumb and the directions past the dead zone are held,so walking and strafing come out together.
func Push_Stick(Touch_Position: Vector2) -> void:
	var Radius: float = Stick_Size * 0.5
	var Offset: Vector2 = Touch_Position - Stick_Center
	var Pull: Vector2 = Offset.limit_length(Radius) / Radius
	Stick_Knob.position = Pull * Radius * Knob_Travel
	# A pull inside the dead zone holds nothing,so a thumb resting on the stick never walks the player away.
	if Pull.length() < Dead_Zone:
		Release_Directions()
		return
	var Wanted: Array[String] = []
	if Pull.y < -Dead_Zone:
		Wanted.append("Forward")
	elif Pull.y > Dead_Zone:
		Wanted.append("Backward")
	if Pull.x < -Dead_Zone:
		Wanted.append("Left")
	elif Pull.x > Dead_Zone:
		Wanted.append("Right")
	Hold_Directions(Wanted)


# Holds exactly the directions asked for:any that are no longer wanted are released first,then the new ones are pressed.
func Hold_Directions(Wanted: Array[String]) -> void:
	for Direction: String in Held_Directions.duplicate():
		if !Wanted.has(Direction):
			Set_Action(Direction,false)
			Held_Directions.erase(Direction)
	for Direction: String in Wanted:
		if !Held_Directions.has(Direction):
			Set_Action(Direction,true)
			Held_Directions.append(Direction)


# Lets go of every direction the stick was holding,which is what happens when the thumb lifts.
func Release_Directions() -> void:
	for Direction: String in Held_Directions:
		Set_Action(Direction,false)
	Held_Directions.clear()


# Presses an action for a moment and lets it go again a tick later:is_action_just_pressed is only true for one frame,so a press and release in the same frame would be missed by jump,dash and crouch.
func Tap_Action(Action: String) -> void:
	Set_Action(Action,true)
	get_tree().create_timer(0.12,false).timeout.connect(func(): Set_Action(Action,false))


# Sends an action into the input map as though a key had produced it,which is how every control on this layer reaches the game without the player scripts knowing a touch screen exists.
func Set_Action(Action: String,Pressed: bool) -> void:
	if !InputMap.has_action(Action):
		return
	var Action_Event: InputEventAction = InputEventAction.new()
	Action_Event.action = Action
	Action_Event.pressed = Pressed
	Input.parse_input_event(Action_Event)
