# ============================================================================
#  Bake Main Map
# ----------------------------------------------------------------------------
# A tool,not part of the game: it bakes the map's navigation mesh to a file and reports the ground along the way.
#
# Map_Place must match the transform the map scene gives the model,so rerun after the model moves.
# Run headless with godot --headless "res://Tools/Bake Main Map.tscn".
# ============================================================================

extends Node3D
class_name BakeMainMap

@export var Model_Path: String = "res://Assets/Models/Main map.glb"
@export var Save_Path: String = "res://Assets/Models/Main Map Navigation.res"
# TODO: Map_Place is copied by hand from the transform the map scene gives the model;read it out of Scenes/Main.tscn so the two cannot drift apart.
@export var Map_Place: Vector3 = Vector3(86.75,4.8,48.0)

# In game units;the climb has room for the ramps between levels,which are taller than the player. The half unit cell size keeps the voxel grid inside its 32 bit cell count - ask for more cells and it silently returns an empty mesh.
@export var Agent_Radius: float = 0.5
@export var Agent_Height: float = 2.0
@export var Agent_Climb: float = 2.0
@export var Cell_Size: float = 0.5
@export var Cell_Height: float = 0.5
@export var Columns: int = 242
@export var Rows: int = 233
@export var Headroom_Wanted: float = 5.0
@export var Headroom_Ray: float = 2.0
@export var Flat_Radius: float = 3.0
@export var Flat_Tolerance: float = 2.0
@export var Spawn_Count: int = 7
@export var Car_Offset_Wanted: float = 100.0


# The footprint the ground grid was laid out over,kept because both the grid itself and the walk over the baked mesh have to agree on where a column is.
var Bounds: AABB = AABB()
var Step_X: float = 1.0
var Step_Z: float = 1.0
# Run headless with godot --headless "res://Tools/Bake Main Map.tscn": loads the model at Map_Place,probes the whole grid,bakes the navigation mesh,diagnoses it,marks the columns it covers and chooses the spawn and car points,then quits.
func _ready() -> void:
	var Model: PackedScene = load(Model_Path) as PackedScene
	if Model == null:
		print("no model at " + Model_Path)
		get_tree().quit(1)
		return
	var Instance: Node3D = Model.instantiate() as Node3D
	Instance.position = Map_Place
	add_child(Instance)
	# Three physics frames,because the collision the physics engine builds from raw faces is not ready for raycasts on the frame the model is added.
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	await Report(Instance)
	var Ground: Dictionary = Report_Ground(Instance)
	var Nav_Mesh: NavigationMesh = await Bake(Instance)
	if Nav_Mesh == null:
		get_tree().quit(1)
		return
	var Region: NavigationRegion3D = NavigationRegion3D.new()
	Region.navigation_mesh = Nav_Mesh
	add_child(Region)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Diagnose(Nav_Mesh)
	var On_Path: Dictionary = On_Mesh(Nav_Mesh,Ground)
	print("")
	print("columns standing on the baked mesh: " + str(On_Path.size()))
	Choose(Ground,On_Path)
	get_tree().quit()


# The first MeshInstance3D under the root - the whole level after the import flattened it - or nothing when the import produced no mesh at all.
func Find_Visual(Instance: Node3D) -> MeshInstance3D:
	for Child: Node in Instance.get_children():
		if Child is MeshInstance3D:
			return Child as MeshInstance3D
	return null


