# ============================================================================
#  Enemy
# ----------------------------------------------------------------------------
# The melee enemy: paths to a player with a NavigationAgent3D, swings when the hit area finds someone close and dies when Health runs out.
#
# signal Died - fired exactly once on death, for stage and map logic that counts kills or reacts to them.
#
#  Navigation and combat settings:
#   Speed - how fast the enemy moves
#   Damage - base damage on attack
#   Attack_Cooldown - time between swings
#   Attack_Range - how close the player must be for a swing to land
#   Knockback_Force - how much push the enemy gives on attack
#   Path_Desired_Distance / Target_Desired_Distance - navigation tolerances
#   Health - starting health
#   Activation_Distance - how close the player must be for the chase to start
#
#  The enemy travels through portals preserving its speed and direction.
#
# Modified by MovementAPI hooks: Enemy_Speed, Enemy_Health, Enemy_Damaged, Enemy_Attack
# ============================================================================

extends CharacterBody3D
class_name Enemy

@onready var Pathfinding: NavigationAgent3D = $Pathfinding
@onready var Collision_Detection: Area3D = $"Collision Detection"

@export var Speed: float = 19.0
@export var Damage: int = 40
@export var Attack_Cooldown: float = 1.0
# How close the player has to be for a swing to land;the hit area only ever covers arm's length,so this is what lets the enemy attack from where it actually stops instead of waiting for someone to walk into it.
@export var Attack_Range: float = 3.0
@export var Knockback_Force: float = 5.0
@export var Path_Desired_Distance: float = 2.0
@export var Target_Desired_Distance: float = 0.5
@export var Health: int = 100
@export var Activation_Distance: float = 25.0
@export var Spawn_Protection_Time: float = 0.75

@export var Knockback_Deceleration: float = 0.1
var Can_Damage: bool = true
var Dead: bool = false
var Activated: bool = false
# Counts down between swings,so the attack cadence lives on the frame rather than on an awaited timer that overlaps itself.
var Attack_Timer: float = 0.0
var Gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var Target: Node3D
var Knockback_Timer: float = 0.0
# Speed after mods have had their say,refreshed once a physics frame.
var Modified_Speed: float = 0.0

signal Died

# Wires the hit area,applies whatever mods did to Health,arms the spawn protection window,announces the spawn and takes the first navigation target once a frame has passed.
func _ready() -> void:
	Collision_Detection.body_entered.connect(Body_Detected)
	Collision_Detection.area_entered.connect(Body_Detected)
	Pathfinding.path_desired_distance = Path_Desired_Distance
	Pathfinding.target_desired_distance = Target_Desired_Distance
	Health = MovementAPI.Modify_Int("Enemy_Health",Health,[self])
	Can_Damage = false
	get_tree().create_timer(Spawn_Protection_Time).timeout.connect(func(): Can_Damage = true)
	MovementAPI.Dispatch("Enemy_Spawned",[self])
	Acquire_Target()
	await get_tree().physics_frame
	if is_instance_valid(Target):
		Pathfinding.target_position = Target.global_position

# Picks who to chase: an existing living non-enemy target is kept,then the multiplayer authority is preferred over any other player and fellow enemies are never chosen.
func Acquire_Target() -> void:
	# Debug builds make the enemies blind,so a map can be tested without a chase starting up.
	# Also blind enemies if Blind_Enemies flag is true on the player
	if OS.is_debug_build():
		Target = null
		return
	if is_instance_valid(Target) && !Target.is_in_group("Enemy"):
		return
	Target = null
	var Best_Target: Node3D = null
	for Candidate: Node in get_tree().get_nodes_in_group("Player"):
		# If Blind_Enemies is true on the player, skip them
		if Candidate.Blind_Enemies and not OS.is_debug_build():
			continue
		if Candidate.is_multiplayer_authority():
			Best_Target = Candidate
		elif Best_Target == null:
			Best_Target = Candidate
	if is_instance_valid(Best_Target):
		Target = Best_Target

# Watches Health outside the physics step so a killing blow registers on the very frame it lands: counts the kill,tells mods,emits Died and frees the enemy once.
func _process(_delta: float) -> void:
	if Health <= 0 && !Dead:
		Dead = true
		GameManager.Enemies_Killed += 1
		MovementAPI.Dispatch("Enemy_Died",[self])
		Died.emit()
		queue_free()

