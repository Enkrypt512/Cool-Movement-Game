# ============================================================================
#   Portal
# ----------------------------------------------------------------------------
# A single portal end: an oval mouth you can see the far side through, plus a trigger that hands anything entering it to the linked portal.
#
# Both ends are placed by Portal Gun.gd and share one shader; the paired transform turns about the mouth's up axis, so what walks in one comes out of the other facing out of it and the view carries over without a seam.
#
# Players, bullets and enemies all travel through using that same transform, and a short re-entry cooldown stops the far end bouncing whatever arrives straight back.
# ============================================================================

extends Node3D
class_name Portal

@onready var Mouth: MeshInstance3D = $Mouth
@onready var Trigger_Area: Area3D = $Trigger
@onready var Trigger_Shape: CollisionShape3D = $"Trigger/Collision Shape"
@onready var Portal_Viewport: SubViewport = $"Portal Viewport"
@onready var Viewport_Camera: Camera3D = $"Portal Viewport/Viewport Camera"

# The other half of the pair;while it is null this portal only shows its own colour and teleports nobody.
@export var Linked_Portal: NodePath
# Which end this is,drawn as its mouth colour;blue and orange are the only two a gun places.
@export_enum("Blue","Orange") var Colour: String = "Blue"
# The face size of the oval mouth in metres,so a portal fits the wall it is placed on;the z is only the thickness and stays small so the mouth rests on the wall like in the Portal games instead of sticking out of it as a block.
@export var Size: Vector3 = Vector3(1.5,2.5,0.04)
# How deep the trigger sits behind the mouth for anything moving fast,so a sprinting player cannot tunnel through without teleporting.
@export var Trigger_Depth: float = 1.0
# How far the trigger reaches out of the mouth into the room:only a whisker,so the player is taken the moment they actually reach the mouth rather than being grabbed a step away,which is what made the trip feel instant instead of seamless.
@export var Trigger_Reach: float = 0.05
# How far clear of the far mouth a body is put down:past its own collision,so it never arrives inside the surface the portal is on,which is what threw players out of the map when the two ends faced different ways.
@export var Exit_Clearance: float = 0.65
# A player is wider than the clearance a bullet needs,so this much room is always left before a character body is put down and its capsule cannot start the frame inside the wall.
@export var Character_Clearance: float = 1.0
# The body is taller than it is wide,so a mouth pointing at the floor or the ceiling needs this much more room than one on a wall before the body standing on the exit is clear of the surface.
@export var Upright_Clearance_Extra: float = 1.0
# The portal picture is rendered at this fraction of the screen: half size is invisible through a hole this small and costs a quarter of the pixels a full screen mouth would.
@export var Viewport_Resolution_Scale: float = 0.5
# The picture is refreshed once every this many frames:the mouth is looked through rather than photographed,so half rate is invisible while it halves the scene renders a pair of portals costs.
@export var Viewport_Update_Interval: int = 2

# The mouth shader,loaded once for every portal so a pair shares the same compiled shader.
var Portal_Shader: Shader = preload("res://Scripts/Shaders/Portal.gdshader")
# The radius the mouth disc is built with before Size stretches it into an oval,shared with the shader so its rim is measured against the real edge.
var Mouth_Disc_Radius: float = 0.5

# Counts down after this portal spits something out,so the thing is not sucked straight back in by the mouth it just left.
var Reentry_Cooldown: float = 0.0
# The bodies this portal is currently overlapping,so a body can be teleported once per entry rather than every physics frame it is inside the mouth.
var Overlapping_Bodies: Array[Node3D] = []
var Linked: Portal
# Counts frames so the picture can be refreshed every Viewport_Update_Interval frames rather than every frame.
var Viewport_Frame: int = 0


# Emitted when something is about to be sent through,so the far end can suppress the immediate re-entry that would otherwise bounce it straight back.
signal Teleported(Body: Node3D)

