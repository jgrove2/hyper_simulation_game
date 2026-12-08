# Architecture

Living document. Update the diagram and the component notes with every
component that is added or changed.

Engine: Godot 4.6 (GDScript; tested on 4.6.3). Tests: gdUnit4 6.2.3 (`addons/gdUnit4`).

## Principles

- **Small reusable components.** Every entity (player, wolf, void creature) is a
  scene root with component nodes as children. Player and enemies share the
  exact same health, stamina, damage and combat components. Enemies
  add vision, hearing and AI components on top.
- **Data in Resources.** Weapons, items and abilities are
  `Resource` files (`.tres`) edited in the Inspector. Runtime state lives in
  components or `RefCounted` instances, never in the shared Resource.
- **Modular items.** An item holds a list of `ItemAbility` Resources.
  New on-hit or on-use behaviour is an ability in that list, not a
  subclass. (On-hit modifiers such as bleed are left out for now.)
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
        WeaponData -- extends --> ItemData
        ItemData -- "abilities[]" --> ItemAbility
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
        Hitbox["HitboxComponent<br/>swept blade (tracked),<br/>radius + arc (fallback)"]
        Attack -- "perform_attack when the<br/>active frames begin" --> Weapon
        Attack -- "begin_swing(hit) / end_swing" --> Hitbox
        Weapon -- "spends / drains" --> StaminaA
    end

    subgraph Target["Any receiving entity"]
        Hurtbox["HurtboxComponent (Area3D)"]
        Health["HealthComponent"]
        Hurtbox -- "final damage" --> Health
    end

    WeaponData -- equipped in --> Weapon
    Weapon -- "build_hit / perform_attack<br/>(abilities modify hit)" --> HitData
    Hitbox -- "receive_hit (each body the blade touches,<br/>with contact point)" --> Hurtbox
    Hurtbox -- uses --> Calc

    Hurtbox -. "stunned / knocked_back" .-> Later["Movement, AI (later)"]
    Health -. "health_changed / died" .-> HUD["HUD (later)"]
    StaminaA -. "stamina_changed / exhausted" .-> HUD
```

Dashed arrows are signals to systems that are not built yet.

## Creatures: void creatures and animals

Every living thing is a `Creature`: the same health, stamina, status
effect, hurtbox, movement, facing and visual bindings, plus a brain slot
(`EntityController`). A `VoidCreature` is a Creature that also carries a
weapon, a hitbox and a melee attack, drawn by a `PixelModel` (a rigged 3D
model rendered as live pixel art). The player is not special: it is a
VoidCreature. Every humanoid, player or NPC, is the one shared `Character`
scene: a VoidCreature with a bag, gear and a brain, made into someone by a
`CharacterData` Resource (body, look, gear, brain). Wolves and deer use
`Creature` with a `PixelModel` and their own `CreatureData`. Deer also
plug a wildlife controller into the brain slot.

```mermaid
flowchart TB
    Creature["Creature (creature.gd / creature.tscn)<br/>Health, Stamina, Hurtbox,<br/>Movement, Facing, visual slot"]
    CData["CreatureData (.tres)<br/>speed, vitals, pixel size,<br/>hurt flash"]
    VData["VoidData<br/>+ facing ring, model_scene"]
    Void2["VoidCreature (void_creature.gd / .tscn)<br/>+ Weapon, Hitbox, MeleeAttack,<br/>FacingIndicator, PixelModel"]
    Wolf["Wolf (wolf.tscn)<br/>Creature, Bite, PixelModel"]
    Brain{{"EntityController (slot)"}}
    VData -- extends --> CData
    Void2 -- extends --> Creature
    Wolf -- "instance of" --> Creature
    CData -- apply_data --> Creature
    Brain -- "move / aim / attack / view yaw" --> Creature
    PC2["PlayerController"] -- is a --> Brain
    AI2["NpcController"] -- is a --> Brain
    AI3["SkittishAnimalController"] -- is a --> Brain
    AI4["WolfController"] -- is a --> Brain
```

```mermaid
flowchart TB
    subgraph Void["VoidCreature (CharacterBody3D, entities/void_creature/void_creature.tscn)"]
        Glue["void_creature.gd (per physics step)"]
        Move["MovementComponent<br/>camera-relative"]
        Face["FacingComponent<br/>N/W/S/E + aim vector"]
        Model["PixelModel<br/>rigged .glb → low-res capture<br/>→ outlined quad; turns to aim"]
        Ring["FacingIndicator<br/>ring + nub (data toggles)"]
        Atk["MeleeAttackComponent + HitboxComponent"]
        Slash["SlashEffectComponent<br/>ground swoosh + heavy telegraph"]
        Core["Health, Stamina,<br/>Hurtbox, Weapon (fists default)"]
        Glue -- "move(input, view yaw)" --> Move
        Glue -- "face_towards(aim or walk dir)" --> Face
        Glue -- "update(attack held)" --> Atk
        Atk -- "locks while swinging" --> Face
        Atk -- "attack_started / strike_in /<br/>struck / attack_finished" --> Slash
        Glue -- "set_state(attack/hurt/walk/idle/death)" --> Model
        Move -- "exhausted multiplier" --> Core
        Model -- "yaw follows aim_vector" --> Face
        Ring -- aim_vector --> Face
    end
    Data["VoidData (.tres)<br/>walk speed, health, stamina, ring, model"] -- apply_data --> Void
    Ctrl{{"EntityController (slot)"}} -- "get_move_input / get_aim /<br/>is_attack_held / get_view_yaw" --> Glue
    PC["PlayerController<br/>WASD / left stick, faces the view when moving or armed,<br/>left click / RT attack + CameraRig yaw"] -- is a --> Ctrl
    AI["NpcController<br/>notice, draw, chase, light attacks, return"] -- is a --> Ctrl
    Player["Player = Character<br/>from player.tres (brain PLAYER)"] --> CharNode
    Rig["CameraRig<br/>over-the-shoulder, mouse / stick look, zoom"] -- target --> Player
    PC -- yaw --> Rig
    Game["Game (game.gd)"] -- "spawns at the world's %PlayerSpawn" --> Player
    Game -- "spawns, wires to PlayerController" --> Rig
    Game -- "health → DeathScreen" --> Death["DeathScreen"]
    Game -- "ragdoll → DeathScreen (waits)" --> Death
    Game -- "load_world" --> Zoo["Zoo (World)"]
    Zoo --> Spawner["Spawner (Marker3D)"]
    Spawner --> CharNode["Character (character.tscn) = VoidCreature<br/>+ bag + equipment + brain nodes"]
    Profile["CharacterData (.tres)<br/>scene, body, appearance, Loadout, brain"] --> Spawner
    Placeholder["Placeholders under the Spawner<br/>(void_npc.tscn + config, wolf.tscn)"] -- "templates" --> Spawner
    CharNode -- is a --> Void
    Nav["NavigationRegion3D<br/>(zoo_navigation_mesh.tres)"] -- paths --> AI
    Pickup["ItemPickup<br/>(sword, potions...)"] -- "PickupComponent: F (Ctrl shows loot)" --> Player
    Grass["GrassField<br/>(culled chunks + local trample maps)"] -. "creatures trample<br/>(grass_trampler group)" .-> Player
    Spawner -- "wolf placeholder → wolf.tscn" --> WolfNode["Wolf<br/>(Creature, WolfController)"]
    GLB["void_male.glb / void_female.glb<br/>(tools/blender/build_void_mh.py)"] --> Model
