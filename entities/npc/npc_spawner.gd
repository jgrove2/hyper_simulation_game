class_name NpcSpawner
extends RefCounted
## Makes NPCs from profiles.

const NPC_SCENE := preload("res://entities/npc/npc.tscn")


## Adds an NPC made from [param profile] to [param parent] (which must be in
## the tree for the NPC to become ready), at [param transform] in its space.
static func spawn(profile: NpcProfile, transform: Transform3D, parent: Node) -> Npc:
	var npc := NPC_SCENE.instantiate() as Npc
	npc.profile = profile
	npc.transform = transform
	parent.add_child(npc)
	return npc