# Builds the oval mouth and the trigger box to the exported size and wires the viewport so the mouth shows what the far side sees.
func _ready() -> void:
	Build_Mouth()
	Build_Trigger()
	Portal_Viewport.size = Vector2i(get_viewport().get_visible_rect().size) if get_viewport() else Vector2i(512,288)
	Trigger_Area.body_entered.connect(On_Body_Entered)
	Trigger_Area.body_exited.connect(On_Body_Exited)
	# Bullets and arrows are plain Node3Ds carrying an Area3D,so they arrive as areas rather than as bodies and would otherwise be the one thing a portal never sees.
	Trigger_Area.area_entered.connect(On_Area_Entered)
	Trigger_Area.area_exited.connect(On_Area_Exited)
	if !Linked_Portal.is_empty():
		Linked = get_node_or_null(Linked_Portal) as Portal
	set_process(Linked != null)


# Rebuilds the mouth,which is how a portal that was given its colour or its partner after the scene loaded picks the change up.
func Refresh_Mouth() -> void:
	if Mouth:
		Build_Mouth()


# Sizes the mouth mesh and gives it this end's colour,with the linked view painted over it so the far side is visible through the ring.
func Build_Mouth() -> void:
	var Rim: Color = Color(0.16,0.45,1.0) if Colour == "Blue" else Color(1.0,0.55,0.12)
	# A shader material is built here rather than shipped in the scene file,so the mouth always has a material to work with even when the scene is instanced from code.
	var Mouth_Material: ShaderMaterial = ShaderMaterial.new()
	Mouth_Material.shader = Portal_Shader
	Mouth_Material.set_shader_parameter("Portal_View",Portal_Viewport.get_texture())
	Mouth_Material.set_shader_parameter("Rim_Colour",Rim)
	Mouth_Material.set_shader_parameter("Mouth_Radius",Mouth_Disc_Radius)
	Mouth.material_override = Mouth_Material
	# The mouth is an oval disc rather than a box:a cylinder stood on its end and stretched to Size,so it reads as the Portal oval and only its thin edge stands off the wall instead of a block sticking out of it.
	var Disc: CylinderMesh = CylinderMesh.new()
	Disc.top_radius = Mouth_Disc_Radius
	Disc.bottom_radius = Mouth_Disc_Radius
	Disc.height = Size.z
	Disc.radial_segments = 64
	Mouth.mesh = Disc
	# The disc is built around the Y axis,so the mouth is turned to face out of the wall and stretched wider than tall into the oval;the height scale stays one so the thickness keeps the Size.z the disc was built with.
	Mouth.rotation = Vector3(PI * 0.5,0.0,0.0)
	Mouth.scale = Vector3(Size.x / (Mouth_Disc_Radius * 2.0),1.0,Size.y / (Mouth_Disc_Radius * 2.0))


# Builds the trigger so it straddles the mouth plane:it reaches Trigger_Reach into the room to catch a player stepping in and still runs Trigger_Depth back into the wall to catch anyone pressing against it.
func Build_Trigger() -> void:
	var Box: BoxShape3D = BoxShape3D.new()
	Box.size = Vector3(Size.x,Size.y,Trigger_Depth + Trigger_Reach)
	Trigger_Shape.shape = Box
	Trigger_Shape.position = Vector3(0,0,(Trigger_Reach - Trigger_Depth) * 0.5)


# Keeps a body from being sent back the moment it arrives,and refreshes the viewport camera on its interval so the mouth shows the far side for a fraction of the cost.
func _process(delta: float) -> void:
	Reentry_Cooldown = maxf(0.0,Reentry_Cooldown - delta)
	Viewport_Frame += 1
	if Viewport_Frame % maxi(1,Viewport_Update_Interval) != 0:
		return
	Update_Viewport_Camera()
	# The viewport is set to update once rather than always,so the scene is drawn for this frame only and the other frames cost nothing.
	Portal_Viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


# The one transform that carries anything through the pair:a half turn about the mouth's up axis,so what walks into this mouth comes out of the far one facing out of it,and left and right swap the way they do in a doorway. The view and the body are carried by this same transform,which is what makes the handover invisible.
func Get_Through_Basis() -> Basis:
	return Linked.global_transform.basis * Basis(Vector3.UP,PI) * global_transform.basis.inverse()


