#  Player
# ----------------------------------------------------------------------------
#  The player character body: handles all movement, input and combat actions.
#
#  Movement variables:
#   Current_Speed - current speed modifier
#   Walking_Speed - base walking speed
#   Sprinting_Speed - speed when sprinting
#   Crouching_Speed - speed when crouching
#   Jump_Velocity - initial jump velocity
#   Coyote_Time - grace period to jump after walking off a ledge
#   Jump_Buffer_Time - window to queue up a jump before hitting the floor
#
#  Stamina variables:
#   Maximum_Stamina / Stamina_Drain_Rate / Stamina_Regeneration_Rate - sprint energy budget,spend rate and refill rate
#   Stamina_Regeneration_Delay - pause before refilling
#   Dash_Stamina_Cost / Slide_Stamina_Drain_Rate - the lump a dash takes and the faster drain a slide runs at
#
# The player travels through portals preserving momentum and direction, and the body is the one node every weapon, grenade and heads up display element hangs off.
#
#  Modified by MovementAPI hooks: the player movement, health and damage hooks.
# ============================================================================

extends CharacterBody3D
class_name Player

# Nodes
@onready var Head: Node3D = $Neck/Head
@onready var Crouch_Detect: RayCast3D = $"Crouch Detect"
@onready var Standing_Collision_Shape: CollisionShape3D = $"Standing Collision Shape"
@onready var Crouching_Collision_Shape: CollisionShape3D = $"Crouching Collision Shape"
@onready var Neck: Node3D = $Neck
@onready var Camera: Camera3D = $Neck/Head/Eyes/Recoil/Camera
@onready var Eyes: Node3D = $Neck/Head/Eyes
@onready var Standing_Shape: MeshInstance3D = $"Standing Shape"
@onready var Crouching_Shape: MeshInstance3D = $"Crouching Shape"
@onready var Standing_Shadow: MeshInstance3D = $"Standing Shadow"
@onready var Crouching_Shadow: MeshInstance3D = $"Crouching Shadow"
@onready var Multiplayer_Synchronizer: MultiplayerSynchronizer = $Synchronizer
@onready var Speed_Lines: CanvasLayer = $"Speed Lines"
@onready var Grapple_Ray: RayCast3D = $"Neck/Head/Eyes/Recoil/Camera/Grappling/Grapple Ray"
@onready var Grapple_Rope: MeshInstance3D = $"Rope Mesh"
@onready var Grenades_Left: Label = $"Heads Up Display/Grenades Left"
@onready var Held_Grenade: Node3D = $"Neck/Head/Eyes/Recoil/Camera/Weapons/Held Grenade"
@onready var Walking_Sound_Effect_1: AudioStreamPlayer3D = $"Sound Effects/Walking/1"
@onready var Walking_Sound_Effect_2: AudioStreamPlayer3D = $"Sound Effects/Walking/2"
@onready var Walking_Sound_Effect_3: AudioStreamPlayer3D = $"Sound Effects/Walking/3"
@onready var Walking_Sound_Effect_4: AudioStreamPlayer3D = $"Sound Effects/Walking/4"
@onready var Slam_Sound_Effect: AudioStreamPlayer3D = $"Sound Effects/Slam"
@onready var Shoot_Sound_Effect: AudioStreamPlayer3D = $"Sound Effects/Shoot"
@onready var Change_Gun_Sound_Effect: AudioStreamPlayer3D = $"Sound Effects/Change Gun"
@onready var Flash_Overlay: ColorRect = $"Heads Up Display/Flash Overlay/Flashbang"
@onready var Interaction_Ray: RayCast3D = $"Interaction Ray"
@onready var Head_Ray: RayCast3D = $"Head Ray"
@onready var Body_Ray: RayCast3D = $"Body Ray"
@onready var Weapons: Node3D = $Neck/Head/Eyes/Recoil/Camera/Weapons
@onready var Third_Person_Camera: Camera3D = $"Third Person Camera"
@onready var Face: Sprite3D = $Face
@onready var Name_Tag: Label3D = $"Name Tag"
@onready var Body_Weapons: Node3D = $"Body Weapons"
@onready var Damage_Flash: ColorRect = $"Heads Up Display/Flash Overlay/Damage Flash"
@onready var Heal_Flash: ColorRect = $"Heads Up Display/Flash Overlay/Heal Flash"
@onready var Heads_Up_Display: Control = $"Heads Up Display"
@onready var Walking_Sound_Effects: Array = [
	Walking_Sound_Effect_1,
	Walking_Sound_Effect_2,
	Walking_Sound_Effect_3,
	Walking_Sound_Effect_4
]
@onready var Damage_Number: Script = preload("res://Scripts/UI/Damage Number.gd")

# Held throwable models,loaded once here instead of again on every throw.
var Grenade_Model: PackedScene = preload("res://Assets/Models/Grenade.glb")
var Smoke_Grenade_Model: PackedScene = preload("res://Assets/Models/Smoke Grenade.glb")
var Flashbang_Model: PackedScene = preload("res://Assets/Models/Flashbang.glb")

# Movement Variables
@export_group("Movement Variables")
@export var Current_Speed: float = 5.0
@export var Walking_Speed: float = 10.0
@export var Sprinting_Speed: float = 20.0
@export var Crouching_Speed: float = 5.0
@export var Jump_Velocity: float = 9.0
@export var Coyote_Time: float = 0.15
@export var Jump_Buffer_Time: float = 0.12
# How much of the chosen speed is kept while wading through water.
@export var Water_Speed_Multiplier: float = 0.001

# Third Person Camera Variables
@export_group("Third Person Camera")
@export var Third_Person_Look_Height: float = 0.6
# Offsets relative to the player, in the player's look direction (forward is -Z).
@export var Third_Person_Front_Position: Vector3 = Vector3(0,3.5,-6)
@export var Third_Person_Back_Position: Vector3 = Vector3(0,3.5,6)
# Rotation offsets in degrees, added on top of the player's facing.
@export var Third_Person_Front_Rotation: Vector3 = Vector3(0,180,0)
@export var Third_Person_Back_Rotation: Vector3 = Vector3(0,0,0)

# Slam Area Variables
@export_group("Slam Area")
@export var Slam_Area_Enabled: bool = true
@export var Slam_Area_Radius: float = 6.0
@export var Slam_Area_Damage: int = 40
@export var Slam_Area_Knockback: float = 10.0
@export var Slam_Area_Knockback_Up: float = 6.0

# Sliding Variables
@export_group("Sliding Variables")
@export var Slide_Timer_Maximum: float = 2.0
@export var Slide_Speed: int = 30
@export var Slide_Boost: float = 8.0
@export var Maximum_Chained_Speed: float = 2000000000.0
@export var Speed_Preservation: float = 0.9666
@export var Slide_Jump_Forward_Boost: float = 1.25

# Dash Variables
@export_group("Dash Variables")
@export var Dash_Timer_Maximum: float = 0.2
@export var Dash_Cooldown_Maximum: float = 1.0
@export var Dash_Speed: float = 30

# Stamina Variables
@export_group("Stamina Variables")
@export var Maximum_Stamina: float = 100.0
@export var Stamina_Drain_Rate: float = 1.0
@export var Stamina_Regeneration_Rate: float = 0.5
@export var Stamina_Regeneration_Delay: float = 1.0
# A dash and a slide are bursts,so they take a lump of stamina or drain it far faster than a sprint does.
@export var Dash_Stamina_Cost: float = 20.0
@export var Slide_Stamina_Drain_Rate: float = 25.0

# Headbobbing Variables
@export_group("Headbobbing Variables")
@export var Headbobbing_Sprinting_Speed: float = 22.0
@export var Headbobbing_Walking_Speed: float = 14.0
@export var Headbobbing_Crouching_Speed: float = 10.0
@export var Headbobbing_Sprinting_Intensity: float = 0.2
@export var Headbobbing_Walking_Intensity: float = 0.1
@export var Headbobbing_Crouching_Intensity: float = 0.05

# Grapple Variables
@export_group("Grapple Variables")
@export var Grapple_Pull_Force: float = 20.0
@export var Grapple_Rope_Slack: float = 2.0
@export var Rope_Thickness: float = 0.08
@export var Rope_Texture: Texture2D = preload("res://Assets/Textures/Rope.jpg")

# Wall Jump & Bounce Variables
@export_group("Wall Jump Variables")
@export var Wall_Jump_Velocity: float = 10.0
@export var Wall_Push_Force: float = 1.0
@export var Wall_Bounce_Force: float = 6.0
@export var Maximum_Wall_Jumps: int = 3
@export var Wall_Jump_Lock_Time: float = 0.2

# Wall Glide Variables
@export_group("Wall Glide Variables")
@export var Wall_Glide_Fall_Speed: float = -3.0
@export var Wall_Glide_Speed: float = 18.0
@export var Wall_Glide_Tilt_Angle: float = 8.0

# Grenade Variables
@export_group("Grenade Variables")
@export var Grenade: PackedScene = preload("res://Scenes/Gameplay/Weapons/Grenade.tscn")
@export var Smoke_Grenade: PackedScene = preload("res://Scenes/Gameplay/Weapons/Smoke Grenade.tscn")
@export var Flashbang: PackedScene = preload("res://Scenes/Gameplay/Weapons/Flashbang.tscn")
@export var Throw_Force: float = 40.0

