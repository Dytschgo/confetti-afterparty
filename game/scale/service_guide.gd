extends RefCounted
## Route one F press through the dry galleries. A leg is safe when its two
## endpoints share a player-centre rectangle, including axis-separated WASD.
static func next_step(bounds: Array[Rect2], p: Vector2, goal: Vector2) -> Vector2:
	var points: Array[Vector2] = [p,goal]
	for i in bounds.size():
		var room := bounds[i]
		if room.has_point(p) and room.has_point(goal):
			return goal
		for j in i:
			var doorway := room.intersection(bounds[j])
			if doorway.has_area():
				points.append(doorway.get_center())

	# Price the two sides of a loop by actual travel distance. Starting at
	# the goal lets us return the first turn without storing a path between
	# presses. Once inside an overlap, skip directly to the following turn.
	var cost := PackedFloat64Array()
	cost.resize(points.size())
	cost.fill(INF)
	cost[1] = 0.0
	var visited := PackedByteArray()
	visited.resize(points.size())
	var next := p
	for iteration in points.size():
		var best := -1
		for i in points.size():
			if not visited[i] and cost[i] < INF and (best < 0 or cost[i] < cost[best]):
				best = i
		if best <= 0:
			break
		visited[best] = 1
		for room in bounds:
			if not room.has_point(points[best]):
				continue
			for j in points.size():
				if visited[j] or not room.has_point(points[j]):
					continue
				var via := cost[best] + points[best].distance_to(points[j])
				if via < cost[j]:
					cost[j] = via
					if j == 0:
						next = points[best]
	# If a future layout disconnects a goal, never point through its wall.
	return next
