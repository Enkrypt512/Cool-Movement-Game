# ============================================================================
#  Portal Gun
# ----------------------------------------------------------------------------
# The portal gun: places a linked pair on whatever portalable wall the player aims at, blue on left click and orange on right.
#
# The portals live in the scene rather than on the player, so they stay where they were put, and the body copy the other players see never fires.
# ============================================================================

extends Node3D
class_name PortalGun

# The scene the placed portals are parented to,so they outlive the player who put them there.
@onready var Host_Scene: Node = get_tree().current_scene
# The scene used for both portal mouths.
@export var Portal_Scene: PackedScene = preload("res://Scenes/Gameplay/Entities/Portal.tscn")
# How far the gun will reach when looking for a wall to stick a portal to.
@export var Portal_Range: float = 100.0
# The name of the group a surface has to be in before it accepts a portal,so maps decide for themselves what can be portaled.
@export var Portalable_Group: String = "Portalable"
# The two colours,as the names the portal scene uses.
@export var Blue_Colour: String = "Blue"
@export var Orange_Colour: String = "Orange"

# The player who is holding the gun;looked up softly so the cosmetic body copy,which has no camera above it,does not crash on load.
var Player: CharacterBody3D = null
# The camera the portals are aimed down,which is the same one the crosshair sits in the middle of.
var Camera: Camera3D = null
# The body copy exists only so other players see the gun;it never fires,so firing is switched off for it.
var Is_Body_Copy: bool = false

# The two ends of the pair;each holds a reference to the other so looking into one shows the other.
var Blue_Portal: Node3D = null
var Orange_Portal: Node3D = null
# The last spot a portal was put,so the gun can be swapped out without the portals vanishing.
var Last_Shoot_Time: float = 0.0


# Starts with an empty pair,so nothing is on the walls until the player fires;the equip hook waits for Activate so a disabled weapon slot that is only sitting in the scene says nothing until it is unlocked.
func _ready() -> void:
	Resolve_References()


# Fires the equip hook,the moment the gun is really given to the player rather than when the disabled weapon slot was built.
func Activate() -> void:
	MovementAPI.Dispatch("Portal_Gun_Equipped",[Player])


# Walks up the tree for the nearest camera and the player body that owns it,so the same scene works under the camera slot and under the body copy.
func Resolve_References() -> void:
	var Current: Node = self
	while Current:
		if Current is Camera3D:
			Camera = Current
		if Current is CharacterBody3D && Current.is_in_group("Player"):
			Player = Current
			break
		Current = Current.get_parent()
	if Camera == null:
		Is_Body_Copy = true


# Places the blue portal on whatever the crosshair is on;the orange portal is placed the same way by the other button.
func Fire_Blue() -> void:
	if Is_Body_Copy:
		return
	Place_Portal(Blue_Colour)


# Places the orange portal on whatever the crosshair is on.
func Fire_Orange() -> void:
	if Is_Body_Copy:
		return
	Place_Portal(Orange_Colour)


