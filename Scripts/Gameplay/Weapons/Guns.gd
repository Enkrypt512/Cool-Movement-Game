# ============================================================================
#  Guns
# ----------------------------------------------------------------------------
# The weapon rig on the player: every gun model, the swap between them, the aim down sights overlay, the animations and the recoil the camera feels.
#
# Models are held under the camera so the first person view lines up, while the third person copies are built by Body Weapons.gd from the same rig.
# ============================================================================

extends Node3D
class_name Guns

@onready var Precision: Node3D = $Precision
@onready var Glock: Node3D = $Glock
@onready var Minigun: Node3D = $Minigun
@onready var Blaster: Node3D = $Blaster
@onready var Knife: Node3D = $Knife
@onready var Bow: Node3D = $Bow
@onready var Player: CharacterBody3D = $"../../../../../.."
@onready var Gun_Animations: AnimationPlayer = $"Gun Animations"
@onready var Recoil: Node3D = $"../.."
@onready var Camera: Camera3D = $".."
@onready var Aim_Down_Sights: CanvasLayer = $"../../../../../../Aim Down Sights"
@onready var Shoot_Sound_Effect: AudioStreamPlayer3D = $"../../../../../../Sound Effects/Shoot"
@onready var Change_Gun_Sound_Effect: AudioStreamPlayer3D = $"../../../../../../Sound Effects/Change Gun"
@onready var Stab_Sound_Effect: AudioStreamPlayer3D = $"../../../../../../Sound Effects/Stab"
@onready var Change_To_Knife_Sound_Effect: AudioStreamPlayer3D = $"../../../../../../Sound Effects/Change To Knife"
@onready var Gun_List: Array[Node3D] = [
	Precision,
	Glock,
	Minigun,
	Blaster,
	Bow,
	Knife
]

@export var Bullet: PackedScene = preload("res://Scenes/Gameplay/Weapons/Bullet.tscn")
@export var Arrow_Scene: PackedScene = preload("res://Scenes/Gameplay/Weapons/Arrow.tscn")
# How far the aim ray reaches when looking for the point under the crosshair;well past anything the player can see,so a shot at the sky still has somewhere to point.
@export var Aim_Range: float = 500.0
# How far in front of the head the round that counts starts:clear of the player's own collision,still close enough to read as leaving the player.
@export var Shot_Muzzle_Clearance: float = 1.0
# How long the muzzle copy is drawn for:long enough to read as the shot leaving the gun,short enough that it cannot pass for a second round in flight.
@export var Cosmetic_Projectile_Lifetime: float = 0.25
@export var Lerp_Speed: int = 10
@export var Aim_Down_Sights_Field_Of_View_Multiplier: float = 0.4
@export var Aim_Down_Sights_Sensitivity_Divisor: float = 6.0
@export var Shoot_Sound: AudioStream = preload("res://Assets/Sound Effects/Shoot.wav")

# Seconds between shots for each gun by name;the table is exported so the balance can be tuned in the inspector without touching code.
@export var Gun_Cooldowns: Dictionary = {
	"Precision": 0.3,
	"Glock": 0.25,
	"Minigun": 0.05,
	"Blaster": 3.0,
	"Bow": 1.0,
	"Knife": 0.4
}

# Base damage per gun before the Weapon_Damage hook has had its say.
@export var Gun_Damages: Dictionary = {
	"Precision": 50,
	"Glock": 20,
	"Minigun": 10,
	"Blaster": 70,
	"Bow": 50,
	"Knife": 20
}

# Camera kick per shot as (Pitch,Yaw,Roll) in degrees,fed to Recoil.Add_Recoil - the knife has no entry because it never fires.
@export var Gun_Recoils: Dictionary = {
	"Precision": Vector3(12.0,0.5,0.5),
	"Glock": Vector3(3.5,1.5,1.0),
	"Minigun": Vector3(5.0,3.0,2.0),
	"Blaster": Vector3(80.0,0.2,3.0),
	"Bow": Vector3(6.0,0.5,0.5)
}

# Per gun (Snap,Return) rates for that kick:how fast the camera snaps onto the recoil and how fast it settles back afterwards.
@export var Gun_Recoil_Speeds: Dictionary = {
	"Precision": Vector2(20.0,3.0),
	"Glock":     Vector2(18.0,4.0),
	"Minigun":   Vector2(20.0,2.0),
	"Blaster":   Vector2(12.0,2.5),
	"Bow":       Vector2(14.0,5.0)
}

var Shoot_Playback: AudioStreamPlaybackPolyphonic
var Previous_Mouse_Sensitivity: float
var Is_Aiming: bool = false
var Base_Mouse_Sensitivity: float = 1.0
var Current_Gun: int = 0
var Last_Shot_Time: float = 0.0
# TODO: Accumulated per shot and decayed in _process but never read anywhere - either grow recoil or heat from it while the trigger is held,or drop the accumulator.
var Continuous_Fire_Time: float = 0.0

# Starts the polyphonic shoot player once at load,so each shot can later be layered onto it as its own stream instead of restarting the node.
func _ready() -> void:
	Shoot_Sound_Effect.play()
	Shoot_Playback = Shoot_Sound_Effect.get_stream_playback()

