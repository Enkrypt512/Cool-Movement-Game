# ============================================================================
#  Stages Tests
# ----------------------------------------------------------------------------
# The three stage bugs pinned down: the hub tunnel cover on landing, the win tunnel drop and the enemy navmesh.
#
# The navmesh is baked at run time from the geometry that just loaded, so these checks tell that bake apart from an unusable one.
# ============================================================================

extends TestSuite
class_name TestStages

var Stage: Node = null
var Player: CharacterBody3D = null


# Mounts stage 1-1 with its player in hand,runs each bug's section in turn and then drops the stage and restores the mod state the suite found.
func _ready() -> void:
	Suite_Name = "Stages"
	Watchdog(300.0)
	# The root is still busy adding this node,so a frame is waited out before anything is mounted.
	await get_tree().process_frame
	# These sections are about the game's own stage: a mod the player installed may replace the player,and then they would be measuring the mod.
	await Silence_Outside_Mods()
	GameManager.Current_Stage = "1-1"
	Stage = await Mount("res://Scenes/Stage.tscn")
	if Stage == null:
		await Restore_Outside_Mods()
		Finish()
		return
	Player = Stage.get("Player") as CharacterBody3D
	if Check(Player != null,"the stage has a player"):
		await Section_Hub_Cover()
		await Section_Enemy_Pathfinding()
		await Section_Record_Display()
		await Section_Win_Tunnel()
	await Drop(Stage)
	await Section_Custom_Stage()
	await Restore_Outside_Mods()
	Finish()


# A stage a mod adds is the map and nothing else:the shipped hub and finish are taken out of the scene,the player starts at the world origin and the run is live from the first frame instead of falling in and walking out of a door.
func Section_Custom_Stage() -> void:
	Section("a custom stage starts on the map itself")
	# The scene lives beside the loader's own files rather than in the mods folder,so the run leaves nothing behind for the next start to discover as a broken mod.
	var Level_Path: String = "user://Stage Content Probe.tscn"
	var Writer: FileAccess = FileAccess.open(Level_Path,FileAccess.WRITE)
	if !Check(Writer != null,"the probe stage scene could be written"):
		return
	Writer.store_string("[gd_scene format=3]\n\n[node name=\"Stage Content\" type=\"Node3D\"]\n")
	Writer.close()
	var Key: String = "custom:test.stage_content"
	GameManager.Set_Custom_Stages([{
		"Key": Key,
		"Path": Level_Path,
		"Name": "Stage Content Probe",
		"Author": "Tests",
		"Description": "",
		"Mod_Identifier": "test.stage_content",
	}])
	GameManager.Current_Stage = Key
	var Custom_Stage: Node = await Mount("res://Scenes/Stage.tscn")
	if Custom_Stage != null:
		Check(Custom_Stage.get_node_or_null("Hub") == null,"the hub is not placed")
		Check(Custom_Stage.get_node_or_null("Win Area") == null,"the finish is not placed")
		Equal(Custom_Stage.get("Current_Phase"),"Stage_Active","the run is live from the first frame")
		Equal(Custom_Stage.call("Get_Stage_Display_Name"),"Stage Content Probe","the stage goes by its manifest name")
		var Spawned_Player: CharacterBody3D = Custom_Stage.get("Player") as CharacterBody3D
		if Check(Spawned_Player != null,"the stage has a player"):
			Equal(Vector3(Spawned_Player.global_position.x,0.0,Spawned_Player.global_position.z),Vector3.ZERO,"the player starts at the world origin")
		Equal(Custom_Stage.get_node("User Interface Layer/InGame Menu").visible,false,"the in-game menu stays closed")
		await Drop(Custom_Stage)
	GameManager.Set_Custom_Stages([])
	GameManager.Current_Stage = "1-1"
	DirAccess.remove_absolute(Level_Path)


# Every body shaped thing under the stage's arena geometry,walked by hand rather than asked for by group - TODO: only Arena/Stage Geometry is searched,so a stage keeping its enemies elsewhere needs this widened before it can be checked.
func Find_Enemies() -> Array[Node3D]:
	var Found: Array[Node3D] = []
	Walk(Stage.get_node_or_null("Arena/Stage Geometry"),Found)
	return Found