# Portal Gun Variables
@export_group("Portal Gun Variables")
@export var Portal_Gun_Pickup_Scene: PackedScene = preload("res://Scenes/Gameplay/Entities/Portal Gun Pickup.tscn")

# Grenade Variables
@export_group("Grenade Variabled")
@export var Grenade_Cooldown: float = 10.0
@export var Grenades: int = 15
@export var Grenade_Windup_Time: float = 1.0

# Peeking Variables
@export_group("Peeking Variables")
@export var Lean_Offset: float = 0.6
@export var Lean_Angle: float = 12.0

# Ledge Grab Variables
@export_group("Ledge Grab Variables")
@export var Ledge_Climb_Up_Force: float = 7.0
@export var Ledge_Climb_Forward_Force: float = 0.0

# Jump Chaining Variables
@export_group("Jump Chaining")
@export var Chain_Coyote_Time: float = 100
@export var Chain_Jump_Speed_Boost: float = 1.05
@export var Air_Slam_Velocity: float = -45.0
@export var Slam_Slide_Boost: float = 15.0
@export var Minimum_Fall_Velocity: float = 20.0
@export var Fall_Damage_Multiplier: float = 5.0

# Misc Variables
@export_group("Misc Variables")
@export var Lerp_Speed: float = 10.0
@export var Crouching_Depth: float = -0.5
@export var Freelook_Tilt_Amount: int = 10
@export var Air_Lerp_Speed: int = 3
@export var Health: int = 100
@export var Camera_Tilt: int = 5 
@export var Maximum_Jumps: int = 2
@export var Slam_Fall_Damage_Reduction: float = 0.1
@export var Slide_Camera_Tilt_Angle: float = 20.0
@export var Slide_Camera_Tilt_Lerp_Speed: float = 15.0
@export var Peek_Correction_Factor: float = 0.85
@export var Foot_Down_Threshold: float = -0.85
@export var Wall_Glide_Fall_Lerp_Speed: float = 10.0
@export var Minimum_Charge_Force_Multiplier: float = 0.35
@export var Maximum_Charge_Force_Multiplier: float = 1.5
@export var Grenade_Inherited_Velocity_Factor: float = 0.25
@export var Grenade_Spin_Force: float = 15.0
@export var Grapple_Jump_Velocity_Factor: float = 0.5
@export var Ground_Decel_Multiplier: float = 2.0
@export var Maximum_Upward_Velocity_Multiplier: float = 1.5
@export var Maximum_Blind_Duration_Multiplier: float = 3.0
@export var Flash_Fade_Out_Duration_Multiplier: float = 2.5
@export var Minimum_Flash_Intensity: float = 0.2
@export var Touch_Look_Scale: float = 2.0
@export var Force_Touch_Controls: bool = false

# States
var Walking: bool = false
var Sprinting: bool = false
var Crouching: bool = false
var Freelooking: bool = false
var Sliding: bool = false
var Dashing: bool = false
var Grappling: bool = false
var Wall_Gliding: bool = false
var Was_Wall_Gliding: bool = false
var Slamming: bool = false
var Just_Landed_From_Slam: bool = false
var Driving: bool = false
# Set every physics frame from the game manager's water surfaces,so movement can be slowed while wading.
var In_Water: bool = false
var Ledge_Grabbing: bool = false
var Third_Person_Mode: int = 0
var Dead: bool = false

var Slide_Timer: float = 0.0
var Slide_Vector: Vector2 = Vector2.ZERO
var Current_Slide_Speed: float = 0.0
var Dash_Timer: float = 0.0
var Dash_Cooldown_Timer: float = 0.0
var Dash_Vector: Vector2 = Vector2.ZERO
var Current_Dash_Speed: float = 0.0

var Current_Stamina: float = 100.0
var Stamina_Regeneration_Timer: float = 0.0
var Stamina_Exhausted: bool = false

var Headbobbing_Vector: Vector2 = Vector2.ZERO
var Headbobbing_Index: float = 0.0
var Headbobbing_Current_Intensity: float = 0.0

var Grapple_Point: Vector3 = Vector3.ZERO
var Grapple_Length: float = 0.0
var Grapple_Total_Angle: float = 0.0
var Grapple_Last_Direction: Vector3 = Vector3.ZERO
var Wall_Jumps_Left: int = 3
var Wall_Jump_Lock_Timer: float = 0.0

var Has_Portal_Gun: bool = false
var Portal_Cooldown: float = 0.0
var Portal_Gun_Weapon: Node3D = null

var Grenade_Held: bool = false
var Held_Throwable: PackedScene = null
var Held_Throwable_Visual: Node3D = null
var Grenade_Charge: float = 0.0
var Grenade_Hold_Time: float = 0.0
var Threw_Grenade: bool = false

var Current_Lean: float = 0.0

var Coyote_Timer: float = 0.0
var Jump_Buffer_Timer: float = 0.0
var Chain_Jump_Active: bool = false
var Chain_Jump_Time_Left: float = 0.0
var Was_On_Floor_Last_Frame: bool = false
var Last_Grenade_Throw_Time: float
var Direction: Vector3 = Vector3.ZERO
var Is_Crouching_Toggled: bool = false
var Is_Sprinting_Toggled: bool = false
var Last_Velocity: Vector3 = Vector3.ZERO
var Jumps_Left: int
var Was_Foot_Down: bool = false
var Flash_Tween: Tween
var Damage_Flash_Tween: Tween
var Heal_Flash_Tween: Tween
var Current_Car: VehicleBody3D = null
var Stage_Mode: bool = false
var Last_Attacker_Identifier: int = 0
var Last_Kill_Weapon: String = ""
var Input_Direction: Vector2 = Vector2.ZERO
var Movement_Locked: bool = false
var Touch_Layer: TouchControls = null

func _ready() -> void:
	Current_Stamina = Maximum_Stamina
	if name.is_valid_int():
		var Player_Identifier: int = name.to_int()
		set_multiplayer_authority(Player_Identifier)
		if Multiplayer_Synchronizer:
			Multiplayer_Synchronizer.set_multiplayer_authority(Player_Identifier)
		if Name_Tag:
			Name_Tag.text = Lobby.Get_Display_Name(Player_Identifier)
			Name_Tag.modulate = Lobby.Get_Player_Color(Player_Identifier)
			if is_multiplayer_authority():
				Name_Tag.visible = false
	if Grapple_Rope:
		var Rope_Mesh: ImmediateMesh = ImmediateMesh.new()
		Grapple_Rope.mesh = Rope_Mesh
		var Rope_Material: StandardMaterial3D = StandardMaterial3D.new()
		Rope_Material.albedo_texture = Rope_Texture
		Rope_Material.cull_mode = BaseMaterial3D.CULL_DISABLED
		Rope_Material.uv1_triplanar = true
		Grapple_Rope.material_override = Rope_Material
	if OS.is_debug_build() && is_multiplayer_authority():
		Give_Portal_Gun()
	if !is_multiplayer_authority():
		set_process_input(false)
		set_process_unhandled_input(false)
		set_physics_process(false)
		set_process(false)
		Camera.current = false
		Standing_Shadow.visible = false
		Crouching_Shadow.visible = false
		Weapons.visible = false
	else:
		# The local player only sees their own face from the third person camera:in first person
		# the camera sits in the head, so the face is hidden until third person mode is enabled.
		if Face:
			Face.visible = false
		if Name_Tag:
			Name_Tag.visible = false
		Camera.current = true
		Camera.fov = GameManager.Field_Of_View
		Camera.cull_mask = 23
		Standing_Shape.layers = 8
		Standing_Shape.cast_shadow = Standing_Shape.SHADOW_CASTING_SETTING_OFF
		Crouching_Shape.layers = 8
		Crouching_Shape.cast_shadow = Crouching_Shape.SHADOW_CASTING_SETTING_OFF
		Standing_Shadow.cast_shadow = Standing_Shadow.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		Crouching_Shadow.cast_shadow = Crouching_Shadow.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		for Weapon: Node in Weapons.get_children():
			var Open_Nodes: Array[Node] = [Weapon]
			while Open_Nodes.size() > 0:
				var Node_To_Set: Node = Open_Nodes.pop_back()
				if Node_To_Set is VisualInstance3D:
					Node_To_Set.layers = 16
				Open_Nodes.append_array(Node_To_Set.get_children())
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_multiplayer_authority() && (DisplayServer.is_touchscreen_available() || Force_Touch_Controls):
		Setup_Touch_Controls()
	MovementAPI.Dispatch("Player_Spawned",[self])

func _exit_tree() -> void:
	MovementAPI.Dispatch("Player_Despawned",[self])

func Enable_Stage_Mode() -> void:
	Stage_Mode = true
	Set_Heads_Up_Display_Visibility(false)
	if Name_Tag:
		Name_Tag.visible = false

func Set_Heads_Up_Display_Visibility(Is_Visible: bool) -> void:
	for Child: Node in Heads_Up_Display.get_children():
		if Child.name == "Health Bar" || Child.name == "Health Bar Label" || Child.name == "Crosshair":
			Child.visible = Is_Visible
		elif Child.name == "Speedometer":
			Child.visible = Is_Visible && GameManager.Speedometer
		elif Child.name == "Grenades Left" || Child.name == "Grenade":
			Child.visible = Is_Visible
		else:
			Child.visible = false

