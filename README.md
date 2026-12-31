# Trees and Trolls

A first-person arena brawler for 2-4 players on a local network, built with Godot 4.8. Trolls against living trees, with bots.

![The menu, with a troll in the forest](docs/menu.jpg)
![The waterfall](docs/waterfall.jpg)

Eight fighters (four trolls and four trees), four nature maps, a night forest with torches, a training ground, bots, LAN play and controller support. Extras (outfits, folk music, more bot levels, party modes) are planned.

## Download
Get the newest version from [Releases](https://github.com/bjornhellem/trees-and-trolls/releases/latest).

- **Windows** (64-bit): unpack `TreesAndTrolls-windows.zip` and open `TreesAndTrolls.exe`. Windows may warn about an unknown publisher: choose *More info*, then *Run anyway*.
- **Mac**: unpack `TreesAndTrolls-mac.zip`, move the game to *Applications* and open it. It is signed and approved by Apple.

**Playing together on a Mac:** macOS asks whether the game may use your local network. Choose *Allow*. If you missed it, turn the game on under *System Settings > Privacy & Security > Local Network* and open the game again.

**Updating:** the game looks for a new version when it starts and shows an *Update* button in the main menu. It is also under *Settings and controls*, where the check at start can be turned off. The check asks GitHub for the newest release and sends nothing about you or your game.

## Play
To play from the source code you need Godot 4.8: double-click `play.command`. Everyone in a game needs the same version.
Under *Play together*, one player picks *Open a lobby*; the others pick *Find lobbies*, or type the IP address shown in the lobby. Everybody chooses a fighter there, and the host picks the mode and map and starts the round. Whoever joins while a round is on comes in with the next one. After the match everybody is back in the lobby.

Modes: free-for-all, trees against trolls, duel, and *Every fighter*: choose who plays the trolls and who plays the trees. Both start with their side's first fighter, every win brings the next one, and the first side to win with all four wins the match.
If joining fails, allow the game through the host's firewall (UDP ports 27970 and 27971).

| Keyboard and mouse | Controller | Action |
|---|---|---|
| WASD, mouse, Space | left stick, right stick, A | move, look, jump |
| Shift | B | dodge |
| Left / right mouse | RT / LT | attack (keep tapping for the combo) / block |
| Q E R, F | X Y RB, LB | abilities, ultimate |
| T | D-pad up | torch on and off (night forest) |
| Esc | Start | menu, change fighter, settings |

*Training ground* has a dummy that can stand, block, attack, walk or fight back. Keys 1-5 change fighter, dummy, behaviour and cooldowns, or start over.

Volume, camera shake and head movement (0 is off), mouse and stick speed and rumble are under *Settings*.

**Slow computer?** The *Graphics* slider goes from Lowest to Highest and shows the change at once. The game picks a level for your computer the first time. How far you see is the same at every level. *Frame limit* is 40, 60 or 120 frames per second (never more than your screen shows), and *Show FPS* puts a counter in the corner.

**Specials:** attack while falling for a ground slam, harder from higher up (shooters must look down). Attack while dodging forward for a dash attack.

First to win three rounds takes the match.

| Map | Hazard |
|---|---|
| Deep forest | trees fall where the ground turns red |
| Night forest | the same forest in the dark. Trolls carry a torch and trees a glowing branch: you see more, but everyone sees you. Put it out to hide |
| Mountain ridge | falling off costs 60 health |
| Waterfall | the river carries you over the falls: 30 health |
| Misty lake | the water is freezing and slow |

## Develop
- `data/fighters.json`: every fighter's numbers. `scripts/world.gd`: rules and network sync. `scripts/fighter.gd`: movement and actions.
- `scripts/controls.gd`: input. `scripts/view.gd` and `scripts/body.gd`: camera, animation and effects.
- `tools/sculpt.cpp`: the shapes of the fighters and of everything they throw, plant and summon. `tools/bake_models.sh [fighter, thing, or props]` makes everything in `models/` from it (needs clang++). `tests/model_shots.tscn` and `tests/power_shots.tscn` take pictures.
- `scripts/arena.gd`: what is solid on the maps, and their light. `scripts/scenery.gd`: how trees, rocks, plants, water and sky look. `tests/looks.tscn` (MAPS="1 2 3 4 5") takes pictures.
- `scripts/main.gd`, `scripts/ui.gd`, `scripts/stage.gd`: the menus, their look, and the forest behind them. `tests/menus.tscn` takes pictures. The lettering is Almendra (SIL Open Font License, `fonts/Almendra-OFL.txt`).
- `scripts/fx.gd`: the effects. `tests/speed.tscn` measures how fast a busy fight draws.
- `scripts/gfx.gd`: what each graphics level draws. `tests/speed.tscn` measures it.
- `tools/bake_textures.gd`: paints everything in `textures/` (leaves, moss, forest floor, stone).
- `tools/bake_sounds.py`: makes everything in `sounds/`.
- `tests/run.sh`: all tests. `tests/balance.sh`: only the balance table. `tools/export.sh`: Mac and Windows builds.
- `scripts/updater.gd`: updating from inside the game. A new version is a GitHub release tagged `v1.2.3`, the same as `config/version` in `project.godot`, with the two zip files from `dist/` attached.
- `godot --path . tests/shots.tscn -- --fresh`: saves screenshots to `shots/`.

What others have made is listed in [CREDITS.md](CREDITS.md).