# Carries a direction through the pair:it only rotates,so a run or a fall keeps every bit of its speed and simply leaves the far mouth;entering one mouth is -Z and leaving the other is +Z,exactly as the doorway reads.
func Map_Direction(World_Direction: Vector3) -> Vector3:
	return Get_Through_Basis() * World_Direction


# How much room the far mouth needs to leave for a body:a wall mouth only has to clear the body's width,while one facing the floor or the ceiling has to clear its whole height.
func Get_Exit_Clearance(Body: Node3D = null) -> float:
	var Out_Normal: Vector3 = Linked.global_transform.basis.z.normalized()
	var Clearance: float = Exit_Clearance + absf(Out_Normal.y) * Upright_Clearance_Extra
	if Body is CharacterBody3D:
		Clearance = maxf(Clearance,Character_Clearance + absf(Out_Normal.y) * Upright_Clearance_Extra)
	return Clearance


# Where something at the given world position ends up:carried through by the same transform as the view,then lifted clear of the far surface so nobody is put down inside the wall the portal is on.
func Get_Exit_Position(World_Position: Vector3,Body: Node3D = null) -> Vector3:
	var Exit: Vector3 = Linked.global_position + Get_Through_Basis() * (World_Position - global_position)
	var Out_Normal: Vector3 = Linked.global_transform.basis.z.normalized()
	var Clearance: float = Get_Exit_Clearance(Body)
	var Outward: float = Out_Normal.dot(Exit - Linked.global_position)
	if Outward < Clearance:
		Exit += Out_Normal * (Clearance - Outward)
	return Exit


# How far a body's origin sits above the bottom of its collision:read from the tallest shape it carries,so the shorter crouching shape of a player cannot shrink it.
func Get_Body_Base(Body: Node3D) -> float:
	var Base: float = 0.0
	for Child: Node in Body.get_children():
		var Shape_Node: CollisionShape3D = Child as CollisionShape3D
		if Shape_Node == null || Shape_Node.shape == null:
			continue
		var Height: float = 0.0
		if Shape_Node.shape is CapsuleShape3D:
			Height = (Shape_Node.shape as CapsuleShape3D).height
		elif Shape_Node.shape is BoxShape3D:
			Height = (Shape_Node.shape as BoxShape3D).size.y
		elif Shape_Node.shape is CylinderShape3D:
			Height = (Shape_Node.shape as CylinderShape3D).height
		if Height > 0.0:
			Base = maxf(Base,Height * 0.5 + Shape_Node.position.y)
	return Base


# Raises an exit until the body's own bottom clears the ground under it:clearing the far surface is not enough when the mouth is low down,so a body that would arrive with its legs in the floor is stood on top of it instead,which is what keeps it out of the map.
func Lift_Exit_Above_Ground(Exit: Vector3,Body: Node3D) -> Vector3:
	var Base: float = Get_Body_Base(Body)
	if Base <= 0.0:
		return Exit
	var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if Space_State == null:
		return Exit
	# The ray runs from just under the head to below the feet,so the ground is found only when the body is hanging in it.
	var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Exit + Vector3.UP * (Base - 0.1),Exit - Vector3.UP * (Base + 0.5))
	# Only the world is asked:an enemy standing under the mouth is not what a body should be put down on top of.
	Query.collision_mask = 1
	Query.exclude = [Body.get_rid()]
	var Hit: Dictionary = Space_State.intersect_ray(Query)
	if Hit.is_empty():
		return Exit
	var Ground: float = (Hit.get("position") as Vector3).y
	if Ground >= Exit.y - Base:
		Exit.y = Ground + Base + 0.02
	return Exit


