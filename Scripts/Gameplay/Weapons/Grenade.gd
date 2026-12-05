# ============================================================================
#  Grenade
# ----------------------------------------------------------------------------
# The thrown fragmentation grenade: a rigid body with a fuse that falls off in damage with distance and pushes everything it catches inside its blast.
#
# Weight above one makes a lobbed throw arc sooner and stops a rolling grenade bouncing around forever, and the blast spawns the shared Explosion scene.
# ============================================================================

extends RigidBody3D
class_name Grenade

@onready var Collision_Shape: CollisionShape3D = $"Collision Shape"
@onready var Blast_Area: Area3D = $"Blast Area"
@onready var Blast_Area_Collision_Shape: CollisionShape3D = $"Blast Area/Collision Shape"
@onready var Explosion: AudioStreamPlayer3D = $Explosion

@export_group("Grenade Parameters")
@export var Fuse_Time: float = 2.5
@export var Blast_Force: float = 20.0
@export var Maximum_Damage: float = 100.0
# How hard gravity pulls this grenade - above one so a lobbed throw arcs sooner and a rolling grenade does not bounce around forever.
@export var Weight: float = 1.4
@export var Explosion_VFX: PackedScene = preload("res://Scenes/Gameplay/Effects/Explosion.tscn")
@export var Damage_Number: Script = preload("res://Scripts/UI/Damage Number.gd")
@export var Linear_Damping: float = 0.1
@export var Angular_Damping: float = 0.5
# Floor on the distance falloff,so a target at the very edge of the blast still takes a slice of the damage instead of nothing.
@export var Minimum_Damage_Factor: float = 0.1
# Added to the vertical part of every push,so blasts lift their targets rather than driving them down into the floor.
@export var Upward_Blast_Bias: float = 0.3

# Applies the throw's feel - heavier gravity and its own drag - and schedules the explosion on a scene timer,so the grenade goes off on time whether or not it has come to rest.
func _ready() -> void:
	gravity_scale = Weight
	linear_damp = Linear_Damping
	angular_damp = Angular_Damping
	get_tree().create_timer(Fuse_Time).timeout.connect(Explode)

# Damages and shoves everything caught in the blast with linear falloff,spares team mates in team death match,then hides the shell,plays the boom,spawns the visual effect and frees itself once the sound has finished.
func Explode() -> void:
	# Five units is only a fallback for a collision shape that is missing or is not a sphere - normally the radius is read straight off the shape.
	var Blast_Radius: float = 5.0
	if Blast_Area_Collision_Shape && Blast_Area_Collision_Shape.shape is SphereShape3D:
		Blast_Radius = Blast_Area_Collision_Shape.shape.radius
	Blast_Radius = MovementAPI.Modify_Float("Explosion_Radius",Blast_Radius)
	var Applied_Blast_Force: float = MovementAPI.Modify_Float("Explosion_Force",Blast_Force)
	MovementAPI.Dispatch("Grenade_Exploded",[global_position,Blast_Radius])
	# Only the machine that owns this grenade applies damage,so a networked game counts every blast once instead of once per peer.
	var Can_Apply_Damage: bool = true
	if multiplayer.has_multiplayer_peer():
		Can_Apply_Damage = get_multiplayer_authority() == multiplayer.get_unique_id()
	if Can_Apply_Damage:
		var Thrower_Identifier: int = get_multiplayer_authority()
		var Bodies: Array = Blast_Area.get_overlapping_bodies()
		for Body: Node3D in Bodies:
			if Body == self:
				continue
			# Team mates are spared only in team death match,where there are team tables to look both players up in.
			if Body.is_in_group("Player") && Lobby.Game_Mode == "TDM":
				var Shooter_Team: String = Lobby.Player_Teams.get(Thrower_Identifier,"")
				var Victim_Team: String = Lobby.Player_Teams.get(int(Body.name),"")
				if !Shooter_Team.is_empty() && Shooter_Team == Victim_Team:
					continue
			# Damage falls away in a straight line from the centre of the blast and stops at Minimum_Damage_Factor.
			var Distance: float = global_position.distance_to(Body.global_position)
			var Damage_Factor: float = clampf(1.0 - (Distance / Blast_Radius),Minimum_Damage_Factor,1.0)
			var Damage_To_Apply: int = MovementAPI.Modify_Int("Explosion_Damage",int(Maximum_Damage * Damage_Factor),[Body])
			var Direction: Vector3 = (Body.global_position - global_position).normalized()
			Direction.y += Upward_Blast_Bias
			# Loose physics objects are shoved as well,so props and other grenades go flying from the same blast.
			if Body is RigidBody3D:
				Body.apply_central_impulse(Direction * Applied_Blast_Force * Damage_Factor)
			# Players take their damage through their own machine so every peer agrees on the new health;everything else takes it on this one.
			if Body.has_method("Take_Damage"):
				var Knockback_Impulse: Vector3 = Direction * (Applied_Blast_Force * Damage_Factor)
				if Body.is_in_group("Player") && multiplayer.has_multiplayer_peer():
					Body.Take_Damage.rpc(Damage_To_Apply,Knockback_Impulse)
				else:
					Body.Take_Damage(Damage_To_Apply,Knockback_Impulse)
				if multiplayer.has_multiplayer_peer():
					Lobby.Spawn_Damage_Number.rpc(Body.get_path(),Body.global_position + Vector3(0,2.0,0),Damage_To_Apply)
				else:
					Damage_Number.Spawn_At(get_tree(),Body,Body.global_position + Vector3(0,2.0,0),Damage_To_Apply)
	if Explosion && Explosion.stream:
		Explosion.pitch_scale = randf_range(0.9,1.1)
		Explosion.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
		Explosion.play()
	visible = false
	freeze = true
	# Deferred so the shapes are not switched off while the physics engine is still mid step.
	if Collision_Shape:
		Collision_Shape.set_deferred("disabled",true)
	if is_instance_valid(Blast_Area_Collision_Shape):
		Blast_Area_Collision_Shape.set_deferred("disabled",true)
	if Explosion_VFX:
		var Explosion_Instance: Node3D = Explosion_VFX.instantiate()
		get_tree().current_scene.add_child(Explosion_Instance)
		Explosion_Instance.global_position = global_position
		# The visual is handed the same radius the damage used,so what is seen and what is felt agree.
		if "Maximum_Radius" in Explosion_Instance:
			Explosion_Instance.Maximum_Radius = Blast_Radius
	if Explosion && Explosion.playing:
		# Held until the boom has finished so freeing the grenade does not cut the sound off.
		await Explosion.finished
	queue_free()