# The walk itself: anything shaped like a body is collected and every child is descended into,so the whole arena subtree is covered exactly once.
func Walk(Current: Node,Result: Array[Node3D]) -> void:
	if Current == null:
		return
	if Current is CharacterBody3D:
		Result.append(Current as Node3D)
	for Child: Node in Current.get_children():
		Walk(Child,Result)


# Waits for the player to land at the bottom of the hub shaft,then checks the cover closed on the landing itself - bug 1 - and that the stage settles into the hub afterwards.
func Section_Hub_Cover() -> void:
	Section("bug 1: the hub tunnel cover closes as you land")
	Equal(Stage.get("Falling_In"),true,"the stage starts with the player falling in from the hub")
	var Cover: StaticBody3D = Stage.get_node_or_null("Hub/Tunnel Cover") as StaticBody3D
	if !Check(Cover != null,"the hub has a tunnel cover"):
		return
	var Open_Position: float = Cover.position.x
	var Landed: bool = false
	for _Index: int in range(600):
		await get_tree().physics_frame
		if Stage.get("Tunnel_Landed"):
			Landed = true
			break
	if !Check(Landed,"the player lands at the bottom of the hub shaft"):
		return
	Check(Player.is_on_floor(),"and is standing on the hub floor")
	# The whole point of the bug: the cover has to close on the landing itself and not once the player has wandered far enough away from the shaft.
	Check(Stage.get("Tunnel_Cover_Closed"),"the cover starts closing the moment the landing registers")
	Greater(absf(Open_Position - 0.69),1.0,"the cover really did have somewhere to travel from")
	# TODO: 0.69 is the cover's closed x taken from the stage scene and 120 frames is the settle it is given;re-derive both here if the cover's travel ever changes.
	for _Index: int in range(120):
		await get_tree().physics_frame
	Near(Cover.position.x,0.69,0.05,"the cover finishes covering the shaft")
	Equal(Stage.get("Current_Phase"),"In_Hub","the stage settles into the hub")


# Wakes the stage with the player in the room and checks every enemy is standing on the navmesh,routed to the player,activated and - after six seconds of walking - closing in: bug 3.
func Section_Enemy_Pathfinding() -> void:
	Section("bug 3: the enemies follow a baked navmesh to the player")
	var Nav_Region: NavigationRegion3D = Stage.get_node_or_null("Arena/Navigation Region") as NavigationRegion3D
	if !Check(Nav_Region != null,"the stage has a Navigation Region"):
		return
	var Nav_Mesh: NavigationMesh = Nav_Region.navigation_mesh
	if !Check(Nav_Mesh != null,"the stage baked a navigation mesh"):
		return
	Greater(float(Nav_Mesh.get_polygon_count()),0.0,"the mesh has polygons in it")
	var Map: RID = Stage.get_world_3d().navigation_map
	Greater(float(NavigationServer3D.map_get_regions(Map).size()),0.0,"the navigation map knows about the region")

	var Enemies: Array[Node3D] = Find_Enemies()
	if !Check(Enemies.size() > 0,"the stage has enemies in it"):
		return
	Greater(float(Enemies.size()),0.0,"stage 1-1 has " + str(Enemies.size()) + " enemies")

	# The player is put in the middle of the room and the stage is woken up;before the fix the enemies had a target and were activated and still stood still.
	Stage.set("Stage_Active",true)
	Stage.call("Set_Phase","Stage_Active")
	# A hundred thousand health,so nothing the enemies do during the walk can end the check early.
	Player.Health = 100000
	Player.global_position = Vector3(0.0,3.0,-30.0)
	await Step(4)
	var Player_Point: Vector3 = Vector3(0.0,1.5,-30.0)
	# Nothing may shoot during this check: every enemy's Shooting_Range is pinned to 1,so the walking is the only thing being tested.
	for Enemy: Node3D in Enemies:
		Enemy.set("Shooting_Range",1.0)

	for Enemy: Node3D in Enemies:
		var Closest: Vector3 = NavigationServer3D.map_get_closest_point(Map,Enemy.global_position)
		Less(Closest.distance_to(Enemy.global_position),3.0,str(Enemy.name) + " is standing on the navigation mesh")
		var Route: PackedVector3Array = NavigationServer3D.map_get_path(Map,Enemy.global_position,Player_Point,true)
		Greater(float(Route.size()),1.0,str(Enemy.name) + " has a route to the player")

	await Step(10)
	var Start_Distances: Array[float] = []
	for Enemy: Node3D in Enemies:
		Start_Distances.append(Enemy.global_position.distance_to(Player_Point))
		Check(bool(Enemy.get("Activated")),str(Enemy.name) + " woke up with the player in the room")
	for Enemy: Node3D in Enemies:
		Check(Enemy.get("Target") != null,str(Enemy.name) + " has the player as its target")

	# Every enemy now has to walk almost the whole way in,so its approach range cannot be what is holding it still.
	await Step(360)
	var Closed: int = 0
	for Index: int in range(Enemies.size()):
		var Enemy: Node3D = Enemies[Index]
		if !is_instance_valid(Enemy):
			continue
		var Closed_By: float = Start_Distances[Index] - Enemy.global_position.distance_to(Player_Point)
		if Closed_By > 5.0:
			Closed += 1
	Equal(Closed,Enemies.size(),"every enemy walked at least 5 units towards the player")


