# ============================================================================
#  Heads Up Display
# ----------------------------------------------------------------------------
# The player's heads up display: health and stamina bars, speedometer, crosshair, kill feed, kill counter, deaths, minimap and the multiplayer scoreboard.
#
# The crosshair and health bar follow the local player, while the kill feed and the scoreboard are filled from the Lobby state that every peer shares.
# ============================================================================

extends Control
class_name HeadsUpDisplay

# Node references resolved once when the interface enters the tree.
@onready var Player: CharacterBody3D = $".."
@onready var Health_Bar: ProgressBar = $"Health Bar"
@onready var Stamina_Bar: ProgressBar = $"Stamina Bar"
@onready var Speedometer: Label = $Speedometer
@onready var Crosshair: Sprite2D = $"Crosshair"
@onready var Kill_Feed_Label: Label = $"Kill Feed"
@onready var Kill_Counter_Label: Label = $"Kill Counter"
@onready var Deaths_Label: Label = $"Deaths"
@onready var Scoreboard_Panel: Control = $"Scoreboard"
@onready var Scoreboard_List: VBoxContainer = $"Scoreboard/VBox"
@onready var Minimap_Camera: Camera3D = $"Minimap/Minimap Viewport/Minimap Camera"
@onready var Minimap_Box: Control = $"Minimap"
@onready var Minimap_Coordinates_Label: Label = $"Minimap Coordinates"
@onready var Minimap_Labels: Array[Control] = []

@onready var Minimap_Viewport: SubViewport = $"Minimap/Minimap Viewport"

# Inspector tunables for the crosshair colours and the minimap camera.
@export var Crosshair_Fade_Speed: float = 10.0
@export var Health_Bar_Color: Color = Color(1.0,0.0,0.0,1.0)
@export var Stamina_Bar_Color: Color = Color(0.2,0.8,0.3,1.0)
@export var Minimap_Camera_Height: float = 300.0
@export var Crosshair_Ray_Length: float = 1000.0
@export var Crosshair_Enemy_Color: Color = Color(1.0,0.1,0.1,1.0)
@export var Crosshair_Default_Color: Color = Color(1.0,1.0,1.0,1.0)

# How many frames pass between minimap moves and between crosshair aims:the minimap is a slow overhead picture and the crosshair only has to keep up with the eye,so neither needs every frame.
@export var Minimap_Update_Interval: int = 4
@export var Crosshair_Update_Interval: int = 3
# The map footprint is looked up once every Bounds_Cache_Lifetime seconds instead of walking the scene tree every frame.
@export var Bounds_Cache_Lifetime: float = 1.0
# Crosshair animation state carried from one frame to the next.
var Hitmarker_Timer: float = 0.0
var Crosshair_Base_Scale: Vector2 = Vector2.ONE
var Crosshair_Target_Color: Color = Color(1.0,1.0,1.0,1.0)

var Hud_Frame: int = 0
var Cached_Map_Bounds: Rect2 = Rect2()
var Bounds_Cache_Timer: float = 0.0
# Styles the health and stamina bars,hides the multiplayer only counters when offline,connects the kill feed and collects the minimap labels once.
func _ready() -> void:
	var Style_Box: StyleBoxFlat = StyleBoxFlat.new()
	Style_Box.bg_color = Health_Bar_Color
	Health_Bar.add_theme_stylebox_override("fill",Style_Box)
	var Stamina_Style_Box: StyleBoxFlat = StyleBoxFlat.new()
	Stamina_Style_Box.bg_color = Stamina_Bar_Color
	Stamina_Bar.add_theme_stylebox_override("fill",Stamina_Style_Box)
	if Player && "Maximum_Stamina" in Player:
		Stamina_Bar.max_value = Player.Maximum_Stamina
	if Crosshair:
		Crosshair_Base_Scale = Crosshair.scale
	if Kill_Counter_Label:
		Kill_Counter_Label.visible = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	if Deaths_Label:
		Deaths_Label.visible = multiplayer.multiplayer_peer is ENetMultiplayerPeer
	Lobby.Kill_Feed_Changed.connect(Update_Kill_Feed)
	Update_Kill_Feed()
	# The direction labels are collected once here so the frame loop only toggles references it already holds.
	for Name: String in ["Minimap North","Minimap South","Minimap East","Minimap West"]:
		Minimap_Labels.append(get_node(Name) as Control)
	if Minimap_Coordinates_Label:
		Minimap_Labels.append(Minimap_Coordinates_Label)

