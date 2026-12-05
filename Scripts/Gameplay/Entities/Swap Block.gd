# ============================================================================
#  Swap Block
# ----------------------------------------------------------------------------
# A Celeste style swap block: solid only while its own colour is active, so a red block blocks the way while red is active and turns to air when blue takes over.
#
# The active colour is a static shared by every block in the tree, which is what lets one flip refresh all of them with no scene wiring.
# A block set to Transparent never becomes solid, so it stays a dotted outline that shows where a future block would be.
# ----------------------------------------------------------------------------
# Credit: Asset reuse authorised with credit to
# https://steamcommunity.com/id/lilly-kyu and map
# https://steamcommunity.com/sharedfiles/filedetails/?id=3387675744.
# ============================================================================

@tool
extends Node3D
class_name SwapBlock

# The colour this block is solid on, or Transparent to never solidify;
# while the other colour is active the block is air and can be passed straight through.
@export_enum("Red","Blue","Transparent") var Colour: String = "Red":
	set(Value):
		Colour = Value
		if Block_Material:
			Refresh()

# How long the block takes to fade between solid and air, so the swap reads as a flash rather than a pop.
@export var Fade_Duration: float = 0.12

# Customizable cycle time (seconds) for automatic active-colour rotation.
# When set > 0, the active colour toggles between Red and Blue every Cycle_Time seconds.
@export var Cycle_Time: float = 1.0

# The block's size, kept on the root so the mesh and the collision box can never drift apart.
@export var Size: Vector3 = Vector3(2,2,2):
	set(Value):
		Size = Value
		if Block_Mesh && Block_Mesh.mesh is BoxMesh:
			(Block_Mesh.mesh as BoxMesh).size = Value
		if Collision_Shape && Collision_Shape.shape is BoxShape3D:
			(Collision_Shape.shape as BoxShape3D).size = Value

# Emission strength while solid, which makes the active colour read as lit; set to 0 for a flat block.
@export var Emission_Energy: float = 0.6:
	set(Value):
		Emission_Energy = Value
		if Block_Material:
			Apply_Colour()

# Which colour is currently solid, shared by every swap block in the tree; "Red" or "Blue".
# The block is never solid when it is Transparent.
static var Active_Colour: String = "Red"

# Every block currently in the tree, so one flip can refresh all of them without any scene wiring.
static var Blocks: Array[Node3D] = []

# Per-block timer for automatic active-colour rotation; shared across all blocks.
static var timer: float = 0.0

# The per block material, duplicated from the mesh so one block's fade never bleeds into another that shares the same base material.
var Block_Material: ShaderMaterial
var Solid: bool = true

# Fired on every block when the active colour changes, for anything that wants to react without polling.
signal State_Changed(Is_Solid: bool)

# Registers the block, duplicates its material so fading is per block and applies the current colour, so a block placed while blue is active starts as air.
func _ready() -> void:
	if !Engine.is_editor_hint() && !Blocks.has(self):
		Blocks.append(self)
	Block_Mesh = get_node("Block Mesh") as MeshInstance3D
	Collision_Body = get_node("Collision Body") as StaticBody3D
	Collision_Shape = get_node("Collision Body/Collision Shape") as CollisionShape3D
	var Base_Material: ShaderMaterial = null
	if Block_Mesh.material_override is ShaderMaterial:
		Base_Material = Block_Mesh.material_override
	Block_Material = Base_Material.duplicate() if Base_Material else ShaderMaterial.new()
	# A block built in code instead of placed from the scene still needs the lattice shader, so it is loaded here rather than relying on the scene's material.
	if !Block_Material.shader:
		Block_Material.shader = load("res://Scripts/Shaders/Swap Block.gdshader")
	Block_Mesh.material_override = Block_Material
	var Box: BoxShape3D = BoxShape3D.new()
	Box.size = Size
	Collision_Shape.shape = Box
	Block_Mesh.mesh = BoxMesh.new()
	(Block_Mesh.mesh as BoxMesh).size = Size
	Refresh()

# Unregisters the block so a freed block is never refreshed by a later flip.
func _exit_tree() -> void:
	if !Engine.is_editor_hint():
		Blocks.erase(self)

# Turns the block solid if its colour is not Transparent and matches the active colour;
# used on load and whenever the manager wants an instant state.
func Refresh() -> void:
	Solid = (Colour != "Transparent") && (Colour == Active_Colour)
	Collision_Body.visible = Solid
	Collision_Shape.disabled = !Solid
	Collision_Body.process_mode = Node.PROCESS_MODE_INHERIT if Solid else Node.PROCESS_MODE_DISABLED
	Apply_Colour()
	State_Changed.emit(Solid)

# Forks the block over the fade duration instead of instantly, so the swap is visible rather than a hard cut.
func Refresh_Smooth() -> void:
	var Was_Solid: bool = Solid
	# The current emission is read before Refresh overwrites it, so the fade starts from the value that is on screen.
	var Current: float = float(Block_Material.get_shader_parameter("Emission_Energy"))
	Refresh()
	# A block that has just changed state fades instead of cutting, so the swap is seen rather than vanishing at once.
	if Was_Solid != Solid:
		var Target: float = Emission_Energy if Solid else 0.0
		var Fade: Tween = create_tween()
		Fade.tween_method(Set_Emission, Current, Target, Fade_Duration)

# Called every frame for automatic active-colour rotation.
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	timer += delta
	if timer >= Cycle_Time:
		timer = 0.0
		Active_Colour = "Blue" if Active_Colour == "Red" else "Red"
		for Block: Node3D in Blocks:
			if is_instance_valid(Block):
				Block.Refresh()

# Paints the block its own colour, lit while solid and flat while air, so the two states are told apart at a glance.
func Apply_Colour() -> void:
	# Red and Blue paint their own colour, while Transparent stays white because only its outline is ever drawn.
	var Base_Colour: Color = Color(1.0, 1.0, 1.0)
	if Colour == "Red":
		Base_Colour = Color(0.85, 0.12, 0.12)
	elif Colour == "Blue":
		Base_Colour = Color(0.16, 0.4, 0.95)
	Block_Material.set_shader_parameter("Block_Color", Base_Colour)
	Block_Material.set_shader_parameter("Emission_Energy", Emission_Energy if Solid else 0.0)
	Block_Material.set_shader_parameter("Active", 1.0 if Solid else 0.0)

# Sets just the emission level, which the fade tween calls each step.
func Set_Emission(Value: float) -> void:
	if Block_Material:
		Block_Material.set_shader_parameter("Emission_Energy", Value)

# Flips the solid colour for every block in the tree, with the block's own fade; call this from a lever, button or script to perform one Celeste style swap.
static func Toggle_Active_Colour() -> void:
	Set_Active_Colour("Blue" if Active_Colour == "Red" else "Red")

# Sets the solid colour outright for every block in the tree, refreshing each one smoothly.
static func Set_Active_Colour(New_Colour: String) -> void:
	Active_Colour = New_Colour
	for Block: Node3D in Blocks:
		if is_instance_valid(Block) && Block.has_method("Refresh_Smooth"):
			Block.Refresh_Smooth()

@onready var Block_Mesh: MeshInstance3D
@onready var Collision_Body: StaticBody3D
@onready var Collision_Shape: CollisionShape3D
