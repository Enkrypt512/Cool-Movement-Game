# Movement API

The game's mod API, and the loader that runs it. Mods are plain GDScript that override hook methods on a base class, so the editor autocompletes the whole hook list and the game tells you when a hook is renamed.

The loader is the autoload `MovementAPI`. It installs the mods, checks their dependencies, hands out settings, keeps the log, and calls them in the right order. It ships with two mods of its own, the **Tweaker** and the **Cool Movement TAS Loader**.

Mods are managed from the main menu: **Mods** → the screen has one row per mod with a switch, the mod's dependencies, why it failed if it did, and buttons to rescan, reload everything, open the mods folder and restore the bundled mods. There is also a **Log** tab and a **Hooks** tab listing all 73 hooks without leaving the game.

## Tweaker

The game ships with two tools, and **Tweaker** is the first of them, written to `user://mods/Tweaker/` the first time it starts. It is a panel, opened with **F7** or from the Mods screen, that lists every `@export` variable on every node in the current scene and lets you change it while the game runs. Changes are saved and are put back in place every time that scene loads, so you can leave the game in a state you like and it stays there. **Reset** puts a value, a node, or the whole scene back.

It is meant for playing with the game rather than for shipping a mod, which is why it sits at the top of the list and is always on. Its files are yours to read: it is an ordinary source mod with no special access, and the **Restore Bundled Mods** button rewrites it after you have edited it.

What it can and cannot reach:

|                                                               |                                                                                                                                          |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| Every `@export` in the loaded scene that has an editor for it | Yes, including ones added by another mod                                                                                                 |
| A variable a script reads in its own `_ready`                 | Only after **Reload Scene**, which is why that button is there                                                                           |
| Autoloads                                                     | No. They are not in the current scene                                                                                                    |
| `Resources`, `Arrays`, `Dictionaries`                         | Not listed. There is no honest way to edit them from a panel, so they are left out rather than shown as something that cannot be changed |
| Multiplayer                                                   | Per peer. Each player has their own Tweaker                                                                                              |

Floats are written to the settings file as text and read back as far as 14 digits of precision. Leave a number in the panel alone if it matters to the last digit.

## Cool Movement TAS Loader

The second tool the game ships, written to `user://mods/Cool Movement TAS Loader/`. **F6** opens one panel that both plays TAS files and keeps nine state slots; it pauses the game while it is up, and Escape or **F6** closes it.

Files are read from the mod's own folder, `user://Cool Movement TAS Loader/`, where it writes an `Example.cmt` the first time it finds none, and every `.cmt` file in that folder is listed with a Play button. A file is one instruction per line, and everything after a `#` is a comment:

| Line            | What it does                                                                                     |
| --------------- | ------------------------------------------------------------------------------------------------ |
| `load 1-1`      | Load a campaign stage by its key, a custom stage by the name in its manifest, or `Sandbox` for the arena |
| `Forward 60`    | Run 60 frames with the game unpaused                                                             |
| `Stop 30`       | Leave the game paused for 30 frames                                                              |
| `Mouse 960 540` | Move the pointer to that screen pixel                                                            |
| `Jump 1`        | Hold an input for that many frames, named by action or by key (`Space 1`, `W 1`, `LMB 1`)         |

A movement is a named list of steps, written once and used by name anywhere below the declaration:

```gdscript
Slide_Jump = Sprint 1,Crouch 1,Jump 1
```

While a file plays, the panel closes and the tree is paused between instructions, so only Forward and a held input run frames and every step lands on an exact physics frame. The game is left stopped on the final frame with the panel back up, and **F6** during playback stops it.

A state slot is a snapshot of the whole scene on one frame: every node's place and rotation, every body's speed and script values, the player's view and movement state, the enemies, grenades in flight (rebuilt with the fuse they had left), visibility, the run counters, the stage clock and the random seed. Loading reads the scene fresh, puts all of it back, and takes out anything the fresh scene spawned that the slot did not have, so the node tree itself matches. Because the engine's random generator state cannot be read from GDScript, the saved seed is reapplied on load: the same slot always replays the same recoil and spin for a retry. **Save States To Disk** chooses between `user://Cool Movement TAS Loader/States/State <n>.cms`, one plain JSON file per slot, and slots kept in memory for the session; switching it on writes out whatever was only in memory.

