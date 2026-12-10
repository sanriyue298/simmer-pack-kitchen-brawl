class_name EventModalV2
extends Control

signal option_chosen(option_index: int)

var run_state: RunStateV2 = null
var event_def: V2Types.KitchenEventDef = null
var audio: AudioManagerV2 = null

var _card_rect: Rect2 = Rect2()
var _option_rects: Array[Rect2] = []
var _hovered_idx: int = -1
var _open_progress: float = 0.0
var _deny_toast: String = ""
var _deny_timer: float = 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()


func set_audio_manager(p_audio: AudioManagerV2) -> void:
	audio = p_audio


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_modal()


func open_event(p_run_state: RunStateV2, p_event: V2Types.KitchenEventDef) -> void:
	run_state = p_run_state
	event_def = p_event
	_hovered_idx = -1
	_open_progress = 0.0
	_deny_toast = ""
	_deny_timer = 0.0
	visible = (event_def != null)
	_layout_modal()
	queue_redraw()


func close_modal() -> void:
	visible = false
	event_def = null


func _layout_modal() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var cw: float = minf(636.0, w - 36.0)
	var ch: float = minf(740.0, h - 90.0)
	_card_rect = Rect2(Vector2((w - cw) * 0.5, (h - ch) * 0.5), Vector2(cw, ch))

	_option_rects.clear()
	var opt_top: float = _card_rect.position.y + 232.0
	var opt_gap: float = 14.0
	var opt_h: float = floorf((_card_rect.end.y - 34.0 - opt_top - opt_gap * 2.0) / 3.0)
	opt_h = clampf(opt_h, 118.0, 152.0)
	for i: int in range(3):
		_option_rects.append(Rect2(Vector2(_card_rect.position.x + 24.0, opt_top + float(i) * (opt_h + opt_gap)), Vector2(cw - 48.0, opt_h)))


func _process(delta: float) -> void:
	if not visible:
		return
	var dirty: bool = false
	if _open_progress < 1.0:
		_open_progress = minf(1.0, _open_progress + delta * 3.5)
		dirty = true
	if _deny_timer > 0.0:
		_deny_timer = maxf(0.0, _deny_timer - delta)
		if _deny_timer <= 0.0:
			_deny_toast = ""
		dirty = true
	if dirty:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not visible or event_def == null:
		return
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var nh: int = -1
		for i: int in range(mini(_option_rects.size(), event_def.options.size())):
			if _option_rects[i].has_point(mm.position):
				nh = i
				break
		if nh != _hovered_idx:
			_hovered_idx = nh
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			for i: int in range(mini(_option_rects.size(), event_def.options.size())):
				if _option_rects[i].has_point(mb.position):
					var opt: V2Types.KitchenEventOption = event_def.options[i]
					if opt.gold_cost > 0 and run_state != null and run_state.gold < opt.gold_cost:
						if audio != null:
							audio.play_error()
						_deny_toast = "金币不足！该选项需要 %d 金（当前 %d 金）" % [opt.gold_cost, run_state.gold]
						_deny_timer = 2.0
						queue_redraw()
						accept_event()
						return
					option_chosen.emit(i)
					accept_event()
					return


func _accent_col(key: String) -> Color:
	match key:
		"dessert":
			return UiThemeV2.COL_DESSERT
		"spice":
			return UiThemeV2.COL_SPICE
		"fortune":
			return UiThemeV2.COL_FORTUNE
		"legend":
			return UiThemeV2.RARITY_LEGEND_BORDER
		_:
			return UiThemeV2.COL_BAKERY


