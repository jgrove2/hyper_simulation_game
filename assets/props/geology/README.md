# Geology props

Rocks and pebbles from the **Everything Library 05 - Geology** pack by David OReilly
(<https://davidoreilly.itch.io/everything-library-05-geology>).

Everything Library © David OReilly, licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (see `LICENSE.txt`).
The game's credits must name him.

Changes: the files are the per-object GLB split of the pack from
<https://github.com/Kenji-Jones/everything-library-browser> (each variant centred with its base on the
origin), renamed to `<kind>_v<n>.glb`. In game they are rescaled to real-world sizes by
`tools/godot/build_rock_props.gd`.

- `rocks/`: 28 rocks of 8 kinds, turned into prop scenes with convex collision in
  `worlds/shared/props/rocks/` (re-run the builder after adding models).
- `pebbles/`: 12 pebbles for `PropScatter` (no collision).

Colour comes from the models' vertex colours (glTF `COLOR_0`), drawn with Godot's standard lit material.
