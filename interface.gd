extends Control

const Art = preload("res://game_art.gd")
const UiTheme = preload("res://ui_theme.gd")

const Factory = preload("res://factory.gd")
const CONTROL_TEXT := "WASD 移动    滚轮 缩放    F9 重置缩放    E 交互    R 旋转    Esc 返回"
const Catalog = preload("res://catalog.gd")
const PANEL_WIDTH := 560.0

var game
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
var stock_sections: Dictionary = {}
var stock_selection := ""
var selected_stock := ""
var stock_title: Label
var store_button: Button
var take_button: Button
var item_menu: PopupMenu
var pack_grid: GridContainer
var pack_signature := ""
var selected_item := ""
var tech_labels: Dictionary = {}
var quantity: LineEdit

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UiTheme.create(19)

	top = PanelContainer.new()
	top.theme_type_variation = &"HeaderPanel"
	add_child(top)
	top.position = Vector2(20, 20)
	top.custom_minimum_size = Vector2(390, 0)
	var status := VBoxContainer.new()
	top.add_child(status)
	hud = label(status, "", 19)
	health = ProgressBar.new()
	health.show_percentage = false
	health.custom_minimum_size = Vector2(360, 12)
	health.mouse_filter = MOUSE_FILTER_IGNORE
	status.add_child(health)

	toolbar = PanelContainer.new()
	add_child(toolbar)
	toolbar.custom_minimum_size = Vector2(820, 0)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	toolbar.add_child(stack)
	hint = label(stack, CONTROL_TEXT, 17)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 8)
	stack.add_child(actions)
	button(actions, "B  建造", game.open_build)
	button(actions, "X  拆除", game.open_remove)
	button(actions, "U  升级", game.open_upgrade)
	button(actions, "Tab  背包", game.open_inventory)
	button(actions, "简报", game.open_briefing)
	button(actions, "T  科技", game.open_technology)
	var shortcuts := HBoxContainer.new()
	shortcuts.alignment = BoxContainer.ALIGNMENT_CENTER
	shortcuts.add_theme_constant_override("separation", 6)
	stack.add_child(shortcuts)
	for index in range(9):
		var definition: Dictionary = Catalog.BUILDINGS[Catalog.KINDS[index]]
		var slot := button(shortcuts, "%d  %s" % [index + 1, definition["short"]], game.choose_slot.bind(index))
		slot.theme_type_variation = &"ItemSlot"
		slot.icon = Art.BUILDINGS[Catalog.KINDS[index]]
		slot.custom_minimum_size.x = 72
		slot.tooltip_text = definition["name"]

	panel = PanelContainer.new()
	panel.theme_type_variation = &"HeaderPanel"
	add_child(panel)
	panel.position = Vector2(24, 112)
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	panel.hide()

	inspection = Label.new()
	inspection.add_theme_stylebox_override("normal", UiTheme.frame(10))
	inspection.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(inspection)
	inspection.hide()
	resized.connect(layout)
	layout()

func layout() -> void:
	toolbar.position = Vector2(maxf(20, (size.x - toolbar.size.x) * 0.5), size.y - toolbar.size.y - 18)
	inspection.position = Vector2(size.x - inspection.size.x - 24, 224)
	if not panel.visible:
		return
	if game.modal == "dialogue":
		panel.position = Vector2((size.x - panel.size.x) * 0.5, size.y - panel.size.y - 44)
	elif not game.modal.is_empty():
		center_panel()
	else:
		var hud_height := maxf(top.size.y, top.get_combined_minimum_size().y)
		panel.position = Vector2(24, top.position.y + hud_height + 14)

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
	result.custom_minimum_size = Vector2(0, 38)
	result.add_theme_font_size_override("font_size", 17)
	result.pressed.connect(action)
	parent.add_child(result)
	return result