# Calls the stage's own record line builder for a first run,a beaten time and a missed one,so a results line that quotes the run back as its own best is caught.
func Section_Record_Display() -> void:
	Section("the results lines do not quote the run being shown at itself")
	# On a first run there is no earlier record,so the line has to read as the value on its own rather than printing that value back as the best and calling it a new record.
	Equal(Stage.call("Build_Record_Line","Time","1 second","",true),"Time: 1 second","a first run shows only the time")
	Equal(Stage.call("Build_Record_Line","Damage Taken","0","",true),"Damage Taken: 0","a first run shows only the damage")
	Equal(Stage.call("Build_Record_Line","Enemies Killed","3 / 5","",false),"Enemies Killed: 3 / 5","a first run shows only the kills")
	var Beaten: String = str(Stage.call("Build_Record_Line","Time","0:58.00","1:00.00",true))
	Check(Beaten.contains("(Best: 1:00.00)"),"a beaten time still shows the old best")
	Check(Beaten.contains("NEW RECORD!"),"a beaten time still says new record")
	var Held: String = str(Stage.call("Build_Record_Line","Time","1:01.00","1:00.00",false))
	Check(!Held.contains("NEW RECORD!"),"a run that missed the best is not a new record")
	Check(Held.contains("(Best: 1:00.00)"),"a run that missed the best still shows the best")