# Prints the model's node,surface and triangle counts and its world bounds,so an import that came out empty or at the wrong scale is seen here before anything is baked.
func Report(Instance: Node3D) -> void:
	var Visual: MeshInstance3D = Find_Visual(Instance)
	print("nodes under the model root: " + str(Instance.get_child_count()))
	if Visual == null:
		print("the model has no mesh in it")
		return
	var Visual_Mesh: Mesh = Visual.mesh
	print("surfaces: " + str(Visual_Mesh.get_surface_count()))
	var Triangles: int = 0
	for Surface: int in range(Visual_Mesh.get_surface_count()):
		# A surface carries its own index buffer when it has one;without it the vertex count divided by three is the triangle count.
		var Indices: PackedInt32Array = Visual_Mesh.surface_get_arrays(Surface)[Mesh.ARRAY_INDEX]
		Triangles += (Indices.size() if !Indices.is_empty() else Visual_Mesh.surface_get_array_len(Surface)) / 3
	print("triangles: " + str(Triangles))
	var Bounds: AABB = Visual.global_transform * Visual.get_aabb()
	print("bounds: " + str(Bounds.position) + " to " + str(Bounds.end))
	print("size: " + str(Bounds.size))
	print("centre: " + str(Bounds.get_center()))


# Raycasts every column of the footprint grid and records the surface height under it,the headroom above and how flat the surroundings are,printing a glyph map of the footprint;everything is kept so the spawn points can be chosen from it.
func Report_Ground(Instance: Node3D) -> Dictionary:
	var Visual: MeshInstance3D = Find_Visual(Instance)
	var Found: Dictionary = {}
	if Visual == null:
		return Found
	Bounds = Visual.global_transform * Visual.get_aabb()
	var Space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	Step_X = Bounds.size.x / float(Columns)
	Step_Z = Bounds.size.z / float(Rows)
	# Every ray runs from above the model's bounds to below them,so whatever could be hit along a column is asked about in one go.
	var Top: float = Bounds.end.y + 5.0
	var Bottom: float = Bounds.position.y - 5.0
	var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3.ZERO,Vector3.ONE)
	Query.collision_mask = 1
	var Grounded: int = 0
	print("")
	print("surface under each column of the grid,and headroom above it:")
	print("x starts at " + str(int(Bounds.position.x)) + " in " + str(int(Step_X)) + " unit steps,z runs down the page")
	# The rows print from the last one back,so the page reads with the far edge of the footprint at the top.
	for Row: int in range(Rows - 1,-1,-1):
		var Line: String = ""
		for Column: int in range(Columns):
			var Point: Vector3 = Vector3(Bounds.position.x + (float(Column) + 0.5) * Step_X,0.0,Bounds.position.z + (float(Row) + 0.5) * Step_Z)
			Query.from = Vector3(Point.x,Top,Point.z)
			Query.to = Vector3(Point.x,Bottom,Point.z)
			var Down: Dictionary = Space.intersect_ray(Query)
			if Down.is_empty():
				Line += " "
				continue
			Grounded += 1
			var Floor_Height: float = (Down["position"] as Vector3).y
			var Cell: Dictionary = Flat_Around(Space,Query,Point,Floor_Height,Top,Bottom)
			Found[Vector2i(Column,Row)] = Cell
			# The glyph ladder: '!' is uneven ground,'#' is under 5 units of headroom,'+' is under Headroom_Wanted,and the rest ('-','_','.',':','o','O','@') band the ground height from lowest to highest.
			if !Cell["flat"]:
				Line += "!"
			elif Cell["room"] < 5.0:
				Line += "#"
			elif Cell["room"] < Headroom_Wanted:
				Line += "+"
			elif Floor_Height < -5.0:
				Line += "-"
			elif Floor_Height < 0.0:
				Line += "_"
			elif Floor_Height < 5.0:
				Line += "."
			elif Floor_Height < 10.0:
				Line += ":"
			elif Floor_Height < 20.0:
				Line += "o"
			elif Floor_Height < 35.0:
				Line += "O"
			else:
				Line += "@"
		print(str(int(Bounds.position.z + (float(Row) + 0.5) * Step_Z)).rpad(7) + " " + Line)
	print("")
	print("columns with ground under them: " + str(Grounded) + " of " + str(Columns * Rows))
	var Heights: Array[float] = []
	for Key: Vector2i in Found:
		Heights.append(Found[Key]["height"])
	Heights.sort()
	if !Heights.is_empty():
		print("ground height: lowest " + str(Heights[0]) + ",middle " + str(Heights[Heights.size() / 2]) + ",highest " + str(Heights[Heights.size() - 1]))
		print("")
		print("how much of the map sits at each height,in bands of 10:")
		# The heights sorted above are chopped into 10 unit bands and drawn as bars,so the map's shape in height is visible without walking the grid again.
		for Band: int in range(-30,60,10):
			var In_Band: int = 0
			for Height: float in Heights:
				if Height >= float(Band) && Height < float(Band + 10):
					In_Band += 1
			print("  " + str(Band).rpad(5) + " to " + str(Band + 10).rpad(4) + " " + str(In_Band).rpad(6) + " " + "#".repeat(In_Band * 60 / Heights.size()))
	return Found


