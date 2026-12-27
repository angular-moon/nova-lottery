extends RefCounted

const Tags = preload("res://scripts/tags.gd")

# Partition people by their complete set of tags. These groups are disjoint,
# even when a person matches more than one of a prize's selected tags.
var counts: Array[int] = []
var _prizes: Array
var _sizes: Array
var _pools := []

func _init(people: Array, prizes: Array):
	_prizes = prizes
	var groups := {}
	for person in people:
		var key: Array = person.tags.duplicate()
		key.sort()
		groups[key] = groups.get(key, 0) + 1
	var combinations := groups.keys()
	_sizes = groups.values()
	var everyone := range(combinations.size())
	for spec in prizes:
		var selected: Array = spec.get("tags", [])
		if not selected:
			_pools.append(everyone)
			counts.append(people.size())
			continue
		var pool := []
		var count := 0
		for group in everyone:
			if Tags.matches(combinations[group], selected, spec.get("match_all", false)):
				pool.append(group)
				count += _sizes[group]
		_pools.append(pool)
		counts.append(count)

# A feasibility check only. No people are selected or reserved for live draws.
# Unrestricted awards can take any seats left over after the headcount check.
func conflict() -> Dictionary:
	var owners := {}
	for group in _sizes.size():
		owners[group] = []
	for rank in _prizes.size():
		var spec: Dictionary = _prizes[rank]
		if spec.get("allow_repeat", false) or _pools[rank].size() == _sizes.size():
			continue
		for seat in spec.quota:
			var reached := {}
			if not _assign(rank, owners, reached):
				# The reached prizes can only use the saturated groups in this search.
				return {"ranks": reached.keys(), "missing": spec.quota - seat}
	return {}

# For a valid setup, find the smallest pool that can run short if drawn late.
# Repeated wins in other prizes consume a person only once for this purpose.
func order_risk() -> int:
	var smallest := 0
	var affected := -1
	var demand := {}
	for rank in _prizes.size():
		var quota: int = _prizes[rank].quota
		smallest += quota
		for group in _pools[rank]:
			demand[group] = demand.get(group, 0) + quota
	for rank in _prizes.size():
		var target: Dictionary = _prizes[rank]
		var capacity := counts[rank]
		if not target.quota or target.get("allow_repeat", false) or capacity >= smallest:
			continue
		var guaranteed := 0
		for group in _pools[rank]:
			# Some seats may be safe even if every overlapping prize picks
			# this group. Avoid matching large disjoint pools.
			var others: int = demand[group] - target.quota
			guaranteed += maxi(0, _sizes[group] - others)
		if guaranteed < target.quota and _can_exhaust(rank, capacity - target.quota):
			affected = rank
			smallest = capacity
	return affected

# Maximize distinct earlier winners inside the target's pool. Unrestricted
# awards can take any remaining seats, so account for them as reduced slack.
func _can_exhaust(target: int, slack: int) -> bool:
	var owners := {}
	for group in _pools[target]:
		owners[group] = []
	for rank in _prizes.size():
		if rank == target:
			continue
		var spec: Dictionary = _prizes[rank]
		if _pools[rank].size() == _sizes.size():
			slack -= spec.quota
			if slack < 0:
				return true
			continue
		for seat in spec.quota:
			if not _assign(rank, owners, {}):
				break
			slack -= 1
			if slack < 0:
				return true
	return false

# Find an augmenting path without recursion. A full group can give up a
# seat if one of its existing awards can move to a different group.
func _assign(rank: int, owners: Dictionary, reached: Dictionary) -> bool:
	var queue := [rank]
	var source := {}
	reached[rank] = null
	var head := 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		for group in _pools[current]:
			if not owners.has(group) or source.has(group):
				continue
			source[group] = current
			if owners[group].size() < _sizes[group]:
				var vacancy: int = group
				while source[vacancy] != rank:
					var award: int = source[vacancy]
					owners[vacancy].append(award)
					vacancy = reached[award]
					owners[vacancy].erase(award)
				owners[vacancy].append(rank)
				return true
			for award in owners[group]:
				if not reached.has(award):
					reached[award] = group
					queue.append(award)
	return false
