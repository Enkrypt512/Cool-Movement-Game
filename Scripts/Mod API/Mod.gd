# ============================================================================
#  Mod
# ----------------------------------------------------------------------------
# Movement API mod base class: every mod is a GDScript file that extends this class, the loader fills in the identity fields below and then calls On_Load.
#
# Writing a mod: create "user://mods/Your Mod/Mod.json" and "Mod.gd", write "extends MovementMod" at the top, then override On_Load and the hooks you care about. Type is "Code" with Script, or "Stage" with a Stage path.
#
# Notification hooks such as On_Player_Jumped are overridden and act with no return; modifier hooks such as On_Player_Damaged receive the current value as their LAST parameter and return the replacement, the unchanged value being a no-op.
#
# Notes: On_Process and On_Physics_Process are forwarded every frame by the loader, and a script error inside a hook does not crash the game, though Godot does cancel the rest of that dispatch, so validate inputs.
#
# Packed (.pck) mods get their files mounted at res:// and cannot be fully unloaded, so switching one off stops its code but leaves its assets behind.
# ============================================================================

extends Node
class_name MovementMod

# --- Identity (filled in by the loader,do not set these yourself) ---
var Mod_Identifier: String = ""
var Mod_Name: String = ""
var Mod_Version: String = "0.0.0"
var Mod_Author: String = ""
var Mod_Description: String = ""
var Mod_Path: String = ""
var Mod_Is_Packed: bool = false
var Mod_Load_Index: int = 0
var Metadata: Dictionary = {}

# --- Per-mod settings,persisted to "user://Movement API/Mod Settings.cfg" ---
var Settings: Dictionary = {}

# --- Set to true to stop the loader from calling the matching per-frame hook on this mod ---
var Wants_Process: bool = false
var Wants_Physics_Process: bool = false


# Called once,right after the mod is instantiated and added to the tree:override it to set the mod up.
func On_Load() -> void:
	# Called once,right after the mod is instantiated and added to the tree.
	pass


# Called before the mod is removed,when it is switched off or the game quits:override it to undo anything On_Load set up.
func On_Unload() -> void:
	# Called before the mod is removed,when it is switched off or the game quits;undo anything On_Load set up here.
	pass


# Hook for the frame,the loader only calling it when Wants_Process is true,so a mod that does not need per-frame work pays nothing.
func On_Process(_delta: float) -> void:
	# Called every frame while the mod is loaded. Requires Wants_Process = true.
	pass


# Hook for the physics frame,the loader only calling it when Wants_Physics_Process is true,which is the one movement mods usually want.
func On_Physics_Process(_delta: float) -> void:
	# Called every physics frame while loaded. Requires Wants_Physics_Process = true.
	pass


# Writes an ordinary line to the loader's log under this mod's Identifier.
func Log_Message(Message: String) -> void:
	MovementAPI.Write_Log(MovementAPI.Level.INFO,Mod_Identifier,Message)


# Writes a warning to the loader's log,for something worth noticing that is not an error.
func Log_Warning(Message: String) -> void:
	MovementAPI.Write_Log(MovementAPI.Level.WARNING,Mod_Identifier,Message)


# Reports a problem from your own code:after Report_Error_Limit reports,the loader switches the mod off so one broken mod cannot spam the log forever.
func Log_Error(Message: String) -> void:
	MovementAPI.Write_Log(MovementAPI.Level.ERROR,Mod_Identifier,Message)
	MovementAPI.Report_Mod_Error(Mod_Identifier,Message)


# Reads one of this mod's settings,falling back to Default_Value when the key is absent,so a missing key never has to be handled by the caller.
func Get_Setting(Key: String,Default_Value: Variant = null) -> Variant:
	if Settings.has(Key):
		return Settings[Key]
	return Default_Value


# Writes one setting and saves immediately,so a value the player changed survives a crash as well as a clean exit.
func Set_Setting(Key: String,Value: Variant) -> void:
	Settings[Key] = Value
	Save_Settings()


# Saves this mod's whole settings dictionary through the loader,which files it under the mod's own Identifier section.
func Save_Settings() -> void:
	MovementAPI.Save_Mod_Settings(Mod_Identifier,Settings)


# True when the named mod is loaded right now,the usual check before relying on an optional dependency.
func Mod_Is_Loaded(Mod_To_Check: String) -> bool:
	return MovementAPI.Is_Mod_Loaded(Mod_To_Check)


# Returns the MovementMod instance of another mod,or null if it is not loaded.
func Get_Mod(Mod_To_Check: String) -> MovementMod:
	return MovementAPI.Get_Mod_Instance(Mod_To_Check)


