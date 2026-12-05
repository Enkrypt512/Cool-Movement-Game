# ============================================================================
#  Hooks
# ----------------------------------------------------------------------------
# Every hook the game calls, shown on the Movement API screen so modders can see what is available without leaving the game.
#
# Modifier hooks are marked Modifies and take the current value as their last parameter, returning the replacement; notification hooks are overridden and act with no return.
# ============================================================================

extends RefCounted
class_name MovementHooks

# The group titles a hook is filed under,declared in the same order that All() returns the groups.
static var Groups: PackedStringArray = [
	"Loader and scenes",
	"Player state",
	"Player modifiers",
	"Weapons and projectiles",
	"Enemies",
	"Pickups and explosions",
	"Stages and runs",
	"Multiplayer",
]


# Returns every hook in one list,grouped as the screen shows them;TODO: this list and the hook stubs in MovementMod are kept in step by hand,so renaming a hook in one place without the other leaves mods calling a hook that never fires.
static func All() -> Array[Dictionary]:
	var Out: Array[Dictionary] = []
	Out.append_array(Loader())
	Out.append_array(Player_State())
	Out.append_array(Player_Modifiers())
	Out.append_array(Weapons())
	Out.append_array(Enemies())
	Out.append_array(Pickups())
	Out.append_array(Stages())
	Out.append_array(Multiplayer())
	return Out


# Loader and scene hooks,announced around start-up,scene changes and other mods loading or unloading.
static func Loader() -> Array[Dictionary]:
	return [
		Add("Game_Started","Loader and scenes","Every mod has finished loading."),
		Add("Scene_Loaded","Loader and scenes","A new scene became the current scene.",["Scene: Node"]),
		Add("Mod_Loaded","Loader and scenes","Another mod was loaded.",["Mod_Identifier: String"]),
		Add("Mod_Unloaded","Loader and scenes","Another mod was switched off.",["Mod_Identifier: String"]),
	]


# Player state hooks,each fired once the moment the named movement event happens.
static func Player_State() -> Array[Dictionary]:
	return [
		Add("Player_Spawned","Player state","A player entered the game.",["Player: Node3D"]),
		Add("Player_Despawned","Player state","A player left the game.",["Player: Node3D"]),
		Add("Player_Died","Player state","A player's health reached zero.",["Player: Node3D","Weapon: String"]),
		Add("Player_Jumped","Player state","A player jumped.",["Player: Node3D"]),
		Add("Player_Wall_Jumped","Player state","A player jumped off a wall.",["Player: Node3D"]),
		Add("Player_Dashed","Player state","A player dashed.",["Player: Node3D"]),
		Add("Player_Landed","Player state","A player touched the ground.",["Player: Node3D","Fall_Speed: float"]),
		Add("Player_Slammed","Player state","A player ground slammed.",["Player: Node3D","Radius: float"]),
		Add("Player_Slide_Started","Player state","A player started sliding.",["Player: Node3D"]),
		Add("Player_Grapple_Started","Player state","A player fired a grapple.",["Player: Node3D","Point: Vector3"]),
		Add("Player_Grapple_Stopped","Player state","A player released the grapple.",["Player: Node3D"]),
		Add("Player_Wall_Glide_Started","Player state","A player began wall gliding.",["Player: Node3D"]),
		Add("Player_Ledge_Grabbed","Player state","A player caught a ledge.",["Player: Node3D"]),
		Add("Player_Entered_Vehicle","Player state","A player got into a car.",["Player: Node3D","Vehicle: Node3D"]),
		Add("Player_Left_Vehicle","Player state","A player got out of a car.",["Player: Node3D","Vehicle: Node3D"]),
		Add("Player_Grenade_Thrown","Player state","A player threw a throwable.",["Player: Node3D","Type: String"]),
	]


