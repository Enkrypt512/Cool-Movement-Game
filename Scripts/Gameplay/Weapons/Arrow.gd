# ============================================================================
#  Arrow
# ----------------------------------------------------------------------------
# The arrow: a gravity bent projectile that sweeps each step with a ray, sticks into whatever it hits and hurts only players.
#
# Flight numbers: how fast it leaves the bow, what a hit on a player costs and how long the arrow lives before cleaning itself up.
#
#  Exported variables:
#   Speed - initial speed leaving the bow
#   Damage - base damage on impact
#   Lifetime - how long the arrow lives before self-removing
#   Knockback_Force - how much push it gives on hit
#   Cosmetic - when true, this is just a visual copy with no hit area
#
# Who fired this: an archer's arrow only ever finds players, a player's arrow finds enemies too, and nobody is ever hurt by their own shot.
# A player's landed arrow rides their current combo, so a long streak hits harder.
#
# The arrow travels through portals preserving its speed and direction, and a cosmetic arrow has no hit area and says nothing, because it is only ever a picture of the real one.
#
#  Modified by MovementAPI hooks: Projectile_Damage, Enemy_Damaged
# ============================================================================

extends Node3D
class_name Arrow

@onready var Collision_Detection: Area3D = $"Collision Detection"

# Flight numbers: how fast it leaves the bow,what a hit on a player costs and how long the arrow lives before cleaning itself up.
@export var Speed: float = 30.0
@export var Damage: int = 15
@export var Lifetime: float = 5.0
@export var Knockback_Force: float = 5.0

# A cosmetic arrow is the copy seen leaving the bow:it flies and nothing else,having no hit area and no damage,so the arrow fired from the head is the only one that counts.
@export var Cosmetic: bool = false

# Who fired this:an archer's arrow only ever finds players,a player's arrow finds enemies too,and nobody is ever hurt by their own shot.
var Shooter: Node3D = null

var Velocity: Vector3
var Gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
# Set once the arrow has embedded itself in something,which halts all further flight and hit detection.
var Stopped: bool = false
# Whoever spawns an arrow aims it just after it enters the tree,so the course it was fired along is taken on the first physics step rather than at load.
var Launched: bool = false

# Tells mods a projectile was fired and starts a one-shot lifetime that frees the arrow even when it is stuck somewhere,the flight itself being taken on the first physics step;a cosmetic arrow hooks nothing and says nothing,because it is only ever a picture of the real one.
func _ready() -> void:
	if Cosmetic:
		Collision_Detection.monitoring = false
		Collision_Detection.monitorable = false
	else:
		Collision_Detection.body_entered.connect(On_Body_Entered)
		# A first course is set here only so a mod listening to Projectile_Fired sees a moving arrow;the one that is flown is taken on the first physics step,once the spawner has aimed it.
		Velocity = -global_transform.basis.z.normalized() * Speed
		MovementAPI.Dispatch("Projectile_Fired",[self])
	await get_tree().create_timer(Lifetime).timeout
	queue_free()

# Each physics step is swept as a ray rather than moved blindly,so the arrow stops exactly at the surface it hit,sticks there with its area switched off and otherwise falls under gravity while turning to face its path.
func _physics_process(delta: float) -> void:
	if Stopped:
		return
	# The course is read here,once,after the spawner has aimed the arrow,or every arrow would fly wherever the scene happened to point it;the basis is normalised because the scene is scaled up and that scale would otherwise be multiplied into the speed.
	if !Launched:
		Launched = true
		Velocity = -global_transform.basis.z.normalized() * Speed
	Velocity.y -= Gravity * delta
	var Movement: Vector3 = Velocity * delta
	# The whole step is swept as a single ray to where the arrow would land,excluding itself,so a fast arrow cannot slip through a thin wall between frames.
	var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position,global_position + Movement,1)
	Query.exclude = [self]
	var Result: Dictionary = Space_State.intersect_ray(Query)
	if Result:
		var Body: Node3D = Result.get("collider") as Node3D
		if Body != null:
			var Target: Node = Body
			# Hit shapes live on child nodes,so the parents are climbed until a Player or Enemy actor turns up.
			while Target && !Target.is_in_group("Player") && !Target.is_in_group("Enemy") && Target.name != "Player":
				Target = Target.get_parent()
			# Nothing to climb to means the arrow struck scenery: pin it at the exact impact point and switch its area off,leaving a harmless prop behind until the lifetime runs out.
			if Target == null:
				global_position = Result.position
				Stopped = true
				Collision_Detection.monitoring = false
				Collision_Detection.monitorable = false
				return
	global_transform.origin += Movement
	# A crawling arrow has almost no direction to face along,so the turn is skipped rather than risk a degenerate look_at.
	if Velocity.length_squared() > 0.01:
		look_at(global_transform.origin + Velocity,Vector3.UP)

# Enemy bodies are ignored for an archer's shot so one archer never wounds the enemies,while a player's arrow finds enemies as well as players;the hit is recorded and the arrow removes itself.
func On_Body_Entered(Body: Node3D) -> void:
	if Cosmetic || Body == Shooter:
		return
	if Body.is_in_group("Enemy") && (Shooter == null || !Shooter.is_in_group("Player")):
		return
	var Hit_Target: Node = Body
	while Hit_Target && !Hit_Target.is_in_group("Player") && !Hit_Target.is_in_group("Enemy") && Hit_Target.name != "Player":
		Hit_Target = Hit_Target.get_parent()
	if Hit_Target == Shooter:
		return
	if Hit_Target && Hit_Target.is_in_group("Player"):
		var Final_Damage: int = MovementAPI.Modify_Int("Projectile_Damage",Damage,[self,Hit_Target])
		# Only a shot this machine owns is boosted by its combo,and only a shot fired by a player builds that combo: an archer's arrow breaks the combo of whoever it hits instead.
		if Shooter && Shooter.is_in_group("Player"):
			Final_Damage = GameManager.Scale_Player_Damage_By_Combo(Final_Damage,Shooter)
		MovementAPI.Dispatch("Projectile_Hit",[self,Hit_Target,global_position])
		Hit_Target.Take_Damage(Final_Damage,-global_transform.basis.z * Knockback_Force)
		if Shooter && Shooter.is_in_group("Player"):
			GameManager.Record_Shot()
		else:
			GameManager.Record_Hit()
		queue_free()
	# Enemies carry a plain Health property,so a player's arrow takes the modded amount straight off it and the enemy's own death watch handles the rest.
	elif Hit_Target && Hit_Target.is_in_group("Enemy") && Shooter && Shooter.is_in_group("Player") && "Health" in Hit_Target:
		var Enemy_Final_Damage: int = MovementAPI.Modify_Int("Projectile_Damage",Damage,[self,Hit_Target])
		Enemy_Final_Damage = GameManager.Scale_Player_Damage_By_Combo(Enemy_Final_Damage,Shooter)
		MovementAPI.Dispatch("Projectile_Hit",[self,Hit_Target,global_position])
		Hit_Target.Health -= Enemy_Final_Damage
		GameManager.Record_Shot()
		queue_free()