## Where mods live

| Location                 | What it is                                                                  |
| ------------------------ | --------------------------------------------------------------------------- |
| `user://mods/<Name>/`    | A source mod: a folder with `Mod.json` and either `Mod.gd` or a stage scene |
| `user://mods/<Name>.pck` | A packed mod: a resource pack holding the same files                        |
| `user://mods/<Name>.zip` | A zip, treated the same way as a `.pck`                                     |

On Linux that is `~/.local/share/godot/app_userdata/Cool Movement Game/mods/` And on Windows its `C:\Users\[Your Username]\AppData\Roaming\Godot\app_userdata\Cool Movement Game`.The **Open Folder** button in the Mods screen takes you there.

Source mods load straight from `user://`, so switching one off and on again reloads it from source.

> [!WARNING]
> A packed mod is mounted into `res://`, and Godot has no way to unmount a pack, so it stays mounted for the rest of the session even after you switch it off. Prefer source mods while you are writing one.

## Mod.json

```json
{
	"Name": "My Mod",
	"ID": "you.my_mod",
	"Version": "1.0.0",
	"Author": "You",
	"Description": "What it does.",
	"Script": "Mod.gd",
	"Dependencies": ["some.author.library>=1.0.0"],
	"Optional Dependencies": ["movement.some_other_mod"],
	"Minimum Game Version": "0.9",
	"Settings": { "Speed": 1.5 }
}
```

`Name` and `ID` are the keys a mod cannot do without. `ID` is what other mods put in `Dependencies`; if it is missing one is generated from `Name`. The folder name does not have to match anything.

What kind of mod it is comes from the two file keys, not from a key of its own:

| Key      | What it is                                                                                          |
| -------- | --------------------------------------------------------------------------------------------------- |
| `Script` | The entry script of a mod that runs code. `Mod.gd` when the key is left out and there is no `Stage` |
| `Stage`  | The scene to add to the custom stage list                                                           |

A manifest with a `Stage` and no `Script` is a map and nothing else: it runs no code at all. Add a `Script` as well and you have a `Code` mod that also carries a map, which is how a pack of maps ships one hub scene plus the script that walks between its rooms. A manifest with only a `Script` adds no map.

Every other key is optional. All keys are PascalCase, including the two path keys.

Packed mods share one `res://` namespace, so keep their files under a folder inside the pack: `res://Mods/<Name>/Mod.json` and `res://Mods/<Name>/Mod.gd`. A flat `res://Mod.json` still works but two packs would fight over the name. A relative `Script` or `Stage` is resolved against whichever folder the manifest was found in, so `Mod.gd` next to `Mod.json` is the normal thing to write.

## Stages and maps

A `Stage` mod is a manifest and a scene, with no code anywhere:

```json
{
	"Name": "My Level",
	"ID": "you.my_level",
	"Version": "1.0.0",
	"Author": "You",
	"Description": "Two rooms and a drop.",
	"Stage": "Level.tscn"
}
```

With that folder in `user://mods/`, the stage appears under **Stage Select → Custom Stages**, showing the manifest's `Name`, `Author` and `Description`. There is no order key: stages are listed by name, and every custom stage is open from the start because none of them belong to the campaign's progression.

The scene itself is a `Node3D` whose contents are added under the stage's arena geometry, then the navigation mesh is baked from it at run time. Blocks that the player and enemies walk on are `CSGBox3D` nodes with `use_collision` on, and anything else is an ordinary scene instance. `Scenes/Stages/1-1.tscn` is the reference for what a stage file looks like from the inside. A missing scene, or one whose root is not a `Node3D`, leaves the stage empty and says so instead of dropping the player into nothing.