# Calls a method on another loaded mod,returning null when the mod is not loaded or does not have the method,so a missing optional dependency is never fatal.
func Call_Mod(Mod_To_Check: String,Method_Name: String,Arguments: Array = []) -> Variant:
	return MovementAPI.Call_Other_Mod(Mod_Identifier,Mod_To_Check,Method_Name,Arguments)


# A copy of the Identifiers of every loaded mod,so a mod can find its partners without walking the loader's own list.
func Get_Loaded_Mod_Identifiers() -> PackedStringArray:
	return MovementAPI.Get_Loaded_Mod_Identifiers()


# Hands back the GameManager autoload,so a mod does not have to reach for a global name itself.
func Game() -> Node:
	return GameManager


# The game's own version string,which is what a mod compares against to warn about running on too old a build.
func Get_Game_Version() -> String:
	return MovementAPI.Game_Version

# Lifecycle hooks,announced around start-up,scene changes and other mods loading or unloading.

# Hook fired once every mod has finished loading,which is the moment a mod can safely look for its partners.
func On_Game_Started() -> void:
	pass


# Hook fired when a new scene becomes the current scene,handed the scene as a Node.
func On_Scene_Loaded(_Scene: Node) -> void:
	pass


# Hook fired when another mod has loaded,handed that mod's Identifier.
func On_Mod_Loaded(_Loaded_Mod_Identifier: String) -> void:
	pass


# Hook fired when another mod has been switched off,handed that mod's Identifier.
func On_Mod_Unloaded(_Unloaded_Mod_Identifier: String) -> void:
	pass


# Player state hooks,each fired once the moment the named movement event happens.

# Hook fired when a player enters the game,handed the player node.
func On_Player_Spawned(_Player: Node3D) -> void:
	pass


# Hook fired when a player leaves the game,handed the player node.
func On_Player_Despawned(_Player: Node3D) -> void:
	pass


# Hook fired when a player's health reaches zero,handed the player and the weapon that did it.
func On_Player_Died(_Player: Node3D,_Weapon: String) -> void:
	pass


# Hook fired when a player jumps,handed the player node.
func On_Player_Jumped(_Player: Node3D) -> void:
	pass


# Hook fired when a player jumps off a wall,handed the player node.
func On_Player_Wall_Jumped(_Player: Node3D) -> void:
	pass


# Hook fired when a player dashes,handed the player node.
func On_Player_Dashed(_Player: Node3D) -> void:
	pass


# Hook fired when a player touches the ground,handed the player and the speed it landed at.
func On_Player_Landed(_Player: Node3D,_Fall_Speed: float) -> void:
	pass


# Hook fired when a player ground slams,handed the player and the slam radius.
func On_Player_Slammed(_Player: Node3D,_Radius: float) -> void:
	pass


# Hook fired when a player starts sliding,handed the player node.
func On_Player_Slide_Started(_Player: Node3D) -> void:
	pass


# Hook fired when a player fires a grapple,handed the player and the point it attached to.
func On_Player_Grapple_Started(_Player: Node3D,_Point: Vector3) -> void:
	pass


# Hook fired when a player releases the grapple,handed the player node.
func On_Player_Grapple_Stopped(_Player: Node3D) -> void:
	pass


# Hook fired when a player begins wall gliding,handed the player node.
func On_Player_Wall_Glide_Started(_Player: Node3D) -> void:
	pass


# Hook fired when a player catches a ledge,handed the player node.
func On_Player_Ledge_Grabbed(_Player: Node3D) -> void:
	pass


# Hook fired when a player gets into a car,handed the player and the vehicle.
func On_Player_Entered_Vehicle(_Player: Node3D,_Vehicle: Node3D) -> void:
	pass


# Hook fired when a player gets out of a car,handed the player and the vehicle.
func On_Player_Left_Vehicle(_Player: Node3D,_Vehicle: Node3D) -> void:
	pass


# Hook fired when a player throws a throwable,handed the player and the throwable type.
func On_Player_Grenade_Thrown(_Player: Node3D,_Throwable_Type: String) -> void:
	pass


# Player modifier hooks,each receiving the current number as its last argument and returning the replacement the player then moves with.

# Modifier hook over how much damage a player takes:receives the player,the source and the current damage,returns the replacement.
func On_Player_Damaged(_Player: Node3D,_Source: String,Current_Damage: int) -> int:
	return Current_Damage


# Modifier hook over the player's health ceiling:receives the current maximum and returns the replacement.
func On_Player_Maximum_Health(Current_Maximum: int) -> int:
	return Current_Maximum


# Modifier hook over fall damage:receives the player and the current damage,returns the replacement.
func On_Player_Fall_Damage(_Player: Node3D,Current_Damage: int) -> int:
	return Current_Damage


# Modifier hook over walking speed:receives the current speed and returns the replacement.
func On_Player_Walking_Speed(Current_Speed: float) -> float:
	return Current_Speed


