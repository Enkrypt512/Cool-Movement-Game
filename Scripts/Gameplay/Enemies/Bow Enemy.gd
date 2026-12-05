# ============================================================================
#  Bow Enemy
# ----------------------------------------------------------------------------
# The ranged enemy: paths toward a player, holds position once inside Shooting_Range and looses one arrow per Attack_Cooldown, aimed at chest height rather than at their feet.
#
# signal Died - fired exactly once on death, for stage and map logic that counts kills or reacts to them.
#
#  Movement and combat settings:
#   Speed - how fast the enemy moves
#   Damage - base damage on attack
#   Attack_Cooldown - time between arrows
#   Shooting_Range - how far away the enemy can shoot
#   Target - the current target
#   Arrow - the arrow scene to spawn
#   Health - starting health
#   Knockback_Force - push on hit
#   Path_Desired_Distance / Target_Desired_Distance - navigation tolerances
#
#  The enemy travels through portals preserving its speed and direction.
#
# Modified by MovementAPI hooks: Enemy_Speed, Enemy_Health, Enemy_Damaged, Enemy_Attack
# ============================================================================

extends CharacterBody3D
class_name BowEnemy

@onready var Pathfinding: NavigationAgent3D = $Pathfinding
@onready var Bow: Node3D = $Bow

@export var Speed: float = 19.0
@export var Damage: int = 30
@export var Attack_Cooldown: float = 1.3
@export var Shooting_Range: float = 20.0
@export var Target: Node3D
@export var Arrow: PackedScene = preload("res://Scenes/Gameplay/Weapons/Arrow.tscn")
@export var Health: int = 100
@export var Knockback_Force: float = 5.0
@export var Path_Desired_Distance: float = 2.0
@export var Target_Desired_Distance: float = 0.5
@export var Aim_Height_Offset: float = 1.0
@export var Approach_Range_Factor: float = 0.7
@export var Activation_Distance: float = 30.0

var Gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var Cooldown_Timer: float = 0.0
var Dead: bool = false
# Speed after mods have had their say,refreshed once a physics frame.
var Modified_Speed: float = 0.0
var Activated: bool = false

signal Died

# Sets the navigation tolerances,starts the shoot cooldown at one second so the first arrow is not instant,applies modded Health,announces the spawn and takes the first target once a frame has passed.
func _ready() -> void:
	Pathfinding.path_desired_distance = Path_Desired_Distance
	Pathfinding.target_desired_distance = Target_Desired_Distance
	Cooldown_Timer = 1.0
	Health = MovementAPI.Modify_Int("Enemy_Health",Health,[self])
	MovementAPI.Dispatch("Enemy_Spawned",[self])
	# Seeding the path is deferred a frame because the navigation agent cannot be pointed at anything until the scene has finished positioning its nodes.
	var Deferred_Setup: Callable = func():
		await get_tree().physics_frame
		if is_instance_valid(Target):
			Pathfinding.target_position = Target.global_position
	Deferred_Setup.call_deferred()
	Acquire_Target()

# Keeps an existing living target as is,otherwise scans the Player group - preferring the multiplayer authority - and refreshes the navigation goal when a target is found.
func Acquire_Target() -> void:
	# Debug builds make the archers blind,so a map can be tested without arrows coming in.
	if OS.is_debug_build():
		Target = null
		return
	if is_instance_valid(Target) && !Target.is_in_group("Enemy"):
		return
	Target = null
	var Best_Target: Node3D = null
	for Candidate: Node in get_tree().get_nodes_in_group("Player"):
		if !is_instance_valid(Candidate) || Candidate == self || Candidate.is_in_group("Enemy"):
			continue
		if Candidate.is_multiplayer_authority():
			Best_Target = Candidate
			break
		if Best_Target == null:
			Best_Target = Candidate
	if is_instance_valid(Best_Target):
		Target = Best_Target
		if is_inside_tree() && is_instance_valid(Pathfinding):
			Pathfinding.target_position = Target.global_position

