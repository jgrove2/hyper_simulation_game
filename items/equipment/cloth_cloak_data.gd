class_name ClothCloakData
extends Resource
## The cut and cloth settings of a cape simulated at runtime (ClothCloak).
##
## The cape is a single sheet hung behind the shoulders: its top edge curves
## round the back of the neck from one shoulder to the other, it widens and
## stands off the back towards the hem. An optional leather hood with a
## layered mantle on the shoulders (ClothHood, not simulated) covers where
## it is fixed. Sizes are fractions of the wearer's
## own skeleton, so the same data fits void_male and void_female.

@export_group("Cut")
## Colours at the shoulders and at the hem, blended down the cape.
@export var top_color: Color = Color("363940")
@export var hem_color: Color = Color("24262b")
## Where the hem hangs, as a fraction of the hip height above the feet
## (0 = the ground, 1 = the hips).
@export_range(0.0, 1.0) var hem_height: float = 0.3
## Half the top edge's width, as a fraction of the shoulder joints' spread.
@export_range(0.3, 1.5) var top_width: float = 1.35
## How far round the shoulders the top edge reaches, in degrees from the
## middle of the back (90 = the top of the shoulders).
@export_range(20.0, 170.0) var top_wrap_degrees: float = 105.0
## Thrown back while a weapon or shield is equipped: how far round the
## shoulders it then reaches below the throat, in degrees (a cape behind
## the arms, so they swing free of it).
@export_range(20.0, 170.0) var parted_wrap_degrees: float = 80.0
## Seconds to throw it back or close it again.
@export_range(0.0, 2.0) var part_seconds: float = 0.4
## Half the hem's width over half the top edge's width.
@export_range(1.0, 3.0) var flare: float = 1.45
## How far the hem stands off the back, in metres, beyond the top edge's depth.
@export_range(0.0, 0.5) var hem_depth: float = 0.12
## Grid of cloth points: across the cape and down it.
@export_range(3, 40) var columns: int = 13
@export_range(3, 40) var rows: int = 11

@export_group("Hood")
## A leather hood (ClothHood) over a mantle of layered tiers on the
## shoulders, worn up or down (ClothingVisualComponent.hood_up).
@export var hood: bool = true
## The hood is always up while the cape is worn (the toggle does nothing).
@export var hood_always_up: bool = true
## A buckle at the throat and rivets on the shoulders (ClothHood.create_clasp).
@export var clasp: bool = true
@export var hood_color: Color = Color("363940")
## The mantle's colour (the cape's, so they read as one), the darker colour
## of its edges and straps, and the buckle's and rivets' brass.
@export var mantle_color: Color = Color("363940")
@export var mantle_edge_color: Color = Color("24262b")
@export var metal_color: Color = Color("b08a3e")
## How much further out over the shoulders the mantle's lowest tier reaches,
## in metres.
@export_range(-0.05, 0.15) var mantle_reach: float = 0.0
## Scales the hood round the head (1 = loose on void_male's skull).
@export_range(0.8, 1.5) var hood_size: float = 0.92
## Half the face opening, in degrees round the head from straight ahead.
@export_range(20.0, 90.0) var hood_opening_degrees: float = 40.0
## How far forward the hood sits on the head, in metres: more puts the face
## deeper in it.
@export_range(-0.05, 0.1) var hood_reach: float = 0.02
## How far the front of the crown is drawn forward over the brow, in metres.
@export_range(0.0, 0.15) var hood_overhang: float = 0.07
## How far the loose crown flops back and down behind the head, in metres.
@export_range(0.0, 0.2) var hood_droop: float = 0.035

@export_group("Cloth")
## Constraint passes per physics step: more = stiffer, less stretchy linen.
@export_range(1, 20) var iterations: int = 3
## Share of each step's velocity lost (air and fabric friction).
@export_range(0.0, 1.0) var damping: float = 0.06
## How much of the wearer's own travel the cloth feels, 0 to 1. At 1 a jog
## streams the cape out behind like a flag; lower keeps it hanging and only
## swinging with turns, strides and blows.
@export_range(0.0, 1.0) var world_inertia: float = 0.35
## Folding stiffness, 0 to 1 (0 = crumples freely).
@export_range(0.0, 1.0) var bend_stiffness: float = 0.25
@export var gravity: float = 9.8

@export_group("Body colliders")
## Collider radii in metres for a body as tall as void_male; scaled with the
## wearer's hip height. They keep the cloth off the torso, legs and arms.
@export var torso_radius: float = 0.15
@export var hips_radius: float = 0.16
@export var upper_leg_radius: float = 0.1
@export var lower_leg_radius: float = 0.07
@export var upper_arm_radius: float = 0.085
@export var lower_arm_radius: float = 0.06
## Gap kept between the cloth and a collider, in metres.
@export var thickness: float = 0.03