# Modifier hook over sprinting speed:receives the current speed and returns the replacement.
func On_Player_Sprinting_Speed(Current_Speed: float) -> float:
	return Current_Speed


# Modifier hook over crouching speed:receives the current speed and returns the replacement.
func On_Player_Crouching_Speed(Current_Speed: float) -> float:
	return Current_Speed


# Modifier hook over jump height:receives the current velocity and returns the replacement.
func On_Player_Jump_Velocity(Current_Velocity: float) -> float:
	return Current_Velocity


# Modifier hook over wall jump height:receives the current velocity and returns the replacement.
func On_Player_Wall_Jump_Velocity(Current_Velocity: float) -> float:
	return Current_Velocity


# Modifier hook over dash speed:receives the current speed and returns the replacement.
func On_Player_Dash_Speed(Current_Speed: float) -> float:
	return Current_Speed


# Modifier hook over the point a grapple attaches to:receives the player and the current point,returns the replacement.
func On_Player_Grapple_Point(_Player: Node3D,Current_Point: Vector3) -> Vector3:
	return Current_Point


# Modifier hook over grenade throw charge:receives the current charge and returns the replacement.
func On_Player_Grenade_Charge(Current_Charge: float) -> float:
	return Current_Charge


# Weapon and projectile hooks,covering firing,switching,damage and fire rate.

# Hook fired when a gun is fired,handed the player and the gun's name.
func On_Weapon_Fired(_Player: Node3D,_Gun_Name: String) -> void:
	pass


# Hook fired when a player changes weapon,handed the player and the new gun's name.
func On_Weapon_Switched(_Player: Node3D,_Gun_Name: String) -> void:
	pass


# Modifier hook over a gun's damage:receives the gun's name and the current damage,returns the replacement.
func On_Weapon_Damage(_Gun_Name: String,Current_Damage: int) -> int:
	return Current_Damage


# Modifier hook over a gun's fire rate:receives the gun's name and the current cooldown,returns the replacement.
func On_Weapon_Cooldown(_Gun_Name: String,Current_Cooldown: float) -> float:
	return Current_Cooldown


# Hook fired when a bullet or arrow is created,handed the projectile node.
func On_Projectile_Fired(_Projectile: Node3D) -> void:
	pass


# Hook fired when a projectile hits something,handed the projectile,the target and where it struck.
func On_Projectile_Hit(_Projectile: Node3D,_Target: Node,_Position: Vector3) -> void:
	pass


# Modifier hook over a projectile's damage on hit:receives the projectile,the target and the current damage,returns the replacement.
func On_Projectile_Damage(_Projectile: Node3D,_Target: Node,Current_Damage: int) -> int:
	return Current_Damage


# Hook fired when a portal gun pickup is created in the world,handed the pickup node.
func On_Portal_Gun_Spawned(_Pickup: Node3D) -> void:
	pass


# Hook fired when a player picks up a portal gun,handed the player body.
func On_Portal_Gun_Collected(_Player: Node3D) -> void:
	pass


# Hook fired when the portal gun is ready in a player's hands,handed the player.
func On_Portal_Gun_Equipped(_Player: Node3D) -> void:
	pass


# Hook fired when a portal is placed on a surface,handed the player,the portal's colour and the portal node.
func On_Portal_Placed(_Player: Node3D,_Colour: Color,_Portal: Node3D) -> void:
	pass


# Enemy hooks,covering spawning,death,health,speed and the damage dealt on both sides of a fight.

# Hook fired when an enemy is created,handed the enemy node.
func On_Enemy_Spawned(_Enemy: Node3D) -> void:
	pass


# Hook fired when an enemy is killed,handed the enemy node.
func On_Enemy_Died(_Enemy: Node3D) -> void:
	pass


# Modifier hook over an enemy's health:receives the enemy and the current health,returns the replacement.
func On_Enemy_Health(_Enemy: Node3D,Current_Health: int) -> int:
	return Current_Health


# Modifier hook over how fast an enemy moves:receives the enemy and the current speed,returns the replacement.
func On_Enemy_Speed(_Enemy: Node3D,Current_Speed: float) -> float:
	return Current_Speed


# Modifier hook over how often enemies spawn:receives the current interval and returns the replacement.
func On_Enemy_Spawn_Interval(Current_Interval: float) -> float:
	return Current_Interval


# Modifier hook over the damage an enemy deals:receives the enemy,the player and the current damage,returns the replacement.
func On_Enemy_Attack(_Enemy: Node3D,_Player: Node3D,Current_Damage: int) -> int:
	return Current_Damage


# Modifier hook over how much damage an enemy takes:receives the enemy and the current damage,returns the replacement.
func On_Enemy_Damaged(_Enemy: Node3D,Current_Damage: int) -> int:
	return Current_Damage


