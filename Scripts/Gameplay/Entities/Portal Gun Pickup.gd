# ============================================================================
#  Portal Gun Pickup
# ----------------------------------------------------------------------------
# The portal gun lying in the world: it turns slowly above the floor so it can be spotted, and walking into it hands the player the portal gun weapon.
#
# Only one of these exists in a match, so there is never more than one portal gun to find.
# ============================================================================

extends Node3D
class_name PortalGunPickup

# The player who picked it up,so the gun is not offered out again while it is already held.
@onready var Collision_Detection: Area3D = $"Collision Detection"
@onready var Model: Node3D = $Model

# How fast the model turns,so it catches the eye without spinning like a coin.
@export var Spin_Speed: float = 1.2
# How far the model bobs up and down,which keeps it looking alive even when the player is far away.
@export var Bob_Height: float = 0.12
# How fast the model bobs.
@export var Bob_Speed: float = 1.6

# The height the model starts at,so the bob moves up and down around the spot the gun was placed rather than drifting away.
var Base_Height: float = 0.0
var Elapsed: float = 0.0


# Starts the model turning above the floor and listens for a player walking into it.
func _ready() -> void:
	if Model:
		Base_Height = Model.position.y
	if Collision_Detection:
		Collision_Detection.body_entered.connect(Body_Entered)
	if Engine.has_singleton("MovementAPI") || has_node("/root/MovementAPI"):
		MovementAPI.Dispatch("Portal_Gun_Spawned",[self])


# Spins the model and bobs it up and down.
func _process(delta: float) -> void:
	if !Model:
		return
	Elapsed += delta
	Model.rotate_y(delta * Spin_Speed)
	Model.position.y = Base_Height + sin(Elapsed * Bob_Speed) * Bob_Height


# Hands the portal gun to a player who walks into it,then the gun leaves the world because there is only one of it.
func Body_Entered(Body: Node3D) -> void:
	if !Body.is_in_group("Player") || !Body.is_multiplayer_authority():
		return
	if !Body.has_method("Give_Portal_Gun"):
		return
	Body.Give_Portal_Gun()
	MovementAPI.Dispatch("Portal_Gun_Collected",[Body])
	# The gun is taken out of the world on every machine at once,through the network when there is a peer.
	if multiplayer.has_multiplayer_peer():
		Despawn.rpc()
	else:
		queue_free()


# The network removal entry point:any peer may call it and it runs locally too,but only the server frees the gun,so one pickup removes it everywhere exactly once.
@rpc("any_peer","call_local","reliable")
func Despawn() -> void:
	if multiplayer.is_server() && multiplayer.has_multiplayer_peer():
		queue_free()
