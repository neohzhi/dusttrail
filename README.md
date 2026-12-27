# Dust Trail

A 3D off-road truck racing and exploration game built with **Godot 4.3**. Pick a truck, tune it in the garage, race across varied biomes, grapple your way out of trouble, and play LAN multiplayer with friends.

## Features

- Eight trucks (Scout, Ranger, Hauler, Crawler, Buggy, Monster, Rally, Nomad) with modelled cockpits, working wheel and gauges, and a 3D garage/showroom
- Eight maps: Highlands, Dunes, Snow Peaks, Badlands, Sakura Valley, Aurora Fjord, Ember Caldera and Azure Lagoon, each with its own horizon, landmarks and weather
- Nine modes: Free Roam, Circuit Race, Elimination, Time Trial (with ghost), Checkpoint Rush, Coin Rush, Stunt Attack, Photo Safari and Crown Chase
- Photo spots on every map and a Photo Mode (free camera, five looks, depth of field)
- Planar water reflections, caustics, procedural normal/roughness detail, volumetric fog, bloom, soft shadows and ACES tone mapping (full effects need Forward+)
- Grappling hook, boost, stunts and a recovery system
- LAN multiplayer with automatic server discovery (every PC needs the same game version)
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
| Start round | Enter | |
| Photo Mode | P | D-pad up |
| Pause | Esc | Start |
| Help / Fullscreen / Screenshot | F1 / F11 / F12 | |

Controls can be inspected in `scripts/settings.gd`.

## Photo Mode

Press P anywhere; beside a photo spot the camera frames the view for you. Space takes the picture, drag to look, WASD and Q/E move, the wheel zooms, Z/X tilts, F changes the look, G toggles depth of field, H hides the panels. Pictures are saved in the game's user folder under `photos/`.

## Multiplayer

The host listens on UDP port `24680` (game) and `24681` (LAN discovery). Allow these through your firewall.

## Project layout

```
scenes/     Main scene
scripts/    GDScript gameplay, UI, audio and world generation
shaders/    Godot shaders (terrain, water, foliage, sky, post-processing, ...)
models/     Generated .glb models (props, scenery, trucks, cockpits, garage)
art/        Map picker thumbnails
fonts/      Barlow fonts (SIL OFL, see fonts/OFL.txt)
art_src/    Optional Blender/Python sources that generate everything in models/
```

## Rebuilding the models (optional)

The `.glb` files are committed, so this is only needed to change the art.

```
pip install bpy==5.0     # Python 3.11
python art_src/build_all.py
pip install pillow numpy     # only for the icon
python art_src/icon.py
```

## License

Code and generated assets: [MIT](LICENSE). Fonts: SIL Open Font License 1.1 (`fonts/OFL.txt`). The Godot engine is MIT licensed and is not included in this repository.