# Runs the win tunnel end to end - the phase,the lock,the drop,the results - and checks the player never loses health on the way down: bug 2.
func Section_Win_Tunnel() -> void:
	Section("bug 2: the drop down the win tunnel leaves the player alive")
	Player.Health = 100
	Stage.call("On_Stage_Completed")
	Equal(Stage.get("Current_Phase"),"Win_Tunnel","the stage moves into the win tunnel")
	Equal(Stage.get("Win_Tunnel"),true,"the win tunnel is running")
	# Movement_Locked is set from the phase every physics frame,so one frame is waited for it to catch up with the phase that was just set.
	await Step(1)
	Equal(Player.Movement_Locked,true,"the player is held while the tunnel runs")

	var Win_Trigger: Area3D = Stage.get_node_or_null("Win Area/Win Trigger") as Area3D
	if !Check(Win_Trigger != null,"the win trigger is in the stage"):
		return
	Player.global_position = Win_Trigger.global_position + Vector3.UP
	await Step(20)
	Check(!Player.is_on_floor(),"the player is falling,not standing")

	var Lowest_Health: int = Player.Health
	var Landed: bool = false
	for _Index: int in range(600):
		await get_tree().physics_frame
		Lowest_Health = mini(Lowest_Health,Player.Health)
		if Player.is_on_floor():
			Landed = true
			break
	if !Check(Landed,"the player reaches the bottom of the shaft"):
		return
	Equal(Lowest_Health,100,"the player never loses health on the way down")
	# The player is still held the instant they land: the phase only leaves Win_Tunnel once the drop has been confirmed,which is what keeps the landing from being an unlocked ninety unit fall.
	Equal(Player.Movement_Locked,true,"the player is still held the moment they land")
	Equal(Stage.get_node("User Interface Layer/Died").visible,false,"the death screen never appears")

	var Results: CanvasItem = Stage.get_node("User Interface Layer/Results") as CanvasItem
	var Showed: bool = false
	for _Index: int in range(400):
		await get_tree().physics_frame
		if Results.visible:
			Showed = true
			break
	Check(Showed,"the results come up once the drop is finished")
	Equal(Stage.get("Current_Phase"),"Results","the stage ends in the results phase")
	await Step(1)
	Equal(Player.Movement_Locked,false,"the player is free again once the results are up")
	# Being freed at the bottom of a ninety unit shaft is the other half of this: the landing was safe only while the player was held,so what is left to check is a floor that is really there underneath them.
	await Step(180)
	Equal(Player.Health,100,"the player is still alive once they are free at the bottom")
	Equal(Player.is_on_floor(),true,"there is a floor to stand on at the bottom of the shaft")
	Check(Player.global_position.y < -50.0,"the player is still at the bottom of the shaft (" + str(snappedf(Player.global_position.y,0.1)) + ")")
	Check(!Player.velocity.y < -20.0,"the player is not sinking through it (" + str(snappedf(Player.velocity.y,0.1)) + ")")
	Equal(Stage.get_node("User Interface Layer/Died").visible,false,"the death screen still never appears")
	await Section_Win_Exit()


# The exit itself: clearing a stage hands the player to a z threshold,not the hole - and that threshold sat on the rim,so a player winning from the platform was set loose beside a ninety unit fall that a full health player did not survive.
func Section_Win_Exit() -> void:
	Section("bug 4: clearing a stage drops the player down the win shaft")
	Stage.call("Set_Phase","Stage_Active")
	Stage.set("Enemies_Alive",0)
	(Stage.get_node("User Interface Layer/Results") as CanvasItem).visible = false
	Player.Health = 100
	Player.velocity = Vector3.ZERO
	# The platform ends at z -73.5 and the clearing threshold sits at z -74,so where a player walking off the end of the arena stands when the stage calls it a win: 5.4 units from the shaft axis,out on the ring wall rather than over the hole.
	Player.global_position = Vector3(0.0,2.0,-74.6)
	await Step(2)
	Equal(Stage.get("Current_Phase"),"Win_Tunnel","walking off the end of the arena clears the stage")
	Equal(Player.Movement_Locked,true,"the player is held once the stage is cleared")

	var Landed: bool = false
	for _Index: int in range(600):
		await get_tree().physics_frame
		if Player.is_on_floor():
			Landed = true
			break
	if !Check(Landed,"the player lands"):
		return
	Equal(Player.Health,100,"landing after clearing the stage costs no health")

	var Results: CanvasItem = Stage.get_node("User Interface Layer/Results") as CanvasItem
	for _Index: int in range(400):
		await get_tree().physics_frame
		if Results.visible:
			break
	Equal(Stage.get("Current_Phase"),"Results","the stage ends in the results phase")
	await Step(1)
	# The rim of the shaft sits at y -0.165,so anything above it is the player standing on the ring wall - letting them walk off it here is an unlocked ninety unit fall,which is a hundred and five damage against a hundred health.
	Check(Player.global_position.y < -5.0,"the player is let go at the bottom of the shaft,not on its rim (" + str(snappedf(Player.global_position.y,0.1)) + ")")
	Equal(Player.Health,100,"the player is still alive when the results come up")
	Equal(Stage.get_node("User Interface Layer/Died").visible,false,"the death screen never appears")
