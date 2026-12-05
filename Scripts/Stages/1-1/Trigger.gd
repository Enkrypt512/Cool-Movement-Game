# ============================================================================
#  Trigger
# ----------------------------------------------------------------------------
# The opening stage's tutorial prompts: walking into an area types a line into the shared label,waits for it to land and then clears it again.
#
# Each area in Triggers shows the line of Lines at the same index,and an area only ever fires once.
# ============================================================================

extends Node3D
class_name Trigger

@onready var First_Trigger: Area3D = $"First Trigger"
@onready var Text: Label = $"../Text"
# The trigger areas in order,so an area's position here picks which line of Lines it will show.
@onready var Triggers: Array[Area3D] = [First_Trigger]

# The lines to show,matched to Triggers by index: stepping into the first area plays the first line of text.
@export var Lines: Array[String] = ["Welcome To Cool Movement Game! This Tutorial Will Show You The Basics!,First Off\n You Can Use WASD (or arrow keys) To Move! And Space To Jump!\n And LMB To Shoot!"]

# Areas that have already fired,so pacing back through one does not replay the same line over the top of itself.
var Already_Triggered_Triggers: Array[Area3D] = []

# body_entered only hands over the body,so First_Trigger is bound in as well and the handler knows which area it is serving.
func _ready() -> void:
	First_Trigger.body_entered.connect(Callable(self,"Activate_Trigger").bind(First_Trigger))

# The first player through the area plays the matching line through the shared label,waits for it to finish typing plus a short pause,then untypes it - one shot per area.
func Activate_Trigger(Body: Node3D,Trigger: Area3D) -> void:
	if Body.is_in_group("Player") && !Already_Triggered_Triggers.has(Trigger):
		Already_Triggered_Triggers.append(Trigger)
		Text.Type(Localization.Translate(Lines[Triggers.find(Trigger)]),0.05)
		await Text.Typewriter_Finished
		# TODO: the 0.05 typing rate used above and this 2.0 second pause are hardcoded - export both so the tutorial's pacing can be tuned without editing code.
		await get_tree().create_timer(2.0).timeout
		# A scene change during the pause can have freed the label,so it is checked before being touched again.
		if is_instance_valid(Text):
			Text.Untype(0.05)