# Shows or hides the body the world sees while leaving the camera and the weapons under it alone,so riding takes the avatar out of sight without taking the first person gun models with it.
func Set_Body_Visibility(Is_Visible: bool) -> void:
	Standing_Shape.visible = Is_Visible
	Crouching_Shape.visible = Is_Visible
	Standing_Shadow.visible = Is_Visible
	Crouching_Shadow.visible = Is_Visible
	if Body_Weapons:
		Body_Weapons.visible = Is_Visible
	if Face:
		Face.visible = Is_Visible
	if Name_Tag:
		Name_Tag.visible = Is_Visible && !is_multiplayer_authority()

func Setup_Touch_Controls() -> void:
	if Touch_Layer != null:
		return
	Touch_Layer = TouchControls.new()
	Touch_Layer.name = "Touch Controls"
	add_child(Touch_Layer)

func _input(Event: InputEvent) -> void:
	if !is_multiplayer_authority():
		return
	if Event is InputEventKey && Event.pressed && !Event.is_echo() && Event.is_action_pressed("Retry"):
		get_viewport().set_input_as_handled()
		var Stage_Scene_Node: Node = get_tree().current_scene
		if Stage_Scene_Node != null && "Current_Stage_Key" in Stage_Scene_Node:
			GameManager.Current_Stage = Stage_Scene_Node.Current_Stage_Key
		LoadingScreen.Reload_Scene.call_deferred()
		return
	if Lobby.Chat_Open:
		return
	if Event.is_action_pressed("Third Person") && !Event.is_echo() && !Driving:
		Third_Person_Mode = (Third_Person_Mode + 1) % 3
		if Third_Person_Mode == 0:
			Third_Person_Camera.current = false
			Camera.current = true
		else:
			Camera.current = false
			Third_Person_Camera.current = true
		get_viewport().set_input_as_handled()
		return
	if Event is InputEventMouseMotion && Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Look_By(Event.relative,1.0)
	elif Event is InputEventScreenDrag && Event.position.x > get_viewport().get_visible_rect().size.x * 0.5:
		Look_By(Event.relative,Touch_Look_Scale)

func Look_By(Relative: Vector2,Scale: float) -> void:
	var Yaw_Delta: float = deg_to_rad(-Relative.x * GameManager.Mouse_Sensitivity * Scale)
	var Pitch_delta: float = deg_to_rad(-Relative.y * GameManager.Mouse_Sensitivity * Scale)
	if Freelooking:
		Neck.rotate_y(Yaw_Delta)
		Neck.rotation.y = clamp(Neck.rotation.y,deg_to_rad(-120),deg_to_rad(120))
	else:
		rotate_y(Yaw_Delta)
	Head.rotate_x(Pitch_delta)
	Head.rotation.x = clamp(Head.rotation.x,deg_to_rad(-89),deg_to_rad(89))

