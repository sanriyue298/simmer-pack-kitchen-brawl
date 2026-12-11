class_name ChefSelectViewV2
extends Control

signal back_requested()
signal chef_selected(chef_id: String)
signal start_with_chef_requested(chef_id: String)

var catalog: ItemCatalog = null
var profile: MetaProfile = null
var audio: AudioManagerV2 = null

var _selected_chef_id: String = "bobo"
var _hovered_chef_id: String = ""
var _dock_rects: Dictionary = {} # chef_id -> Rect2
var _preview_grids: Dictionary = {} # chef_id -> BagGrid
var _bg_tex: Texture2D = null
var _anim_time: float = 0.0
var _idle_accum: float = 0.0

var _showcase_rect: Rect2 = Rect2()
var _dock_bar_rect: Rect2 = Rect2()

var _btn_back: Button = null
var _btn_confirm: Button = null
var _btn_start: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()
	_bg_tex = UiThemeV2.load_texture_cached("res://assets/sprites/bg_kitchen.png")
	_build_buttons()
	_layout_ui()


func bind(p_catalog: ItemCatalog, p_profile: MetaProfile, p_audio: AudioManagerV2) -> void:
	catalog = p_catalog
	profile = p_profile
	audio = p_audio
	if profile != null:
		_selected_chef_id = profile.selected_chef_id
	_rebuild_preview_grids()
	refresh_view()


func refresh_view() -> void:
	if profile != null:
		_selected_chef_id = profile.selected_chef_id
	_layout_ui()
	_refresh_buttons()
	queue_redraw()


func _rebuild_preview_grids() -> void:
	_preview_grids.clear()
	if catalog == null:
		return
	for cid: String in catalog.get_all_chef_ids():
		var chef: V2Types.ChefDef = catalog.get_chef(cid)
		var g := BagGrid.new(catalog)
		g.reset_initial_board(chef.starter_cell_kind)
		var start_positions: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 2)]
		var uid: int = 1
		for i: int in range(mini(chef.starter_dishes.size(), start_positions.size())):
			var inst := V2Types.DishInstance.new()
			inst.uid = uid
			uid += 1
			inst.dish_id = chef.starter_dishes[i]
			inst.star = 1
			inst.rotation = 0
			if not g.place_item(inst, start_positions[i], 0):
				g.try_place_auto(inst)
		_preview_grids[cid] = g


func _build_buttons() -> void:
	_btn_back = Button.new()
	_btn_back.text = "< 返回大厅"
	_btn_back.focus_mode = Control.FOCUS_NONE
	_btn_back.add_theme_font_size_override("font_size", 16)
	_btn_back.pressed.connect(_on_back_pressed)
	add_child(_btn_back)

	_btn_confirm = Button.new()
	_btn_confirm.text = "保存选择"
	_btn_confirm.focus_mode = Control.FOCUS_NONE
	_btn_confirm.add_theme_font_size_override("font_size", 18)
	_btn_confirm.pressed.connect(_on_confirm_pressed)
	add_child(_btn_confirm)

	_btn_start = Button.new()
	_btn_start.text = "以此主厨开始营业！"
	_btn_start.focus_mode = Control.FOCUS_NONE
	_btn_start.add_theme_font_size_override("font_size", 19)
	_btn_start.pressed.connect(_on_start_pressed)
	add_child(_btn_start)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_ui()


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += delta
	_idle_accum += delta
	if _idle_accum >= 0.065:
		_idle_accum = 0.0
		queue_redraw()