```

### Creature

`entities/creature/creature.gd` + `creature.tscn` · `CharacterBody3D`

- Components: Health, Stamina, Hurtbox (layer 3), Movement,
  Facing, a PixelModel named `Model` with no model set, and a capsule (0.3 × 1 m;
  scenes that inherit it swap the shapes).
- `visual` (exported) is what draws it: a `PixelModel` (wolf, void creatures).
  It answers `set_state`, `has_state`, `flash`, `stop_flash`, `is_flashing`
  and `refresh`.
- Each physics step asks `controller` for move input, aim and view yaw;
  moves; faces the aim (or the walking direction); runs the
  `_update_actions(delta)` hook; picks the sprite state stun > hurt > walk >
  idle (a StunComponent child; stunned = no move, aim or turning),
  falling back to idle when the art lacks a state. Idle plays at
  `data.idle_animation_speed` (`get_idle_speed()`). No controller = stands
  still.
- Death is for good: a body never gets up again (a Spawner with
  `respawn_on_death` makes a new one instead). `_on_died` cancels actions,
  stops the flash, disables the capsule and the hurtbox shape, sets the
  visual to `death` (glow off, no turning) and activates the
  `RagdollComponent` (see below), pushed by the killing hit: the one the
  hurtbox's `hit_incoming` announced and is still applying. A death outside a
  hit gets a small random push. Without a RagdollComponent the
  visual's own `death` plays. `revive()` is a debug and test helper: it
  tears the ragdoll down and restores the body, and no gameplay calls it.
- Every creature is in the `creature` group (corpses ignore those bodies).
- Hits: the hurt animation for `hurt_duration` if the art has one,
  otherwise a `hurt_flash_color` tint through `visual.flash()`.
- `apply_data()` pushes `CreatureData` into the components (vitals, speed,
  pixel size).
- Every creature joins the `grass_trampler` group.

### CreatureData

`entities/creature/creature_data.gd` · `Resource`

- `display_name`, `walk_speed` (3.5 m/s), `acceleration_time` (0.1 s),
  `max_health`, `max_stamina`, `stamina_regen_per_second`,
  `sprite_pixel_size` (0.06), `hurt_duration` (0.25 s),
  `hurt_flash_color`, `ragdoll_profile` (null = tumbles in one piece),
  `idle_animation_speed` (0.5: idle plays at half the
  clip's speed; tune per creature in its .tres).

### Wolf

`entities/creatures/wolf/wolf.tscn` + `wolf_data.tres` · a `Creature`
drawn by a `PixelModel`

- The wolf has 90 health, 80 stamina, a 5 m/s chase speed, an upright movement
  capsule and a horizontal hurtbox that turns with its facing. It recoils
  when hit and falls limp (BONES ragdoll, `wolf_ragdoll.tres`) when killed. It has
  an `EditorPreview` (`CharacterPreview`) like the void NPC: its PixelModel's
  model and its body's name, no warning (it takes no config). In the
  `animal` group. The zoo places it side-on (its FacingComponent's
  `facing` = EAST; FacingComponent now starts `aim_vector` from `facing`).
- `WolfController` waits at the individual spawn point. It notices the
  player within 4.25 m with a clear line of sight, lowers its head before
  chasing, and returns home when the player leaves its 9 m territory.
- `wolf_bite.tres` uses the shared weapon and melee components, with contact
  0.4 s into the import's attack clip. The wolf's hitbox targets the player
  group. Player armor, blocking, and parries resolve through the shared hurtbox.
- Model: `assets/characters/wolf/wolf.glb`, the rigged wolf from
  Quaternius's Ultimate Animated Animal Pack (CC0). Its idle, walk, and
  gallop clips loop, and
  the left hit reaction plays as `hurt`. `sprite_pixel_size` 0.01875 gives
  the same 128 × 128 px capture as the void creatures.
  [Original pack](https://quaternius.com/packs/ultimateanimatedanimals.html) ·
  [GLB distribution](https://poly.pizza/m/P1gU3Qkr9r)

### Deer

`entities/creatures/deer/deer.tscn` inherits `Creature` and uses the rigged
Quaternius deer (CC0). Its visual states use the model's graze, walk, gallop
and hit reaction clips. It uses the shared hurtbox and falls limp when
killed (BONES ragdoll, `deer_ragdoll.tres`).
[Asset source](https://poly.pizza/m/T6Cs7tmMHJ)

`SkittishAnimalController` chooses reachable wander destinations near the
spawn on the navigation mesh. It flees when the player comes within 4.5 m,
looks back once it is at least 8 m away, and resumes grazing after 2 s.
`%DeerSpawner` places two deer in Game Zoo's southeast meadow and respawns
them 15 s after death.

### VoidCreature

`entities/void_creature/void_creature.tscn` + `void_creature.gd` · extends `Creature`

The player and every humanoid NPC use it.

- Adds Hitbox, Weapon (fists when nothing is equipped), MeleeAttack,
  FacingIndicator, SlashEffectComponent and a `PixelModel` named `Model`
  (the `visual`), with a capsule (0.25 × 1.5 m).
- `_update_actions` feeds the controller's attack button to
  MeleeAttackComponent and its block button to ParryComponent (the press)
  and OffHandComponent (the hold, with a shield); nothing while stunned, and
  no attack during a parry window or its recovery. The state becomes
  stun > attack > hurt > walk > idle when
  the model has a clip for it, otherwise it keeps its idle or jog.
- Each step it hands its `velocity` to the model (`move_velocity`), which
  steers the idle/jog blend relative to where it faces.
- Held weapons are not drawn yet (they come with animations). Attacks still
  hit and draw their ground slash. `revive()` also cancels any attack.

### VoidData

`entities/void_creature/void_data.gd` · extends `CreatureData`

- `ragdoll_profile` defaults to `assets/characters/shared/humanoid_ragdoll.tres`.
- Everything in CreatureData plus `show_facing_indicator` and
  `model_scene` (defaults to `void_male.glb`), `locomotion` (the idle
  and jog AnimationLibrary), `jog_animation_speed` (2.4 m/s, the ground
  speed the jog clips show at 1×) and `capture_pixels`
  (128): the PixelModel captures a 2.4 m square at 128 × 128 px (about
  53 px per metre, the creature about 80 px tall), much finer than the
  0.06 m sprites. It overrides `sprite_pixel_size`. `eye_glow` (2.5)
  multiplies the eyes' emission; `eye_soft_glow` (0.45) and
  `eye_soft_glow_radius` (0.04 m) set the smooth glow over them;
  `eye_halo` (0, off) is an optional pixel-art halo instead
  (PixelModel `emission_strength` / `soft_glow` / `glow_halo`).
  Glowing surfaces keep their hue (no clipping to white). PixelModel can
  pull them towards the camera (`emission_depth_bias`, 0.04 m by default)
  so recessed eyes show from the high camera, but that also shows them
  through the side of the head, so `void_creature.tscn` sets 0: the void
  models' eyeballs stand 4 mm out of the closed lids MakeHuman's skin
  draws over them (`rerig_void_hands.push_eyes_forward`), and the head
  hides them from the side and behind.
- Void skin and pixel mode knobs: see "Void skin and pixel modes".
- `entities/void_creature/generic_void.tres` (ring off, male),
  `entities/void_creature/generic_void_female.tres` (ring off, `void_female.glb`),
  `entities/characters/player/player_body.tres` (ring off, male),
  `entities/characters/void_npc/void_npc_body.tres` (shared by every male void NPC).
- The zoo shows the female through `void_npc/void_dummy_female.tscn`
  (void_npc.tscn with `configs/female_dummy.tres`: "Void Dummy", body
  `generic_void_female.tres`, no brain, no loot) dropped under
  `%FemaleDummySpawner` (0, 0, -5), in the middle of the training ground.

### PixelModel

`components/visuals/pixel_model.gd` · `Node3D`, plus `toon_model.gdshader`
and `pixel_display.gdshader`

- Draws a rigged 3D model, by default straight into the scene (`pixel_mode`
  OFF, see "Void skin and pixel modes"). In the pixel art modes: live pixel
  art from the model. A SubViewport with its own
  World3D holds a toon-shaded copy of the model and an orthographic camera
  that copies the game camera's angle; its texture (one texel per
  `pixel_size` metres; 128 × 128 px for the void's 2.4 m box) goes on a
  camera-facing quad at the character, nearest-filtered, transparent texels
  discarded and a 1-texel `outline_color` outline added. The quad is drawn
  in the opaque pass, so it sorts and occludes like any mesh.
- The private world means a capture never shows another character. A
  second copy of the model lives in the game world with
  `SHADOWS_ONLY`, so the sun casts a real 3D shadow.
- Pixel grid: the capture centre is snapped to the camera's pixel grid
  (`pixel_snap_offset`), so a moving character steps in whole pixels and
  does not shimmer.
- Toon shading: `toon_model.gdshader` is unshaded and lights itself from
  `light_direction`, copied every frame from the scene's brightest visible
  DirectionalLight3D, the sun by day and the moon by night (or
  `fallback_light_direction`). The display quad is unshaded too, so it is
  multiplied by `light_tint` (that light's colour times its energy, plus a
  share of the ambient light, never below `MIN_TINT`): characters warm at
  dusk and darken to blue at night. Pixels that `bloom_boost` blooms (eyes)
  skip the tint. `toon_bands` (3),
  `shadow_brightness`, `shadow_tint`, a hard specular band on glossy
  materials, and glTF emission (the eyes) on top. Each imported surface's
  colour, emission and roughness carry over.
- Soft glow (`soft_glow`, `soft_glow_radius`, `eye_glow.gdshader`): a
  smooth, full-resolution additive glow over each glowing spot, drawn in
  the game world outside the pixel capture so it is not pixelated. Spots
  come from the emissive surfaces (split left/right: two eyes, two glows),
  anchored to the nearest bone (the head) so they follow animations, and
  placed each frame where the eye lands on the display quad's plane (the
  capture is an orthographic projection onto it) so the glow sits exactly
  on the pixel eyes. Fades out as the eyes turn away from the camera and
  when dead.
- Turning: `yaw` follows `facing.aim_vector` at `turn_speed` (18 rad/s,
  0 = snap), in all 360°, so the model points where the ring's nub points.
  The model is glTF-oriented (front +Z); the pivot adds PI.
- Locomotion: with a `locomotion` AnimationLibrary (idle, jog_forward,
  jog_backward, jog_left, jog_right) each model copy gets an AnimationTree:
  a BlendSpace2D (idle at the centre, jogs at the four sides) into a
  TimeScale. In `walk` the blend target is `move_velocity` in the model's
  frame (x = right, y = forward) normalised onto the |x| + |y| = 1 diamond,
  eased at `locomotion_smoothing`; playback is ground speed /
  `locomotion_speed` (0.5–2×). `idle` and `death` aim the blend at the
  centre. Clips are copied with the hips' sideways drift removed
  (`_make_in_place`), so downloads without Mixamo's "In Place" still jog
  on the spot, and shifted so the hips' average ground spot over the clip
  is the body's origin (Mixamo's Standing Idle leans about 5 cm to one
  side, which put the model beside its collider).
- `locomotion_speed` (VoidData `jog_animation_speed`) is the ground speed
  the jog clips show at 1× playback, measured from the planted foot: 2.1
  m/s on void_male, 1.9 on void_female (`generic_void_female.tres`). It
  was 2.4, so at the 3.5 m/s walk the feet slid along under the body,
  which read as floating.
- The whole-body armed jogs (Paragon, `armed_jog_*`) stride
  `armed_stride_scale` (1.6) times farther per second than the bare
  jogs, so the time scale divides by `locomotion_speed` times that
  factor, blended by how much the armed set plays. At the 3.5 m/s walk
  the armed run plays at about 1× instead of 1.67×. The armed run also
  tips the spine forward `armed_run_lean_degrees` (11°) through the
  BodyMotionModifier lean, scaled by the forward part of the blend; the
  clip on its own runs upright to leaning back.
- On an armed backpedal, the locomotion library's shield and dual-wield
  carry poses blend onto the left arm. The shield and off-hand weapon
  visuals report when their item is in hand. The blend follows the
  backward component of movement, and the usual action layers play over
  it for blocks, swings, draw and sheathe.
- Turning on the spot shuffles: `update_turn` keeps `turn_rate` (rad/s,
  + = left, capped at `shuffle_full_turn`, falling to 0 over
  `shuffle_hold` once the turn stops). Standing still, `get_shuffle()`
  rises from `shuffle_min_turn` (0.8) to `shuffle_full_turn` (5) rad/s up
  to `shuffle_amount` (0.45), and the blend target leans that far towards
  the sideways jog on the side of the turn (`jog_left` for a left turn),
  played at `shuffle_time_scale` (0.9): small steps instead of spinning on
  planted feet.
- Actions (`actions` library, `play_action`): layers over the locomotion in
  the AnimationTree, bottom to top. `armed_upper` + `armed` hold the weapon
  arm in the armed idle (`set_armed_idle`): forearm and hand fully, shoulder
  and upper arm at `armed_upper_arm_weight` (0.5) so the arm still swings with
  the jog. Two one-shots (`action`, `action_top`) play the action on every
  bone above the hips, so a new action crossfades from the running one.
  `spine` then puts `1 - action_spine_weight` (0.4) of a second, in-step copy
  of the locomotion back on Spine/Chest/UpperChest, so the jog's bob and sway
  survive under attacks (with no action it blends the locomotion with itself).
  Each clip also gets a reversed copy (`<name>_reversed`).
- Torso aim (`components/visuals/torso_aim_modifier.gd`, a SkeletonModifier3D
  on each copy's skeleton, before the FistModifier): the action clips turn
  with hips and feet the locomotion keeps, so while an action plays (weight =
  `get_action_blend()`, following the one-shot's fades) it yaws the spine
  bones so the chest (by its shoulder line) faces the model's forward plus
  `action_twist` (0.6) of the clip's own chest turn (clamped to
  `action_twist_limit_degrees`, 50°), spread over the three bones, then the
  neck and head the same way. `get_clip_yaws` reads the clip's chest and head
  yaw at the action time; a new action's yaws fade in over the old.
- Fists (`FistModifier`): curls the unmapped mitten finger bones by
  `set_fist(side, closed)`. A drawn weapon closes the right hand, both when
  `WeaponData.two_handed`; bare-handed attacks close both.
- Other states: plays an AnimationPlayer clip named after the state when
  the model has one (none yet). `death` without a clip or ragdoll is a
  procedural fall backwards; `revive` stands it up. `flash()` tints through a
  shader uniform.
- Ragdoll: `begin_ragdoll` stops the AnimationTrees and turns the procedural
  fall off. The shadow copy's skeleton (`get_simulation_skeleton()`) is the
  one physics moves; physical bones only show on it while it sends
  `skeleton_updated`, so there its poses are copied to the drawn skeleton.
  The capture and display centre on the hips (or the tumbling body), so a
  sliding corpse stays in frame. The display shader depth-tests the part of
  the picture that reaches underground as if it lay on the ground, and draws
  it a little in front of the grass. `end_ragdoll` gives it back to animation.

### Void skin and pixel modes

`components/visuals/void_skin.gdshader`, plus PixelModel's `pixel_mode` and
"Void skin" exports.

- The void's skin reflects no light. PixelModel gives every surface whose
  imported material is named `void_surface` (`void_creature.tscn` sets
  `&"void_skin"`) the void skin instead of toon shading: flat unshaded
  black (no bands, highlights, received shadows or fog). The default
  `void_rim_strength` in `VoidData` is 0: pure black, as Justin asked on
  2026-12-04 and again on 2026-12-07 after the NPC creator had turned a
  violet rim on for gameplay and previews. Above 0 it adds a Fresnel rim
  in `void_rim_color` (#8a3cff) with a slow noise pulse (and the pixel
  outline takes the rim colour). Void blood stays dark purple.
  The eyes (`void_eye`) keep the toon shader and their glow. Body shapes
  use `void_skin`, so beards and hair turn void too.
- An appearance's skin shade no longer colours the skin; `set_surface_color`
  passes it to the void skin's `skin_tint`, which tints the rim (60%).
  `get_surface_color` still reports it.
- `PixelMode`: `OFF` (the default for every creature: the voids and the
  wolves are drawn as real 3D) and `FULL` (pixel art). In OFF the
  game-world copy, normally shadow only, is drawn with the toon/void
  materials and casts shadows; the display is hidden and the capture stops
  rendering; soft eye glows sit on the eyes: children of the head-bone
  anchors, so they move with the head in the same frame (placing them from
  `_process` ran a frame behind the animation and they trailed the eyes),
  pulled 6 cm towards the camera in the shader (`GLOW_PULL`, past brow and
  nose) and depth tested, so the back of the head hides them. They fade by
  where the head points (`GLOW_SIDE_ON` 0.05 to `GLOW_FULL` 0.5 of the
  head's forward towards the camera), so they are gone side on, where the
  halo would hang past the face. Changing the mode rebuilds both
  copies. Pixel art stays so it can be switched back on (VoidData
  `pixel_mode`, or `pixel_mode` on the Model node). Items on the ground and
  inventory icons are drawn at full resolution too, with their models' own
  materials (no PixelModel). Soft eye glows find their spots from
  the mesh's imported materials, so they work on the drawn game-world copy.
- Rim tuning (when turned on): `void_rim_width` 0.5 and a
  `void_rim_strength` around 1.6 make the outline read at
  the default zoom, capped at 0.95 (`SCENE_RIM_CAP`, under the bloom
  threshold). In a capture it is halved (`CAPTURE_RIM_SCALE`; alone it
  reads as scattered dots), capped at 0.8 (`CAPTURE_RIM_CAP`) and the
  1-texel outline becomes the rim colour, darkened (`VOID_OUTLINE_DARKEN`).
- Eye bloom: the zoo's WorldEnvironment has glow on (HDR threshold 1.05,
  screen blend). `bloom_boost` (VoidData `eye_bloom`, 1.3) multiplies the
  toon shader's glowing surfaces in OFF, or pixels at least `glow_threshold`
  (0.85) bright in the display in FULL, so only the eyes pass 1 and bloom.
- VoidData knobs: `pixel_mode`, `eye_bloom`, `void_rim_color`,
  `void_rim_strength`, `void_rim_width`. VoidCreature copies them onto its
  PixelModel in `apply_data` (the mode before the model, so a change
  rebuilds once).
- Screenshots: `reports/no_pixel/` (gitignored).

### RagdollComponent

`components/ragdoll/ragdoll_component.gd` · `Node`, with `RagdollProfile` and
`RagdollBone` resources

- `activate(impulse)` drops the body, `is_active()`, `is_settled()`,
  `ragdoll_started`, `ragdoll_settled`. `impulse_from_hit(hit)`: away from
  `hit.source` on the ground plus a little lift, `knockback` ×
  `impulse_scale` (25 kg m/s), × `heavy_multiplier` (1.6) if heavy.
- BONES mode (a profile and a skeleton): builds a PhysicalBoneSimulator3D and
  one PhysicalBone3D per RagdollBone on the shadow skeleton and starts them in
  the pose the creature died in. Joints are made in the rest pose, with limits
  widened to hold the death pose. Hips and chest take the push.
- BODY mode (no profile or no skeleton): one RigidBody3D, a box round
  the model (the creature's own shape without a model), tipped onto its side.
- Settled = no body has moved more than 2 cm or turned 0.06 rad for 0.25 s,
  all are asleep, or `max_simulation_time` (4 s) passed. The pose is then
  baked and the physics nodes freed; alive and settled creatures have none.
- Bodies are on layer 5 (`ragdoll`) and collide with the world only, with
  exceptions for the bodies in the `creature` group (they are on layer 1 too).
- `humanoid_ragdoll.tres`: 11 bodies (hips, chest, head, upper and lower arms
  and legs, 59 kg). Hands and feet ride on the forearms and shins, so a held
  weapon stays in the hand. Elbows and knees are hinges, the rest cones.
- `assets/characters/wolf/wolf_ragdoll.tres` (16 bodies, 50 kg) and
  `assets/characters/deer/deer_ragdoll.tres` (15 bodies, 79 kg), for the
  Quaternius quadruped rig: boxes on `Back` (hips) and `Torso2` (chest), then
  neck, head, upper and lower legs and the tail. Elbows, stifles and hocks are
  hinges about the rig's x (positive = the paw swings back), the rest cones.
  The paws hang off IK root bones (`IKFrontLeg.*`, `IKBackLeg.*`), not the
  legs, so each lower leg `carries` its IK root: a `RagdollCarryModifier`
  after the simulator keeps them where they were on the leg at death.
- Sizes and offsets in a profile are metres. The animal armatures are scaled
  32x; bodies are never scaled, so each body offset carries the inverse of the
  bone's scale and the bone gets its scale back when physics moves it.
  Hinge axes are in the skeleton's rest space.

### Void creature model and rig

`assets/characters/void_creature/void_male.glb` (default) and
`void_female.glb`, built from the MakeHuman CC0 base mesh by
`tools/blender/build_void_mh.py` (Blender; MakeHuman's own macro targets set
sex, muscle and weight). Sources in `source/void_male_rigged.blend` and
`source/void_female_rigged.blend` (`.gdignore`d; the T-pose `.fbx` files for
Mixamo stay local). The old `void_creature.glb` (built by
`tools/blender/rig_void_creature.py`, with a separate `Shorts` mesh) stays in
the repo for now but nothing in the game uses it.

- Game scale: male 1.5 m, female about 1.42 m. Rest pose is a T-pose for
  the arms only: the legs keep MakeHuman's A-stance (feet apart, knees
  slightly forward). Godot keeps each bone's rest offset when it plays a
  retargeted clip, so that stance showed in every clip as a wide,
  stiff-legged gait. Both imports therefore turn on Godot's rest fixer
  "Fix Silhouette" (threshold 1°) with every bone but the upper and lower
  legs in its filter, which straightens just the legs at import time. The
  feet twist if fixed, and fixing the spine and head stood the body bolt
  upright and moved the head away from where PixelModel puts the eye glows
  (it places them from the mesh's unfixed eye positions).
- One mesh, `Body`, skinned to one `Armature`. Material slot 0 is
  `void_skin` (16062a, darker than the old model's VIOLET 350a5a), slot 1
  `void_eye` (emissive violet). VoidAppearanceComponent and PixelModel find
  them by material name, so recolouring and the eye glow work as before.
- Skeleton uses Mixamo bone names (`mixamorig:Hips`, `Spine`, `Spine1`,
  `Spine2`, `Neck`, `Head`, `LeftShoulder/Arm/ForeArm/Hand`,
  `LeftHandMiddle1/4`, `LeftUpLeg/Leg/Foot/ToeBase`, the Right side, and the
  `_End` leaves), the same hierarchy as the old model. Godot imports `:` as
  `_` (`mixamorig_Hips`), the same as for Mixamo downloads. The imports
  (`void_male.glb.import`, `void_female.glb.import`, same settings as the old
  `void_creature.glb.import`) run it through
  `assets/characters/shared/humanoid_bone_map.tres` (SkeletonProfileHumanoid),
  so in Godot it is the standard humanoid `%GeneralSkeleton` (`Hips`,
  `Chest`, `UpperChest`, `LeftUpperArm`, ...); the leaf bones keep their
  `mixamorig_` names. All locomotion, combat and UAL2 clips play on both.
- Body shapes (hair, beards) were built around the old model's head and are
  hung on the Head bone in model space, so on the new heads they sit close
  but not exactly where they were made for. Rebuild them with
  `tools/blender/build_void_body_shapes.py` against the new heads if they
  need to fit tighter.
- Rebuild: `blender -b -P tools/blender/build_void_mh.py -- <makehuman/data dir>
  <out_dir> <male|female> [muscle] [weight] [male height]`.
- Hands: `tools/blender/rerig_void_hands.py` (run by the build, or on its
  own on a rigged .blend: `blender -b <void_x_rigged.blend> -P
  tools/blender/rerig_void_hands.py -- <out.glb>`) puts the Hand bone from
  wrist to knuckles, `HandMiddle1` knuckles to middle joint and
  `HandMiddle4` to the fingertips, and weights palm and thumb to Hand and
  the fingers to the finger bones. MakeHuman's `hand-3` joint, which the
  build first uses, sits 3 cm past the wrist, so FistModifier folded the
  palm in half instead of closing the fingers on a hilt. The installed
  Blender is 4.0.2; the .blend files were first saved by 4.2 and reopen
  with warnings only.

### Humanoid animations

`assets/characters/void_creature/animations/`: Mixamo FBX clips and UAL2 clips (below) (idle =
Standing Idle, jog_forward/backward/left/right = Jog Forward/Backward/Strafe
Left/Right, unarmed), plus `locomotion.tres` (the AnimationLibrary VoidData
uses).

- Each `.fbx.import` uses the same humanoid bone map, drops unmapped bones,
  loops, and saves its clip to `<name>.res`. Tracks target
  `%GeneralSkeleton:<HumanoidBone>`, so any humanoid model imported with the
  bone map plays them (Godot retargeting fixes rest-pose and size
  differences).
- Universal Animation Library 2 (Quaternius, CC0; source pack and zip in
  `source/ual2/`): `animations/ual2/ual2_standard.glb` (no root motion) is
  imported through `assets/characters/shared/ue_mannequin_bone_map.tres` (UE
  mannequin names: pelvis, spine_01-03, clavicle, upperarm, ... to the
  humanoid profile; fingers unmapped and dropped), saving the raw clips it
  needs to `ual2/<clip>.res` (snake_case). `tools/godot/build_ual2_clips.gd` (run
  `godot --headless --path . -s tools/godot/build_ual2_clips.gd`) joins and slices
  them into the combat clips: `sword_light_a` (Sword_Regular_A + _Rec),
  `sword_light_b` (B + _Rec), `sword_heavy` (Sword_Regular_C from 0.36 s, after
  the spin: blade drawn back over the shoulder, then a diagonal chop) and
  `hook_punch` (Melee_Hook + _Rec, with the hips' lean moved onto the spine,
  then `STRAIGHTEN` takes 60% of the chest's tilt back out while the right
  upper arm keeps its direction: the clip is thrown from a deep crouch the
  straight-legged actions can't copy, so the fist now lands at shoulder height
  instead of over the head) and `hook_punch_left` (`MIRROR`: hook_punch
  mirrored left to right, `mirror()`). UAL2 has no jab, so fists throw
  alternating light hooks (from 0.1 s, past the guard) and a heavy one that
  charges on the drawn-back arm (hold 0.2 s). Fist attacks set
  `AttackAnimation.spine_weight` 1 (CombatAnimator eases the model's
  `action_spine_weight` to it over `spine_blend_time` and back after), since
  at 0.6 the chest stays upright and the fist rises to head height.
  Draw/sheathe, sword_idle and heavy hit reactions stay Mixamo (the old Mixamo
  `punch_left`/`punch_right` files are no longer in the library).
- Paragon (Epic Games, Unreal EULA, not CC0; see `paragon/license.txt`):
  the raw Fab pack "Paragon animations retargeted to Manny" stays local and
  gitignored (`assets/characters/shared/zip/`). `tools/godot/build_paragon_clips.gd`
  reads staged copies in `animations/paragon/source/` (gitignored; setup steps
  at the top of the script), retargeted through
  `assets/characters/shared/manny_bone_map.tres` with Fix Silhouette on (Manny's
  rest is an A-pose), and writes `animations/paragon/<clip>.res`. Manny has five
  spine and two neck bones against the profile's three and one: Godot's retarget
  leaves spine_02/spine_04 at rest and loses 10-20 degrees of torso turn, so the
  script also imports each FBX raw and folds the unmapped bones' turn into the
  mapped ones. In the game: the sword's light combo `sword_swing_a/b/c` (Terra,
  `body_weight` 0.5; `TWIST` keeps 45% of swings A and C's hips and spine
  turn) and heavy `sword_overhead` (Yin); a lone dagger plays the same
  swings and heavy. With the wooden shield on the arm the heavy is
  `sword_shield_heavy` (Terra, shield tucked in; `ShieldData.heavy_attack`
  replaces a weapon's heavy, CombatAnimator), the guard `shield_guard`
  (Murdock, looped) and the blocked-hit flinch `shield_impact` (Murdock);
  `LEFT_HAND_TURN` turns the left hand in both so the wooden shield's face is
  level (Murdock's forearm-mounted shield tipped it 11 degrees down).
  Fists: `fist_hook` / `fist_hook_left` (Crunch, mirrored, twist 30%, root
  motion forward only) and heavy `fist_bash` (Steel's shield bash). The stun
  is `stun_wobble` (Kallari, CombatAnimator.stun_clip). Dual wielding:
  `OffHandComponent.equip_weapon` puts a one-handed weapon in the off hand
  (it and a shield take turns). A second `WeaponVisualComponent`
  (`OffHandWeaponVisualComponent`, `is_off_hand`) shows it with
  `WeaponData.off_hand_*`: left-hand grip (the right-hand grip mirrored),
  scabbard on the right hip, and the draw clips' `_left` copies
  (`sword_draw_left`, `sword_sheathe_left`, built by
  `tools/godot/build_off_hand_clips.gd`: mirrored, right arm held in the armed
  idle). The main visual draws first and then has the off hand draw; it
  sheathes the off hand first. While both hands are armed CombatAnimator
  plays the off-hand weapon's `dual_wield_light_attacks` /
  `dual_wield_heavy_attack` (the dagger's `dual_slash`, `dual_rising`,
  `dual_cross`, Countess, two blades). Not done yet: the equipment UI has no
  off-hand weapon slot, and the off-hand weapon deals no hits of its own (the
  main weapon's hitbox and damage cover both). A main-hand dagger hangs on
  the left hip and draws like the sword. Hit reactions, heavy flinches and the parry guard
  keep their Mixamo / UAL2 clips; the candidates that were tried and left
  out are listed in the script.
- To add a clip: download from Mixamo (FBX, without skin, In Place if
  offered), drop it here, copy one of the `.fbx.import` files' settings
  (bone map, save path, loop) and add it to a library.
- Root motion: attack and hit clips whose hips travel are baked
  (`RootMotion` track, see RootMotionComponent); mocap from Cascadeur, CMU
  or Bandai Namco comes in through the steps in
  [combat_animation.md](combat_animation.md).
- Body weights come from Blender's automatic (bone heat) weights
  (`build_void_mh.py`; the old model's `rig_void_creature.py` did the same
  and copied them onto its shorts).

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
  and uses its `camera_rig`'s yaw. While the body is moving or in combat
  (`is_in_combat()`: weapon drawn or being drawn, swinging, parrying, or
  attack or block held) it aims where the camera looks, so mouse look turns
  the player and attacks and blocks go that way. Standing at ease it has no
  aim, so the camera looks around a still player. Attack is the
  `attack` action (left mouse button, right trigger). While its
  `lock_on` (LockOnComponent) holds a target it always aims at that target
  and hands it to the camera rig as `lock_target`.
- `LockOnComponent` (`components/targeting/`, player only): Witcher-style
  target lock on the `lock_on` action (middle click, Q, right stick click).
  Press: lock onto the nearest living creature within `lock_range` (12 m),
  preferring ones inside `view_cone_degrees` of the camera. Tap while
  locked: move to the closest creature that hasn't had the lock in this run
  of taps (wraps round). Hold `release_hold_time` (0.4 s): let go. A dead
  target hands the lock to the nearest creature left; past `keep_range`
  (18 m) or on the player's death it lets go. `LockOnMarker`
  (`ui/lock_on/`) draws a small red dot on the target's capsule centre.
- `NpcController` (below), `WolfController`, and `SkittishAnimalController`
  plug into the same slot.

### NpcController

`components/control/npc_controller.gd` · extends `EntityController`

Brain of a hostile humanoid NPC. It only ever presses the "buttons" a player
has, so everything the body does is the shared code.

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> ALERT: target within 8 m
    ALERT --> CHASE: weapon drawn (or fists)
    CHASE --> ATTACK: within 85% of hit_radius
    ATTACK --> CHASE: out of hit_radius
    CHASE --> ALERT: weapon not in hand
    ATTACK --> ALERT: weapon not in hand
    ALERT --> RETURN: target beyond 15 m or dead
    CHASE --> RETURN: target beyond 15 m or dead
    ATTACK --> RETURN: target beyond 15 m or dead
    RETURN --> ALERT: target within 8 m
    RETURN --> IDLE: home
```

