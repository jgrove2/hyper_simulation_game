# Architecture

Living document. Update the diagram and the component notes with every
component that is added or changed.

Engine: Godot 4.6 (GDScript; tested on 4.6.3). Tests: gdUnit4 6.2.3 (`addons/gdUnit4`).

## Principles

- **Small reusable components.** Every entity (player, wolf, human) is a
  scene root with component nodes as children. Player and enemies share the
  exact same health, stamina, damage and status effect components. Enemies
  add vision, hearing and AI components on top.
- **Data in Resources.** Weapons, items, status effects and abilities are
  `Resource` files (`.tres`) edited in the Inspector. Runtime state lives in
  components or `RefCounted` instances, never in the shared Resource.
- **Modular items.** An item holds a list of `ItemAbility` Resources.
  Behaviour like "this sword causes bleed" is an ability in that list, not a
  subclass.
- **Wiring by exported references.** Components find each other through
  `@export` fields set in the entity scene (for example
  `HurtboxComponent.health`), not by hard-coded node paths. That keeps each
  component testable alone.
- **Signals out, method calls in.** A component is told what to do through
  methods and reports what happened through past-tense signals (`died`,
  `hit_received`). UI, animation and AI listen to signals.

## Module diagram

```mermaid
flowchart LR
    subgraph Data["Resources (data, edited in Inspector)"]
        ItemData["ItemData"]
        WeaponData["WeaponData"]
        ItemAbility["ItemAbility"]
        ApplyStatus["ApplyStatusOnHitAbility"]
        StatusEffectData["StatusEffectData"]
        BleedData["BleedEffectData"]
        WeaponData -- extends --> ItemData
        ItemData -- "abilities[]" --> ItemAbility
        ApplyStatus -- extends --> ItemAbility
        ApplyStatus -- effect --> StatusEffectData
        BleedData -- extends --> StatusEffectData
    end

    subgraph Damage["Damage model"]
        HitData["HitData"]
        DamageType["DamageType.Kind<br/>NORMAL / PIERCE / BLUNT"]
        Calc["DamageCalculator<br/>(armor, penetration)"]
        HitData --- DamageType
    end

    subgraph Attacker["Any attacking entity"]
        Attack["MeleeAttackComponent<br/>tap = light, hold = heavy,<br/>locks facing"]
        Weapon["WeaponComponent"]
        StaminaA["StaminaComponent"]
        Hitbox["HitboxComponent<br/>radius + arc query"]
        Attack -- "perform_attack at strike" --> Weapon
        Attack -- "strike(hit, aim)" --> Hitbox
        Weapon -- "spends / drains" --> StaminaA
    end

    subgraph Target["Any receiving entity"]
        Hurtbox["HurtboxComponent (Area3D)"]
        Health["HealthComponent"]
        Effects["StatusEffectComponent"]
        Hurtbox -- "final damage" --> Health
        Hurtbox -- "apply effects" --> Effects
        Effects -- "ticks damage (bleed)" --> Health
        Health -- "died → clear effects" --> Effects
    end

    WeaponData -- equipped in --> Weapon
    Weapon -- "build_hit / perform_attack<br/>(abilities modify hit)" --> HitData
    Hitbox -- "receive_hit (each target)" --> Hurtbox
    Hurtbox -- uses --> Calc
    StatusEffectData -- "create_instance → StatusEffect" --> Effects

    Hurtbox -. "stunned / knocked_back" .-> Later["Movement, AI (later)"]
    Health -. "health_changed / died" .-> HUD["HUD (later)"]
    StaminaA -. "stamina_changed / exhausted" .-> HUD
```

Dashed arrows are signals to systems that are not built yet.

## Creatures: humans and animals

Every living thing is a `Creature`: the same health, stamina, status
effect, hurtbox, movement, facing and sprite bindings, plus a brain slot
(`EntityController`). A `Human` is a Creature that also carries a weapon,
a hitbox and a melee attack. The player is not special: it is a Human with
a PlayerController. Animals (the warthog now, the wolf later) are plain
Creatures with their own CreatureData and, later, an AI controller.

```mermaid
flowchart TB
    Creature["Creature (creature.gd / creature.tscn)<br/>Health, Stamina, StatusEffects, Hurtbox,<br/>Movement, Facing, DirectionalSprite"]
    CData["CreatureData (.tres)<br/>speed, vitals, frames, pixel size,<br/>shadow mode, hurt flash"]
    HData["HumanData<br/>+ facing ring, frames_path"]
    Human2["Human (human.gd / human.tscn)<br/>+ Weapon, Hitbox, MeleeAttack,<br/>FacingIndicator, sprite sets"]
    Warthog["Warthog (warthog.tscn)<br/>inherits creature.tscn"]
    Brain{{"EntityController (slot)"}}
    HData -- extends --> CData
    Human2 -- extends --> Creature
    Warthog -- "instance of" --> Creature
    CData -- apply_data --> Creature
    Brain -- "move / aim / attack / view yaw" --> Creature
    PC2["PlayerController"] -- is a --> Brain
    AI2["Animal / enemy AI (later)"] -. is a .-> Brain
```

