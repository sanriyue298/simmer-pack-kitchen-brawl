class_name TalentTreeViewV2
extends Control

signal back_requested()
signal talent_upgraded(talent_id: String, new_level: int)

var profile: MetaProfile = null
var audio: AudioManagerV2 = null

var _bg_tex: Texture2D = null
var _card_rects: Dictionary = {} # talent_id -> Rect2
var _upgrade_rects: Dictionary = {} # talent_id -> Rect2
var _hovered_upgrade: String = ""
var _flash_timers: Dictionary = {} # talent_id -> float
var _toast_msg: String = ""
var _toast_timer: float = 0.0

var _btn_back: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()
	_bg_tex = UiThemeV2.load_texture_cached("res://assets/sprites/bg_kitchen.png")

	_btn_back = Button.new()
	_btn_back.text = "< 返回大厅"
	_btn_back.focus_mode = Control.FOCUS_NONE
	_btn_back.add_theme_font_size_override("font_size", 16)
	_btn_back.pressed.connect(_on_back_pressed)
	add_child(_btn_back)
	UiThemeV2.style_action_button(_btn_back, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)

	_layout_ui()


func bind(p_profile: MetaProfile, p_audio: AudioManagerV2) -> void:
	profile = p_profile
	audio = p_audio
	refresh_view()


func refresh_view() -> void:
	_layout_ui()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_ui()


func _layout_ui() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var pad_x: float = 24.0
	var inner_w: float = w - pad_x * 2.0

	if _btn_back != null:
		_btn_back.position = Vector2(20.0, 18.0)
		_btn_back.size = Vector2(124.0, 42.0)

	_card_rects.clear()
	_upgrade_rects.clear()
	var top_y: float = 196.0
	var bottom_pad: float = 76.0
	var defs: Array[Dictionary] = MetaProfile.get_talent_defs()
	var n: int = maxi(1, defs.size())
	var avail_h: float = maxf(480.0, h - top_y - bottom_pad)
	var gap: float = clampf(floorf((avail_h - 840.0) * 0.08) + 16.0, 14.0, 26.0)
	var card_h: float = floorf((avail_h - gap * float(n - 1)) / float(n))
	card_h = clampf(card_h, 196.0, 268.0)
	var used_h: float = card_h * float(n) + gap * float(n - 1)
	var start_y: float = top_y + maxf(0.0, floorf((avail_h - used_h) * 0.45))

	for i: int in range(defs.size()):
		var tid: String = str(defs[i].get("id", ""))
		var cr := Rect2(Vector2(pad_x, start_y + float(i) * (card_h + gap)), Vector2(inner_w, card_h))
		_card_rects[tid] = cr
		var btn_w: float = 128.0
		var btn_h: float = 64.0
		_upgrade_rects[tid] = Rect2(Vector2(cr.end.x - btn_w - 18.0, cr.get_center().y - btn_h * 0.5), Vector2(btn_w, btn_h))


func _on_back_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	back_requested.emit()


func _gui_input(event: InputEvent) -> void:
	if not visible or profile == null:
		return
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var nh: String = ""
		for tid_v: Variant in _upgrade_rects.keys():
			var tid: String = str(tid_v)
			if (_upgrade_rects[tid] as Rect2).has_point(mm.position):
				nh = tid
				break
		if nh != _hovered_upgrade:
			_hovered_upgrade = nh
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			for tid_v: Variant in _upgrade_rects.keys():
				var tid: String = str(tid_v)
				if (_upgrade_rects[tid] as Rect2).has_point(mb.position):
					_try_upgrade(tid)
					accept_event()
					return


func _try_upgrade(talent_id: String) -> void:
	if profile == null:
		return
	var lv_before: int = profile.get_talent_level(talent_id)
	var def: Dictionary = MetaProfile.get_talent_def(talent_id)
	var tname: String = str(def.get("name", talent_id))
	if lv_before >= MetaProfile.MAX_TALENT_LEVEL:
		_show_toast("【%s】已达最高 5 级！" % tname)
		if audio != null:
			audio.play_ui_click()
		return
	var cost: int = profile.get_talent_upgrade_cost(talent_id)
	if profile.chef_stars < cost:
		_show_toast("厨神星不足（升级需要 %d 颗，当前 %d 颗，去营业赚取更多吧！）" % [cost, profile.chef_stars])
		if audio != null:
			audio.play_error()
		return

	if profile.upgrade_talent(talent_id, true):
		var new_lv: int = profile.get_talent_level(talent_id)
		_flash_timers[talent_id] = 0.65
		_show_toast("升级成功！【%s】已升至 Lv.%d（新开局立即生效）" % [tname, new_lv])
		if audio != null:
			if new_lv >= MetaProfile.MAX_TALENT_LEVEL:
				audio.play_fusion_legend()
			else:
				audio.play_fusion_link()
		talent_upgraded.emit(talent_id, new_lv)
		queue_redraw()