func open_panel(title: String) -> void:
	close_panel()
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	var row := HBoxContainer.new()
	content.add_child(row)
	var heading := label(row, title, 27)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	if game.modal.is_empty():
		button(row, "关闭", game.cancel)
	content.add_child(HSeparator.new())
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
	stock_sections.clear()
	stock_selection = ""
	selected_stock = ""
	pack_grid = null
	tech_labels.clear()
	quantity = null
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
				var material_id := "ore" if kind in Catalog.RAW_BUILDINGS else "ingot"
				var required: String = definition.get("tech", "")
				var locked: bool = not required.is_empty() and not game.factory.tech_completed.has(required)
				var prefab: bool = game.factory.owns_prefab(kind)
				var price := "%d %s" % [definition["cost"], Catalog.item_name(material_id)]
				if Catalog.PREFABS.has(kind) and (prefab or kind == "greenhouse"):
					price = "优先使用 " + Catalog.item_name(Catalog.PREFABS[kind])
				if locked:
					price += " · 需 " + Catalog.TECH[required][0]
				var choice := button(content, "%s    %s" % [title, price], game.select_building.bind(kind, index))
				choice.icon = Art.BUILDINGS[kind]
				choice.disabled = (locked or kind == "greenhouse") and not prefab
	button(content, "返回分类", show_categories)

func show_briefing() -> void:
	open_panel("守望 · 启动简报")
	label(content, "生化灾变后，人类大多已变异或接受改造。", 24)
	label(content, "你是以少女形象行动的最强 AI，使命是保护最后的纯净人类。", 24)
	label(content, "回收废金属，架起电网，让工厂为防御提供装备。", 24)
	label(content, "试运行：发电机 → 电塔覆盖 → 采矿、冶炼、锻造 → 装备废料刀。", 22)
	button(content, "进入废土", game.cancel)

func show_inventory() -> void:
	if int(game.factory.backpack.get(selected_item, 0)) <= 0:
		selected_item = ""
	open_panel("背包与装备")
	details = label(content, "", 22)
	if game.beta_enabled:
		var columns := HBoxContainer.new()
		columns.add_theme_constant_override("separation", 18)
		content.add_child(columns)
		var equipment := VBoxContainer.new()
		equipment.custom_minimum_size.x = 320
		columns.add_child(equipment)
		label(equipment, "装备", 20)
		var inventory := VBoxContainer.new()
		columns.add_child(inventory)
		label(inventory, "物品", 20)
		pack_grid = GridContainer.new()
		pack_grid.columns = 6
		var pack_scroll := ScrollContainer.new()
		pack_scroll.custom_minimum_size = Vector2(555, 235)
		inventory.add_child(pack_scroll)
		pack_scroll.add_child(pack_grid)
		pack_signature = ""
		var slots := GridContainer.new()
		slots.columns = 2
		equipment.add_child(slots)
		var names := ["武器 I · 左键", "武器 II · 右键", "护甲", "模块一", "模块二", "模块三", "模块四", "模块五"]
		for index in 8:
			var item: String = game.equipment(index)
			var title := "%s · %s" % [names[index], "空" if item.is_empty() else Catalog.item_name(item)]
			var slot := button(slots, title, game.equip.bind(index, "" if selected_item == item else selected_item))
			slot.theme_type_variation = &"ItemSlot"
		var actions := HBoxContainer.new()
		inventory.add_child(actions)
		if selected_item == "repair":
			button(actions, "使用修复包", game.use_repair)
		for kind in Catalog.PREFABS:
			if Catalog.PREFABS[kind] == selected_item:
				button(actions, "建造 " + Catalog.BUILDINGS[kind]["name"], game.select_building.bind(kind))
		if not selected_item.is_empty() and selected_item != "greenhouse_kit":
			var amount := SpinBox.new()
			amount.min_value = 1
			amount.max_value = maxi(1, int(game.factory.backpack.get(selected_item, 0)))
			actions.add_child(amount)
			button(actions, "销毁", confirm_discard.bind(selected_item, amount))
		refresh()
		return
	weapon_button = button(content, "装备废料刀", game.toggle_equipment.bind("blade"))
	armor_button = button(content, "装备简易铁甲", game.toggle_equipment.bind("armor"))
	refresh()

func confirm_discard(item: String, amount: SpinBox) -> void:
	confirm_destroy(item, read_quantity(amount.get_line_edit().text))

func confirm_destroy(item: String, count: int) -> void:
	if count <= 0:
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "销毁物品"
	dialog.dialog_text = "永久销毁 %s ×%d？" % [Catalog.item_name(item), count]
	dialog.ok_button_text = "销毁"
	dialog.cancel_button_text = "取消"
	dialog.confirmed.connect(game.discard_item.bind(item, count))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func select_pack_item(item: String) -> void:
	selected_item = item
	show_inventory()

