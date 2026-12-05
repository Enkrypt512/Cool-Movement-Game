# ============================================================================
#  Ram Enemy
# ----------------------------------------------------------------------------
# The flying ram: circles high above the player until it is allowed to attack, dives at them, then swoops away and up to climb back to altitude before circling again.
#
# signal Died - fired exactly once on death, for stage and map logic that counts kills or reacts to them.
#
#  Stats:
#   Speed - horizontal orbit speed
#   Dive_Speed - how fast it dives at the player
#   Swoop_Speed - how fast it swoops back up
#   Damage - damage on hit
#   Attack_Cooldown - time between dives
#   Knockback_Force - push on hit
#   Health - starting health
#   Spawn_Protection_Time - invulnerability time after spawning
#
#  Flight settings:
#   Hover_Altitude - how high it circles
#   Circle_Radius - how far from the player it orbits
#   Activation_Distance - how close the player must be for a dive to be allowed
#
#  The ram travels through portals preserving its speed and direction.
#
# Modified by MovementAPI hooks: Enemy_Speed, Enemy_Health, Enemy_Damaged, Enemy_Attack
# ============================================================================

extends CharacterBody3D
class_name RamEnemy

@onready var Collision_Detection: Area3D = $"Collision Detection"

@export_group("Stats")
@export var Speed: float = 60.0
@export var Dive_Speed: float = 30.0
@export var Swoop_Speed: float = 20.0
@export var Damage: int = 25
@export var Attack_Cooldown: float = 3.0
@export var Knockback_Force: float = 5.0
@export var Health: int = 100
@export var Spawn_Protection_Time: float = 0.75

@export_group("Flight Settings")
@export var Hover_Altitude: float = 50.0
@export var Circle_Radius: float = 200.0
@export var Activation_Distance: float = 30.0

var Player: Node3D = null
var Can_Damage: bool = true
var Circle_Angle: float = 0.0
var Cached_Player_Position: Vector3 = Vector3.ZERO
var Dead: bool = false
# Speed after mods have had their say,refreshed once a physics frame.
var Modified_Speed: float = 0.0
var Circling: bool = true
var Diving: bool = false
var Swoop_Up: bool = false
var Activated: bool = false


signal Died

# Finds the player,wires the hit area,applies modded Health,announces the spawn to mods and holds damage off for Spawn_Protection_Time.
func _ready() -> void:
	Acquire_Player()
	Collision_Detection.body_entered.connect(On_Body_Detected)
	Collision_Detection.area_entered.connect(On_Body_Detected)
	Can_Damage = false
	Health = MovementAPI.Modify_Int("Enemy_Health",Health,[self])
	MovementAPI.Dispatch("Enemy_Spawned",[self])
	get_tree().create_timer(Spawn_Protection_Time).timeout.connect(func(): Can_Damage = true)

# Picks the player to fly at - the multiplayer authority when there is one - and caches where they stood,which is the position all the flight maths aim at even if the player disappears.
func Acquire_Player() -> void:
	# Debug builds make the enemies blind,so a map can be tested without a chase starting up.
	if OS.is_debug_build():
		Player = null
		return
	if is_instance_valid(Player) && !Player.is_in_group("Enemy"):
		return
	Player = null
	for Potential: Node in get_tree().get_nodes_in_group("Player"):
		if !is_instance_valid(Potential) || Potential == self || Potential.is_in_group("Enemy"):
			continue
		if Potential.is_multiplayer_authority():
			Player = Potential
			break
	if is_instance_valid(Player):
		Cached_Player_Position = Player.global_position