```mermaid
flowchart TB
    subgraph Human["Human (CharacterBody3D, entities/human/human.tscn)"]
        Glue["human.gd (per physics step)"]
        Move["MovementComponent<br/>camera-relative"]
        Face["FacingComponent<br/>N/W/S/E + aim vector"]
        Sprite["DirectionalSprite<br/>Shadow / SwordBack / Body /<br/>SwordFront / Head / Swing / Red"]
        Ring["FacingIndicator<br/>ring + nub (data toggles)"]
        Atk["MeleeAttackComponent + HitboxComponent"]
        Core["Health, Stamina, StatusEffects,<br/>Hurtbox, Weapon (fists default)"]
        Glue -- "move(input, view yaw)" --> Move
        Glue -- "face_towards(aim or walk dir)" --> Face
        Glue -- "update(attack held)" --> Atk
        Atk -- "locks while swinging" --> Face
        Glue -- "set_state(attack/hurt/walk/idle/death)" --> Sprite
        Core -- "weapon_changed → sprite set" --> Glue
        Move -- "exhausted multiplier" --> Core
        Sprite -- "view = facing vs camera yaw" --> Face
        Ring -- aim_vector --> Face
    end
    Data["HumanData (.tres)<br/>walk speed, health, stamina, ring"] -- apply_data --> Human
    Ctrl{{"EntityController (slot)"}} -- "get_move_input / get_aim /<br/>is_attack_held / get_view_yaw" --> Glue
    PC["PlayerController<br/>WASD / left stick, mouse / right stick aim,<br/>left click / RT attack + CameraRig yaw"] -- is a --> Ctrl
    AI["AI controller (later)"] -. is a .-> Ctrl
    Player["Player (player.tscn) =<br/>Human + PlayerController + player_data.tres"] --> Human
    Rig["CameraRig<br/>Q/E 90° snap, zoom, lag follow"] -- target --> Player
    PC -- get_target_yaw --> Rig
    Zoo["Zoo (zoo.gd)"] -- "spawns at %PlayerSpawn" --> Player
    Zoo -- "spawns, wires to PlayerController" --> Rig
    Zoo -- "health → DeathScreen" --> Death["DeathScreen"]
    Zoo -- "revives after delay" --> Dummy["TrainingDummy<br/>(Human, no controller)"]
    Pickup["WeaponPickup<br/>(sword)"] -- "equip on touch" --> Player
    Grass["GrassField<br/>(one mesh, density + trample maps)"] -. "creatures trample<br/>(grass_trampler group)" .-> Player
    Zoo -- "places" --> Hog["Warthog<br/>(Creature, no controller)"]
    Frames["SpriteFrames .tres<br/>(tools/build_character_frames.gd)"] --> Sprite
```

### Creature

`entities/creature/creature.gd` + `creature.tscn` · `CharacterBody3D`

- Components: Health, Stamina, StatusEffects, Hurtbox (layer 3), Movement,
  Facing, DirectionalSprite with one `Body` layer, and a capsule (0.3 × 1 m;
  scenes that inherit it swap the shapes).
- Each physics step asks `controller` for move input, aim and view yaw;
  moves; faces the aim (or the walking direction); runs the
  `_update_actions(delta)` hook; picks the sprite state hurt > walk > idle,
  falling back to idle when the art lacks a state. No controller = stands
  still. Dead creatures stop and play `death`; `revive()` brings them back.
- Hits: the hurt animation for `hurt_duration` if the art has one,
  otherwise a `hurt_flash_color` tint through `DirectionalSprite.flash()`.
- `apply_data()` pushes `CreatureData` into the components (vitals, speed,
  pixel size, sprite offset, shadow mode) and `_apply_frames()` puts
  `sprite_frames` on the Body layer.
- Every creature joins the `grass_trampler` group.

### CreatureData

`entities/creature/creature_data.gd` · `Resource`

- `display_name`, `walk_speed` (3.5 m/s), `acceleration_time` (0.1 s),
  `max_health`, `max_stamina`, `stamina_regen_per_second`, `sprite_frames`,
  `sprite_pixel_size` (0.06), `sprite_offset` ((0, 12): feet 12 px below
  the frame centre), `shadow_mode`, `hurt_duration` (0.25 s),
  `hurt_flash_color`.

### Warthog

`entities/creatures/warthog/warthog.tscn` (inherits `creature.tscn`) +
`warthog_data.tres`

- 80 health, 60 stamina, 4 m/s, sphere collision and hurtbox (0.4 m).
  No brain yet: the controller slot is empty, so it stands still, flashes
  red when hit, and plays its death animation when killed (it stays dead).
  In the `animal` group.
