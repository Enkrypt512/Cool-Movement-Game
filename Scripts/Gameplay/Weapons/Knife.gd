# ============================================================================
#  Knife
# ----------------------------------------------------------------------------
# The melee blade: its hit area only monitors for the swing window, so a holstered knife never reports a hit and a stab only lands on what the blade touched.
#
# Damage goes through the mod layer and the owner's combo before it is dealt, players are damaged over the network while enemies take it directly, and the number is spawned by the shared Damage Number script.
# ============================================================================

extends Node3D
class_name Knife

@onready var Body_Detection: Area3D = $"Body Detection"

@export var Knife_Damage: int = 20
@export var Knockback_Force: float = 5.0
@export var Swing_Detection_Duration: float = 0.2
@export var Damage_Number: Script = preload("res://Scripts/UI/Damage Number.gd")

# Wires up the hitbox and leaves it disarmed:the area only monitors for Swing_Detection_Duration while the blade is actually swinging,so a holstered knife never reports a hit.
func _ready() -> void:
	Body_Detection.body_entered.connect(On_Body_Entered)
	Body_Detection.monitoring = false

# Arms the swing hitbox for the swing window and disarms it again afterwards,which is what limits a stab to bodies the blade touches during the swing rather than everything standing nearby forever.
func Swing_Knife() -> void:
	if !visible:
		return
	MovementAPI.Dispatch("Projectile_Fired",[self])
	Body_Detection.monitoring = true
	await get_tree().create_timer(Swing_Detection_Duration).timeout
	Body_Detection.monitoring = false

# Lands the stab on whatever the swinging blade touched:the owner's own body is skipped,the numbers go through the mod layer,and player targets are damaged over the network while enemy targets take it directly.
func On_Body_Entered(Body: Node) -> void:
	if !visible:
		return
	# The swing area is wide enough to graze its own player,so a blade that clips the owner must not damage them.
	if Body.is_multiplayer_authority() && owner && Body.name == owner.name:
		return
	if Body.is_in_group("Player"):
		# Players are named after their peer Identifier,so the owner's name is where the attacker Identifier comes from.
		var Attacker_Identifier: int = 0
		if owner && owner is Node && owner.name.is_valid_int():
			Attacker_Identifier = int(owner.name)
		var Final_Damage: int = MovementAPI.Modify_Int("Projectile_Damage",Knife_Damage,[self,Body])
		Final_Damage = GameManager.Scale_Player_Damage_By_Combo(Final_Damage,owner)
		MovementAPI.Dispatch("Projectile_Hit",[self,Body,global_position])
		# Over the network the victim applies its own damage,so every peer settles on the same health;offline the method is called directly.
		if multiplayer.has_multiplayer_peer():
			Body.Take_Damage.rpc(Final_Damage,-global_transform.basis.z * Knockback_Force,Attacker_Identifier,"Knife")
		else:
			Body.Take_Damage(Final_Damage,-global_transform.basis.z * Knockback_Force)
		GameManager.Record_Shot()
		if multiplayer.has_multiplayer_peer():
			Lobby.Spawn_Damage_Number.rpc(Body.get_path(),Body.global_position + Vector3(0,2.0,0),Final_Damage)
		else:
			Damage_Number.Spawn_At(get_tree(),Body,Body.global_position + Vector3(0,2.0,0),Final_Damage)
	# Enemies are handled on this machine alone:they have no network health to keep in step and no attacker to credit.
	elif Body.is_in_group("Enemy") || Body.name == "Enemy":
		if Body.has_method("Take_Damage"):
			var Final_Damage: int = MovementAPI.Modify_Int("Projectile_Damage",Knife_Damage,[self,Body])
			Final_Damage = GameManager.Scale_Player_Damage_By_Combo(Final_Damage,owner)
			Body.Take_Damage(Final_Damage,-global_transform.basis.z * Knockback_Force)
			GameManager.Record_Shot()
			Damage_Number.Spawn_At(get_tree(),Body,Body.global_position + Vector3(0,2.0,0),Final_Damage)
