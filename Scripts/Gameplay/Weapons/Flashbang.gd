# ============================================================================
#  Flashbang
# ----------------------------------------------------------------------------
# The blind: waits out its fuse, plays the bang, then blinds every body in range that has a clear line of sight.
#
# Brightness falls off in a straight line with distance, and facing away from the bang halves the flash, so a player who turns gets a reprieve.
#
# Only the machine that owns the grenade runs the blast loop, so a networked game applies each flash exactly once instead of once per peer.
# ============================================================================

extends RigidBody3D
class_name Flashbang

@onready var Sound_Effect: AudioStreamPlayer3D = $"Sound Effect"
@onready var Blast_Radius: Area3D = $"Blast Radius"

@export var Fuse_Time: float = 1.5
@export var Maximum_Range: float = 70.0
@export var Behind_Flash_Reduction: float = 0.5

# Waits out the fuse,plays the bang and then blinds every body in range with a clear line of sight - distance thins the flash and facing away halves it - then frees itself once the sound has finished.
func _ready() -> void:
	await get_tree().create_timer(Fuse_Time).timeout
	if Sound_Effect:
		Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
		Sound_Effect.pitch_scale = randf_range(0.9,1.1)
		Sound_Effect.play()
	# Only the machine that owns this grenade runs the blast loop,so a networked game applies every flash exactly once instead of once per peer.
	var Can_Apply_Flash: bool = true
	if multiplayer.has_multiplayer_peer():
		Can_Apply_Flash = get_multiplayer_authority() == multiplayer.get_unique_id()
	if Can_Apply_Flash:
		for Body: Node3D in Blast_Radius.get_overlapping_bodies():
			if Body is CharacterBody3D || Body.has_method("Apply_Flash"):
				var Distance: float = global_position.distance_to(Body.global_position)
				if Distance > Maximum_Range:
					continue
				# Brightness falls away in a straight line with distance,so a body at the edge of Maximum_Range barely sees the flash.
				var Distance_Factor: float = clamp(1.0 - (Distance / Maximum_Range),0.0,1.0)
				# The ray has to reach the body itself,so anything solid standing between the bang and the player blocks the flash entirely.
				var Space_State: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
				var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position,Body.global_position)
				Query.exclude = [self]
				var Result: Dictionary = Space_State.intersect_ray(Query)
				if Result && Result.collider != Body:
					continue
				var Camera: Node3D = Body.get_node_or_null("Neck/Head/Eyes/Recoil/Camera")
				var Flash_Intensity: float = Distance_Factor
				if Camera:
					# Facing is the dot product of where the head looks against where the bang is:below zero the blast is behind the head,where the eyes catch less of it.
					var Player_Forward: Vector3 = -Camera.global_transform.basis.z
					var Direction_to_Flash: Vector3 = (global_position - Camera.global_position).normalized()
					var Dot_Product: float = Player_Forward.dot(Direction_to_Flash)
					if Dot_Product < 0:
						Flash_Intensity *= Behind_Flash_Reduction
				# The flash is delivered by the owning machine to every peer at once,so all of them agree on who was blinded.
				if Body.has_method("Apply_Flash"):
					if multiplayer.has_multiplayer_peer():
						Body.Apply_Flash.rpc(Flash_Intensity)
					else:
						Body.Apply_Flash(Flash_Intensity)
	if Sound_Effect:
		# Held until the bang has finished ringing so freeing the grenade does not cut the sound off mid report.
		await Sound_Effect.finished
	queue_free()