# Player modifier hooks,each receiving the current number as its last argument and returning the replacement the player then moves with.
static func Player_Modifiers() -> Array[Dictionary]:
	return [
		Modify("Player_Damaged","Player modifiers","Change how much damage a player takes.",["Player: Node3D","Source: String"],"int"),
		Modify("Player_Maximum_Health","Player modifiers","Change the player's health ceiling.",[],"int"),
		Modify("Player_Fall_Damage","Player modifiers","Change fall damage.",["Player: Node3D"],"int"),
		Modify("Player_Walking_Speed","Player modifiers","Change walking speed.",[],"float"),
		Modify("Player_Sprinting_Speed","Player modifiers","Change sprinting speed.",[],"float"),
		Modify("Player_Crouching_Speed","Player modifiers","Change crouching speed.",[],"float"),
		Modify("Player_Jump_Velocity","Player modifiers","Change jump height.",[],"float"),
		Modify("Player_Wall_Jump_Velocity","Player modifiers","Change wall jump height.",[],"float"),
		Modify("Player_Dash_Speed","Player modifiers","Change dash speed.",[],"float"),
		Modify("Player_Grapple_Point","Player modifiers","Move the point a grapple attaches to.",["Player: Node3D"],"Vector3"),
		Modify("Player_Grenade_Charge","Player modifiers","Change grenade throw charge.",[],"float"),
	]


# Weapon and projectile hooks,covering firing,switching,damage and fire rate.
static func Weapons() -> Array[Dictionary]:
	return [
		Add("Weapon_Fired","Weapons and projectiles","A gun was fired.",["Player: Node3D","Gun_Name: String"]),
		Add("Weapon_Switched","Weapons and projectiles","A player changed weapon.",["Player: Node3D","Gun_Name: String"]),
		Modify("Weapon_Damage","Weapons and projectiles","Change a gun's damage.",["Gun_Name: String"],"int"),
		Modify("Weapon_Cooldown","Weapons and projectiles","Change a gun's fire rate.",["Gun_Name: String"],"float"),
		Add("Projectile_Fired","Weapons and projectiles","A bullet or arrow was created.",["Projectile: Node3D"]),
		Add("Projectile_Hit","Weapons and projectiles","A projectile hit something.",["Projectile: Node3D","Target: Node","Position: Vector3"]),
		Modify("Projectile_Damage","Weapons and projectiles","Change a projectile's damage on hit.",["Projectile: Node3D","Target: Node"],"int"),
		Add("Portal_Gun_Spawned","Weapons and projectiles","A portal gun pickup was created.",["Pickup: Node3D"]),
		Add("Portal_Gun_Collected","Weapons and projectiles","A player picked up a portal gun.",["Player: Node3D"]),
		Add("Portal_Gun_Equipped","Weapons and projectiles","A player's portal gun became ready.",["Player: Node3D"]),
		Add("Portal_Placed","Weapons and projectiles","A portal was placed on a surface.",["Player: Node3D","Colour: Color","Portal: Node3D"]),
	]


# Enemy hooks,covering spawning,death,health,speed and the damage dealt on both sides of a fight.
static func Enemies() -> Array[Dictionary]:
	return [
		Add("Enemy_Spawned","Enemies","An enemy was created.",["Enemy: Node3D"]),
		Add("Enemy_Died","Enemies","An enemy was killed.",["Enemy: Node3D"]),
		Modify("Enemy_Health","Enemies","Change an enemy's health.",["Enemy: Node3D"],"int"),
		Modify("Enemy_Speed","Enemies","Change how fast an enemy moves.",["Enemy: Node3D"],"float"),
		Modify("Enemy_Spawn_Interval","Enemies","Change how often enemies spawn.",[],"float"),
		Modify("Enemy_Attack","Enemies","Change the damage an enemy deals.",["Enemy: Node3D","Player: Node3D"],"int"),
		Modify("Enemy_Damaged","Enemies","Change how much damage an enemy takes.",["Enemy: Node3D"],"int"),
	]


