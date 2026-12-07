# World storage plan

Add three reusable storage props to the Game Zoo training ground. Use the existing interact action and two-grid container screen to deposit and retrieve items. Start with storage that lasts for the current world instance. Closing the screen keeps the contents, and reloading the world restores the authored starting contents. Cross-run saves, locks, and breakable crates can follow separately.

## Game Zoo layout

| Prop | Proposed starting capacity | Interaction and contents |
| --- | --- | --- |
| Chest | 12 slots in three rows | General-purpose stash near the clothing display. Start empty so players can practice depositing gear. Lift the hinged lid and fade the interior to black as the container screen appears. |
| Supply box | 4 slots in one row | Small general-purpose container near the supplies display. Seed it with bread and a potion. Use a static crate for the first pass. |
| Weapon rack | 3 slots in one row | Use the existing iron display frame near the training-ground displays. Seed it with the Zoo's existing sword, dagger, and spear item resources. Show each stored weapon in its corresponding rack position. |

Use named prompts such as “Open Chest” and “Open Weapon Rack.” Empty props stay openable. Keep the existing ground displays available so players can still try pickups alongside storage. The iron longsword, spear, and halberd currently shown on the frame are display models on this base. They can become rack contents when their playable item resources are available.

## Implementation order

1. **Build the chest and box on the existing container flow.** Compose each reusable prop from a visual, static collision, an interaction marker, `InventoryComponent`, and `LootableComponent`. Use the lootable's existing open and close signals for visual state. Let the chest's lid and interior fade animate while the container screen pauses gameplay. Configure capacity, grid columns, name, and initial stacks per instance. Reuse `LoadoutEntry` for authored item counts and apply them once at instance startup. Keep mutable stacks in the instance inventory.
2. **Enforce capacity and item rules in the inventory and transfer path.** The current inventory grows past its starting grid size. Add an opt-in fixed limit for world storage and an acceptance rule for the rack, which takes one `WeaponData` per slot. Player and corpse bags keep their existing growth behavior. Make drag validation and drop execution consult the same transfer rules. Cover direct moves, quick moves, partial stack merges, and occupied-slot swaps. Validate both sides of a swap before mutation and remove only the quantity the destination actually accepted. Make Take All report the quantity moved, including partial moves. Give full and incompatible destinations feedback in the existing screen.
3. **Make the rack show its inventory.** Match three `Marker3D` mounts to the three slots. Build visuals from `ItemData.get_world_model()` using the existing pickup model helper, with display transforms for weapons of different lengths. Refresh occupied mounts on inventory changes. Mounts are visual children and share a single interaction point on the rack. This keeps the rack inventory authoritative for taking, returning, and rearranging weapons.
4. **Place one of each in Game Zoo.** Keep their collision and interaction markers clear of the spawn route, nearby pickups, and NPC paths. Check the existing reach and facing arbitration where interact targets overlap. Update the architecture notes for the new inventory and transfer contracts. Re-bake Zoo navigation only if placement changes the walkable areas.

## Models and materials

- **Chest** — Make a low-poly wooden storage chest with a hollow body and a separate rear-hinged lid. Use the supply box as the reference for wood tone and plank thickness. Animate the lid in Godot. As it lifts, fade the interior to matte black while the same two-grid screen used for corpse looting opens. Show stored items in the grid. Closing the screen lowers the lid and resets the interior fade. Savino’s CC0 chest is an online starting point with an untextured body and separate lid. [Savino’s chest on OpenGameArt](https://opengameart.org/content/treasure-chest-0)
- **Supply box** — Quaternius has a CC0 low-poly crate in glTF and FBX. Fit it with a simple box collider and check its size alongside the existing supplies. [Quaternius Crate on Poly Pizza](https://poly.pizza/m/3OEFd1AWfa)
- **Weapon rack** — Reuse the two posts and crossbar from `TrainingGround/Display/IronRack` in the Zoo scene. That frame already has room for long weapons. Add mounts and tune the finish alongside the chest and box. If we make a matching wood set, ambientCG has a CC0 plank material. [ambientCG Planks 027 A](https://ambientcg.com/view?id=Planks027A)

Import the selected models individually and keep their source and license notes alongside the project assets. Set prop scale, pivots, and collision in the reusable Godot scenes. Check the art in the normal game camera before settling on the imported or custom meshes.

## Acceptance checks

- Through Main Menu → Map Select → Game Zoo, open all three props with the existing interact key and exit through the standard container controls. Verify a nearby ground item and a corpse still work through the same input.
- Deposit into the empty chest, close and reopen it, and retrieve the same items. Verify the supply box keeps partial transfers and an over-capacity move leaves the remainder in its source. Check that separately placed props have independent contents.
- Try to put a potion, clothing, and a shield on the rack by dragging and quick-moving. Verify each stays in the bag. Take, return, and swap weapons and check that the rendered models match slot contents. A blocked drop or swap leaves both inventories intact.
- Extend the existing item transfer and container screen tests and add coverage for the three props in the Zoo integration suite. Run the corpse-looting regression and check that the lid lifts and the interior fades to black while the container screen opens and pauses gameplay. Close and reopen the chest to check that the transition resets, then check rack alignment, hitbox-free display models, reach prompts, and path clearance in a rendered Zoo run.