# Puts a portal of the given colour on the portalable surface under the crosshair,or does nothing when there is no such surface;an existing portal of that colour is moved rather than a second one being made.
func Place_Portal(Colour: String) -> void:
	if !Host_Scene || !Camera || !Player:
		return
	var Current_Time: float = Time.get_ticks_msec() / 1000.0
	if Current_Time - Last_Shoot_Time < 0.25:
		return
	var Hit: Dictionary = Raycast_For_Surface()
	if Hit.is_empty():
		return
	var Collider: Object = Hit.get("collider")
	if !Collider:
		return
	# Accepts surfaces tagged Portalable,or the usual world geometry:static and constructive solid geometry bodies,which is what the existing maps are built from.
	if !(Collider.is_in_group(Portalable_Group) || Collider is StaticBody3D || Collider is CSGShape3D || (Collider is CollisionObject3D && ((Collider as CollisionObject3D).collision_layer & 1))):
		return
	var Hit_Position: Vector3 = Hit.get("position")
	var Hit_Normal: Vector3 = Hit.get("normal")
	# The normal points out of the wall,so the mouth faces back along it and the player walks into the wall to go through.
	var Facing: Vector3 = -Hit_Normal
	if Facing.length_squared() < 0.001:
		return
	var Placed_Portal: Node3D = Get_Portal(Colour)
	if Placed_Portal == null:
		Placed_Portal = Portal_Scene.instantiate()
		# The colour is stamped before the portal enters the tree,so its mouth is built in the right colour the first time.
		Placed_Portal.set("Colour",Colour)
		Host_Scene.add_child(Placed_Portal)
	Set_Portal_Colour(Placed_Portal,Colour)
	# The mouth is turned to face out of the wall,then turned upright so it is never sideways on a wall.
	var Basis_Build: Basis = Look_Basis(Facing)
	# It is stood a half thickness proud of the surface with a hair to spare,so it rests on the wall rather than being sunk into it,which is what made it so hard to walk into.
	var Mouth_Depth: float = 0.1
	if Placed_Portal.get("Size") is Vector3:
		Mouth_Depth = (Placed_Portal.get("Size") as Vector3).z
	Placed_Portal.global_transform = Transform3D(Basis_Build,Hit_Position + Hit_Normal * (Mouth_Depth * 0.5 + 0.005))
	# A portal is a doorway,so the pair has to know about each other for the view through to line up.
	var Other: Node3D = Get_Portal(Orange_Colour if Colour == Blue_Colour else Blue_Colour)
	if Other != null:
		Link_Portals(Placed_Portal,Other)
	Last_Shoot_Time = Current_Time
	MovementAPI.Dispatch("Portal_Placed",[Player,Colour,Placed_Portal])


# Finds the portal of a colour,either by looking it up in the scene or by asking the other one,so a pair that was made one at a time still ends up linked.
func Get_Portal(Colour: String) -> Node3D:
	if Colour == Blue_Colour:
		return Blue_Portal
	return Orange_Portal


# Remembers a portal against its colour,so the next shot of that colour moves it rather than making a new one,and stamps the colour onto the portal itself so its mouth is drawn in the right colour.
func Set_Portal_Colour(Target: Node3D,Colour: String) -> void:
	Target.set("Colour",Colour)
	if Colour == Blue_Colour:
		Blue_Portal = Target
	else:
		Orange_Portal = Target


# Points each portal at the other,which is what makes the two mouths behave as one doorway;the live references are set straight away because the portals are already in the tree and have already run their own setup.
func Link_Portals(First: Node3D,Second: Node3D) -> void:
	First.set("Linked_Portal",First.get_path_to(Second))
	Second.set("Linked_Portal",Second.get_path_to(First))
	First.set("Linked",Second)
	Second.set("Linked",First)
	# Switching the process on now,so a portal that was placed before its partner starts rendering as soon as the pair exists.
	First.set_process(true)
	Second.set_process(true)
	if First.has_method("Refresh_Mouth"):
		First.Refresh_Mouth()
	if Second.has_method("Refresh_Mouth"):
		Second.Refresh_Mouth()


# Throws a ray down the camera and reports the first portalable surface it finds;the normal is turned to point away from the wall,which is the direction the mouth should face.
func Raycast_For_Surface() -> Dictionary:
	var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Camera.global_position,Camera.global_position - Camera.global_transform.basis.z * Portal_Range)
	Query.exclude = [Player.get_rid()]
	Query.collide_with_areas = false
	var Hit: Dictionary = Space_State.intersect_ray(Query)
	return Hit


# Builds a basis whose -Z points along the given direction with the mouth upright,so a floor portal stays an oval;the cross products are ordered to keep the axes right handed,or a whole axis mirrors.
func Look_Basis(Direction: Vector3) -> Basis:
	var Forward: Vector3 = Direction.normalized()
	var Up: Vector3 = Vector3.UP
	if absf(Forward.dot(Up)) > 0.99:
		Up = Vector3.FORWARD
	var Right: Vector3 = Forward.cross(Up).normalized()
	var Real_Up: Vector3 = Right.cross(Forward).normalized()
	return Basis(Right,Real_Up,-Forward)
