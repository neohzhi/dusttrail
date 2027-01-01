<div align="center">
  <img src="icon.png" width="96" height="96" alt="Dust Trail icon" />
  <h1>Dust Trail</h1>
  <p>A 3D off-road truck racing and exploration game built with <strong>Godot 4.3</strong>. Pick a truck, tune it in the garage, race across varied biomes, grapple your way out of trouble, and play LAN multiplayer with friends.</p>
  <p>
    <a href="https://github.com/neohzhi/dusttrail/actions/workflows/ci.yml"><img src="https://github.com/neohzhi/dusttrail/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
    <a href="https://github.com/neohzhi/dusttrail/actions/workflows/security.yml"><img src="https://github.com/neohzhi/dusttrail/actions/workflows/security.yml/badge.svg" alt="Security" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License" /></a>
  </p>
</div>

| Field | Value |
| --- | --- |
| **Version** | `1.0.0` |
| **Engine** | Godot `4.3` (stable) |
| **Renderer** | Forward+ (`forward_plus`, Vulkan) · Mobile/compat fallback (`gl_compatibility`) |
| **Base Viewport** | `1280×720` (`canvas_items`, `expand`) |

---

## Features

- **8 Trucks:** Scout, Ranger, Hauler, Crawler, Buggy, Monster, Rally, and Nomad—each with modelled cockpits, working wheel and gauges, and a 3D garage/showroom.
- **8 Maps:** Highlands, Dunes, Snow Peaks, Badlands, Sakura Valley, Aurora Fjord, Ember Caldera, and Azure Lagoon, each with its own horizon, landmarks, and weather.
- **9 Game Modes:** Free Roam, Circuit Race, Elimination, Time Trial (with ghost), Checkpoint Rush, Coin Rush, Stunt Attack, Photo Safari, and Crown Chase (2+ players).
- **Photo Mode & Photo Spots:** Dedicated spots on every map with a free camera, 5 looks (Natural, Vivid, Golden film, Noir, Dream), and toggleable depth of field.
- **Rendering & Atmosphere:** Planar water reflections, caustics, procedural normal/roughness detail, volumetric fog, bloom, soft shadows, and ACES tone mapping (full effects require Forward+).
- **Driving Mechanics:** Grappling hook, boost, stunts, low/high gear, and a recovery system.
- **LAN Multiplayer:** Automatic server discovery on the local network (all players need the same game version).
- **Procedural Audio:** Synthesized engine sound and music with no audio asset files required.
- **Input & Performance:** Keyboard, mouse, and gamepad support, in-game settings, and an adaptive performance governor.

---

## Running

1. Download [Godot 4.3 stable](https://godotengine.org/download/archive/4.3-stable/).
2. Either:
   - **Windows:** place `Godot_v4.3-stable_win64.exe` (and optionally the `_console` build) in the repo root, or have `godot.exe` on your `PATH`, then run `Play.bat` (Forward+ / Vulkan) or `Play_Compatible.bat` (older GPUs / OpenGL compatibility); or
   - **Any OS:** open `project.godot` in the Godot 4.3 editor and press **F5**.

---

## Controls

| Action | Keyboard / Mouse | Gamepad |
| --- | --- | --- |
| Throttle / Brake | `W` / `S` or `↑` / `↓` | `RT` / `LT` |
| Steer | `A` / `D` or `←` / `→` | Left stick |
| Handbrake | `Space` | `A` |
| Boost | `Shift` | `Y` |
| Gear low / high | `Q` / `E` | `LB` / `RB` |
| Grapple | Left mouse | `X` |
| Reset car | `R` | `B` |
| Recover | `T` | — |
| Look back | `B` or Right mouse | Right stick click |
| Camera next | `C` | — |
| Camera reset | `V` or Middle mouse | — |
| Camera pan / tilt | — | Right stick |
| Horn / Headlights | `H` / `L` | Left stick click / D-pad down |
| Map / Scoreboard | `M` / `Tab` | D-pad right / Back |
| Garage | `G` | — |
| Start round | `Enter` | — |
| Photo Mode | `P` | D-pad up |
| Pause | `Esc` | Start |
| Help / Fullscreen / Screenshot | `F1` / `F11` / `F12` | — |

Default bindings are defined in `scripts/net.gd` (`setup_inputs()`). User preferences and quality settings live in `scripts/settings.gd`.

---

## Photo Mode

Press `P` anywhere; near a photo spot the camera frames the view for you.

- `Space` or `Enter`: capture photo (saved under `user://photos/`)
- Drag mouse: look around
- `WASD` + `Q`/`E`: move (hold `Shift` to move faster)
- Scroll wheel: zoom · `Z`/`X`: tilt
- `F`: cycle look (`Natural`, `Vivid`, `Golden film`, `Noir`, `Dream`)
- `G`: toggle depth of field · `H`: hide HUD · `P` / `Esc`: exit

---

## Multiplayer

The host listens on UDP port `24680` (game) and `24681` (LAN discovery). Allow both ports through your firewall.

---

## Testing & CI

Run the headless physics regression suite with Godot 4.3:

```bash
godot --headless --fixed-fps 60 res://tests/physics_test.tscn
# Filter specific cases or trucks:
godot --headless --fixed-fps 60 res://tests/physics_test.tscn -- --only=drift
godot --headless --fixed-fps 60 res://tests/physics_test.tscn -- --truck=5
```

GitHub Actions (`.github/workflows/ci.yml`) runs GDScript lint/format checks (`gdtoolkit`), headless Godot project import and script-error checks, and repository hygiene checks (blocking files >25 MB and committed engine binaries). `security.yml` handles security scanning.

---

## Project Layout

```text
scenes/     Main scene (main.tscn)
scripts/    GDScript gameplay, UI, networking, audio, and world generation
shaders/    Godot shaders (terrain, water, foliage, sky, post-processing, etc.)
models/     Generated .glb models (props, scenery, trucks, cockpits, internals, garage)
art/thumbs/ Map picker thumbnails (map_0.jpg–map_7.jpg)
fonts/      Barlow fonts (SIL OFL 1.1, see fonts/OFL.txt)
tests/      Headless physics regression suite (physics_test.gd / physics_test.tscn)
art_src/    Optional Blender/Python sources that generate models/ and icon assets
```

---

## Rebuilding the Models (Optional)

The `.glb` files are committed, so this is only needed if you modify the 3D assets:

```bash
pip install bpy==5.0     # Python 3.11
python art_src/build_all.py

pip install pillow numpy # only for regenerating the icon
python art_src/icon.py
```

---

## License & Contributing

Code and generated assets: [MIT](LICENSE). Fonts: SIL Open Font License 1.1 ([`fonts/OFL.txt`](fonts/OFL.txt)). The Godot engine is MIT licensed and is not included in this repository.

See [CONTRIBUTING.md](CONTRIBUTING.md), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), and [SECURITY.md](SECURITY.md).

## Tests

`GODOT=/path/to/godot tests/run_tests.sh` runs the physics, world (buildings, minimap, rush timing, clutter tiling), AI pace and teardown checks. `tests/perf_probe.tscn` prints draw calls and triangles for one view of a map.
