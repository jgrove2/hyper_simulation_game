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
        Weapon["WeaponComponent"]
        StaminaA["StaminaComponent"]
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
    HitData -- "receive_hit" --> Hurtbox
    Hurtbox -- uses --> Calc
    StatusEffectData -- "create_instance → StatusEffect" --> Effects

    Hurtbox -. "stunned / knocked_back" .-> Later["Movement, animation, AI (later)"]
    Health -. "health_changed / died" .-> HUD["HUD (later)"]
    StaminaA -. "stamina_changed / exhausted" .-> HUD
```

Dashed arrows are signals to systems that are not built yet.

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
3. A hitbox (not built yet) finds targets in `hit_radius` and calls
   `HurtboxComponent.receive_hit(hit)` on each.
4. The hurtbox resolves armor with `DamageCalculator`, sends the result to
   `HealthComponent.take_damage`, applies status effects, and emits
   `knocked_back`, `stunned` and `hit_received`.

## Folder layout

```
res://
  addons/gdUnit4/      test framework
  autoload/            scene_router.gd (SceneRouter)
  components/          reusable entity components (one folder each)
    damage/  health/  hurtbox/  stamina/  status_effects/  weapon/
  entities/            player/, enemies/wolf/, enemies/human/ (empty yet)
  items/               item_data.gd, abilities/, weapons/, consumables/
  ui/menus/            main_menu/, map_select/, pause_menu/, death_screen/
  world/maps/          map_data.gd, map_catalog.gd, game_zoo.tres, map_catalog.tres
  world/zoo/           zoo.tscn (placeholder)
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
- Timing: `heavy_windup`. Parry: `parry_mode` (`PERFECT_ONLY` for fists),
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

### HurtboxComponent

`components/hurtbox/hurtbox_component.gd` · `Area3D`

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

- 40×40 ground with collision, sun, sky, angled perspective camera,
  `%PlayerSpawn` marker (with a yellow capsule standing in for the player),
  a hint label, and instances of PauseMenu and DeathScreen (wired together).
- Zones, the player, enemies and the camera rig come later.

## Input actions

Set in `project.godot` by `tools/configure_project.gd`:

- `pause`: Esc, gamepad Start.
- Built-in `ui_*` actions drive menu navigation.

## Tests

- `tests/unit/components/`: one suite per component.
- `tests/integration/melee_hit_pipeline_test.gd`: attacker and target built
  from real components; sword hit plus bleed, spear vs armor, attacking
  until death.
- `tests/unit/ui/`: router, main menu, map select, pause menu, death screen.
- `tests/integration/zoo_scene_test.gd`: zoo scene wiring and pausing.
- `tests/e2e/menu_flow_test.gd`: main menu → map select → zoo, following the
  router's requests with real scenes.
- Run: `GODOT_BIN=/path/to/godot tools/run_tests.sh` (or the gdUnit4 panel in
  the editor).

## Next components (planned order)

0. Player entity in the zoo (movement, camera rig) spawned at
   `%PlayerSpawn`, with its health wired to the death screen.
1. HitboxComponent: finds hurtboxes in a weapon's `hit_radius` during a
   swing (one swing can hit several).
2. Block and parry: shield full block with stamina drain, weapon/fist parry
   windows, parry stun.
3. Dodge (sidestep) with weight-based distance.
4. Wolf bite as a natural-weapon `WeaponData` with bleed.
5. Inventory and equipment slots, consumables (potions, food).
6. Vision, hearing and AI components for enemies.
