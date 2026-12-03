extends Control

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
	var typeface := SystemFont.new()
	typeface.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "Segoe UI"])
	theme = Theme.new()
	theme.default_font = typeface
	theme.default_font_size = 25
	theme.set_color("font_color", "Label", PAPER)
	theme.set_color("font_color", "Button", PAPER)
	theme.set_stylebox("normal", "Button", surface(Color("#1b2a25"), Color("#476052")))
	theme.set_stylebox("hover", "Button", surface(Color("#2b4136"), ACCENT))
	theme.set_stylebox("pressed", "Button", surface(Color("#375041"), ACCENT))
	theme.set_stylebox("focus", "Button", surface(Color.TRANSPARENT, ACCENT))

	var body := CenterContainer.new()
	add_child(body)
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_child(home)
	body.add_child(controls)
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
	start_button.add_theme_stylebox_override("normal", surface(ACCENT, ACCENT))
	start_button.add_theme_stylebox_override("hover", surface(Color("#f6d69c"), PAPER))
	start_button.add_theme_stylebox_override("pressed", surface(Color("#c8a160"), PAPER))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		start_button.add_theme_color_override(state, INK)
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

func surface(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	return style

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
	var step := 64.0
	var grid := Color("#20312b")
	for x in range(0, ceili(size.x), int(step)):
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid)
	for y in range(0, ceili(size.y), int(step)):
		draw_line(Vector2(0, y), Vector2(size.x, y), grid)
	var radius := minf(size.x, size.y) * 0.42
	for ratio in [0.74, 0.9, 1.0]:
		draw_arc(center, radius * ratio, 0, TAU, 120, Color("#31463a"), 1.5, true)
	for axis in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		draw_line(center + axis * radius * 0.95, center + axis * radius * 1.07, Color("#7b7557"), 2)
	var plate := Rect2(center - Vector2(310, 315), Vector2(620, 630))
	draw_rect(plate, Color("#101b19f7"))
	draw_rect(plate, Color("#425448"), false, 1)
