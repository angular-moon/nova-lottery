extends RefCounted

# A feasibility check only. No people are selected or reserved for live draws.
# Each award occupies one seat in a department. Unrestricted awards can take
# any seats left over once the caller has checked the global headcount.
static func conflict(prizes: Array, sizes: Dictionary) -> Dictionary:
	var owners := {}
	for team in sizes:
		owners[team] = []
	for rank in prizes.size():
		var spec: Dictionary = prizes[rank]
		var scope: Array = spec.get("teams", [])
		if spec.get("allow_repeat", false) or not scope or scope.size() == sizes.size():
			continue
		for seat in spec.quota:
			var reached := {}
			if not _assign(rank, prizes, sizes, owners, reached):
				# The reached prizes can only use the saturated teams in this search.
				return {"ranks": reached.keys(), "missing": spec.quota - seat}
	return {}

# For a valid setup, find the smallest pool that can run short if drawn late.
# Repeated wins in other prizes consume a person only once for this purpose.
static func order_risk(prizes: Array, sizes: Dictionary) -> int:
	var smallest := 0
	var affected := -1
	var unrestricted := 0
	var demand := {}
	for spec in prizes:
		smallest += spec.quota
		var scope: Array = spec.get("teams", [])
		if not scope:
			unrestricted += spec.quota
		for team in scope:
			demand[team] = demand.get(team, 0) + spec.quota
	var population := 0
	for team in sizes:
		population += sizes[team]
	for rank in prizes.size():
		var target: Dictionary = prizes[rank]
		if not target.quota or target.get("allow_repeat", false):
			continue
		var teams: Array = target.get("teams", [])
		if not teams:
			if population >= smallest:
				continue
			teams = sizes.keys()
		var capacity := 0
		var guaranteed := 0
		for team in teams:
			capacity += sizes[team]
			# Even if every overlapping prize chose this department, some
			# seats may still be safe. Avoid matching large disjoint pools.
			var others: int = demand.get(team, 0) + unrestricted - target.quota
			guaranteed += maxi(0, sizes[team] - others)
		if capacity >= smallest or guaranteed >= target.quota:
			continue
		if _can_exhaust(rank, teams, capacity - target.quota, prizes, sizes):
			affected = rank
			smallest = capacity
	return affected

# Maximize distinct earlier winners inside the target's pool. Unrestricted
# awards can take any remaining seats, so account for them as reduced slack.
static func _can_exhaust(target: int, teams: Array, slack: int, prizes: Array, sizes: Dictionary) -> bool:
	var owners := {}
	for team in teams:
		owners[team] = []
	for rank in prizes.size():
		if rank == target:
			continue
		var spec: Dictionary = prizes[rank]
		var scope: Array = spec.get("teams", [])
		if not scope or scope.size() == sizes.size():
			slack -= spec.quota
			if slack < 0:
				return true
			continue
		for seat in spec.quota:
			if not _assign(rank, prizes, sizes, owners, {}):
				break
			slack -= 1
			if slack < 0:
				return true
	return false

# Find an augmenting path without recursion. A full team can give up a
# seat if one of its existing awards can move to a different team.
static func _assign(rank: int, prizes: Array, sizes: Dictionary, owners: Dictionary, reached: Dictionary) -> bool:
	var queue := [rank]
	var source := {}
	reached[rank] = null
	var head := 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		for team in prizes[current].teams:
			if not owners.has(team) or source.has(team):
				continue
			source[team] = current
			if owners[team].size() < sizes[team]:
				var vacancy: String = team
				while source[vacancy] != rank:
					var award: int = source[vacancy]
					owners[vacancy].append(award)
					vacancy = reached[award]
					owners[vacancy].erase(award)
				owners[vacancy].append(rank)
				return true
			for award in owners[team]:
				if not reached.has(award):
					reached[award] = team
					queue.append(award)
	return false