- `tick(delta)` runs in `_physics_process`; tests call it directly. The
  decisions are `next_state()` and `can_swing()`, free of nodes.
  `state_changed(previous, current)`.
- Target: the nearest living member of `target_group` (`player`). No
  factions, vision cone, line of sight or hearing. `notice_distance` 8 m,
  `give_up_distance` 15 m, ground distance. An attack under way is finished
  before it changes its mind.
- Home is where the body was at the first tick (`home_tolerance` 0.4 m).
- Draws with the toggle button in ALERT, facing the target, and holsters on
  the way home (only a weapon it drew itself).
- Attacks: the reach and arc come from the active WeaponData. It closes to
  `approach_ratio` (0.85) of `hit_radius`, and swings when the target is in
  the radius, the facing is within `aim_arc_ratio` (0.25) of the arc, it
  is not exhausted and `attack_pause` (0.5 s after the last swing) is over.
  Each press lasts `tap_time` (0.05 s), capped at half the attack's
  `hold_threshold`: always a light attack.
- Moves are in world space (`get_view_yaw()` is 0: x = +X, y = +Z). It aims
  at the target while alert, chasing and attacking, else faces its path.
- Defence (same buttons as the player, so the same parry and block code):
  it listens to its target's `MeleeAttackComponent.strike_in`. If the target
  is in its reach and in front, it rolls `parry_chance` (0 by default).
  Swings sooner than `reaction_time` (0.18 s by default) are let through.
  Otherwise it taps block at strike time minus half its perfect window plus
  a random jitter of up to `parry_jitter` (0.08 s by default), never sooner
  than `reaction_time`. Heavies send no
  `strike_in`, so they are never parried. It doesn't swing while a parry is
  planned.
- With a shield it holds block between its own swings while the target is in
  reach (decided once per pause by `block_chance`, 0.8), lets go to swing,
  and drops the guard under `guard_min_stamina` (25%).
- Stunned: lets go of every button, forgets planned presses, keeps its state.
- After it perfect-parries (and so stuns) its target, the next swing comes
  after `punish_pause` (0.1 s) instead of `attack_pause`.
- Navigation: a NavigationAgent3D, repathing every `repath_interval`
  (0.2 s). With no navigation map (or no path) and for the last bit of a
  path it walks straight. The agent's avoidance steers around other agents
  (humanoid NPCs and wildlife). The player does not use an agent.

### Character, CharacterData and Loadout

`entities/characters/` and `items/loadout/`

- `Character` (`character.gd`, `character.tscn`): the one humanoid scene for
  the player and every NPC. Inherits `void_creature.tscn` and adds
  InventoryComponent and EquipmentComponent, plus the nodes of every brain:
  PlayerController with PickupComponent, LootComponent and their prompts
  (PickupPrompt, LootLabels, PickupFeed, LootPrompt, StunVignette);
  NpcController with NavigationAgent3D; LootableComponent and
  DropOnDeathComponent for a lootable corpse. The exported `player_nodes`,
  `ai_nodes` and `loot_nodes` list them. In `_ready` it keeps the ones its
  data's brain needs, frees the rest, sets `controller` and joins `player`
  or `npc`. Without data it is a hostile NPC. `character_data` is applied in
  `_ready` (body and look first, gear and defence habits after).
  `get_display_name()`, `get_brain()`.
- `CharacterData` (`Resource`): `display_name`, `unique` (a named one-off;
  only a label for now), `scene` (null = `character.tscn`; the wolf brings
  `wolf.tscn`), `body` (CreatureData: mesh and stats), `appearance` (null
  keeps the character's own look, else the body's), `loadout`, `brain`
  (NONE, PLAYER, AI), `drops_loot`, and defence habits pushed into the
  NpcController at spawn (`apply_combat`): `parry_chance`, `reaction_time`,
  `parry_jitter`, `block_chance`. `instantiate()` builds the scene with the
  data set, not yet in the tree.
- `Loadout` (`Resource`): `equipped` items, `bag` (`LoadoutEntry`: item and
  count), `start_drawn`. `apply(inventory, equipment)` puts each item in the
  bag and equips it, then fills the bag. Weapons start holstered.
- Data: `player/player.tres` (brain PLAYER, no loot, body
  `player_body.tres` with the facing ring), `void_npc/` (the generic void
  NPC: the shared `character.tscn` with body `void_npc_body.tres`; each kind
  of void NPC is a CharacterData under `void_npc/configs/`) and
  `wolf/wolf.tres` (scene `wolf.tscn`, which supplies its own controller).
- `void_npc/void_npc.tscn`: the generic void NPC scene, inherited from
  `character.tscn` with body `void_npc_body.tres` and an `EditorPreview`
  (`CharacterPreview`, `entities/characters/character_preview.gd`, a
  `@tool` script): the body's 3D model in its idle pose with the config's
  name above it, so a placed NPC shows in the editor (the real model is runtime pixel art), a warning when no
  `character_data` is set, and it frees itself in game. Drop it in a level
  and set `character_data` to a config, drop it under a Spawner as a
  placeholder, or let a Spawner build it from a config whose `scene` is
  `void_npc.tscn`.
- Void NPC configs (`void_npc/configs/`) use CharacterData with `scene`
  set to `void_npc.tscn`. The Zoo's generic Void Soldier uses
  `void_soldier.tres`.
- Adding a new brain: a value in `CharacterData.Brain`, its nodes in
  `character.tscn` and their list on Character.

### Spawner

`worlds/shared/spawner/spawner.tscn` (`spawner.gd` on a `Marker3D`, plus an
`EditorPreview`) · `spawner_preview.gd`

