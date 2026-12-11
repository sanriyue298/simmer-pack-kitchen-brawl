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
var _card_rects: Dictionary = {} # chef_id -> Rect2
var _preview_grids: Dictionary = {} # chef_id -> BagGrid
var _bg_tex: Texture2D = null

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


func _layout_ui() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var pad_x: float = 24.0
	var inner_w: float = w - pad_x * 2.0

	if _btn_back != null:
		_btn_back.position = Vector2(20.0, 20.0)
		_btn_back.size = Vector2(124.0, 42.0)

	_card_rects.clear()
	var top_y: float = 88.0
	var bottom_reserve: float = 104.0
	var avail_h: float = maxf(680.0, h - top_y - bottom_reserve)
	var chef_ids: Array[String] = catalog.get_all_chef_ids() if catalog != null else ["bobo", "lulu", "afu", "ajiao"]
	var cnt: int = maxi(1, chef_ids.size())
	var gap: float = clampf(floorf((avail_h - 980.0) * 0.05) + 12.0, 10.0, 20.0)
	var card_h: float = floorf((avail_h - gap * float(cnt - 1)) / float(cnt))
	card_h = clampf(card_h, 212.0, 290.0)
	var used_h: float = card_h * float(cnt) + gap * float(cnt - 1)
	var start_y: float = top_y + maxf(0.0, floorf((avail_h - used_h) * 0.45))
	for i: int in range(chef_ids.size()):
		_card_rects[chef_ids[i]] = Rect2(Vector2(pad_x, start_y + float(i) * (card_h + gap)), Vector2(inner_w, card_h))

	var btn_y: float = h - 84.0
	if _btn_confirm != null:
		_btn_confirm.position = Vector2(pad_x, btn_y)
		_btn_confirm.size = Vector2(192.0, 58.0)
	if _btn_start != null:
		_btn_start.position = Vector2(pad_x + 206.0, btn_y)
		_btn_start.size = Vector2(inner_w - 206.0, 58.0)


func _refresh_buttons() -> void:
	if _btn_back != null:
		UiThemeV2.style_action_button(_btn_back, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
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
		for k_v: Variant in _card_rects.keys():
			var k: String = str(k_v)
			if (_card_rects[k] as Rect2).has_point(mm.position):
				nh = k
				break
		if nh != _hovered_chef_id:
			_hovered_chef_id = nh
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			for k_v: Variant in _card_rects.keys():
				var k: String = str(k_v)
				if (_card_rects[k] as Rect2).has_point(mb.position):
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

	# Backdrop
	var full := Rect2(Vector2.ZERO, Vector2(w, h))
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, full, false)
		draw_rect(full, Color(1.0, 0.962, 0.905, 0.72), true)
	else:
		draw_rect(full, UiThemeV2.CREAM_BG, true)

	# Top Header Bar
	var hdr := Rect2(Vector2(0.0, 0.0), Vector2(w, 78.0))
	draw_rect(hdr, Color(0.996, 0.953, 0.882, 0.95), true)
	draw_line(Vector2(0.0, 78.0), Vector2(w, 78.0), UiThemeV2.COCOA_DARK, 2.5)
	UiThemeV2.draw_outlined_text(self, f_bold, Vector2(0.0, 51.0), "选择出战主厨", HORIZONTAL_ALIGNMENT_CENTER, w, 26, UiThemeV2.COCOA_DARK, UiThemeV2.CREAM_BG, 4)

	# Talent bonus mini pill on top-right
	var bonus_g: int = 0
	if profile != null:
		bonus_g = int(profile.get_active_bonuses().get("bonus_gold", 0))
	var tip_r := Rect2(Vector2(w - 178.0, 22.0), Vector2(158.0, 36.0))
	UiThemeV2.draw_rounded_box(self, tip_r, Color(1.0, 0.955, 0.80, 0.96), UiThemeV2.RARITY_LEGEND_BORDER, 14.0, 2.0)
	draw_string(f_bold, Vector2(tip_r.position.x + 6.0, tip_r.position.y + 24.0), "天赋金币 +%d" % bonus_g if bonus_g > 0 else "4位特色主厨", HORIZONTAL_ALIGNMENT_CENTER, tip_r.size.x - 12.0, 14, UiThemeV2.COCOA_DARK)

	if catalog == null:
		return

	for cid: String in catalog.get_all_chef_ids():
		if not _card_rects.has(cid):
			continue
		var rect: Rect2 = _card_rects[cid] as Rect2
		var chef: V2Types.ChefDef = catalog.get_chef(cid)
		_draw_chef_card(rect, chef, f_bold, f_reg)


