# ============================================================================
#  Car
# ----------------------------------------------------------------------------
# The drivable car: it simulates only on the machine whose player is behind the wheel, and a car moving fast enough is a weapon that hits with its own speed.
#
# While nobody is driving the body is frozen with its velocities zeroed, so an idle car neither runs nor drifts, and the player who climbs in hands itself over through Player.gd.
# ============================================================================

extends VehicleBody3D
class_name Car

@onready var Body_Detection: Area3D = $"Body Detection"

# Handling numbers: how far the wheels can lock,the rate steering eases toward that lock,and the forces behind the throttle and the brake.
@export var Maximum_Steering: float = 0.65
@export var Steering_Speed: float = 3.0
@export var Engine_Power: float = 10000.0
@export var Braking_Power: float = 400.0
# How long the engine keeps running after the car drives into water,and how long it takes to dry out again on land.
@export var Water_Breakdown_Time: float = 4.0
# How far below the chassis origin the wheels sit:the water check probes the wheel line,not the middle of the body.
@export var Water_Probe_Depth: float = 0.8
# How hard a car hit shoves whatever it ran into,and how fast it has to be moving before the bump counts as an attack at all.
@export var Knockback_Force: float = 5.0
@export var Minimum_Hit_Speed: float = 5.0

# The player behind the wheel,assigned by Player.gd when they climb in and cleared when they get out - a null seat means nobody is driving.
var Player: CharacterBody3D = null

# How far the engine has flooded:0 on dry land and 1 when it is dead. It climbs while the car sits in water
# and drains back out once the car is back on land,so a quick dip only costs power while a parked car drowns.
var Breakdown: float = 0.0

# Connects the area that senses whatever the car runs into,which is what turns a fast drive into a hit.
func _ready() -> void:
	Body_Detection.body_entered.connect(On_Body_Detected)

# The car simulates only where it is driven: the machine holding the car's authority with a player at the wheel unfreezes it and switches physics on;everywhere else it is frozen,velocities zeroed,so an idle car neither runs nor drifts.
func _process(_delta: float) -> void:
	var Is_Driven: bool = is_multiplayer_authority() && Player != null
	if freeze && Is_Driven:
		freeze = false
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		set_physics_process(true)
	elif !freeze && !Is_Driven:
		freeze = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		set_physics_process(false)

# Input for the driver only: steering eases toward the requested angle over delta,the brake action and the crouch action both stop the wheels,and everything else is engine force scaled by the throttle axis.
func _physics_process(delta: float) -> void:
	if Player == null || !Player.is_multiplayer_authority():
		return
	# Water floods the engine slowly instead of killing it outright:the power fades over Water_Breakdown_Time
	# while the car sits in the pool,and only a fully flooded engine cuts out and locks the wheels.
	# The driver stays seated through all of it.
	var Breakdown_Rate: float = delta / max(Water_Breakdown_Time,0.001)
	if GameManager.Is_In_Water(global_position,Water_Probe_Depth):
		Breakdown = min(Breakdown + Breakdown_Rate,1.0)
	else:
		Breakdown = max(Breakdown - Breakdown_Rate,0.0)
	if Breakdown >= 1.0:
		engine_force = 0.0
		brake = Braking_Power
		return
	var Steer_Input: float = Input.get_axis("Left","Right")
	var Target_Steering: float = Steer_Input * Maximum_Steering
	# move_toward ramps the wheels toward the requested lock instead of snapping them over,so a tap on the key does not flick the steering to full angle.
	steering = move_toward(steering,Target_Steering,Steering_Speed * delta)
	var Acceleration_Input: float = Input.get_axis("Backward","Forward")
	var Braking: bool = Input.is_action_pressed("Brake") || Input.is_action_pressed("Crouch")
	if Braking:
		brake = Braking_Power
		engine_force = 0.0
	else:
		brake = 0.0
		engine_force = Acceleration_Input * Engine_Power * (1.0 - Breakdown)

# A car only hurts at speed: whatever player or enemy it struck takes the car's own velocity as the damage,with the driver credited over the network when there is a peer.
func On_Body_Detected(Body: Node3D) -> void:
	if Player == null || !Player.is_multiplayer_authority():
		return
	# Crawling into someone is just a bump - only a car moving above Minimum_Hit_Speed units a second counts as an attack.
	if linear_velocity.length() < Minimum_Hit_Speed:
		return
	# The driver's own body touching the car from the inside is not a hit.
	if Body == Player:
		return
	if Body.is_in_group("Player"):
		# Knockback pushes along the car's travel direction,away from its nose.
		var Knockback: Vector3 = -global_transform.basis.z * Knockback_Force
		var Attacker_Identifier: int = 0
		if Player && Player.name.is_valid_int():
			Attacker_Identifier = int(Player.name)
		if multiplayer.has_multiplayer_peer():
			Body.Take_Damage.rpc(int(linear_velocity.length()),Knockback,Attacker_Identifier,"Car")
		else:
			Body.Take_Damage(int(linear_velocity.length()),Knockback)
	# Enemies take the same impact damage directly through their own Take_Damage,applying the car's speed as the amount but without the network call the player branch makes.
	elif Body.is_in_group("Enemy"):
		if Body.has_method("Take_Damage"):
			Body.Take_Damage(int(linear_velocity.length()),-global_transform.basis.z * Knockback_Force)
