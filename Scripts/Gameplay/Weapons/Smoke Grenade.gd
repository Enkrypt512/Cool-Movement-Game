# ============================================================================
#  Smoke Grenade
# ----------------------------------------------------------------------------
# The smoke grenade: a rigid body with a fuse that swaps itself for the smoke cloud at whatever spot it came to rest in.
#
# The fuse is a one shot timer rather than a wait in _ready, so the count keeps going while the shell is still bouncing.
# ============================================================================

extends RigidBody3D
class_name SmokeGrenade

@onready var Sound_Effect: AudioStreamPlayer3D = $"Sound Effect"

@export var Smoke_Scene: PackedScene = preload("res://Scenes/Gameplay/Effects/Smoke.tscn")
@export var Fuse_Time: float = 2.0

# Arms a one shot timer for the fuse rather than waiting inside _ready,so the fuse keeps counting while the grenade is still bouncing and this function returns immediately.
func _ready() -> void:
	var timer: Timer = Timer.new()
	timer.wait_time = Fuse_Time
	# One shot so a single timeout detonates the grenade instead of puffing again every Fuse_Time seconds.
	timer.one_shot = true
	timer.timeout.connect(Detonate)
	add_child(timer)
	timer.start()

# Swaps the grenade for its cloud at whatever spot it came to rest in:the pop plays from here and the shell frees itself so no dud grenade is left lying on the map.
func Detonate() -> void:
	Sound_Effect.pitch_scale = randf_range(0.9,1.1)
	Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
	if Smoke_Scene:
		var Smoke_Instance: Node3D = Smoke_Scene.instantiate()
		get_tree().current_scene.add_child(Smoke_Instance)
		Smoke_Instance.global_position = global_position
	queue_free()
