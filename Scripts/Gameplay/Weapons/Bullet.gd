# ============================================================================
#  Bullet
# ----------------------------------------------------------------------------
# A fired shot: flies straight along its own forward axis, decides what it hit on impact and hands out damage, decals or an explosion before removing itself.
#
#  Exported variables:
#   Speed - how fast the bullet flies
#   Lifetime - how long it lives before self-removing
#   Damage - base damage on impact
#   Knockback_Force - how much push it gives
#   Headshot_Y_Threshold / Legshot_Y_Threshold - height bands for the multipliers
#   Headshot_Damage_Multiplier / Legshot_Damage_Multiplier - damage scaling
#   Blaster_Explosion_Radius / Blaster_Explosion_Speed - blaster round explosion
#   Cosmetic - when true, this is just a visual copy with no hit area
#
# Gun_Type is the weapon's name as the shooter passed it in, which is what makes a blaster round detonate, and Shooter is the node that fired this, so the bullet never hurts its own hand.
#
# The bullet travels through portals preserving its speed and direction, and a cosmetic round has no hit area and says nothing, because it is only ever a picture of the real round.
#
# On_Bullet_Hit applies the headshot and legshot multipliers through mods and sends the damage over the network, and a round that counts rides the camera's aim line so it lands where the crosshair is.
# A hit by the player who fired it is scaled by their current combo, so a long streak hits harder.
#
# Modified by MovementAPI hooks: Weapon_Cooldown, Projectile_Damage, Enemy_Damaged
# ============================================================================

extends Node3D
class_name Bullet

@onready var Collision_Detection: Area3D = $"Collision Detection"

# Flight and impact settings: how fast and how long it flies,what a hit leaves behind,and the height bands and multipliers that turn a hit into a headshot or a legshot.
@export var Speed: float = 80.0
@export var Lifetime: float = 30.0
@export var Decal_Scene: PackedScene = preload("res://Scenes/Gameplay/Weapons/Bullet Decal.tscn")
@export var Explosion_VFX: PackedScene = preload("res://Scenes/Gameplay/Effects/Explosion.tscn")
@export var Damage_Number: Script = preload("res://Scripts/UI/Damage Number.gd")
@export var Damage: int = 10
@export var Knockback_Force: float = 5.0
@export var Headshot_Y_Threshold: float = 1.2
@export var Legshot_Y_Threshold: float = 0.5
@export var Headshot_Damage_Multiplier: float = 2.0
@export var Legshot_Damage_Multiplier: float = 0.5
@export var Blaster_Explosion_Radius: float = 15.0
@export var Blaster_Explosion_Speed: float = 75.0

# A cosmetic round is the copy seen leaving the muzzle:it flies and nothing else,having no hit area and no damage,so the round fired from the head is the only one that counts.
@export var Cosmetic: bool = false

# Gun_Type is the weapon's name as the shooter passed it in - it is what makes a blaster round detonate - and Shooter is the node that fired this,so the bullet never hurts its own hand.
var Gun_Type: String = ""
var Shooter: Node3D
var Time_Alive: float = 0.0

# Hooks the hit area and tells mods a projectile was fired the moment it exists,before anything can observe where it ends up;a cosmetic round hooks nothing and says nothing,because it is only ever a picture of the real one.
func _ready() -> void:
	if Cosmetic:
		if Collision_Detection:
			Collision_Detection.monitoring = false
			Collision_Detection.monitorable = false
		return
	if Collision_Detection:
		Collision_Detection.body_entered.connect(On_Bullet_Hit)
	MovementAPI.Dispatch("Projectile_Fired",[self])

# Straight-line flight along the bullet's own forward axis with a Lifetime budget,so a shot that hits nothing removes itself instead of piling up in the tree.
func _physics_process(delta: float) -> void:
	global_position += -global_transform.basis.z * Speed * delta
	Time_Alive += delta
	if Time_Alive >= Lifetime:
		queue_free()