- Levels place creatures through spawners, never directly. A spawner decides
  how many, when and where; who comes from its templates.
- Using one takes no code: instance `spawner.tscn` in the level, drag
  creature scenes under it (`void_npc.tscn`,
  `wolf.tscn`, ...) and set its rules in the Inspector. Select a humanoid
  child and choose **NPC Profile** to configure that template. The spawner's
  **Additional NPC Profile** can add a template directly.
- `EditorPreview` (`SpawnerPreview`, `@tool`) shows in the editor an orange
  ring for `spread_radius` (a small one on the marker when 0) and a label
  with the spawner's name and rules ("2 at a time · 6 in all · respawn 10s ·
  random"); warns when nothing is under the spawner; frees itself in game.
  `spawner.gd` itself does not run in the editor.
- Templates: every Creature placed under it in the editor (a `void_npc.tscn`
  with its `character_data`, a `wolf.tscn`, ...), plus `character_data` when
  set. The placeholders show in the editor (their `EditorPreview`) where
  things appear. In the game the spawner takes them out in `_enter_tree`
  (children enter after their parent, so none of them becomes ready: no
  brain, no body), packs each into a PackedScene with its inspector edits and
  frees it; every spawn is a fresh instance. A placeholder's own position
  and rotation are ignored.
- Choice (`order`): `IN_ORDER` cycles through the templates; `RANDOM` picks
  by weight, from a `spawn_weight` metadata entry on the placeholder (float,
  1 when missing; 0 = never). `rng` can be seeded.
- Count: at most `max_alive` (1) alive at once and `max_spawned` ever
  (0 = no limit). `start()` (called on ready with `spawn_on_ready`, once
  only) makes the first `max_alive` at once, or `spawn_delay` apart with
  `stagger_initial`. With `respawn_on_death` (off) each death of one of its
  creatures queues another `spawn_delay` seconds later. Corpses stay (they
  are lootable) and do not count as alive. Waiting spawns count down in
  `tick(delta)` (from `_physics_process`; tests call it).
- Placement: on the marker, or with `spread_radius` > 0 at a random point in
  that circle, tried up to 8 times to stay `min_separation` (1 m) from its
  living creatures, and with `snap_to_navmesh` moved to the closest point of
  the navigation mesh once the map has synced (before that, or without a
  mesh, the point stays as picked). Turns each one's FacingComponent to
  `facing`. Spawned creatures are its children; an NPC's home is where it
  appeared.
- `spawn()` makes one now whatever the limits say; `spawned(creature)`,
  `spawned_creatures` (dead included), `get_creature()` (the last),
  `get_alive()`, `can_spawn_more()`, `get_template_count()`,
  `get_pending_count()`.
- Meant to be extended: proximity or wave triggers call `start()` or
  `spawn()`.

### World conventions

- North is -Z (Godot forward). `FacingComponent.Direction` counts 90-degree
  yaw steps counter-clockwise from above: NORTH=0, WEST=1, SOUTH=2, EAST=3.
- Camera yaw 0 looks north. Input (x right, y down the screen) rotated by the
  camera yaw gives the world direction, so W is always up the screen.
- Turning the camera alone doesn't turn a character standing at ease.
- Rocks: `worlds/shared/props/rocks/<kind>_v<n>.tscn`, one StaticBody3D per
  Everything Library rock (CC BY 4.0, credit David OReilly; see
  `assets/props/geology/README.md`), scaled to game size with its base on
  y = 0, a convex hull collider and the `grass_blocker` group (small rocks are
  drawn only). Built by `tools/godot/build_rock_props.gd`. A world puts them
  under a node in `navigation_source`; rebake its navigation mesh after moving
  any (`tools/godot/bake_zoo_navigation.gd` for the zoo).
- Pebbles and other clutter: `PropScatter` (`worlds/shared/props/prop_scatter.gd`)
  spreads models over a rectangle as MultiMeshes, seeded, with spots kept clear.

### MovementComponent

`components/movement/movement_component.gd` · `Node`

- `move(input, camera_yaw, delta)` moves its `body` (CharacterBody3D) and
  returns the world direction. `input_to_world()` and `compute_velocity()`
  are pure for tests.
- `walk_speed` 3.5 m/s, `acceleration_time` 0.1 s to reach speed or stop,
  gravity when airborne. Exhausted stamina multiplies speed by 0.4.
- Signals `started_moving`, `stopped_moving`; `is_moving`,
  `move_direction`.
- `walk_speed` and `acceleration_time` are set from CreatureData.

### FacingComponent

`components/facing/facing_component.gd` · `Node`