# Points the viewport camera so the image in this mouth is exactly the player's own view carried through the doorway onto the linked portal,which is what makes the two ends line up as one hole.
func Update_Viewport_Camera() -> void:
	if !Linked || !Viewport_Camera:
		return
	var Screen_Size: Vector2i = get_viewport().get_visible_rect().size
	var Target_Size: Vector2i = Vector2i(maxi(1,int(Screen_Size.x * Viewport_Resolution_Scale)),maxi(1,int(Screen_Size.y * Viewport_Resolution_Scale)))
	if Portal_Viewport.size != Target_Size && Screen_Size.x > 0 && Screen_Size.y > 0:
		Portal_Viewport.size = Target_Size
	var Viewer_Camera: Camera3D = get_viewport().get_camera_3d()
	if !Viewer_Camera:
		return
	# The field of view is copied as well,so the picture through the mouth is framed exactly as the viewer sees the world.
	Viewport_Camera.fov = Viewer_Camera.fov
	# The mouth is the doorway the viewer is about to be carried through,so it is drawn with the very transform that will carry them:the view does not change hands when the swap happens.
	Viewport_Camera.global_transform = Transform3D(Get_Through_Basis() * Viewer_Camera.global_transform.basis,Get_Exit_Position(Viewer_Camera.global_position))


# Sends a body straight through to the linked portal once it enters,either way round;the cooldown stops the far end from firing on arrival.
func On_Body_Entered(Body: Node3D) -> void:
	if Overlapping_Bodies.has(Body):
		return
	Overlapping_Bodies.append(Body)
	Try_Teleport(Body)


# Forgets a body that has left the mouth,so walking out and back in can teleport again.
func On_Body_Exited(Body: Node3D) -> void:
	Overlapping_Bodies.erase(Body)


# Takes a shot's hit area,walks up to the projectile that owns it and sends that through instead,so the bullet or arrow keeps its own script,model and lifetime.
func On_Area_Entered(Area: Area3D) -> void:
	var Projectile: Node3D = Get_Projectile_Root(Area)
	if Projectile:
		On_Body_Entered(Projectile)


# Forgets a projectile whose area has left the mouth,so the next shot can be carried as well.
func On_Area_Exited(Area: Area3D) -> void:
	var Projectile: Node3D = Get_Projectile_Root(Area)
	if Projectile:
		Overlapping_Bodies.erase(Projectile)


# Climbs from a hit area to the nearest projectile root,which is the node a portal should move;anything that is not a projectile is left alone.
func Get_Projectile_Root(Area: Area3D) -> Node3D:
	var Current: Node = Area
	while Current:
		if Current.is_in_group("Projectile"):
			return Current as Node3D
		Current = Current.get_parent()
	return null