func refresh_pack_grid() -> void:
	var inventory: Dictionary = game.factory.backpack
	var key := "%s/%d" % [inventory, game.factory.backpack_capacity]
	if key == pack_signature:
		return
	pack_signature = key
	for child in pack_grid.get_children():
		pack_grid.remove_child(child)
		child.queue_free()
	var used := 0
	for item: String in Catalog.ITEMS:
		var count: int = inventory.get(item, 0)
		var stack: int = Catalog.STACKS.get(item, 1)
		while count > 0:
			var current := mini(stack, count)
			var square := Button.new()
			square.theme_type_variation = &"SelectedSlot" if item == selected_item else &"ItemSlot"
			square.text = "×%d" % current
			square.icon = Art.ITEMS[item]
			square.custom_minimum_size = Vector2(72, 39)
			square.tooltip_text = item_tooltip(item)
			square.gui_input.connect(pack_right_click.bind(item))
			pack_grid.add_child(square)
			square.pressed.connect(select_pack_item.bind(item))
			used += 1
			count -= current
	for index in maxi(0, game.factory.backpack_capacity - used):
		var empty := Button.new()
		empty.theme_type_variation = &"ItemSlot"
		empty.custom_minimum_size = Vector2(72, 39)
		empty.disabled = true
		pack_grid.add_child(empty)

func show_dialogue(line: String) -> void:
	var speaker := line.get_slice("｜", 0)
	open_panel(speaker)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	content.add_child(row)
	var portrait_frame := PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel", UiTheme.frame(8))
	row.add_child(portrait_frame)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(84, 84)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	match speaker:
		"主角": portrait.texture = Art.UNITS["player"]
		"战斗机器人": portrait.texture = Art.UNITS["robot"]
		_: portrait.texture = Art.UI["system"]
	portrait_frame.add_child(portrait)
	var message := label(row, line.get_slice("｜", 1), 24)
	message.custom_minimum_size.x = 720
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var advance := button(content, "继续  Enter", game.next_dialogue)
	advance.theme_type_variation = &"PrimaryButton"
	advance.size_flags_horizontal = SIZE_SHRINK_END

func show_technology() -> void:
	open_panel("科技树")
	var icons := {"military": Art.ITEMS["crossbow"], "defense": Art.BUILDINGS["turret"], "core": Art.ITEMS["health_mod"]}
	for id: String in Catalog.TECH:
		tech_labels[id] = label(content, "", 22)
		var description: String = {"military": "解锁复合弩及弩矢", "defense": "解锁弩车塔", "core": "生命上限 +20%"}[id]
		button(content, description + " · 研究", game.factory.select_research.bind(id)).icon = icons[id]
	refresh()

func show_rewards() -> void:
	open_panel("阶段奖励 · 三选一")
	var row := HBoxContainer.new()
	content.add_child(row)
	var buff_icons := {
		"speed": Art.ITEMS["speed_mod"], "health": Art.ITEMS["health_mod"],
		"attack": Art.ITEMS["blade"], "industry": Art.ITEMS["engineer_mod"],
		"gather": Art.ITEMS["gather_mod"], "defense": Art.BUILDINGS["turret"],
	}
	for id: String in game.run.offers:
		button(row, game.run.REWARDS[id], game.choose_reward.bind(id)).icon = Art.ITEMS.get(id, buff_icons.get(id))
	center_panel()

func show_result(result: String) -> void:
	open_panel(result)
	var run = game.run
	var core: Factory.Building = game.factory.greenhouse
	label(content, "本局 %.0f 秒 · 防守 %.0f 秒\n波次 %d / 2 · 温室 %s\n击杀 %d · 死亡 %d · 完工 %d · 科技 %d" % [
		run.time_total, run.defense_time, run.cleared.size(),
		("已摧毁" if game.factory.greenhouse_lost else "未建造") if core == null else "%d / %d" % [core.hp, core.stage_max_hp],
		run.kills, run.deaths, game.factory.constructions, game.factory.tech_completed.size()], 24)
	button(content, "重新开始", func(): get_tree().reload_current_scene())
	button(content, "返回主菜单", show_main_menu)
	center_panel()

func show_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")

func center_panel() -> void:
	panel.position = (size - panel.size) * 0.5