# Decays the burst accumulator while the trigger is up,so it only ever describes the burst that is being fired right now.
func _process(delta: float) -> void:
	if !Input.is_action_pressed("Shoot"):
		Continuous_Fire_Time = move_toward(Continuous_Fire_Time,0.0,delta * 4.0)

# The world point sitting under the crosshair:cast down the centre of the camera and fall back to a point far along the view when nothing is in the way,so every shot has one exact spot to turn towards.
func Get_Aim_Point() -> Vector3:
	var Ray_Direction: Vector3 = -Camera.global_transform.basis.z
	var Ray_Start: Vector3 = Camera.global_position
	var Query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Ray_Start,Ray_Start + Ray_Direction * Aim_Range)
	Query.exclude = [Player.get_rid()]
	Query.collide_with_areas = false
	var Hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(Query)
	if Hit:
		return Hit.get("position")
	return Ray_Start + Ray_Direction * Aim_Range


# Where the round that counts starts:on the camera's own aim line,far enough in front of the head that the player's own collision is not in the way.
func Get_Shot_Origin() -> Vector3:
	return Camera.global_position - Camera.global_transform.basis.z * Shot_Muzzle_Clearance


# Fires one projectile scene twice over:a real round that does all of the damage and is never drawn,because from the head it would only ever fill the screen,and the muzzle copy the player actually watches leave the gun,which cannot hurt anything.
func Spawn_Projectile(Scene: PackedScene,Gun_Name: String,Origin: Vector3,Direction: Vector3,Up: Vector3,Cosmetic: bool) -> void:
	var Projectile: Node3D = Scene.instantiate()
	# Everything the projectile reads as it enters the tree is set first,because _ready runs on add_child and a cosmetic round that found out late would already have a hit area.
	Projectile.Cosmetic = Cosmetic
	# Only the muzzle copy is drawn:the round fired from the head would sit right in front of the camera and fill the screen.
	Projectile.visible = Cosmetic
	Projectile.Damage = MovementAPI.Modify_Int("Weapon_Damage",Gun_Damages.get(Gun_Name,10),[Gun_Name])
	Projectile.Shooter = Player
	# The muzzle copy is over in a fraction of a second,so it reads as the shot leaving the gun without flying on through the level as a second round.
	if Cosmetic:
		Projectile.Lifetime = Cosmetic_Projectile_Lifetime
	elif "Gun_Type" in Projectile:
		Projectile.Gun_Type = Gun_Name
	# Rounds live out in the world rather than on the player,so they keep their own course while the player moves;with no current scene - only ever the case outside normal play - the tree root stands in.
	var World: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	World.add_child(Projectile)
	Projectile.global_position = Origin
	Projectile.look_at(Origin + Direction,Up)


# Weapon switching:the chat being open,a remote player and an uncaptured mouse all mean hands off the guns.
func _input(Event: InputEvent) -> void:
	if Lobby.Chat_Open || !is_multiplayer_authority() || Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if Event.is_action_pressed("Change Gun"):
		# Shift steps back through the guns,the plain key steps forward,and both wrap,so the knife at the end of the list loops round to the first gun.
		var Step: int = -1 if Event is InputEventKey && Event.shift_pressed else 1
		Current_Gun = posmod(Current_Gun + Step,Gun_List.size())
		for Gun: Node3D in Gun_List:
			Gun.visible = false
		Gun_List[Current_Gun].visible = true
		Continuous_Fire_Time = 0.0
		MovementAPI.Dispatch("Weapon_Switched",[Player,str(Gun_List[Current_Gun].name)])
		# The knife has its own sound for being drawn,so the swap reads as getting closer rather than another gun coming out.
		if Gun_List[Current_Gun].name != "Knife":
			Change_Gun_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
			Change_Gun_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
			Change_Gun_Sound_Effect.play()
		else:
			Change_To_Knife_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
			Change_To_Knife_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
			Change_To_Knife_Sound_Effect.play()

