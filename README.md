# Cool Movement Game

[![Engine](https://img.shields.io/badge/Engine-Godot_4-blue.svg)](https://godotengine.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)
[![Latest Release](https://img.shields.io/github/v/release/Enkrypt512/Cool-Movement-Game)](https://github.com/Enkrypt512/Cool-Movement-Game/releases)
[![Open Issues](https://img.shields.io/github/issues/Enkrypt512/Cool-Movement-Game)](https://github.com/Enkrypt512/Cool-Movement-Game/issues)
[![Open Pull Requests](https://img.shields.io/github/issues-pr/Enkrypt512/Cool-Movement-Game)](https://github.com/Enkrypt512/Cool-Movement-Game/pulls)
[![Itch.io](https://img.shields.io/badge/Itch.io-Play_in_Browser-red?logo=itchdotio)](https://enkrypt225.itch.io/cool-movement-game)
[![Stars](https://img.shields.io/github/stars/Enkrypt512/Cool-Movement-Game?style=social)](https://github.com/Enkrypt512/Cool-Movement-Game/stargazers)

A work-in-progress FPS movement game inspired by [ULTRAKILL](https://store.steampowered.com/app/1229490/ULTRAKILL) and [Half-Life](https://store.steampowered.com/app/70/Half-Life/), made with [Godot](https://godotengine.org/)!

> [!WARNING]
> This is the `dev` branch and a lot of stuff is broken. For a playable build, use the `main` branch or the [latest release](https://github.com/Enkrypt512/Cool-Movement-Game/releases).

> [!TIP]
> A browser build is on [Itch.io](https://enkrypt225.itch.io/cool-movement-game), so you can try the game without installing Godot or building it yourself.

## Table of contents

- [Features](#features)
- [Keys](#keys)
- [Quick start](#quick-start)
- [Contributing and bug reports](#contributing-and-bug-reports)
- [No AI agent interaction](#no-ai-agent-interaction)
- [License](#license)
- [Credits](#credits)

## Features

- Sprinting
- Crouching
- Sliding
- Freelooking
- Five guns
- Bow
- Knife
- Portal gun and portals
- CS:GO-like recoil
- Three enemy types
- Aim down sights
- Double jump
- Dashing
- Grapple hooks
- Wall gliding
- Wall jumping
- Grenades
- Fall damage
- Ground slamming
- Super jumping
- Bullet decals
- Speedometer
- Sound effects
- Music
- Smoke grenades
- Flashbangs
- Car (vehicle)
- Explosion effects
- Ledge grabbing
- Peeking
- Swap blocks
- Health boxes
- Third-person camera
- Touch controls
- Damage numbers
- Combo scoring and ranks
- Minimap
- LAN multiplayer with flags, chat, spectating and a scoreboard
- Stages and custom stages
- Mods, with the Tweaker and TAS Loader included
- Localization into 31 languages
- Discord Rich Presence
- Dedicated server support

## Coming Soon
- Reloading animations

## Keys

- **WASD / Arrow Keys**: Move
- **Mouse**: Look around
- **LMB**: Shoot
- **RMB**: Aim down sights
- **Space**: Jump
- **Shift**: Sprint
- **Control**: Crouch
- **Alt**: Freelook
- **E**: Change gun
- **X**: Dash
- **N**: Grapple hook
- **G**: Throw grenade
- **B**: Throw smoke grenade
- **C**: Throw flashbang
- **F**: Enter car / interact
- **Z**: Brake
- **Q / R**: Peek right / left
- **T**: Chat
- **Tab**: Show player list
- **F1**: Spectate
- **Y**: Retry
- **F5**: Toggle third person
- **F6**: Open the TAS Loader panel
- **F7**: Open the Tweaker panel
- **Escape**: Open the in-game menu
- **F11**: Toggle fullscreen

Every key above is a default: the **Binds** screen in the main menu or the in-game menu can remap all of them, and the TAS Loader and Tweaker keys work while their bundled mods are enabled.

## Quick start

### Prerequisites

- [Godot 4.8-rc3](https://godotengine.org/download/archive/4.8-rc3/)

> [!NOTE]
> Godot 4.8-rc3 is a release candidate build. Use the archive linked above, because a stable 4.x release cannot open a project saved with a newer pre-release build.

### Building / Running from source

1. Clone the repository:
   ```bash
   git clone https://github.com/Enkrypt512/Cool-Movement-Game.git
   ```

2. Open Godot, click **Import**, and navigate to the project folder.

3. Select the `project.godot` file.

4. Press `F5` in Godot to run the game directly.

## Contributing and bug reports

Contributions, bug reports, and suggestions are welcome!

1. **Bug Reports:** If you spot an issue, feel free to open a GitHub Issue with steps to reproduce it.

2. **Pull Requests:** Feel free to fork the repository, make changes, and submit a PR.

Check the [Contributing file](CONTRIBUTING.md) for more info.

## No AI agent interaction

> [!WARNING]
> AI agents are not allowed to interact with this repository. Do not use an AI agent to open issues, comment, submit pull requests, generate commits or modify the code. Contributions and reports must be written and submitted by a person. Any interaction that comes from an AI agent will be closed without review. See [AGENT.md](AGENT.md) for the full policy.

## License

This project is released under the **GNU General Public License v3.0 (GPLv3)**. See the [License file](LICENSE) for more information.

## Credits

- **rem**: For playtesting
- [Kenney](https://kenney.nl): For (most) of the assets
- [Lukky](https://youtube.com/@lukky.): For the [base movement code](https://youtu.be/xIKErMgJ1Yk?si=fFYfXaXCAu2n4H4i)
- [Datagoblin](https://datagoblin.itch.io): For the [monogram font](https://datagoblin.itch.io/monogram)
- [Greg Zaal](https://polyhaven.com/all?a=Greg%20Zaal) and [Jarod Guest](https://polyhaven.com/all?a=Jarod%20Guest): For the [sky texture](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky)
- [Pichuliru](https://pichuliru.itch.io): For the [smoke grenade model](https://pichuliru.itch.io/cc0-flat-grenades)
- [JoyTree Studios](https://joytree-studios.itch.io): For the [grenade texture](https://joytree-studios.itch.io/2d-pixel-art-gun-asset-pack)
- [musdasch](https://opengameart.org/users/musdasch): For the [bullet decal texture](https://opengameart.org/content/bullet-decal)
- [plaggy](https://sketchfab.com/plaggy): For the [knife model](https://skfb.ly/oIKQL) and the [arrow model](https://skfb.ly/oAMyn)
- [LiamOsler](https://liamosler.itch.io): For the [bow model](https://liamosler.itch.io/traditional-bow)
- [Dragon Studio](https://pixabay.com/users/dragon-studio-38165424): For the [slamming SFX](https://pixabay.com/sound-effects/horror-boulder-impact-487673)
- [rubberduck](https://opengameart.org/users/rubberduck): For the [changing gun SFX](https://opengameart.org/content/100-cc0-sfx-2)
- [kyles](https://freesound.org/people/kyles): For the [shooting SFX](https://freesound.org/people/kyles/sounds/450852)
- [thatguynm](https://thatguynm.itch.io): For (most) of [the music](https://thatguynm.itch.io/menumusic)
- [qubodup](https://freesound.org/people/qubodup): For the [explosion SFX](https://freesound.org/people/qubodup/sounds/741173)
- [SeKa](https://opengameart.org/users/seka): For the [dying music](https://opengameart.org/content/sad-scene-music-what-is-left)
- [teeeece](https://opengameart.org/users/teeeece): For the [flashbang SFX](https://opengameart.org/content/flash-bang-sound)
- [ambientCG](https://ambientcg.com): For the [rope texture](https://ambientcg.com/a/Rope001)
- [Lilly Kyu](https://steamcommunity.com/id/lilly-kyu): For the [Space Challenge](https://steamcommunity.com/sharedfiles/filedetails/?id=3387675744) triangle texture