func show_building(target: Factory.Building) -> void:
	open_panel(target.name_text())
	panel_state = target.state
	details = label(content, "", 22)
	match target.state:
		Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN:
			var upgrading := target.upgrade_in_progress()
			var name_text := Catalog.item_name(game.factory.project_item(target))
			button(content, "投入 1 " + name_text, game.factory.supply.bind(target, 1))
			supply_button = button(content, "补齐材料", game.factory.supply.bind(target, game.factory.project_cost(target)))
			button(content, "取回 1 " + name_text, game.factory.supply.bind(target, -1))
			start_button = button(content, "开始升级" if upgrading else "开始建造", game.factory.start.bind(target))
			button(content, "取消升级" if upgrading else "取消建造", game.abandon_project.bind(target))
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			button(content, "取消升级" if target.upgrade_in_progress() else "取消建造", game.abandon_project.bind(target))
		Factory.Building.State.ACTIVE:
			if target.kind == "forge":
				var choices := OptionButton.new()
				content.add_child(choices)
				var recipes := Catalog.FORGE_RECIPES.keys()
				choices.add_item("选择配方")
				choices.set_item_disabled(0, true)
				for id: String in recipes:
					var required: String = Catalog.FORGE_RECIPES[id][5]
					var locked: bool = not required.is_empty() and not game.factory.tech_completed.has(required)
					var recipe: Array = Catalog.FORGE_RECIPES[id]
					choices.add_item("%s ×%d · %s ×%d · %.1f 秒%s" % [
						Catalog.item_name(id), recipe[4], Catalog.item_name(recipe[0]), recipe[1], recipe[3],
						" · 科技锁定" if locked else ""])
					choices.set_item_disabled(choices.item_count - 1, locked)
				choices.select(recipes.find(target.recipe_id) + 1)
				choices.item_selected.connect(change_recipe.bind(target, recipes))
			if target.capacity("input") + target.capacity("output") + target.capacity("storage") > 0:
				show_stock(target)
			if target.kind not in ["warehouse", "wall", "greenhouse"]:
				button(content, "关闭模块" if target.enabled else "开启模块", toggle_module.bind(target))
			if Catalog.UPGRADES.has(target.kind):
				var upgrade: Dictionary = Catalog.UPGRADES[target.kind]
				button(content, "%s · %d 废金属锭 · %d 秒" % [
					Catalog.BUILDINGS[upgrade["target"]]["name"], upgrade["cost"], upgrade["time"]
				], game.upgrade_managed.bind(target))
	refresh()

func change_recipe(index: int, target: Factory.Building, recipes: Array) -> void:
	game.factory.set_recipe(target, recipes[index - 1])
	show_building(target)

func toggle_module(target: Factory.Building) -> void:
	game.factory.toggle_module(target)
	show_building(target)

func item_tooltip(item: String) -> String:
	var config: Dictionary = Catalog.ITEMS[item]
	var types: String = config["category"]
	if types in ["武器", "护甲", "功能模块"]:
		types += " / 装备"
	elif item == "bolt":
		types += " / 消耗品"
	var lines := PackedStringArray([config["name"], "类型  " + types, "描述  " + str(config.get("description", "待补充"))])
	if config.has("damage"):
		lines.append("装备属性  攻击 %d · 射程 %.1f 格 · 间隔 %.1f 秒" % [config["damage"], config["range"], config["interval"]])
	if config.has("armor"):
		lines.append("装备属性  护甲 +%d" % config["armor"])
	var module_stats: Dictionary = {
		"storage_mod": "背包 +6 格", "engineer_mod": "建造与交互距离各 +1 格",
		"gather_mod": "每次采集 +1", "speed_mod": "移动速度 +0.5 格/秒", "health_mod": "生命 +20 · 护甲 +1"
	}
	if module_stats.has(item):
		lines.append("装备属性  " + module_stats[item])
	return "\n".join(lines)

