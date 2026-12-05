# ============================================================================
#  Smoke
# ----------------------------------------------------------------------------
# A smoke cloud: a fog volume that swells in at zero density, holds for its lifetime and thins away again before freeing itself.
#
# The whole life of the cloud is one tween, so nothing here needs per frame code, and the smoke grenade spawns it at rest.
# ============================================================================

extends FogVolume
class_name Smoke

@export var Target_Size: Vector3 = Vector3(25.0,25.0,25.0)
@export var Expand_Duration: float = 2.0
@export var Lifetime: float = 15.0
@export var Fade_Duration: float = 10.0

# Hands the whole cloud over to one tween:it is sized immediately at zero density,swells in,holds for its lifetime and thins away again before freeing itself,so nothing here needs per frame code.
func _ready() -> void:
	if !material:
		material = FogMaterial.new()
	size = Target_Size
	# Density starts at nothing so the cloud thickens into view instead of appearing all at once.
	material.density = 0.0
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	# The swell eases out,so the cloud is fastest at the moment it pops and slows as it reaches full size.
	tween.tween_property(material,"density",3.0,Expand_Duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.set_parallel(false)
	# The hold:the cloud sits at full density for its whole lifetime before the fade begins.
	tween.tween_interval(Lifetime)
	tween.set_parallel(true)
	# The fade runs linearly so the last seconds of the cloud drain away evenly rather than all at the end.
	tween.tween_property(material,"density",0.0,Fade_Duration).set_trans(Tween.TRANS_LINEAR)
	tween.set_parallel(false)
	# Freed only once the density has reached zero,so an invisible fog volume is never left behind on the stage.
	tween.tween_callback(queue_free)
