# ============================================================================
#  Button Click
# ----------------------------------------------------------------------------
# One shared click sound for the whole interface: a single polyphonic player plus a tree watcher that gives every Button the same hover and press noise.
#
# The player is built in _enter_tree with PROCESS_MODE_ALWAYS, so clicks are heard while the tree is paused in a menu, and the stream only starts on the first real click, so nothing plays at shutdown.
#
# The polyphonic playback is stopped and detached in _exit_tree because the audio server holds it until its own teardown, which races process exit and shows up as a leaked instance.
# ============================================================================

extends Node

@export var Button_Sound_Effect: AudioStream = preload("res://Assets/Sound Effects/Button Click.ogg")

var Player: AudioStreamPlayer
var Playback: AudioStreamPlaybackPolyphonic
# Builds a silent, always-on player in _enter_tree with PROCESS_MODE_ALWAYS so clicks are heard while the tree is paused in a menu;the stream only starts on the first real click,so nothing plays at shutdown.
func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Player = AudioStreamPlayer.new()
	Player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(Player)
	Player.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
	get_tree().node_added.connect(On_Node_Added)

# The polyphonic playback is held by the audio server until its own teardown,which races process exit and shows up as a leaked instance;stopping the player and detaching the stream drops the last reference here so the exit stays clean.
func _exit_tree() -> void:
	if Playback:
		Playback.stop()
		Playback = null
	if Player:
		Player.stop()
		Player.stream = null

# Every Button anywhere in the tree gets the hover and press sounds wired on once - the is_connected guards stop a re-added button from doubling them up.
func On_Node_Added(node: Node) -> void:
	if node is Button:
		if !node.mouse_entered.is_connected(Play_Sound_Effect):
			node.mouse_entered.connect(Play_Sound_Effect)
		if !node.pressed.is_connected(Play_Sound_Effect):
			node.pressed.connect(Play_Sound_Effect)

# Starts the shared polyphonic stream the first time a click is actually heard,so the player stays completely idle (and leak-free) until the interface is used.
func Start_Playback() -> void:
	var Stream: AudioStreamPolyphonic = AudioStreamPolyphonic.new()
	# 32 voices,so that many clicks can overlap without one cutting another off.
	Stream.polyphony = 32
	Player.stream = Stream
	Player.play()
	Playback = Player.get_stream_playback()

# Plays one click through the shared player with a small random pitch wobble so rapid hovering does not sound mechanical,and stays silent while the mouse is captured in gameplay or either volume is turned down.
func Play_Sound_Effect() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return
	if GameManager.Master_Volume <= 0 || GameManager.Sound_Effects_Volume <= 0:
		return
	if !Playback:
		Start_Playback()
	if Playback:
		# The volume is re-read from the settings on every click,so a change takes effect immediately without restarting the player.
		Player.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
		# The 0.9 to 1.1 pitch range is what gives each click its slight variation.
		Playback.play_stream(Button_Sound_Effect,0,0,randf_range(0.9,1.1))
