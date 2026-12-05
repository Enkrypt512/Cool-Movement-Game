# ============================================================================
#  Explosion
# ----------------------------------------------------------------------------
# The generic blast effect: a shockwave ring that grows, fades and shoves whatever it passes, with sparks that outlive the ring.
#
# Characters get a velocity nudge scaled by delta while rigid bodies get a real impulse, because the two bodies integrate what they receive very differently.
#
#  Grenades and every other explosive spawn this scene rather than the map.
# ============================================================================

extends Node3D
class_name Explosion

@onready var Shockwave: MeshInstance3D = $Shockwave
@onready var Sparks: GPUParticles3D = $Sparks
@onready var Push_Area: Area3D = $"Push Area"

@export var Maximum_Radius: float = 300.0
@export var Expansion_Speed: float = 10.0
@export var Push_Force: float = 50.0
@export var Emission_Energy_Multiplier: float = 5.0
@export var Upward_Push_Bias: float = 0.25
@export var CharacterBody_Push_Scale: float = 60.0
@export var RigidBody_Push_Scale: float = 30.0

var Current_Scale: float = 0.1
var Shockwave_Material: StandardMaterial3D
var Applied_Push_Force: float = 50.0

# Prepares the blast:the shockwave material is duplicated so this ring fades its own copy rather than the shared asset,the sparks are kicked off and the explosion is announced to the mod layer.
func _ready() -> void:
	if is_instance_valid(Sparks):
		Sparks.restart()
	if is_instance_valid(Shockwave) && Shockwave.get_active_material(0):
		Shockwave_Material = Shockwave.get_active_material(0).duplicate() as StandardMaterial3D
		Shockwave.set_surface_override_material(0,Shockwave_Material)
	Applied_Push_Force = MovementAPI.Modify_Float("Explosion_Force",Push_Force)
	MovementAPI.Dispatch("Explosion",[global_position,MovementAPI.Modify_Float("Explosion_Radius",Maximum_Radius)])

# Grows the ring and its push area together while fading the material as they widen,shoving whatever the ring passes;once full size is reached it stops,waits out the sparks and frees itself.
func _physics_process(delta: float) -> void:
	if Current_Scale < Maximum_Radius:
		Current_Scale = move_toward(Current_Scale,Maximum_Radius,Expansion_Speed * delta)
		Shockwave.scale = Vector3.ONE * Current_Scale
		if is_instance_valid(Push_Area):
			Push_Area.scale = Vector3.ONE * Current_Scale
		# Alpha and emission fall off linearly with progress,so the ring dims in step with how far it has travelled.
		var Progress: float = Current_Scale / maxf(Maximum_Radius,0.001)
		var Current_Alpha: float = 1.0 - Progress
		if Shockwave_Material:
			Shockwave_Material.albedo_color.a = Current_Alpha
			Shockwave_Material.emission_energy_multiplier = Current_Alpha * Emission_Energy_Multiplier
		if is_instance_valid(Push_Area):
			for Body: Node3D in Push_Area.get_overlapping_bodies():
				var Push_Direction: Vector3 = (Body.global_position - global_position).normalized()
				# A little lift on every push so a blast does not drive its targets down into the floor.
				Push_Direction.y += Upward_Push_Bias
				# Characters get a velocity nudge scaled by delta while rigid bodies get a real impulse:the two bodies integrate what they receive very differently.
				if Body is CharacterBody3D:
					Body.velocity += Push_Direction.normalized() * (Applied_Push_Force * delta * CharacterBody_Push_Scale)
				elif Body is RigidBody3D:
					Body.apply_central_impulse(Push_Direction.normalized() * (Applied_Push_Force * delta * RigidBody_Push_Scale))
	else:
		set_physics_process(false)
		if is_instance_valid(Push_Area):
			Push_Area.queue_free()
		if is_instance_valid(Sparks) && Sparks.emitting:
			# The particles outlive the ring,so the node waits one particle lifetime before removing them.
			await get_tree().create_timer(Sparks.lifetime).timeout
		queue_free()
