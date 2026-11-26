# Architecture

Living document. Update the diagram and the component notes with every
component that is added or changed.

Engine: Godot 4.7 (GDScript). Tests: gdUnit4 6.2.3 (`addons/gdUnit4`).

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
  autoload/            global singletons (none yet)
  components/          reusable entity components (one folder each)
    damage/  health/  hurtbox/  stamina/  status_effects/  weapon/
  entities/            player/, enemies/wolf/, enemies/human/ (empty yet)
  items/               item_data.gd, abilities/, weapons/, consumables/
  ui/  world/zoo/  assets/
  tests/unit/  tests/integration/  tests/e2e/
  tools/               run_tests.sh, Resource generators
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

## Tests

- `tests/unit/components/`: one suite per component.
- `tests/integration/melee_hit_pipeline_test.gd`: attacker and target built
  from real components; sword hit plus bleed, spear vs armor, attacking
  until death.
- `tests/e2e/`: zoo scene-runner tests, once the zoo exists.
- Run: `GODOT_BIN=/path/to/godot tools/run_tests.sh` (or the gdUnit4 panel in
  the editor).

## Next components (planned order)

1. HitboxComponent: finds hurtboxes in a weapon's `hit_radius` during a
   swing (one swing can hit several).
2. Block and parry: shield full block with stamina drain, weapon/fist parry
   windows, parry stun.
3. Dodge (sidestep) with weight-based distance.
4. Wolf bite as a natural-weapon `WeaponData` with bleed.
5. Inventory and equipment slots, consumables (potions, food).
6. Vision, hearing and AI components for enemies.