func _physics_process(delta: float) -> void:
	Portal_Cooldown = maxf(0.0,Portal_Cooldown - delta)
	Threw_Grenade = false
	if Lobby.Chat_Open:
		if !is_on_floor():
			velocity += get_gravity() * delta
		else:
			velocity.x = move_toward(velocity.x,0,Current_Speed * delta * 5)
			velocity.z = move_toward(velocity.z,0,Current_Speed * delta * 5)
		move_and_slide()
		return
	if Input.is_action_just_pressed("Interact") || Input.is_action_just_pressed("Jump") || Input.is_action_just_pressed("Crouch"):
		if Driving:
			Driving = false
			Set_Body_Visibility(true)
			if is_instance_valid(Current_Car):
				if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
					Lobby.Release_Car_Authority.rpc_id(1,Current_Car.get_path())
				Current_Car.Player = null
				var Exit_Direction: Vector3 = -Current_Car.linear_velocity.normalized()
				if Exit_Direction.length() < 0.1:
					Exit_Direction = Current_Car.global_transform.basis.z
				var Exit_Point: Vector3 = Current_Car.global_position + Exit_Direction * 2.5 + Vector3(0.0,1.5,0.0)
				var Parent_Node: Node = get_parent()
				var Floor_Node: CSGBox3D = null
				if Parent_Node:
					Floor_Node = Parent_Node.get_node_or_null("Navigation Region/Floor") as CSGBox3D
					if Floor_Node == null:
						Floor_Node = Parent_Node.get_node_or_null("Stage/Floor") as CSGBox3D
				if Floor_Node != null:
					var Margin: float = 2.0
					var Half_X: float = Floor_Node.size.x / 2.0
					var Half_Z: float = Floor_Node.size.z / 2.0
					Exit_Point.x = clampf(Exit_Point.x,Floor_Node.global_position.x - Half_X + Margin,Floor_Node.global_position.x + Half_X - Margin)
					Exit_Point.z = clampf(Exit_Point.z,Floor_Node.global_position.z - Half_Z + Margin,Floor_Node.global_position.z + Half_Z - Margin)
					Exit_Point.y = maxf(Exit_Point.y,Floor_Node.global_position.y + Floor_Node.size.y + 1.0)
				global_position = Exit_Point
				velocity = Vector3.ZERO
			Standing_Collision_Shape.disabled = false
			Crouching_Collision_Shape.disabled = true
			if Camera:
				Camera.make_current()
			MovementAPI.Dispatch("Player_Left_Vehicle",[self,Current_Car])
			Current_Car = null
		else:
			if multiplayer.multiplayer_peer is ENetMultiplayerPeer && Input.is_action_just_pressed("Interact"):
				var My_Team: String = Lobby.Player_Teams.get(multiplayer.get_unique_id(),"")
				var Nearest_Flag: Node = null
				var Nearest_Distance: float = 4.5
				for Flag: Node in get_tree().get_nodes_in_group("Flag"):
					if !is_instance_valid(Flag):
						continue
					var Flag_Team: String = Flag.Team if "Team" in Flag else "Blue"
					if !My_Team.is_empty() && Flag_Team == My_Team:
						continue
					var Flag_Distance: float = global_position.distance_to(Flag.global_position)
					if Flag_Distance < Nearest_Distance:
						Nearest_Distance = Flag_Distance
						Nearest_Flag = Flag
				if Nearest_Flag != null:
					var Map_Root_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
					if Map_Root_Node && Map_Root_Node.has_method("Request_Flag_Pickup"):
						Map_Root_Node.Request_Flag_Pickup.rpc_id(1,Nearest_Flag.get_path())
						return
			if Interaction_Ray.is_colliding():
				var Hit_Object: Node3D = Interaction_Ray.get_collider()
				var Flag_Target: Node = Hit_Object
				while Flag_Target && !Flag_Target.is_in_group("Flag"):
					Flag_Target = Flag_Target.get_parent()
				if Flag_Target != null:
					if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
						var Map_Root_Node: Node = get_tree().root.get_node_or_null("Multiplayer Map")
						if Map_Root_Node && Map_Root_Node.has_method("Request_Flag_Pickup"):
							Map_Root_Node.Request_Flag_Pickup.rpc_id(1,Flag_Target.get_path())
					return
				if Hit_Object is VehicleBody3D:
					Current_Car = Hit_Object
					Driving = true
					velocity = Vector3.ZERO
					if Current_Car is RigidBody3D:
						Current_Car.linear_velocity = Vector3.ZERO
						Current_Car.angular_velocity = Vector3.ZERO
					if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
						Lobby.Request_Car_Authority.rpc_id(1,Current_Car.get_path())
					Standing_Collision_Shape.disabled = true
					Crouching_Collision_Shape.disabled = true
					Set_Body_Visibility(false)
					MovementAPI.Dispatch("Player_Entered_Vehicle",[self,Current_Car])
	if Driving:
		if is_instance_valid(Current_Car):
			global_position = Current_Car.global_position
			global_position.y = Current_Car.global_position.y + 6
			velocity = Vector3.ZERO
			Current_Car.Player = self
		else:
			Driving = false
			Current_Car = null
	if !is_multiplayer_authority():
		return
	In_Water = GameManager.Is_In_Water(global_position)
	Input_Direction = Input.get_vector("Left","Right","Forward","Backward")
	if Movement_Locked:
		Input_Direction = Vector2.ZERO
	var Crouch_Just_Pressed: bool = Input.is_action_just_pressed("Crouch")
	
	if Input.is_action_just_pressed("Jump"):
		Jump_Buffer_Time = 0.12

	if is_on_floor():
		Jumps_Left = Maximum_Jumps
		Wall_Jumps_Left = Maximum_Wall_Jumps
		Coyote_Timer = Coyote_Time
		if Was_On_Floor_Last_Frame:
			if Chain_Jump_Active:
				Chain_Jump_Time_Left -= delta
				if Chain_Jump_Time_Left <= 0.0:
					Chain_Jump_Active = false
		else:
			Chain_Jump_Active = true
			Chain_Jump_Time_Left = Chain_Coyote_Time
	else:
		if Coyote_Timer > 0.0:
			Coyote_Timer = maxf(0.0,Coyote_Timer - delta)
			
	if Jump_Buffer_Time > 0.0:
		Jump_Buffer_Time = maxf(0.0,Jump_Buffer_Time - delta)

	Was_On_Floor_Last_Frame = is_on_floor()
	if GameManager.Toggle_Crouch:
		if Crouch_Just_Pressed && !Slamming && is_on_floor() && !Just_Landed_From_Slam:
			Is_Crouching_Toggled = !Is_Crouching_Toggled
	else:
		Is_Crouching_Toggled = Input.is_action_pressed("Crouch") && !Slamming && !Just_Landed_From_Slam
	if GameManager.Toggle_Sprint:
		if Input.is_action_just_pressed("Sprint"):
			Is_Sprinting_Toggled = !Is_Sprinting_Toggled
	else:
		Is_Sprinting_Toggled = Input.is_action_pressed("Sprint")
	if Sliding:
		Slide_Timer -= delta
		if Slide_Timer <= 0:
			Sliding = false
			Freelooking = false
			Direction = Vector3.ZERO
			if GameManager.Toggle_Sprint:
				Is_Sprinting_Toggled = false
			if GameManager.Toggle_Crouch:
				Is_Crouching_Toggled = false
	if Dash_Cooldown_Timer > 0:
		Dash_Cooldown_Timer -= delta
	if Dashing:
		Dash_Timer -= delta
		if Dash_Timer <= 0:
			Dashing = false
	var Should_Crouch: bool = Is_Crouching_Toggled || Sliding
	var Should_Sprint: bool = Is_Sprinting_Toggled && !Should_Crouch
	var Can_Sprint: bool = Update_Stamina(delta,Should_Sprint)
	var Peeking: bool = abs(Current_Lean) > 0.01
	if Should_Crouch:
		Head.position.y = lerp(Head.position.y,Crouching_Depth,delta * Lerp_Speed)
		Current_Speed = lerp(Current_Speed,MovementAPI.Modify_Float("Player_Crouching_Speed",Crouching_Speed),delta * Lerp_Speed)
		Standing_Collision_Shape.disabled = true
		Crouching_Collision_Shape.disabled = false
		Standing_Shape.visible = !Should_Crouch
		Crouching_Shape.visible = Should_Crouch
		Standing_Shadow.visible = !Should_Crouch
		Crouching_Shadow.visible = Should_Crouch
		if is_on_floor() && !Sliding && (Crouch_Just_Pressed || Input.is_action_just_pressed("Sprint")):
			var Horizontal_Velocity: Vector3 = Vector3(velocity.x,0,velocity.z)
			var Current_Horizontal_Speed: float = Horizontal_Velocity.length()
			if Current_Horizontal_Speed > Walking_Speed || Is_Sprinting_Toggled:
				Sliding = true
				MovementAPI.Dispatch("Player_Slide_Started",[self])
				Freelooking = true
				Slide_Timer = Slide_Timer_Maximum
				if Input_Direction != Vector2.ZERO:
					Slide_Vector = Vector2(Input_Direction.x,-1.0)
				else:
					Slide_Vector = Vector2(0,-1.0)
				var Added_Boost: float = Slide_Boost
				var New_Speed: float = min(Current_Horizontal_Speed + Added_Boost,Maximum_Chained_Speed)
				var Slide_Direction: Vector3 = (transform.basis * Vector3(Slide_Vector.x,0,Slide_Vector.y)).normalized()
				velocity.x = Slide_Direction.x * New_Speed
				velocity.z = Slide_Direction.z * New_Speed
		Walking = false
		Sprinting = false
		Crouching = true
	elif !Crouch_Detect.is_colliding():
		Head.position.y = lerp(Head.position.y,0.0,delta * Lerp_Speed)
		Standing_Collision_Shape.disabled = false
		Crouching_Collision_Shape.disabled = true
		Standing_Shape.visible = !Should_Crouch
		Crouching_Shape.visible = Should_Crouch
		Standing_Shadow.visible = !Should_Crouch
		Crouching_Shadow.visible = Should_Crouch
		if Can_Sprint:
			Current_Speed = lerp(Current_Speed,MovementAPI.Modify_Float("Player_Sprinting_Speed",Sprinting_Speed),delta * Lerp_Speed)
			Walking = false
			Sprinting = true
			Crouching = false
		else:
			Current_Speed = lerp(Current_Speed,MovementAPI.Modify_Float("Player_Walking_Speed",Walking_Speed),delta * Lerp_Speed)
			Walking = true
			Sprinting = false
			Crouching = false
	# Water drags the chosen speed down without changing it,so leaving the pool restores the run speed at once.
	var Movement_Speed: float = Current_Speed * (Water_Speed_Multiplier if In_Water else 1.0)
	# The cost is paid before a dash starts,so a dash out of an empty tank is refused rather than given away.
	if Input.is_action_just_pressed("Dash") && Dash_Cooldown_Timer <= 0 && !Dashing && Spend_Stamina(Dash_Stamina_Cost):
		Dashing = true
		Dash_Timer = Dash_Timer_Maximum
		Dash_Cooldown_Timer = Dash_Cooldown_Maximum
		MovementAPI.Dispatch("Player_Dash_Started",[self])
		var Dash_Dir: Vector3 = Vector3.ZERO
		if Input_Direction != Vector2.ZERO:
			Dash_Dir = (transform.basis * Vector3(Input_Direction.x,0,Input_Direction.y)).normalized()
		else:
			Dash_Dir = -transform.basis.z
		var Current_Dash_Speed: float = MovementAPI.Modify_Float("Player_Dash_Speed",Dash_Speed)
		velocity += Dash_Dir * Current_Dash_Speed
		MovementAPI.Dispatch("Player_Dashed",[self])
	if !Grenade_Held:
		var Chosen_Throwable_Model: PackedScene = null
		if Input.is_action_just_pressed("Throw Grenade") && Grenade && !Movement_Locked:
			if !OS.is_debug_build():
				if Time.get_ticks_msec() / 1000.0 - Last_Grenade_Throw_Time >= Grenade_Cooldown && Grenades > 0:
					Held_Throwable = Grenade
					Chosen_Throwable_Model = Grenade_Model
			else:
				Held_Throwable = Grenade
				Chosen_Throwable_Model = Grenade_Model
		elif Input.is_action_just_pressed("Throw Smoke Grenade") && Smoke_Grenade && !Movement_Locked && !Stage_Mode:
			if !OS.is_debug_build():
				if Time.get_ticks_msec() / 1000.0 - Last_Grenade_Throw_Time >= Grenade_Cooldown && Grenades > 0:
					Held_Throwable = Smoke_Grenade
					Chosen_Throwable_Model = Smoke_Grenade_Model
			else:
				Held_Throwable = Smoke_Grenade
				Chosen_Throwable_Model = Smoke_Grenade_Model
		elif Input.is_action_just_pressed("Throw Flashbang") && Flashbang && !Movement_Locked && !Stage_Mode:
			if !OS.is_debug_build():
				if Time.get_ticks_msec() / 1000.0 - Last_Grenade_Throw_Time >= Grenade_Cooldown && Grenades > 0:
					Held_Throwable = Flashbang
					Chosen_Throwable_Model = Flashbang_Model
			else:
				Held_Throwable = Flashbang
				Chosen_Throwable_Model = Flashbang_Model
		if Chosen_Throwable_Model != null:
			Grenade_Held = true
			Grenade_Charge = 0.0
			Grenade_Hold_Time = 0.0
			if Held_Grenade:
				for Weapon: Node in Weapons.get_children():
					if Weapon is Node3D && Weapon != Held_Grenade:
						Weapon.visible = false
				Held_Grenade.visible = true
				if is_instance_valid(Held_Throwable_Visual):
					Held_Throwable_Visual.queue_free()
				Held_Throwable_Visual = Chosen_Throwable_Model.instantiate()
				Held_Throwable_Visual.transform = Transform3D(Basis().scaled(Vector3(5,5,5)),Vector3(0,-0.05,-0.15))
				Held_Grenade.add_child(Held_Throwable_Visual)
				var Open_Nodes: Array[Node] = [Held_Throwable_Visual]
				while Open_Nodes.size() > 0:
					var Node_To_Set: Node = Open_Nodes.pop_back()
					if Node_To_Set is VisualInstance3D:
						Node_To_Set.layers = 3
					Open_Nodes.append_array(Node_To_Set.get_children())
	elif (!Movement_Locked && Input.is_action_just_pressed("Shoot")) || Input.is_action_just_pressed("Throw Grenade") || Input.is_action_just_pressed("Throw Smoke Grenade") || Input.is_action_just_pressed("Throw Flashbang"):
		if Grenade_Held && Held_Throwable != null:
			var Throwable_To_Throw: PackedScene = Held_Throwable
			var Throw_Charge: float = Grenade_Charge
			Last_Grenade_Throw_Time = Time.get_ticks_msec() / 1000.0
			var Forward_Vector: Vector3 = -Camera.global_transform.basis.z
			var Spawn_Position: Vector3 = Camera.global_position + (Forward_Vector * 1.2)
			var Charge_Force: float = lerp(Throw_Force * Minimum_Charge_Force_Multiplier,Throw_Force * Maximum_Charge_Force_Multiplier,Throw_Charge)
			var Linear_Velocity: Vector3 = (velocity * Grenade_Inherited_Velocity_Factor) + (Forward_Vector * Charge_Force)
			var Throw_Right: Vector3 = Camera.global_transform.basis.x
			var Angular_Velocity: Vector3 = (Throw_Right * Grenade_Spin_Force) + Vector3(randf_range(-2,2),randf_range(-2,2),randf_range(-2,2))
			if multiplayer.has_multiplayer_peer():
				Lobby.Spawn_Throwable.rpc(Throwable_To_Throw.resource_path,Spawn_Position,Camera.global_transform.basis,Linear_Velocity,Angular_Velocity,multiplayer.get_unique_id())
			else:
				var Throwable_Instance: RigidBody3D = Throwable_To_Throw.instantiate()
				get_tree().current_scene.add_child(Throwable_Instance)
				Throwable_Instance.add_collision_exception_with(self)
				Throwable_Instance.global_position = Spawn_Position
				Throwable_Instance.linear_velocity = Linear_Velocity
				Throwable_Instance.angular_velocity = Angular_Velocity
			if !OS.is_debug_build():
				Grenades -= 1
			Grenade_Held = false
			Held_Throwable = null
			Grenade_Charge = 0.0
			Grenade_Hold_Time = 0.0
			Threw_Grenade = true
			MovementAPI.Dispatch("Player_Grenade_Thrown",[self,Throwable_To_Throw.resource_path.get_file().get_basename()])
			var Guns_Array: Array = Weapons.get("Gun_List")
			var Current_Gun_Index: int = Weapons.get("Current_Gun")
			if Guns_Array && Current_Gun_Index >= 0 && Current_Gun_Index < Guns_Array.size() && Guns_Array[Current_Gun_Index] is Node3D:
				Guns_Array[Current_Gun_Index].visible = true
			if Held_Grenade:
				Held_Grenade.visible = false
				if is_instance_valid(Held_Throwable_Visual):
					Held_Throwable_Visual.queue_free()
					Held_Throwable_Visual = null
	if Grenade_Held:
		Grenade_Hold_Time += delta
		Grenade_Charge = MovementAPI.Modify_Float("Player_Grenade_Charge",clampf(Grenade_Hold_Time / Grenade_Windup_Time,0.0,1.0))
	if Speed_Lines:
		Speed_Lines.visible = !Lobby.In_Game_Menu_Open && (Sliding || Dashing || Grappling || Wall_Gliding
				|| (Sprinting && Input_Direction != Vector2.ZERO)
				|| (Slamming && Last_Velocity.y != 0)
				|| (Driving && is_instance_valid(Current_Car) && Current_Car.linear_velocity.length() >= 20)
				|| (!is_on_floor() && velocity.y != 0))
	if Input.is_action_pressed("Freelook") || Sliding:
		Freelooking = true
		Camera.rotation.z = -deg_to_rad(Neck.rotation.y * Freelook_Tilt_Amount)
		if Sliding:
			Camera.rotation.z = lerp(Camera.rotation.z,-deg_to_rad(Slide_Camera_Tilt_Angle),delta * Slide_Camera_Tilt_Lerp_Speed)
	else:
		Freelooking = false
		Neck.rotation.y = lerp(Neck.rotation.y,0.0,delta * Lerp_Speed)
		Camera.rotation.z = lerp(Camera.rotation.z,0.0,delta * Lerp_Speed)
	var Lean_Input: float = Input.get_action_strength("Peek Left") - Input.get_action_strength("Peek Right")
	Current_Lean = move_toward(Current_Lean,Lean_Input,delta * Lerp_Speed)
	var Target_Eye_X: float = Current_Lean * Lean_Offset
	if Peeking:
		var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Camera.global_position,Camera.global_position + (Neck.global_transform.basis * Vector3(Target_Eye_X,0,0)))
		var Result: Dictionary = Space_State.intersect_ray(Query)
		if Result:
			Target_Eye_X = Camera.global_position.distance_to(Result.position) * sign(Target_Eye_X) * Peek_Correction_Factor
	if is_on_floor() && !Sliding && !Dashing && Input_Direction != Vector2.ZERO:
		var Current_Headbobbing_Speed: float = Headbobbing_Walking_Speed
		if Sprinting:
			Current_Headbobbing_Speed = Headbobbing_Sprinting_Speed
		elif Crouching:
			Current_Headbobbing_Speed = Headbobbing_Crouching_Speed
		Headbobbing_Index += Current_Headbobbing_Speed * delta
		if !GameManager.No_Shake:
			if Sprinting:
				Headbobbing_Current_Intensity = Headbobbing_Sprinting_Intensity
			elif Walking:
				Headbobbing_Current_Intensity = Headbobbing_Walking_Intensity
			elif Crouching:
				Headbobbing_Current_Intensity = Headbobbing_Crouching_Intensity
			Headbobbing_Vector.y = sin(Headbobbing_Index)
			Headbobbing_Vector.x = sin(Headbobbing_Index / 2.0) + 0.5
			Eyes.position.y = lerp(Eyes.position.y,Headbobbing_Vector.y * (Headbobbing_Current_Intensity / 2.0),delta * Lerp_Speed)
			Eyes.position.x = lerp(Eyes.position.x,(Headbobbing_Vector.x * Headbobbing_Current_Intensity) + Target_Eye_X,delta * Lerp_Speed)
		else:
			Eyes.position.x = lerp(Eyes.position.x,Target_Eye_X,delta * Lerp_Speed)
		var Is_Foot_Down: bool = sin(Headbobbing_Index) < Foot_Down_Threshold
		if Is_Foot_Down && !Was_Foot_Down:
			var Random_Walking_Sound_Effect: AudioStreamPlayer3D = Walking_Sound_Effects.pick_random()
			Random_Walking_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
			Random_Walking_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
			Random_Walking_Sound_Effect.play()
		Was_Foot_Down = Is_Foot_Down
	else:
		Eyes.position.y = lerp(Eyes.position.y,0.0,delta * Lerp_Speed)
		Eyes.position.x = lerp(Eyes.position.x,Target_Eye_X,delta * Lerp_Speed)
		Was_Foot_Down = false
	if !GameManager.No_Shake && !Wall_Gliding && !Freelooking:
		var Target_Lean_Roll: float = -deg_to_rad(Current_Lean * Lean_Angle)
		if Input.is_action_pressed("Left"):
			Camera.rotation.z = lerp(Camera.rotation.z,deg_to_rad(Camera_Tilt) + Target_Lean_Roll,delta * Lerp_Speed)
		elif Input.is_action_pressed("Right"):
			Camera.rotation.z = lerp(Camera.rotation.z,-deg_to_rad(Camera_Tilt) + Target_Lean_Roll,delta * Lerp_Speed)
		else:
			Camera.rotation.z = lerp(Camera.rotation.z,Target_Lean_Roll,delta * Lerp_Speed)
	elif !Freelooking && !Wall_Gliding:
		Camera.rotation.z = lerp(Camera.rotation.z,-deg_to_rad(Current_Lean * Lean_Angle),delta * Lerp_Speed)
	if !is_on_floor() && !Ledge_Grabbing:
		if Input.is_action_just_pressed("Crouch") && !Movement_Locked:
			Slamming = true
			Is_Crouching_Toggled = false
			MovementAPI.Dispatch("Player_Slammed",[self,Slam_Area_Radius])
		if Slamming:
			velocity.y = min(velocity.y,Air_Slam_Velocity)
		else:
			velocity += get_gravity() * delta

	if !is_on_floor() && velocity.y <= 1.0 && !Ledge_Grabbing:
		var Body_Hit: bool = Body_Ray.is_colliding()
		var Head_Hit: bool = Head_Ray.is_colliding()
		if Body_Hit && !Head_Hit:
			var Holding_Forward: bool = Input_Direction.y < -0.1
			var Moving_Towards_Wall: bool = velocity.z != 0 || velocity.x != 0
			if Holding_Forward || Moving_Towards_Wall:
				Ledge_Grabbing = true
				MovementAPI.Dispatch("Player_Ledge_Grabbed",[self])
				Jumps_Left = Maximum_Jumps
				velocity = Vector3.ZERO
				Direction = Vector3.ZERO
				if is_on_wall():
					global_position += get_wall_normal() * 0.05
	if Ledge_Grabbing:
		velocity = Vector3.ZERO
		Direction = Vector3.ZERO
		if Input.is_action_just_pressed("Jump"):
			velocity.y = Ledge_Climb_Up_Force
			velocity.x = 0.0
			velocity.z = 0.0
			Direction = Vector3.ZERO
			Ledge_Grabbing = false
		elif Input.is_action_pressed("Forward"):
			var Forward_Direction: Vector3 = -transform.basis.z
			Forward_Direction.y = 0
			Forward_Direction = Forward_Direction.normalized()
			velocity.y = Ledge_Climb_Up_Force
			velocity.x = 0.0
			velocity.z = 0.0
			Direction = Vector3.ZERO
			Wall_Jump_Lock_Timer = 0.0
			Ledge_Grabbing = false
		elif Input.is_action_just_pressed("Crouch"):
			Ledge_Grabbing = false
	if Input.is_action_just_pressed("Grapple") && !Grappling && !Movement_Locked:
		if Grapple_Ray && Grapple_Ray.is_colliding():
			Grapple_Point = MovementAPI.Modify_Vector3("Player_Grapple_Point",Grapple_Ray.get_collision_point(),[self])
			Grapple_Length = global_position.distance_to(Grapple_Point)
			Grapple_Total_Angle = 0.0
			Grapple_Last_Direction = (global_position - Grapple_Point).normalized()
			Grappling = true
			if Grapple_Rope:
				Grapple_Rope.visible = true
			MovementAPI.Dispatch("Player_Grapple_Started",[self,Grapple_Point])
	elif !Input.is_action_pressed("Grapple") && Grappling:
		Grappling = false
		MovementAPI.Dispatch("Player_Grapple_Stopped",[self])
		if Grapple_Rope:
			Grapple_Rope.visible = false
	if Grappling:
		var Current_Direction: Vector3 = (global_position - Grapple_Point).normalized()
		var Step_Angle: float = Grapple_Last_Direction.angle_to(Current_Direction)
		Grapple_Total_Angle += Step_Angle
		Grapple_Last_Direction = Current_Direction
		if Grapple_Total_Angle >= PI || Input.is_action_just_pressed("Jump"):
			Grappling = false
			MovementAPI.Dispatch("Player_Grapple_Stopped",[self])
			if Grapple_Rope:
				Grapple_Rope.visible = false
			if Input.is_action_just_pressed("Jump"):
				velocity += Vector3.UP * (Jump_Velocity * Grapple_Jump_Velocity_Factor)
				var Random_Walking_Sound_Effect: AudioStreamPlayer3D = Walking_Sound_Effects.pick_random()
				Random_Walking_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
				Random_Walking_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
				Random_Walking_Sound_Effect.play()
		else:
			var Current_Distance: float = global_position.distance_to(Grapple_Point)
			var Rope_Direction: Vector3 = (Grapple_Point - global_position).normalized()
			if Current_Distance > (Grapple_Length + Grapple_Rope_Slack):
				var Stretch: float = Current_Distance - Grapple_Length
				velocity += Rope_Direction * Stretch * Grapple_Pull_Force * delta
			Grapple_Length = move_toward(Grapple_Length,2.0,delta * (Grapple_Pull_Force * 0.2))
			if Input_Direction != Vector2.ZERO:
				var Swing_Steering: Vector3 = (transform.basis * Vector3(Input_Direction.x,0,Input_Direction.y)).normalized()
				velocity += Swing_Steering * Sprinting_Speed * delta
			if Grapple_Rope:
				var Start_Position: Vector3 = Grapple_Rope.to_local(global_position)
				var End_Position: Vector3 = Grapple_Rope.to_local(Grapple_Point)
				if Grapple_Rope.mesh is ImmediateMesh:
					var Immediate_Mesh: ImmediateMesh = Grapple_Rope.mesh as ImmediateMesh
					var Mesh_Rope_Direction: Vector3 = (End_Position - Start_Position).normalized()
					var Camera_Direction: Vector3 = (global_position - Camera.global_position).normalized()
					var Side_Direction: Vector3 = Mesh_Rope_Direction.cross(Camera_Direction).normalized() * (Rope_Thickness * 0.5)
					if Side_Direction.length_squared() < 0.001:
						Side_Direction = Mesh_Rope_Direction.cross(Vector3.UP).normalized() * (Rope_Thickness * 0.5)
					var Rope_Length: float = Start_Position.distance_to(End_Position)
					var Texture_Repeat: float = Rope_Length / (Rope_Thickness * 2.0)
					var First_Vertex: Vector3 = Start_Position - Side_Direction
					var Second_Vertex: Vector3 = Start_Position + Side_Direction
					var Third_Vertex: Vector3 = End_Position + Side_Direction
					var Fourth_Vertex: Vector3 = End_Position - Side_Direction
					Immediate_Mesh.clear_surfaces()
					Immediate_Mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
					Immediate_Mesh.surface_set_uv(Vector2(0.0,0.0))
					Immediate_Mesh.surface_add_vertex(First_Vertex)
					Immediate_Mesh.surface_set_uv(Vector2(0.0,1.0))
					Immediate_Mesh.surface_add_vertex(Second_Vertex)
					Immediate_Mesh.surface_set_uv(Vector2(Texture_Repeat,1.0))
					Immediate_Mesh.surface_add_vertex(Third_Vertex)
					Immediate_Mesh.surface_set_uv(Vector2(0.0,0.0))
					Immediate_Mesh.surface_add_vertex(First_Vertex)
					Immediate_Mesh.surface_set_uv(Vector2(Texture_Repeat,1.0))
					Immediate_Mesh.surface_add_vertex(Third_Vertex)
					Immediate_Mesh.surface_set_uv(Vector2(Texture_Repeat,0.0))
					Immediate_Mesh.surface_add_vertex(Fourth_Vertex)
					Immediate_Mesh.surface_end()
	else:
		var Wants_Jump: bool = (Jump_Buffer_Time > 0.0) || Input.is_action_just_pressed("Jump")
		if Wants_Jump && !Ledge_Grabbing:
			if is_on_wall() && !is_on_floor() && !Ledge_Grabbing:
				var Wall_Normal: Vector3 = get_wall_normal()
				var Push_Direction: Vector3 = Vector3(Wall_Normal.x,0.0,Wall_Normal.z).normalized()
				var Input_Move_Dir: Vector3 = (transform.basis * Vector3(Input_Direction.x,0,Input_Direction.y)).normalized()
				# A debug build wall jumps off any wall from any direction and never runs out,so the move can be tested without first steering off the wall to trigger it.
				if OS.is_debug_build() || (Input_Move_Dir.dot(Wall_Normal) > 0.2 && Wall_Jumps_Left > 0):
					velocity.y = MovementAPI.Modify_Float("Player_Wall_Jump_Velocity",Wall_Jump_Velocity * 1.1)
					velocity.x = Push_Direction.x * Wall_Bounce_Force
					velocity.z = Push_Direction.z * Wall_Bounce_Force
					if !OS.is_debug_build():
						Wall_Jumps_Left -= 1
					MovementAPI.Dispatch("Player_Wall_Jumped",[self])
					Wall_Jump_Lock_Timer = Wall_Jump_Lock_Time
					Direction = Push_Direction
				var Random_Walking_Sound_Effect: AudioStreamPlayer3D = Walking_Sound_Effects.pick_random()
				Random_Walking_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
				Random_Walking_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
				Random_Walking_Sound_Effect.play()
				if GameManager.Toggle_Crouch && Sliding:
					Crouching = false
					Sliding = false
					Freelooking = false
					
			elif is_on_floor() || Coyote_Timer > 0.0 || Jumps_Left > 0:
				var Using_Coyote: bool = !is_on_floor() && Coyote_Timer > 0.0
				var Is_Chain_Jump: bool = is_on_floor() && Was_On_Floor_Last_Frame && Chain_Jump_Active && Chain_Jump_Time_Left > 0.0
				
				velocity.y = MovementAPI.Modify_Float("Player_Jump_Velocity",Jump_Velocity)
				MovementAPI.Dispatch("Player_Jumped",[self])
				
				if !is_on_floor() && !Using_Coyote && !OS.is_debug_build():
						Jumps_Left -= 1
						Coyote_Timer = 0.0
				Jump_Buffer_Time = 0.0
				
				var Random_Walking_Sound_Effect: AudioStreamPlayer3D = Walking_Sound_Effects.pick_random()
				Random_Walking_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
				Random_Walking_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
				Random_Walking_Sound_Effect.play()
				
				if Sliding:
					var Forward_Direction: Vector3 = -transform.basis.z
					Forward_Direction.y = 0.0
					Forward_Direction = Forward_Direction.normalized()
					var Current_Horizontal_Speed: float = Vector3(velocity.x,0,velocity.z).length()
					var Boosted_Speed : float = min(Current_Horizontal_Speed * Slide_Jump_Forward_Boost,Maximum_Chained_Speed)
					velocity.x = Forward_Direction.x * Boosted_Speed
					velocity.z = Forward_Direction.z * Boosted_Speed
				if GameManager.Toggle_Crouch && Sliding:
					Crouching = false 
				Sliding = false
				Freelooking = false
				
				if Is_Chain_Jump:
					Chain_Jump_Time_Left = 0.0
					var Chain_Direction: Vector3 = Vector3(velocity.x,0.0,velocity.z)
					if Chain_Direction.length_squared() > 0.001:
						var Chained_Speed: float = min(Chain_Direction.length() * Chain_Jump_Speed_Boost,Maximum_Chained_Speed)
						velocity.x = Chain_Direction.normalized().x * Chained_Speed
						velocity.z = Chain_Direction.normalized().z * Chained_Speed
						
	if Wall_Jump_Lock_Timer > 0:
		Wall_Jump_Lock_Timer -= delta
	var Wall_Normal: Vector3
	if is_on_wall():
		Wall_Normal = get_wall_normal()
	else:
		Wall_Normal = Vector3.ZERO
	Wall_Gliding = is_on_wall() && !is_on_floor() && velocity.y < 0 && Input_Direction != Vector2.ZERO && !Ledge_Grabbing
	if Wall_Gliding && !Was_Wall_Gliding:
		MovementAPI.Dispatch("Player_Wall_Glide_Started",[self])
	Was_Wall_Gliding = Wall_Gliding
	if is_on_floor():
		Direction = lerp(Direction,(transform.basis * Vector3(Input_Direction.x,0,Input_Direction.y)).normalized(),delta * Lerp_Speed)
	elif Wall_Gliding:
		if velocity.y < Wall_Glide_Fall_Speed:
			velocity.y = lerp(velocity.y,Wall_Glide_Fall_Speed,delta * Wall_Glide_Fall_Lerp_Speed)
		var Raw_Direction: Vector3 = (transform.basis * Vector3(Input_Direction.x,0,Input_Direction.y)).normalized()
		var Wall_Slide_Direction: Vector3 = Raw_Direction.slide(Wall_Normal).normalized()
		Direction = lerp(Direction,Wall_Slide_Direction,delta * Air_Lerp_Speed)
		Current_Speed = lerp(Current_Speed,Wall_Glide_Speed,delta * Lerp_Speed)
		var Wall_Side: float = transform.basis.x.dot(Wall_Normal)
		if Wall_Side > 0:
			Camera.rotation.z = lerp(Camera.rotation.z,deg_to_rad(-Wall_Glide_Tilt_Angle),delta * 10.0)
		else:
			Camera.rotation.z = lerp(Camera.rotation.z,deg_to_rad(Wall_Glide_Tilt_Angle),delta * 10.0)
	else:
		if Input_Direction != Vector2.ZERO && !Grappling && !Ledge_Grabbing && Wall_Jump_Lock_Timer <= 0:
			Direction = lerp(Direction,(transform.basis * Vector3(Input_Direction.x,0,Input_Direction.y)).normalized(),delta * Air_Lerp_Speed)
		elif Wall_Jump_Lock_Timer > 0:
			var Forward_Direction: Vector3 = -transform.basis.z
			Forward_Direction.y = 0
			Direction = Forward_Direction.normalized()
	if !Grappling && !Ledge_Grabbing:
		if Sliding:
			var Horizontal_Velocity: Vector3 = Vector3(velocity.x,0,velocity.z)
			Horizontal_Velocity *= Speed_Preservation
			velocity.x = Horizontal_Velocity.x
			velocity.z = Horizontal_Velocity.z
			if Horizontal_Velocity.length() < Crouching_Speed:
				Sliding = false
				Freelooking = false
		elif Dashing:
			pass
		else:
			var Horizontal_Velocity: Vector3 = Vector3(velocity.x,0,velocity.z)
			var Horizontal_Speed: float = Horizontal_Velocity.length()
			if is_on_floor():
				if Horizontal_Speed > Movement_Speed:
					Horizontal_Velocity = Horizontal_Velocity.move_toward(Direction * Movement_Speed,delta * Lerp_Speed * Ground_Decel_Multiplier)
					velocity.x = Horizontal_Velocity.x
					velocity.z = Horizontal_Velocity.z
				elif Direction != Vector3.ZERO:
					velocity.x = Direction.x * Movement_Speed
					velocity.z = Direction.z * Movement_Speed
				else:
					velocity.x = move_toward(velocity.x,0,Movement_Speed)
					velocity.z = move_toward(velocity.z,0,Movement_Speed)
			else:
				# FIXED: Direction is a Vector3, so check against Vector3.ZERO instead of Vector2.ZERO
				if Direction != Vector3.ZERO && Wall_Jump_Lock_Timer <= 0:
					var Target_Velocity: Vector3 = Direction * max(Horizontal_Speed,Movement_Speed)
					if Last_Velocity == Vector3.ZERO:
						velocity.x = Target_Velocity.x
						velocity.z = Target_Velocity.z
					else:
						Horizontal_Velocity = Horizontal_Velocity.lerp(Target_Velocity,delta * Air_Lerp_Speed)
						velocity.x = Horizontal_Velocity.x
						velocity.z = Horizontal_Velocity.z
	var Was_In_Air: bool = !is_on_floor()
	Last_Velocity = velocity
	
	if !Ledge_Grabbing:
		move_and_slide()
		
		if is_on_ceiling() && !is_on_floor():
			var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
			for Direction: Vector3 in [transform.basis.x,-transform.basis.x,transform.basis.z,-transform.basis.z]:
				var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.2,global_position + Vector3.UP * 0.2 + Direction * 0.3)
				var Result: Dictionary = Space_State.intersect_ray(Query)
				if Result.is_empty():
					global_position += Direction * 0.3
					break

	if !is_on_floor():
		var Maximum_Upward_Velocity: float = max(Jump_Velocity,Wall_Jump_Velocity) * 1.5
		if velocity.y > Maximum_Upward_Velocity:
			velocity.y = Maximum_Upward_Velocity
	if Was_In_Air && is_on_floor():
		if Slamming:
			Just_Landed_From_Slam = true
			Slamming = false
			Slam_Sound_Effect.pitch_scale = randf_range(0.95,1.05)
			Slam_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
			Slam_Sound_Effect.play()
			if Slam_Area_Enabled && is_multiplayer_authority():
				var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
				var Shape: SphereShape3D = SphereShape3D.new()
				Shape.radius = Slam_Area_Radius
				var Query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
				Query.shape = Shape
				Query.transform = Transform3D(Basis.IDENTITY,global_position + Vector3.UP * 0.5)
				Query.collision_mask = 1
				Query.exclude = [self]
				var Slam_Results: Array[Dictionary] = Space_State.intersect_shape(Query,64)
				for Slam_Result: Dictionary in Slam_Results:
					var Slam_Body: Node3D = Slam_Result.get("collider") as Node3D
					if Slam_Body == null:
						continue
					var Slam_Target: Node = Slam_Body
					while Slam_Target && !Slam_Target.is_in_group("Player") && !Slam_Target.is_in_group("Enemy") && Slam_Target.name != "Player":
						Slam_Target = Slam_Target.get_parent()
					if Slam_Target == null || Slam_Target == self:
						continue
					if !("Take_Damage" in Slam_Target):
						continue
					var Slam_Distance: float = global_position.distance_to(Slam_Target.global_position)
					var Slam_Falloff: float = clamp(1.0 - (Slam_Distance / max(Slam_Area_Radius,0.01)),0.15,1.0)
					var Slam_Calculated_Damage: int = max(1,int(round(float(Slam_Area_Damage) * Slam_Falloff)))
					var Slam_Direction: Vector3 = Slam_Target.global_position - global_position
					Slam_Direction.y = 0.0
					if Slam_Direction.length_squared() < 0.001:
						Slam_Direction = -global_transform.basis.z
					Slam_Direction = Slam_Direction.normalized()
					var Slam_Knockback: Vector3 = Slam_Direction * Slam_Area_Knockback * Slam_Falloff + Vector3.UP * Slam_Area_Knockback_Up * Slam_Falloff
					Slam_Target.Take_Damage(Slam_Calculated_Damage,Slam_Knockback)
					if Damage_Number != null:
						Damage_Number.Spawn_At(get_tree(),Slam_Target,Slam_Target.global_position + Vector3.UP * 1.5,Slam_Calculated_Damage)
			if Input.is_action_just_pressed("Crouch"):
				var Horizontal_Velocity: Vector3 = Vector3(velocity.x,0,velocity.z)
				Sliding = true
				Freelooking = true
				Slide_Timer = Slide_Timer_Maximum
				if Input_Direction != Vector2.ZERO:
					Slide_Vector = Vector2(Input_Direction.x,-1.0)
				else:
					Slide_Vector = Vector2(0,-1.0)
				var New_Speed: float = min(Horizontal_Velocity.length() + Slam_Slide_Boost,Maximum_Chained_Speed)
				var Slide_Direction: Vector3 = (transform.basis * Vector3(Slide_Vector.x,0,Slide_Vector.y)).normalized()
				velocity.x = Slide_Direction.x * New_Speed
				velocity.z = Slide_Direction.z * New_Speed
			else:
				Is_Crouching_Toggled = false
		else:
			var Random_Walking_Sound_Effect: AudioStreamPlayer3D = Walking_Sound_Effects.pick_random()
			Random_Walking_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
			Random_Walking_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
			Random_Walking_Sound_Effect.play()
			if !Grappling && Last_Velocity.y < -Minimum_Fall_Velocity && !Movement_Locked:
				MovementAPI.Dispatch("Player_Landed",[self,abs(Last_Velocity.y)])
				var Excess_Speed: float = abs(Last_Velocity.y) - Minimum_Fall_Velocity
				var Calculated_Damage: int = MovementAPI.Modify_Int("Player_Fall_Damage",int(Excess_Speed * Fall_Damage_Multiplier),[self])
				var Previous_Health: int = Health
				if !OS.is_debug_build():
					Health = max(0,Health - Calculated_Damage)
				if Calculated_Damage > 0 && !GameManager.No_Flash && !OS.is_debug_build():
					var Damage_Overlay: ColorRect = Damage_Flash
					if Damage_Overlay != null:
						Damage_Overlay.visible = true
						Damage_Overlay.modulate.a = 0.4
						if Damage_Flash_Tween && Damage_Flash_Tween.is_running():
							Damage_Flash_Tween.kill()
						Damage_Flash_Tween = create_tween()
						Damage_Flash_Tween.tween_property(Damage_Overlay,"modulate:a",0.0,0.3)
						Damage_Flash_Tween.tween_callback(func(): Damage_Overlay.visible = false)
				if Health <= 0 && Previous_Health > 0:
					Last_Kill_Weapon = "Gravity"
	Just_Landed_From_Slam = false
	if Driving:
		# The movement code above decides shape visibility every frame,so the body is hidden again here,after it,while the camera's guns stay untouched.
		Set_Body_Visibility(false)
		Third_Person_Camera.current = false
		if Camera:
			Camera.current = true
	elif Third_Person_Mode == 0 || !is_multiplayer_authority():
		Third_Person_Camera.current = false
		if Face && is_multiplayer_authority():
			Face.visible = false
	else:
		Third_Person_Camera.current = true
		if Face:
			Face.visible = true
		var Camera_Offset_Position: Vector3 = Third_Person_Front_Position
		var Camera_Offset_Rotation: Vector3 = Third_Person_Front_Rotation
		if Third_Person_Mode == 2:
			Camera_Offset_Position = Third_Person_Back_Position
			Camera_Offset_Rotation = Third_Person_Back_Rotation
		# Orbit from the look direction (body and neck yaw plus head pitch) so looking up and down
		# moves the camera vertically instead of keeping it on a flat horizontal plane.
		var Look_Basis: Basis = Head.global_transform.basis
		var Camera_Pivot: Vector3 = global_position + Vector3.UP * Third_Person_Look_Height
		var Camera_Target_Position: Vector3 = Camera_Pivot + Look_Basis * Camera_Offset_Position
		var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Camera_Pivot,Camera_Target_Position,1)
		Query.exclude = [self]
		var Result: Dictionary = Space_State.intersect_ray(Query)
		if Result:
			Camera_Target_Position = Result.position
		var Camera_Basis: Basis = Look_Basis * Basis.from_euler(Vector3(deg_to_rad(Camera_Offset_Rotation.x),deg_to_rad(Camera_Offset_Rotation.y),deg_to_rad(Camera_Offset_Rotation.z)))
		Third_Person_Camera.global_transform = Transform3D(Camera_Basis,Camera_Target_Position)

