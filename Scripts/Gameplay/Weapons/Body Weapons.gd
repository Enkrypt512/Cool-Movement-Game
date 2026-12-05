# ============================================================================
#  Body Weapons
# ----------------------------------------------------------------------------
# The third person copy of every weapon the player is carrying. A copy is hidden until ownership is known, then shown only on the body it belongs to, so everyone else sees a gun in that player's hands without a second set of weapon logic.
#
# Copies sit on the render layer the owning player's first person camera leaves out, which is what keeps two guns from drawing on top of each other.
#
#  Nothing here fires: a copy only mirrors what the first person weapon did.
# ============================================================================

extends Node3D
class_name BodyWeapons

@onready var Camera_Weapons: Node3D = $"../Neck/Head/Eyes/Recoil/Camera/Weapons"

var Authority_Ready: bool = false

# Gets the body's weapon copies ready:every visual is hidden until ownership is known and Check_Authority is deferred a frame,because a child's _ready runs before the player's _ready has claimed the authority it reads.
func _ready() -> void:
	for Child: Node in get_children():
		var Open_Nodes: Array[Node] = [Child]
		while Open_Nodes.size() > 0:
			var Current: Node = Open_Nodes.pop_back()
			# Layer value 8 is the layer the owning player's first person camera leaves out,so this copy of the gun is only ever seen from the third person camera.
			if Current is VisualInstance3D:
				Current.layers = 8
			Open_Nodes.append_array(Current.get_children())
		# Hidden from the start;from this point on visibility is mirrored from the camera's copy of the same gun.
		if Child is Node3D:
			Child.visible = false
	call_deferred("Check_Authority")

# Reveals this copy only on the machine that owns the player - the body and its guns exist for that owner's third person view - and leaves it hidden everywhere else.
func Check_Authority() -> void:
	if !is_multiplayer_authority():
		visible = false
		return
	Authority_Ready = true
	visible = true

# Mirrors each gun on the body onto the camera's gun of the same name,so equipping and holstering happens on both copies at once and the two can never disagree about what is held.
func _process(_Delta: float) -> void:
	if !Authority_Ready:
		return
	for Child: Node3D in get_children():
		# Matched by name only,so a gun added to both trees needs no extra wiring to stay in sync.
		var Camera_Gun: Node3D = Camera_Weapons.get_node_or_null(NodePath(Child.name))
		if Camera_Gun:
			Child.visible = Camera_Gun.visible