func pack_right_click(event: InputEvent, item: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		return
	if item_menu != null:
		item_menu.queue_free()
	item_menu = PopupMenu.new()
	var menu := item_menu
	add_child(menu)
	var category: String = Catalog.ITEMS[item]["category"]
	if category == "武器":
		menu.add_item("装备到武器 I", 0)
		menu.add_item("装备到武器 II", 1)
	elif category == "护甲":
		menu.add_item("装备护甲", 2)
	elif category == "功能模块":
		for slot in range(3, 8):
			menu.add_item("装备到模块 %d" % (slot - 2), slot)
	if item == "repair":
		menu.add_item("使用修复包", 8)
	if item != "greenhouse_kit":
		menu.add_item("销毁 1 件…", 9)
	for kind in Catalog.PREFABS:
		if Catalog.PREFABS[kind] == item:
			menu.add_item("建造 " + Catalog.BUILDINGS[kind]["name"], 10)
	if menu.item_count == 0:
		menu.queue_free()
		item_menu = null
		return
	menu.id_pressed.connect(pack_action.bind(item), CONNECT_DEFERRED)
	menu.popup_hide.connect(func():
		if item_menu == menu:
			item_menu = null
		menu.queue_free())
	menu.position = DisplayServer.mouse_get_position()
	menu.popup()
	get_viewport().set_input_as_handled()

func pack_action(id: int, item: String) -> void:
	if game.mode != game.Mode.MANAGE or game.managed != null or int(game.factory.backpack.get(item, 0)) <= 0:
		return
	if id < 8:
		game.equip(id, item)
	elif id == 8:
		game.use_repair()
	elif id == 9:
		confirm_destroy(item, 1)
	else:
		for kind in Catalog.PREFABS:
			if Catalog.PREFABS[kind] == item:
				game.select_building(kind)
				break

func show_stock(target: Factory.Building) -> void:
	var group := HBoxContainer.new()
	group.add_theme_constant_override("separation", 14)
	content.add_child(group)
	for section in ["backpack", "input", "output", "storage"]:
		if section != "backpack" and target.capacity(section) == 0:
			continue
		var column := VBoxContainer.new()
		group.add_child(column)
		var title := label(column, "", 19)
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(250, 146)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		column.add_child(scroll)
		var grid := GridContainer.new()
		grid.columns = 3
		scroll.add_child(grid)
		stock_sections[section] = {"label": title, "grid": grid, "key": ""}

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)
	stock_title = label(actions, "选择物品", 19)
	stock_title.size_flags_horizontal = SIZE_EXPAND_FILL
	quantity = LineEdit.new()
	quantity.text = "1"
	quantity.max_length = 6
	quantity.select_all_on_focus = true
	quantity.custom_minimum_size.x = 100
	quantity.tooltip_text = "存取数量"
	actions.add_child(quantity)
	store_button = button(actions, "存入", transfer_selected.bind(target, true))
	take_button = button(actions, "取出", transfer_selected.bind(target, false))

func read_quantity(value: String) -> int:
	var typed := value.strip_edges()
	if not typed.is_valid_int() or typed.to_int() < 1:
		return 0
	return typed.to_int()

func transfer_selected(target: Factory.Building, deposit: bool) -> void:
	if not can_transfer(target, deposit):
		return
	var amount := read_quantity(quantity.text)
	if amount == 0:
		game.show_notice("请输入有效的存取数量")
		return
	game.factory.transfer(target, stock_selection, deposit, amount, selected_stock == "input")
	refresh()

func stock_clicked(target: Factory.Building, section: String, item: String, amount: int) -> void:
	stock_selection = item
	selected_stock = section
	var deposit := section == "backpack"
	if amount > 0 and can_transfer(target, deposit):
		game.factory.transfer(target, item, deposit, amount, section == "input")
	refresh()

