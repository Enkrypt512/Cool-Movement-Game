# ============================================================================
#  Bullet Decal
# ----------------------------------------------------------------------------
# The mark a bullet leaves on geometry: full opacity while the scene's Timer runs, then a one second fade and the sprite frees itself, so marks never pile up.
#
# One decal is spawned per impact from Bullet.gd, and it holds no state beyond the Timer node in its own scene.
# ============================================================================

extends Sprite3D
class_name BulletDecal

# The Timer node in the scene decides how long the decal stays fully visible before it starts fading.
@onready var Fade_Timer: Timer = $"Fade Timer"

# Starts listening for the scene's Timer,which is what gives the mark its moment at full opacity before the fade.
func _ready() -> void:
	Fade_Timer.timeout.connect(On_Timer_Timeout)

# Fades the sprite's alpha to zero over one second and then frees it,keeping the map clear of old bullet marks.
func On_Timer_Timeout() -> void:
	var tween: Tween = create_tween()
	tween.tween_property(self,"modulate:a",0.0,1.0)
	tween.tween_callback(queue_free)