func _draw() -> void:
	if not visible or event_def == null:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()

	var bg_a: float = 0.66 * clampf(_open_progress * 1.4, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.09, 0.06, bg_a), true)

	var ease_p: float = 1.0 - pow(1.0 - _open_progress, 3.0)
	var sc: float = lerpf(0.93, 1.0, ease_p)
	var center: Vector2 = _card_rect.get_center()
	draw_set_transform(center - center * sc, 0.0, Vector2(sc, sc))

	var accent: Color = _accent_col(event_def.accent_key)
	UiThemeV2.draw_rounded_box(self, Rect2(_card_rect.position + Vector2(0.0, 8.0), _card_rect.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 24.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _card_rect, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 24.0, 3.5)
	UiThemeV2.draw_rounded_box(self, _card_rect.grow(-8.0), Color(0.996, 0.962, 0.905, 0.96), UiThemeV2.WOOD_MID, 18.0, 1.8)

	var x0: float = _card_rect.position.x + 24.0
	var cw: float = _card_rect.size.x - 48.0
	var y0: float = _card_rect.position.y + 22.0

	# Header Banner
	var hdr := Rect2(Vector2(x0, y0), Vector2(cw, 82.0))
	UiThemeV2.draw_rounded_box(self, hdr, accent, UiThemeV2.COCOA_DARK, 16.0, 2.8)
	draw_string(f_bold, Vector2(hdr.position.x, hdr.position.y + 22.0), "关间厨房奇遇 · 3 选 1 抉择", HORIZONTAL_ALIGNMENT_CENTER, cw, 13, Color(1.0, 0.96, 0.85, 0.95))
	UiThemeV2.draw_outlined_text(self, f_bold, Vector2(hdr.position.x, hdr.position.y + 56.0), event_def.title, HORIZONTAL_ALIGNMENT_CENTER, cw, 27, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 4)
	draw_string(f_bold, Vector2(hdr.position.x, hdr.position.y + 76.0), event_def.subtitle, HORIZONTAL_ALIGNMENT_CENTER, cw, 12, Color(1.0, 0.95, 0.84, 0.94))

	# Story + Current Resource Strip
	var story_r := Rect2(Vector2(x0, y0 + 92.0), Vector2(cw, 108.0))
	UiThemeV2.draw_rounded_box(self, story_r, UiThemeV2.CREAM_CARD, UiThemeV2.WOOD_LIGHT, 14.0, 1.8)
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(x0 + 16.0, story_r.position.y + 26.0), UiThemeV2.strip_emojis(event_def.story), HORIZONTAL_ALIGNMENT_LEFT, cw - 32.0, 15, 3, UiThemeV2.COCOA_DARK)
	if run_state != null:
		var res_str: String = "当前状态：金币 %d 金 · 口碑红心 %d/%d · 便当格 %d/30" % [
			run_state.gold,
			run_state.hearts,
			run_state.max_hearts,
			run_state.grid.get_unlocked_count(),
		]
		draw_string(f_bold, Vector2(x0 + 16.0, story_r.end.y - 12.0), res_str, HORIZONTAL_ALIGNMENT_LEFT, cw - 32.0, 13, UiThemeV2.COCOA_MID)

	# 3 Choice Cards
	for i: int in range(mini(_option_rects.size(), event_def.options.size())):
		var opt: V2Types.KitchenEventOption = event_def.options[i]
		var rr: Rect2 = _option_rects[i]
		var affordable: bool = (opt.gold_cost <= 0 or (run_state != null and run_state.gold >= opt.gold_cost))
		var is_h: bool = (i == _hovered_idx and affordable)
		var bg: Color = Color(1.0, 0.985, 0.920, 0.99) if is_h else (UiThemeV2.CREAM_CARD if affordable else Color(0.88, 0.82, 0.75, 0.88))
		var rim: Color = UiThemeV2.COL_CRIT_GOLD if is_h else (accent if affordable else UiThemeV2.COCOA_SOFT)
		UiThemeV2.draw_rounded_box(self, rr, bg, rim, 16.0, 3.0 if is_h else 2.2)

		var tag_r := Rect2(Vector2(rr.position.x + 16.0, rr.position.y + 16.0), Vector2(98.0, 26.0))
		var tag_bg: Color = accent if affordable else UiThemeV2.COCOA_SOFT
		UiThemeV2.draw_rounded_box(self, tag_r, tag_bg, UiThemeV2.COCOA_DARK, 9.0, 1.5)
		draw_string(f_bold, Vector2(tag_r.position.x, tag_r.position.y + 18.5), opt.tag if affordable else "金币不足", HORIZONTAL_ALIGNMENT_CENTER, tag_r.size.x, 12, UiThemeV2.CREAM_BG)

		draw_string(f_bold, Vector2(tag_r.end.x + 12.0, rr.position.y + 36.0), opt.title, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 216.0, 19, UiThemeV2.COCOA_DARK if affordable else UiThemeV2.COCOA_SOFT)
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(rr.position.x + 16.0, rr.position.y + 68.0), opt.desc, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 116.0, 14, 3, UiThemeV2.COCOA_MID if affordable else UiThemeV2.COCOA_SOFT)

		var cta := Rect2(Vector2(rr.end.x - 86.0, rr.get_center().y - 22.0), Vector2(72.0, 44.0))
		UiThemeV2.draw_rounded_box(self, cta, UiThemeV2.COL_SUCCESS if is_h else (UiThemeV2.COL_BAKERY if affordable else Color(0.78, 0.72, 0.65, 0.9)), UiThemeV2.COCOA_DARK, 12.0, 2.0)
		draw_string(f_bold, Vector2(cta.position.x, cta.position.y + 28.0), "选择" if affordable else "不足", HORIZONTAL_ALIGNMENT_CENTER, cta.size.x, 15, UiThemeV2.CREAM_BG)

	if _deny_timer > 0.0 and not _deny_toast.is_empty():
		var toast_a: float = clampf(_deny_timer * 2.0, 0.0, 1.0)
		var toast_r := Rect2(Vector2(x0 + 20.0, _card_rect.end.y - 34.0), Vector2(cw - 40.0, 26.0))
		UiThemeV2.draw_rounded_box(self, toast_r, Color(0.86, 0.24, 0.22, 0.94 * toast_a), Color(1.0, 0.92, 0.80, 0.9 * toast_a), 10.0, 1.5)
		draw_string(f_bold, Vector2(toast_r.position.x + 8.0, toast_r.position.y + 18.0), _deny_toast, HORIZONTAL_ALIGNMENT_CENTER, toast_r.size.x - 16.0, 12, Color(1.0, 0.98, 0.93, toast_a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