A custom stage is the whole level: the hub the campaign drops you into and the finish at the end of its arena belong to the campaign, so neither is placed. The player is put over the world origin and falls the short way onto your own floor, and the run is live from the first frame. Build the map around that point.

Anything your scene points at has to be inside the mod: a `res://` path in a `.tscn` resolves against the game, not against your folder, so a scene made in its own Godot project that references that project's files will fail to load. Give it plain materials, or keep its textures beside it and refer to them by `user://mods/<Your Mod>/...`.

Only a loaded mod offers its stage: switching the mod off, or failing to load it, takes the stage out of the list, and **Refresh** on the Custom Stages screen rescans the folder. A `Code` mod that also gives a `Stage` follows the same rules: its stage shows only once the mod itself has loaded.

## Dependencies

A dependency is `"id"` or `"id>=1.2.0"`. Operators are `>=`, `<=`, `>`, `<`, `=`, `==` and `!=`. Several of them separated by a space are combined with AND,so `"lib>=1.0.0 <2.0.0"` is a range.

Anything that looks like a comparison but is not one of those operators, such as npm's `"lib~1.0.0"` or a `"a || b"` between two ranges, is treated as unsatisfied rather than ignored. A constraint the loader cannot read stops the mod instead of quietly letting it through, and the Mods screen says what the dependency needed and what was found.

Dependencies always load first, and anything a mod needs is unloaded before the mod it needs. Cycles, missing mods, unsatisfied versions and a dependency that has been switched off all leave the mod waiting rather than loading it, and the Mods screen says which one it is waiting for. A mod that cannot start is disabled without touching any other mod.

Optional Dependencies are the soft version of the same thing. If the other mod is installed and its version fits, it loads first. If it is missing, switched off,broken, or the wrong version, your mod loads anyway and carries on without it, with a note in the log saying so. Use `Mod_Is_Loaded` to check before you rely on the other mod's feature.

## Writing a mod

Entry script, in `user://mods/My Mod/Mod.gd`, with `"Script": "Mod.gd"` in the manifest:

```gdscript
extends MovementMod

var Greeted: bool = false

func On_Load() -> void:
	Log_Message("Up and running")

func On_Unload() -> void:
	Log_Message("Going away")

func On_Player_Jumped(Player: Node3D) -> void:
	# Do something here.

func On_Player_Dash_Speed(Current_Speed: float) -> float:
	# Return the value you want instead.
	return Current_Speed * float(Get_Setting("Dash Boost", 1.0))
```

`On_Load` runs once the mod is live. Everything a mod needs from the loader is on the base class:

| Member                                                                                                                          | What it does                                         |
| ------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------- |
| `Log_Message`, `Log_Warning`, `Log_Error`                                                                                       | Write to the Mods screen log and the log file        |
| `Get_Setting(Key, Default)`, `Set_Setting`, `Save_Settings`                                                                     | Read and write the mod's own settings                |
| `Mod_Is_Loaded(Mod_Identifier)`, `Get_Mod(Mod_Identifier)`                                                                                              | Check for and reach another mod                      |
| `Call_Mod(Mod_Identifier, Method, Arguments)`                                                                                               | Call a method on another mod and get the result back |
| `Get_Loaded_Mod_Identifiers()`                                                                                                          | Everything that is loaded right now                  |
| `Game()`                                                                                                                        | The `GameManager` autoload                           |
| `Get_Game_Version()`                                                                                                            | The game's version, for comparisons                  |
| `Mod_Identifier`, `Mod_Name`, `Mod_Version`, `Mod_Author`, `Mod_Description`, `Mod_Path`, `Mod_Is_Packed`, `Mod_Load_Index`, `Metadata` | Read-only details about this mod                     |

Per-frame work is opt-in, so a mod that does not need it costs nothing:

```gdscript
func On_Load() -> void:
	Wants_Process = true       # On_Process every frame
	Wants_Physics_Process = true  # On_Physics_Process every physics frame
```

## The two kinds of hook

**Notification hooks** just tell you something happened.`On_Player_Jumped` and friends return nothing.