# The whole attack pattern as one state machine: orbit at Hover_Altitude until damage is allowed,dive at the cached position,then swoop away and up until back at altitude before circling again.
func _physics_process(delta: float) -> void:
	Modified_Speed = MovementAPI.Modify_Float("Enemy_Speed",Speed,[self])
	if !is_instance_valid(Player):
		Acquire_Player()
	if !is_instance_valid(Player):
		return
	Cached_Player_Position = Player.global_position
	if !Activated && global_position.distance_to(Cached_Player_Position) <= Activation_Distance:
		Activated = true
	if !Activated:
		# Until it is in range the ram flies straight down at the player instead of waiting in the sky:it spawns high above the floor,so distance based activation on its own would leave it hovering at spawn height forever.
		var Approach_Direction: Vector3 = (Cached_Player_Position - global_position).normalized()
		velocity = Approach_Direction * Modified_Speed
		# The guard skips both a zero length direction and a straight vertical one,where look_at has no up axis to work with.
		if velocity.length_squared() > 0.1 && absf(velocity.normalized().dot(Vector3.UP)) < 0.999:
			look_at(global_position + velocity,Vector3.UP)
		move_and_slide()
		return
	if Circling:
		# Advancing the angle by Speed divided by Circle_Radius each second keeps the orbit's ground speed equal to Modified_Speed whatever the radius.
		Circle_Angle += delta * (Modified_Speed / Circle_Radius)
		var Circle_Target_X: float = Cached_Player_Position.x + cos(Circle_Angle) * Circle_Radius
		var Circle_Target_Z: float = Cached_Player_Position.z + sin(Circle_Angle) * Circle_Radius
		var Circle_Target_Y: float = Cached_Player_Position.y + Hover_Altitude
		var Circle_Target_Position: Vector3 = Vector3(Circle_Target_X,Circle_Target_Y,Circle_Target_Z)
		var Circle_Direction: Vector3 = (Circle_Target_Position - global_position).normalized()
		velocity = Circle_Direction * Modified_Speed
		if velocity.length_squared() > 0.1 && absf(velocity.normalized().dot(Vector3.UP)) < 0.999:
			look_at(global_position + velocity,Vector3.UP)
		# The dive begins only once damage is allowed again,so spawn protection doubles as the delay before the opening attack.
		if Can_Damage:
			Circling = false
			Diving = true
			Swoop_Up = false
	elif Diving:
		var Dive_Direction: Vector3 = (Cached_Player_Position - global_position).normalized()
		velocity = Dive_Direction * Dive_Speed
		if velocity.length_squared() > 0.1 && absf(velocity.normalized().dot(Vector3.UP)) < 0.999:
			look_at(global_position + velocity,Vector3.UP)
		# Touching the ground or a wall ends the dive even mid-flight,so the enemy cannot keep drilling into the map after a moving target.
		if is_on_floor() || is_on_wall():
			Circling = false
			Diving = false
			Swoop_Up = true
	elif Swoop_Up:
		var Away_Direction: Vector3 = (global_position - Cached_Player_Position)
		Away_Direction.y = 0.0
		Away_Direction = Away_Direction.normalized()
		var Swoop_Target_Direction: Vector3 = (Away_Direction + Vector3.UP).normalized()
		velocity = Swoop_Target_Direction * Swoop_Speed
		if velocity.length_squared() > 0.1 && absf(velocity.normalized().dot(Vector3.UP)) < 0.999:
			look_at(global_position + velocity,Vector3.UP)
		# Reaching Hover_Altitude again closes the cycle: circling resumes and the dive damage goes back on its Attack_Cooldown timer,so dives cannot repeat back to back.
		if global_position.y >= Cached_Player_Position.y + Hover_Altitude:
			Circling = true
			Diving = false
			Swoop_Up = false
			Can_Damage = false
			get_tree().create_timer(Attack_Cooldown).timeout.connect(func() -> void: Can_Damage = true)
	move_and_slide()
	# During the dive the hit area is swept every frame as well as through its signals,so a target crossed at speed still registers.
	if Can_Damage && Diving:
		for Body: Node3D in Collision_Detection.get_overlapping_bodies():
			# A sliding player is popped out of their slide before the hit lands,so the tackle connects with a standing target instead of glancing off.
			if Body.is_in_group("Player"):
				if "Sliding" in Body && Body.Sliding:
					Body.Sliding = false
			On_Body_Detected(Body)
		for Area: Area3D in Collision_Detection.get_overlapping_areas():
			On_Body_Detected(Area)

# Watches Health like every other enemy: count the kill exactly once,announce it to mods,emit Died for the map's listeners and get out of the way.
func _process(_delta: float) -> void:
	if Health <= 0 && !Dead:
		Dead = true
		GameManager.Enemies_Killed += 1
		MovementAPI.Dispatch("Enemy_Died",[self])
		Died.emit()
		queue_free()

# Finds the actor behind the hit shape,applies the modded attack and records it;landed mid-dive it also aborts the dive into the swoop-away phase so the enemy does not drive through the target.
func On_Body_Detected(Node_Hit: Node) -> void:
	if !Can_Damage:
		return
	var Hit_Target: Node = Node_Hit
	# Collision shapes sit on child nodes,so the parents are climbed until a Player or Enemy actor turns up.
	while Hit_Target && !Hit_Target.is_in_group("Player") && !Hit_Target.is_in_group("Enemy"):
		Hit_Target = Hit_Target.get_parent()
	# Only players are hurt: enemies pressed against each other do nothing,so one side's enemies cannot chew through their own ranks.
	if Hit_Target && Hit_Target.is_in_group("Player"):
		Hit_Target.Take_Damage(MovementAPI.Modify_Int("Enemy_Attack",Damage,[self,Hit_Target]),-global_transform.basis.z * Knockback_Force)
		GameManager.Record_Hit()
		Can_Damage = false
		get_tree().create_timer(Attack_Cooldown).timeout.connect(func() -> void: Can_Damage = true)
		if Diving:
			Circling = false
			Diving = false
			Swoop_Up = true