# One frame of behaviour: refreshes the modded speed,applies gravity,lets a knockback shove interrupt the approach,re-checks the hit area,waits for activation range and then follows the navigation path or stands down facing the target.
func _physics_process(delta: float) -> void:
	Modified_Speed = MovementAPI.Modify_Float("Enemy_Speed",Speed,[self])
	Attack_Timer = maxf(0.0,Attack_Timer - delta)
	if !is_on_floor():
		velocity.y -= Gravity * delta
	# While the knockback timer runs only deceleration and sliding happen,so being hit visibly breaks the chase instead of layering on top of it.
	if Knockback_Timer > 0.0:
		Knockback_Timer -= delta
		velocity.x = move_toward(velocity.x,0,Knockback_Deceleration * Speed * delta)
		velocity.z = move_toward(velocity.z,0,Knockback_Deceleration * Speed * delta)
		move_and_slide()
		return
	# Re-checking the overlaps every frame catches anyone already standing inside the area when spawn protection lifted,whose enter signal was dropped while damage was off.
	if Can_Damage:
		for Body: Node3D in Collision_Detection.get_overlapping_bodies():
			Body_Detected(Body)
		for Area: Area3D in Collision_Detection.get_overlapping_areas():
			Body_Detected(Area)
	if !is_instance_valid(Target):
		Acquire_Target()
	if !is_instance_valid(Target):
		Activated = false
		velocity.x = move_toward(velocity.x,0,Modified_Speed)
		velocity.z = move_toward(velocity.z,0,Modified_Speed)
		move_and_slide()
		return
	# The enemy idles at spawn until the player is within Activation_Distance on the flat plane,so distant enemies never path across the whole map.
	if !Activated:
		var Horizontal_Distance: float = Vector3(Target.global_position.x,0,Target.global_position.z).distance_to(Vector3(global_position.x,0,global_position.z))
		if Horizontal_Distance <= Activation_Distance:
			Activated = true
		else:
			velocity.x = move_toward(velocity.x,0,Modified_Speed)
			velocity.z = move_toward(velocity.z,0,Modified_Speed)
			move_and_slide()
			return
	if is_instance_valid(Target):
		Pathfinding.target_position = Target.global_position
	# Swings land by distance as well as by the hit area:the player is attacked whenever they are inside Attack_Range,so standing still in front of the enemy is no longer a safe way to avoid it.
	if Attack_Timer <= 0.0 && global_position.distance_to(Target.global_position) <= Attack_Range:
		Attempt_Attack(Target)
	# Path finished:stop moving and face the target rather than jittering against the goal point.
	var Distance_To_Target: float = global_position.distance_to(Target.global_position)
	if Activated && Pathfinding.is_navigation_finished() && Distance_To_Target <= Target_Desired_Distance * 2.0:
		velocity.x = move_toward(velocity.x,0,Modified_Speed)
		velocity.z = move_toward(velocity.z,0,Modified_Speed)
		var Look_Position: Vector3 = Vector3(Target.global_position.x,global_position.y,Target.global_position.z)
		if global_position.distance_squared_to(Look_Position) > 0.001:
			look_at(Look_Position,Vector3.UP)
		move_and_slide()
		return
	var Next_Path_Position: Vector3 = Pathfinding.get_next_path_position()
	# A path that finished while the player is still out of swing range means the navigation agent gave up early,so the last stretch is walked straight at the player instead of standing about.
	if Pathfinding.is_navigation_finished():
		Next_Path_Position = Target.global_position
	var Current_Position: Vector3 = global_position
	var Direction: Vector3 = Current_Position.direction_to(Next_Path_Position)
	Direction.y = 0 
	Direction = Direction.normalized()
	velocity.x = Direction.x * Modified_Speed
	velocity.z = Direction.z * Modified_Speed
	# The aim point is flattened to this enemy's own height so look_at never tips it over,and the distance guard skips it when already in place where the direction would be near zero.
	var Look_Position: Vector3 = Vector3(Target.global_position.x,global_position.y,Target.global_position.z)
	if global_position.distance_squared_to(Look_Position) > 0.001:
		look_at(Look_Position,Vector3.UP)
	move_and_slide()

# Resolves whatever shape was hit up to the actor that owns it and hands anything that is a player to the swing.
func Body_Detected(Node_Hit: Node3D) -> void:
	var Hit_Target: Node = Node_Hit
	# Collision shapes sit on child nodes,so the parents are climbed until a Player or Enemy actor turns up.
	while Hit_Target && !Hit_Target.is_in_group("Player") && !Hit_Target.is_in_group("Enemy") && Hit_Target.name != "Player":
		Hit_Target = Hit_Target.get_parent()
	# Only players are hurt: enemies pressing against each other does nothing,so melee enemies cannot chew through their own side.
	if Hit_Target && Hit_Target.is_in_group("Player"):
		Attempt_Attack(Hit_Target)

# Applies the modded attack to the victim with knockback,records the hit and holds the next swing back for Attack_Cooldown;spawn protection and the cooldown both gate it,so the cadence can never overlap itself.
func Attempt_Attack(Victim: Node) -> void:
	if !Can_Damage || Attack_Timer > 0.0 || !is_instance_valid(Victim):
		return
	Victim.Take_Damage(MovementAPI.Modify_Int("Enemy_Attack",Damage,[self,Victim]),-global_transform.basis.z * Knockback_Force)
	GameManager.Record_Hit()
	Attack_Timer = Attack_Cooldown

# The only way anything hurts this enemy: mods get the final say on the amount,Health drops and a real knockback direction adds to velocity and takes over the movement briefly.
func Take_Damage(Amount: int,Knockback: Vector3 = Vector3.ZERO) -> void:
	if Health <= 0:
		return
	Health -= maxi(0,MovementAPI.Modify_Int("Enemy_Damaged",Amount,[self]))
	if Knockback != Vector3.ZERO:
		velocity += Knockback
		# A quarter of a second of knockback control: long enough for the shove to read,short enough that the chase resumes right after.
		Knockback_Timer = 0.25
