extends RefCounted
## Shared setup for tests that exercise a night watch rather than construction.

static func prepare_complete_ring(field) -> void:
	for index: int in field.ring_slot_indices:
		var slot = field.combat.towers[index]
		if slot.level < 1 or slot.health <= 0.0:
			slot.install("barricade", 1, 160.0)
