# ============================================================================
#  Health Box
# ----------------------------------------------------------------------------
# A healing pickup: drops to the floor where it was spawned, restores a player's Health on touch unless they are already full and removes itself through the network when there is a peer, so every machine agrees.
#
# The heal is capped after it is applied, so a nearly full player cannot end up past the maximum Health a mod allows, and the pickup announces itself to the mod layer before anyone can walk over it.
# ============================================================================

extends Node3D
class_name HealthBox

@onready var Collision_Detection: Area3D = $"Collision Detection"
@onready var Gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

@export var Floor_Y_Position: float = 0.5
@export var Heal_Amount: int = 30

# The box falls from where it spawned until it rests at Floor_Y_Position,using twice the project's gravity - a tuned drop speed rather than a physical one,so a player waiting on the pickup is not kept waiting.
func _process(delta: float) -> void:
	if position.y > Floor_Y_Position:
		position.y -= Gravity * delta * 2
		if position.y < Floor_Y_Position:
			position.y = Floor_Y_Position

# Connects the pickup area and announces the box to mods the moment it exists,so a mod can change what collecting it does before anyone walks over it.
func _ready() -> void:
	Collision_Detection.body_entered.connect(Body_Entered)
	MovementAPI.Dispatch("Health_Box_Spawned",[self])

# A player touching the box is healed toward whatever mods set as the maximum,gets the heal flash,counts against the run's Health_Boxes_Used and the box is removed - by rpc when there is a peer so it disappears on every machine at once.
func Body_Entered(Body: Node3D) -> void:
	if !Body.is_in_group("Player"):
		return
	var Maximum_Health: int = MovementAPI.Modify_Int("Player_Maximum_Health",100)
	# A player who is already full leaves the box where it sits,so a pickup is never spent on a heal that would do nothing.
	if Body.Health >= Maximum_Health:
		return
	var Restored_Health: int = MovementAPI.Modify_Int("Health_Box_Collected",Heal_Amount,[Body])
	# The cap is applied after the heal,so a nearly full player cannot end up past the maximum Health mods allow.
	Body.Health = min(Maximum_Health,Body.Health + Restored_Health)
	if Body.has_method("Apply_Heal_Flash"):
		Body.Apply_Heal_Flash()
	GameManager.Health_Boxes_Used += 1
	if multiplayer.has_multiplayer_peer():
		Despawn.rpc()
	else:
		queue_free()

# The network removal entry point: any peer may call it and it runs locally too,but only the server frees the box,so one pickup removes it everywhere exactly once.
@rpc("any_peer","call_local","reliable")
func Despawn() -> void:
	if multiplayer.is_server() && multiplayer.has_multiplayer_peer():
		queue_free()