func _show_toast(msg: String) -> void:
	_toast_msg = msg
	_toast_timer = 3.2
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	var dirty: bool = false
	for tid_v: Variant in _flash_timers.keys():
		var tid: String = str(tid_v)
		var rem: float = float(_flash_timers[tid]) - delta
		if rem <= 0.0:
			_flash_timers.erase(tid)
		else:
			_flash_timers[tid] = rem
		dirty = true
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_msg = ""
		dirty = true
	if dirty:
		queue_redraw()


func _accent_color(key: String) -> Color:
	match key:
		"fortune":
			return UiThemeV2.COL_FORTUNE
		"bakery":
			return UiThemeV2.COL_BAKERY
		"spice":
			return UiThemeV2.COL_SPICE
		"dessert":
			return UiThemeV2.COL_DESSERT
		_:
			return UiThemeV2.RARITY_LEGEND_BORDER


func _accent_status_icon(key: String) -> String:
	match key:
		"fortune":
			return "gold"
		"bakery":
			return "heat"
		"spice":
			return "luck"
		"dessert":
			return "sweet"
		_:
			return "gold"


func _draw() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()

	var full := Rect2(Vector2.ZERO, Vector2(w, h))
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, full, false)
		draw_rect(full, Color(1.0, 0.962, 0.905, 0.76), true)
	else:
		draw_rect(full, UiThemeV2.CREAM_BG, true)

	# Top Header Bar
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, 76.0)), Color(0.996, 0.953, 0.882, 0.96), true)
	draw_line(Vector2(0.0, 76.0), Vector2(w, 76.0), UiThemeV2.COCOA_DARK, 2.5)
	UiThemeV2.draw_outlined_text(self, f_bold, Vector2(0.0, 49.0), "厨房永久天赋树", HORIZONTAL_ALIGNMENT_CENTER, w, 26, UiThemeV2.COCOA_DARK, UiThemeV2.CREAM_BG, 4)

	# Chef Stars Wallet Pill
	var stars: int = profile.chef_stars if profile != null else 0
	var star_r := Rect2(Vector2(w - 178.0, 18.0), Vector2(158.0, 40.0))
	UiThemeV2.draw_rounded_box(self, star_r, Color(1.0, 0.955, 0.80, 0.98), UiThemeV2.RARITY_LEGEND_BORDER, 16.0, 2.5)
	UiThemeV2.draw_star(self, Vector2(star_r.position.x + 22.0, star_r.get_center().y), 11.0, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 1.5)
	draw_string(f_bold, Vector2(star_r.position.x + 38.0, star_r.position.y + 27.0), "厨神星 %d" % stars, HORIZONTAL_ALIGNMENT_LEFT, 114.0, 18, UiThemeV2.COCOA_DARK)

	# Summary Banner
	var sum_r := Rect2(Vector2(24.0, 92.0), Vector2(w - 48.0, 88.0))
	UiThemeV2.draw_rounded_box(self, sum_r, UiThemeV2.CREAM_CARD, UiThemeV2.COCOA_DARK, 18.0, 2.5)
	var cur_lv: int = profile.get_total_talent_levels() if profile != null else 0
	var max_lv: int = profile.get_max_total_talent_levels() if profile != null else 20
	draw_string(f_bold, Vector2(sum_r.position.x + 18.0, sum_r.position.y + 32.0), "厨房星级总进度：%d / %d 级（累计获得 %d 颗厨神星）" % [cur_lv, max_lv, profile.total_stars_earned if profile != null else 0], HORIZONTAL_ALIGNMENT_LEFT, sum_r.size.x - 36.0, 17, UiThemeV2.COCOA_DARK)
	var b_line: String = profile.get_active_bonus_summary() if profile != null else "尚未点亮天赋"
	draw_string(f_reg, Vector2(sum_r.position.x + 18.0, sum_r.position.y + 62.0), b_line, HORIZONTAL_ALIGNMENT_LEFT, sum_r.size.x - 36.0, 15, UiThemeV2.COL_BAKERY.darkened(0.12))

	# 4 Talent Cards
	for def: Dictionary in MetaProfile.get_talent_defs():
		var tid: String = str(def.get("id", ""))
		if not _card_rects.has(tid):
			continue
		_draw_talent_card(def, _card_rects[tid] as Rect2, _upgrade_rects[tid] as Rect2, f_bold, f_reg)

	# Footer / Toast Banner
	var foot_r := Rect2(Vector2(24.0, h - 58.0), Vector2(w - 48.0, 42.0))
	var has_toast: bool = not _toast_msg.is_empty()
	UiThemeV2.draw_rounded_box(
		self, foot_r,
		Color(1.0, 0.94, 0.78, 0.98) if has_toast else Color(0.996, 0.955, 0.888, 0.90),
		UiThemeV2.RARITY_LEGEND_BORDER if has_toast else UiThemeV2.WOOD_MID,
		14.0, 2.0
	)
	var f_txt: String = _toast_msg if has_toast else "提示：通关或结束营业会自动结算厨神星，天赋永久强化所有新开局！"
	draw_string(f_bold if has_toast else f_reg, Vector2(foot_r.position.x + 12.0, foot_r.position.y + 27.0), f_txt, HORIZONTAL_ALIGNMENT_CENTER, foot_r.size.x - 24.0, 14, UiThemeV2.COCOA_DARK)


