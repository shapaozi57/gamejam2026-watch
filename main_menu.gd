extends Control

const Art = preload("res://game_art.gd")
const UiTheme = preload("res://ui_theme.gd")

const GAME_SCENE := "res://main.tscn"
const INK := Color("#101b19")
const PAPER := Color("#f0ebd8")
const MUTED := Color("#afc1b2")
const ACCENT := Color("#e7bf76")

var home := VBoxContainer.new()
var controls := VBoxContainer.new()
var start_button: Button
var back_button: Button
var controls_button: Button
var status: Label

func _ready() -> void:
	theme = UiTheme.create(25)

	var body := CenterContainer.new()
	add_child(body)
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.mouse_filter = MOUSE_FILTER_IGNORE
	var plate := PanelContainer.new()
	plate.theme_type_variation = &"HeaderPanel"
	plate.custom_minimum_size = Vector2(700, 630)
	body.add_child(plate)
	var pages := CenterContainer.new()
	plate.add_child(pages)
	pages.add_child(home)
	pages.add_child(controls)
	for column in [home, controls]:
		column.custom_minimum_size.x = 490
		column.add_theme_constant_override("separation", 14)

	var title := caption(home, "守望", 112, PAPER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var subtitle := caption(home, "建造工厂，守护人类温室", 25, MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 22
	home.add_child(spacer)
	start_button = action(home, "开始游戏", start_game)
	start_button.theme_type_variation = &"PrimaryButton"
	controls_button = action(home, "操作说明", show_controls.bind(true))
	action(home, "退出游戏", get_tree().quit)
	status = caption(home, "", 19, ACCENT)

	caption(controls, "操作说明", 54, PAPER)
	var bindings := [
		["WASD", "移动"],
		["鼠标左键 / 右键", "使用武器 I / II（常规状态）"],
		["长按 F / E", "采集脚下资源 / 交互"],
		["B / R / X / U", "建造 / 旋转 / 拆除 / 升级"],
		["Tab / T", "背包 / 科技树"],
		["滚轮 / Esc", "缩放 / 关闭当前面板"]
	]
	for binding in bindings:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 24)
		controls.add_child(row)
		caption(row, binding[0], 22, ACCENT).custom_minimum_size.x = 204
		caption(row, binding[1], 22, PAPER)
	back_button = action(controls, "返回主菜单", show_controls.bind(false))
	resized.connect(queue_redraw)
	show_controls(false)

func caption(parent: Container, value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func action(parent: Container, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 62
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func show_controls(visible_controls: bool) -> void:
	home.visible = not visible_controls
	controls.visible = visible_controls
	if visible_controls:
		back_button.grab_focus()
	else:
		start_button.grab_focus()

func start_game() -> void:
	var result := get_tree().change_scene_to_file(GAME_SCENE)
	if result != OK:
		status.text = "无法启动游戏（%d）" % result

func _unhandled_key_input(event: InputEvent) -> void:
	if controls.visible and event.is_action_pressed("ui_cancel"):
		show_controls(false)
		controls_button.grab_focus()
		get_viewport().set_input_as_handled()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var center := size * 0.5
	var tile_size := Vector2(128, 128)
	for y in ceili(size.y / tile_size.y):
		for x in ceili(size.x / tile_size.x):
			var tile := "land_2" if (x * 7 + y * 11 + x * y) % 5 < 2 else "land"
			draw_texture_rect(Art.TERRAIN[tile], Rect2(Vector2(x, y) * tile_size, tile_size), false, Color("#4b493d"))
			if (x * 13 + y * 7 + x * y) % 11 == 0:
				draw_texture_rect(Art.TERRAIN["ruin"], Rect2(Vector2(x, y) * tile_size, tile_size), false, Color("#6b7165"))
	var installations := {
		"greenhouse": Vector2(0.19, 0.45), "tower": Vector2(0.28, 0.23),
		"lab": Vector2(0.82, 0.58), "warehouse": Vector2(0.88, 0.25),
		"generator": Vector2(0.77, 0.82), "turret": Vector2(0.13, 0.78)
	}
	for kind in installations:
		var at: Vector2 = size * installations[kind]
		var extent := Vector2.ONE * (330 if kind == "greenhouse" else 180)
		draw_texture_rect(Art.BUILDINGS[kind], Rect2(at - extent * 0.5, extent), false, Color("#98ada1"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#08161262"))
	var radius := minf(size.x, size.y) * 0.42
	for ratio in [0.74, 0.9, 1.0]:
		draw_arc(center, radius * ratio, 0, TAU, 120, Color("#31463a"), 1.5, true)
	for axis in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		draw_line(center + axis * radius * 0.95, center + axis * radius * 1.07, Color("#7b7557"), 2)
