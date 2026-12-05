# ============================================================================
#  Flag
# ----------------------------------------------------------------------------
# One team's flag in capture the flag: the map script owns picking it up and sending it home, while this script remembers its state, bobs the model and toggles its collision.
#
# Team picks the colour and bobs the model, At_Base and Held record where the flag is, and the home position is remembered so a dropped flag knows where to go.
# ============================================================================

extends Node3D
class_name Flag

@onready var Collision_Detection: Area3D = $"Collision Detection"
@onready var Model: Node3D = $Model
@onready var Collision_Body: StaticBody3D = $Collision

@export var Team: String = "Blue"
@export var Bob_Height: float = 0.6
@export var Bob_Speed: float = 2.0

# State the map script drives: whether the flag is sitting at its base,who is carrying it and where home is - this script only stores it.
var At_Base: bool = true
var Held: bool = false
var Home_Position: Vector3 = Vector3.ZERO
var Held_By: Node3D = null
# The clock the bob animation runs on,advancing only while nobody is carrying the flag.
var Bob_Time: float = 0.0

# Stores where the flag started so the map can send it home again,and joins the Flag group the capture logic looks for.
func _ready() -> void:
	Home_Position = global_position
	add_to_group("Flag")

# A gentle sine bob on the model while nobody holds it - only the visual moves,so collision and the pickup area never shift underneath it.
func _process(delta: float) -> void:
	if Held:
		return
	Bob_Time += delta
	# Half of Bob_Height either way,so the model floats from minus to plus Bob_Height divided by two around its resting spot.
	var Height_Offset: float = sin(Bob_Time * Bob_Speed) * Bob_Height * 0.5
	Model.position.y = Height_Offset

# The map switches this off when a player takes the flag and back on when it is dropped,returned or reset - one call covers every shape,so a carrier is never snagged on the flag they just grabbed.
func Set_Collision_Enabled(Enabled: bool) -> void:
	if Collision_Body == null:
		return
	for Child: Node in Collision_Body.get_children():
		if Child is CollisionShape3D:
			Child.disabled = !Enabled
