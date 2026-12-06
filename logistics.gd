extends RefCounted

var latest_transfers: Dictionary = {}
var stalled_belts: Dictionary = {}

func step(buildings: Array, occupied: Dictionary, factory) -> void:
	latest_transfers.clear()
	stalled_belts.clear()
	var cargo: Dictionary = {}
	var routes: Dictionary = {}
	var vacancies: Dictionary = {}
	var warehouses: Dictionary = {}
	for source in buildings:
		if not source.is_running():
			continue
		var item := outgoing_item(source)
		if source.kind == "warehouse":
			warehouses[source] = source.storage.duplicate()
			continue
		if source.is_logistics() and item.is_empty():
			vacancies[source] = true
		if item.is_empty():
			continue
		cargo[source] = item
		var exits: Array[Vector4i] = source.ports(false)
		var choices: Array[Dictionary] = []
		var explicit_match: bool = source.output_filters.values().has(item)
		if not source.is_logistics() and not source.output_filters.is_empty():
			var filter: String = source.output_filters.get(0, "")
			if not filter.is_empty():
				if int(source.output.get(filter, 0)) <= 0:
					continue
				item = filter
				cargo[source] = item
		for index in exits.size():
			if source.kind == "split":
				var filter: String = source.output_filters.get(index, "")
				if (explicit_match and filter != item) or (not explicit_match and not filter.is_empty()):
					continue
			var exit := exits[index]
			var cell := Vector2i(exit.x + exit.z, exit.y + exit.w)
			var target = occupied.get(cell)
			if target == null or not target.is_running():
				continue
			var entrance: int = target.ports(true).find(Vector4i(cell.x, cell.y, -exit.z, -exit.w))
			if entrance < 0:
				continue
			if not target.is_logistics():
				if not source.is_logistics() or not accepts(target, item, factory):
					continue
				vacancies[target] = true
			choices.append({"target": target, "output": index, "input": entrance})
		if not choices.is_empty():
			routes[source] = choices

	# Vacancies propagate upstream. A closed ring without a vacancy remains blocked.
	var moves: Dictionary = {}
	var filled: Dictionary = {}
	var allow_fallback := false
	while true:
		var proposals: Dictionary = {}
		for source in routes:
			if moves.has(source):
				continue
			var route := choose_route(source, cargo[source], routes[source], vacancies, filled, allow_fallback)
			if route.is_empty():
				continue
			var target = route["target"]
			if not proposals.has(target) or route["input"] == target.next_input:
				proposals[target] = {"source": source, "route": route}
		if proposals.is_empty():
			if allow_fallback:
				break
			allow_fallback = true
			continue
		allow_fallback = false
		for target in proposals:
			var source = proposals[target]["source"]
			var route: Dictionary = proposals[target]["route"]
			moves[source] = route
			vacancies.erase(target)
			filled[target] = true
			if source.is_logistics():
				vacancies[source] = true

	# Remove old cargo before applying any arrivals, including warehouse FIFO.
	for source in moves:
		if source.is_logistics():
			source.cargo_count = maxi(1, source.cargo_count) - 1
			if source.cargo_count == 0:
				source.cargo = ""
		elif source.data().has("storage"):
			source.storage.pop_front()
		else:
			factory.add(source.output, cargo[source], -1)
	for source in moves:
		var route: Dictionary = moves[source]
		var target = route["target"]
		var item: String = cargo[source]
		var exits: Array[Vector4i] = source.ports(false)
		var exit := exits[int(route["output"])]
		var origin_cell := Vector2i(exit.x, exit.y)
		var target_cell := origin_cell + Vector2i(exit.z, exit.w)
		latest_transfers[target] = {"source": source, "from": origin_cell, "to": target_cell, "item": item}
		if target.is_logistics():
			target.cargo_count = (maxi(1, target.cargo_count) if not target.cargo.is_empty() else 0) + 1
			target.cargo = item
			if target.kind == "merge":
				target.next_input = 1 - int(route["input"])
		elif target.data().has("storage"):
			target.storage.append(item)
		else:
			factory.add(target.input, item, 1)
		if source.kind == "split":
			source.next_output = 1 - int(route["output"])

	# Parallel warehouse outputs use only stock that existed before this transport beat.
	for source in warehouses:
		for index in source.ports(false).size():
			var exit: Vector4i = source.ports(false)[index]
			var origin := Vector2i(exit.x, exit.y)
			var target_cell := origin + Vector2i(exit.z, exit.w)
			var target = occupied.get(target_cell)
			if target == null or not target.is_running() or not target.is_logistics() or filled.has(target):
				continue
			if not target.ports(true).has(Vector4i(target_cell.x, target_cell.y, -exit.z, -exit.w)):
				continue
			var original: Array = warehouses[source]
			var filter: String = source.output_filters.get(index, "")
			var position := original.find(filter) if not filter.is_empty() else (0 if not original.is_empty() else -1)
			if position < 0:
				continue
			var item: String = original[position]
			if not target.cargo.is_empty() and (target.cargo != item or target.cargo_count >= factory_stack(item)):
				continue
			original.remove_at(position)
			source.storage.remove_at(source.storage.find(item))
			target.cargo_count = (maxi(1, target.cargo_count) if not target.cargo.is_empty() else 0) + 1
			target.cargo = item
			if target.kind == "merge":
				target.next_input = 1 - target.ports(true).find(Vector4i(target_cell.x, target_cell.y, -exit.z, -exit.w))
			filled[target] = true
			latest_transfers[target] = {"source": source, "from": origin, "to": target_cell, "item": item}
	stalled_belts.clear()
	for source in cargo:
		if source.is_logistics() and not moves.has(source):
			stalled_belts[source] = true

func choose_route(source, item: String, routes: Array, vacancies: Dictionary, filled: Dictionary, allow_fallback: bool) -> Dictionary:
	var fallback: Dictionary = {}
	for route: Dictionary in routes:
		var target = route["target"]
		var available := vacancies.has(target)
		if target.is_logistics():
			var count: int = maxi(1, target.cargo_count) - int(available)
			available = not filled.has(target) and (target.cargo.is_empty() or count == 0 or (
				target.cargo == item and count < int(factory_stack(item))))
		if route["output"] == source.next_output:
			if available:
				return route
			if not allow_fallback and not filled.has(route["target"]):
				return {}
		elif available:
			fallback = route
	return fallback

func factory_stack(item: String) -> int:
	return preload("res://catalog.gd").STACKS.get(item, 1)

func outgoing_item(source) -> String:
	if source.is_logistics():
		return source.cargo
	if not source.storage.is_empty():
		return source.storage[0]
	if not source.output.is_empty():
		return source.output.keys()[0]
	return ""

func accepts(target, item: String, factory) -> bool:
	if target.data().has("storage"):
		return factory.room(factory.stock_counts(target), target.capacity("storage"), item) > 0
	return target.accepts(item) and factory.input_free(target, item) > 0