# The height under a point,the room above it and whether the ground is flat enough to stand something on - one ray up from just above the surface,then four rays down at Flat_Radius,each within Flat_Tolerance of the middle height.
func Flat_Around(Space: PhysicsDirectSpaceState3D,Query: PhysicsRayQueryParameters3D,Point: Vector3,Height: float,Top: float,Bottom: float) -> Dictionary:
	var Room: float = Top
	# The upward ray starts Headroom_Ray above the surface,so the floor's own triangle cannot answer for the ceiling.
	Query.from = Vector3(Point.x,Height + Headroom_Ray,Point.z)
	Query.to = Vector3(Point.x,Top,Point.z)
	var Up: Dictionary = Space.intersect_ray(Query)
	if !Up.is_empty():
		Room = (Up["position"] as Vector3).y - Height
	var Flat: bool = true
	for Offset: Vector2 in [Vector2(Flat_Radius,0.0),Vector2(-Flat_Radius,0.0),Vector2(0.0,Flat_Radius),Vector2(0.0,-Flat_Radius)]:
		Query.from = Vector3(Point.x + Offset.x,Top,Point.z + Offset.y)
		Query.to = Vector3(Point.x + Offset.x,Bottom,Point.z + Offset.y)
		var Neighbour: Dictionary = Space.intersect_ray(Query)
		if Neighbour.is_empty() || absf((Neighbour["position"] as Vector3).y - Height) > Flat_Tolerance:
			Flat = false
	return {"height":Height,"room":Room,"flat":Flat,"point":Vector3(Point.x,Height,Point.z)}


# Bakes a navigation mesh over the model with the tuned agent and grid numbers - parsing the model's own meshes as the source geometry - then moves it into the world and saves it,returning nothing when the bake came out empty.
func Bake(Instance: Node3D) -> NavigationMesh:
	var Nav_Mesh: NavigationMesh = NavigationMesh.new()
	# The radius is snapped to the cell size because the generator can only honour a radius it can express in whole cells.
	Nav_Mesh.agent_radius = snappedf(Agent_Radius,Cell_Size)
	Nav_Mesh.agent_height = Agent_Height
	Nav_Mesh.agent_max_climb = Agent_Climb
	Nav_Mesh.cell_size = Cell_Size
	Nav_Mesh.cell_height = Cell_Height
	# The model is drawn from real triangles and carries no constructive solid geometry shapes,and the mesh a collision shape is built from is not something the generator can voxelise anyway,so the meshes it draws are what bakes.
	Nav_Mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_MESH_INSTANCES
	Nav_Mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	var Source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(Nav_Mesh,Source,Instance)
	# Timed,so a slower bake after a model change is visible in the report.
	var Started: int = Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data(Nav_Mesh,Source)
	print("")
	print("bake took " + str(float(Time.get_ticks_msec() - Started) / 1000.0) + "s")
	Place(Nav_Mesh)
	print("vertices: " + str(Nav_Mesh.get_vertices().size()))
	print("polygons: " + str(Nav_Mesh.get_polygon_count()))
	# TODO: an empty bake is only printed,never explained - say how many cells the generator needed versus how many it can hold,so a footprint that outgrew the 32 bit count is diagnosed at a glance.
	if Nav_Mesh.get_polygon_count() == 0:
		print("nothing baked,leaving the old file alone")
		return null
	var Saved: Error = ResourceSaver.save(Nav_Mesh,Save_Path)
	print("saved " + Save_Path + " (error " + str(Saved) + ")")
	return Nav_Mesh