# Fires the held weapon whenever its cooldown allows and runs the aim down sights zoom - all gated on the chat being closed,this peer owning the player and no grenade being held,so exactly one machine ever spawns a bullet.
func _physics_process(delta: float) -> void:
	if Lobby.Chat_Open || !Player.is_multiplayer_authority() || ("Grenade_Held" in Player && Player.Grenade_Held) || ("Threw_Grenade" in Player && Player.Threw_Grenade):
		return
	var Current_Gun_Name: String = Gun_List[Current_Gun].name
	# Shooting - the trigger must be held,the mouse must be captured and movement must not be locked,so a menu or cutscene stops the gun mid burst.
	if Input.is_action_pressed("Shoot") && Input.mouse_mode == Input.MOUSE_MODE_CAPTURED && !Player.Movement_Locked:
		# The portal gun uses the normal shoot button for the blue portal,skipping all of the bullet/recoil logic.
		if Current_Gun_Name == "Portal Gun":
			var Portal_Gun: Node = Gun_List[Current_Gun]
			if Portal_Gun.has_method("Fire_Blue"):
				Portal_Gun.Fire_Blue()
		else:
			# Cooldown comes from the per gun table (0.1 only covers a gun missing from it) and mods can rewrite it through the Weapon_Cooldown hook.
			var Shoot_Cooldown: float = MovementAPI.Modify_Float("Weapon_Cooldown",Gun_Cooldowns.get(Current_Gun_Name,0.1),[Current_Gun_Name])
			var Current_Time: float = Time.get_ticks_msec() / 1000.0
			if Current_Time - Last_Shot_Time >= Shoot_Cooldown:
				Last_Shot_Time = Current_Time
				Continuous_Fire_Time += Shoot_Cooldown
				if Current_Gun_Name != "Knife":
					var Active_Gun: Node3D = Gun_List[Current_Gun]
					# The camera's own forward is the line the crosshair sits on,so the round that counts rides it and lands exactly where the player is aiming instead of sliding in from the gun's offset muzzle.
					var Shot_Direction: Vector3 = -Camera.global_transform.basis.z
					var Shot_Up: Vector3 = Vector3.UP
					if absf(Shot_Direction.dot(Vector3.UP)) > 0.99:
						Shot_Up = Vector3.FORWARD
					var Projectile_Scene: PackedScene = Arrow_Scene if Current_Gun_Name == "Bow" else Bullet
					Spawn_Projectile(Projectile_Scene,Current_Gun_Name,Get_Shot_Origin(),Shot_Direction,Shot_Up,false)
					# The copy the player sees leaves the gun itself,aimed at whatever the crosshair is on,so the shot still reads as coming from the weapon.
					var Muzzle_Direction: Vector3 = Get_Aim_Point() - Active_Gun.global_position
					if Muzzle_Direction.length_squared() > 0.0001:
						Spawn_Projectile(Projectile_Scene,Current_Gun_Name,Active_Gun.global_position,Muzzle_Direction.normalized(),Shot_Up,true)
					Shoot_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
					# Each shot is its own stream on the polyphonic player with its pitch nudged,so rapid fire does not sound like one sample on a loop.
					if Shoot_Playback:
						Shoot_Playback.play_stream(Shoot_Sound,0.0,0.0,randf_range(0.9,1.1))
					var Current_Recoil: Vector3 = Gun_Recoils.get(Current_Gun_Name,Vector3(2.0,1.0,0.5))
					var Current_Speeds: Vector2 = Gun_Recoil_Speeds.get(Current_Gun_Name,Vector2(15.0,8.0))
					# Screen shake off takes the camera recoil away completely rather than softening it.
					if !GameManager.No_Shake:
						Recoil.Add_Recoil(Current_Recoil,Current_Speeds.x,Current_Speeds.y)
				# The view model kick plays for every weapon including the knife - it is the gun moving,not the camera.
				Gun_Animations.play(str(Current_Gun_Name) + " Recoil")
				MovementAPI.Dispatch("Weapon_Fired",[Player,Current_Gun_Name])
				if Current_Gun_Name == "Knife":
					Knife.Swing_Knife()
					Stab_Sound_Effect.pitch_scale = randf_range(0.9,1.1)
					Stab_Sound_Effect.volume_db = GameManager.Get_Sound_Effects_Volume_Decibels()
					Stab_Sound_Effect.play()
	# Aim Down Sights - for the portal gun this fires the orange portal;otherwise it does the normal zoom. The knife has no sights,so it is excluded from the zoom entirely rather than zooming with nothing to aim along.
	if Input.is_action_pressed("Aim Down Sights") && Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Current_Gun_Name == "Portal Gun":
			var Portal_Gun_Ads: Node = Gun_List[Current_Gun]
			if Portal_Gun_Ads.has_method("Fire_Orange"):
				Portal_Gun_Ads.Fire_Orange()
		elif Current_Gun_Name != "Knife":
			Camera.fov = lerp(Camera.fov,GameManager.Field_Of_View * Aim_Down_Sights_Field_Of_View_Multiplier,delta * Lerp_Speed)
			Aim_Down_Sights.visible = true
			# The unaimed sensitivity is stored the first time the sights come up,so holding the aim cannot keep dividing an already divided value.
			if !Is_Aiming:
				Is_Aiming = true
				Base_Mouse_Sensitivity = GameManager.Mouse_Sensitivity
			GameManager.Mouse_Sensitivity = Base_Mouse_Sensitivity / Aim_Down_Sights_Sensitivity_Divisor
			return
		else:
			Camera.fov = lerp(Camera.fov,GameManager.Field_Of_View,delta * Lerp_Speed)
			Aim_Down_Sights.visible = false
			if Is_Aiming:
				Is_Aiming = false
				GameManager.Mouse_Sensitivity = Base_Mouse_Sensitivity
			return
	else:
		Camera.fov = lerp(Camera.fov,GameManager.Field_Of_View,delta * Lerp_Speed)
		Aim_Down_Sights.visible = false
		if Is_Aiming:
			Is_Aiming = false
			GameManager.Mouse_Sensitivity = Base_Mouse_Sensitivity