# Spends stamina while a sprint is actually carrying the player somewhere and faster still while sliding,refills it once they stop and returns whether a sprint is affordable this frame.
func Update_Stamina(delta: float,Should_Sprint: bool) -> bool:
	# A debug build is played from the editor and never pays for movement,so the tank is held full and a sprint is always affordable.
	if OS.is_debug_build():
		Current_Stamina = Maximum_Stamina
		Stamina_Regeneration_Timer = 0.0
		Stamina_Exhausted = false
		return Should_Sprint
	var Stamina_Available: bool = !Stamina_Exhausted && Current_Stamina > 0.0
	# A slide is paid for by the second,so it drains far faster than the sprint that led into it and keeps charging even after the sprint key is let go;an empty tank never refuses or cuts a slide short.
	if Sliding && !Driving:
		Current_Stamina = maxf(0.0,Current_Stamina - Slide_Stamina_Drain_Rate * delta)
		Stamina_Regeneration_Timer = Stamina_Regeneration_Delay
		if Current_Stamina <= 0.0:
			Stamina_Exhausted = true
			Stamina_Available = false
	elif Should_Sprint && Stamina_Available && Input_Direction != Vector2.ZERO && !Driving:
		Current_Stamina = maxf(0.0,Current_Stamina - Stamina_Drain_Rate * delta)
		Stamina_Regeneration_Timer = Stamina_Regeneration_Delay
		if Current_Stamina <= 0.0:
			Stamina_Exhausted = true
			Stamina_Available = false
	elif Stamina_Regeneration_Timer > 0.0:
		Stamina_Regeneration_Timer = maxf(0.0,Stamina_Regeneration_Timer - delta)
	else:
		Current_Stamina = minf(Maximum_Stamina,Current_Stamina + Stamina_Regeneration_Rate * delta)
		if Stamina_Exhausted:
			Stamina_Exhausted = false
			Stamina_Available = true
	return Should_Sprint && Stamina_Available