- Art: `assets/creatures/warthog/sheets/{idle,walk,attack,death}.png`,
  64×64 frames, rows down, left, right, up. The current sheets are
  placeholders drawn by `tools/generate_warthog_placeholder.gd`; drop the
  real sheets (Admurin's Top-Down Mobs: Warhog) over them and run
  `tools/build_creature_frames.gd` to rebuild
  `frames/warthog.tres`. If the pack orders its rows differently, change
  `ROW_VIEWS` in that tool.

### Human

`entities/human/human.tscn` + `human.gd` · extends `Creature`

- Adds Hitbox, Weapon (fists when nothing is equipped), MeleeAttack and
  FacingIndicator, with layered sprites (Shadow, SwordBack, Body,
  SwordFront, Head, Swing, Red) and a capsule (0.25 × 1.3 m).
- `_update_actions` feeds the controller's attack button to
  MeleeAttackComponent; the sprite state becomes attack > hurt > walk >
  idle. Sets without attack art (unarmed) keep walking or idling while they
  swing.
- The sprite set follows the equipped weapon: `apply_sprite_set(set)` loads
  `<frames_path>/<set>_<layer>.tres` into every layer (node `SwordFront` →
  `sword_front`); layers with no file are emptied and hidden.
- `revive()` also cancels any attack.

### HumanData

`entities/human/human_data.gd` · extends `CreatureData`

- Everything in CreatureData plus `show_facing_indicator` and
  `frames_path` (folder of `<set>_<layer>.tres`).
- `entities/human/generic_human.tres` (ring off) and
  `entities/player/player_data.tres` (ring on).

### EntityController and PlayerController

`components/control/`

- `EntityController` (`Node`, was HumanController): the brain slot of every
  Creature. `get_move_input()` (x right,
  y down the screen, 0..1), `get_aim()` (ground direction to face, or null
  to face where it walks) and `get_view_yaw()`. The base class stands still
  with no aim. `is_attack_held()` reports the attack button (tap = light,
  hold = heavy; MeleeAttackComponent decides). `move_override`,
  `aim_override` and `attack_override` drive any controller from tests or
  scripts.
- `PlayerController`: reads `move_left/right/forward/back` (WASD, left stick)
  and uses its `camera_rig`'s snapped yaw. Aim comes from whichever device
  was used last: the right stick (`aim_*`, past `stick_deadzone` 0.3,
  camera-relative like movement) or the mouse (the point under the cursor on
  the ground plane at the body's height, via static `aim_from_screen`).
  Until either is touched the player faces where they walk. Attack is the
  `attack` action (left mouse button, right trigger).
- AI controllers for NPCs, enemies and animals plug into the same slot.

### Player

`entities/player/player.tscn`: an inherited scene of `human.tscn` that adds
the PlayerController child, `player_data.tres` and the `player` group.
Nothing else is player-specific.

### World conventions

- North is -Z (Godot forward). `FacingComponent.Direction` counts 90-degree
  yaw steps counter-clockwise from above: NORTH=0, WEST=1, SOUTH=2, EAST=3.
- Camera yaw 0 looks north. Input (x right, y down the screen) rotated by the
  camera yaw gives the world direction, so W is always up the screen.
- Sprite view = facing minus camera yaw steps: BACK (up), LEFT, FRONT
  (down), RIGHT. Q/E turns the camera, the frames flip, the character does
  not turn.

### MovementComponent

`components/movement/movement_component.gd` · `Node`

- `move(input, camera_yaw, delta)` moves its `body` (CharacterBody3D) and
  returns the world direction. `input_to_world()` and `compute_velocity()`
  are pure for tests.
- `walk_speed` 3.5 m/s, `acceleration_time` 0.1 s to reach speed or stop,
  gravity when airborne. Exhausted stamina multiplies speed by 0.4.
- Signals `started_moving`, `stopped_moving`; `is_moving`,
  `move_direction`.
- `walk_speed` and `acceleration_time` are set from HumanData.

### FacingComponent

`components/facing/facing_component.gd` · `Node`

- `facing` (4 directions) for sprites, `aim_vector` (exact) for the ring and
  later attack aiming. The Human points it at the controller's aim when
  there is one (mouse, right stick, an NPC's target), otherwise along the
  walking direction, so the sprite snaps to the 4-way direction nearest the
  aim while the ring nub follows it exactly. `face_towards(vector)` snaps to the nearest direction;
  exact diagonals keep the current one. `locked` blocks turning (during a
  swing, later).
- Static helpers: `snap`, `view_from`, `direction_to_vector`, `yaw_of`.

### DirectionalSprite

`components/visuals/directional_sprite.gd` · `Node3D`

- Each AnimatedSprite3D child is a layer. Every frame it plays
  `"<state>_<view>"` (e.g. `walk_left`) on all layers, keeping frames in
  sync, and hides layers that lack that animation (sword swing while
  walking). View comes from `facing` and the active camera's yaw.
- `set_state(state, speed)`: a new state restarts from frame 0 (so a swing
  always starts at its wind-up); a camera turn keeps the frame. `speed`
  sets every layer's `speed_scale` (heavy wind-ups play slowly). One-shot
  animations (attack, hurt, death) are not looped. `has_state(state)` tells
  callers whether any layer has art for it.
- Layers, back to front: Shadow, SwordBack, Body, SwordFront, Head, Swing,
  Red (blood on hurt and death).
- Shadows: `shadow_mode` (set from `HumanData.shadow_mode`). `CAST`
  (default): real shadows cut out of the sprite's opaque pixels, drawn blob
  hidden. `BLOB`: only the drawn blob under the feet. `BOTH`.
- How casting works: visible layers are always plain transparent sprites
  (drawn back to front by `render_priority`) and never cast. Each layer has
  a hidden child twin, `ShadowCaster`, with the same frames, a discard alpha
  cut and `SHADOWS_ONLY`, synced to the layer's animation and frame on every
  refresh. The twin never draws in the colour pass, so it cannot hide or
  z-fight the layers. (Casting from the visible layers with the opaque
  pre-pass cut made coplanar layers hide each other: the sword in the hand
  facing right vanished.) In the shadow pass the Y-billboard turns to face
  the sun, so shadows never go edge-on. Needs a light with shadows on.
- `flash(color, duration)` tints every layer (hit feedback for art without
  a hurt animation); `stop_flash()`, `is_flashing()`.
- Layer settings: Y billboard, nearest filter, `pixel_size` from
  `HumanData.sprite_pixel_size` (0.06, about 1.3 m tall, crates are 1 m),
  `offset` (0, 12) puts the feet on the ground, `render_priority` orders
  the layers.
- Foreshortening: a Y billboard stays upright, so a camera pitched down by
  p sees it squashed to cos(p). Each frame the node's Y scale is set to
  1/cos(p) (scaled by `foreshortening_compensation`, 0 to 1, default 1) so
  the art keeps its drawn proportions at any pitch. Feet stay on the ground
  because the node's origin is at the feet.

### FacingIndicator

`components/visuals/facing_indicator.gd` · `Node3D`

- Builds a thin ground ring (radius 0.45 m) and a triangular nub that points
  along `FacingComponent.aim_vector`.

### CameraRig

`entities/camera/camera_rig.tscn` · `Node3D` > Pitch > Camera3D

- Follows `target` with lag (`follow_speed` 8), perspective, pitched 35
  degrees down (`pitch_degrees`), looking at 0.7 m above the target
  (`look_height`). Q/E (D-pad left/right) rotate 90 degrees with a 0.2 s ease;
  mouse wheel (D-pad up/down) zooms 6 to 14 m with easing.
- `get_target_yaw()` is the snapped yaw movement uses, so controls flip at
  the press, not halfway through the ease.
- The ease runs on `current_yaw`, an unwrapped float, never on a value read
  back from `rotation.y`: the transform wraps that into -180..180, so easing
  from 270 to 360 used to sweep the long way round through 0.

### Zoo spawn

- `world/zoo/zoo.gd` (`Zoo`) instantiates the player and camera rig at
  `%PlayerSpawn`, gives the rig to the PlayerController and points the
  DeathScreen at the player's health.
- The player starts with fists. A sword `WeaponPickup` lies 2 m north of the
  spawn and a `%TrainingDummy` (a Human with `training_dummy_data.tres`,
  150 health, no controller) stands 5 m north. The dummy revives
  `dummy_respawn_delay` (3 s) after dying.

### Character art

`assets/characters/generic_human/`

- `sheets/<set>_<anim>_<layer>.png`: 64×64 frames, rows down, left, right,
  up. Sets `unarmed`, `sword`. Animations idle (12 frames), walk (6), run
  (8), hurt (5), death (7); idle facing up has only 4, and for the sword set attack, walk_attack,
  run_attack (8). Layers shadow, sword_back, body, sword_front, head, swing,
  red (hit flash).
- `frames/<set>_<layer>.tres`: SpriteFrames built by
  `tools/build_character_frames.gd` (rerun after changing sheets). Rows can
  be shorter than their sheet (idle facing up has 4 drawn frames of 12), so
  the builder keeps, per row, only the columns that are drawn in at least
  one layer of that set and animation. Every layer of a set keeps the same
  frame counts, and no frame is blank. Blank frames used to make the
  character vanish when it faced away from the camera.
- `previews/`: the pack's composited sheets, ignored by Godot
  (`.gdignore`), for reference only.
- Imports keep pixels crisp: lossless, no 3D VRAM compression.

## Scene flow and UI

```mermaid
flowchart LR
    Main["MainMenu<br/>(main scene)"] -- "start_game_pressed" --> Router
    Main -- "exit_game_pressed" --> Router
    Select["MapSelect<br/>(buttons from MapCatalog)"] -- "map_selected(MapData)" --> Router
    Select -- "back_pressed / ui_cancel" --> Router
    Router{{"SceneRouter (autoload)"}}
    Router -- goto_map_select --> Select
    Router -- "goto_map(game_zoo.tres)" --> Zoo
    Router -- "goto_main_menu" --> Main
    Router -- quit_game --> Quit(["Quit"])
    subgraph Zoo["Zoo scene (world/zoo/zoo.tscn)"]
        Pause["PauseMenu (CanvasLayer)<br/>Esc / Start"]
        Death["DeathScreen (CanvasLayer)"]
        Death -- "disables while shown" --> Pause
    end
    Pause -- "main_menu_pressed / exit_game_pressed" --> Router
    Death -- "retry_pressed → reload_current_map<br/>main_menu_pressed" --> Router
    PlayerHealth["Player HealthComponent (later)"] -. died .-> Death
    Catalog["MapCatalog → MapData[]"] --> Select
```

Menus never change scenes themselves. They emit signals, and when their
`use_router` export is on (the default) `_ready()` connects those signals to
`SceneRouter`. Tests turn `use_router` off or set
`SceneRouter.navigation_enabled = false`.

### Hit flow

1. `WeaponComponent.perform_attack(kind)` checks the stamina cost (doubled
   without the weapon's skill), spends it, and builds a `HitData` from the
   equipped `WeaponData` (or `unarmed` fists).
2. Each `ItemAbility` on the weapon gets `modify_hit(hit)`; the bleed ability
   appends its `BleedEffectData` to `hit.status_effects`.
0. `MeleeAttackComponent` turns the attack button into a light (tap) or
   heavy (hold) attack, locks facing, and at the strike moment calls
   `perform_attack` and then `HitboxComponent.strike` along the locked aim.
3. `HitboxComponent` finds every hurtbox within `hit_radius` and
   `hit_arc_degrees` of the aim (several at once, never its own) and calls
   `HurtboxComponent.receive_hit(hit)` on each.
4. The hurtbox resolves armor with `DamageCalculator`, sends the result to
   `HealthComponent.take_damage`, applies status effects, and emits
   `knocked_back`, `stunned` and `hit_received`.

## Planned: ground slash effect (design only, not built)

**Problem.** The swing swoosh is the `Swing` sprite layer: a billboard
standing in the sprite's plane. Seen from 35° above it doesn't line up with
the swing, and its lower part sinks into the ground.

**Goal.** Every human sword attack (player or NPC, any weapon with slash
data) draws its swoosh flat on the ground. The swoosh covers the area the
hitbox actually tests (`hit_radius`, `hit_arc_degrees`), turned to the
locked attack aim, so what you see is what can hit.

### Pieces

- `SlashEffectData` (`items/weapons/slash_effect_data.gd`, `Resource`),
  referenced from `WeaponData.slash_effect`; null means no swoosh (fists,
  bites):
  - look: `color`, `inner_radius` (about 0.3 m, so it starts in front of
    the body), `band_width` (thickness of the bright edge), optional
    `texture` (pixel art strip); and
  - timing: `sweep_lead` (seconds the sweep starts before the strike),
    `sweep_time`, `fade_time`; and
  - heavy overrides: `heavy_width_scale`, `heavy_color`,
    `heavy_sweep_time`, and `heavy_telegraph`, a faint outline of the
    hit area during the wind-up.
- `SlashEffectComponent` (`components/visuals/slash_effect_component.gd`,
  `Node3D` at the feet), in `human.tscn` so every Human has it. It exports
  `attack` (MeleeAttackComponent), `weapon` and `facing`, and draws only;
  it never decides hits.
- `slash_effect.gdshader`: unshaded, alpha blend, no depth writes.
- The swoosh mesh: a flat ring sector (annulus slice) in XZ, from
  `inner_radius` to `hit_radius` over `hit_arc_degrees`, built once per
  weapon shape and cached. It is turned to `FacingComponent.yaw_of(aim)`.

### Driving it from the attack

- `attack_started(kind)` (exists): read the locked `aim_vector` and the
  active weapon's radius, arc and slash data, then place and turn the
  mesh. Heavy with a telegraph: show the faint outline for the wind-up.
- One new signal on MeleeAttackComponent, `strike_in(seconds)`, sent when
  the wind-up length is known (light: `light_strike_time`; heavy:
  `heavy_windup`, slowed when exhausted). The sweep starts `sweep_lead`
  before the strike, so the edge crosses the aim line on the strike frame.
- `struck(kind, targets)` (exists): make sure the sweep is at least half
  done, then fade. Later hook: a short flash where a target was hit.
- `attack_finished` / `cancel()` (death, weapon swap): drop the effect
  at once.
- The shader gets one `progress` uniform (0 to 1). It draws the swept part
  of the sector with a bright leading edge and a fading tail, from one arc
  edge to the other. The direction is a data flag; see question 1.

### Light vs heavy

- Light: a thin, quick sweep (about 0.15 s) along the outer edge, then a
  short fade.
- Heavy: an optional telegraph outline during the wind-up (useful later for
  reading enemy heavies), then a wider, brighter, slightly slower sweep.
  The sprite keeps the slowed swing animation it uses now.

### Rendering on the ground

- Lift the mesh 2 to 3 cm above the ground, with no depth writes and a
  small positive `render_priority`, so it can't z-fight the ground or the
  grass.
- Grass tufts stand up through it, so the swoosh reads as cutting through
  the grass. If that looks too busy, the option is to stamp the trample
  map along the arc on the strike (`GrassField.stamp_trample`), which
  flattens the grass the blade passed through.
- Pixel-art look: the shader snaps its local position to the sprite pixel
  grid (0.06 m) and uses nearest filtering, so the arc edge steps in whole
  pixels like the grass and characters.
- Not a Godot `Decal`: decals don't exist in the Compatibility renderer and
  would also project onto grass blades.
- The `Swing` sprite layer is hidden when the weapon has slash data; see
  question 3.

### Tests

- Mesh: every vertex lies between the inner radius and `hit_radius`, and
  within ±arc/2 of forward; the vertex count matches the segment setting.
- Placement: after `attack_started`, the yaw equals the locked aim and the
  height is the lift; aiming somewhere else mid-swing doesn't move it.
- Timing: with fake signals and stepped time, `progress` is 0 before the
  lead, about 0.5 at the strike and 1 after the sweep; hidden after the
  fade.
- Light vs heavy use their own widths and times; the heavy telegraph shows
  only during the wind-up.
- A cancelled attack hides it at once.
- A weapon without slash data (fists) shows nothing.
- An NPC Human attacking (driven through `attack_override`) shows the
  same effect, proving it is not player-only.
- Integration: the player swings at the training dummy and the swoosh
  sector covers the dummy's position exactly when the hitbox reports a
  hit. Screenshot checks from all four camera rotations.

### Questions for Justin

1. Sweep direction: always right to left (right-handed swing), alternate
   between swings, or follow the art?
2. Style: plain white or pale arc, or tinted per weapon (a bleed sword with
   a red tint)?
3. Drop the in-sprite `Swing` layer once the ground swoosh exists, or keep
   both?
4. Show a ground telegraph during heavy wind-ups (for everyone, or only
   enemies)?
5. Should a swing flatten the grass it passes through?

## Folder layout

```
res://
  addons/gdUnit4/      test framework
  autoload/            scene_router.gd (SceneRouter)
  components/          reusable entity components (one folder each)
    damage/  health/  hurtbox/  stamina/  status_effects/  weapon/
  components/          ... plus attack/, control/, facing/, hitbox/, movement/, visuals/
  entities/            creature/, human/, player/, camera/, creatures/warthog/
  assets/creatures/    warthog/ (sheets, frames)
  assets/characters/   generic_human/ (sheets, frames, previews)
  items/               item_data.gd, abilities/, weapons/, consumables/
  ui/menus/            main_menu/, map_select/, pause_menu/, death_screen/
  world/maps/          map_data.gd, map_catalog.gd, game_zoo.tres, map_catalog.tres
  world/zoo/           zoo.tscn (placeholder), training_dummy_data.tres
  world/grass/         grass_field.gd, grass.gdshader
  world/pickups/       weapon_pickup.tscn
  assets/
  tests/unit/  tests/integration/  tests/e2e/
  tools/               run_tests.sh, Resource generators, configure_project.gd
  docs/architecture.md
```

Naming follows the Godot GDScript style guide: `snake_case` files and
functions, `PascalCase` classes and nodes, `CONSTANT_CASE` constants,
past-tense signals.

## Components

### HealthComponent

`components/health/health_component.gd` · `Node`

- Holds `current_health` out of `max_health`. Takes final damage only (armor
  is already resolved by the hurtbox).
- `take_damage(amount) -> float`, `heal(amount) -> float`, `reset()`,
  `is_dead()`, `get_health_ratio()`.
- **Lasting injury:** when a hit leaves the owner alive but below
  `injury_threshold` (default 50%) of max, `injury_ratio` (default 5%) of
  that hit's damage becomes lasting injury, capped at `max_injury_ratio`
  (default 20%) of max. Healing can't go above `max_health - lasting_injury`
  until `cure_injury()` is called (special item or healer NPC). The exact
  formula is a first guess to tune in play.
- Signals: `health_changed`, `damage_taken`, `healed`,
  `lasting_injury_changed`, `died` (once).
- Dead entities can't be healed; `reset()` brings them back (zoo resets).

### StaminaComponent

`components/stamina/stamina_component.gd` · `Node`

- `try_spend(cost) -> bool` for optional actions (attack, dodge, parry): only
  spends if the full cost is there and the owner isn't exhausted.
- `drain(amount) -> float` for forced costs (a hit blocked by a shield):
  takes what it can and returns the uncovered part, so a shield block with no
  stamina can turn the rest into health damage.
- Regenerates `regen_per_second × regen_multiplier` after `regen_delay`
  seconds without spending. `regen_multiplier` is the hook for food.
- **Exhausted:** reaching 0 emits `exhausted`; the owner stays exhausted until
  stamina climbs back to `recover_threshold` (25%), then `recovered`. While
  exhausted, `get_move_multiplier()`, `get_attack_speed_multiplier()` and
  `get_damage_multiplier()` return the slow/weak penalties. Movement and
  attacks read these.
- `tick(delta)` runs in `_physics_process`; tests call it directly.

### Damage model

`components/damage/`

- `DamageType.Kind`: `NORMAL` (fists, swords, daggers), `PIERCE` (spears),
  `BLUNT` (maces, after v0). Used by melee now and by ranged and magic later.
- `HitData` (`RefCounted`): amount, damage type, armor penetration, stun
  duration, knockback, heavy flag, status effects, source node. One per hit.
- `DamageCalculator.resolve(hit, armor)`: flat armor reduction minus
  penetration, never below zero. Pierce weapons set high penetration, blunt
  weapons lower penetration plus a stun. The single place to change the
  formula when armor arrives.

### Status effects

`components/status_effects/`

- `StatusEffectData` (abstract `Resource`): shared tuning with an `id`
  (`&"bleed"`). `create_instance(potency)` makes a runtime `StatusEffect`.
- `StatusEffect` (abstract `RefCounted`): one active stack on one target;
  implements `tick(delta, target)` and `is_finished()`.
- `BleedEffectData` / `BleedEffect`: `damage_per_second` until
  `total_damage` is dealt, then it wears off. Potions don't remove it.
- `StatusEffectComponent` (`Node`): holds active effects and ticks them.
  Each `apply()` adds a new stack, so bleeds stack. `resistances` maps
  effect id to 0..1 (armor that resists bleed will fill this); it scales the
  stack's potency, and 1.0 makes the owner immune. Refuses effects on a dead
  owner and clears all effects on `died`.
- To add an effect: subclass both `StatusEffectData` and `StatusEffect`.
  Nothing else changes.

### Items and abilities

`items/item_data.gd`, `items/abilities/`

- `ItemData` (`Resource`): id, name, description, icon, weight, stacking,
  and `abilities: Array[ItemAbility]`. Base for every item.
- `ItemAbility` (`Resource`): hooks a system calls on the item. Only
  `modify_hit(hit)` exists now; add hooks (`on_equipped`, `on_consumed`) as
  systems need them.
- `ApplyStatusOnHitAbility`: adds its `effect` to every hit.

### WeaponData

`items/weapons/weapon_data.gd` · extends `ItemData`

- Damage: `base_damage`, `damage_type`, `armor_penetration`,
  `heavy_damage_multiplier`, light/heavy stun and knockback, `hit_radius`.
- Stamina: light/heavy cost, `unskilled_stamina_multiplier` (default 2×),
  `required_skill` (empty means anyone is skilled, as with fists).
- Swing shape: `hit_arc_degrees` (120 for the sword, 90 fists and dagger, 60
  spear).
- Timing: `light_strike_time` (press to strike, 0.14 s for the sword),
  `light_recovery`, `heavy_windup` (0.6 s), `heavy_recovery`.
- Visuals: `sprite_set` (`unarmed`, `sword`; dagger and spear borrow the
  sword art until theirs exists).
- Parry: `parry_mode` (`PERFECT_ONLY` for fists),
  `parry_window`, `perfect_parry_window`. Parry logic itself isn't built yet.
- v0 weapons in `items/weapons/`: `fists.tres`, `generic_sword.tres`
  (bleed), `generic_dagger.tres` (bleed), `generic_spear.tres` (pierce).
  Numbers are placeholders to tune. `tools/generate_v0_weapons.gd` created
  them; edit them in the Inspector from now on.

### WeaponComponent

`components/weapon/weapon_component.gd` · `Node`

- Holds the equipped `weapon` and an `unarmed` fallback. `equip()`,
  `unequip()`, `weapon_changed`.
- `get_stamina_cost(kind)` applies the unskilled multiplier using
  `known_skills` (placeholder until skills exist).
- `build_hit(kind)` makes a `HitData` and runs every ability's
  `modify_hit`. `perform_attack(kind)` also pays stamina; an attack the
  wielder can't afford still goes out, drains the rest of the stamina and
  hits for the exhausted damage multiplier.
- Doesn't find targets or play animations. Dual wielding will be two
  WeaponComponents (main hand and off hand).

### MeleeAttackComponent

`components/attack/melee_attack_component.gd` · `Node`

- `update(held, delta)` each physics step. Phases: READY → CHARGING (button
  down) → WINDUP → RECOVERY → READY.
- Release before `hold_threshold` (0.2 s) = light: wind-up of
  `light_strike_time`, thrown almost at once. Still held at the threshold =
  heavy: wind-up of `heavy_windup`, then it lands even if released. One
  press, one attack; holding through recovery does not repeat. No combos.
- Facing is locked from the start of the wind-up to the end of recovery
  (move but not turn), and the strike uses the locked `aim_vector`.
- At the strike: `WeaponComponent.perform_attack` (pays stamina), then
  `HitboxComponent.strike`. Exhausted wielders swing slower
  (`StaminaComponent.get_attack_speed_multiplier`).
- `get_animation_speed()`: the heavy wind-up stretches the opening frames
  of the light swing (`light_strike_time / heavy_windup`), so heavy reuses
  the light animation with different timing.
- Signals `attack_started(kind)`, `struck(kind, targets)`,
  `attack_finished`. `cancel()` drops the attack (death, weapon swap).

### HitboxComponent

`components/hitbox/hitbox_component.gd` · `Node3D` (at 0.65 m, chest height)

- `strike(hit, direction, radius, arc_degrees)`: a one-off sphere query
  against physics layer 3 (`hurtboxes`), keeps hurtboxes whose origin is in
  the front arc, skips `own_hurtbox`, nearest first, and calls
  `receive_hit` on each. Emits `hit_landed(target, damage)`.
- No lingering Area3D: the query runs only at the strike moment, so tests
  and timing stay simple. Static `is_in_arc` is the arc test.

### HurtboxComponent

`components/hurtbox/hurtbox_component.gd` · `Area3D` on layer 3
(`hurtboxes`), mask 0, not monitoring

- `receive_hit(hit) -> float`: armor via `DamageCalculator`, damage to
  `health`, effects to `status_effects`, then `knocked_back`, `stunned`,
  `hit_received` signals. Dead owners ignore hits.
- `armor` is a flat placeholder until equipment supplies it. Block and parry
  will intercept here before damage is applied.

## UI and scenes

Placeholder styling everywhere (default Godot theme, flat colour
backgrounds); the look gets decided after v0. Every menu focuses its first
button so keyboard and gamepad work without a mouse.

### SceneRouter (autoload)

`autoload/scene_router.gd`

- `goto_main_menu()`, `goto_map_select()`, `goto_map(map)`,
  `reload_current_map()`, `quit_game()`. Each scene change unpauses the tree
  and emits `scene_change_requested(path)`.
- Remembers `current_map` so Retry reloads the right map (dying in the zoo
  resets the map). Going to the main menu forgets it.
- `navigation_enabled = false` records `last_requested_path` without loading
  anything, for tests.

### MapData and MapCatalog

`world/maps/`

- `MapData` (`Resource`): id, display name, description, `scene_path`,
  optional preview texture.
- `MapCatalog` (`Resource`): ordered `maps` list. `map_catalog.tres` holds
  `game_zoo.tres` only. Add a map by adding a Resource, no code.

### MainMenu

`ui/menus/main_menu/` · `Control`, the project's main scene

- Title, Start Game, Exit Game. Signals `start_game_pressed`,
  `exit_game_pressed` → router goes to map select / quits.

### MapSelect

`ui/menus/map_select/` · `Control`

- Builds one button per `MapData` in `catalog` (tooltip = description), then
  Back. `map_selected(map)` → `SceneRouter.goto_map`; Back or `ui_cancel` →
  main menu.

### PauseMenu

`ui/menus/pause_menu/` · `CanvasLayer` (layer 10, process mode Always)

- The `pause` input action (Esc, gamepad Start) toggles it. Opening pauses the
  scene tree; Resume closes and unpauses. Main Menu and Exit Game go through
  the router.
- `can_pause` lets another overlay block it (the death screen does; the
  inventory will too, since it also pauses).

### DeathScreen

`ui/menus/death_screen/` · `CanvasLayer` (layer 20, process mode Always)

- Set `health` to the player's `HealthComponent` and it shows on `died`
  (or call `show_screen()`). Pauses the tree, closes and disables
  `pause_menu`. Retry → `SceneRouter.reload_current_map()`; Main Menu →
  main menu.

### Zoo scene (placeholder)

`world/zoo/zoo.tscn`

- 40×40 ground with collision, sun, sky, four crates for reference,
  `%PlayerSpawn`, a controls hint label, and instances of PauseMenu and
  DeathScreen (wired together). `zoo.gd` spawns the player and camera rig.
- A sword pickup, a training dummy (see Zoo spawn) and `%Warthog` at (-4, 0, -6).
- Zones and enemy AI come later.

### GrassField

`world/grass/grass_field.gd` (`MeshInstance3D`) + `grass.gdshader`

Pixel-art grass over the whole zoo floor (40×40 m, about 9,600 tufts),
after the Goblington devlog. The confirmed ideas are one mesh, a few data
images and whole-pixel bending. The details are inferred and adjustable.

- One mesh, four corners on one point: each tuft is a quad whose 4
  vertices sit on its root. COLOR holds a density rank (r), an atlas variant
  (g) and height jitter (b). The vertex shader spreads the corners
  sideways along the camera's right vector and upward, so tufts always face
  the camera at any Q/E rotation. Heights get the same 1/cos(pitch) stretch
  as the characters.
- Density map (R8, `map_resolution` 2 texels per metre): 6 levels (0,
  1/5 ... 1) from `base_density` and noise `patchiness`. A tuft shows when
  its rank is below the density; otherwise its quad collapses to nothing.
  Nodes in the `grass_blocker` group (the crates) clear it under their box
  shapes. `clear_area()` does it by hand.
- Trample map (R8): every `trample_interval`, nodes in the
  `grass_trampler` group (every Human joins it) stamp a `trample_radius`
  disc. Stamped grass is shorter and leans; it stands back up over
  `trample_recovery_time` (1.5 s).
- Wind: a seamless noise texture scrolls across the field and sways the
  tops. The root and every offset are rounded to the sprite pixel grid
  (`pixel_size` 0.06, the characters' size), so blades move a whole pixel
  at a time.
- `custom_aabb` is set large: with every corner on the ground, the engine's
  own bounds would be flat and the grass would be culled at screen edges
  (the devlog's invisible grass bug).
- Lit like the flat ground beneath it (normal straight up, both faces),
  receives shadows, casts none. Tufts come from a generated 4-variant
  placeholder atlas (8×10 px each) until there is real art in
  `blade_atlas`.
- Not built yet: the path map (long-term wear that ages daily), snow, tall
  grass and hedges.

### WeaponPickup

`world/pickups/weapon_pickup.tscn` · `Area3D` (mask: bodies)

- A living Human touching it equips `weapon` and the pickup frees itself
  (`picked_up(by, weapon)`). Placeholder look: a spinning grey blade built
  in code and a name label.

## Input actions

Set in `project.godot` by `tools/configure_project.gd`:

- `pause`: Esc, gamepad Start.
- `move_forward/back/left/right`: WASD, left stick.
- `aim_up/down/left/right`: right stick (the mouse aims without an action).
- `attack`: left mouse button, right trigger. Tap = light, hold = heavy.
- `camera_rotate_left/right`: Q/E, D-pad left/right.
- `zoom_in/out`: mouse wheel, D-pad up/down.
- Built-in `ui_*` actions drive menu navigation.

Physics layers: 1 `world` (ground, crates, bodies), 3 `hurtboxes`.

## Tests

- `tests/unit/components/`: one suite per component.
- `tests/integration/melee_hit_pipeline_test.gd`: attacker and target built
  from real components; sword hit plus bleed, spear vs armor, attacking
  until death.
- `tests/unit/ui/`: router, main menu, map select, pause menu, death screen.
- `tests/integration/zoo_scene_test.gd`: zoo scene wiring and pausing.
- `tests/unit/components/` also covers facing, movement and the directional
  sprite and controllers; `tests/unit/entities/` covers the camera rig and
  the Human as an NPC and as the player; `tests/unit/tools/`.
- `tests/integration/player_in_zoo_test.gd`: spawn, camera-relative walking,
  facing, aim, picking up the sword, hitting the training dummy and its
  revival, killing the warthog, death screen.
- `tests/unit/components/` also has the hitbox (arc, reach, layers, own
  hurtbox) and melee attack (tap/hold, locking, stamina, exhaustion,
  cancel); `tests/unit/entities/warthog_test.gd` (a Creature without a
  brain: data, frames, standing still, hit flash, death, any controller can
  drive it); `tests/unit/world/` the weapon pickup and the grass field (mesh layout,
  bounds, density levels, blockers, trampling and recovery).
- `tests/e2e/menu_flow_test.gd`: main menu → map select → zoo, following the
  router's requests with real scenes.
- Run: `GODOT_BIN=/path/to/godot tools/run_tests.sh` (or the gdUnit4 panel in
  the editor).

## Next components (planned order)

0. HUD (health and stamina circles) and an AI controller so a generic
   human enemy can use the Human scene.
1. Ground slash effect (planned above), then hit feel: knockback and stun reactions (the hurtbox already emits them),
   screen shake and a hit pause on heavy impacts; walk_attack art while
   moving.
2. Block and parry: shield full block with stamina drain, weapon/fist parry
   windows, parry stun.
3. Dodge (sidestep) with weight-based distance.
4. Wolf bite as a natural-weapon `WeaponData` with bleed.
5. Inventory and equipment slots, consumables (potions, food).
6. Vision, hearing and AI components for enemies.