- `facing` (4 directions), `aim_vector` (exact) for the ring and
  later attack aiming. The Creature points it at the controller's aim when
  there is one (mouse, right stick, an NPC's target), otherwise along the
  walking direction. A PixelModel turns to
  `aim_vector` in all 360°, so a void creature faces exactly where the nub
  points. `face_towards(vector)` snaps to the nearest direction;
  exact diagonals keep the current one. `locked` blocks turning (during a
  swing, later).
- Static helpers: `snap`, `direction_to_vector`, `yaw_of`.

### FacingIndicator

`components/visuals/facing_indicator.gd` · `Node3D`

- Builds a thin ground ring (radius 0.45 m) and a triangular nub that points
  along `FacingComponent.aim_vector`.

### CameraRig

`entities/camera/camera_rig.tscn` · `Node3D` > Pitch > Camera3D

- Over the right shoulder: follows `target` with lag (`follow_speed` 18),
  starts 5 m back, 30 degrees down, `shoulder_offset` 0.6 m, pivot 1.4 m up
  (`look_height`). Mouse wheel (D-pad up/down) zooms 2 to 14 m with easing.
- `look(degrees)` turns `yaw` and tilts `pitch_degrees` (clamped to
  `pitch_min`..`pitch_max`, -5..70). Mouse motion (`mouse_sensitivity`) and
  the right stick (`stick_turn_speed`) call it.
- World geometry (physics layer 1; creatures ignored) pulls the camera in.
- `lock_target` (set by PlayerController's lock-on): the rig swings
  (`lock_turn_speed`) round behind the player, onto the line from the target
  through the player, so the target shows past the player's shoulder
  (Witcher 3 style). It also pulls back to at least `lock_zoom_distance`
  (7 m) and levels off to `lock_pitch_degrees` (22) so the target stays in
  view. A close target swings the view a few degrees more
  (`lock_side_clearance`, 0.5 m) so it doesn't hide behind the player. A new
  target swings at once. Looking around with the mouse or stick pauses this
  for `lock_look_grace` (0.6 s). Letting go eases the zoom and pitch back to
  the player's own.
- Captures the mouse while running; releases it while the tree is paused
  (menus, death screen) and when it leaves the tree. `handle_input = false`
  turns off both input and capture (tests).

### Game and World

- `game/game.tscn` (`Game`, `Node3D`) is the scene every map runs in. It
  holds the player, the camera rig, the HUD (PlayerHud and the controls
  help label) and the menus (PauseMenu, DeathScreen, InventoryScreen,
  ContainerScreen). `_ready` loads `SceneRouter.current_map`'s world, or
  `default_world` (the zoo) when the scene runs on its own.
- `load_world(scene)` frees the current world, adds the new one as `World`,
  spawns the player from `player_data` the first time (later it keeps the
  same one), puts it at the world's `%PlayerSpawn`, makes or snaps the
  camera rig (turned to the spawn's yaw, the player facing the same way),
  points the InventoryScreen's drops at the world and adds the
  world's `hint` to the help text. `world_loaded(world)`.
- `worlds/world.gd` (`World`, `Node3D`) is the root of every world: terrain,
  props, pickups and Spawners only. `player_spawn` (`%PlayerSpawn`),
  `hint`, `get_spawners()`.
- In the zoo the player starts with fists on the training ground, among a
  pickup of every item. The Void Soldier guards Arena 1, 42 m north.

## Day and night

- `worlds/shared/sky/day_night_sky.tscn` is a Sky3D (MIT addon in
  `addons/sky_3d`, built by `tools/godot/build_day_night_sky.gd`): the sky
  shader (atmosphere, clouds, sun disc, moon with phases, Milky Way stars),
  the `SunLight` and `MoonLight` DirectionalLight3Ds and the environment
  (ambient light, tonemapping, the glow the eyes bloom in). Worlds instance
  it in place of a WorldEnvironment and sun; the zoo does.
- `DayNightCycle` (its child) owns the clock: 20 real minutes from sunrise
  (06:00) to sunset (18:00), then 6 minutes of night. Sky3D's TimeOfDay
  clock stays off. The cycle places the sun on the SkyDome itself: up due
  east at 06:00, due south `noon_altitude_degrees` (55) high at noon, down
  due west at 18:00; the moon takes the same arc twelve hours later, so it
  rises at sunset and sets at sunrise. From those positions the SkyDome
  fades each light's energy and colour (orange at the horizon) and the
  ambient colour.
- It joins the `day_night_cycle` group and emits `day_started` and
  `night_started`; `is_day()`, `get_hour()` and `set_hour()` are there for
  gameplay. `time_scale` speeds it up, `paused` stops it.
- `tools/godot/capture_day_night.gd` records a whole cycle as frames
  (`ground`: the game camera; `sky`: looking at the sun or moon).
- Credits: the Milky Way map is "The Milky Way panorama" by ESO/S. Brunier
  (CC BY 4.0), the moon map is by GPoSM (MIT); see
  `addons/sky_3d/ThirdParty.md`.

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
    subgraph Zoo["Game scene (game/game.tscn) + the map's World"]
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
2. Each `ItemAbility` on the weapon gets `modify_hit(hit)`. No v0 weapon
   has any on-hit ability, so hits deal direct damage only.
0. `MeleeAttackComponent` turns the attack button into a light (tap) or
   heavy (hold) attack and locks facing. When the attack clip reaches its
   active frames (`AttackAnimation.active_start_time`, by default the
   strike start; CombatAnimator calls `begin_active`) it calls
   `perform_attack` and makes the weapon live with
   `HitboxComponent.begin_swing(hit)` until the active frames end
   (`active_end_time`, by default a third of the follow-through).
3. `HitboxComponent` sweeps the blade (or the fists' hand bones) every
   physics frame and calls `HurtboxComponent.receive_hit(hit)` on each body
   it touches, once per swing, with `HitData.contact_point`. A raised
   shield in the way (`ShieldGuard`) takes it instead (`struck_shield`).
   With nothing to track it falls back to the old area strike: every
   hurtbox within `hit_radius` and `hit_arc_degrees` of the aim at once.
4. The hurtbox first asks the ParryComponent (a parry stops everything and
   the swing goes no further), then resolves armor with `DamageCalculator`,
   lets a raised shield take its share, sends the result to
   `HealthComponent.take_damage`, and emits `knocked_back`, `stunned` (not on blocked hits) and
   `hit_received`.
5. A perfect parry stuns the attacker (`MeleeAttackComponent.stunned`); a
   block that empties the stamina stuns the blocker
   (`OffHandComponent.stunned`). VoidCreature connects both, and the
   hurtbox's `stunned`, to its StunComponent.

## Ground slash effect

Every swing with slash data (player or NPC) draws its swoosh flat on
the ground, over the weapon's nominal reach (`hit_radius`,
`hit_arc_degrees`), turned to the locked attack aim. It replaced the
in-sprite `Swing` layer, which stood up in the sprite's plane and sank into
the ground. Justin's calls: right to left only (one-handed swing), tinted
per weapon, the old swoosh removed, an outline while a heavy charges, swings
flatten the grass, and the swoosh floats slightly above the ground.

```mermaid
flowchart LR
    Atk["MeleeAttackComponent"] -- "attack_started(kind)" --> Slash["SlashEffectComponent<br/>(Node3D at the feet)"]
    Atk -- "strike_in(seconds)" --> Slash
    Atk -- "struck → sweep ≥ half, telegraph off" --> Slash
    Atk -- "attack_finished / cancel → hide" --> Slash
    Weapon["WeaponComponent → WeaponData.slash_effect<br/>(SlashEffectData)"] --> Slash
    Face["FacingComponent.aim_vector (locked)"] --> Slash
    Slash -- "Sweep + Telegraph meshes<br/>slash_effect.gdshader" --> Ground(("ground"))
    Slash -- "stamp_trample_sector on strike<br/>(grass_field group)" --> Grass["GrassField"]
```

### SlashEffectData

`items/weapons/slash_effect_data.gd` · `Resource`, on `WeaponData.slash_effect`
(null = no swoosh, e.g. fists).

- Look: `height` (0.12 m above the ground, so it reads over the grass
  roots; Justin asked for it raised), `color` (the weapon's tint), `inner_radius` (0.3 m, starts in front
  of the body), `band_width` (thickness in from the hit radius), `trail`
  (tail length as a fraction of the arc).
- Timing: `sweep_time` (0.14 s), `fade_time` (0.15 s).
- Heavy: `heavy_width_scale` (1.6×), `heavy_color`, `heavy_sweep_time`
  (0.2 s), `heavy_telegraph` (on), `telegraph_color`.
- `flatten_grass` (on).
- v0 tints: sword pale steel (warm gold on heavies), dagger red,
  spear bronze. Set in each weapon's `.tres`.

### SlashEffectComponent

`components/visuals/slash_effect_component.gd` · `Node3D`, in `void_creature.tscn`
(exports `attack`, `weapon`, `facing`). Draws only; never decides hits.

- Children `Sweep` and `Telegraph`: MeshInstance3Ds sharing a cached flat
  ring sector (`get_sector_mesh(inner, outer, arc)`, `segments` 24) from
  `inner_radius` to `hit_radius`, raised by `SlashEffectData.height`.
- `attack_started`: reads the weapon's slash data, turns to
  `FacingComponent.yaw_of(aim)` and sets the shader values. Heavy with
  `heavy_telegraph` shows the telegraph while charging; its fill follows
  `attack.charge` and stays full while held at max.
- `strike_in(seconds)` (light only): the real time to the strike (slower
  when exhausted). The sweep starts half a sweep before it, so the edge
  crosses the aim line on the strike frame. A heavy has no strike time, so
  its sweep starts on release, already half done.
- `struck`: hides the telegraph, sets a heavy's band width from its charge
  (`get_band_width(heavy, charge)`: light width at zero charge up to
  `heavy_width_scale` at full), makes sure the sweep is at least half
  done, and stamps the grass. Then the sweep finishes and fades.
- `attack_finished` (finish, cancel, weapon swap, death): hides at once.
  With the v0 timings the fade always ends before recovery does.
- `advance(delta)` runs from `_process`; tests call it directly.

### slash_effect.gdshader

`components/visuals/slash_effect.gdshader`: unshaded, alpha blend, no depth
writes, no shadows.

- Works in the component's local XZ (forward = -Z). Each fragment snaps to
  the 0.06 m sprite pixel grid first, so every edge steps in whole pixels.
  `t` runs 0 at the wielder's right edge to 1 at the left, so the sweep goes
  right to left.
- Mode 0, sweep: band of `band_width` at the outer edge, drawn from the
  leading edge (`progress`) back over `trail`, in three flat steps (white-ish
  edge, body, tail); `fade` scales it out.
- Mode 1, telegraph: a one-pixel outline of the whole hit area, plus a faint
  fill that grows outward with the heavy's charge.
- Grass tufts draw over it (depth tested), and the strike flattens the grass
  in the hit area, so the swoosh reads as cutting through it.
- Not a Godot `Decal`: decals don't exist in the Compatibility renderer and
  would project onto grass blades too.

### Later

- A short flash where a target was hit (`struck` already lists targets).
- Real pixel-art strips for the sweep (a `texture` on SlashEffectData).

## Folder layout

```
res://
  addons/gdUnit4/      test framework
  autoload/            scene_router.gd (SceneRouter)
  components/          reusable entity components (one folder each)
    combat/  damage/  health/  hurtbox/  stamina/  weapon/
  components/          ... plus attack/, control/, equipment/, facing/, hitbox/, inventory/, loot/, movement/, pickup/, visuals/
  game/                game.tscn, game.gd (Game: player, camera, HUD, loads a World)
  entities/            characters/ (Character, CharacterData, player/, void_npc/, wolf/),
                       creatures/ (Creature, wolf body), void_creature/, camera/, pickups/
  items/               item_data.gd, abilities/, weapons/, equipment/, consumables/, loadout/
  ui/menus/            main_menu/, map_select/, pause_menu/, death_screen/
  ui/inventory/        inventory_screen.tscn, item_screen.gd (shared base), bag_grid.gd, inventory_cell.gd
  ui/container/        container_screen.tscn (loot menu: two bags)
  ui/loot/             loot_prompt.gd ("[F] Loot ...")
  ui/chat_bubble/      chat_bubble.gd (ChatBubble, reusable)
  ui/pickup/           pickup_prompt.gd (tag on the focused item), pickup_feed.gd
  ui/loot_labels/      loot_labels.gd, loot_tag.gd, key_cap.gd (names of the loot)
  worlds/              world.gd (World, the root of every world)
  worlds/maps/         map_data.gd, map_catalog.gd, game_zoo.tres, map_catalog.tres
  worlds/zoo/          zoo.tscn (a World), zoo_navigation_mesh.tres
  worlds/shared/       grass/ (grass_field.gd, grass.gdshader), spawner/ (spawner.gd),
                       arena/ (arena.gd), props/ (prop_scatter.gd, ring_wall.gd, rocks/)
  assets/characters/   shared/ (bone maps, ragdoll profile), void_creature/ (rigged .glb,
                       animations/, body_shapes/, source/), wolf/
  assets/props/        geology/ (rocks/, pebbles/, LICENSE.txt, credits README)
  assets/items/        weapons/ (sword/, dagger/), shields/ (shield/), consumables/, icons/
  tests/unit/          mirrors the source folders (see Tests)
  tests/integration/  tests/e2e/
  tools/               run_tests.sh; blender/ (headless Blender builds and previews of the
                       models); godot/ (headless SceneTree tools: UAL2 clips, zoo navigation)
  docs/architecture.md
```

Assets live under `assets/<type>/<owner>/` (characters by who they belong
to, items by item type), with a `source/` folder (gdignored) for the Blender
file each was built from. Naming follows the Godot GDScript style guide:
`snake_case` files, folders and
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
  duration, knockback, heavy flag, source node, and the parry/block marks
  the target's hurtbox sets. One per hit.
- `DamageCalculator.resolve(hit, armor)`: flat armor reduction minus
  penetration, never below zero. Pierce weapons set high penetration, blunt
  weapons lower penetration plus a stun. The single place to change the
  formula when armor arrives.

### Items and abilities

`items/item_data.gd`, `items/abilities/`

- `ItemData` (`Resource`): id, name, description, icon, weight, stacking,
  and `abilities: Array[ItemAbility]`. Base for every item.
- `ItemAbility` (`Resource`): hooks a system calls on the item:
  `modify_hit(hit)` (WeaponComponent), `on_equipped(wearer)` /
  `on_unequipped(wearer)` (EquipmentComponent), `on_consumed(user)`
  (ConsumableData). Add hooks as systems need them.
- Consumable effects: `HealAbility(amount)`, `RestoreStaminaAbility(amount)`,
  `CureInjuryAbility`. They find the user's `HealthComponent` /
  `StaminaComponent` by node name.
- `EquipmentData` (`items/equipment/`, extends `ItemData`): `slot`
  (`EquipmentComponent.Slot`), flat `armor`, and `mesh_scene` for modular
  clothing on the shared Mixamo skeleton (not drawn yet; a clothing visual
  will listen to `equipment_changed`). v0: `leather_cap`, `leather_vest`,
  `leather_gloves`, `cloth_trousers`, `leather_boots`.
- `ConsumableData` (`items/consumables/`, extends `ItemData`): `use_verb`
  and `consume(user)`, which runs every ability's `on_consumed`; dead users
  can't. v0: `health_potion` (heal 30), `bread` (heal 10, stamina 40).

### Inventory and equipment

`components/inventory/`, `components/equipment/`, `components/pickup/` ·
`Node`s on `character.tscn` (pickups only with the player brain)

- `ItemStack` (`RefCounted`): item and count. Runtime state, never in the
  Resource. Same item = same Resource or same non-empty `id`.
- `InventoryComponent`: the bag, a grid of cells (`grid_size` 40,
  `grid_columns` 8). Each cell holds one `ItemStack` or nothing, and items
  stay where they were put. `add_item(item, n)` tops up stacks then fills
  the first empty cells; `add_item_at(index, item, n)` aims at one cell;
  `move_slot(from, to)` moves, merges (same stackable item) or swaps;
  `remove_item(item, n)`, `remove_from_slot(index, n)`, `use_item`,
  `use_slot(index)`, `get_slot(index)`, `get_slot_count`, `get_stacks`
  (cell order), `count_of`, `has_item`, `clear`. A full grid grows by a row,
  so nothing is ever refused. Signals `changed`, `item_added`,
  `item_removed`, `item_used`, `weight_changed`.
- No capacity limit. Weight (bag plus equipped) can pass `carry_capacity`
  (30); each full capacity over cuts stamina regen by
  `overload_regen_penalty` (0.5), down to `min_regen_multiplier` (0.25). It
  writes `StaminaComponent.load_regen_multiplier`, separate from
  `regen_multiplier` (food, skills).
- `EquipmentComponent`: slots `MAIN_HAND, OFF_HAND, HEAD, BODY, HANDS, LEGS,
  FEET, CLOAK` (CLOAK last so saved slot numbers stay valid). MAIN_HAND is the WeaponComponent's `weapon` (no copy kept; empty =
  fists); a WeaponData always goes there. Other slots hold EquipmentData.
  `equip(item)` takes it from the bag if it is there and returns the old
  item to the bag (a weapon swap goes straight to the new weapon, not via
  fists); `unequip(slot)` puts it in the bag. `equip_from_slot(index)` and
  `unequip_to(slot, index)` do the same for one grid cell (the old item
  lands in that cell; onto a fitting item they swap). A newly equipped
  weapon goes on holstered (the wearer's WeaponVisualComponent is sheathed
  first). Worn armor + the hurtbox's own
  armor = `HurtboxComponent.armor`. `equipment_changed(slot, item)`; a weapon
  set directly on the WeaponComponent is reported too. OFF_HAND is the
  OffHandComponent's `shield` the same way (export `off_hand`, else the
  wearer's `OffHandComponent` child; no copy kept): a ShieldData always goes
  there, swaps go straight to the new shield, it goes on with the weapon
  sheathed (so on the back), and a shield set directly on the
  OffHandComponent is reported. Without an OffHandComponent, OFF_HAND holds
  EquipmentData. The inventory preview copies the shield too.
- `ClothingVisualComponent` (`components/visuals/`, on `void_creature.tscn`):
  draws worn clothing. An EquipmentData with a `mesh_scene` is a garment glb
  (`assets/characters/void_creature/clothing/<male|female>/`): the garment
  skinned to the shared Mixamo skeleton, imported with the same bone map and
  rest fixer as the body. Its MeshInstance3Ds are moved under the body's
  Skeleton3D in both model copies, their skins rebound by bone name, and
  dressed by `PixelModel.dress` (toon, outline, shadow); rebuilt on
  `models_rebuilt`. `female_mesh_scene` is the void_female fit (picked when the
  model glb's file name contains "female"). Hooded garments add
  `hood_up_mesh_scene` / `female_hood_up_mesh_scene`; `hood_up`
  (`toggle_hood()`, the `toggle_hood` action, H, via PlayerController) swaps
  them and sends `hood_changed`. While a hood is up `covers_hair()` is true
  and VoidAppearanceComponent hides TOP body shapes unless the shape has
  `fits_under_hood` set. The inventory preview copies worn clothes and the
  hood (`PlayerPreview.sync_clothing`). Skin under what is worn is not
  drawn: each garment's `hides_body` bits (EquipmentData) go into the void
  skin's `clothing_mask`, and void_skin.gdshader discards body vertices
  carrying those bits (baked into the void bodies' vertex colours by
  `tools/blender/bake_clothing_mask.py`). A cloak (`hides_clothes_under`)
  also hides the parts of other clothes baked as lying under it
  (`bake_clothing_mask.py`'s sibling `bake_cloak_cover.py` stores them in
  the garment's vertex alpha; toon_model.gdshader `hide_under_cloak`).
  Linen clothes (tunic, shirt, trousers, breeches, shorts) are built by
  `tools/blender/build_linen_clothing.py` (see its docstring) and lie in the
  zoo. The linen cloak (`linen_hooded_cape.tres`) is cloth
  simulated at runtime instead: an EquipmentData with `cloth`
  (`ClothCloakData`: cut as fractions of the wearer's skeleton, solver and
  collider settings) gets one `ClothCloak` (components/visuals) hung on the
  game-world copy's skeleton only; it draws and casts the shadow itself with
  `cloth_toon.gdshader` (toon_model's two-sided variant; both share
  `toon_model.gdshaderinc`), so in the pixel art modes it only casts the
  shadow. ClothCloak follows Kmitt's "How to make a Cloak/Cape in Godot 3.3"
  (a subdivided sheet pinned to bones, colliders on bones) but steps the
  sheet itself: Godot 4.6's SoftBody3D flapped like a flag at any damping.
  Verlet points with structure, shear and bend constraints; the top row is
  pinned to UpperChest and Left/RightShoulder; capsules on spine, hips, legs
  and arms (radii scaled by hip height) plus the wearer's floor height push
  it out after the constraint passes; only `world_inertia` (35%) of the
  wearer's travel reaches the cloth, so a jog sways it rather than streaming
  it; a jump of over 1 m in a step hangs it afresh; off screen it is carried
  along unsolved (`simulate_off_screen` for tests). The old
  baked cloak meshes are gone, though `build_linen_clothing.py` can still
  build them and `hides_clothes_under` / `bake_cloak_cover.py` still work
  for a meshed cloak. `ClothCloakData.hood` adds a `ClothHood`, after
  Justin's reference of a leather hood with a layered shoulder mantle: a
  skinned, unsimulated leather shell round the head (Head-weighted down to
  its neck ring, close on the skull, `hood_size` 0.92, its face opening
  closing above the brow, crown sagging back, `hood_droop`) over three
  stepped leather tiers (`ClothHood.mantle_point`; UpperChest, outer parts
  half on the collarbones; dark cut edges and lips) split only at the
  throat, where `ClothHood.create_clasp` adds a brass buckle on two straps
  plus rivets on the shoulders (UpperChest, both copies, meta `cloth_hood`).
  Hood down (not on the linen cloak) the shell is a flat pouch on the back.
  The cape hangs from under the mantle at the back: its two pinned rows
  (`ClothCloak.pinned_rows`) are `ClothHood.cape_anchor` points inside the
  middle and bottom tiers, on UpperChest, so where it is fixed is out of
  sight; it wraps 105° round the shoulders. With `hood_always_up` (the
  linen cloak) the hood is up whenever it is worn: `has_hood()` is false
  (H does nothing), `EquipmentData.wears_hood_up()` and `covers_hair()` are
  true, and `set_worn` sends `hood_changed` so hair hides. Otherwise
  `has_hood()` counts it and the `hood_up` setter swaps only the hood nodes
  (meta `cloth_hood`), so the cape keeps its motion. While a weapon or
  shield is equipped (`ClothingVisualComponent.is_armed`, on MAIN_HAND/
  OFF_HAND changes) `ClothCloak.set_parted` eases it (`part_seconds`) into a
  second cut, `rest_points(..., parted)`, swept back to `parted_wrap_degrees`
  (80°) behind the arms; pin offsets and link lengths are blended between
  the two cuts. Unparted, the arm capsules (forearms reaching 45% past the
  wrist over the hand) keep the cloth on their outside: cloth within an
  arm's radius sideways and up to 0.3 m on the torso side is put on the far
  side of the arm, level, away from the torso's axis. An arm reaching
  forward or held out sideways only collides normally. A point that swings
  more than 40° past the cut's wrap round the torso (a fast turn) is turned
  back round the torso's axis (`_keep_round_the_back`), so the arms can't
  trap the cape across the front. The hood and mantle are the cape's
  charcoal (Justin, after the leather reference), the tiers ending about at
  the shoulder joints. At 13 x 11 points
  the cape costs 2-4 ms per visible cloak per physics step here.
- `PickupComponent`: logic only, no UI. Each physics step lists the
  `ItemPickup`s (group `item_pickup`) within `reach` (1.8 m, ground distance)
  as `nearby` and keeps one `focused`. Score (`ReachScore`, shared with the
  LootComponent) = distance + `facing_weight` (0.4 m) per radian away from
  `FacingComponent.aim_vector`; lowest wins, and
  the focus only moves to an item `stickiness` (20%) better. `set_hovered()`
  (mouse over an item or tag) overrides the score.
  - Interact (F): letting go takes `focused`, however long it was held. It
    shows no UI. An empty reach takes nothing.
  - Hold `show_pickups` (Ctrl): reveal mode (`revealing`,
    `revealing_changed`). Facing, hover and `cycle_focus()` (`cycle_pickup`,
    Tab; holds until the body moves 0.5 m or turns 60°) choose; F takes
    `focused` and letting go of Ctrl takes nothing. `cancel()` (Esc, pause,
    window focus lost, death) forgets an F press and ends reveal mode until
    Ctrl is pressed again.
  - Touch (`touch_radius` 0.6 m): items with `ItemData.auto_pickup` are taken
    when some are already carried, unless `auto_pickup_blocked` (just dropped
    by the player, or refused; cleared once out of reach).
  - `refused(pickup)`: the inventory took nothing; the item stays. (The bag
    has no limit today, so only a custom inventory refuses.)
  Everything goes into the bag; weapons are never equipped by picking them
  up. Dead creatures can't pick up.
- `PickupPrompt` (`ui/pickup/pickup_prompt.gd`, `CanvasLayer` on
  `character.tscn`, player brain): the outline on the focused item (what F takes) whenever one
  is in reach; in reveal mode also a compact `LootTag` over it,
  "[F] Health Potion 1/3" (the key from `KeyCap.label_for(action)`). Consumes Esc while
  revealing (cancel); no other input.
- `LootLabels` (`ui/loot_labels/`, `CanvasLayer` on `character.tscn` (player brain)): in reveal
  mode only, one pooled `LootTag` (icon from `ItemIcons`, short name, category
  tint) per item within `nearby_distance` (6 m) and on screen. Placed with
  `unproject_position`; `resolve_overlaps()` moves colliding tags up and a
  thin line leads down to the item. Reports the hovered item.
- `PickupFeed` (`ui/pickup/pickup_feed.gd`): bottom-right lines
  "+ Health Potion x2" (repeats add up, fade after 2 s) and a shaking red
  "Bag full".

### ItemPickup

`entities/pickups/item_pickup.tscn` · `RigidBody3D` (group `item_pickup`,
layer 4 `items`, mask world + items)

- `item`, `count`. A physics object: it falls, tumbles and settles, then
  freezes (`landed`), so walking through loot doesn't scatter it. Items that
  come to rest balanced on an end (swords, bread) are laid down first.
  Creatures don't collide with items. Taking an item wakes ones resting on it.
- Joins `grass_trampler`: it flattens the grass it lies in, so small items
  stay visible.
- Never stacked: each holds one item. `count` means "spawn this many": above
  1 (placed, or set before `toss()`) it splits into singles at the end of the
  frame. Never piled: `toss(velocity, spin)` steers to a landing spot clear of
  other items (0.5 m or more), `scatter(pickups, center)` tosses a batch in a
  ring, and an item settling within 0.5 m of another hops clear.
- Passive: the PickupComponent finds it and calls
  `give_to(inventory)`, which takes exactly one item.
- Look: `ItemData.get_world_model()` (`model`; weapons and shields fall back
  to their `model_scene`), else placeholder boxes, built by `PickupModel`; centred on the body with a collision box fitted to it (at
  least 0.05 m thick for models, 0.08 m for boxes). Worn clothing uses a
  folded pile as its `model` (`assets/items/clothing/<id>_folded.glb`, built
  by `tools/blender/build_folded_clothing.py`), not the skinned garment.
- Drawn straight into the 3D scene at full resolution with the model's own
  imported materials (no pixel capture); it casts its own shadow.
- `set_highlighted(on)`: an `ItemOutline`, an inverted hull
  (`Mesh.create_outline`) around each of the item's meshes in a flat glow
  colour; the item's own materials are left untouched.
- Inventory and loot-tag icons (`ItemIcons`) are 96 px renders of the model
  with its own materials, drawn with linear filtering. Items without a model
  still use their hand-drawn pixel-art PNG, drawn with nearest filtering.

### Looting and containers

`components/loot/`, `components/inventory/item_transfer.gd`,
`ui/container/`, `ui/loot/`

```mermaid
flowchart LR
    Died["HealthComponent.died (NPC)"] --> Drop["DropOnDeathComponent<br/>weapon + shield → ItemPickups,<br/>armour → bag"]
    Died --> Lootable["LootableComponent<br/>(group lootable) → is_lootable"]
    Lootable -- inventory --> Bag["NPC InventoryComponent"]
    Loot["LootComponent (player)<br/>best lootable in reach"] -- "suppressed while it wins" --> Pick["PickupComponent"]
    Loot -- "F let go: loot_requested" --> Screen["ContainerScreen<br/>(pauses, two grids)"]
    Screen -- "ItemTransfer.move / quick_move / move_all" --> Bag
    Screen --> PBag["Player InventoryComponent"]
    Prompt["LootPrompt<br/>[F] Loot Void Soldier"] -- target --> Loot
```

- `LootableComponent` (`Node`, group `lootable`): makes an
  `inventory` (an InventoryComponent) something the player can open. With
  `health` set it opens only once that creature is dead (a corpse); without,
  whenever `enabled` (used by world storage). `is_lootable()`, `is_empty()`,
  `get_display_name()` (`display_name`, else the body's `get_display_name()`, else "Container"), `verb` ("Loot",
  "Open"), `get_world_position()` (`anchor` if set, else the creature
  model's root bone, since a ragdoll lands away from the body's origin, else
  the body). `notify_opened/closed()`, `is_open`, `opened`, `closed`,
  `lootable_changed`.
- `DropOnDeathComponent` (`Node`): on `died` it captures the positions of
  the drawn weapon and shield and drops each as an ItemPickup. Pickups ignore
  the corpse's ragdoll bones until it settles. With `stow_worn_items` enabled,
  worn and stowed gear join the corpse inventory. Fists drop nothing.
  The transfer is deferred because deaths can occur during physics.
  `drop_now()` transfers immediately. `dropped` reports the ground pickups.
- `LootComponent` (`Node`, on `character.tscn` (player brain)): each physics step (before the
  PickupComponent) picks `target`, the lootable within `reach` (1.8 m) with
  the best score (ground distance + `facing_weight` per radian off the
  facing, like pickups). It shares interact (F) with item pickups: it wins
  only when its score beats the best item in reach, and then sets
  `PickupComponent.suppressed` so no item is focused or taken. Holding Ctrl
  leaves F to the items. Letting go of F emits `loot_requested(target)`.
  `cancel()` (pausing, the menu closing) waits for F to be let go first.
- `ItemTransfer` (`RefCounted`, static): `move(from, i, to, j)` between two
  bags (into an empty cell, merge onto the same stackable item leaving the
  rest, otherwise swap; within one bag it is `move_slot`), `quick_move(from,
  i, to)` (anywhere, topping up stacks) and `move_all(from, to)`.
  `can_move` checks both inventories before a drop can swap stacks.
  `InventoryComponent.fixed_size` keeps the authored slot count, and
  `weapons_only` accepts physical weapons with one per cell. Adds and bulk
  transfers return the count actually placed. Creature bags grow by default.
- `ContainerScreen` (`ui/container/container_screen.tscn`, `CanvasLayer`
  layer 15, process mode Always): the loot menu. `bind(player)` reads the
  bag and connects the LootComponent's `loot_requested` to
  `open_container(lootable)`. Player's bag left, container right (title =
  its name, Take All, "Nothing left"), the selected item's details below.
  Each side is a `BagGrid` of the inventory's own `InventoryCell`s, each with
  `source` set to its bag: drag and drop within and between bags, double-click / Enter
  sends a stack to the other side. Opens and pauses like the
  InventoryScreen (both extend `ItemScreen`: pause menu blocked; not over
  another menu or for a dead owner); Esc, I or F close it (read in `_input`, before the inventory
  screen and pause menu see them). No dropping into the world from here.
- `worlds/shared/storage/` provides the Game Zoo chest, supply box and weapon rack.
  The chest starts empty on each world load and uses the lootable's signals
  to animate its lid and black interior during the paused screen. The box
  starts with bread and a potion. The Zoo rack starts with a sword, dagger
  and spear. Its mounts show the current inventory models and update when
  a stack moves. The rack uses weapon item data and excludes unarmed fists.
- `LootPrompt` (`ui/loot/loot_prompt.gd`, `CanvasLayer` on `character.tscn` (player brain)):
  "[F] Loot Void Soldier" (" (empty)" when empty) over the LootComponent's
  target.

### ChatBubble

`ui/chat_bubble/chat_bubble.gd` · `Control` (class `ChatBubble`, no scene)

Reusable speech bubble over a point in the 3D world, for NPC dialogue or
other prompts (nothing in the game shows one yet; loot uses `LootTag`). Screen-space UI drawn over the scene,
not through the pixel pipeline, so it stays crisp next to the
live-pixelated characters.

- Look: Justin's sketch. A hand-drawn black outline oval (slight `wobble`,
  `line_width` 3 px, unantialiased) with a small hooked tail at the bottom,
  white fill, black text. The oval grows to fit the content; the tail's tip
  is the anchor.
- Anchor: `follow(node, offset)` (tracks a Node3D each frame) or
  `anchor_at(point)`. It projects through the viewport's Camera3D and parks
  off screen when the point is behind the camera.
- Content: `set_text(text)`, `add_text(text, size, color)`,
  `set_content(control)` / `add_content(control)` for any Control (rows,
  lists), `clear_content()`, `get_content()`. `make_label()` gives a label
  in the bubble style; put a `KeyCap` in a row for button hints.
  `get_text()` joins the label text (tests).
- `popup()` (scale-and-fade pop, `pop_time` 0.1 s) and `dismiss()`;
  signals `popped_up`, `dismissed`.
- Put it under a CanvasLayer (or any canvas) of the viewport that renders
  the anchor.

### WeaponData

`items/weapons/weapon_data.gd` · extends `ItemData`

- Damage: `base_damage`, `damage_type`, `armor_penetration`,
  `heavy_damage_multiplier`, light/heavy stun and knockback, `hit_radius`.
  Heavy hits scale with charge: `heavy_min_power` (0.4) of the heavy bonus
  (extra damage, heavy stun, extra knockback) at zero charge, all of it at
  full charge (`WeaponComponent.heavy_power`, `build_hit(kind, charge)`).
  Stamina cost and reach don't change with charge.
- Stamina: light/heavy cost, `unskilled_stamina_multiplier` (default 2×),
  `required_skill` (empty means anyone is skilled, as with fists).
- Swing shape: `hit_arc_degrees` (120 for the sword, 90 fists and dagger, 60
  spear).
- Timing: `light_strike_time` (press to strike, 0.14 s for the sword),
  `light_recovery`, `heavy_charge_time` (time to max charge, 0.6 s for the sword),
  `heavy_recovery`.
- Visuals: `slash_effect` (ground swoosh, see Ground slash effect; null for
  fists). Model, grip and holster places and the attack clips
  (`AttackAnimation`) are in the Model and Animation groups.
- Parry (see ParryComponent): `parry_mode` (`PERFECT_ONLY` for fists),
  `parry_window` (0.25 s sword), `perfect_parry_window` (0.1 s sword, 0.08
  fists), `parry_recovery` (0.35 s), `parry_arc_degrees` (120) and
  `perfect_parry_stun_duration` (1.5 s: how long this weapon's wielder stuns
  an attacker it perfect-parries).
- v0 weapons in `items/weapons/`: `fists.tres`, `generic_sword.tres`,
  `generic_dagger.tres`, `generic_spear.tres` (piercing thrusts), and
  `generic_halberd.tres` (light thrust and heavy axe sweep) and
  `iron_longsword.tres` (sword swings and a heavy chop). The halberd and
  longsword reserve both hands and return off-hand gear to the bag. No on-hit modifiers
  (bleed or other damage over time) for now; the old bleed code was removed.
  Numbers are placeholders to tune in the Inspector.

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
  heavy: it charges while held and strikes the moment the button is
  released, at any point, after as long a hold as the wielder likes.
  `charge` (0..1) grows over the weapon's `heavy_charge_time` (the max
  charge) and then stays at 1; `is_charging_heavy()`. One press, one
  attack; holding through recovery does not repeat.
- Commitment and combos: `is_committed()` (light wind-up, strike, and the
  recovery up to the weapon's `cancel_window`, 0.55) holds the body still
  (`lock_movement_while_committed`). Presses mid-swing are buffered
  (`buffer_time` 0.35 s) and, once the window opens, cut the recovery and
  start the next attack (`recovery_canceled`, `chained`). `try_cancel_recovery()`
  for a dodge. `impact(hit, targets)` when a strike connects unparried.
- Facing is locked from the start of the wind-up to the end of recovery
  (move but not turn), and the strike uses the locked `aim_vector`.
- Weapon contact: `begin_active()` (CombatAnimator calls it when the clip
  reaches the attack's active frames; ignored while a heavy charges) calls
  `WeaponComponent.perform_attack(kind, charge)` (pays stamina; heavy hits
  scale with charge) and `HitboxComponent.begin_swing(hit)`; `end_active()`
  ends it, and so does the attack ending. Each `contact_made` is an
  `impact(hit, [target])`, or `parried(hit)` (a perfect parry cancels and
  stuns as before). A swing whose active frames never began goes live at
  the strike. With nothing to track (`HitboxComponent.can_track()` false:
  no weapon model or strike bones, or `track_weapon` off) the strike is the
  old area strike, `HitboxComponent.strike` along the locked aim.
  Exhausted wielders swing slower
  (`StaminaComponent.get_attack_speed_multiplier`).
- `get_animation_speed()`: a charging heavy stretches the opening frames of
  the light swing over the charge (`light_strike_time / heavy_charge_time`)
  and holds the pose (speed 0) once fully charged, so heavy reuses the light
  animation with different timing.
- Signals `attack_started(kind)`, `strike_in(seconds)` (real time to the
  strike, for effects and NPC parries; light only, since a heavy strikes on
  release), `struck(kind, targets)`, `attack_finished`, `parried(hit)`.
  `cancel()` drops the attack (death, weapon swap, stun).
- A parried strike: a normal parry just plays the recovery; a perfect parry
  cuts the swing (`cancel()`, back to READY) and emits
  `stunned(hit.parry_stun_duration)`, which the body passes to its
  StunComponent.

### HitboxComponent

`components/hitbox/hitbox_component.gd` · `Node3D` (at 0.65 m, chest height)

- Tracked swings: `begin_swing(hit)` .. `end_swing()`. The striking
  segments (`get_segments()`): each drawn weapon's blade from
  `WeaponData.blade_start` to its tip (`WeaponVisualComponent.get_blade_segment`,
  on the game-world model copy; the tip is the model's top unless
  `blade_end` is set), or for a model-less weapon its `strike_bones`
  (fists: both hands, `bone_strike_length` 0.12 m). Every physics frame
  the segments are swept from the last frame's pose to this one, turning
  about the shoulders (`pivot_height`, `arc_lerp`) in sub-steps of at most
  `substep_degrees` (6) or `substep_distance` (0.12 m), so a two-frame
  strike can't skip a body. Rays are cast along the blade at every
  sub-step and along the paths of `blade_samples` (4) points on it,
  against hurtboxes (layer 3) and raised shields (`ShieldGuard`, layer 4).
  One contact per body: the shield's when the frame touched both, then in
  the order the blade got there. Each body is struck once per swing
  (`struck`). The HitData gets `has_contact`, `contact_point`,
  `contact_motion`, `struck_shield` and, from the contact,
  `height` (`HurtboxComponent.get_height_at`). `contact_made(target, hit,
  damage)` for every contact, `hit_landed` for the unparried ones; a parry
  ends the swing. `max_swing_time` (2 s) ends a forgotten one.
- `track_weapon` (on): off makes every swing an area strike (tests that
  step bodies by hand, where the skeleton never moves the attachments).
- `tools/godot/probe_weapon_contact.gd` prints each attack's real reach and
  which distances it connects at (with `block`: against a raised shield).
- `strike(hit, direction, radius, arc_degrees)` (fallback): a one-off sphere query
  against physics layer 3 (`hurtboxes`), keeps hurtboxes whose origin is in
  the front arc, skips `own_hurtbox`, nearest first, and calls
  `receive_hit` on each until one parries (`hit.parried`): the targets
  behind it are not hit. Returns the hurtboxes the hit reached. Emits
  `hit_landed(target, damage)` for each one that took it (not the parrier).
- No lingering Area3D either way: rays and queries run only while the
  weapon is live. Static `is_in_arc` is the arc test.

### HurtboxComponent

`components/hurtbox/hurtbox_component.gd` · `Area3D` on layer 3
(`hurtboxes`), mask 0, not monitoring

- `receive_hit(hit) -> float`, in order:
  1. Parry: `parry.try_deflect(hit)`. Parried = nothing at all is applied
     (no damage, stun or knockback); `hit_parried(hit)`, returns 0.
  2. Armor via `DamageCalculator`.
  3. Block: `off_hand.absorb(hit, damage)` takes the shield's share and sets
     `hit.blocked`. A blocked hit causes no stun, and
     its knockback is scaled by `1 - damage_reduction`.
  4. Damage to `health`, then `knocked_back`,
     `stunned`, `hit_received` signals.
  Dead owners ignore hits. One HitData can reach several targets, so
  `hit.blocked` is reset first; the HitData's own numbers are never changed.
- `get_height_at(point)`: HIGH above `high_from` (0.8) of the shape's
  height, LOW under `low_below` (0.42), MID between. Tracked hits take
  their height from where the blade landed.
- `armor` is set by `EquipmentComponent` (natural armor + worn armor) on
  creatures that have one; a flat value otherwise.

### OffHandComponent

`components/combat/off_hand_component.gd` · `Node`

- Holds the off-hand `shield` (ShieldData). The body decides when blocking
  is allowed (`set_blocking`); a VoidCreature holds it while the block
  button is down with a shield and the weapon drawn and ready.
- `is_blocked(hit)`: a tracked hit (`has_contact`) is blocked only when the
  blade met the raised shield (`struck_shield`): one that comes round it,
  over it at close range or from behind lands. An area strike is blocked
  from inside `block_arc_degrees` of the aim (with a Node3D source).
- `ShieldGuard` (`components/combat/shield_guard.gd`): an Area3D box round
  the shield mesh plus `ShieldData.guard_padding` (0.1 m), built by
  ShieldVisualComponent on the game-world copy and following the arm. It
  sits on layer 4 (`shields`) only while blocking.
- `absorb(hit, damage)`: a blocked hit loses `damage_reduction` (70%), paid for in stamina
  (`stamina_per_blocked_damage`); what stamina can't pay gets through.
  Marks `hit.blocked`; `hit_blocked(hit)`. Blocking slows movement
  (`move_multiplier` 0.6).
- Guard break: a block that empties the stamina drops the block, emits
  `guard_broken(hit)` and then `stunned(ShieldData.guard_break_stun)` (0.6 s),
  which the body passes to its StunComponent.
- A shield press also opens the parry window (ParryComponent): a hit inside
  it is parried; after it the hold is a normal block.

### ParryComponent

`components/combat/parry_component.gd` · `Node` (every VoidCreature)

- One `block` button (right mouse / LB). With a shield, holding blocks
  (OffHandComponent). Without one (weapon or fists) only the press counts:
  it opens a parry window; holding does nothing more, the button has to be
  let go and pressed again.
- `update(held, delta, allowed)` each step from VoidCreature (allowed = the
  weapon is ready and no swing is under way, a shield also needs the weapon
  drawn); the press edge calls `try_parry()`. A press while not allowed is
  lost.
- Phases: READY → WINDOW (the weapon's `parry_window`, counted from the
  press; only `perfect_parry_window` for `PERFECT_ONLY` weapons) → RECOVERY
  (`parry_recovery`: open to hits, no attacking or parrying, no stamina
  cost) → READY. A parry skips the recovery.
- `try_deflect(hit)` (asked by HurtboxComponent first): parries a hit whose
  source is a Node3D inside `parry_arc_degrees` of `facing.aim_vector`
  while the window is open. Inside `perfect_parry_window` it is perfect.
  Heavy hits and `PERFECT_ONLY` weapons only parry perfectly. Marks the hit
  (`parried`, `perfect_parry`, `parry_stun_duration` from the defender's
  weapon when perfect) and emits `parried(hit, perfect)`.
- Normal parry: the defender takes nothing; the attacker is not stunned. Perfect
  parry: the same, and the attacker's swing is cut and it is stunned
  (MeleeAttackComponent). No riposte bonus.
- Symmetric: the player and NPCs parry each other with this same code.
- Signals `parry_started`, `recovery_started`, `parried(hit, perfect)`.

### StunComponent

`components/combat/stun_component.gd` · `Node` (every Creature)

- `stun(duration)`: a longer stun replaces a shorter one, never the reverse.
  `is_stunned()`, `time_left`, `tick(delta)` (from `_physics_process`),
  `clear()`. Signals `stun_started(duration)`, `stun_ended`. Cleared on death
  and by `Creature.revive()`.
- Sources, all signals named `stunned(duration)` that the body connects:
  `HurtboxComponent` (heavy and blunt hits; Creature), a perfect parry
  (`MeleeAttackComponent`) and a broken guard (`OffHandComponent`), both
  connected by VoidCreature.
- A stunned Creature ignores its controller's move, aim and turning (it
  slows to a stop). A VoidCreature cancels its attack and drops its block
  and parry; buttons held through the stun count again only once let go.
  NpcController lets go of every button and keeps its state.
- Visuals: CombatAnimator plays `hit_knockback` and holds its stagger pose
  until `stun_ended` (a guard break plays `hit_heavy` first); a `stun`
  visual state ranks above attack and hurt (without stun art the body
  stands in its idle); StunIndicator spins a placeholder ring of stars over
  the head; the player gets a faint red StunVignette.

### CombatHitStop

`components/combat/combat_hit_stop.gd` · `Node` (one per body, optional on a
Creature)

- `freeze(duration, scale)`: this body's clock runs at `scale` (0.02-0.05)
  for `duration` real seconds (at most `max_duration`, 0.15); a second freeze
  only lengthens. `get_time_scale()`, `is_active()`, `clear()`,
  `freeze_started` / `freeze_ended`. The Creature ticks it with the real
  step at the end of each physics step and runs the whole body on it
  (PixelModel `local_time_scale`, MovementComponent `time_scale`, attack
  timing, CombatAnimator, WeaponVisualComponent). Never touches
  `Engine.time_scale` or `SceneTree.paused`.
- Blows: the attacker on `MeleeAttackComponent.impact`, the victim through
  CombatReceiver, both for the HitData's `hit_stop_duration` /
  `hit_stop_scale` (WeaponData `light_hit_stop` 0.07, `heavy_hit_stop` 0.1,
  `hit_stop_scale` 0.03). Parries freeze both duelists (`PARRY` 0.08,
  `PERFECT_PARRY` 0.12). Replaces the old global `HitPause`.
- Details and the pipeline: [combat_animation.md](combat_animation.md).

### CombatReceiver

`components/combat/combat_receiver.gd` · `Node`

- On the hurtbox's `hit_received`: freezes its body's CombatHitStop, then
  (not blocked, swinging, stunned or dead) plays a flinch picked by the side
  the blow came from (`direction_of`), where it lands (`HitData.height`) and
  its weight: `hit_<side>_<high|low>_<light|heavy>`, else
  `hit_<side>_<light|heavy>`, else `hit_light` / `hit_heavy`, at
  `reaction_speed` (1.6). `flinched` signal. Took over the hit reaction
  CombatAnimator used to play. The library has back/left/right for light
  (Paragon Crunch) and heavy (Greystone); the front is Mixamo's.
- Every hit (blocked or busy ones weaker) also calls
  `PixelModel.recoil(push, height, strength)`: `HitRecoilModifier` (one per
  model copy, after BodyMotion) springs the spine, head, hips and shoulder
  turn along the exact attacker-to-victim line; high snaps the head, low
  folds over the gut. It runs on the body's own clock, so the hit-stop holds
  it.
- On the hurtbox's `knocked_back(strength, source)`:
  `MovementComponent.push(line * strength * knockback_speed)`. The push rides
  on top of walking and root motion and decays by `knockback_decay` (9/s,
  distance = speed / decay).
- `HitData.height` (MID, HIGH, LOW) comes from the attack's
  `AttackAnimation.hit_height`, set by CombatAnimator on
  `WeaponComponent.attack_performed`. Hooks and the sword overhead are high,
  the dual rising cut low, the rest mid.

### RootMotionComponent and RootMotionBaker

`components/animation/root_motion_component.gd` · `Node`;
`components/animation/root_motion_baker.gd` · static helper

- PixelModel extracts the playing action's root motion with a small
  AnimationTree on the game-world copy (`RootMotionTree`,
  `root_motion_track = ^"RootMotion"`, the clips cut down to that track) and
  `get_root_motion_position()`, in world metres (skeleton `motion_scale` and
  global basis). `get_root_motion_weight()`: full for a full-body action
  standing, 0 jogging or upper-body only, times the attack's body_weight.
- `RootMotionComponent.apply(delta)` (top of every Creature physics step)
  hands it to MovementComponent (`root_motion_velocity`, `root_motion_weight`);
  `move_and_slide` stops it at walls; `stop_at_ledges` drops steps off a
  ledge. `is_driving()`, `driving_changed`. NpcController lets go of its
  move input while it drives and repaths when it stops.
- `RootMotionBaker.bake(clip, mode)` moves a clip's ground travel into the
  `RootMotion` track: from a mocap Root bone (`ROOT_BONE`) or from the hips
  (`HIPS`, the hips keep their first ground spot). `tools/godot/bake_root_motion.gd`
  bakes files on disk. Baked: `hook_punch(_left)`, `sword_heavy`,
  `hit_light`, `hit_heavy`.

### Relaxed hands

- FistModifier curls open hands to `relaxed` of a fist; PixelModel sets it
  from `hand_relaxed` (0.35, standing) to `hand_relaxed_jog` (0.55) with
  the jog blend, so hands hang loosely cupped instead of flat with the
  fingers straight out. A fist (weapon, punch) still closes fully.
- `rerig_void_hands.close_fingers` draws MakeHuman's splayed fingers 30%
  closer together at the tips (marks the .blend `fingers_closed` so it
  runs once).

### Holding things

- A hand round a handle (`set_fist(side, true, true)`: the drawn weapon,
  both hands if two-handed, and the shield hand) curls only to
  `grip_curl_degrees` 58 / `grip_tip_curl_degrees` 75, so the fingers wrap
  it; a punch still folds to 95 / 85.
- Thumbs have bones `HandThumb1/2` (unmapped, so no clip moves them;
  `rerig_void_hands.add_thumbs`); FistModifier swings them towards
  `thumb_closed`.
- Weapon and shield `hand_position` puts the handle under the knuckles
  (about 7.7 cm along the hand, 3 cm into the palm). BoneFrames scales it
  by wrist-to-knuckle length over `REFERENCE_PALM` (void_male), so the
  smaller female hand holds closer in.

### ContactShadow

`components/visuals/contact_shadow.gd` (+ `.gdshader`) · on `void_creature.tscn`

- Soft black patches on the ground: a wide faint one under the hips
  (`body_radius` 0.34 m, `body_strength` 0.6) and one under each foot
  (`foot_radius` 0.15 m, `foot_strength` 0.85) that fades as the foot
  lifts (gone `foot_fade_height` 0.18 m up). The sun's shadow falls well
  off to the side, so nothing dark touched the ground at the feet and the
  black voids read as hovering. Follows the drawn skeleton
  (`PixelModel.get_simulation_skeleton`), placed after the animation
  (`process_priority` 100), drawn `lift` 1.5 cm above the body's origin.

### BoneFrames

`components/visuals/bone_frames.gd` · static helper

- Shared by WeaponVisualComponent and ShieldVisualComponent to hang items
  on a humanoid skeleton: `attach` (a BoneAttachment3D), `find_skeleton`,
  `hand_target` (the hand frame: along the hand, the character's front),
  `body_target` (the model's own axes at a bone) and `bone_offset` (a
  model-space target turned into the offset under the attachment), all from
  the rest pose so they hold for any humanoid on the shared bone map.
- WeaponVisualComponent's draw moves the weapon to the hand when the hand
  gets to the hilt, not at a fixed time: from `draw_grab_time` on, once the
  hand's grip point is within `GRAB_REACH` (0.1 m) of the sheathed grip, or
  turns away from it inside `GRAB_NEAR` (0.22 m), and at the latest
  `MAX_GRAB_WAIT` (0.25 s) later. With the spine and hips partly the
  locomotion's, the hand reaches the hilt a few frames after the clip's
  own grab frame (it used to take the sword 25 to 30 cm early) and passes
  10 to 15 cm in front of it.
- Two-handed weapons: `WeaponData.grip_offset` slides the main hand along
  the shaft (the halberd is held 0.4 m toward the butt, so little pole sits
  behind the hand), and `support_grip_offset` places the left hand further
  up. TwoHandedGrip (`two_handed_grip_modifier.gd`) puts the left hand
  there; when that's out of the arm's reach it first slides the hand down
  the shaft (`slide_to_reach`, keeping `MIN_HAND_GAP` 0.12 m from the main
  hand), and only then pulls the weapon in. `weapon_contact_test.gd`
  checks the spear and halberd shafts stay 14 cm clear of the spine
  through their attacks.

## UI and scenes

Placeholder styling everywhere (default Godot theme, flat colour
backgrounds); the look gets decided after v0. Every menu focuses its first
button so keyboard and gamepad work without a mouse.

### SceneRouter (autoload)

`autoload/scene_router.gd`

- `goto_main_menu()`, `goto_character_customization()`, `goto_map_select()`, `goto_map(map)`,
  `reload_current_map()`, `quit_game()`. `goto_map` remembers the map and
  loads the Game scene (`GAME_PATH`), which loads the map's world. Each scene change unpauses the tree
  and emits `scene_change_requested(path)`.
- Remembers `current_map` so Retry reloads the right map (dying in the zoo
  resets the map). Going to the main menu forgets the map. The confirmed
  `player_look` lasts until the process exits. Game applies it to a copy of
  its player profile when spawning into a routed map.
- `navigation_enabled = false` records `last_requested_path` without loading
  anything, for tests.

### MapData and MapCatalog

`world/maps/`

- `MapData` (`Resource`): id, display name, description, `scene_path` (the
  World scene),
  optional preview texture.
- `MapCatalog` (`Resource`): ordered `maps` list. `map_catalog.tres` holds
  `game_zoo.tres` only. Add a map by adding a Resource, no code.

### MainMenu

`ui/menus/main_menu/` · `Control`, the project's main scene

- Title, Start Game, Exit Game. Signals `start_game_pressed`,
  `exit_game_pressed` → router opens character customization or quits.

### Character customization

`ui/character_customization/` · `Control`

- `CharacterCustomization` accepts a catalog of `CharacterRace` resources,
  a base `VoidData`, and an optional initial `CharacterLook`. It edits a
  draft with a live preview and emits `confirmed(look)` or `canceled`.
- `CharacterRace` supplies body models and the compatible hair and facial
  hair styles. `CharacterLook.apply_to(profile)` copies a player or NPC
  profile, applies the body model, gait and appearance, and preserves the
  caller's stats and loadout.
- `PlayerCustomization` seeds the editor from `SceneRouter.player_look`.
  Continue confirms the draft and opens Map Select. Back and Escape return
  to the main menu.

### MapSelect

`ui/menus/map_select/` · `Control`

- Builds one button per `MapData` in `catalog` (tooltip = description), then
  Back. `map_selected(map)` → `SceneRouter.goto_map`; Back or `ui_cancel` →
  character customization.

### PauseMenu

`ui/menus/pause_menu/` · `CanvasLayer` (layer 10, process mode Always)

- The `pause` input action (Esc, gamepad Start) toggles it. Opening pauses the
  scene tree; Resume closes and unpauses. Main Menu and Exit Game go through
  the router.
- `can_pause` lets another overlay block it (the death screen and the
  inventory screen do). While it is false the pause action is left
  unhandled, so the inventory gets Esc.

### DeathScreen

`ui/menus/death_screen/` · `CanvasLayer` (layer 20, process mode Always)

- With `ragdoll` (the player's) it waits after `died` until the body lies
  still, at most `max_wait` (2 s, not counting time paused). Without, at once.
- Set `health` to the player's `HealthComponent` and it shows on `died`
  (or call `show_screen()`). Pauses the tree, closes and disables
  `pause_menu`. Retry → `SceneRouter.reload_current_map()`; Main Menu →
  main menu.

### Zoo world (arena ring)

`worlds/zoo/zoo.tscn` · a `World`

- A round zone about 124 m across on a 140×140 m ground collider, with sun,
  sky, `%PlayerSpawn` (0, 0, 6.5) and a `hint` for the help text. No player,
  camera or menus: the Game brings those. `Edge` (a `RingWall`, radius 62 m,
  96 boxes) keeps everything in, behind a ring of 60 boulders. More rocks lie
  between the arenas; `Pebbles` scatters 1800 pebbles over 120×120 m, off the
  training ground and the arenas.
- `TrainingGround` is an `Arena` at the centre (radius 10 m, stone):
  - `%FemaleDummySpawner` (0, 0, -5) puts up the Void Dummy (no brain, no
    loot) to hit; it gets back up 3 s after it dies.
  - `Display` lays out every item in the game as `ItemPickup`s, with floating
    `Label3D` names: the sword (`%SwordPickup`), dagger, spear, wooden
    shield, iron halberd and iron longsword in a row; three potions and three breads to the east;
    all eleven garments in a row to the south. Items start 0.6 m up and drop
    onto the ground when the zoo loads; stacks split into single items.
  - Four crates stand just off it (r ≈ 13 m) as navigation obstacles.
- `Arenas` holds twelve `Arena`s (radius 8 m, alternately dirt and stone) on a
  42 m circle, `Arena01` due north and the rest clockwise every 30°. Each has
  a sign facing the centre. Fill one by putting spawners or props under it.
  - `Arena01` "Voids": `%VoidPackSpawner` spawns one Void Soldier with a
    drawn sword, a wooden shield, and linen trousers. The Soldier respawns
    after 10 s, with six spawns in all. The camp lies outside the Soldier's
    notice range from the player spawn.
  - `Arena02` "Wolves": `%WolfSpawner`, a pack of three (`max_alive` 3) spread
    3.5 m round the arena centre at least 2 m apart, side-on (`facing` EAST); a
    dead wolf comes back after 10 s. The wolves defend their territory.
  - `Arena03` to `Arena12` are empty and signed "Arena N: empty".
- `%DeerSpawner` spawns two skittish deer in the southeast meadow at (16, 0, 12).
- `%Navigation` (NavigationRegion3D) uses `zoo_navigation_mesh.tres`, baked
  from the static colliders in the `navigation_source` group (Ground, Edge,
  Props and Rocks; agent radius 0.5 m). Bake it again after moving a crate or
  rock: `godot --headless --path . -s tools/godot/bake_zoo_navigation.gd`.
  The mesh floats 0.5 m over the ground, so the agents use
  `path_height_offset` 0.5.
- `tools/godot/capture_zoo_overview.gd` renders a top-down overview, the
  training ground and the two filled arenas (needs a window).

### Arena

`worlds/shared/arena/arena.gd` (`Arena`, `Node3D`, `@tool`) marks a round patch
of bare ground. `title` (sign text; empty = no sign), `radius`, `ground`
(`GrassSurface.Surface`), `grass_field`, `curb_models` with `curb_spacing`
and `curb_size_range`, `sign_direction` and `sign_height`.

- On `_ready` it builds an internal `Decor` child: curb stones round the edge
  (no collision, no navigation) and a post with a billboard `Label3D`.
  Content added under the arena is untouched.
- In game it hands `grass_field` a `GrassSurface` circle from
  `make_surface()`, which paints the ground and keeps tufts off it. Arenas
  listed before the grass add theirs before it builds; a later one calls
  `rebuild()`.
- `contains(world)` tests a point against the circle, ignoring height.

### RingWall

`worlds/shared/props/ring_wall.gd` (`RingWall`, `StaticBody3D`) builds
`segments` invisible box colliders on a circle of `radius` when it enters the
tree (`height`, `thickness`), so the navigation bake and the game see the
same wall.

### GrassField

`worlds/shared/grass/grass_field.gd` (`Node3D`) streams foliage in camera-centred
chunks. Each chunk instances a shared mesh of five opaque, curved blades.
Seeded rotation and spatial height noise vary the silhouettes. Broad, slow
gusts roll across the field, bending the tips and catching the light. Grass
casts no shadows.

- **Placement.** A seeded density image combines the field's base density,
  noise, authored grass-free surfaces and the box or hull footprints of
  nodes in the `grass_blocker` group. The field creates instances
  only for accepted roots. Each `GrassSurface` resource defines a local XZ
  polygon for a road, stone or bare dirt. That polygon supplies both the
  rendered patch and the grass exclusion, with a margin for leaning blades.
  In Game Zoo the arenas add theirs at load and they sit over the ground collider.
- **Interaction.** Nodes in the `grass_trampler` group stamp a disc.
  `stamp_trample_sector(origin, aim, radius, arc)` handles sword swings
  through the `grass_field` group. Each occupied chunk has an R8 trample
  image. Only stamped texels decay, and only dirty chunk textures upload
  on the trample tick. Stamps can cross a chunk boundary.
- **Range.** Grass covers everything the camera can see out to
  `draw_distance` (48 m). `density_at_distance()` and the shader share one
  curve: full density inside 40 % of `detail_distance` (24 m), thinning to
  `far_density` (half) by `detail_distance`, then fading to nothing over the
  last `edge_fade` (20 %) of the draw distance. Far tufts that remain spread
  up to 1.7× wider so the thinned field still covers the ground.
- **Scale.** Chunks within `draw_distance` of the camera exist. A field that
  fits inside that range (Game Zoo) builds every chunk on `rebuild()`.
  Larger fields stream two chunks per frame, those inside the camera frustum
  first, then the nearest. The renderer frustum-culls each chunk by its
  `custom_aabb`. Each chunk submits a ranked subset of its tufts based on
  distance and the mesh uses fewer ribbons at lower detail. The density image
  still covers the whole field. Larger worlds can supply separate fields with
  their terrain sections to keep that image bounded.
- **Wind.** `wind_wavelength` (9 m), `wind_speed` (1.1 m/s), `wind_strength`
  and `wind_direction` feed the shader. A seamless noise texture scrolls along
  the wind, stretched wider across it than along it, under a slow sway. A
  gust takes several seconds to pass a tuft.
- **Review.** `tools/godot/capture_grass.gd` renders three zoo views (needs a
  window), saves wind frames and logs the grass render cost with and without
  the field.

### InventoryScreen

`ui/inventory/inventory_screen.tscn` · `CanvasLayer` (layer 15, process mode Always)

- `bind(creature)` reads its `InventoryComponent` and `EquipmentComponent`.
  The `inventory` action toggles it, Esc closes it. Opening pauses the tree
  and sets the pause menu's `can_pause` false (restored on close); it won't
  open over the pause menu or when the owner is dead.
- Fixed-size panel (920 x 470); the bag scrolls inside it when it grows.
  Left: equipment slots as icon cells around a `PlayerPreview`. Right:
  weight ("Weight 4.5 / 30.0", flags overload), the bag as an 8-wide grid
  of `InventoryCell`s (icon plus stack count), the selected item's details
  and Use/Equip/Unequip (label follows the item) and Drop (one item).
- `ItemScreen` (`ui/inventory/item_screen.gd`): the base of this screen and
  the ContainerScreen. Pausing and blocking the pause menu, the selected
  cell and its details (`ItemData.get_details()`), and `_connect_cell()`,
  which wires a cell's signals and forwards drops on it to the screen's
  `can_drop` / `handle_drop` (`Control.set_drag_forwarding`).
- `BagGrid` (`ui/inventory/bag_grid.gd`, `GridContainer`): one
  InventoryComponent as cells; grows with the bag and emits `cell_created`.
- `InventoryCell` (`ui/inventory/inventory_cell.gd`, `PanelContainer`): one
  bag cell or equipment slot. It knows no screen: a click emits
  `select_requested`, double-click or Enter `activated` (use, equip, or take
  off), and dragging hands over an `InventoryDragData` (kind, index,
  `source` bag). Drops: bag to bag (`move_slot`), bag to a slot the item
  fits (`equip_from_slot`), slot to bag (`unequip_to`).
- The dimmed backdrop forwards drops to the screen: an item dragged off the
  panel and let go there is dropped into the world: a bag cell drops its
  whole stack, a slot drops the worn item (`drop_payload_to_world`).
- Drops spawn an ItemPickup `drop_distance` 0.5 m in front of the owner at
  `drop_height` 0.7 m and toss it forward; it ignores collisions with the
  owner so it never lands on them, and falls once the screen closes and the
  tree unpauses.
- `PlayerPreview` (`ui/inventory/player_preview.gd`, `SubViewportContainer`
  240 x 360, process mode Always): a copy of `void_creature.tscn` in its
  own World3D with the owner's data, appearance and held weapon (drawn or
  holstered like the owner's), idling while the game is paused, turned to
  a three-quarter view (`start_yaw`) so a holstered weapon shows. No physics,
  collision or grass trampling. Ctrl + drag on it to turn it. Built on open, freed
  on close. Worn clothing will show once clothing meshes exist.

### Item icons

`items/item_icons.gd`, `assets/items/icons/`

- `ItemIcons.get_icon(item)`, in order: `ItemData.icon` when set; else a
  render of the item's 3D model (`ItemData.get_world_model()`), made once per item id in a small transparent SubViewport
  (own World3D, orthographic three-quarter view; long blades laid on the
  diagonal) and cached; else `assets/items/icons/<id>.png`; else
  `assets/items/icons/unknown_item.png`. Renders are drawn smooth, PNGs with
  nearest filtering. Used by the inventory; world labels can use it too.
- The PNGs are 16 x 16 placeholder pixel art for items without a model yet
  (the armour pieces), plus the unknown icon.

## Input actions

Set in `project.godot` (Project Settings > Input Map):

- `pause`: Esc, gamepad Start.
- `move_forward/back/left/right`: WASD, left stick.
- `aim_up/down/left/right`: right stick, turns the camera (as does the mouse,
  without an action).
- `attack`: left mouse button, right trigger. Tap = light, hold = heavy.
- `zoom_in/out`: mouse wheel, D-pad up/down.
- `interact`: F, gamepad X. Takes the best item in reach, or loots the
  body (container) in front when that is the better choice. Closes the loot
  menu.
- `show_pickups`: Ctrl. Hold to show the loot and choose; Esc cancels.
- `cycle_pickup`: Tab. Next item in reach, while show_pickups is held.
- `inventory`: I, gamepad Back.
- Built-in `ui_*` actions drive menu navigation.

Physics layers: 1 `world` (ground, crates, bodies), 3 `hurtboxes`, 4 `items`
(ItemPickups; not named in `project.godot` yet), 5 `ragdoll` (corpses).

## Tests

gdUnit4 suites, run headless with `GODOT_BIN=/path/to/godot tools/run_tests.sh
[res://tests/...]` (or the gdUnit4 panel in the editor). The runner gets `-c`,
so a failing test never hides the tests after it in its suite.

- `tests/unit/` mirrors the source tree: the tests for `<folder>/<script>.gd`
  are `tests/unit/<folder>/<script>_test.gd` (for example
  `components/combat/parry_component.gd` ->
  `tests/unit/components/combat/parry_component_test.gd`). One suite per
  script; a scene is tested through its root script (`wolf.tscn` ->
  `tests/unit/entities/creatures/wolf/wolf_test.gd`).
- `tests/integration/`: several real systems together (`melee_hit_pipeline`,
  `parry_duel`) or the real Game scene with the zoo (`zoo_scene`,
  `player_in_zoo`, `npc_in_zoo`, `corpse_looting`).
- `tests/e2e/menu_flow_test.gd`: main menu, map select, zoo, following the
  router's requests with real scenes.
- Every suite starts with a `##` line saying what it covers, builds what it
  needs in `before_test` (or per test) and frees it in `after_test` or with
  `auto_free`, so each test stands alone and the order never matters. Tests
  that change global state (the tree's pause, `Engine.time_scale`) put it
  back in `after_test`.

## Next components (planned order)

0. HUD (health and stamina circles). ~~An AI controller so a generic
   humanoid enemy can use the VoidCreature scene.~~ Done: NpcController,
   phase 1 (distance-based senses, light attacks, one target group).
1. Hit feel: knockback and stun reactions (the hurtbox already emits them),
   screen shake and a hit pause on heavy impacts; walk_attack art while
   moving.
2. ~~Block and parry: shield full block with stamina drain, weapon/fist parry
   windows, parry stun.~~ Done: ParryComponent, OffHandComponent (block,
   guard break), StunComponent, NPC parries and shield guard.
3. Dodge (sidestep) with weight-based distance.
4. ~~Wolf bite as a natural-weapon `WeaponData`.~~ Done.
5. ~~Inventory and equipment slots, consumables (potions, food).~~ Done (basic):
   see Inventory and equipment. Later: clothing visuals from
   `EquipmentData.mesh_scene`. NPC bags and corpse looting done (Looting and
   containers). The Game Zoo includes an empty stash chest, a supply box and a weapon rack.
6. Vision, hearing and AI components for enemies.

### NPC authoring and playtests

Main Menu → Settings → Admin Tools → NPC Creator opens the shared humanoid
appearance controls with an NPC library and a starting loadout editor.
Saved drafts live under `user://npc_library`. The Inspector picker lists saved
drafts and NPC profiles in `entities/characters/void_npc/configs/` by name,
marked **Named** or **Generic** using the profile's `unique` flag. Choosing a
local draft embeds a copy in the map. To apply later edits, select the draft
again. Export a `CharacterData` to the configs folder to reuse it as a shared
project resource, or assign it directly through the `character_data` field.
An authored `CharacterLook` chooses the model and appearance using the
profile's body resource for stats. Existing profiles can continue to supply
their body and appearance directly.

A loadout has fixed equipment, guaranteed bag entries and independent
inventory pool entries with a chance and quantity range. Each new character
rolls the pool into its own inventory. On death, drawn hand items become
ground pickups. Stowed gear and worn equipment join the existing inventory in
the corpse loot window.

Test in Zoo takes the current draft into a temporary map session and spawns
it with the normal character setup. The playtest's pause and death menus can
return to the same draft. Named NPCs use the profile's `unique` flag.
