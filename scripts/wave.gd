class_name Wave
extends RefCounted

## Builds the spawn schedule for a wave. Wave numbers are 1-based.

const MAX_WAVES := 20


## Returns an ordered list of spawn descriptors: {"type": String, "gap": float}.
static func build(wave: int) -> Array[Dictionary]:
	var n := maxi(1, wave)
	var seq: Array[Dictionary] = []

	for i in 5 + n * 2:
		seq.append({"type": "grunt", "gap": 0.75})

	if n >= 3:
		for i in 2 + n:
			seq.append({"type": "fast", "gap": 0.34})

	if n >= 6:
		var tanks := maxi(1, int((n - 4) / 3))
		for i in tanks:
			seq.append({"type": "tank", "gap": 1.1})

	if n % 10 == 0:
		seq.append({"type": "boss", "gap": 2.0})

	return seq


## Health multiplier so later waves stay threatening without new assets.
static func hp_mult(wave: int) -> float:
	return 1.0 + 0.14 * float(maxi(1, wave) - 1)


## Gold awarded for clearing the wave.
static func clear_bonus(wave: int) -> int:
	return 40 + wave * 10


static func build_count(wave: int) -> int:
	return build(wave).size()