# Moves the baked mesh: the generator never applies the given node's transform,so the bake lands in the model's coordinates - Map_Place away and the wrong height - the map holds its region at the origin,so the placement joins every vertex.
func Place(Nav_Mesh: NavigationMesh) -> void:
	var Vertices: PackedVector3Array = Nav_Mesh.get_vertices()
	for Index: int in range(Vertices.size()):
		Vertices[Index] += Map_Place
	Nav_Mesh.set_vertices(Vertices)
	print("moved the baked mesh by " + str(Map_Place) + " to line it up with the model")


# Prints the vertex and polygon counts of the baked mesh and the box it reaches,so one that came out empty or in the wrong place shows up here rather than as a pile of rejected spawn points.
func Diagnose(Nav_Mesh: NavigationMesh) -> void:
	var Vertices: PackedVector3Array = Nav_Mesh.get_vertices()
	var Lowest: Vector3 = Vertices[0]
	var Highest: Vector3 = Vertices[0]
	for Vertex: Vector3 in Vertices:
		Lowest = Vector3(minf(Lowest.x,Vertex.x),minf(Lowest.y,Vertex.y),minf(Lowest.z,Vertex.z))
		Highest = Vector3(maxf(Highest.x,Vertex.x),maxf(Highest.y,Vertex.y),maxf(Highest.z,Vertex.z))
	print("")
	print("the baked mesh has " + str(Vertices.size()) + " vertices and " + str(Nav_Mesh.get_polygon_count()) + " polygons")
	print("it reaches " + str(Lowest) + " to " + str(Highest))


# The columns on the baked mesh,read straight off the polygons since the navigation map answers only once the server has the region - a full mesh walk per column would take hours,so each polygon marks the columns under it instead.
func On_Mesh(Nav_Mesh: NavigationMesh,Ground: Dictionary) -> Dictionary:
	var Marked: Dictionary = {}
	var Vertices: PackedVector3Array = Nav_Mesh.get_vertices()
	for Index: int in range(Nav_Mesh.get_polygon_count()):
		var Polygon: PackedInt32Array = Nav_Mesh.get_polygon(Index)
		var First: Vector3 = Vertices[Polygon[0]]
		var Second: Vector3 = Vertices[Polygon[1]]
		var Third: Vector3 = Vertices[Polygon[2]]
		var Height: float = First.y
		# The columns the triangle covers in plan view,worked out from its own corners against the grid rather than by asking every column,since a triangle only spans a few.
		var Low_Column: int = int(floor((minf(First.x,minf(Second.x,Third.x)) - Bounds.position.x) / Step_X))
		var High_Column: int = int(floor((maxf(First.x,maxf(Second.x,Third.x)) - Bounds.position.x) / Step_X))
		var Low_Row: int = int(floor((minf(First.z,minf(Second.z,Third.z)) - Bounds.position.z) / Step_Z))
		var High_Row: int = int(floor((maxf(First.z,maxf(Second.z,Third.z)) - Bounds.position.z) / Step_Z))
		for Row: int in range(maxi(Low_Row,0),mini(High_Row,Rows - 1) + 1):
			for Column: int in range(maxi(Low_Column,0),mini(High_Column,Columns - 1) + 1):
				var Key: Vector2i = Vector2i(Column,Row)
				if Marked.has(Key):
					continue
				if !Ground.has(Key):
					continue
				var Point: Vector3 = (Ground[Key] as Dictionary)["point"]
				# The column has to sit within 2 units of the polygon's height - a flat polygon on another floor cannot be what it is standing on.
				if absf(Point.y - Height) > 2.0:
					continue
				var Across: float = Turn(First,Second,Third)
				# A triangle with no winding has no inside,so it can mark nothing.
				if absf(Across) < 0.0001:
					continue
				if (Across > 0.0) == (Turn(First,Second,Point) > 0.0) && (Across > 0.0) == (Turn(Second,Third,Point) > 0.0) && (Across > 0.0) == (Turn(Third,First,Point) > 0.0):
					Marked[Key] = true
	return Marked