# Death handling shared with the other enemies: count the kill once,tell mods,emit Died and free the node - kept out of the physics step so a killing blow registers on the frame it lands.
func _process(_delta: float) -> void:
	if Health <= 0 && !Dead:
		Dead = true
		GameManager.Enemies_Killed += 1
		MovementAPI.Dispatch("Enemy_Died",[self])
		Died.emit()
		queue_free()

# The archer's frame: refreshes the modded speed,counts the cooldown,reacquires a target when needed,idles outside Activation_Distance,looses arrows on the cooldown and stops closing in once close enough that walking would overshoot.
func _physics_process(delta: float) -> void:
	Modified_Speed = MovementAPI.Modify_Float("Enemy_Speed",Speed,[self])
	if !is_instance_valid(Target):
		Acquire_Target()
	if Cooldown_Timer > 0.0:
		# Counted down on the script rather than through a Timer node,so every archer carries its own rate of fire and never needs a child timer.
		Cooldown_Timer -= delta
	if !is_on_floor():
		velocity.y -= Gravity * delta
	if !is_instance_valid(Target):
		velocity.x = move_toward(velocity.x,0,Modified_Speed)
		velocity.z = move_toward(velocity.z,0,Modified_Speed)
		move_and_slide()
		return
	if is_instance_valid(Target):
		Pathfinding.target_position = Target.global_position
	var Distance_To_Target: float = global_position.distance_to(Target.global_position)
	# Activation is one-way and distance based,so nothing arrows at a player from across the map before the fight has actually started.
	if !Activated:
		if Distance_To_Target <= Activation_Distance:
			Activated = true
	if !Activated:
		velocity.x = move_toward(velocity.x,0,Modified_Speed)
		velocity.z = move_toward(velocity.z,0,Modified_Speed)
		move_and_slide()
		return
	# Facing the player on the flat plane;the distance guard keeps look_at away from a near-zero direction when the archer is already pointed at them.
	var Look_Position: Vector3 = Vector3(Target.global_position.x,global_position.y,Target.global_position.z)
	if global_position.distance_squared_to(Look_Position) > 0.001:
		look_at(Look_Position,Vector3.UP)
	# One arrow per Attack_Cooldown: spawned into the current scene at the bow's own position and aimed at Aim_Height_Offset above the target so the arc lands on them rather than at their feet.
	if Activated && Distance_To_Target <= Shooting_Range && Cooldown_Timer <= 0.0:
		Cooldown_Timer = Attack_Cooldown
		var Arrow_Instance: Node3D = Arrow.instantiate() as Node3D
		var Target_Aim_Position: Vector3 = Target.global_position
		Target_Aim_Position.y += Aim_Height_Offset
		get_tree().current_scene.add_child(Arrow_Instance)
		Arrow_Instance.global_position = Bow.global_position
		Arrow_Instance.look_at(Target_Aim_Position,Vector3.UP)
	# Planting its feet inside Approach_Range_Factor of Shooting_Range keeps the archer from pacing in and out of range while it looses.
	if Pathfinding.is_navigation_finished() || Distance_To_Target <= Shooting_Range * Approach_Range_Factor:
		velocity.x = move_toward(velocity.x,0,Modified_Speed)
		velocity.z = move_toward(velocity.z,0,Modified_Speed)
	else:
		var Next_Path_Position: Vector3 = Pathfinding.get_next_path_position()
		var Current_Position: Vector3 = global_position
		var Direction: Vector3 = Current_Position.direction_to(Next_Path_Position)
		Direction.y = 0
		Direction = Direction.normalized()
		velocity.x = Direction.x * Modified_Speed
		velocity.z = Direction.z * Modified_Speed
	move_and_slide()

# Applies modded damage and shoves velocity with any knockback;unlike the walking enemy there is no knockback window here,so the archer keeps its normal behaviour while being pushed around.
func Take_Damage(Amount: int,Knockback: Vector3 = Vector3.ZERO) -> void:
	Health -= maxi(0,MovementAPI.Modify_Int("Enemy_Damaged",Amount,[self]))
	if Knockback != Vector3.ZERO:
		velocity += Knockback
