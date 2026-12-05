# Probe: sends a capsule through a floor portal, then a low wall portal, checking exit height.
extends Node3D

var Floor_Portal: Node3D = null
var Low_Wall: Node3D = null
var Body: CharacterBody3D = null


func _ready() -> void:
	Build_Floor()
	Floor_Portal = Make_Portal(Transform3D(Basis(Vector3.RIGHT,-PI * 0.5),Vector3(0,0.02,0)))
	Low_Wall = Make_Portal(Transform3D(Basis(),Vector3(8,0.8,-10)))
	Body = CharacterBody3D.new()
	var Shape: CollisionShape3D = CollisionShape3D.new()
	var Capsule: CapsuleShape3D = CapsuleShape3D.new()
	Capsule.height = 3.0
	Capsule.radius = 0.5
	Shape.shape = Capsule
	Body.add_child(Shape)
	add_child(Body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Test 1: Floor mouth
	Body.global_position = Vector3(0,1.5,-0.5)
	Body.velocity = Vector3(0,0,-2)
	Floor_Portal.set("Reentry_Cooldown",0.0)
	Floor_Portal.call("Try_Teleport",Body)
	print("TEST 1 - FLOOR MOUTH: exit y=",snappedf_y(Body.global_position.y)," feet offset=",feet_offset_y(Body.global_position.y))
	await Wait()
	# Reset
	Body.global_position = Vector3(0,1.5,-0.5)
	Body.velocity = Vector3(0,0,-2)
	# Test 2: Low wall mouth
	Low_Wall.set("Reentry_Cooldown",0.0)
	Low_Wall.call("Try_Teleport",Body)
	print("TEST 2 - LOW WALL: exit y=",snappedf_y(Body.global_position.y)," feet offset=",feet_offset_y(Body.global_position.y))
	await Wait()
	# Test 3: High wall mouth
	var High_Wall = Make_Portal(Transform3D(Basis(),Vector3(20,2.0,-10)))
	High_Wall.set("Linked",Floor_Portal)
	Floor_Portal.set("Linked",High_Wall)
	Body.global_position = Vector3(20,1.5,-9.0)
	Body.velocity = Vector3(0,0,-2)
	High_Wall.set("Reentry_Cooldown",0.0)
	High_Wall.call("Try_Teleport",Body)
	print("TEST 3 - HIGH WALL: exit y=",snappedf_y(Body.global_position.y)," feet offset=",feet_offset_y(Body.global_position.y))
	get_tree().quit()


func Wait() -> void:
	await get_tree().create_timer(0.5).timeout


func snappedf_y(v:float) -> String:
	return str(floor(v/0.01+0.5)*0.01)


func feet_offset_y(v:float) -> String:
	return str(snappedf_y(v - 1.5))


func Pos(v:Vector3) -> String:
	return "(" + str(snappedf_x(v.x)) + "," + str(snappedf_y(v.y)) + "," + str(snappedf_x(v.z)) + ")"


func snappedf_x(v:float) -> String:
	return str(floor(v/0.01+0.5)*0.01)


func Make_Portal(Placement: Transform3D) -> Node3D:
	var New_Portal: Node3D = (load("res://Scenes/Gameplay/Entities/Portal.tscn") as PackedScene).instantiate()
	add_child(New_Portal)
	New_Portal.global_transform = Placement
	return New_Portal


func Build_Floor() -> void:
	var Collision: CollisionShape3D = CollisionShape3D.new()
	var Box: BoxShape3D = BoxShape3D.new()
	Box.size = Vector3(60,1,60)
	Collision.shape = Box
	var Floor_Body: StaticBody3D = StaticBody3D.new()
	Floor_Body.add_child(Collision)
	add_child(Floor_Body)
	Floor_Body.global_position = Vector3(0,-0.5,0)