# Pays a one-off cost for a burst action,holds back the refill and reports whether there was enough stamina to pay it.
func Spend_Stamina(Amount: float) -> bool:
	# Debug plays for free,so nothing that asks to be paid for is ever refused there.
	if OS.is_debug_build():
		return true
	if Amount > 0.0 && (Stamina_Exhausted || Current_Stamina < Amount):
		return false
	Current_Stamina = maxf(0.0,Current_Stamina - Amount)
	Stamina_Regeneration_Timer = Stamina_Regeneration_Delay
	if Current_Stamina <= 0.0:
		Stamina_Exhausted = true
	return true

func Set_Portal_Cooldown(time: float) -> void:
	Portal_Cooldown = maxf(Portal_Cooldown,time)

func Give_Portal_Gun() -> void:
	if Has_Portal_Gun:
		return
	Has_Portal_Gun = true
	var Gun: Node3D = Weapons.get_node_or_null("Portal Gun") as Node3D
	if Gun == null:
		var Portal_Gun_Scene: PackedScene = load("res://Scenes/Gameplay/Weapons/Portal Gun.tscn")
		if Portal_Gun_Scene:
			Gun = Portal_Gun_Scene.instantiate()
		else:
			Gun = Node3D.new()
		Gun.name = "Portal Gun"
		Gun.visible = false
		Weapons.add_child(Gun)
	var Body_Gun: Node3D = Gun.duplicate()
	Body_Gun.set_script(null)
	for Child: Node in Body_Gun.get_children():
		if Child.get_script():
			Child.set_script(null)
	Body_Gun.visible = false
	Body_Weapons.add_child(Body_Gun)
	var Open_Nodes: Array[Node] = [Body_Gun]
	while Open_Nodes.size() > 0:
		var Node_To_Set: Node = Open_Nodes.pop_back()
		if Node_To_Set is VisualInstance3D:
			Node_To_Set.layers = 8
		Open_Nodes.append_array(Node_To_Set.get_children())
	Portal_Gun_Weapon = Gun
	var Guns_Controller: Node = Weapons
	if Guns_Controller.get("Gun_List") is Array:
		var Existing: Array = Guns_Controller.Gun_List
		if !Existing.has(Gun):
			Existing.append(Gun)
		Guns_Controller.Gun_List = Existing
	if Guns_Controller.has_method("Update_Gun_List"):
		Guns_Controller.call("Update_Gun_List")
	if Gun.has_method("Activate"):
		Gun.Activate()