# Which way a corner of a triangle turns in plan view - the sign is the winding,and the same test on all three edges is what decides whether a point lies inside the triangle.
func Turn(One: Vector3,Two: Vector3,Three: Vector3) -> float:
	return (Two.x - One.x) * (Three.z - One.z) - (Three.x - One.x) * (Two.z - One.z)


# Picks the map scene's spawn points: flat ground,headroom and a route on the navigation mesh,then spread as far apart as the map allows so a respawn does not land where the player just died.
func Choose(Ground: Dictionary,On_Path: Dictionary) -> void:
	var Usable: Array[Dictionary] = []
	# Named for the worst case of the flat test - ground that turned out to be a ceiling - though it counts every spot that failed it.
	var Rejected_Upside_Down: int = 0
	var Rejected_Tight: int = 0
	var Rejected_Off_Path: int = 0
	for Key: Vector2i in Ground:
		var Cell: Dictionary = Ground[Key]
		if !Cell["flat"]:
			Rejected_Upside_Down += 1
			continue
		if Cell["room"] < Headroom_Wanted:
			Rejected_Tight += 1
			continue
		if !On_Path.has(Key):
			Rejected_Off_Path += 1
			continue
		Usable.append(Cell)
	print("")
	print("spots rejected for being uneven: " + str(Rejected_Upside_Down))
	print("spots rejected for having no headroom: " + str(Rejected_Tight))
	print("spots rejected for being off the navigation mesh: " + str(Rejected_Off_Path))
	print("spots a spawn could go: " + str(Usable.size()))
	if Usable.is_empty():
		return
	# The middle of every usable spot: the first spawn goes to the one nearest it,and the car wants to end up near it too.
	var Middle: Vector3 = Vector3.ZERO
	for Cell: Dictionary in Usable:
		Middle += Cell["point"]
	Middle /= float(Usable.size())
	var Chosen: Array[Dictionary] = []
	var Nearest: Dictionary = Usable[0]
	for Cell: Dictionary in Usable:
		if (Cell["point"] as Vector3).distance_squared_to(Middle) < (Nearest["point"] as Vector3).distance_squared_to(Middle):
			Nearest = Cell
	Chosen.append(Nearest)
	# Each new spawn is the usable spot farthest from the ones already taken,which spreads them without having to measure every pair against every other.
	while Chosen.size() < Spawn_Count:
		var Best: Dictionary = {}
		var Best_Distance: float = -1.0
		for Cell: Dictionary in Usable:
			if Chosen.has(Cell):
				continue
			var Closest: float = 1.0e20
			for Taken: Dictionary in Chosen:
				Closest = minf(Closest,(Cell["point"] as Vector3).distance_to(Taken["point"]))
			if Closest > Best_Distance:
				Best_Distance = Closest
				Best = Cell
		if Best.is_empty():
			break
		Chosen.append(Best)
	print("")
	print("spawn locations,ground level:")
	for Cell: Dictionary in Chosen:
		print("  " + str(Cell["point"]) + "   headroom " + str(int(Cell["room"])))
	var Car: Dictionary = {}
	var Car_Score: float = 1.0e20
	for Cell: Dictionary in Usable:
		var Away: float = 1.0e20
		for Taken: Dictionary in Chosen:
			Away = minf(Away,(Cell["point"] as Vector3).distance_to(Taken["point"]))
		if Away < Car_Offset_Wanted:
			continue
		# The car wants to be easy to drive to,so it goes as near the middle of the map as it can while staying clear of every spawn point.
		var Score: float = (Cell["point"] as Vector3).distance_to(Middle)
		if Score < Car_Score:
			Car_Score = Score
			Car = Cell
	if !Car.is_empty():
		print("car spot: " + str(Car["point"]) + "   headroom " + str(int(Car["room"])))