# Health box and explosion hooks,covering spawns,collected healing and the radius,force and damage of a blast.

# Hook fired when a health box is created,handed the box node.
func On_Health_Box_Spawned(_Box: Node3D) -> void:
	pass


# Modifier hook over the health a box restores:receives the player and the current heal,returns the replacement.
func On_Health_Box_Collected(_Player: Node3D,Current_Heal: int) -> int:
	return Current_Heal


# Modifier hook over how often health boxes appear:receives the current interval and returns the replacement.
func On_Health_Box_Spawn_Interval(Current_Interval: float) -> float:
	return Current_Interval


# Hook fired when a blast goes off,handed where it happened and its radius.
func On_Explosion(_Position: Vector3,_Radius: float) -> void:
	pass


# Modifier hook over blast radius:receives the current radius and returns the replacement.
func On_Explosion_Radius(Current_Radius: float) -> float:
	return Current_Radius


# Modifier hook over how hard a blast pushes:receives the current force and returns the replacement.
func On_Explosion_Force(Current_Force: float) -> float:
	return Current_Force


# Modifier hook over blast damage per target:receives the target and the current damage,returns the replacement.
func On_Explosion_Damage(_Target: Node,Current_Damage: int) -> int:
	return Current_Damage


# Hook fired when a grenade goes off,handed where it happened and its radius.
func On_Grenade_Exploded(_Position: Vector3,_Radius: float) -> void:
	pass


# Stage and run hooks,covering loading,phases,finishing,failing and the clock and score around them.

# Hook fired when a stage scene is set up,handed the stage key.
func On_Stage_Loaded(_Stage_Key: String) -> void:
	pass


# Hook fired when a stage goes active,handed the stage key.
func On_Stage_Started(_Stage_Key: String) -> void:
	pass


# Hook fired when a stage changes phase,handed the stage key and the new phase.
func On_Stage_Phase_Changed(_Stage_Key: String,_Phase: String) -> void:
	pass


# Hook fired when a stage is beaten,handed the stage key and the record it earned.
func On_Stage_Completed(_Stage_Key: String,_Record: Dictionary) -> void:
	pass


# Hook fired when a stage ends in death,handed the stage key.
func On_Stage_Failed(_Stage_Key: String) -> void:
	pass


# Modifier hook over the stage clock:receives the current scale and returns the replacement,so a mod can speed the clock up or slow it down.
func On_Stage_Time_Scale(Current_Scale: float) -> float:
	return Current_Scale


# Hook fired when a new run begins,taking no arguments.
func On_Run_Started() -> void:
	pass


# Hook fired when a run ends,handed the run's statistics dictionary.
func On_Run_Ended(_Statistics: Dictionary) -> void:
	pass


# Modifier hook over the score awarded per kill:receives the current points and returns the replacement.
func On_Score_Points(Current_Points: int) -> int:
	return Current_Points


# Multiplayer hooks,covering joins,chats,commands,teams,kills,flags and vehicles.

# Hook fired when a player connects,handed their network Identifier and name.
func On_Player_Joined(_Identifier: int,_Player_Name: String) -> void:
	pass


# Hook fired when a player disconnects,handed their network Identifier.
func On_Player_Left(_Identifier: int) -> void:
	pass


# Hook fired when somebody chats,handed the sender's Identifier,their name and the message.
func On_Chat_Message(_Sender_Identifier: int,_Sender_Name: String,_Message: String) -> void:
	pass


# Hook fired when a chat command is run,handed the sender's Identifier and the command.
func On_Command(_Sender_Identifier: int,_Command: String) -> void:
	pass


# Hook fired when the game mode changes,handed the new game mode.
func On_Game_Mode_Changed(_Game_Mode: String) -> void:
	pass


# Hook fired when a player's team changes,handed their Identifier and the new team.
func On_Team_Changed(_Identifier: int,_Team: String) -> void:
	pass


# Hook fired when a player kills another player,handed the shooter,the victim and the weapon.
func On_Kill(_Shooter: Node3D,_Victim: Node3D,_Weapon: String) -> void:
	pass


# Hook fired when a flag is picked up,handed the flag and the player.
func On_Flag_Captured(_Flag: Node3D,_Player: Node3D) -> void:
	pass


# Hook fired when a player takes control of a vehicle,handed the player and the vehicle.
func On_Vehicle_Entered(_Player: Node3D,_Vehicle: Node3D) -> void:
	pass


# Hook fired when a vehicle is handed back,handed the player and the vehicle.
func On_Vehicle_Left(_Player: Node3D,_Vehicle: Node3D) -> void:
	pass


# Hook fired when a dedicated server comes up,handed the port it is listening on.
func On_Server_Started(_Port: int) -> void:
	pass