# Sends a body through the portal pair:players,bullets and enemies all travel by the same transform,so a sprint or a shot leaves the far mouth at the speed it arrived with.
func Try_Teleport(Body: Node3D) -> void:
	if !Linked || Reentry_Cooldown > 0.0:
		return
	# A player is only carried by the machine that owns it,so it is never moved twice;bullets and enemies have no owner to follow,so they always go through.
	var Is_Player: bool = Body.is_in_group("Player")
	var Has_Authority: bool = Body.is_multiplayer_authority()
	if Is_Player && !Has_Authority:
		return
	if !Is_Player && !Has_Authority && !Body.is_in_group("Enemy"):
		return
	if Body.has_method("Set_Portal_Cooldown"):
		Body.Set_Portal_Cooldown(0.2)
	Linked.Reentry_Cooldown = 0.2
	# The travel direction is read before anything moves:for a player it is where the head looks,for everything else it is the way the body was already heading.
	var Is_Character_Body: bool = Body is CharacterBody3D
	var Head: Node3D = Body.get_node_or_null("Neck/Head") as Node3D
	var Neck: Node3D = Body.get_node_or_null("Neck") as Node3D
	var Entry_Direction: Vector3 = -Body.global_transform.basis.z
	if Is_Character_Body && Head:
		Entry_Direction = -Head.global_transform.basis.z
	elif Is_Character_Body && (Body as CharacterBody3D).velocity.length_squared() > 0.01:
		Entry_Direction = (Body as CharacterBody3D).velocity.normalized()
	var New_Body_Basis: Basis = Body.global_transform.basis
	if Is_Character_Body:
		# The body stays upright whatever the pair looks like:the carried look is flattened onto the floor plane,so a portal on the floor cannot leave the player lying on their side.
		var Flat_Look: Vector3 = Vector3(Entry_Direction.x,0.0,Entry_Direction.z)
		if Flat_Look.length_squared() > 0.001:
			New_Body_Basis = Basis.looking_at(Flat_Look.normalized(),Vector3.UP)
	else:
		# A bullet or an arrow keeps its heading,carried through the doorway rather than into it.
		New_Body_Basis = Get_Through_Basis() * Body.global_transform.basis
	# The trigger reaches Trigger_Depth into the wall so a fast body cannot tunnel past it,which means a body can already be a metre behind the mouth when it is caught. That depth is dropped here:only the sideways and vertical offset across the mouth travels,so a body comes out at the far mouth instead of a body-length beyond it,which is what pushed players through the floor and out of the map.
	var Mouth_Local: Vector3 = global_transform.affine_inverse() * Body.global_position
	Mouth_Local.z = 0.0
	var Entry_Position: Vector3 = global_transform * Mouth_Local
	# The exit is lifted clear of the far surface by Get_Exit_Position,so nothing lands inside the wall behind it.
	var Exit_Position: Vector3 = Get_Exit_Position(Entry_Position,Body)
	if Is_Character_Body:
		# A mouth low on a wall leaves the body's own length hanging below it,which starts the body inside the floor;the exit is raised until it stands on whatever is under it rather than being pushed out of the map.
		Exit_Position = Lift_Exit_Above_Ground(Exit_Position,Body)
	Body.global_transform = Transform3D(New_Body_Basis,Exit_Position)

	# --- Ensure the body ends up standing on the floor, not inside it ----
	# Safely retrieve body height from collision shapes
	var Body_Height: float = 2.0
	for Child: Node in Body.get_children():
		if Child is CollisionShape3D and Child.shape is CapsuleShape3D:
			Body_Height = (Child.shape as CapsuleShape3D).height
			break
		elif Child is CollisionShape3D and Child.shape is CylinderShape3D:
			Body_Height = (Child.shape as CylinderShape3D).height
			break

	# Raycast straight down from the capsule top to find the floor surface.
	var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Body.global_position + Vector3(0.0, Body_Height / 2.0 + 0.1, 0.0),
		Body.global_position + Vector3(0.0, -Body_Height / 2.0 - 5.0, 0.0)
	)
	Query.collision_mask = 1  # world geometry only
	Query.exclude = [Body.get_rid()]
	var Hit: Dictionary = Space_State.intersect_ray(Query)
	if Hit.is_empty() == false:
		var Floor_Y: float = Hit.get("position").y
		var Body_Bottom: float = Body.global_position.y - Body_Height / 2.0
		# If the body's bottom is within 0.1 of the floor (or below it),
		# raise the body so it stands on the surface and reset vertical velocity.
		if Body_Bottom <= Floor_Y + 0.1:
			Body.global_position = Vector3(Body.global_position.x, Floor_Y + Body_Height / 2.0 + 0.1, Body.global_position.z)
			if Is_Character_Body:
				(Body as CharacterBody3D).velocity.y = 0.0
	# An arrow keeps its heading in a Velocity variable rather than in its transform,so that is carried through as well.
	if "Velocity" in Body:
		Body.set("Velocity",Map_Direction(Body.get("Velocity")))
	# Head and neck are set so the view points along the mapped look the mouth shows,which is what makes the handover seamless.
	if Is_Character_Body && Has_Authority && Head && Neck:
		var Desired_View: Vector3 = Map_Direction(Entry_Direction)
		if Desired_View.length_squared() > 0.0001:
			Desired_View = Desired_View.normalized()
			var Local_View: Vector3 = New_Body_Basis.inverse() * Desired_View
			Head.rotation.x = clampf(asin(clampf(Local_View.y,-1.0,1.0)),deg_to_rad(-89.0),deg_to_rad(89.0))
			Neck.rotation.y = clampf(atan2(-Local_View.x,-Local_View.z),deg_to_rad(-120.0),deg_to_rad(120.0))
	if Is_Character_Body && Has_Authority:
		Teleported.emit(Body)
	elif !Is_Character_Body:
		Teleported.emit(Body)