func stock_right_click(event: InputEvent, target: Factory.Building, section: String, item: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		stock_clicked(target, section, item, 1)
		get_viewport().set_input_as_handled()

func stock_left_click(target: Factory.Building, section: String, item: String) -> void:
	var amount := 0
	if Input.is_physical_key_pressed(KEY_CTRL):
		amount = 1000000
	elif Input.is_physical_key_pressed(KEY_SHIFT):
		amount = Catalog.STACKS.get(item, 1)
	stock_clicked(target, section, item, amount)

func can_transfer(target: Factory.Building, deposit: bool) -> bool:
	if stock_selection.is_empty() or game.managed != target or Factory.distance_to(target.area, game.player) > game.management_range():
		return false
	if deposit:
		if selected_stock != "backpack" or int(game.factory.backpack.get(stock_selection, 0)) <= 0:
			return false
		if target.capacity("storage") > 0:
			return Factory.room(game.factory.stock_counts(target), target.capacity("storage"), stock_selection) > 0
		return target.accepts_item() == stock_selection and game.factory.input_free(target) > 0
	if selected_stock == "backpack" or game.factory.backpack_free(stock_selection) == 0:
		return false
	return int(stock_contents(target, selected_stock).get(stock_selection, 0)) > 0

func stock_contents(target: Factory.Building, section: String) -> Dictionary:
	match section:
		"backpack": return game.factory.backpack
		"storage": return game.factory.stock_counts(target)
		"input": return target.input
		"output": return target.output
	return {}

func refresh_stock(target: Factory.Building) -> void:
	for section: String in stock_sections:
		var state: Dictionary = stock_sections[section]
		var contents := stock_contents(target, section)
		var capacity: int = game.factory.backpack_capacity if section == "backpack" else target.capacity(section)
		var heading: String = {"backpack": "背包", "storage": "仓储", "input": "输入", "output": "输出"}[section]
		state["label"].text = "%s  %d / %d 格" % [heading, Factory.slots(contents), capacity]
		var key := "%s/%d/%s" % [contents, capacity, stock_selection if section == selected_stock else ""]
		if state["key"] == key:
			continue
		state["key"] = key
		var grid: GridContainer = state["grid"]
		for child in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
		var used := 0
		for item: String in Catalog.ITEMS:
			var count: int = contents.get(item, 0)
			var stack: int = Catalog.STACKS.get(item, 1)
			while count > 0:
				var current := mini(stack, count)
				var square := button(grid, "×%d" % current, stock_left_click.bind(target, section, item))
				square.theme_type_variation = &"SelectedSlot" if item == stock_selection and section == selected_stock else &"ItemSlot"
				square.icon = Art.ITEMS[item]
				square.custom_minimum_size.x = 75
				square.tooltip_text = item_tooltip(item)
				square.gui_input.connect(stock_right_click.bind(target, section, item))
				count -= current
				used += 1
		for index in maxi(0, capacity - used):
			var empty := Button.new()
			empty.theme_type_variation = &"ItemSlot"
			empty.custom_minimum_size = Vector2(75, 38)
			empty.disabled = true
			grid.add_child(empty)
	stock_title.text = "选择物品" if stock_selection.is_empty() else Catalog.item_name(stock_selection)
	store_button.disabled = not can_transfer(target, true)
	take_button.disabled = not can_transfer(target, false)

func blocks_world(point: Vector2) -> bool:
	return top.get_global_rect().has_point(point) or toolbar.get_global_rect().has_point(point) or (
		panel.visible and panel.get_global_rect().has_point(point)
	) or (game.beta_enabled and game.minimap_rect().has_point(point))

func refresh() -> void:
	toolbar.visible = game.modal.is_empty()
	health.max_value = game.max_health()
	hud.text = "守望 AI    生命 %d / %d    ⛨ %d\n%s" % [
		game.player_hp, game.max_health(), game.player_armor(), game.MODE_NAMES[game.mode]
	]
	if game.beta_enabled:
		var run = game.run
		hud.text += "\n" + ("防守 %.0f 秒 · 已来袭 %d / 2 波" % [run.defense_time, run.wave_count] if run.defending else "自由准备 · 建成温室后开始防守")
		for index in run.wave_sites:
			var seconds: float = float(run.wave_warning.get(index, 0)) - run.defense_time
			if seconds > 0:
				hud.text += "\n第 %d 波来袭 · %.0f 秒" % [index + 1, seconds]
			elif not run.cleared.has(index):
				var active: int = run.units.filter(func(unit): return unit.wave == index and unit.hp > 0).size()
				hud.text += "\n第 %d 波进攻 · 剩余 %d" % [index + 1, active]
		if run.defending and run.wave_count < run.WAVES.size():
			hud.text += "\n下一波 %.0f 秒" % maxf(0.0, run.WAVES[run.wave_count] - run.defense_time)
		if run.quest == 1:
			hud.text += "\n重启战斗小队 · 废金属锭 %d / 20" % mini(20, int(game.factory.backpack.get("ingot", 0)))
	health.value = game.player_hp
	if game.player_hp <= 0:
		hint.text = "守望 AI 已停机 · %.1f 秒后重启" % maxf(0, game.run.respawn_left) if game.beta_enabled else "守望 AI 已停机 · 按 Enter 重新开始"
	elif game.gathering > 0:
		hint.text = "采集废金属 · %d%%" % roundi(game.gathering * 100)
	elif game.can_talk_to_robot():
		hint.text = "E 与废土战斗机器人交互"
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
	for id: String in tech_labels:
		var data: Array = Catalog.TECH[id]
		var status := "已完成" if game.factory.tech_completed.has(id) else ("研究中" if game.factory.research == id else "待研究")
		if not data[2].is_empty() and not game.factory.tech_completed.has(data[2]):
			status = "前置 " + Catalog.TECH[data[2]][0]
		tech_labels[id].text = "%s · %d / %d · %s" % [data[0], game.factory.tech_progress.get(id, 0), data[1], status]
	layout()

func refresh_panel() -> void:
	var target: Factory.Building = game.managed
	if target == null:
		if pack_grid != null:
			refresh_pack_grid()
			var selected_text := "" if selected_item.is_empty() else "\n已选择 " + Catalog.item_name(selected_item)
			details.text = "背包 %d / %d 格\n移速 %.1f 格/秒 · 建造 %.0f 格 · 管理 %.0f 格%s" % [
				Factory.slots(game.factory.backpack_reserved()), game.factory.backpack_capacity,
				(4.0 + game.modules.count("speed_mod") * 0.5) * (1.0 + float(game.run.buffs.get("speed", 0))),
				game.factory.reach, game.management_range() / Factory.CELL, selected_text]
			for index in 2:
				var item: String = game.equipment(index)
				if not item.is_empty():
					var stats: Dictionary = Catalog.ITEMS[item]
					details.text += "\n武器 %d · %s · 攻击 %d · %.1f 格 · %.1f 秒" % [
						index + 1, Catalog.item_name(item), roundi(float(stats["damage"]) * (1.0 + float(game.run.buffs.get("attack", 0)))),
						stats["range"], stats["interval"]]
					if item == "crossbow":
						details.text += " · 弩矢 %d" % int(game.factory.backpack.get("bolt", 0))
			if game.repair_delay > 0:
				details.text += "\n修复包冷却 %.1f 秒" % game.repair_delay
			return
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
			var material_id: String = game.factory.project_item(target)
			var available: int = game.factory.backpack.get(material_id, 0)
			details.text = "%s    背包 %d %s" % [state_text(target), available, Catalog.item_name(material_id)]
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
					Factory.slots(target.input), target.capacity("input"), Factory.count_items(game.factory.pending_materials(target))]
			if config.has("output"):
				details.text += "\n输出 %d / %d（预留 %d）" % [
					Factory.slots(target.output), target.capacity("output"), int(target.cycle_left > 0.0)]
			if not stock_sections.is_empty():
				refresh_stock(target)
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
			return "运输 0 / %d 格" % Catalog.TRANSPORT_CAPACITY
		return "运输 1 / %d 格 · %s ×%d" % [Catalog.TRANSPORT_CAPACITY, Catalog.item_name(target.cargo), target.cargo_count]
	if config.has("storage"):
		return "库存 %d / %d 格" % [Factory.slots(game.factory.stock_counts(target)), target.capacity("storage")]
	if target.kind == "tower":
		return "已启用 · 供电半径 %d 格" % config["radius"]
	if config.has("charge"):
		return "储电 %d / %d E · %s" % [target.charge, config["charge"], "已接入" if target.grid_id else "未接入"]
	if config.has("generation"):
		return "发电能力 %d E/s · %s" % [config["generation"], "已接入" if target.grid_id else "未接入"]
	if target.kind == "greenhouse":
		return "保护目标 · 自动修复附近主角"
	if target.kind in ["lab", "turret"]:
		return "运行中" if target.powered else "待命 · 检查电力、输入及运行目标"
	if target.recipe().is_empty():
		return "请选择生产配方" if target.kind == "forge" else "待命"
	if game.factory.ready_to_produce(target):
		if not target.powered:
			return "缺电 · 需要 %d E/s" % config["power"]
		return "生产中 · %.1f 秒" % target.cycle_left
	if Factory.room(target.output, target.capacity("output"), target.recipe()[2]) <= 0:
		return "输出已满"
	return "废金属堆已耗尽" if target.kind == "mine" else "等待原料"
