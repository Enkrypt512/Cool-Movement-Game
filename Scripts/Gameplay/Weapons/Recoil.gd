# ============================================================================
#  Recoil
# ----------------------------------------------------------------------------
# The view kick: two frame rate independent stages, the accumulated recoil draining away while the camera chases it, so a shot lands quickly and recovers the same at any frame rate.
#
# The per axis ceiling is what stops sustained fire from rolling the horizon or pitching the camera upside down.
# ============================================================================

extends Node3D
class_name Recoil

# Frame rate independent rates for the view kick:how fast the camera snaps onto a new impulse and how fast the accumulated recoil drains away again.
@export var Snap_Amount: float = 15.0
@export var Return_Speed: float = 3.0
# Ceiling on the accumulated kick per axis in degrees,so no amount of sustained fire can roll the horizon or pitch the camera upside down.
@export var Maximum_Recoil_Angles: Vector3 = Vector3(25.0,15.0,15.0)

var Current_Rotation: Vector3 = Vector3.ZERO
var Target_Rotation: Vector3 = Vector3.ZERO

# Runs the two stage recoil model every frame:the target eases back to zero at Return_Speed while the visible rotation chases the target at Snap_Amount,so the kick lands quickly and the recovery feels the same at any frame rate.
func _process(delta: float) -> void:
	Target_Rotation = Target_Rotation.lerp(Vector3.ZERO,1.0 - exp(-Return_Speed * delta))
	Current_Rotation = Current_Rotation.lerp(Target_Rotation,1.0 - exp(-Snap_Amount * delta))
	rotation_degrees = Current_Rotation

# Folds one shot's kick into the accumulated recoil:the first component always raises the view while the other two are randomised either side of zero,so sustained fire climbs without drifting permanently to one side.
func Add_Recoil(Recoil_Values: Vector3,Custom_Snap_Amount: float = 15.0,Custom_Return_Speed: float = 3.0) -> void:
	# TODO: These two lines overwrite the exported rates for the rest of the session,so the inspector values only apply until the first shot is fired.
	Snap_Amount = Custom_Snap_Amount
	Return_Speed = Custom_Return_Speed
	var Impulse: Vector3 = Vector3(
		abs(Recoil_Values.x),
		randf_range(-Recoil_Values.y,Recoil_Values.y),
		randf_range(-Recoil_Values.z,Recoil_Values.z)
	)
	Target_Rotation = (Target_Rotation + Impulse).clamp(-Maximum_Recoil_Angles,Maximum_Recoil_Angles)
