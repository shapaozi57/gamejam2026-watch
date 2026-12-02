extends Control

const Factory = preload("res://factory.gd")
const CONTROL_TEXT := "WASD 移动    滚轮 缩放    F9 重置缩放    E 交互    R 旋转    Esc 返回"
const Catalog = preload("res://catalog.gd")

var game
var font := SystemFont.new()
var hud: Label
var hint: Label
var inspection: Label
var health: ProgressBar
var top: PanelContainer
var toolbar: PanelContainer
var panel: PanelContainer
var content: VBoxContainer
var details: Label
var panel_state := -1
var supply_button: Button
var start_button: Button
var weapon_button: Button
var armor_button: Button
var transfer_rows: Array[Dictionary] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	var skin := Theme.new()
	skin.default_font = font
	skin.default_font_size = 24
	skin.set_stylebox("panel", "PanelContainer", style(Color("#17241ff5"), Color("#526758"), 14))
	skin.set_stylebox("normal", "Button", style(Color("#303e34"), Color("#536458"), 8))
	skin.set_stylebox("hover", "Button", style(Color("#45594b"), Color("#9ba878"), 8))
	skin.set_stylebox("pressed", "Button", style(Color("#586849"), Color("#d4bd7f"), 8))
	skin.set_stylebox("disabled", "Button", style(Color("#26322c"), Color("#34433a"), 8))
	skin.set_color("font_color", "Label", Color("#eee6cb"))
	skin.set_color("font_color", "Button", Color("#eee6cb"))
	skin.set_color("font_disabled_color", "Button", Color("#82907f"))
	skin.set_stylebox("background", "ProgressBar", style(Color("#303e34"), Color("#4f6055"), 0))
	skin.set_stylebox("fill", "ProgressBar", style(Color("#b15d50"), Color("#d47e66"), 0))
	theme = skin

	top = PanelContainer.new()
	add_child(top)
	top.position = Vector2(20, 20)
	var status := VBoxContainer.new()
	top.add_child(status)
	hud = label(status, "", 23)
	health = ProgressBar.new()
	health.show_percentage = false
	health.custom_minimum_size = Vector2(330, 10)
	health.mouse_filter = MOUSE_FILTER_IGNORE
	status.add_child(health)

	toolbar = PanelContainer.new()
	add_child(toolbar)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	toolbar.add_child(stack)
	hint = label(stack, CONTROL_TEXT, 21)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 7)
	stack.add_child(actions)
	button(actions, "B  建造", game.open_build)
	button(actions, "X  拆除", game.open_remove)
	button(actions, "U  升级", game.open_upgrade)
	button(actions, "Tab  背包", game.open_inventory)
	button(actions, "简报", game.open_briefing)
	for index in range(9):
		var definition: Dictionary = Catalog.BUILDINGS[Catalog.KINDS[index]]
		var slot := button(actions, "%d  %s" % [index + 1, definition["short"]], game.choose_slot.bind(index))
		slot.custom_minimum_size.x = 58
		slot.tooltip_text = definition["name"]

	panel = PanelContainer.new()
	add_child(panel)
	panel.position = Vector2(20, 120)
	panel.custom_minimum_size.x = 480
	panel.hide()

	inspection = Label.new()
	inspection.add_theme_stylebox_override("normal", style(Color("#17241ff5"), Color("#526758"), 10))
	inspection.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(inspection)
	inspection.hide()
	resized.connect(layout)
	layout()