# Updates the interface:health,speed,kills and deaths every frame while the minimap,its bounds and the crosshair aim take turns on their own intervals.
func _process(delta: float) -> void:
	Hud_Frame += 1
	Bounds_Cache_Timer = maxf(0.0,Bounds_Cache_Timer - delta)
	var Minimap_Tick: bool = Hud_Frame % maxi(1,Minimap_Update_Interval) == 0
	var Crosshair_Tick: bool = Hud_Frame % maxi(1,Crosshair_Update_Interval) == 0
	if Player && Health_Bar && "Health" in Player:
		Health_Bar.value = Player.Health
	if Player && Stamina_Bar && "Current_Stamina" in Player:
		Stamina_Bar.value = Player.Current_Stamina
	if GameManager.Speedometer:
		if "Driving" in Player && Player.Driving:
			# While driving the car's own speed is shown,falling back to the player's velocity when the car node is gone.
			var Current_Car_Node: Node = Player.Current_Car if "Current_Car" in Player else null
			if Current_Car_Node != null && is_instance_valid(Current_Car_Node) && "linear_velocity" in Current_Car_Node:
				Speedometer.text = str(round(int(Current_Car_Node.linear_velocity.length()))) + "m/s"
			else:
				Speedometer.text = str(round(int(Player.velocity.length()))) + "m/s"
		else:
			Speedometer.text = str(round(int(Player.velocity.length()))) + "m/s"
	if Kill_Counter_Label:
		# With no peer connected the local player uses the reserved host identifier.
		var Player_Identifier: int = 1
		if multiplayer.has_multiplayer_peer():
			Player_Identifier = multiplayer.get_unique_id()
		var Player_Kills_Local: int = Lobby.Player_Kills.get(Player_Identifier,0)
		Kill_Counter_Label.text = Localization.Translate("Kills:") + " " + str(Player_Kills_Local)
		if Deaths_Label:
			Deaths_Label.text = Localization.Translate("Deaths:") + " " + str(Lobby.Player_Deaths.get(Player_Identifier,0))
	if Minimap_Camera && Player && Minimap_Tick:
		# The minimap follows the game setting and hides during a stage run where the map would give the layout away.
		var Show_Minimap: bool = GameManager.Minimap && !("Stage_Mode" in Player && Player.Stage_Mode)
		if Minimap_Box && Minimap_Box.visible != Show_Minimap:
			Minimap_Box.visible = Show_Minimap
		for Label_Node: Control in Minimap_Labels:
			if Label_Node == null:
				continue
			if Label_Node.visible != Show_Minimap:
				Label_Node.visible = Show_Minimap
		# The camera is clamped to the map's footprint so it never looks past the edge of the floor.
		var Bounds: Rect2 = Get_Cached_Map_Bounds(delta)
		var Half_View: float = Minimap_Camera.size * 0.5
		var Minimum_X: float = Bounds.position.x + Half_View
		var Maximum_X: float = Bounds.end.x - Half_View
		var Minimum_Z: float = Bounds.position.y + Half_View
		var Maximum_Z: float = Bounds.end.y - Half_View
		# A map smaller than the view is centred rather than clamped,so the edges never end up inverted.
		if Minimum_X > Maximum_X:
			Minimum_X = (Bounds.position.x + Bounds.end.x) * 0.5
			Maximum_X = Minimum_X
		if Minimum_Z > Maximum_Z:
			Minimum_Z = (Bounds.position.y + Bounds.end.y) * 0.5
			Maximum_Z = Minimum_Z
		Minimap_Camera.global_position = Vector3(clampf(Player.global_position.x,Minimum_X,Maximum_X),Minimap_Camera_Height,clampf(Player.global_position.z,Minimum_Z,Maximum_Z))
		# Pointed straight down with no roll so the minimap is always a flat north up picture.
		Minimap_Camera.global_rotation = Vector3(-PI / 2.0,0.0,0.0)
		if Minimap_Coordinates_Label:
			var Position_String: String = "X: %.1f  Y: %.1f  Z: %.1f" % [Player.global_position.x,Player.global_position.y,Player.global_position.z]
			Minimap_Coordinates_Label.text = Position_String
		# The viewport is set to update once rather than always,so the overhead scene is drawn on this interval only.
		if Minimap_Viewport:
			Minimap_Viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if Crosshair:
		Crosshair.scale = Crosshair_Base_Scale
		var Aiming_At_Target: bool = false
		if Crosshair_Tick && "Camera" in Player && Player.Camera:
			var Space: PhysicsDirectSpaceState3D = Player.Camera.get_world_3d().direct_space_state
			# A ray down the camera's aim decides whether the crosshair sits on something that can be hurt.
			var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Player.Camera.global_position,Player.Camera.global_position + (-Player.Camera.global_transform.basis.z * Crosshair_Ray_Length))
			# The player's own body is excluded so point blank aim never counts as a target.
			Query.exclude = [Player]
			var Hit: Dictionary = Space.intersect_ray(Query)
			if !Hit.is_empty():
				var Body: Node3D = Hit.get("collider")
				if Body && Body != Player:
					if Body.is_in_group("Player") || Body.is_in_group("Enemy") || "Health" in Body:
						Aiming_At_Target = true
					else:
						# TODO: Enemies that are not in a group are found by matching their script path,which breaks the moment that script is renamed or moved.
						var Script_Path: String = Body.get_script().resource_path if Body.get_script() else ""
						if "Enemy" in Script_Path:
							Aiming_At_Target = true
		if Hitmarker_Timer > 0.0 || Aiming_At_Target:
			Crosshair_Target_Color = Crosshair_Enemy_Color
		else:
			Crosshair_Target_Color = Crosshair_Default_Color
		Crosshair.modulate = Crosshair.modulate.lerp(Crosshair_Target_Color,min(1.0,delta * Crosshair_Fade_Speed))
	if Hitmarker_Timer > 0.0:
		Hitmarker_Timer -= delta
	if Scoreboard_Panel:
		# Hold to show the board,only during a running match and never during a stage run.
		Scoreboard_Panel.visible = !("Stage_Mode" in Player && Player.Stage_Mode) && Input.is_action_pressed("Show Player List") && Lobby.Match_In_Progress
		if Scoreboard_Panel.visible:
			# TODO: The rows are thrown away and rebuilt every frame the board is visible;updating the existing labels would avoid the churn.
			for Child: Node in Scoreboard_List.get_children():
				if Child.name == "Scoreboard Title":
					continue
				Child.queue_free()
			for Identifier: int in Lobby.Player_Names:
				var Name: String = Lobby.Player_Names[Identifier]
				var Kills: int = Lobby.Player_Kills.get(Identifier,0)
				var Deaths: int = Lobby.Player_Deaths.get(Identifier,0)
				var Team: String
				if Lobby.Game_Mode == "FFA":
					Team = "FFA"
				else:
					Team = Lobby.Player_Teams.get(Identifier,"Blue")
				var Row: Label = Label.new()
				Row.text = "%s [%s] - Kills: %d | Deaths: %d" % [Name,Team,Kills,Deaths]
				Row.modulate = Lobby.Get_Player_Color(Identifier)
				Scoreboard_List.add_child(Row)