func _process(_delta: float) -> void:
	if !is_multiplayer_authority():
		return
	if Grenades_Left:
		if Grenade_Held:
			Grenades_Left.text = str(Grenades) + " | " + str(int(Grenade_Charge * 100)) + "%"
		else:
			Grenades_Left.text = str(Grenades)
	if Health <= 0:
		Dead = true
		set_physics_process(false)
		set_process(false)
		hide()

@rpc("any_peer","call_local","reliable")
func Take_Damage(Amount: int,Knockback: Vector3,Attacker_Identifier: int = 0,Weapon: String = "") -> void:
	Amount = maxi(0,MovementAPI.Modify_Int("Player_Damaged",Amount,[self,Weapon]))
	if !OS.is_debug_build():
		Health = clamp(Health - Amount,0,MovementAPI.Modify_Int("Player_Maximum_Health",100))
	if Amount > 0 && !Dead && !GameManager.No_Flash:
		var Damage_Overlay: ColorRect = Damage_Flash
		if Damage_Overlay != null:
			Damage_Overlay.visible = true
			Damage_Overlay.modulate.a = 0.4
			if Damage_Flash_Tween && Damage_Flash_Tween.is_running():
				Damage_Flash_Tween.kill()
			Damage_Flash_Tween = create_tween()
			Damage_Flash_Tween.tween_property(Damage_Overlay,"modulate:a",0.0,0.3)
			Damage_Flash_Tween.tween_callback(func(): Damage_Overlay.visible = false)
	if Knockback != Vector3.ZERO:
		velocity += Knockback
	if Attacker_Identifier > 0:
		Last_Attacker_Identifier = Attacker_Identifier
		Last_Kill_Weapon = Weapon
	if Stage_Mode && Amount > 0:
		var Stage_Node: Node = get_tree().root.get_node_or_null("Stage")
		if Stage_Node && Stage_Node.has_method("Player_Took_Damage"):
			Stage_Node.Player_Took_Damage(Amount)
	if Health <= 0 && !Dead:
		MovementAPI.Dispatch("Player_Died",[self,Weapon])

