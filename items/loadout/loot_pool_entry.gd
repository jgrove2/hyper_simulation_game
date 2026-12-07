class_name LootPoolEntry
extends LoadoutEntry
## One independent roll when a character spawns. Inherited count is the minimum.

@export_range(0.0, 1.0) var chance: float = 1.0
@export_range(1, 999) var max_count: int = 1


func roll_count() -> int:
	if chance <= 0.0 or (chance < 1.0 and randf() >= chance):
		return 0
	return randi_range(count, maxi(count, max_count))
