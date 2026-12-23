# Dust Trail

A 3D off-road truck racing and exploration game built with **Godot 4.3**. Pick a truck, tune it in the garage, race across varied biomes, grapple your way out of trouble, and play LAN multiplayer with friends.

## Features

- Four trucks (Scout, Ranger, Hauler, Crawler) with detailed interiors and a 3D garage/showroom
- Multiple tracks and biomes with dynamic weather, water, foliage and snow
- Grappling hook, boost, stunts and a recovery system
- LAN multiplayer with automatic server discovery
- Procedural engine sound and synthesized music (no audio asset files)
- Keyboard, mouse and gamepad support, in-game settings and an adaptive performance governor

## Running

1. Download [Godot 4.3 stable](https://godotengine.org/download/archive/4.3-stable/).
2. Either:
   - **Windows:** place `Godot_v4.3-stable_win64.exe` (and optionally the `_console` build) in the repo root, or have `godot.exe` on your `PATH`, then run `Play.bat` (Forward+ / Vulkan) or `Play_Compatible.bat` (older GPUs); or
   - **Any OS:** open `project.godot` in the Godot editor and press F5.

## Controls

| Action | Keyboard / Mouse | Gamepad |
|---|---|---|
| Throttle / Brake | W / S or Up / Down | RT / LT |
| Steer | A / D or Left / Right | Left stick |
| Handbrake | Space | A |
| Boost | Shift | Y |
| Gear low / high | Q / E | LB / RB |
| Grapple | Left mouse | X |
| Reset car / Recover | R / T | B |
| Look back | B or Right mouse | Right stick click |
| Camera next / reset | C / V | Right stick |
| Horn / Headlights | H / L | L-stick click / D-pad down |
| Map / Scoreboard | M / Tab | D-pad right / Back |
| Garage | G | |
| Start race | Enter | |
| Pause | Esc | Start |
| Help / Fullscreen / Screenshot | F1 / F11 / F12 | |

Controls can be inspected in `scripts/settings.gd`.

## Multiplayer

The host listens on UDP port `24680` (game) and `24681` (LAN discovery). Allow these through your firewall.

## Project layout

```
scenes/     Main scene
scripts/    GDScript gameplay, UI, audio and world generation
shaders/    Godot shaders (terrain, water, foliage, sky, post-processing, ...)
models/     Generated .glb models (props, trucks, interiors, garage)
fonts/      Barlow fonts (SIL OFL, see fonts/OFL.txt)
art_src/    Optional Blender/Python sources that generate everything in models/
```

## Rebuilding the models (optional)

The `.glb` files are committed, so this is only needed to change the art.

```
pip install bpy==5.0     # Python 3.11
python art_src/build_all.py
```

## License

Code and generated assets: [MIT](LICENSE). Fonts: SIL Open Font License 1.1 (`fonts/OFL.txt`). The Godot engine is MIT licensed and is not included in this repository.
