class_name RagdollProfile
extends Resource
## How a kind of creature ragdolls: its bodies and joints, and the tuning of
## the fall. Shared by every creature with the same skeleton.

## Physics layer bit for corpses (layer 5, "ragdoll").
const RAGDOLL_LAYER := 1 << 4
## What corpses collide with: the world (layer 1).
const RAGDOLL_MASK := 1

@export var bones: Array[RagdollBone] = []
## The simulation stops and the pose is baked after this many seconds, even
## if something still moves.
@export var max_simulation_time: float = 4.0
@export var linear_damping: float = 0.15
@export var angular_damping: float = 1.5
## Impulse (kg m/s) per point of HitData.knockback.
@export var impulse_scale: float = 25.0
## Heavy hits push this much harder still.
@export var heavy_multiplier: float = 1.6
@export_flags_3d_physics var collision_layer: int = RAGDOLL_LAYER