# The map footprint,reused until its cache runs out:the floor never moves,so walking the whole scene tree for it every frame was pure waste.
func Get_Cached_Map_Bounds(delta: float) -> Rect2:
	if Cached_Map_Bounds.size == Vector2.ZERO || Bounds_Cache_Timer <= 0.0:
		Cached_Map_Bounds = Get_Map_Bounds()
		Bounds_Cache_Timer = Bounds_Cache_Lifetime
	return Cached_Map_Bounds


# The floor's footprint in minimap coordinates used to clamp the camera,falling back to a fixed rectangle when no floor exists.
func Get_Map_Bounds() -> Rect2:
	var Scene: Node = get_tree().current_scene
	var Floor: CSGBox3D = Find_Floor(Scene) if Scene else null
	if Floor:
		var Half_X: float = Floor.size.x * 0.5
		var Half_Z: float = Floor.size.z * 0.5
		return Rect2(Vector2(Floor.global_position.x - Half_X,Floor.global_position.z - Half_Z),Vector2(Floor.size.x,Floor.size.z))
	# TODO: The fallback rectangle is fixed coordinates for one map;measure the floor instead or take the bounds from the current stage.
	return Rect2(Vector2(-464.4,-500.0),Vector2(968.0,1000.0))

# Depth first search for the floor box by name so the minimap covers the current scene rather than a fixed area.
func Find_Floor(Current: Node) -> CSGBox3D:
	if Current == null:
		return null
	if Current is CSGBox3D && Current.name == "Floor":
		return Current
	for Child: Node in Current.get_children():
		var Found: CSGBox3D = Find_Floor(Child)
		if Found:
			return Found
	return null

# Joins the kill feed entries into one label,one entry per line.
func Update_Kill_Feed() -> void:
	if Kill_Feed_Label:
		Kill_Feed_Label.text = "\n".join(Lobby.Kill_Feed)
