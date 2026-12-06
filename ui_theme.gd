extends RefCounted

const PANEL := preload("res://assets/art/ui/panel.png")
const HEADER := preload("res://assets/art/ui/panel_header.png")
const BUTTON := preload("res://assets/art/ui/button.png")
const SLOT := preload("res://assets/art/ui/slot.png")
const TRACK := preload("res://assets/art/ui/bar_track.png")
const HEALTH := preload("res://assets/art/ui/bar_health.png")
const ACCENT := preload("res://assets/art/ui/bar_accent.png")

const PAPER := Color("#f0ebd8")
const MUTED := Color("#89998f")
const INK := Color("#161e18")
const GOLD := Color("#f5d695")

static func durability_color(fraction: float) -> Color:
	if fraction <= 0.3:
		return Color("#f39182")
	if fraction <= 0.6:
		return Color("#f5c776")
	return Color("#90dbb4")

static func create(font_size: int) -> Theme:
	var skin := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	skin.default_font = font
	skin.default_font_size = font_size

	var panel := frame()
	skin.set_stylebox("panel", "PanelContainer", panel)
	skin.set_type_variation("HeaderPanel", "PanelContainer")
	skin.set_stylebox("panel", "HeaderPanel", box(HEADER, Color("#485c52"), Vector4(15, 18, 15, 14), Vector4(16, 23, 16, 16)))
	skin.set_color("font_color", "Label", PAPER)
	skin.set_stylebox("normal", "TooltipPanel", frame(8))
	skin.set_color("font_color", "TooltipLabel", PAPER)
	skin.set_color("font_shadow_color", "TooltipLabel", Color.TRANSPARENT)

	var tones := [Color("#425a4f"), Color("#59806b"), Color("#385244"), Color("#29352f")]
	var states := ["normal", "hover", "pressed", "disabled"]
	var focus := box(PANEL, GOLD, Vector4.ONE * 4, Vector4.ZERO)
	focus.draw_center = false
	for type in ["Button", "OptionButton", "ItemSlot", "SelectedSlot", "PrimaryButton"]:
		skin.set_color("font_color", type, PAPER)
		skin.set_color("font_hover_color", type, PAPER)
		skin.set_color("font_pressed_color", type, PAPER)
		skin.set_color("font_focus_color", type, PAPER)
		skin.set_color("font_disabled_color", type, MUTED)
		skin.set_stylebox("focus", type, focus)
	skin.set_type_variation("ItemSlot", "Button")
	skin.set_type_variation("SelectedSlot", "ItemSlot")
	skin.set_type_variation("PrimaryButton", "Button")
	skin.set_constant("icon_max_width", "Button", 25)
	for index in states.size():
		var state: String = states[index]
		var surface := button_box(BUTTON, tones[index])
		skin.set_stylebox(state, "Button", surface)
		skin.set_stylebox(state, "OptionButton", surface)
		skin.set_stylebox(state, "ItemSlot", button_box(SLOT, tones[index]))
		skin.set_stylebox(state, "SelectedSlot", button_box(SLOT, Color("#8e7750") if state == "hover" else Color("#6f5b3c")))
	var gold_tones := [Color("#ebbd77"), Color("#ffe1a7"), Color("#c19b62"), tones[3]]
	for index in states.size():
		skin.set_stylebox(states[index], "PrimaryButton", button_box(BUTTON, gold_tones[index]))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		skin.set_color(state, "PrimaryButton", INK)

	var bar_slices := Vector4(4, 3, 4, 3)
	var track := box(TRACK, Color("#42544e"), bar_slices, Vector4.ZERO)
	skin.set_stylebox("background", "ProgressBar", track)
	skin.set_stylebox("fill", "ProgressBar", box(HEALTH, Color("#e7bdb1"), bar_slices, Vector4.ZERO))
	skin.set_stylebox("separator", "HSeparator", box(ACCENT, Color("#6a9b89"), bar_slices, Vector4(0, 2, 0, 2)))
	skin.set_constant("separation", "HSeparator", 4)
	for type in ["HScrollBar", "VScrollBar"]:
		var padding := Vector4(0, 5, 0, 5) if type == "HScrollBar" else Vector4(5, 0, 5, 0)
		var grabber := box(ACCENT, Color("#9abfac"), bar_slices, padding)
		skin.set_stylebox("scroll", type, box(TRACK, Color("#42544e"), bar_slices, padding))
		skin.set_stylebox("grabber", type, grabber)
		skin.set_stylebox("grabber_highlight", type, box(ACCENT, GOLD, bar_slices, padding))
		skin.set_stylebox("grabber_pressed", type, grabber)

	var input := box(SLOT, Color("#2c3933"), Vector4.ONE * 9, Vector4(8, 5, 8, 5))
	skin.set_stylebox("normal", "LineEdit", input)
	skin.set_stylebox("read_only", "LineEdit", input)
	skin.set_stylebox("focus", "LineEdit", focus)
	skin.set_color("font_color", "LineEdit", PAPER)
	skin.set_color("font_placeholder_color", "LineEdit", MUTED)
	skin.set_color("caret_color", "LineEdit", PAPER)
	var spin_states := ["background", "background_hovered", "background_pressed", "background_disabled"]
	for index in spin_states.size():
		var step := box(BUTTON, tones[index], Vector4.ONE * 4, Vector4(2, 1, 2, 1))
		skin.set_stylebox("up_" + spin_states[index], "SpinBox", step)
		skin.set_stylebox("down_" + spin_states[index], "SpinBox", step)

	skin.set_stylebox("panel", "PopupMenu", frame(10))
	skin.set_stylebox("hover", "PopupMenu", box(BUTTON, tones[1], Vector4.ONE * 9, Vector4.ZERO))
	skin.set_color("font_color", "PopupMenu", PAPER)
	skin.set_color("font_hover_color", "PopupMenu", PAPER)
	skin.set_color("font_disabled_color", "PopupMenu", MUTED)
	skin.set_stylebox("panel", "AcceptDialog", panel)
	var window_frame := frame()
	window_frame.expand_margin_top = 30
	skin.set_stylebox("embedded_border", "Window", window_frame)
	skin.set_stylebox("embedded_unfocused_border", "Window", window_frame)
	skin.set_color("title_color", "Window", PAPER)
	return skin

static func frame(padding: float = 16.0) -> StyleBoxTexture:
	return box(PANEL, Color("#3e5148"), Vector4.ONE * 13, Vector4.ONE * padding)

static func button_box(texture: Texture2D, tint: Color) -> StyleBoxTexture:
	return box(texture, tint, Vector4(13, 12, 13, 15), Vector4(10, 5, 10, 7))

static func box(texture: Texture2D, tint: Color, slices: Vector4, padding: Vector4) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.modulate_color = tint
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, slices[side])
		style.set_content_margin(side, padding[side])
	return style
