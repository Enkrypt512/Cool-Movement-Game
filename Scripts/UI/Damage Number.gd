# ============================================================================
#  Damage Number
# ----------------------------------------------------------------------------
# A floating number that pops up where a hit landed: coloured by size, scaled in with a small overshoot, risen and faded over its lifetime, then freed.
#
# Every weapon spawns one through Spawn_At, and it can either follow the body it was hit for or stay over the spot the hit happened.
# ============================================================================

extends Node3D
class_name DamageNumber

@onready var Number_Label: Label3D = $"Number Label"

@export var Rise_Height: float = 0.0
@export var Lifetime: float = 1.4
@export var Target_Offset: Vector3 = Vector3(0,2.0,0)
var Amount: int = 0
var Follow_Target: Node3D = null
var Start_Position: Vector3 = Vector3.ZERO
var Elapsed: float = 0.0

# Colours the number by how big it is,pops it up from 40% of its scale with a small overshoot and fades it out over its whole lifetime before freeing it.
func _ready() -> void:
	if Number_Label:
		Number_Label.text = str(Amount)
		var Amount_Float: float = float(Amount)
		# Nothing (or a heal marker) reads as plain yellow,while anything else heats from yellow towards red as the amount grows.
		if Amount_Float <= 0.0:
			Number_Label.modulate = Color(1.0,1.0,0.1)
		else:
			# The curve approaches but never quite reaches full heat,so even the largest hit keeps a trace of yellow in it.
			var Heat: float = 1.0 - 1.0 / (1.0 + Amount_Float * 0.04)
			Number_Label.modulate = Color(1.0,1.0 - Heat,0.1 * (1.0 - Heat))
	var Base_Scale: Vector3 = scale
	# Starts small,overshoots to 125% and settles back to full size so the number lands with weight.
	scale = Base_Scale * 0.4
	var Number_Tween: Tween = create_tween()
	Number_Tween.tween_property(self,"scale",Base_Scale * 1.25,0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Number_Tween.tween_property(self,"scale",Base_Scale,0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if Number_Label:
		Number_Tween.tween_property(Number_Label,"modulate:a",0.0,Lifetime)
	Number_Tween.tween_callback(queue_free)

# Keeps the number riding whatever took the hit while it rises on an eased curve,so it floats up off the body instead of hanging in the air.
func _process(delta: float) -> void:
	Elapsed += delta
	var Progress: float = clampf(Elapsed / Lifetime,0.0,1.0)
	# The cubic ease puts most of the rise in the first moments,so the number drifts to a stop rather than climbing at a constant rate.
	var Rise_Offset: float = Rise_Height * (1.0 - pow(1.0 - Progress,3.0))
	# Follows the target while it still exists and stays put afterwards,so a target freed mid rise does not drag the number with it.
	if is_instance_valid(Follow_Target):
		global_position = Follow_Target.global_position + Target_Offset + Vector3(0,Rise_Offset,0)
	else:
		global_position = Start_Position + Vector3(0,Rise_Offset,0)

# The one place that builds the number,seeds it with what to show and where to start,and parents it - called directly offline and through the Spawn_Damage_Number rpc in a networked game.
static func Spawn_At(tree: SceneTree,Target: Variant,Position: Vector3,Amount: int) -> void:
	var Scene: Node = tree.current_scene
	if Scene == null:
		Scene = tree.root
	# TODO: load() runs on every spawn;preloading the scene here would resolve it once at load time instead of looking it up for each number.
	var Damage_Number_Scene: PackedScene = load("res://Scenes/UI/Damage Number.tscn")
	var Number_Instance: Node = Damage_Number_Scene.instantiate()
	Number_Instance.Amount = Amount
	Number_Instance.Start_Position = Position
	if Target is Node3D:
		Number_Instance.Follow_Target = Target
	# A NodePath target - which is what the networked caller has - is resolved against the spawning scene before it is followed.
	elif Target is NodePath:
		var Resolved: Node = Scene.get_node_or_null(Target)
		if Resolved is Node3D:
			Number_Instance.Follow_Target = Resolved
	Scene.add_child(Number_Instance)
	Number_Instance.global_position = Position
