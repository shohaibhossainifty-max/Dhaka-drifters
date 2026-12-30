<p align="center"><img src="logo/logo_wide.png" alt="Dhaka Drifters" width="560"></p>

<p align="center"><b>A rickshaw racing game on the real roads around Hatirjheel lake in Dhaka, Bangladesh.</b><br>
Made with Godot 4 and Blender. For Windows. Single player, or online with up to 6 players.</p>

![Main menu](docs/images/menu.jpg)

## Download and play

1. Open **Releases** on the right side of this page.
2. Download `DhakaDrifters_Windows.zip` and unzip the whole folder.
3. Start `DhakaDrifters.exe`.

Windows may say "Windows protected your PC", because the game has no paid certificate. If you downloaded it from this page, click **More info**, then **Run anyway**.

## What is in the game

- **A real place:** a 2.67 km lap with the lake, bridges and building outlines taken from OpenStreetMap data.
- **Street fights:** punch, shove, or swing a bamboo stick at the other riders.
- **Dhaka traffic:** cars, buses and CNGs in both directions, pedestrians who scold you, and potholes in new places every race.
- **Crashes:** you fly off, run back, lift your rickshaw and ride on.
- **Four rivals:** each one rides and fights in his own way.
- **Championship and garage:** three races with points, and colours for your rickshaw and clothes.
- **Race with friends:** 2 to 6 real players, no computer riders. The host can switch traffic and fighting off.

| | |
|---|---|
| ![Fight on the bridge](docs/images/fight.jpg) | ![Boost](docs/images/boost.jpg) |
| ![Crash](docs/images/crash.jpg) | ![Lake](docs/images/lake.jpg) |

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Pedal / brake | W / S | RT / LT |
| Steer | A / D | Left stick |
| Sprint | Shift | A |
| Drift (let go for a boost) | Space | RB |
| Hit, lift the rickshaw | F | LB |
| Bell / horn | B / H | X / B |
| Look back | R | Press right stick |
| Driver view | C | Y |
| Pause | Esc | Start |

After a crash: walk with W A S D and look around with the mouse. **M** turns the music on or off. The keys can be changed in **Settings**. The gamepad has not been tested with a real one yet.

## Race with friends

One player hosts, the others type the address. Friends in different places can connect with the free app [Tailscale](https://tailscale.com/download). See [HOW TO PLAY ONLINE](docs/HOW_TO_PLAY_ONLINE.txt).

## Open the project in Godot

1. Install [Godot 4.7.2](https://godotengine.org/download) (standard version).
2. Clone this repository, or download it as a ZIP.
3. In Godot, choose **Import** and open `game/project.godot`. The first import takes a few minutes.
4. Press **F5**.

The race song of the finished game is not in the source code, because its licence does not allow sharing the file. Here another song plays instead.

| Folder | Content |
|---|---|
| `game/` | The Godot project |
| `game/scripts/` | The game code (GDScript) |
| `game/shaders/` | Water, sky, road, plants and colours |
| `tools/` | Test tools for online races |
| `docs/` | Pictures and the online guide |

Automatic tests, started in `game/`: `godot --headless --fixed-fps 60 --path . -- --test`. Others: `--test-cars`, `--test-fight`, `--test-crash`, `--test-foot`, `--test-menu`, `--test-cam`.

## Known limits

- Windows only.
- One track. The full lake road is planned.
- Online racing has been tested with several copies on one PC and an imitated slow connection, but not yet over a long real distance.

## Licence and credits

- **Code:** [MIT](LICENSE).
- **Logo, models and artwork made for this game:** all rights reserved, see [LICENSE](LICENSE).
- **Work by other people:** see [CREDITS](CREDITS.md). Map data © OpenStreetMap contributors, ODbL.

The riders, shop names, bus names and number plates are invented. This game is not connected to any vehicle maker or to the authorities of Hatirjheel.

Made with the help of Claude (Anthropic).
