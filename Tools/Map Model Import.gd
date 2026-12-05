# ============================================================================
#  Map Model Import
# ----------------------------------------------------------------------------
# The import script for the level model: it merges thousands of static pieces into one mesh with a surface per material.
#
# The same triangles become one static body,so the level is a single shape everything stands on.
# Runs on reimport rather than from a scene,and the water pool quad is swapped for a wave shader by material name.
# ============================================================================

@tool
extends EditorScenePostImport
class_name MapModelImport

var Model_Scale: float = 5.0
var Visual_Name: String = "Model"
var Shape_Name: String = "Collision Shape"
var Body_Name: String = "Collision"

var Tools: Dictionary = {}
var Order: Array[Material] = []
var Collision_Vertices: PackedVector3Array = PackedVector3Array()
var Collision_Faces: PackedVector3Array = PackedVector3Array()


# Runs on import: stands the level up and scales it in the root's own transform,collects every piece,then swaps the scattered nodes for the merged mesh and the collision body.
func _post_import(Scene: Node) -> Object:
	var Root: Node3D = Scene as Node3D
	if Root == null:
		return Scene
	# The model file's own root rotation and the import scale are folded into one transform handed down the walk and taken back off the root.
	var Model: Transform3D = Root.transform.scaled(Vector3.ONE * Model_Scale)
	Root.transform = Transform3D.IDENTITY
	Collect(Root,Model)
	if Order.is_empty():
		return Scene
	for Piece: Node in Root.get_children():
		Root.remove_child(Piece)
		Piece.free()
	# A node built here has no owner and would not be written out with the scene,so each one is handed the root as its owner before it is added.
	Add(Build_Visual(),Root)
	Add(Build_Collision(),Root)
	return Scene


# Adds a built node to the root under a stable name and then gives it,with everything under it,the root as owner.
func Add(New: Node,Root: Node3D) -> void:
	Root.add_child(New,true)
	Own(New,Root)


# An owner has to be an ancestor already in the tree,so this runs after the piece has been added and hands the root to everything underneath it.
func Own(New: Node,Root: Node3D) -> void:
	New.owner = Root
	for Child: Node in New.get_children():
		Own(Child,Root)


# Walks the whole level,adding every surface it holds to the tool collecting that material and to the collision faces,the transform being the one the piece is drawn with,all the way down from the root.
func Collect(Piece: Node,Model: Transform3D) -> void:
	for Child: Node in Piece.get_children():
		# The model's sky branch is a second copy of the world at sixteen times the scale laid straight over the level - no floor and nothing to stand on - so it is skipped and only the level is collected.
		if String(Child.name).begins_with("sky_camera"):
			continue
		var Place: Transform3D = Model
		if Child is Node3D:
			Place = Model * (Child as Node3D).transform
		if Child is MeshInstance3D:
			Take_Mesh(Child as MeshInstance3D,Place)
		Collect(Child,Place)


# Adds every surface of one mesh to the tool for its material and takes the same triangles as collision,placed in the transform the piece is drawn with.
func Take_Mesh(Instance: MeshInstance3D,Place: Transform3D) -> void:
	var Source: Mesh = Instance.mesh
	if Source == null:
		return
	for Surface: int in range(Source.get_surface_count()):
		var Surface_Material: Material = Source.surface_get_material(Surface)
		var Tool: SurfaceTool = Tool_For(Surface_Material)
		Tool.append_from(Source,Surface,Place)
		Take_Collision_Faces(Source,Surface,Place)


# One tool per material,kept in first-met order so the merged mesh comes out with the same surfaces every time;the key is the material as it will be drawn,so one that gets swapped below still merges with itself.
func Tool_For(Surface_Material: Material) -> SurfaceTool:
	var Drawn: Material = Drawn_As(Surface_Material)
	if Tools.has(Drawn):
		return Tools[Drawn]
	var Tool: SurfaceTool = SurfaceTool.new()
	Tool.set_material(Drawn)
	Tools[Drawn] = Tool
	Order.append(Drawn)
	return Tool


# The pool's flat quad carries no texture and a white base colour,so it reads as a sheet of paper rather than liquid - an untextured standard material whose name matches gets this wave shader;every other material is left as found.

