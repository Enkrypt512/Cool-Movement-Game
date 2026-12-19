# Contributing to Cool Movement Game

Thank you for your interest in contributing to **Cool Movement Game**! As an open-source project, we welcome community contributions, bug reports, and code improvements.

Please take a moment to review these guidelines before getting started.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [How Can I Contribute?](#how-can-i-contribute)
  - [Reporting Bugs](#reporting-bugs)
  - [Suggesting Features](#suggesting-features)
  - [Submitting Pull Requests](#submitting-pull-requests)
- [Project Prerequisites & Setup](#project-prerequisites--setup)
- [Editing the Map](#editing-the-map)
- [Code Style](#code-style)
- [Asset Rights](#asset-rights)

## Code of Conduct

Please maintain a respectful, welcoming, and collaborative environment. Be constructive in code reviews and respectful when opening issues or discussing design decisions. Check the [Code of Conduct file](CODE_OF_CONDUCT.md) for more information.

## How Can I Contribute?

### Reporting Bugs

If you find a bug or unexpected behavior while playing or testing:

1. Check the [Existing Issues](https://github.com/Enkrypt512/Cool-Movement-Game/issues) to ensure it hasn't already been reported.
2. If it's a new bug, [Open a New Issue](https://github.com/Enkrypt512/Cool-Movement-Game/issues/new).
3. Include the following details in your report:
   - **Game / Commit Version:** (e.g., `v0.8.9` or a recent commit hash).
   - **System Specs:** OS, CPU, GPU, and RAM.
   - **Steps to Reproduce:** Clear step-by-step instructions.
   - **Expected vs. Actual Behavior.**
   - **Logs / Screenshots:** Attach screenshots or console/terminal output if applicable.

### Suggesting Features

Feature requests and ideas for new mechanics or improvements are appreciated!

- Open an issue describing the feature you'd like to see.
- Explain **why** it fits and how it impacts the game.

### Submitting Pull Requests

1. **Fork the Repository:** Click the "Fork" button at the top right of this page.
2. **Clone your Fork:**
   ```bash
   git clone https://github.com/Enkrypt512/Cool-Movement-Game.git
   ```
3. **Create a Feature Branch:**
   ```bash
   git checkout -b feature/add-stages
   ```
4. **Make and Test Your Changes:** Open the project in Godot Engine and verify that your changes run without causing console errors or breaking existing movement mechanics.
5. **Commit Your Changes:** Write clear, descriptive commit messages.
   ```bash
   git commit -m "Add Stages"
   ```
6. **Push to Your Fork and Open a PR:**
   ```bash
   git push origin feature/add-stages
   ```
   Submit a pull request targeting the `main` branch of this repository.

7. **Use a Semantic PR Title:** The **Validate PR Title** workflow rejects any pull request whose title does not start with one of the prefixes below, so set the title before opening the PR.

   | Prefix     | Use for                                    |
   | ---------- | ------------------------------------------ |
   | `feat`     | A new feature                              |
   | `fix`      | A bug fix                                  |
   | `docs`     | Documentation only                         |
   | `style`    | Formatting only, no code change            |
   | `refactor` | Restructuring code with no behavior change |
   | `test`     | Adding or fixing tests                     |
   | `chore`    | Maintenance, CI, and dependency updates    |

   For example: `feat: Add stages`

## Project Prerequisites & Setup

- **Engine Version:** [Godot Engine 4.8-rc3](https://godotengine.org/download/archive/4.8-rc2/)
- **Importing:** Open Godot 4, click **Import**, select `project.godot`, and launch the project.
- **Testing:** Press `F5` inside Godot to run and test the game directly.

> [!NOTE]
> The project targets Godot 4.8-rc3, a release candidate build. A stable 4.x release cannot open it, so install the exact archive linked above.

## Editing the Map

The map geometry lives in `Assets/Models/Main map.glb`,and its import settings point at `Tools/Map Model Import.gd`,which runs on every reimport of the model. It scales the model,merges the thousands of level pieces into one mesh with a surface per material and hands the same triangles to a single static body as collision. After changing the model or `Scenes/Main.tscn`,a little follow up work is needed,which is what the tools in [`Tools/`](Tools) are for.

[`Use Tools (Linux).sh`](Use%20Tools%20%28Linux%29.sh) and [`Use Tools (Windows).bat`](Use%20Tools%20%28Windows%29.bat) run them all without opening a window. The two scripts behave the same way,so pick whichever matches your platform. With no arguments the script shows a menu,passing part of a tool's name runs that tool straight away,and `all` runs the whole workflow in order:

```bash
./Use\ Tools\ \(Linux\).sh            # interactive menu
./Use\ Tools\ \(Linux\).sh probe      # just one tool
./Use\ Tools\ \(Linux\).sh all        # reimport,bake,probe,measure,dump
```

The Windows version takes the same three commands from `cmd` (`Use Tools (Windows).bat probe`),and both find the Godot executable through the same variables as the other scripts: `Godot`/`GODOT_BINARY` on Linux,`Godot`/`Godot_Bin` on Windows.

| Tool name  | When to run it                             | What it does                                                                                                                                                       |
| ---------- | ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `reimport` | After editing or replacing `Main map.glb`  | Reimports changed assets,which runs the map import script described above.                                                                                         |
| `bake`     | After changing the map geometry            | Rebakes the navigation mesh the enemies walk on; skipping it leaves the old one in place,so enemies cannot walk into areas you added.                             |
| `probe`    | After any change to the model or scene     | Loads `Scenes/Main.tscn` and reports mesh surfaces,collision faces,navigation polygons,spawn points,the car and the player,so a broken map is obvious at a glance. |
| `measure`  | When judging a layout change               | Prints the walkable navigation mesh area next to the 968392 square units the old flat arena had.                                                                   |
| `dump`     | When hunting a material or shading problem | Lists every material on the imported map model.                                                                                                                    |

Every tool is an ordinary scene,so the same check also works by hand:

```bash
godot --headless "res://Tools/Probe Main.tscn"
```

A healthy probe of the current map reports **68 surfaces,44495 collision faces,3647 navigation polygons,7 spawn points,the car and a live player**,and the walkable area currently comes out at 35 percent of the old arena. If your numbers drop after an edit,run `reimport` and `bake` again.

## Code Style

Variables, functions, signals, and enum members use **PascalCase with underscores** between words, which is the style the official Godot documentation uses. Argument lists have no spaces after commas (like this: `Call_Function(Argument1,Argument2)`), and abbreviations are always spelled out (so `IP` is written `Internet_Protocol`):

```gdscript
var This_Variable: int = 0

func This_Function(Argument: int) -> void:
	var Local_Variable: int = Argument * 2
```

Comments follow the same rule: write the words out in prose, so a comment reads `join a game by internet protocol address` rather than `join a game by IP address`, and `remote procedure call` rather than `RPC`. Names that are officially abbreviated keep their official spelling, such as `Discord RPC`, `MultiplayerAPI` and the project's own `Movement API` and `Mod API`. Script header titles name the script, so they keep the file's own spelling too (a file called `Discord RPC.gd` opens with `#  Discord RPC`). Keys, values and labels that name something in data keep their literal spelling as well: a manifest's `ID` key and the `SS++` rank are names, not prose. A comment written before this rule was extended is worth fixing whenever you touch the file.

When you edit a file, keep the existing conventions: matching the surrounding code matters more than any external style guide.

The only exception is Godot itself. **If capitalizing a name would shadow a built-in Godot type, leave it lowercase.** For example, `Time` is Godot's singleton (`Time.get_ticks_msec()`), so a variable named `time` must not be renamed to `Time`, because the local would shadow the type. The same applies to:

| Lowercase | Would collide with |
| --------- | ------------------ |
| `time`    | `Time` (singleton) |
| `node`    | `Node` (type)      |
| `label`   | `Label` (type)     |
| `button`  | `Button` (type)    |
| `timer`   | `Timer` (type)     |
| `tween`   | `Tween` (type)     |
| `error`   | `Error` (type)     |

Godot's overridable callbacks and their parameters are lowercase for the same reason: the engine looks them up by name, so they must not be renamed:

| Kind             | Names                                                                                                                                     |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| Callbacks        | `_ready`, `_process`, `_physics_process`, `_input`, `_unhandled_input`, `_enter_tree`, `_exit_tree`, `_init`, `_draw`, `_notification`, … |
| Signal handlers  | `_on_<signal_name>`                                                                                                                       |
| Their parameters | `delta`, `event`                                                                                                                          |

If you add a variable whose capitalized form would shadow another Godot type, add that lowercase spelling to the patterns in [`.gdlintrc`](.gdlintrc).

Shadowing a **global class name** is fine and is not an exception to work around: `var Player: CharacterBody3D`, `for Flag: Node3D in Flags` and `@onready var Settings: Control = $Settings` all read better than the `Player_Body`/`Flag_Node`/`Settings_Screen` spellings the warning would push you towards, so a `SHADOWED_GLOBAL_IDENTIFIER` warning on a name like that is accepted and the name is not renamed.

Use the symbolic boolean operators (`&&`, `||`, `!`) instead of the keywords (`and`, `or`, `not`), so `if A && !B:` rather than `if A and not B:`. Write conditions in the symbolic form,even though comments can keep using plain words. (gdlint cannot check this one,so it is worth a look in review.)

Every script declares a `class_name`,written in plain CamelCase without underscores (so `Multiplayer Map.gd` is `class_name MultiplayerMap`),placed on the line after `extends`. The only exception is the autoload scripts (`Game Manager.gd`, `Button Click.gd`, `Lobby.gd`, `Localization.gd`, `Loading Screen.gd`, `Mod API/Movement API.gd` and `Discord RPC.gd`): a class name would shadow the autoload singleton the rest of the game calls through,so those keep the global name the autoload gives them.

### Script Headers

Every script starts with the same boxed header, before `extends`: a title in Title Case (so `Ram Enemy`, never `RamEnemy`), a one-line rule under it, one line per point below that, and the same rule closing the box:

```gdscript
# ============================================================================
#  Ram Enemy
# ----------------------------------------------------------------------------
# The flying ram: circles high above the player until it is allowed to attack, then dives at them.
#
# Dives are gated by Activation_Distance, so a player standing still is never charged from across the map.
# ============================================================================
```

The opening and closing lines are `# ` followed by 76 `=`, and the middle rule is `# ` followed by 76 `-`. Keep the header accurate: it is the first thing anyone reads when they open the file, and a header that describes an older version of the script is worse than none.

**No multi-line comments.** A comment is one line, however long that line runs; never wrap a comment onto a second line, and never split a sentence across two `#` lines. The header follows the same rule: one line per point, not a wrapped paragraph.

**No multi-line paragraphs in documentation.** In this guide, the `README`, `Scripts/Mod API/Guide.md` and any other Markdown, a paragraph is a single line however long it is. Break lines only at blank lines, list items, tables, headings and code fences.

### Declaration Order

Inside a script, declarations run in this order:

1. `@onready` variables
2. `@export` variables
3. plain variables
4. signals
5. enums

```gdscript
@onready var Head: Node3D = $Neck/Head

@export var Walking_Speed: float = 10.0
@export var Sprinting_Speed: float = 20.0

var Jumps_Left: int
var Velocity: Vector3 = Vector3.ZERO

signal Died
signal Respawned(Player_Identifier: int)

enum State {
	Idle,
	Running,
}
```

Keep members that belong together next to each other inside their group, and when you edit a file, leave it in this order rather than preserving an older layout. `gdlint` does not check this (`class-definitions-order` is disabled in [`.gdlintrc`](.gdlintrc) because this order differs from the one it enforces), so it is a review matter.

Other notes:

- Indent with **tabs** (Godot's default).
- Don't reach into the scene with a straight node path like `$'Name Tag'` or `get_node("Heads Up Display/Score")` in the middle of a function: hold the node in a variable instead (`@onready var Name_Tag: Label = $'Name Tag'`) and use that variable, so a renamed or moved node only has one place to fix.
- Add `@export` to any variable that might be useful to have exported in the inspector.
- No underscore prefix on variables or functions (unless they are a native Godot function,and for variables,only if they're arguments for a function and they're unused).
- No `const` variables
- (preferably) no warnings in scripts
- When accessing a node whose path you know, prefer using the variable directly (e.g. `$Name` or the `@onready` variable set in the inspector). If the path might not exist at runtime, use `get_node_or_null()` rather than `get_node()` to avoid errors if the node is missing.

In a whole script, it would look something like this:

```gdscript
# ============================================================================
#  Speed Pickup
# ----------------------------------------------------------------------------
# A pickup that gives the player a temporary speed boost and then refreshes.
#
# The boost replaces the old timer instead of adding to it,so a second pickup does not make the effect last twice as long.
# ============================================================================

extends Area3D
class_name SpeedPickup

@onready var Glow: MeshInstance3D = $Glow
@onready var Refresh_Timer: Timer = $Refresh_Timer

@export var Boost_Amount: float = 5.0
@export var Boost_Duration: float = 4.0

var Current_State: State = State.Available

signal Collected(Boost: float)

enum State {
	Available,
	Waiting,
}

func _ready() -> void:
	body_entered.connect(Body_Entered)
	Refresh_Timer.timeout.connect(On_Refresh_Timer_Timeout)
	Refresh_Timer.wait_time = Boost_Duration

func Body_Entered(Body: Node3D) -> void:
	if Current_State != State.Available || !Body.is_in_group("Player"):
		return
	Current_State = State.Waiting
	Glow.hide()
	Body.Apply_Speed_Boost(Boost_Amount,Boost_Duration)
	Collected.emit(Boost_Amount)
	Refresh_Timer.start()

func On_Refresh_Timer_Timeout() -> void:
	Current_State = State.Available
	Glow.show()
```

### Linting and formatting

Pull requests are checked by the **Godot Check Bot** workflow, which runs [gdtoolkit](https://github.com/gdtoolkit/gdtoolkit) on every PR. Run the same checks locally before pushing:

Install gdtoolkit globally rather than inside the project, because a virtual environment under the project root would sit among the game files and gets picked up by Godot:

```bash
pipx install gdtoolkit        # or: pip install --user gdtoolkit


gdlint Scripts Tests Tools        # must pass - blocks the pull request
gdformat Scripts Tests Tools      # optional - advisory, the bot only reports it
```

Both commands cover `Scripts/`, `Tests/` and `Tools/` only. `addons/` is third-party code that is not written in this style and is skipped by the workflow too.

The naming rules are configured in [`.gdlintrc`](.gdlintrc), which encodes this convention and the Godot exceptions above. If you need to change the conventions, update `.gdlintrc` rather than renaming code.

## Asset Rights

By contributing to this repository:

1. **Code License:** You agree that all code contributions will be licensed under the [GNU General Public License v3.0 (GPLv3)](LICENSE).
2. **Third-Party Assets:** Any 3D models, textures, or audio assets added must be **CC0 / Public Domain**. Always provide proper attribution in the `README.md` and the Credits menu for any added assets.