func _draw_talent_card(def: Dictionary, rect: Rect2, btn_rect: Rect2, f_bold: Font, f_reg: Font) -> void:
	var tid: String = str(def.get("id", ""))
	var tname: String = str(def.get("name", ""))
	var tsub: String = str(def.get("subtitle", ""))
	var tdesc: String = str(def.get("desc", ""))
	var acc_key: String = str(def.get("accent", "fortune"))
	var accent: Color = _accent_color(acc_key)

	var lv: int = profile.get_talent_level(tid) if profile != null else 0
	var max_lv: int = int(def.get("max_level", MetaProfile.MAX_TALENT_LEVEL))
	var is_max: bool = (lv >= max_lv)
	var cost: int = profile.get_talent_upgrade_cost(tid) if profile != null else -1
	var can_up: bool = (profile != null and profile.can_upgrade_talent(tid))
	var flash: float = float(_flash_timers.get(tid, 0.0))

	UiThemeV2.draw_rounded_box(self, Rect2(rect.position + Vector2(0.0, 4.0), rect.size), UiThemeV2.SHADOW_SOFT, Color(0, 0, 0, 0), 20.0, 0.0)
	var bg: Color = Color(1.0, 0.975, 0.875, 0.98) if is_max else UiThemeV2.CREAM_CARD
	var border: Color = UiThemeV2.COL_CRIT_GOLD if flash > 0.0 else (UiThemeV2.RARITY_LEGEND_BORDER if is_max else UiThemeV2.COCOA_DARK)
	UiThemeV2.draw_rounded_box(self, rect, bg, border, 20.0, 3.5 if (flash > 0.0 or is_max) else 2.5)

	if flash > 0.0:
		UiThemeV2.draw_rounded_box(self, rect.grow(3.0), Color(1.0, 0.88, 0.30, flash * 0.35), UiThemeV2.COL_CRIT_GOLD, 22.0, 2.5)

	# Left Emblem Medallion
	var mc := Vector2(rect.position.x + 60.0, rect.position.y + 80.0)
	draw_circle(mc, 38.0, UiThemeV2.COCOA_DARK)
	draw_circle(mc, 34.0, accent.lightened(0.42))
	UiThemeV2.draw_status_icon(self, _accent_status_icon(acc_key), mc, 18.0)

	var lv_pill := Rect2(Vector2(rect.position.x + 20.0, rect.end.y - 54.0), Vector2(80.0, 30.0))
	UiThemeV2.draw_rounded_box(self, lv_pill, accent if lv > 0 else UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK, 12.0, 1.8)
	draw_string(f_bold, Vector2(lv_pill.position.x, lv_pill.position.y + 21.0), "Lv.%d / %d" % [lv, max_lv], HORIZONTAL_ALIGNMENT_CENTER, lv_pill.size.x, 14, UiThemeV2.CREAM_BG if lv > 0 else UiThemeV2.COCOA_DARK)

	# Center info column
	var cx: float = rect.position.x + 116.0
	var cw: float = btn_rect.position.x - cx - 16.0

	draw_string(f_bold, Vector2(cx, rect.position.y + 38.0), "%s · %s" % [tname, tsub], HORIZONTAL_ALIGNMENT_LEFT, cw, 20, UiThemeV2.COCOA_DARK)

	# 5-Star visual level bar
	var pip_y: float = rect.position.y + 62.0
	var pip_step: float = 34.0
	draw_line(Vector2(cx + 12.0, pip_y), Vector2(cx + 12.0 + float(max_lv - 1) * pip_step, pip_y), UiThemeV2.WOOD_LIGHT, 4.0)
	if lv > 1:
		draw_line(Vector2(cx + 12.0, pip_y), Vector2(cx + 12.0 + float(lv - 1) * pip_step, pip_y), accent, 4.5)
	for k: int in range(max_lv):
		var sc := Vector2(cx + 12.0 + float(k) * pip_step, pip_y)
		var lit: bool = (k < lv)
		UiThemeV2.draw_star(self, sc, 11.0 if lit else 9.0, UiThemeV2.COL_CRIT_GOLD if lit else UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, lit, 1.8)

	# Current & Next effect pill
	var eff_box := Rect2(Vector2(cx, rect.position.y + 84.0), Vector2(cw, 58.0))
	UiThemeV2.draw_rounded_box(self, eff_box, UiThemeV2.CREAM_BG, UiThemeV2.WOOD_LIGHT, 12.0, 1.5)
	var cur_txt: String = "当前：" + (MetaProfile.format_talent_effect(tid, lv) if lv > 0 else "未激活")
	draw_string(f_bold, Vector2(eff_box.position.x + 10.0, eff_box.position.y + 23.0), cur_txt, HORIZONTAL_ALIGNMENT_LEFT, eff_box.size.x - 20.0, 14, UiThemeV2.COCOA_DARK)
	var next_txt: String = "已达最高级！" if is_max else ("下一级：" + MetaProfile.format_talent_effect(tid, lv + 1))
	draw_string(f_bold, Vector2(eff_box.position.x + 10.0, eff_box.position.y + 46.0), next_txt, HORIZONTAL_ALIGNMENT_LEFT, eff_box.size.x - 20.0, 13, UiThemeV2.COL_SUCCESS if not is_max else UiThemeV2.RARITY_LEGEND_BORDER.darkened(0.2))

	# Description (CJK-safe wrapping)
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(cx, rect.end.y - 36.0), tdesc, HORIZONTAL_ALIGNMENT_LEFT, cw, 12, 2, UiThemeV2.COCOA_MID)

	# Right Upgrade CTA Button
	var is_hov: bool = (_hovered_upgrade == tid)
	if is_max:
		UiThemeV2.draw_rounded_box(self, btn_rect, UiThemeV2.RARITY_LEGEND_BG, UiThemeV2.RARITY_LEGEND_BORDER, 16.0, 2.5)
		draw_string(f_bold, Vector2(btn_rect.position.x, btn_rect.position.y + 39.0), "已满级", HORIZONTAL_ALIGNMENT_CENTER, btn_rect.size.x, 19, UiThemeV2.COCOA_DARK)
	else:
		var b_bg: Color = (UiThemeV2.COL_SUCCESS.lightened(0.08) if is_hov else UiThemeV2.COL_SUCCESS) if can_up else Color(0.87, 0.81, 0.74, 0.95)
		var b_tc: Color = UiThemeV2.CREAM_BG if can_up else UiThemeV2.COCOA_SOFT
		UiThemeV2.draw_rounded_box(self, btn_rect, b_bg, UiThemeV2.COCOA_DARK if can_up else UiThemeV2.COCOA_SOFT, 16.0, 2.5)
		draw_string(f_bold, Vector2(btn_rect.position.x, btn_rect.position.y + 27.0), "升级" if can_up else "星不足", HORIZONTAL_ALIGNMENT_CENTER, btn_rect.size.x, 18, b_tc)
		UiThemeV2.draw_star(self, Vector2(btn_rect.position.x + 42.0, btn_rect.position.y + 47.0), 8.5, UiThemeV2.COL_CRIT_GOLD if can_up else UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK, true, 1.3)
		draw_string(f_bold, Vector2(btn_rect.position.x + 56.0, btn_rect.position.y + 53.0), "%d" % cost, HORIZONTAL_ALIGNMENT_LEFT, 54.0, 17, b_tc)
