extends RefCounted
## Where The Mirror's fake copies stand (CB-003 §6.2), also the chase's second
## beat (CB-004 §2): each in its own lane, never the real one's. Only the real
## one can be hit; a copy is just a picture (see Ghost). Owner: WS-7.


## `count` lanes (as many as fit) other than `real_lane`, in an order fixed by
## `seed_value`.
static func lanes(real_lane: int, count: int, seed_value: int) -> Array[int]:
	var free: Array[int] = []
	for lane in Tuning.RUN_LANES:
		if lane != real_lane:
			free.append(lane)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, real_lane])
	for i in range(free.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := free[i]
		free[i] = free[j]
		free[j] = swap
	return free.slice(0, maxi(count, 0))