# TODO: the swap is found by a name match in the model file,so renaming that material silently brings the opaque sheet back.
func Drawn_As(Surface_Material: Material) -> Material:
	var Mat: StandardMaterial3D = Surface_Material as StandardMaterial3D
	if Mat == null:
		return Surface_Material
	if Mat.albedo_texture != null:
		return Surface_Material
	if !Mat.resource_name.to_lower().contains("water"):
		return Surface_Material
	var Code: Shader = Shader.new()
	Code.code = """
shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_disabled,diffuse_burley,specular_schlick_ggx;

uniform vec4 shallow_colour : source_color = vec4(0.16,0.44,0.55,0.55);
uniform vec4 deep_colour : source_color = vec4(0.02,0.09,0.18,0.9);
uniform vec3 sky_colour : source_color = vec3(0.5,0.72,0.95);
uniform float wave_speed : hint_range(0.0,2.0) = 0.4;
uniform float wave_scale : hint_range(0.05,2.0) = 0.5;
uniform float wave_strength : hint_range(0.0,0.5) = 0.12;

varying vec3 world_place;

void vertex() {
	world_place = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = world_place.xz * wave_scale;
	float dx = cos(p.x * 1.3 + t) * 1.3 + cos((p.x + p.y) * 0.8 + t * 0.6) * 0.8;
	float dz = cos(p.y * 1.7 - t * 1.1) * 1.7 + cos((p.x + p.y) * 0.8 + t * 0.6) * 0.8;
	vec3 tilt = normalize(vec3(-dx * wave_strength,1.0,-dz * wave_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(tilt,0.0)).xyz);
	float skim = pow(1.0 - clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.0,1.0),3.0);
	vec4 body = mix(deep_colour,shallow_colour,skim);
	ALBEDO = body.rgb + sky_colour * skim * 0.6;
	ALPHA = clamp(body.a + skim * 0.25,0.0,1.0);
	METALLIC = 0.0;
	ROUGHNESS = mix(0.04,0.14,skim);
	SPECULAR = 1.0;
}
"""
	var Water: ShaderMaterial = ShaderMaterial.new()
	Water.resource_name = "Pool Water"
	Water.shader = Code
	return Water


# The faces a physics engine is given are a flat list of triangle corners to raycast and slide against,so they are collected in the same walk while the vertices they are drawn from are still to hand.
func Take_Collision_Faces(Source: Mesh,Surface: int,Place: Transform3D) -> void:
	var Arrays: Array = Source.surface_get_arrays(Surface)
	var Corners: PackedVector3Array = Arrays[Mesh.ARRAY_VERTEX]
	var Order_In_Mesh: PackedInt32Array = Arrays[Mesh.ARRAY_INDEX]
	var Base: int = Collision_Vertices.size()
	for Corner: Vector3 in Corners:
		Collision_Vertices.append(Place * Corner)
	# With no index list the corners are their own faces;otherwise the index order below picks out of them.
	if Order_In_Mesh.is_empty():
		Collision_Faces.append_array(Collision_Vertices.slice(Base))
		return
	for Index: int in Order_In_Mesh:
		Collision_Faces.append(Collision_Vertices[Base + Index])


# Merges one surface per material into a single ArrayMesh and wraps it in the one mesh node the scene keeps.
func Build_Visual() -> MeshInstance3D:
	var Merged: ArrayMesh = ArrayMesh.new()
	for Surface_Material: Material in Order:
		var Tool: SurfaceTool = Tools[Surface_Material]
		# Shares the surface's corners before its arrays are read out.
		Tool.index()
		Merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,Tool.commit_to_arrays())
		Merged.surface_set_material(Merged.get_surface_count() - 1,Surface_Material)
	var Visual: MeshInstance3D = MeshInstance3D.new()
	Visual.name = Visual_Name
	Visual.mesh = Merged
	return Visual


# Wraps every collected face in one static body so the level is a single shape the player,the enemies and the car stand on.
func Build_Collision() -> StaticBody3D:
	var Shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	# A wall is a wall from both sides,so a body that reaches a triangle from behind is stopped by it rather than passing through.
	Shape.backface_collision = true
	Shape.set_faces(Collision_Faces)
	var Shape_Node: CollisionShape3D = CollisionShape3D.new()
	Shape_Node.name = Shape_Name
	Shape_Node.shape = Shape
	var Body: StaticBody3D = StaticBody3D.new()
	Body.name = Body_Name
	Body.add_child(Shape_Node)
	return Body
