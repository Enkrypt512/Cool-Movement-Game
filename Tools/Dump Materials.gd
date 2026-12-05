# ============================================================================
#  Dump Materials
# ----------------------------------------------------------------------------
# A tool,not part of the game: it lists every surface the map is drawn with and what its material actually is.
#
# Run headless with godot --headless "res://Tools/Dump Materials.tscn".
# ============================================================================

extends Node
class_name DumpMaterials

# Run headless with godot --headless "res://Tools/Dump Materials.tscn": loads the model,finds its single mesh and prints each surface's triangle count,material class and name before Describe fills in the standard material's details.
func _ready() -> void:
	var Model: PackedScene = load("res://Assets/Models/Main map.glb") as PackedScene
	var Instance: Node3D = Model.instantiate() as Node3D
	add_child(Instance)
	var Visual: MeshInstance3D = null
	for Child: Node in Instance.get_children():
		if Child is MeshInstance3D:
			Visual = Child as MeshInstance3D
	if Visual == null:
		print("the model has no mesh in it")
		get_tree().quit(1)
		return
	var Source: Mesh = Visual.mesh
	print("surfaces: " + str(Source.get_surface_count()))
	for Surface: int in range(Source.get_surface_count()):
		var Surface_Material: Material = Source.surface_get_material(Surface)
		# TODO: a surface with no index buffer reports 0 triangles here;fall back to the vertex count the way Tools/Bake Main Map.gd does.
		var Triangles: int = (Source.surface_get_arrays(Surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print("")
		print("surface " + str(Surface) + "," + str(Triangles) + " triangles")
		if Surface_Material == null:
			print("  no material at all")
			continue
		print("  material: " + Surface_Material.get_class() + " named " + str(Surface_Material.resource_name))
		if Surface_Material is StandardMaterial3D:
			Describe(Surface_Material as StandardMaterial3D)
		elif Surface_Material is ORMMaterial3D:
			# The orm branch only names the type - enough to spot a surface that should have merged as a standard one,though its channels go undescribed.
			print("  this is an orm material")
	get_tree().quit()


# Prints the settings of one standard material that decide how its surface looks - albedo colour,transparency,shading,texture maps,normal mapping,culling,depth test and grow - so a wrong looking surface can be pinned to one setting.
func Describe(Surface_Material: StandardMaterial3D) -> void:
	print("  albedo: " + str(Surface_Material.albedo_color))
	print("  transparency: " + str(Surface_Material.transparency))
	print("  shading: " + str(Surface_Material.shading_mode))
	if Surface_Material.albedo_texture == null:
		print("  no albedo texture")
	else:
		print("  albedo texture: " + Surface_Material.albedo_texture.get_class() + " " + str(Surface_Material.albedo_texture.get_width()) + " by " + str(Surface_Material.albedo_texture.get_height()))
	if Surface_Material.roughness_texture == null:
		print("  no roughness texture")
	if Surface_Material.normal_enabled:
		print("  normal texture: " + ("yes" if Surface_Material.normal_texture != null else "no"))
	print("  cull: " + str(Surface_Material.cull_mode))
	print("  no depth test: " + str(Surface_Material.no_depth_test))
	print("  grow: " + str(Surface_Material.grow))