func _layout_ui() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var pad_x: float = 22.0
	var inner_w: float = w - pad_x * 2.0

	if _btn_back != null:
		_btn_back.position = Vector2(18.0, 18.0)
		_btn_back.size = Vector2(120.0, 42.0)

	var btn_h: float = 58.0
	var btn_y: float = h - btn_h - 22.0
	if _btn_confirm != null:
		_btn_confirm.position = Vector2(pad_x, btn_y)
		_btn_confirm.size = Vector2(186.0, btn_h)
	if _btn_start != null:
		_btn_start.position = Vector2(pad_x + 198.0, btn_y)
		_btn_start.size = Vector2(inner_w - 198.0, btn_h)

	# Bottom 4-Chef Portrait Dock above action bar
	var dock_h: float = 154.0
	var dock_y: float = btn_y - dock_h - 14.0
	_dock_bar_rect = Rect2(Vector2(pad_x, dock_y), Vector2(inner_w, dock_h))

	_dock_rects.clear()
	var chef_ids: Array[String] = catalog.get_all_chef_ids() if catalog != null else ["bobo", "lulu", "afu", "ajiao"]
	var cnt: int = maxi(1, chef_ids.size())
	var d_pad: float = 12.0
	var d_gap: float = 10.0
	var slot_w: float = floorf((inner_w - d_pad * 2.0 - d_gap * float(cnt - 1)) / float(cnt))
	var slot_h: float = dock_h - 22.0
	for i: int in range(chef_ids.size()):
		var sx: float = _dock_bar_rect.position.x + d_pad + float(i) * (slot_w + d_gap)
		_dock_rects[chef_ids[i]] = Rect2(Vector2(sx, dock_y + 11.0), Vector2(slot_w, slot_h))

	# Generous Center Hero Showcase Stage (zero text truncation across 16:9 and 20:9!)
	var show_top: float = 92.0
	var show_h: float = maxf(440.0, dock_y - show_top - 16.0)
	_showcase_rect = Rect2(Vector2(pad_x, show_top), Vector2(inner_w, show_h))