# Everything on impact: skips the shooter,passes through allies,applies headshot and legshot multipliers through mods,sends damage over the network with a peer,spawns damage numbers or a decal,detonates blaster rounds and frees the bullet.
func On_Bullet_Hit(Body: Node) -> void:
	if Cosmetic || (Shooter && Body == Shooter):
		return
	if Body.is_in_group("Player"):
		# Friendly fire is off in a team match,so a teammate's body is passed through untouched and the bullet keeps flying rather than stopping on an ally.
		if Shooter && Lobby.Game_Mode == "TDM":
			var Shooter_Team: String = Lobby.Player_Teams.get(int(Shooter.name),"")
			var Victim_Team: String = Lobby.Player_Teams.get(int(Body.name),"")
			if !Shooter_Team.is_empty() && Shooter_Team == Victim_Team:
				return
		# Knockback always pushes along the bullet's own travel direction,away from whoever pulled the trigger.
		var Knockback: Vector3 = -global_transform.basis.z * Knockback_Force
		var Final_Damage: int = Damage
		# The impact height against the target's own origin picks the multiplier: at or above Headshot_Y_Threshold it becomes Headshot_Damage_Multiplier,at or below Legshot_Y_Threshold it becomes Legshot_Damage_Multiplier.
		var Relative_Y: float = global_position.y - Body.global_position.y
		if Relative_Y >= Headshot_Y_Threshold:
			Final_Damage = int(round(Damage * Headshot_Damage_Multiplier))
		elif Relative_Y <= Legshot_Y_Threshold:
			Final_Damage = int(round(Damage * Legshot_Damage_Multiplier))
		else:
			Final_Damage = Damage
		Final_Damage = MovementAPI.Modify_Int("Projectile_Damage",Final_Damage,[self,Body])
		Final_Damage = GameManager.Scale_Player_Damage_By_Combo(Final_Damage,Shooter)
		MovementAPI.Dispatch("Projectile_Hit",[self,Body,global_position])
		# With a peer the hit is an rpc so every machine agrees on the result,carrying the shooter's name based Identifier and gun type for attribution;single-player just calls Take_Damage directly.
		if multiplayer.has_multiplayer_peer():
			var Attacker_Identifier: int = 0
			if Shooter && Shooter is Node3D && Shooter.name.is_valid_int():
				Attacker_Identifier = int(Shooter.name)
			Body.Take_Damage.rpc(Final_Damage,Knockback,Attacker_Identifier,Gun_Type)
		else:
			Body.Take_Damage(Final_Damage,Knockback)
		GameManager.Record_Shot()
		# Damage numbers go out as an rpc too,so both machines show the same number floating at the same spot.
		if multiplayer.has_multiplayer_peer():
			Lobby.Spawn_Damage_Number.rpc(Body.get_path(),Body.global_position + Vector3(0,2.0,0),Final_Damage)
		else:
			Damage_Number.Spawn_At(get_tree(),Body,Body.global_position + Vector3(0,2.0,0),Final_Damage)
		# TODO: this player-hit branch writes 15.0 and 75.0 straight onto the explosion while the branch further down uses Blaster_Explosion_Radius and Blaster_Explosion_Speed - the exports are ignored whenever a player is the one hit.
		if Gun_Type == "Blaster":
			if Explosion_VFX:
				var Explosion_Instance: Node3D = Explosion_VFX.instantiate()
				get_tree().current_scene.add_child(Explosion_Instance)
				Explosion_Instance.global_position = global_position
				if "Maximum_Radius" in Explosion_Instance:
					Explosion_Instance.Maximum_Radius = 15.0
				if "Expansion_Speed" in Explosion_Instance:
					Explosion_Instance.Expansion_Speed = 75.0
		queue_free()
		return
	# Enemies carry a plain Health property rather than the player's rpc path,so every enemy type - walking,ramming or archer - is damaged directly here through the same one branch.
	if "Health" in Body:
		var Enemy_Final_Damage: int = Damage
		var Enemy_Relative_Y: float = global_position.y - Body.global_position.y
		if Enemy_Relative_Y >= Headshot_Y_Threshold:
			Enemy_Final_Damage = int(round(Damage * Headshot_Damage_Multiplier))
		elif Enemy_Relative_Y <= Legshot_Y_Threshold:
			Enemy_Final_Damage = int(round(Damage * Legshot_Damage_Multiplier))
		else:
			Enemy_Final_Damage = Damage
		Enemy_Final_Damage = MovementAPI.Modify_Int("Projectile_Damage",Enemy_Final_Damage,[self,Body])
		Enemy_Final_Damage = GameManager.Scale_Player_Damage_By_Combo(Enemy_Final_Damage,Shooter)
		MovementAPI.Dispatch("Projectile_Hit",[self,Body,global_position])
		Body.Health -= Enemy_Final_Damage
		GameManager.Record_Shot()
		Damage_Number.Spawn_At(get_tree(),Body,Body.global_position + Vector3(0,2.0,0),Enemy_Final_Damage)
	# World geometry gets a decal instead of damage: a short ray around the impact finds the exact surface,then the sprite is nudged along the normal by Offset_Distance so it never z-fights the wall it sits on.
	elif Decal_Scene && !Body.is_in_group("Enemy") && !Body.is_in_group("Player"):
		var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var Travel_Direction: Vector3 = -global_transform.basis.z
		var Ray_Start: Vector3 = global_position - Travel_Direction * 2.0
		var Ray_End: Vector3 = global_position + Travel_Direction * 2.0
		var Ray_Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Ray_Start,Ray_End)
		var Result: Dictionary = Space_State.intersect_ray(Ray_Query)
		if Result:
			var Decal_Instance: Node3D = Decal_Scene.instantiate()
			Body.add_child(Decal_Instance)
			var Offset_Distance: float = 0.005
			Decal_Instance.global_position = Result.position + (Result.normal * Offset_Distance)
			# look_at needs an up axis that is not parallel to its direction of travel,so a nearly flat surface - whose normal points up - gets Vector3.FORWARD instead.
			var Normal: Vector3 = Result.normal
			var Up_Vector: Vector3
			if abs(Normal.dot(Vector3.UP)) < 0.99:
				Up_Vector = Vector3.UP
			else:
				Up_Vector = Vector3.FORWARD
			Decal_Instance.look_at(Decal_Instance.global_position + Normal,Up_Vector)
	# Blaster rounds detonate against enemies and walls too - the player branch returned early,so everything else falls through to this block and uses this bullet's own explosion exports.
	if Gun_Type == "Blaster":
		if Explosion_VFX:
			var Explosion_Instance: Node3D = Explosion_VFX.instantiate()
			get_tree().current_scene.add_child(Explosion_Instance)
			Explosion_Instance.global_position = global_position
			if "Maximum_Radius" in Explosion_Instance:
				Explosion_Instance.Maximum_Radius = Blaster_Explosion_Radius
			if "Expansion_Speed" in Explosion_Instance:
				Explosion_Instance.Expansion_Speed = Blaster_Explosion_Speed
	queue_free()
