extends RefCounted

var towers: Array = []
var links: Array[Vector2i] = []

func rebuild(buildings: Array, cell: float) -> void:
	var old_groups: Dictionary = {}
	for tower in towers:
		old_groups[tower.get_instance_id()] = tower.grid_id
	towers.clear()
	links.clear()
	for building in buildings:
		if building.kind == "tower" and building.is_running():
			building.grid_id = building.get_instance_id()
			towers.append(building)

	# Merge only tower components. Consumers and storage never relay power.
	for i in range(towers.size()):
		var a = towers[i]
		for j in range(i + 1, towers.size()):
			var b = towers[j]
			var reach := minf(a.data()["link"], b.data()["link"]) * cell
			if a.center_point().distance_to(b.center_point()) > reach:
				continue
			links.append(Vector2i(i, j))
			var old_id: int = b.grid_id
			for tower in towers:
				if tower.grid_id == old_id:
					tower.grid_id = a.grid_id

	for building in buildings:
		var config: Dictionary = building.data()
		if building.kind == "tower":
			continue
		if not config.has("power") and not config.has("generation") and not config.has("charge"):
			continue
		var previous_grid: int = building.grid_id
		var selected = null
		var covered: Array = []
		var same_grid: Array = []
		if building.is_running():
			for tower in towers:
				if building.center_point().distance_to(tower.center_point()) > float(tower.data()["radius"]) * cell:
					continue
				covered.append(tower)
				if tower.get_instance_id() == building.tower_id:
					selected = tower
				if previous_grid != 0 and old_groups.get(tower.get_instance_id(), 0) == previous_grid:
					same_grid.append(tower)
		if selected == null and not covered.is_empty():
			selected = nearest(building, same_grid if not same_grid.is_empty() else covered)
		var new_grid: int = selected.grid_id if selected != null else 0
		if new_grid != previous_grid or new_grid == 0:
			building.powered = false
		building.grid_id = new_grid
		building.tower_id = selected.get_instance_id() if selected != null else 0

func nearest(building, options: Array):
	var closest: Array = []
	var distance := INF
	for tower in options:
		var candidate: float = building.center_point().distance_squared_to(tower.center_point())
		if candidate < distance:
			distance = candidate
			closest.clear()
		if candidate == distance:
			closest.append(tower)
	return closest[0] if closest.size() == 1 else closest.pick_random()

func settle(buildings: Array, requests_power: Callable) -> void:
	var grids: Dictionary = {}
	for building in buildings:
		building.powered = false
		if not building.is_running() or building.grid_id == 0 or building.kind == "tower":
			continue
		if not grids.has(building.grid_id):
			grids[building.grid_id] = {"generation": 0, "batteries": [], "consumers": []}
		var grid: Dictionary = grids[building.grid_id]
		var config: Dictionary = building.data()
		if config.has("generation"):
			grid["generation"] += config["generation"]
		elif config.has("charge"):
			grid["batteries"].append(building)
		elif requests_power.call(building):
			grid["consumers"].append(building)

	for grid: Dictionary in grids.values():
		var generation: int = grid["generation"]
		var batteries: Array = grid["batteries"]
		var available := generation
		for battery in batteries:
			available += battery.charge
		# Building placement order gives deterministic arbitration without partial grants.
		for consumer in grid["consumers"]:
			var demand: int = consumer.data()["power"]
			if demand > available:
				continue
			available -= demand
			generation -= demand
			consumer.powered = true
		for battery in batteries:
			var change := clampi(generation, -battery.charge, int(battery.data()["charge"]) - battery.charge)
			battery.charge += change
			generation -= change