func _refresh_buttons() -> void:
	if _btn_back != null:
		UiThemeV2.style_action_button(_btn_back, Color(0.996, 0.958, 0.892, 0.96), UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
	if _btn_confirm != null:
		UiThemeV2.style_action_button(_btn_confirm, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
	if _btn_start != null:
		var cname: String = catalog.get_chef(_selected_chef_id).display_name if catalog != null else "波波"
		_btn_start.text = "以主厨【%s】开始营业！" % cname
		var acc: Color = UiThemeV2.get_chef_color(_selected_chef_id)
		UiThemeV2.style_action_button(_btn_start, acc, acc.lightened(0.08), UiThemeV2.CREAM_BG)


func _on_back_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	back_requested.emit()


func _on_confirm_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	chef_selected.emit(_selected_chef_id)
	back_requested.emit()


func _on_start_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	chef_selected.emit(_selected_chef_id)
	start_with_chef_requested.emit(_selected_chef_id)


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var nh: String = ""
		for k_v: Variant in _dock_rects.keys():
			var k: String = str(k_v)
			if (_dock_rects[k] as Rect2).has_point(mm.position):
				nh = k
				break
		if nh != _hovered_chef_id:
			_hovered_chef_id = nh
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			for k_v: Variant in _dock_rects.keys():
				var k: String = str(k_v)
				if (_dock_rects[k] as Rect2).has_point(mb.position):
					if _selected_chef_id != k:
						_selected_chef_id = k
						if audio != null:
							audio.play_ui_click()
						chef_selected.emit(_selected_chef_id)
						_refresh_buttons()
						queue_redraw()
					accept_event()
					return


func _draw() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	var f_disp: Font = UiThemeV2.get_font_display()
	var accent: Color = UiThemeV2.get_chef_color(_selected_chef_id)

	# 1. Warm Bistro Backdrop tinted subtly by selected chef's aura
	var full := Rect2(Vector2.ZERO, Vector2(w, h))
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, full, false)
		draw_rect(full, Color(0.985, 0.945, 0.885, 0.72), true)
	else:
		draw_rect(full, UiThemeV2.CREAM_BG, true)
	UiThemeV2.draw_tiled_texture(self, full, UiThemeV2.TEX_GINGHAM_PATH, Color(1.0, 1.0, 1.0, 0.22))
	draw_circle(Vector2(w * 0.5, 220.0), w * 0.48, Color(accent.r, accent.g, accent.b, 0.11))
	UiThemeV2.draw_vignette_overlay(self, full, 0.30)

	# 2. Roasted-Walnut Wooden Top Header Beam (breaks monotony of white boxes!)
	var hdr := Rect2(Vector2(0.0, 0.0), Vector2(w, 78.0))
	draw_rect(hdr, Color(0.325, 0.200, 0.130, 0.98), true)
	UiThemeV2.draw_tiled_texture(self, hdr, UiThemeV2.TEX_WOOD_PATH, Color(0.65, 0.45, 0.30, 0.35))
	draw_line(Vector2(0.0, 76.0), Vector2(w, 76.0), UiThemeV2.RARITY_LEGEND_BORDER, 3.0)
	draw_line(Vector2(0.0, 78.5), Vector2(w, 78.5), UiThemeV2.COCOA_DARK, 2.0)
	UiThemeV2.draw_outlined_text(self, f_disp, Vector2(0.0, 50.0), "选择出战主厨", HORIZONTAL_ALIGNMENT_CENTER, w, 28, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 5)

	var bonus_g: int = int(profile.get_active_bonuses().get("bonus_gold", 0)) if profile != null else 0
	var tip_r := Rect2(Vector2(w - 166.0, 21.0), Vector2(148.0, 36.0))
	UiThemeV2.draw_rounded_box(self, tip_r, Color(0.98, 0.89, 0.66, 0.96), UiThemeV2.RARITY_LEGEND_BORDER, 14.0, 2.0)
	draw_string(f_bold, Vector2(tip_r.position.x + 4.0, tip_r.position.y + 24.0), "天赋金币 +%d" % bonus_g if bonus_g > 0 else "4 位风味主厨", HORIZONTAL_ALIGNMENT_CENTER, tip_r.size.x - 8.0, 14, UiThemeV2.COCOA_DARK)

	if catalog == null:
		return

	var chef: V2Types.ChefDef = catalog.get_chef(_selected_chef_id)
	if chef != null:
		_draw_hero_showcase(chef, f_disp, f_bold, f_reg)
	_draw_chef_dock(f_bold, f_reg)


func _draw_hero_showcase(chef: V2Types.ChefDef, f_disp: Font, f_bold: Font, f_reg: Font) -> void:
	var r: Rect2 = _showcase_rect
	var cid: String = chef.id
	var accent: Color = UiThemeV2.get_chef_color(cid)
	var pad: float = 20.0
	var inner_w: float = r.size.x - pad * 2.0

	# Outer handcrafted parchment board with deep drop shadow & warm brass inner frame
	UiThemeV2.draw_rounded_box(self, Rect2(r.position + Vector2(0.0, 6.0), r.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 26.0, 0.0)
	UiThemeV2.draw_rounded_box(self, r, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 26.0, 3.2)

	# Top Hero Band tinted in chef's signature color
	var hero_h: float = clampf(r.size.y * 0.30, 178.0, 216.0)
	var hero_r := Rect2(r.position + Vector2(6.0, 6.0), Vector2(r.size.x - 12.0, hero_h))
	var tint_bg := Color(
		lerpf(0.996, accent.r, 0.16),
		lerpf(0.964, accent.g, 0.16),
		lerpf(0.905, accent.b, 0.16),
		1.0
	)
	UiThemeV2.draw_rounded_box(self, hero_r, tint_bg, Color(accent.r, accent.g, accent.b, 0.55), 20.0, 1.8)

	# Large breathing hand-painted Chef Portrait Medallion on left
	var port_r: float = clampf(hero_h * 0.38, 62.0, 74.0)
	var port_c := Vector2(hero_r.position.x + port_r + 22.0, hero_r.get_center().y)
	var breath: float = sin(_anim_time * 2.6)
	draw_circle(port_c, port_r + 7.0, Color(accent.r, accent.g, accent.b, 0.22 + 0.08 * breath))
	draw_circle(port_c, port_r + 3.0, UiThemeV2.COCOA_DARK)
	draw_circle(port_c, port_r, Color(1.0, 0.985, 0.945, 1.0))
	var p_tex: Texture2D = UiThemeV2.load_chef_portrait(cid)
	if p_tex != null:
		var sz_w: float = port_r * 1.96 * (1.0 - breath * 0.018)
		var sz_h: float = port_r * 1.96 * (1.0 + breath * 0.022)
		draw_texture_rect(p_tex, Rect2(port_c + Vector2(-sz_w * 0.5, -sz_h * 0.52 - breath * 2.0), Vector2(sz_w, sz_h)), false, Color.WHITE)
	draw_arc(port_c, port_r + 1.5, 0.0, TAU, 36, accent, 4.0, true)
	draw_arc(port_c, port_r + 3.5, 0.0, TAU, 36, UiThemeV2.COCOA_DARK, 2.2, true)

	# Archetype status emblem tucked on portrait lower-right
	var skey: String = "heat" if cid == "bobo" else ("sweet" if cid == "lulu" else ("gold" if cid == "afu" else "spice"))
	var em_c: Vector2 = port_c + Vector2(port_r * 0.72, port_r * 0.72)
	draw_circle(em_c, 16.0, UiThemeV2.CREAM_BG)
	draw_arc(em_c, 16.0, 0.0, TAU, 20, UiThemeV2.COCOA_DARK, 2.4, true)
	UiThemeV2.draw_status_icon(self, skey, em_c, 9.5)

	# Chef Name, Title & Stat Pills on right of portrait
	var ix: float = port_c.x + port_r + 24.0
	var iw: float = hero_r.end.x - ix - 16.0
	var iy: float = hero_r.position.y + 30.0
	UiThemeV2.draw_outlined_text(self, f_disp, Vector2(ix, iy + 26.0), chef.display_name, HORIZONTAL_ALIGNMENT_LEFT, iw, 34, accent.darkened(0.08), UiThemeV2.CREAM_BG, 5)
	draw_string(f_bold, Vector2(ix + 94.0, iy + 22.0), chef.title, HORIZONTAL_ALIGNMENT_LEFT, iw - 94.0, 19, UiThemeV2.COCOA_DARK)

	# 3 clean pills: Archetype / Starting Gold / Best Record
	var pill_y: float = iy + 44.0
	var arch_r := Rect2(Vector2(ix, pill_y), Vector2(102.0, 28.0))
	UiThemeV2.draw_rounded_box(self, arch_r, accent, UiThemeV2.COCOA_DARK, 12.0, 1.8)
	draw_string(f_bold, Vector2(arch_r.position.x, arch_r.position.y + 20.0), V2Types.archetype_label(chef.archetype_focus) + "流派", HORIZONTAL_ALIGNMENT_CENTER, arch_r.size.x, 13, UiThemeV2.CREAM_BG)

	var bonus_g: int = int(profile.get_active_bonuses().get("bonus_gold", 0)) if profile != null else 0
	var start_gold: int = RunStateV2.INITIAL_GOLD + chef.bonus_gold + bonus_g
	var gold_r := Rect2(Vector2(arch_r.end.x + 8.0, pill_y), Vector2(114.0, 28.0))
	UiThemeV2.draw_rounded_box(self, gold_r, Color(1.0, 0.955, 0.78, 1.0), UiThemeV2.COL_FORTUNE, 12.0, 1.8)
	draw_string(f_bold, Vector2(gold_r.position.x, gold_r.position.y + 20.0), "初始 %d 金币" % start_gold, HORIZONTAL_ALIGNMENT_CENTER, gold_r.size.x, 13, UiThemeV2.COCOA_DARK)

	var clears: int = profile.get_chef_clears(cid) if profile != null else 0
	var max_asc: int = profile.get_chef_max_ascension(cid) if profile != null else -1
	var clr_lbl: String = "最高%d★ (%d胜)" % [max_asc, clears] if max_asc >= 0 else "通关 %d 次" % clears
	var clr_r := Rect2(Vector2(gold_r.end.x + 8.0, pill_y), Vector2(124.0, 28.0))
	UiThemeV2.draw_rounded_box(self, clr_r, UiThemeV2.CREAM_WARM, UiThemeV2.WOOD_DARK, 12.0, 1.6)
	draw_string(f_bold, Vector2(clr_r.position.x, clr_r.position.y + 20.0), clr_lbl, HORIZONTAL_ALIGNMENT_CENTER, clr_r.size.x, 13, UiThemeV2.COCOA_DARK)

	# Signature Special Cell Tagline
	var cell_tag := Rect2(Vector2(ix, pill_y + 38.0), Vector2(minf(iw, 286.0), 30.0))
	UiThemeV2.draw_rounded_box(self, cell_tag, UiThemeV2.get_cell_fill(chef.starter_cell_kind), accent, 10.0, 1.6)
	draw_string(f_bold, Vector2(cell_tag.position.x + 10.0, cell_tag.position.y + 21.0), "专属格：开局自带 2 格【%s】" % V2Types.cell_kind_label(chef.starter_cell_kind), HORIZONTAL_ALIGNMENT_LEFT, cell_tag.size.x - 16.0, 13, UiThemeV2.COCOA_DARK)

	# Middle Section: Full Unclipped Passive & Active Ultimate Cards
	var cur_y: float = hero_r.end.y + 14.0
	var passive_h: float = 82.0
	var pass_r := Rect2(Vector2(r.position.x + pad, cur_y), Vector2(inner_w, passive_h))
	UiThemeV2.draw_rounded_box(self, pass_r, Color(0.996, 0.972, 0.928, 0.98), UiThemeV2.WOOD_MID, 14.0, 1.8)
	UiThemeV2.draw_rounded_box(self, Rect2(pass_r.position + Vector2(8.0, 10.0), Vector2(6.0, passive_h - 20.0)), accent, Color(0, 0, 0, 0), 3.0, 0.0)
	draw_string(f_bold, Vector2(pass_r.position.x + 22.0, pass_r.position.y + 23.0), "主厨流派天赋", HORIZONTAL_ALIGNMENT_LEFT, inner_w - 32.0, 14, accent.darkened(0.14))
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(pass_r.position.x + 22.0, pass_r.position.y + 44.0), UiThemeV2.strip_emojis(chef.passive_desc), HORIZONTAL_ALIGNMENT_LEFT, inner_w - 36.0, 14, 3, UiThemeV2.COCOA_DARK)

	cur_y = pass_r.end.y + 10.0
	var ult_h: float = 86.0
	var ult_r := Rect2(Vector2(r.position.x + pad, cur_y), Vector2(inner_w, ult_h))
	UiThemeV2.draw_rounded_box(self, ult_r, Color(1.0, 0.962, 0.855, 0.98), UiThemeV2.RARITY_LEGEND_BORDER, 14.0, 2.0)
	UiThemeV2.draw_star(self, Vector2(ult_r.position.x + 22.0, ult_r.position.y + 19.0), 8.0, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 1.4)
	draw_string(f_bold, Vector2(ult_r.position.x + 36.0, ult_r.position.y + 24.0), "主动必杀技 · %s" % chef.ult_name, HORIZONTAL_ALIGNMENT_LEFT, inner_w - 48.0, 15, Color(0.56, 0.28, 0.04, 1.0))
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(ult_r.position.x + 20.0, ult_r.position.y + 46.0), UiThemeV2.strip_emojis(chef.ult_desc), HORIZONTAL_ALIGNMENT_LEFT, inner_w - 36.0, 14, 3, UiThemeV2.COCOA_DARK)

	# Bottom Section: Left = Starter Signature Dishes | Right = Authentic 6x5 Wooden Bento Tray
	cur_y = ult_r.end.y + 14.0
	var bot_h: float = maxf(168.0, r.end.y - cur_y - 16.0)
	var tray_w: float = 252.0
	var dish_col_w: float = inner_w - tray_w - 14.0

	# Left: 2 Starter Signature Dishes stacked cleanly
	draw_string(f_bold, Vector2(r.position.x + pad, cur_y + 16.0), "初始招牌料理", HORIZONTAL_ALIGNMENT_LEFT, dish_col_w, 15, UiThemeV2.COCOA_DARK)
	var dish_top: float = cur_y + 26.0
	var dish_gap: float = 10.0
	var dish_h: float = floorf((bot_h - 28.0 - dish_gap) * 0.5)
	for di: int in range(mini(2, chef.starter_dishes.size())):
		var did: String = chef.starter_dishes[di]
		var ddef: V2Types.DishDef = catalog.get_dish(did)
		if ddef == null:
			continue
		var dr := Rect2(Vector2(r.position.x + pad, dish_top + float(di) * (dish_h + dish_gap)), Vector2(dish_col_w, dish_h))
		UiThemeV2.draw_rounded_box(self, dr, UiThemeV2.CREAM_CARD, UiThemeV2.WOOD_MID, 14.0, 1.8)
		var ic_sz: float = clampf(dish_h - 14.0, 44.0, 58.0)
		var ic_box := Rect2(Vector2(dr.position.x + 10.0, dr.get_center().y - ic_sz * 0.5), Vector2(ic_sz, ic_sz))
		UiThemeV2.draw_rounded_box(self, ic_box, UiThemeV2.CREAM_BG, UiThemeV2.WOOD_LIGHT, 10.0, 1.4)
		var tex: Texture2D = UiThemeV2.load_texture_cached(ddef.sprite_path)
		if tex != null:
			draw_texture_rect(tex, ic_box.grow(-3.0), false)
		var tx: float = ic_box.end.x + 12.0
		var tw: float = dr.end.x - tx - 10.0
		var shape_txt: String = "1×1"
		if ddef.shape_kind == V2Types.ShapeKind.BAR_1X2:
			shape_txt = "1×2"
		elif ddef.shape_kind == V2Types.ShapeKind.L_3:
			shape_txt = "L形3格"
		draw_string(f_bold, Vector2(tx, dr.position.y + 24.0), "%s  (%s · %.1fs)" % [ddef.display_name, shape_txt, ddef.cooldown], HORIZONTAL_ALIGNMENT_LEFT, tw, 14, UiThemeV2.COCOA_DARK)
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(tx, dr.position.y + 43.0), UiThemeV2.strip_emojis(ddef.description), HORIZONTAL_ALIGNMENT_LEFT, tw, 12, 2, UiThemeV2.COCOA_MID)

	# Right: Handcrafted Wooden 6x5 Mini Bento Tray Preview
	var prev_box := Rect2(Vector2(r.end.x - pad - tray_w, cur_y), Vector2(tray_w, bot_h))
	UiThemeV2.draw_rounded_box(self, prev_box, UiThemeV2.WOOD_LIGHT, UiThemeV2.COCOA_DARK, 16.0, 2.4)
	UiThemeV2.draw_tiled_texture(self, prev_box.grow(-5.0), UiThemeV2.TEX_WOOD_PATH, Color(1.0, 1.0, 1.0, 0.48))
	draw_string(f_bold, Vector2(prev_box.position.x, prev_box.position.y + 22.0), "初始 6×5 便当盘", HORIZONTAL_ALIGNMENT_CENTER, prev_box.size.x, 14, UiThemeV2.COCOA_DARK)

	var max_cell_w: float = floorf((tray_w - 28.0) / float(V2Types.GRID_COLS))
	var max_cell_h: float = floorf((bot_h - 60.0) / float(V2Types.GRID_ROWS))
	var cell_sz: float = clampf(minf(max_cell_w, max_cell_h), 24.0, 34.0)
	var board_w: float = cell_sz * float(V2Types.GRID_COLS)
	var board_h: float = cell_sz * float(V2Types.GRID_ROWS)
	var bx: float = prev_box.position.x + floorf((prev_box.size.x - board_w) * 0.5)
	var by: float = prev_box.position.y + 30.0 + floorf(((bot_h - 56.0) - board_h) * 0.45)
	var g: BagGrid = _preview_grids.get(cid, null) as BagGrid

	for gy: int in range(V2Types.GRID_ROWS):
		for gx: int in range(V2Types.GRID_COLS):
			var pos := Vector2i(gx, gy)
			var ck: int = g.get_cell_kind(pos) if g != null else V2Types.CellKind.LOCKED
			var cr := Rect2(Vector2(bx + float(gx) * cell_sz, by + float(gy) * cell_sz), Vector2(cell_sz - 2.0, cell_sz - 2.0))
			var cfill: Color = UiThemeV2.get_cell_fill(ck)
			var cbor: Color = UiThemeV2.get_cell_accent(ck)
			var bw: float = 2.0 if (ck == chef.starter_cell_kind) else 1.0
			UiThemeV2.draw_rounded_box(self, cr, cfill, cbor, 5.0, bw)

	if g != null:
		for inst: V2Types.DishInstance in g.get_all_board_items():
			var ddef2: V2Types.DishDef = catalog.get_dish(inst.dish_id)
			if ddef2 == null:
				continue
			var occupied: Array[Vector2i] = g.get_item_cells(inst)
			if occupied.is_empty():
				continue
			var min_x: int = 99
			var min_y: int = 99
			var max_x: int = -1
			var max_y: int = -1
			for oc: Vector2i in occupied:
				min_x = mini(min_x, oc.x)
				min_y = mini(min_y, oc.y)
				max_x = maxi(max_x, oc.x)
				max_y = maxi(max_y, oc.y)
			var tile_r := Rect2(
				Vector2(bx + float(min_x) * cell_sz + 1.0, by + float(min_y) * cell_sz + 1.0),
				Vector2(float(max_x - min_x + 1) * cell_sz - 4.0, float(max_y - min_y + 1) * cell_sz - 4.0)
			)
			UiThemeV2.draw_rounded_box(self, tile_r, Color(1.0, 0.985, 0.93, 0.94), UiThemeV2.COCOA_DARK, 6.0, 1.5)
			var tex2: Texture2D = UiThemeV2.load_texture_cached(ddef2.sprite_path)
			if tex2 != null:
				var icon_sz2: float = minf(tile_r.size.x, tile_r.size.y) - 4.0
				draw_texture_rect(tex2, Rect2(tile_r.get_center() - Vector2(icon_sz2, icon_sz2) * 0.5, Vector2(icon_sz2, icon_sz2)), false)

	var leg_y: float = prev_box.end.y - 12.0
	draw_string(f_bold, Vector2(prev_box.position.x + 8.0, leg_y), "2格%s · 初始9格" % V2Types.cell_kind_label(chef.starter_cell_kind), HORIZONTAL_ALIGNMENT_CENTER, prev_box.size.x - 16.0, 12, UiThemeV2.COCOA_DARK)