func style(fill: Color, border: Color, padding: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.content_margin_left = padding
	box.content_margin_top = padding
	box.content_margin_right = padding
	box.content_margin_bottom = padding
	return box

func layout() -> void:
	toolbar.position = Vector2((size.x - toolbar.size.x) * 0.5, size.y - toolbar.size.y - 20)
	inspection.position = Vector2(size.x - inspection.size.x - 20, 20)

func label(parent: Container, value: String, font_size: int) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	parent.add_child(result)
	return result

func button(parent: Container, caption: String, action: Callable) -> Button:
	var result := Button.new()
	result.text = caption
	result.focus_mode = FOCUS_NONE
	result.pressed.connect(action)
	parent.add_child(result)
	return result

func open_panel(title: String) -> void:
	close_panel()
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var row := HBoxContainer.new()
	content.add_child(row)
	var heading := label(row, title, 30)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	button(row, "关闭", game.cancel)
	panel.show()

func close_panel() -> void:
	panel.hide()
	if content != null:
		panel.remove_child(content)
		content.queue_free()
		content = null
	panel.size = Vector2.ZERO
	details = null
	supply_button = null
	start_button = null
	weapon_button = null
	armor_button = null
	transfer_rows.clear()
	panel_state = -1

func show_categories() -> void:
	open_panel("建造")
	for category in Catalog.BUILD_CATEGORIES:
		button(content, category, show_category.bind(category))

func show_category(category: String) -> void:
	open_panel(category)
	for kind: String in Catalog.KINDS:
		var definition: Dictionary = Catalog.BUILDINGS[kind]
		if definition["category"] == category:
			var variants: Array = Catalog.PORT_VARIANT_NAMES.get(kind, [""])
			for index in variants.size():
				var title: String = definition["name"]
				if not variants[index].is_empty():
					title += " · " + variants[index]
				button(content, "%s    %d 废金属锭" % [title, definition["cost"]], game.select_building.bind(kind, index))
	button(content, "返回分类", show_categories)

func show_briefing() -> void:
	open_panel("守望 · 启动简报")
	label(content, "生化灾变后，人类大多已变异或接受改造。", 24)
	label(content, "你是以少女形象行动的最强 AI，使命是保护最后的纯净人类。", 24)
	label(content, "回收废金属，架起电网，让工厂为防御提供装备。", 24)
	label(content, "试运行：发电机 → 电塔覆盖 → 采矿、冶炼、锻造 → 装备废料刀。", 22)
	button(content, "进入废土", game.cancel)

func show_inventory() -> void:
	open_panel("背包与装备")
	details = label(content, "", 22)
	weapon_button = button(content, "装备废料刀", game.toggle_equipment.bind("blade"))
	armor_button = button(content, "装备简易铁甲", game.toggle_equipment.bind("armor"))
	refresh()

func show_building(target: Factory.Building) -> void:
	open_panel(target.name_text())
	panel_state = target.state
	details = label(content, "", 22)
	match target.state:
		Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN:
			var upgrading := target.upgrade_in_progress()
			button(content, "投入 1 废金属锭", game.factory.supply.bind(target, 1))
			supply_button = button(content, "补齐材料", game.factory.supply.bind(target, game.factory.project_cost(target)))
			button(content, "取回 1 废金属锭", game.factory.supply.bind(target, -1))
			start_button = button(content, "开始升级" if upgrading else "开始建造", game.factory.start.bind(target))
			button(content, "取消升级" if upgrading else "取消建造", game.abandon_project.bind(target))
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			button(content, "取消升级" if target.upgrade_in_progress() else "取消建造", game.abandon_project.bind(target))
		Factory.Building.State.ACTIVE:
			var recipe: Array = target.data().get("recipe", [])
			if target.kind == "warehouse":
				for item: String in Catalog.ITEMS:
					add_transfer_row(target, item, true, false)
			elif not recipe.is_empty():
				if not recipe[0].is_empty():
					add_transfer_row(target, recipe[0], true, true)
				add_transfer_row(target, recipe[2], false, false)
			if target.kind != "warehouse":
				button(content, "关闭模块" if target.enabled else "开启模块", toggle_module.bind(target))
			if Catalog.UPGRADES.has(target.kind):
				var upgrade: Dictionary = Catalog.UPGRADES[target.kind]
				button(content, "%s · %d 废金属锭 · %d 秒" % [
					Catalog.BUILDINGS[upgrade["target"]]["name"], upgrade["cost"], upgrade["time"]
				], game.upgrade_managed.bind(target))
	refresh()

func toggle_module(target: Factory.Building) -> void:
	game.factory.toggle_module(target)
	show_building(target)

func add_transfer_row(target: Factory.Building, item: String, put: bool, from_input: bool) -> void:
	var row := HBoxContainer.new()
	content.add_child(row)
	var item_label := label(row, Catalog.item_name(item), 22)
	item_label.size_flags_horizontal = SIZE_EXPAND_FILL
	var take_button := button(row, "取 1", game.factory.transfer.bind(target, item, false, 1, from_input))
	var put_button: Button
	if put:
		var amount := 5 if target.kind == "forge" else 1
		put_button = button(row, "存 %d" % amount, game.factory.transfer.bind(target, item, true, amount))
	transfer_rows.append({"item": item, "label": item_label, "take": take_button, "put": put_button, "input": from_input})

func blocks_world(point: Vector2) -> bool:
	return top.get_global_rect().has_point(point) or toolbar.get_global_rect().has_point(point) or (
		panel.visible and panel.get_global_rect().has_point(point)
	)

func refresh() -> void:
	hud.text = "守望 AI    生命 %d / 100    ⛨ %d\n%s    ·    %s" % [
		game.player_hp, Catalog.ITEMS["armor"]["armor"] if game.armor else 0,
		Catalog.item_name("blade") if game.weapon else "空手", game.MODE_NAMES[game.mode]
	]
	health.value = game.player_hp
	if game.player_hp <= 0:
		hint.text = "守望 AI 已停机 · 按 Enter 重新开始"
	elif game.notice_time > 0.0:
		hint.text = game.notice
	elif not game.selected.is_empty():
		hint.text = "%s · 左键放置或拖建    R 旋转" % Catalog.BUILDINGS[game.selected]["name"]
		if Catalog.PORT_VARIANT_NAMES.has(game.selected):
			hint.text += "    %s    F 切换接口" % Catalog.PORT_VARIANT_NAMES[game.selected][game.port_variant]
	elif game.mode == game.Mode.REMOVE:
		hint.text = "左键拆除并返还物资    Esc 返回"
	elif game.mode == game.Mode.UPGRADE:
		hint.text = "左键单击或拖动升级冶铁炉    Esc 返回"
	else:
		hint.text = CONTROL_TEXT

	var hovered: Factory.Building = game.hover_target
	var resource: Vector2i = game.hover_resource
	inspection.visible = (hovered != null or resource.x >= 0) and game.hover_time >= 1.0
	if inspection.visible and hovered != null:
		inspection.text = "%s  ·  %s" % [hovered.name_text(), state_text(hovered)]
		if hovered.kind == "mine":
			inspection.text += "  ·  可采剩余 %d" % game.factory.remaining_ore(hovered)
		if game.mode == game.Mode.UPGRADE and Catalog.UPGRADES.has(hovered.kind):
			inspection.text += "  ·  %d 废金属锭" % Catalog.UPGRADES[hovered.kind]["cost"]
		inspection.reset_size()
	elif inspection.visible:
		inspection.text = "%s  ·  储量 %d" % [Catalog.RESOURCE["name"], game.factory.ore.get(resource, 0)]
		inspection.reset_size()

	if details != null:
		refresh_panel()
	layout()

func refresh_panel() -> void:
	var target: Factory.Building = game.managed
	if target == null:
		var inventory := PackedStringArray(["容量  %d / %d" % [
			Factory.count_items(game.factory.backpack), game.factory.backpack_capacity
		]])
		for item: String in Catalog.ITEMS:
			var config: Dictionary = Catalog.ITEMS[item]
			inventory.append("%s  %s  ×%d" % [config["icon"], config["name"], game.factory.backpack.get(item, 0)])
		details.text = "\n".join(inventory)
		weapon_button.text = "卸下废料刀" if game.weapon else "装备废料刀"
		weapon_button.disabled = not game.weapon and game.factory.backpack.get("blade", 0) == 0
		armor_button.text = "卸下简易铁甲" if game.armor else "装备简易铁甲"
		armor_button.disabled = not game.armor and game.factory.backpack.get("armor", 0) == 0
		return
	if target.state != panel_state:
		return
	match target.state:
		Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN:
			var cost: int = game.factory.project_cost(target)
			var available: int = game.factory.backpack.get("ingot", 0)
			details.text = "%s    背包 %d 废金属锭" % [state_text(target), available]
			supply_button.disabled = target.materials == cost or available == 0
			start_button.disabled = target.materials < cost
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			details.text = state_text(target)
		Factory.Building.State.ACTIVE:
			var config := target.data()
			details.text = "%s\n等级 %d    耐久 %d / %d    护甲 %d" % [
				state_text(target), config.get("level", 1), target.hp, config.get("hp", 200), config.get("armor", 0)]
			if config.has("input"):
				details.text += "\n输入 %d / %d（预留 %d）" % [
					Factory.count_items(target.input), config["input"], Factory.count_items(game.factory.pending_materials(target))]
			if config.has("output"):
				details.text += "\n输出 %d / %d（预留 %d）" % [
					Factory.count_items(target.output), config["output"], int(target.cycle_left > 0.0)]
			for row: Dictionary in transfer_rows:
				var item: String = row["item"]
				var inventory := target.input if row["input"] else target.output
				var count: int = target.storage.count(item) if config.has("storage") else inventory.get(item, 0)
				var backpack: int = game.factory.backpack.get(item, 0)
				row["label"].text = "%s %s  %d  ·  背包 %d" % [Catalog.ITEMS[item]["icon"], Catalog.item_name(item), count, backpack]
				row["take"].disabled = count <= 0 or game.factory.backpack_free() == 0
				if row["put"] != null:
					var full: bool = target.storage.size() >= int(config["storage"]) if config.has("storage") else game.factory.input_free(target) <= 0
					row["put"].disabled = backpack <= 0 or full
	if target.kind == "mine":
		details.text += "\n覆盖范围内可采剩余 %d" % game.factory.remaining_ore(target)

func state_text(target: Factory.Building) -> String:
	match target.state:
		Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN:
			var title := "待建造" if target.upgrade_target.is_empty() else "待升级 " + String(Catalog.BUILDINGS[target.upgrade_target]["name"])
			return "%s · 已投入 %d / %d" % [title, target.materials, game.factory.project_cost(target)]
		Factory.Building.State.BUILDING:
			return "建造中 · 剩余 %.1f 秒" % target.construction_left
		Factory.Building.State.UPGRADING:
			return "升级中 · 剩余 %.1f 秒" % target.construction_left
	var config := target.data()
	if not target.enabled:
		return "模块已关闭"
	if target.is_logistics():
		if target.cargo.is_empty():
			return "运输 0 / %d" % Catalog.TRANSPORT_CAPACITY
		return "运输 1 / %d · %s" % [Catalog.TRANSPORT_CAPACITY, Catalog.item_name(target.cargo)]
	if config.has("storage"):
		return "库存 %d / %d" % [target.storage.size(), config["storage"]]
	if target.kind == "tower":
		return "已启用 · 供电半径 %d 格" % config["radius"]
	if config.has("charge"):
		return "储电 %d / %d E · %s" % [target.charge, config["charge"], "已接入" if target.grid_id else "未接入"]
	if config.has("generation"):
		return "发电能力 %d E/s · %s" % [config["generation"], "已接入" if target.grid_id else "未接入"]
	if game.factory.ready_to_produce(target):
		if not target.powered:
			return "缺电 · 需要 %d E/s" % config["power"]
		return "生产中 · %.1f 秒" % target.cycle_left
	if Factory.count_items(target.output) >= int(config["output"]):
		return "输出已满"
	return "废金属堆已耗尽" if target.kind == "mine" else "等待原料"