func _draw_chef_card(rect: Rect2, chef: V2Types.ChefDef, f_bold: Font, f_reg: Font) -> void:
	var cid: String = chef.id
	var is_sel: bool = (cid == _selected_chef_id)
	var is_hov: bool = (cid == _hovered_chef_id)
	var accent: Color = UiThemeV2.get_chef_color(cid)

	UiThemeV2.draw_rounded_box(self, Rect2(rect.position + Vector2(0.0, 5.0), rect.size), UiThemeV2.SHADOW_DEEP if is_sel else UiThemeV2.SHADOW_SOFT, Color(0, 0, 0, 0), 22.0, 0.0)
	var fill: Color = Color(1.0, 0.980, 0.935, 0.99) if is_sel else (Color(1.0, 0.968, 0.915, 0.97) if is_hov else UiThemeV2.CREAM_CARD)
	UiThemeV2.draw_rounded_box(self, rect, fill, accent if is_sel else UiThemeV2.COCOA_DARK, 22.0, 4.0 if is_sel else 2.5)

	# Left color ribbon
	var rib := Rect2(rect.position + Vector2(10.0, 14.0), Vector2(8.0, rect.size.y - 28.0))
	UiThemeV2.draw_rounded_box(self, rib, accent, Color(0, 0, 0, 0), 4.0, 0.0)

	# Left Info Column
	var lx: float = rect.position.x + 30.0
	var right_panel_w: float = 204.0
	var left_w: float = rect.size.x - right_panel_w - 46.0

	# Header: chef portrait medallion + Name + Title + Archetype badge
	var badge_c := Vector2(lx + 30.0, rect.position.y + 46.0)
	draw_circle(badge_c, 31.0, UiThemeV2.COCOA_DARK)
	draw_circle(badge_c, 28.0, accent.lightened(0.55))
	var p_tex: Texture2D = UiThemeV2.load_chef_portrait(cid)
	if p_tex != null:
		draw_texture_rect(p_tex, Rect2(badge_c - Vector2(27.0, 29.0), Vector2(54.0, 54.0)), false, Color.WHITE)
		draw_arc(badge_c, 29.5, 0.0, TAU, 28, UiThemeV2.COCOA_DARK, 2.8, true)
	else:
		var skey: String = "heat" if cid == "bobo" else ("sweet" if cid == "lulu" else "gold")
		UiThemeV2.draw_status_icon(self, skey, badge_c, 13.0)

	draw_string(f_bold, Vector2(lx + 70.0, rect.position.y + 42.0), "%s · %s" % [chef.display_name, chef.title], HORIZONTAL_ALIGNMENT_LEFT, left_w - 70.0, 22, UiThemeV2.COCOA_DARK)

	var arch_lbl: String = V2Types.archetype_label(chef.archetype_focus) + "流派"
	var arch_r := Rect2(Vector2(lx + 70.0, rect.position.y + 52.0), Vector2(92.0, 24.0))
	UiThemeV2.draw_rounded_box(self, arch_r, accent, UiThemeV2.COCOA_DARK, 10.0, 1.5)
	draw_string(f_bold, Vector2(arch_r.position.x, arch_r.position.y + 18.0), arch_lbl, HORIZONTAL_ALIGNMENT_CENTER, arch_r.size.x, 13, UiThemeV2.CREAM_BG)

	var bonus_g: int = int(profile.get_active_bonuses().get("bonus_gold", 0)) if profile != null else 0
	var start_gold: int = RunStateV2.INITIAL_GOLD + chef.bonus_gold + bonus_g
	var gold_r := Rect2(Vector2(arch_r.end.x + 8.0, rect.position.y + 52.0), Vector2(110.0, 24.0))
	UiThemeV2.draw_rounded_box(self, gold_r, Color(1.0, 0.95, 0.78, 1.0), UiThemeV2.COL_FORTUNE, 10.0, 1.5)
	draw_string(f_bold, Vector2(gold_r.position.x, gold_r.position.y + 18.0), "初始 %d 金" % start_gold, HORIZONTAL_ALIGNMENT_CENTER, gold_r.size.x, 13, UiThemeV2.COCOA_DARK)

	var clears: int = profile.get_chef_clears(cid) if profile != null else 0
	var max_asc: int = profile.get_chef_max_ascension(cid) if profile != null else -1
	var clr_lbl: String = "最高%d★ (%d次)" % [max_asc, clears] if max_asc >= 0 else "通关 %d次" % clears
	var clr_r := Rect2(Vector2(gold_r.end.x + 8.0, rect.position.y + 52.0), Vector2(104.0, 24.0))
	UiThemeV2.draw_rounded_box(self, clr_r, UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_MID, 10.0, 1.5)
	draw_string(f_bold, Vector2(clr_r.position.x, clr_r.position.y + 18.0), clr_lbl, HORIZONTAL_ALIGNMENT_CENTER, clr_r.size.x, 11, UiThemeV2.COCOA_DARK)

	# Passive + Ultimate description box (compact responsive height for 4-chef layout)
	var is_compact: bool = rect.size.y < 268.0
	var desc_y: float = rect.position.y + 78.0
	var desc_h: float = 68.0 if is_compact else 88.0
	var desc_box := Rect2(Vector2(lx, desc_y), Vector2(left_w, desc_h))
	UiThemeV2.draw_rounded_box(self, desc_box, Color(1.0, 0.972, 0.922, 0.95), UiThemeV2.WOOD_LIGHT, 12.0, 1.6)
	var clean_desc: String = UiThemeV2.strip_emojis(chef.passive_desc)
	if not chef.ult_name.is_empty():
		clean_desc += "\n【必杀·%s】%s" % [chef.ult_name, chef.ult_desc]
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(desc_box.position.x + 10.0, desc_box.position.y + 17.0), clean_desc, HORIZONTAL_ALIGNMENT_LEFT, desc_box.size.x - 20.0, 11 if is_compact else 12, 3 if is_compact else 4, UiThemeV2.COCOA_DARK)

	# Starter dishes row
	var chip_h: float = 48.0 if is_compact else 58.0
	var sd_y: float = rect.end.y - (chip_h + 24.0)
	draw_string(f_bold, Vector2(lx, sd_y + 12.0), "初始招牌料理：", HORIZONTAL_ALIGNMENT_LEFT, left_w, 12 if is_compact else 14, UiThemeV2.COCOA_MID)
	var dx: float = lx
	for did: String in chef.starter_dishes:
		var def: V2Types.DishDef = catalog.get_dish(did)
		if def == null:
			continue
		var chip_w: float = floorf((left_w - 10.0) * 0.5)
		var chip := Rect2(Vector2(dx, sd_y + 18.0), Vector2(chip_w, chip_h))
		UiThemeV2.draw_rounded_box(self, chip, UiThemeV2.CREAM_BG, UiThemeV2.WOOD_MID, 11.0, 1.8)
		var ic_sz: float = chip_h - 10.0
		var icon_r := Rect2(chip.position + Vector2(5.0, 5.0), Vector2(ic_sz, ic_sz))
		var tex: Texture2D = UiThemeV2.load_texture_cached(def.sprite_path)
		if tex != null:
			draw_texture_rect(tex, icon_r, false)
		draw_string(f_bold, Vector2(chip.position.x + ic_sz + 9.0, chip.position.y + (21.0 if is_compact else 26.0)), def.display_name, HORIZONTAL_ALIGNMENT_LEFT, chip_w - ic_sz - 14.0, 13 if is_compact else 15, UiThemeV2.COCOA_DARK)
		var shape_txt: String = "1×1"
		if def.shape_kind == V2Types.ShapeKind.BAR_1X2:
			shape_txt = "1×2"
		elif def.shape_kind == V2Types.ShapeKind.L_3:
			shape_txt = "L形3格"
		draw_string(f_reg, Vector2(chip.position.x + ic_sz + 9.0, chip.position.y + (39.0 if is_compact else 46.0)), "%s · %.1fs" % [shape_txt, def.cooldown], HORIZONTAL_ALIGNMENT_LEFT, chip_w - ic_sz - 14.0, 11 if is_compact else 12, UiThemeV2.COCOA_MID)
		dx += chip_w + 10.0

	# Right Column: Authentic 6x5 Mini Bento Grid Preview
	var prev_box := Rect2(Vector2(rect.end.x - right_panel_w - 14.0, rect.position.y + 46.0), Vector2(right_panel_w, rect.size.y - 62.0))
	UiThemeV2.draw_rounded_box(self, prev_box, UiThemeV2.WOOD_LIGHT.lightened(0.28), UiThemeV2.WOOD_DARK, 14.0, 2.0)

	# Selected badge or title at top of right column
	if is_sel:
		var sel_tag := Rect2(Vector2(rect.end.x - 110.0, rect.position.y + 12.0), Vector2(96.0, 26.0))
		UiThemeV2.draw_rounded_box(self, sel_tag, accent, UiThemeV2.COCOA_DARK, 12.0, 2.0)
		draw_string(f_bold, Vector2(sel_tag.position.x, sel_tag.position.y + 19.0), "当前已选", HORIZONTAL_ALIGNMENT_CENTER, sel_tag.size.x, 13, UiThemeV2.CREAM_BG)
	else:
		draw_string(f_bold, Vector2(prev_box.position.x, rect.position.y + 34.0), "点击选定该主厨", HORIZONTAL_ALIGNMENT_CENTER, prev_box.size.x, 13, UiThemeV2.COCOA_MID)

	draw_string(f_bold, Vector2(prev_box.position.x, prev_box.position.y + 22.0), "初始 6×5 便当盘预览", HORIZONTAL_ALIGNMENT_CENTER, prev_box.size.x, 13, UiThemeV2.COCOA_DARK)

	# Draw the 6x5 miniature board
	var cell_sz: float = 28.0
	var board_w: float = cell_sz * float(V2Types.GRID_COLS)
	var board_h: float = cell_sz * float(V2Types.GRID_ROWS)
	var bx: float = prev_box.position.x + floorf((prev_box.size.x - board_w) * 0.5)
	var by: float = prev_box.position.y + 32.0
	var g: BagGrid = _preview_grids.get(cid, null) as BagGrid

	for gy: int in range(V2Types.GRID_ROWS):
		for gx: int in range(V2Types.GRID_COLS):
			var pos := Vector2i(gx, gy)
			var ck: int = g.get_cell_kind(pos) if g != null else V2Types.CellKind.LOCKED
			var cr := Rect2(Vector2(bx + float(gx) * cell_sz, by + float(gy) * cell_sz), Vector2(cell_sz - 2.0, cell_sz - 2.0))
			var cfill: Color = UiThemeV2.get_cell_fill(ck)
			var cbor: Color = UiThemeV2.get_cell_accent(ck)
			var bw: float = 2.0 if (ck == chef.starter_cell_kind) else 1.0
			UiThemeV2.draw_rounded_box(self, cr, cfill, cbor, 4.0, bw)

	# Draw starter dish sprites on top of their exact preview cells
	if g != null:
		for inst: V2Types.DishInstance in g.get_all_board_items():
			var ddef: V2Types.DishDef = catalog.get_dish(inst.dish_id)
			if ddef == null:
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
			UiThemeV2.draw_rounded_box(self, tile_r, Color(1.0, 0.98, 0.92, 0.92), UiThemeV2.COCOA_DARK, 5.0, 1.5)
			var tex: Texture2D = UiThemeV2.load_texture_cached(ddef.sprite_path)
			if tex != null:
				var icon_sz: float = minf(tile_r.size.x, tile_r.size.y) - 4.0
				var ic_r := Rect2(tile_r.get_center() - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz))
				draw_texture_rect(tex, ic_r, false)

	# Legend under mini grid
	var leg_y: float = by + board_h + 18.0
	var sw_dot := Rect2(Vector2(prev_box.position.x + 18.0, leg_y - 11.0), Vector2(14.0, 14.0))
	UiThemeV2.draw_rounded_box(self, sw_dot, UiThemeV2.get_cell_fill(chef.starter_cell_kind), accent, 3.0, 1.5)
	draw_string(f_bold, Vector2(sw_dot.end.x + 6.0, leg_y + 1.0), "2格 %s（已解锁9格）" % V2Types.cell_kind_label(chef.starter_cell_kind), HORIZONTAL_ALIGNMENT_LEFT, prev_box.size.x - 44.0, 12, UiThemeV2.COCOA_DARK)