**Modifier hooks** let you change a number. The current value arrives as the last parameter and whatever you return replaces it. The parameter list above shows what comes before it:

```gdscript
func On_Player_Damaged(Player: Node3D, Source: String, Current_Damage: int) -> int:
	return Current_Damage / 2
```

Mods run in load order and each one gets the previous mod's result, so with a doubler loaded before an adder, `30` becomes `65`, not `60`. A number returned where a different kind of number is expected is converted rather than dropped,so `Current * 1.5` works in an `int` hook.

## Settings

Declare defaults in `Mod.json` under `Settings` and read them with `Get_Setting`. The player changing one is written to `user://Movement API/Mod Settings.cfg` and comes back on the next launch, so there is no need to build a settings screen for a mod.

## Files the loader keeps

All under `user://Movement API/`:

| File               | What is in it                                 |
| ------------------ | --------------------------------------------- |
| `Mod State.cfg`    | Which mods are switched off, and error counts |
| `Mod Settings.cfg` | Per-mod settings the player has changed       |
| `Movement API.log` | A rolling log, 512 KB before it is trimmed    |

## Calling into other mods

```gdscript
var Result: Variant = Call_Mod("author.library", "Greet", ["World"])
```

The target has to be loaded, and the method has to exist. A missing mod or a missing method returns `null` rather than raising anything, so check the result if it matters:

```gdscript
if Mod_Is_Loaded("author.library"):
	var Greeting: String = str(Call_Mod("author.library", "Greet", ["World"]))
```

## When a mod misbehaves

A script that will not parse never runs. The loader checks that before creating anything, because instantiating a broken script hangs the engine rather than failing cleanly. The mod is marked failed, the reason is shown on the Mods screen, and every other mod carries on.

A mod that raises an error at runtime has that one function aborted, which also ends the rest of that hook's dispatch for the frame, so later mods in the chain do not see that hook. GDScript has no way to catch this. After five reported errors a mod is switched off and remembered as switched off, so a mod that is broken on one machine does not spam everyone else's log.

## Multiplayer

Hooks run on each peer independently. `Take_Damage` is a remote call, so if two peers have different mods installed they can end up disagreeing about how much damage something did. For multiplayer, install the same mods everywhere.

## The bundled mods

The game ships two tools. **Tweaker** changes any exported variable in the current scene while the game runs and is opened with **F7**; **Cool Movement TAS Loader** plays `.cmt` TAS files from `user://Cool Movement TAS Loader/` and keeps nine state slots in the `States` folder beside them, and is opened with **F6**. Both save what they are given, and **Restore Bundled Mods** writes either back to what the game shipped.

| Mod                         | How it gets there                                           | What it is for                                        |
| --------------------------- | ----------------------------------------------------------- | ----------------------------------------------------- |
| `Tweaker`                   | Written on the first start, and by **Restore Bundled Mods** | Change any exported variable while the game runs      |
| `Cool Movement TAS Loader`  | Written on the first start, and by **Restore Bundled Mods** | Play `.cmt` TAS files and save or load state slots     |

Nothing else is shipped in the bundle. Both are tools rather than content: neither puts anything on the stage, and anything a mod adds to the stage is left as the player's own decision to make.

## Where the code is

| File                  | What is in it                                                                                              |
| --------------------- | ---------------------------------------------------------------------------------------------------------- |
| `Movement API.gd`     | The autoload: discovery, dependencies, hooks, settings, logging                                            |
| `Mod.gd`              | The `MovementMod` base class, with every hook declared on it                                               |
| `Hooks.gd`            | The hook reference the Mods screen shows                                                                   |
| `Movement Version.gd` | Version comparison and dependency constraints                                                              |
| `Mod Bundle.gd`       | Writes the bundled mods out of the bundled zip, because a packed game cannot read a folder it does not have |
| `Mod UI.gd`           | The Mods, Log and Hooks screen                                                                             |

The loader is the `MovementAPI` autoload, registered after `GameManager`,`ButtonClick` and `Lobby` in `project.godot` so those exist before any mod's `On_Load` runs.
