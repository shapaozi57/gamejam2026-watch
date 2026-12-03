extends RefCounted

const SIZE := 128
const BOUNDS := Rect2i(0, 0, SIZE, SIZE)
var seed_value: int
var rng := RandomNumberGenerator.new()
var terrain: Dictionary = {}
var deposits: Dictionary = {}
var camps: Array[Vector2i] = []
var spawn := Vector2i.ZERO
var npc := Vector2i.ZERO
var valid := false

func generate(value: int) -> bool:
	seed_value = value
	rng.seed = value
	for attempt in 10:
		terrain.clear()
		deposits.clear()
		camps.clear()
		spawn = Vector2i(rng.randi_range(54, 73), rng.randi_range(54, 73))
		if generate_layout():
			valid = true
			return true
	valid = false
	return false

func generate_layout() -> bool:
	var protected := Rect2i(spawn - Vector2i(10, 10), Vector2i(20, 20))
	var regions: Array[Rect2i] = []
	for side in [-1, 1]:
		var x: int = spawn.x + (11 if side > 0 else -16)
		var patch := Rect2i(x, spawn.y + rng.randi_range(-3, 0), 5, 5)
		regions.append(patch)
		fill(patch, deposits, 1000)
	var wanted := rng.randi_range(12, 20)
	for attempt in 1000:
		if regions.size() >= wanted:
			break
		var patch := Rect2i(rng.randi_range(4, 116), rng.randi_range(4, 116), rng.randi_range(4, 6), rng.randi_range(4, 6))
		if protected.grow(2).intersects(patch) or regions.any(func(other: Rect2i): return other.grow(5).intersects(patch)):
			continue
		regions.append(patch)
		fill(patch, deposits, 1000)
	if regions.size() != wanted:
		return false

	var lakes: Array[Rect2i] = []
	var lake_count := rng.randi_range(3, 6)
	for attempt in 500:
		if lakes.size() == lake_count:
			break
		var side := ceili(sqrt(1150.0 / lake_count))
		var lake := Rect2i(rng.randi_range(3, SIZE - side - 4), rng.randi_range(3, SIZE - side - 4), side, side)
		if lake.grow(3).intersects(protected) or regions.any(func(patch: Rect2i): return patch.grow(2).intersects(lake)) or lakes.any(func(other: Rect2i): return other.grow(3).intersects(lake)):
			continue
		lakes.append(lake)
		for y in range(lake.position.y, lake.end.y):
			var inset := rng.randi_range(0, 2)
			for x in range(lake.position.x + inset, lake.end.x - inset):
				terrain[Vector2i(x, y)] = "water"
	if lakes.size() != lake_count or terrain.size() < 820:
		return false
	var ruins_left := roundi((SIZE * SIZE - terrain.size()) * 0.04 / 4.0)
	for attempt in 4000:
		if ruins_left == 0:
			break
		var ruin := Rect2i(rng.randi_range(3, 123), rng.randi_range(3, 123), 2, 2)
		if ruin.get_center().distance_to(spawn) <= 20 or not clear_area(ruin) or regions.any(func(patch: Rect2i): return patch.grow(1).intersects(ruin)):
			continue
		fill(ruin, terrain, "ruin")
		ruins_left -= 1
	if ruins_left != 0:
		return false
	var reachable := reachable_land()
	for region in regions:
		if not reachable.has(region.get_center()):
			return false
	for attempt in 500:
		var point := Vector2i(rng.randi_range(12, 115), rng.randi_range(12, 115))
		if point.distance_to(spawn) < 37 or camps.any(func(other: Vector2i): return other.distance_to(point) < 16):
			continue
		if land_near(point, 4, reachable).size() < 5:
			continue
		camps.append(point)
		if camps.size() == 8:
			break
	for attempt in 200:
		var point := spawn + Vector2i(rng.randi_range(-35, 35), rng.randi_range(-35, 35))
		var distance := point.distance_to(spawn)
		if distance >= 25 and distance <= 35 and land_near(point, 4, reachable).size() >= 3:
			npc = point
			return camps.size() == 8
	return false

func fill(area: Rect2i, layer: Dictionary, value: Variant) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			layer[Vector2i(x, y)] = value

func clear_area(area: Rect2i) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if terrain.has(Vector2i(x, y)):
				return false
	return true

func reachable_land() -> Dictionary:
	var open: Array[Vector2i] = [spawn]
	var reached := {spawn: true}
	var index := 0
	while index < open.size():
		var point := open[index]
		index += 1
		for direction in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next: Vector2i = point + direction
			if BOUNDS.has_point(next) and not terrain.has(next) and not reached.has(next):
				reached[next] = true
				open.append(next)
	return reached

func land_near(point: Vector2i, radius: int, reachable: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(point.y - radius, point.y + radius + 1):
		for x in range(point.x - radius, point.x + radius + 1):
			var cell := Vector2i(x, y)
			if cell.distance_to(point) <= radius and reachable.has(cell):
				result.append(cell)
	return result

func edge_spawn(reachable: Dictionary) -> Vector2i:
	for attempt in 128:
		var offset := rng.randi_range(4, 8)
		var along := rng.randi_range(8, SIZE - 9)
		var candidates := [Vector2i(offset, along), Vector2i(SIZE - 1 - offset, along),
			Vector2i(along, offset), Vector2i(along, SIZE - 1 - offset)]
		var point: Vector2i = candidates[rng.randi_range(0, 3)]
		if land_near(point, 4, reachable).size() >= 30:
			return point
	return Vector2i(-1, -1)