# Health box and explosion hooks,covering spawns,collected healing and the radius,force and damage of a blast.
static func Pickups() -> Array[Dictionary]:
	return [
		Add("Health_Box_Spawned","Pickups and explosions","A health box was created.",["Box: Node3D"]),
		Modify("Health_Box_Collected","Pickups and explosions","Change the health a box restores.",["Player: Node3D"],"int"),
		Modify("Health_Box_Spawn_Interval","Pickups and explosions","Change how often health boxes appear.",[],"float"),
		Add("Explosion","Pickups and explosions","A blast went off.",["Position: Vector3","Radius: float"]),
		Add("Grenade_Exploded","Pickups and explosions","A grenade went off.",["Position: Vector3","Radius: float"]),
		Modify("Explosion_Radius","Pickups and explosions","Change blast radius.",[],"float"),
		Modify("Explosion_Force","Pickups and explosions","Change how hard a blast pushes.",[],"float"),
		Modify("Explosion_Damage","Pickups and explosions","Change blast damage per target.",["Target: Node"],"int"),
	]


# Stage and run hooks,covering loading,phases,finishing,failing and the clock and score around them.
static func Stages() -> Array[Dictionary]:
	return [
		Add("Stage_Loaded","Stages and runs","A stage scene was set up.",["Stage_Key: String"]),
		Add("Stage_Started","Stages and runs","A stage went active.",["Stage_Key: String"]),
		Add("Stage_Phase_Changed","Stages and runs","A stage changed phase,e.g. Win_Tunnel.",["Stage_Key: String","Phase: String"]),
		Add("Stage_Completed","Stages and runs","A stage was beaten.",["Stage_Key: String","Record: Dictionary"]),
		Add("Stage_Failed","Stages and runs","A stage ended in death.",["Stage_Key: String"]),
		Modify("Stage_Time_Scale","Stages and runs","Speed up or slow down the stage clock.",[],"float"),
		Add("Run_Started","Stages and runs","A new run began.",[]),
		Add("Run_Ended","Stages and runs","A run ended,with its statistics.",["Statistics: Dictionary"]),
		Modify("Score_Points","Stages and runs","Change the score awarded per kill.",[],"int"),
	]


# Multiplayer hooks,covering joins,chats,commands,teams,kills,flags,vehicles and the dedicated server.
static func Multiplayer() -> Array[Dictionary]:
	return [
		Add("Player_Joined","Multiplayer","A player connected.",["Identifier: int","Player_Name: String"]),
		Add("Player_Left","Multiplayer","A player disconnected.",["Identifier: int"]),
		Add("Chat_Message","Multiplayer","Somebody chatted.",["Sender: int","Name: String","Message: String"]),
		Add("Command","Multiplayer","A chat command was run.",["Sender: int","Command: String"]),
		Add("Game_Mode_Changed","Multiplayer","The game mode changed.",["Game_Mode: String"]),
		Add("Team_Changed","Multiplayer","A player's team changed.",["Identifier: int","Team: String"]),
		Add("Kill","Multiplayer","A player killed another player.",["Shooter: Node3D","Victim: Node3D","Weapon: String"]),
		Add("Flag_Captured","Multiplayer","A flag was picked up.",["Flag: Node3D","Player: Node3D"]),
		Add("Vehicle_Entered","Multiplayer","A player took control of a vehicle.",["Player: Node3D","Vehicle: Node3D"]),
		Add("Vehicle_Left","Multiplayer","A vehicle was handed back.",["Player: Node3D","Vehicle: Node3D"]),
		Add("Server_Started","Multiplayer","A dedicated server came up.",["Port: int"]),
	]


# Packages one notification hook:it is called for what it does and whatever it returns is ignored.
static func Add(Name: String,Group: String,Description: String,Parameters: Array = []) -> Dictionary:
	return {"Name": Name,"Group": Group,"Description": Description,"Parameters": Parameters,"Modifies": false}


# Packages one modifier hook:the current value's type is appended as a "Current" parameter and Modifies marks that a replacement has to be returned.
static func Modify(Name: String,Group: String,Description: String,Parameters: Array,Type: String) -> Dictionary:
	var Full: Array = Parameters.duplicate()
	Full.append("Current: " + Type)
	return {"Name": Name,"Group": Group,"Description": Description,"Parameters": Full,"Modifies": true}