@rpc("any_peer","call_local","reliable")
func Apply_Flash(Intensity: float) -> void:
	if Intensity <= 0.0:
		return
	if Flash_Overlay == null:
		return
	Flash_Overlay.visible = true
	Flash_Overlay.color = Color(1,1,1,1)
	if Flash_Tween && Flash_Tween.is_running():
		Flash_Tween.kill()
	var Maximum_Blind_Duration: float = Maximum_Blind_Duration_Multiplier * Intensity
	var Fade_Out_Duration: float = Flash_Fade_Out_Duration_Multiplier * Intensity
	Flash_Overlay.modulate.a = clamp(Intensity,Minimum_Flash_Intensity,1.0)
	Flash_Tween = create_tween()
	Flash_Tween.tween_interval(Maximum_Blind_Duration)
	Flash_Tween.tween_property(Flash_Overlay,"modulate:a",0.0,Fade_Out_Duration)
	Flash_Tween.tween_callback(func(): Flash_Overlay.visible = false)

func Apply_Heal_Flash() -> void:
	if GameManager.No_Flash:
		return
	var Overlay: ColorRect = Heal_Flash
	if Overlay == null:
		return
	Overlay.visible = true
	Overlay.modulate.a = 0.35
	if Heal_Flash_Tween && Heal_Flash_Tween.is_running():
		Heal_Flash_Tween.kill()
	Heal_Flash_Tween = create_tween()
	Heal_Flash_Tween.tween_property(Overlay,"modulate:a",0.0,0.4)
	Heal_Flash_Tween.tween_callback(func(): Overlay.visible = false)
