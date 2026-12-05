# ============================================================================
#  Probe Main
# ----------------------------------------------------------------------------
# A tool,not part of the game: it opens the freeplay map the way the menu does and reports what ended up in the world.
#
# Prints a snapshot every Seconds over Watch_Seconds,so a broken map is obvious without a window.
# Run headless with godot --headless "res://Tools/Probe Main.tscn".
# ============================================================================

extends Node
class_name ProbeMain

@export var Watch_Seconds: float = 8.0
@export var Seconds: int = 5
var Map: Node = null

# Run headless with godot --headless "res://Tools/Probe Main.tscn": adds the map scene,waits two physics frames for its collision,then reports immediately and at Seconds evenly spread points across Watch_Seconds before quitting.
func _ready() -> void:
	Map = load("res://Scenes/Main.tscn").instantiate()
	add_child(Map)
	# Two physics frames,so the model's collision shapes exist by the time the first report looks at them.
	await get_tree().physics_frame
	await get_tree().physics_frame
	Report("just opened")
	for Second: int in range(Seconds):
		await get_tree().create_timer(Watch_Seconds / float(Seconds)).timeout
		Report("after " + str(float(Second + 1) * Watch_Seconds / float(Seconds)) + "s")
	get_tree().quit()


# Prints one snapshot of the map: the model's mesh and colliders,the navigation mesh's polygon count,the floor box,the spread of spawn heights,the car,the player and enemy counts and anything that has fallen below the world.
func Report(When: String) -> void:
	var Model: Node3D = Map.get_node_or_null("Map") as Node3D
	var Region: NavigationRegion3D = Map.get_node_or_null("Navigation Region") as NavigationRegion3D
	var Floor: CSGBox3D = Map.get_node_or_null("Navigation Region/Floor") as CSGBox3D
	var Spawns: Node3D = Map.get_node_or_null("Spawn Locations") as Node3D
	var Car: Node3D = Map.get_node_or_null("Car") as Node3D
	print("=== " + When)
	if Model == null:
		print("  the model is missing")
	else:
		var Visual: MeshInstance3D = null
		for Child: Node in Model.get_children():
			if Child is MeshInstance3D:
				Visual = Child as MeshInstance3D
		if Visual == null:
			print("  the model has no mesh in it")
		else:
			print("  model mesh surfaces: " + str(Visual.mesh.get_surface_count()) + ",visible " + str(Visual.visible))
		# The collider count is every child of the model node but the drawn mesh,which the import merged down to one.
		print("  model at " + str(Model.position) + ",colliders " + str(Model.get_child_count() - 1))
		var Body: MeshInstance3D = null
		var Collision: CollisionShape3D = null
		# A second walk finds the collision body the import built and the shape it carries,so the face count can be printed below.
		for Child: Node in Model.get_children():
			if Child is MeshInstance3D:
				Body = Child as MeshInstance3D
			elif Child is StaticBody3D:
				Collision = Child.get_node_or_null("Collision Shape") as CollisionShape3D
		if Collision == null:
			print("  the model has no collision body")
		else:
			var Trimesh: ConcavePolygonShape3D = Collision.shape as ConcavePolygonShape3D
			print("  collision faces: " + (str(Trimesh.get_faces().size() / 3) if Trimesh != null else "not a trimesh"))
	if Region == null:
		print("  no navigation region")
	else:
		var Navigation_Mesh: NavigationMesh = Region.navigation_mesh
		print("  navmesh: " + (str(Navigation_Mesh.get_polygon_count()) + " polygons" if Navigation_Mesh != null else "none"))
	if Floor != null:
		print("  floor box " + str(Floor.size) + " at " + str(Floor.global_position) + ",solid " + str(Floor.use_collision) + ",seen " + str(Floor.visible))
	if Spawns != null:
		var Heights: Array[float] = []
		for Child: Node in Spawns.get_children():
			Heights.append((Child as Node3D).global_position.y)
		print("  spawn points: " + str(Spawns.get_child_count()) + " between " + str(Heights.min()) + " and " + str(Heights.max()))
	if Car != null:
		print("  car at " + str(Car.global_position))
	var Players: Array[Node] = get_tree().get_nodes_in_group("Player")
	print("  players alive: " + str(Players.size()))
	for Player_Node: Node3D in Players:
		print("    player at " + str(Player_Node.global_position))
	var Enemies: Array[Node] = get_tree().get_nodes_in_group("Enemy")
	print("  enemies alive: " + str(Enemies.size()))
	var Lowest: float = 1000000.0
	var Inside: int = 0
	# TODO: -30 is this map's guess at below the world and is written out again for the health boxes;lift it into one exported threshold if the floor ever moves.
	for Enemy_Node: Node3D in Enemies:
		Lowest = minf(Lowest,Enemy_Node.global_position.y)
		if Enemy_Node.global_position.y < -30.0:
			Inside += 1
	print("  lowest enemy " + str(Lowest) + ",fallen out of the world " + str(Inside))
	var Boxes: Node3D = Map.get_node_or_null("Health Boxes") as Node3D
	if Boxes != null:
		print("  health boxes: " + str(Boxes.get_child_count()))
		var Dropped: int = 0
		for Box: Node in Boxes.get_children():
			if (Box as Node3D).global_position.y < -30.0:
				Dropped += 1
		print("  health boxes fallen out of the world: " + str(Dropped))