func _draw_chef_dock(f_bold: Font, f_reg: Font) -> void:
	# Dark walnut wooden dock tray holding the 4 chef portraits
	UiThemeV2.draw_rounded_box(self, Rect2(_dock_bar_rect.position + Vector2(0.0, 4.0), _dock_bar_rect.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 22.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _dock_bar_rect, Color(0.36, 0.23, 0.15, 0.96), UiThemeV2.COCOA_DARK, 22.0, 2.8)
	UiThemeV2.draw_tiled_texture(self, _dock_bar_rect.grow(-6.0), UiThemeV2.TEX_WOOD_PATH, Color(0.75, 0.55, 0.38, 0.30))

	for cid: String in catalog.get_all_chef_ids():
		if not _dock_rects.has(cid):
			continue
		var sr: Rect2 = _dock_rects[cid] as Rect2
		var chef: V2Types.ChefDef = catalog.get_chef(cid)
		var acc: Color = UiThemeV2.get_chef_color(cid)
		var is_sel: bool = (cid == _selected_chef_id)
		var is_hov: bool = (cid == _hovered_chef_id)
		var lift: float = -6.0 if is_sel else (-2.0 if is_hov else 0.0)
		var card_r := Rect2(sr.position + Vector2(0.0, lift), sr.size)

		var bg_c: Color = Color(1.0, 0.985, 0.940, 1.0) if is_sel else (Color(0.99, 0.95, 0.88, 0.96) if is_hov else Color(0.955, 0.895, 0.805, 0.92))
		var rim_c: Color = UiThemeV2.COL_CRIT_GOLD if is_sel else (acc if is_hov else UiThemeV2.WOOD_DARK)
		UiThemeV2.draw_rounded_box(self, card_r, bg_c, rim_c, 16.0, 3.2 if is_sel else 1.8)

		# Top accent stripe
		var top_bar := Rect2(Vector2(card_r.position.x + 12.0, card_r.position.y + 4.0), Vector2(card_r.size.x - 24.0, 5.0))
		UiThemeV2.draw_rounded_box(self, top_bar, acc, Color(0, 0, 0, 0), 2.5, 0.0)

		# Chef circular portrait
		var pc := Vector2(card_r.get_center().x, card_r.position.y + 48.0)
		var pr: float = 31.0 if is_sel else 27.0
		draw_circle(pc, pr + 2.5, UiThemeV2.COCOA_DARK)
		draw_circle(pc, pr, acc.lightened(0.55))
		var p_tex: Texture2D = UiThemeV2.load_chef_portrait(cid)
		if p_tex != null:
			var psz: float = pr * 1.94
			draw_texture_rect(p_tex, Rect2(pc - Vector2(psz * 0.5, psz * 0.52), Vector2(psz, psz)), false, Color.WHITE)
		draw_arc(pc, pr + 1.0, 0.0, TAU, 28, acc if is_sel else UiThemeV2.COCOA_DARK, 2.8 if is_sel else 2.0, true)

		# Name + Archetype short tag
		draw_string(f_bold, Vector2(card_r.position.x + 4.0, card_r.end.y - 28.0), chef.display_name, HORIZONTAL_ALIGNMENT_CENTER, card_r.size.x - 8.0, 16, UiThemeV2.COCOA_DARK)
		var sub_lbl: String = V2Types.archetype_label(chef.archetype_focus) + "主厨"
		draw_string(f_reg, Vector2(card_r.position.x + 4.0, card_r.end.y - 10.0), sub_lbl, HORIZONTAL_ALIGNMENT_CENTER, card_r.size.x - 8.0, 11, acc.darkened(0.15) if is_sel else UiThemeV2.COCOA_MID)
