# ============================================================================
#  Measure Map
# ----------------------------------------------------------------------------
# A tool,not part of the game: it sums the area of every triangle in the baked navigation mesh.
#
# Prints the walkable total against the old flat arena's 968392 square units.
# Run headless with godot --headless "res://Tools/Measure Map.tscn".
# ============================================================================

extends Node
class_name MeasureMap

# TODO: the old arena's 968.39246 thousand square units was measured once by hand;re-derive it if this comparison baseline should ever change.
@export var Old_Arena_Area: float = 968.39246 * 1000.0


# Run headless with godot --headless "res://Tools/Measure Map.tscn": loads the saved navigation mesh,walks every polygon for its area and keeps the corners for the bounds,then prints the walkable total against the old arena's figure.
func _ready() -> void:
	var Navigation_Mesh: NavigationMesh = load("res://Assets/Models/Main Map Navigation.res") as NavigationMesh
	if Navigation_Mesh == null:
		print("no navigation mesh")
		get_tree().quit(1)
		return
	var Vertices: PackedVector3Array = Navigation_Mesh.get_vertices()
	var Area: float = 0.0
	var Lowest: Vector3 = Vertices[0]
	var Highest: Vector3 = Vertices[0]
	# Navigation mesh polygons are triangles by contract,so the three corners can be indexed straight out of the polygon.
	for Index: int in range(Navigation_Mesh.get_polygon_count()):
		var Polygon: PackedInt32Array = Navigation_Mesh.get_polygon(Index)
		Area += Triangle_Area(Vertices[Polygon[0]],Vertices[Polygon[1]],Vertices[Polygon[2]])
		for Corner: int in Polygon:
			var Vertex: Vector3 = Vertices[Corner]
			Lowest = Vector3(minf(Lowest.x,Vertex.x),minf(Lowest.y,Vertex.y),minf(Lowest.z,Vertex.z))
			Highest = Vector3(maxf(Highest.x,Vertex.x),maxf(Highest.y,Vertex.y),maxf(Highest.z,Vertex.z))
	print("")
	print("walkable surface: " + str(int(Area)) + " square units")
	print("the flat arena this replaced: " + str(int(Old_Arena_Area)) + " square units")
	print("so the map is " + str(int(Area / Old_Arena_Area * 100.0)) + " percent of the old arena to run around in")
	print("it spreads over " + str(Highest - Lowest) + ",which is " + str((Highest - Lowest) / 20.0) + " of the model")
	get_tree().quit()


# The area of one triangle: half the length of the cross product of two edges meeting at its first corner,asked once per polygon of the mesh.
func Triangle_Area(First: Vector3,Second: Vector3,Third: Vector3) -> float:
	return (Second - First).cross(Third - First).length() / 2.0
