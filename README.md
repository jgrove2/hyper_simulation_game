# Hyper Simulation Game

Working title. Godot 4.6 (GDScript) 2.5D roguelike with realtime melee. The player is a
rigged 3D void creature drawn as live pixel art (`PixelModel`), with Mixamo locomotion and Mixamo plus Quaternius UAL2 (CC0) combat animations. Currently building
the v0 "game zoo" backbone.

- Architecture, module diagram and component notes: [docs/architecture.md](docs/architecture.md)
- Combat feel (root motion, hit-stop, strike timing, buffering) and the mocap / Cascadeur import steps: [docs/combat_animation.md](docs/combat_animation.md)
- Tests: gdUnit4 (bundled in `addons/gdUnit4`). Run headless with
  `GODOT_BIN=/path/to/godot tools/run_tests.sh`, or from the gdUnit4 panel in
  the editor.

## Third-party credits

- Sky: [Sky3D](https://github.com/TokisanGames/Sky3D) (MIT) in `addons/sky_3d`.
  Its Milky Way map is "[The Milky Way panorama](https://www.eso.org/public/images/eso0932a/)"
  by ESO/S. Brunier, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); its
  moon map is by GPoSM (MIT).
