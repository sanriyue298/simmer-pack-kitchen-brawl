class_name CodexViewV2
extends Control

signal back_requested()

enum Tab {
	DISHES = 0,
	RECIPES = 1,
}

const FILTER_ALL: int = -1
const FILTER_LEGEND: int = 99

var catalog: ItemCatalog = null
var profile: MetaProfile = null
var audio: AudioManagerV2 = null

var _active_tab: int = Tab.DISHES
var _dish_filter: int = FILTER_ALL
var _selected_dish_id: String = "mini_stove"
var _selected_recipe_id: String = ""

var _scroll_y: float = 0.0
var _max_scroll: float = 0.0
var _dragging_scroll: bool = false
var _drag_last_y: float = 0.0
var _drag_total_dist: float = 0.0

var _bg_tex: Texture2D = null
var _tab_rects: Array[Rect2] = []
var _filter_rects: Dictionary = {} # filter_key:int -> Rect2
var _list_viewport: Rect2 = Rect2()
var _detail_rect: Rect2 = Rect2()

var _item_hit_rects: Array[Dictionary] = [] # {"rect": Rect2, "id": String}
var _btn_back: Button = null
var _list_clip: Control = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()
	_bg_tex = UiThemeV2.load_texture_cached("res://assets/sprites/bg_kitchen.png")

	# Clipped sub-canvas so scrolling rows peek smoothly at top/bottom edges instead of popping out!
	_list_clip = Control.new()
	_list_clip.clip_contents = true
	_list_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list_clip.draw.connect(_draw_clipped_list)
	add_child(_list_clip)

	_btn_back = Button.new()
	_btn_back.text = "< 返回大厅"
	_btn_back.focus_mode = Control.FOCUS_NONE
	_btn_back.add_theme_font_size_override("font_size", 16)
	_btn_back.pressed.connect(_on_back_pressed)
	add_child(_btn_back)
	UiThemeV2.style_action_button(_btn_back, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)

	_layout_ui()


func bind(p_catalog: ItemCatalog, p_profile: MetaProfile, p_audio: AudioManagerV2) -> void:
	catalog = p_catalog
	profile = p_profile
	audio = p_audio
	if catalog != null:
		var all_d: Array[String] = catalog.get_all_dish_ids()
		if not all_d.is_empty() and _selected_dish_id.is_empty():
			_selected_dish_id = all_d[0]
		var all_r: Array[V2Types.FusionRecipe] = catalog.get_all_recipes()
		if not all_r.is_empty() and _selected_recipe_id.is_empty():
			_selected_recipe_id = all_r[0].result_dish_id
	refresh_view()


func set_active_tab(tab_idx: int) -> void:
	_active_tab = clampi(tab_idx, Tab.DISHES, Tab.RECIPES)
	_scroll_y = 0.0
	_layout_ui()
	_redraw_all()


func refresh_view() -> void:
	_layout_ui()
	_recompute_scroll_bounds()
	_redraw_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_ui()


func _layout_ui() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var pad_x: float = 22.0
	var inner_w: float = w - pad_x * 2.0

	if _btn_back != null:
		_btn_back.position = Vector2(20.0, 18.0)
		_btn_back.size = Vector2(124.0, 42.0)

	# 2 Main Tabs
	_tab_rects.clear()
	var tab_w: float = floorf((inner_w - 12.0) * 0.5)
	_tab_rects.append(Rect2(Vector2(pad_x, 90.0), Vector2(tab_w, 46.0)))
	_tab_rects.append(Rect2(Vector2(pad_x + tab_w + 12.0, 90.0), Vector2(tab_w, 46.0)))

	# Filter pills (for DISHES tab)
	_filter_rects.clear()
	var f_keys: Array[int] = [
		FILTER_ALL,
		V2Types.Archetype.BAKERY,
		V2Types.Archetype.DESSERT,
		V2Types.Archetype.SPICE,
		V2Types.Archetype.FORTUNE,
		FILTER_LEGEND,
	]
	var f_gap: float = 8.0
	var fw: float = floorf((inner_w - f_gap * float(f_keys.size() - 1)) / float(f_keys.size()))
	for i: int in range(f_keys.size()):
		_filter_rects[f_keys[i]] = Rect2(Vector2(pad_x + float(i) * (fw + f_gap), 148.0), Vector2(fw, 34.0))

	var detail_h: float = 236.0
	_detail_rect = Rect2(Vector2(pad_x, h - detail_h - 18.0), Vector2(inner_w, detail_h))

	var vp_top: float = 194.0 if _active_tab == Tab.DISHES else 150.0
	var vp_h: float = maxf(180.0, _detail_rect.position.y - vp_top - 14.0)
	_list_viewport = Rect2(Vector2(pad_x, vp_top), Vector2(inner_w, vp_h))
	if _list_clip != null:
		_list_clip.position = _list_viewport.position
		_list_clip.size = _list_viewport.size

	_recompute_scroll_bounds()
	_redraw_all()


func _redraw_all() -> void:
	queue_redraw()
	if _list_clip != null:
		_list_clip.queue_redraw()


func _get_filtered_dish_ids() -> Array[String]:
	if catalog == null:
		return []
	var out: Array[String] = []
	for did: String in catalog.get_all_dish_ids():
		var def: V2Types.DishDef = catalog.get_dish(did)
		if def == null:
			continue
		if _dish_filter == FILTER_ALL:
			out.append(did)
		elif _dish_filter == FILTER_LEGEND:
			if def.is_fusion:
				out.append(did)
		elif def.archetype == _dish_filter:
			out.append(did)
	return out


func _recompute_scroll_bounds() -> void:
	var content_h: float = 0.0
	if _active_tab == Tab.DISHES:
		var ids: Array[String] = _get_filtered_dish_ids()
		var cols: int = 4
		var rows: int = int(ceilf(float(ids.size()) / float(cols)))
		var tile_h: float = 148.0
		var gap: float = 12.0
		content_h = float(rows) * tile_h + float(maxi(0, rows - 1)) * gap + 12.0
	else:
		var recs: Array[V2Types.FusionRecipe] = catalog.get_all_recipes() if catalog != null else []
		var card_h: float = 114.0
		var gap: float = 12.0
		content_h = float(recs.size()) * card_h + float(maxi(0, recs.size() - 1)) * gap + 12.0

	_max_scroll = maxf(0.0, content_h - _list_viewport.size.y)
	_scroll_y = clampf(_scroll_y, 0.0, _max_scroll)


func _on_back_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	back_requested.emit()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_scroll_y = clampf(_scroll_y - 68.0, 0.0, _max_scroll)
			_redraw_all()
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_scroll_y = clampf(_scroll_y + 68.0, 0.0, _max_scroll)
			_redraw_all()
			accept_event()
			return
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				# Check tabs
				for i: int in range(_tab_rects.size()):
					if _tab_rects[i].has_point(mb.position):
						if _active_tab != i:
							_active_tab = i
							_scroll_y = 0.0
							if audio != null:
								audio.play_ui_click()
							_layout_ui()
							_redraw_all()
						accept_event()
						return
				# Check filter pills
				if _active_tab == Tab.DISHES:
					for fk_v: Variant in _filter_rects.keys():
						var fk: int = int(fk_v)
						if (_filter_rects[fk] as Rect2).has_point(mb.position):
							if _dish_filter != fk:
								_dish_filter = fk
								_scroll_y = 0.0
								if audio != null:
									audio.play_ui_click()
								_recompute_scroll_bounds()
								_redraw_all()
							accept_event()
							return
				if _list_viewport.has_point(mb.position):
					_dragging_scroll = true
					_drag_last_y = mb.position.y
					_drag_total_dist = 0.0
					accept_event()
			else:
				var was_click: bool = _dragging_scroll and _drag_total_dist < 14.0
				_dragging_scroll = false
				if was_click and _list_viewport.has_point(mb.position):
					for hit: Dictionary in _item_hit_rects:
						var hr: Rect2 = hit["rect"] as Rect2
						if hr.has_point(mb.position):
							var hid: String = str(hit["id"])
							if _active_tab == Tab.DISHES:
								_selected_dish_id = hid
							else:
								_selected_recipe_id = hid
							if audio != null:
								audio.play_ui_click()
							_redraw_all()
							accept_event()
							return
	elif event is InputEventMouseMotion and _dragging_scroll:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var dy: float = mm.position.y - _drag_last_y
		_drag_last_y = mm.position.y
		_drag_total_dist += absf(dy)
		if _max_scroll > 0.0:
			_scroll_y = clampf(_scroll_y - dy, 0.0, _max_scroll)
			_redraw_all()
		accept_event()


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

	# Header
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, 76.0)), Color(0.996, 0.953, 0.882, 0.96), true)
	draw_line(Vector2(0.0, 76.0), Vector2(w, 76.0), UiThemeV2.COCOA_DARK, 2.5)
	UiThemeV2.draw_outlined_text(self, f_bold, Vector2(0.0, 49.0), "食谱与料理图鉴", HORIZONTAL_ALIGNMENT_CENTER, w, 26, UiThemeV2.COCOA_DARK, UiThemeV2.CREAM_BG, 4)

	var dish_cnt: int = profile.unlocked_dishes.size() if profile != null else 0
	var fus_cnt: int = profile.unlocked_fusions.size() if profile != null else 0
	var prog_r := Rect2(Vector2(w - 178.0, 20.0), Vector2(158.0, 36.0))
	UiThemeV2.draw_rounded_box(self, prog_r, Color(0.965, 0.925, 1.0, 0.96), UiThemeV2.RARITY_EPIC_BORDER, 14.0, 2.0)
	draw_string(f_bold, Vector2(prog_r.position.x + 4.0, prog_r.position.y + 24.0), "总收录 %d/44" % (dish_cnt + fus_cnt), HORIZONTAL_ALIGNMENT_CENTER, prog_r.size.x - 8.0, 14, UiThemeV2.COCOA_DARK)

	# Main tabs
	var tab_titles: Array[String] = [
		"料理图鉴 (%d/32)" % dish_cnt,
		"传说融合配方 (%d/12)" % fus_cnt,
	]
	for i: int in range(_tab_rects.size()):
		var tr: Rect2 = _tab_rects[i]
		var active: bool = (_active_tab == i)
		var fill: Color = UiThemeV2.COL_BAKERY if active else UiThemeV2.CREAM_CARD
		var tc: Color = UiThemeV2.CREAM_BG if active else UiThemeV2.COCOA_DARK
		UiThemeV2.draw_rounded_box(self, tr, fill, UiThemeV2.COCOA_DARK, 14.0, 2.5 if active else 2.0)
		draw_string(f_bold, Vector2(tr.position.x, tr.position.y + 30.0), tab_titles[i], HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, 18, tc)

	# Filter row when on DISHES tab
	if _active_tab == Tab.DISHES:
		var labels: Dictionary = {
			FILTER_ALL: "全部",
			V2Types.Archetype.BAKERY: "烘焙",
			V2Types.Archetype.DESSERT: "甜品",
			V2Types.Archetype.SPICE: "香料",
			V2Types.Archetype.FORTUNE: "招财",
			FILTER_LEGEND: "传说",
		}
		for fk_v: Variant in _filter_rects.keys():
			var fk: int = int(fk_v)
			var fr: Rect2 = _filter_rects[fk] as Rect2
			var active_f: bool = (_dish_filter == fk)
			var col: Color = UiThemeV2.RARITY_LEGEND_BORDER if fk == FILTER_LEGEND else (UiThemeV2.COCOA_DARK if fk == FILTER_ALL else UiThemeV2.get_archetype_color(fk))
			var f_fill: Color = col if active_f else UiThemeV2.CREAM_BG
			var f_tc: Color = UiThemeV2.COCOA_DARK if (active_f and fk == FILTER_LEGEND) else (UiThemeV2.CREAM_BG if active_f else UiThemeV2.COCOA_DARK)
			UiThemeV2.draw_rounded_box(self, fr, f_fill, col, 12.0, 2.0 if active_f else 1.5)
			draw_string(f_bold, Vector2(fr.position.x, fr.position.y + 23.0), str(labels.get(fk, "")), HORIZONTAL_ALIGNMENT_CENTER, fr.size.x, 14, f_tc)

	# Scrollable list background frame (actual items render clipped inside _list_clip!)
	UiThemeV2.draw_rounded_box(self, _list_viewport.grow(4.0), Color(0.96, 0.90, 0.81, 0.72), UiThemeV2.WOOD_MID, 16.0, 2.0)

	# Crisp scrollbar track + thumb if scrollable
	if _max_scroll > 2.0:
		var track_r := Rect2(Vector2(_list_viewport.end.x - 8.0, _list_viewport.position.y + 8.0), Vector2(6.0, _list_viewport.size.y - 16.0))
		UiThemeV2.draw_rounded_box(self, track_r, Color(0.76, 0.65, 0.54, 0.40), Color(0, 0, 0, 0), 3.0, 0.0)
		var ratio: float = _list_viewport.size.y / (_list_viewport.size.y + _max_scroll)
		var thumb_h: float = maxf(40.0, track_r.size.y * ratio)
		var prog: float = _scroll_y / _max_scroll
		var thumb_y: float = track_r.position.y + (track_r.size.y - thumb_h) * prog
		var thumb_r := Rect2(Vector2(track_r.position.x, thumb_y), Vector2(6.0, thumb_h))
		UiThemeV2.draw_rounded_box(self, thumb_r, UiThemeV2.COCOA_MID, Color(0, 0, 0, 0), 3.0, 0.0)

	# Bottom Detail Inspector Card
	_draw_detail_panel(f_bold, f_reg)


func _draw_clipped_list() -> void:
	if _list_clip == null:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	_item_hit_rects.clear()
	if _active_tab == Tab.DISHES:
		_draw_dishes_grid(_list_clip, f_bold, f_reg)
	else:
		_draw_recipes_list(_list_clip, f_bold, f_reg)

	# Soft bottom scroll hint pill when more rows lie below
	if _max_scroll > 6.0 and _scroll_y < _max_scroll - 8.0:
		var lw: float = _list_clip.size.x
		var lh: float = _list_clip.size.y
		_list_clip.draw_rect(Rect2(Vector2(0.0, lh - 26.0), Vector2(lw - 12.0, 26.0)), Color(0.96, 0.90, 0.81, 0.72), true)
		_list_clip.draw_string(f_bold, Vector2(0.0, lh - 7.0), "v 上下滑动查看更多 v", HORIZONTAL_ALIGNMENT_CENTER, lw - 12.0, 12, UiThemeV2.COCOA_MID)


func _draw_dishes_grid(canvas: Control, f_bold: Font, f_reg: Font) -> void:
	if catalog == null:
		return
	var ids: Array[String] = _get_filtered_dish_ids()
	var cols: int = 4
	var gap: float = 10.0
	var usable_w: float = _list_viewport.size.x - 16.0
	var tile_w: float = floorf((usable_w - gap * float(cols - 1)) / float(cols))
	var tile_h: float = 148.0

	for i: int in range(ids.size()):
		var did: String = ids[i]
		var col_i: int = i % cols
		var row_i: int = int(i / cols)
		var lx: float = 2.0 + float(col_i) * (tile_w + gap)
		var ly: float = 6.0 + float(row_i) * (tile_h + gap) - _scroll_y
		var tr := Rect2(Vector2(lx, ly), Vector2(tile_w, tile_h))
		if tr.end.y < -4.0 or tr.position.y > _list_viewport.size.y + 4.0:
			continue
		# Store parent-space hit rect clamped inside viewport
		var parent_tr := Rect2(tr.position + _list_viewport.position, tr.size)
		var vis_r: Rect2 = parent_tr.intersection(_list_viewport)
		if vis_r.size.y >= 16.0:
			_item_hit_rects.append({"rect": vis_r, "id": did})

		var def: V2Types.DishDef = catalog.get_dish(did)
		if def == null:
			continue
		var unlocked: bool = (profile != null and profile.is_dish_unlocked(did))
		var selected: bool = (did == _selected_dish_id)

		var bg: Color = UiThemeV2.get_rarity_bg(def.rarity) if unlocked else Color(0.89, 0.82, 0.73, 0.95)
		var border: Color = UiThemeV2.COL_BAKERY if selected else (UiThemeV2.get_rarity_border(def.rarity) if unlocked else UiThemeV2.COCOA_SOFT)
		UiThemeV2.draw_rounded_box(canvas, tr, bg, border, 14.0, 3.5 if selected else 2.0)

		if unlocked and def.is_fusion:
			UiThemeV2.draw_rounded_box(canvas, tr.grow(-4.0), Color(0, 0, 0, 0), UiThemeV2.RARITY_LEGEND_GLOW, 10.0, 1.8)

		# Sprite or Silhouette
		var img_box := Rect2(Vector2(tr.position.x + (tile_w - 76.0) * 0.5, tr.position.y + 14.0), Vector2(76.0, 76.0))
		_draw_dish_artwork(canvas, def, img_box, unlocked)

		# Corner tag
		if unlocked:
			var r_lbl: String = "传说" if def.is_fusion else V2Types.archetype_label(def.archetype)
			var r_col: Color = UiThemeV2.RARITY_LEGEND_BORDER if def.is_fusion else UiThemeV2.get_archetype_color(def.archetype)
			var tag := Rect2(Vector2(tr.end.x - 46.0, tr.position.y + 6.0), Vector2(40.0, 20.0))
			UiThemeV2.draw_rounded_box(canvas, tag, r_col, UiThemeV2.COCOA_DARK, 8.0, 1.2)
			canvas.draw_string(f_bold, Vector2(tag.position.x, tag.position.y + 15.0), r_lbl, HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 11, UiThemeV2.COCOA_DARK if def.is_fusion else UiThemeV2.CREAM_BG)
		else:
			var qtag := Rect2(Vector2(tr.end.x - 30.0, tr.position.y + 6.0), Vector2(24.0, 22.0))
			UiThemeV2.draw_rounded_box(canvas, qtag, UiThemeV2.COCOA_DARK, UiThemeV2.CREAM_WARM, 8.0, 1.2)
			canvas.draw_string(f_bold, Vector2(qtag.position.x, qtag.position.y + 17.0), "?", HORIZONTAL_ALIGNMENT_CENTER, qtag.size.x, 14, UiThemeV2.COL_CRIT_GOLD)

		# Name & subline (zero full-width '?' tofu!)
		var name_txt: String = def.display_name if unlocked else "未知料理"
		canvas.draw_string(f_bold, Vector2(tr.position.x + 6.0, tr.end.y - 32.0), name_txt, HORIZONTAL_ALIGNMENT_CENTER, tile_w - 12.0, 14, UiThemeV2.COCOA_DARK if unlocked else UiThemeV2.COCOA_MID)
		var sub_txt: String = ("%d金 · %.1fs" % [def.cost, def.cooldown]) if unlocked else ("%s · %s" % [V2Types.archetype_label(def.archetype), V2Types.rarity_label(def.rarity)])
		canvas.draw_string(f_reg, Vector2(tr.position.x + 6.0, tr.end.y - 12.0), sub_txt, HORIZONTAL_ALIGNMENT_CENTER, tile_w - 12.0, 11, UiThemeV2.COCOA_MID)


func _draw_recipes_list(canvas: Control, f_bold: Font, f_reg: Font) -> void:
	if catalog == null:
		return
	var recs: Array[V2Types.FusionRecipe] = catalog.get_all_recipes()
	var card_w: float = _list_viewport.size.x - 16.0
	var card_h: float = 114.0
	var gap: float = 12.0

	for i: int in range(recs.size()):
		var rec: V2Types.FusionRecipe = recs[i]
		var cy: float = 6.0 + float(i) * (card_h + gap) - _scroll_y
		var cr := Rect2(Vector2(2.0, cy), Vector2(card_w, card_h))
		if cr.end.y < -4.0 or cr.position.y > _list_viewport.size.y + 4.0:
			continue
		var parent_cr := Rect2(cr.position + _list_viewport.position, cr.size)
		var vis_cr: Rect2 = parent_cr.intersection(_list_viewport)
		if vis_cr.size.y >= 16.0:
			_item_hit_rects.append({"rect": vis_cr, "id": rec.result_dish_id})

		var unlocked: bool = (profile != null and profile.is_fusion_unlocked(rec.result_dish_id))
		var selected: bool = (rec.result_dish_id == _selected_recipe_id)
		var def_a: V2Types.DishDef = catalog.get_dish(rec.ingredient_a)
		var def_b: V2Types.DishDef = catalog.get_dish(rec.ingredient_b)
		var def_res: V2Types.DishDef = catalog.get_dish(rec.result_dish_id)

		var bg: Color = Color(1.0, 0.972, 0.875, 0.98) if unlocked else Color(0.93, 0.875, 0.80, 0.96)
		var bor: Color = UiThemeV2.COL_BAKERY if selected else (UiThemeV2.RARITY_LEGEND_BORDER if unlocked else UiThemeV2.COCOA_SOFT)
		UiThemeV2.draw_rounded_box(canvas, cr, bg, bor, 16.0, 3.5 if selected else 2.2)

		# Slot A (always shown as discovery clue!)
		var slot_a := Rect2(Vector2(cr.position.x + 14.0, cr.position.y + 18.0), Vector2(68.0, 68.0))
		UiThemeV2.draw_rounded_box(canvas, slot_a, UiThemeV2.CREAM_BG, UiThemeV2.WOOD_MID, 12.0, 1.8)
		if def_a != null:
			_draw_dish_artwork(canvas, def_a, slot_a.grow(-5.0), true)
			canvas.draw_string(f_reg, Vector2(slot_a.position.x - 10.0, slot_a.end.y + 17.0), def_a.display_name, HORIZONTAL_ALIGNMENT_CENTER, 88.0, 11, UiThemeV2.COCOA_DARK)

		# Plus sign
		canvas.draw_string(f_bold, Vector2(slot_a.end.x + 2.0, cr.position.y + 62.0), "+", HORIZONTAL_ALIGNMENT_CENTER, 28.0, 24, UiThemeV2.COCOA_MID)

		# Slot B (full icon if unlocked, silhouette + archetype hint if locked)
		var slot_b := Rect2(Vector2(slot_a.end.x + 32.0, cr.position.y + 18.0), Vector2(68.0, 68.0))
		UiThemeV2.draw_rounded_box(canvas, slot_b, UiThemeV2.CREAM_BG if unlocked else Color(0.84, 0.77, 0.68, 1.0), UiThemeV2.WOOD_MID, 12.0, 1.8)
		if def_b != null:
			_draw_dish_artwork(canvas, def_b, slot_b.grow(-5.0), unlocked)
			var b_lbl: String = def_b.display_name if unlocked else ("? %s" % V2Types.archetype_label(def_b.archetype))
			canvas.draw_string(f_reg, Vector2(slot_b.position.x - 10.0, slot_b.end.y + 17.0), b_lbl, HORIZONTAL_ALIGNMENT_CENTER, 88.0, 11, UiThemeV2.COCOA_DARK if unlocked else UiThemeV2.COCOA_MID)

		# Arrow
		canvas.draw_string(f_bold, Vector2(slot_b.end.x + 4.0, cr.position.y + 62.0), "=>", HORIZONTAL_ALIGNMENT_CENTER, 34.0, 20, UiThemeV2.RARITY_LEGEND_BORDER if unlocked else UiThemeV2.COCOA_SOFT)

		# Result Legendary Dish slot
		var slot_r := Rect2(Vector2(slot_b.end.x + 42.0, cr.position.y + 16.0), Vector2(74.0, 74.0))
		UiThemeV2.draw_rounded_box(canvas, slot_r, UiThemeV2.RARITY_LEGEND_BG if unlocked else Color(0.82, 0.75, 0.66, 1.0), UiThemeV2.RARITY_LEGEND_BORDER if unlocked else UiThemeV2.COCOA_DARK, 14.0, 2.5)
		if def_res != null:
			_draw_dish_artwork(canvas, def_res, slot_r.grow(-5.0), unlocked)

		# Right side text summary
		var tx: float = slot_r.end.x + 16.0
		var tw: float = cr.end.x - tx - 14.0
		var title_txt: String = rec.display_name if unlocked else "未解锁传说配方 #%02d" % (i + 1)
		canvas.draw_string(f_bold, Vector2(tx, cr.position.y + 36.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, tw - 66.0, 18, UiThemeV2.COCOA_DARK)

		var badge_r := Rect2(Vector2(cr.end.x - 74.0, cr.position.y + 14.0), Vector2(62.0, 24.0))
		UiThemeV2.draw_rounded_box(canvas, badge_r, UiThemeV2.COL_SUCCESS if unlocked else UiThemeV2.COCOA_SOFT, UiThemeV2.COCOA_DARK, 10.0, 1.4)
		canvas.draw_string(f_bold, Vector2(badge_r.position.x, badge_r.position.y + 17.0), "已发现" if unlocked else "未解锁", HORIZONTAL_ALIGNMENT_CENTER, badge_r.size.x, 12, UiThemeV2.CREAM_BG)

		var clue_txt: String = ""
		if unlocked:
			clue_txt = UiThemeV2.strip_emojis(rec.summary)
		elif def_a != null and def_b != null:
			clue_txt = "线索：将【%s】与一件【%s】料理正交相邻摆盘，即可拉出金色融合线！" % [def_a.display_name, V2Types.archetype_label(def_b.archetype)]
		UiThemeV2.draw_cjk_multiline(canvas, f_reg, Vector2(tx, cr.position.y + 60.0), clue_txt, HORIZONTAL_ALIGNMENT_LEFT, tw, 12, 3, UiThemeV2.COCOA_MID)


func _draw_dish_artwork(canvas: CanvasItem, def: V2Types.DishDef, box: Rect2, unlocked: bool) -> void:
	if def == null:
		return
	var sil_col := Color(0.20, 0.12, 0.08, 0.84)
	var tex: Texture2D = UiThemeV2.load_texture_cached(def.sprite_path)
	if tex != null:
		if def.is_fusion and unlocked:
			var c: Vector2 = box.get_center()
			canvas.draw_circle(c, minf(box.size.x, box.size.y) * 0.46, Color(1.0, 0.89, 0.44, 0.34))
		canvas.draw_texture_rect(tex, box, false, Color.WHITE if unlocked else sil_col)
		if def.is_fusion and unlocked:
			var s: float = minf(box.size.x, box.size.y)
			UiThemeV2.draw_sparkle(canvas, box.position + Vector2(s * 0.86, s * 0.14), 6.5, UiThemeV2.COL_CRIT_GOLD)
	elif def.is_fusion:
		var def_a: V2Types.DishDef = catalog.get_dish(def.fusion_a) if catalog != null else null
		var def_b: V2Types.DishDef = catalog.get_dish(def.fusion_b) if catalog != null else null
		var tex_a: Texture2D = UiThemeV2.load_texture_cached(def_a.sprite_path) if def_a != null else null
		var tex_b: Texture2D = UiThemeV2.load_texture_cached(def_b.sprite_path) if def_b != null else null
		var s: float = minf(box.size.x, box.size.y)
		if tex_a != null:
			var r_a := Rect2(box.position + Vector2(0.0, s * 0.08), Vector2(s * 0.72, s * 0.72))
			canvas.draw_texture_rect(tex_a, r_a, false, Color.WHITE if unlocked else sil_col)
		if tex_b != null:
			var r_b := Rect2(box.position + Vector2(s * 0.28, s * 0.22), Vector2(s * 0.72, s * 0.72))
			canvas.draw_texture_rect(tex_b, r_b, false, Color.WHITE if unlocked else sil_col)
		if unlocked:
			UiThemeV2.draw_sparkle(canvas, box.position + Vector2(s * 0.84, s * 0.16), 7.0, UiThemeV2.COL_CRIT_GOLD)


func _draw_detail_panel(f_bold: Font, f_reg: Font) -> void:
	UiThemeV2.draw_rounded_box(self, Rect2(_detail_rect.position + Vector2(0.0, 4.0), _detail_rect.size), UiThemeV2.SHADOW_SOFT, Color(0, 0, 0, 0), 20.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _detail_rect, UiThemeV2.CREAM_CARD, UiThemeV2.COCOA_DARK, 20.0, 3.0)

	if catalog == null:
		return

	var target_id: String = _selected_dish_id if _active_tab == Tab.DISHES else _selected_recipe_id
	var def: V2Types.DishDef = catalog.get_dish(target_id)
	if def == null:
		return

	var unlocked: bool = false
	if profile != null:
		unlocked = profile.is_fusion_unlocked(target_id) if _active_tab == Tab.RECIPES else profile.is_dish_unlocked(target_id)

	var icon_box := Rect2(_detail_rect.position + Vector2(20.0, 26.0), Vector2(118.0, 118.0))
	var icon_bg: Color = UiThemeV2.get_rarity_bg(def.rarity) if unlocked else Color(0.86, 0.79, 0.70, 1.0)
	var icon_bor: Color = UiThemeV2.get_rarity_border(def.rarity) if unlocked else UiThemeV2.COCOA_MID
	UiThemeV2.draw_rounded_box(self, icon_box, icon_bg, icon_bor, 16.0, 2.5)
	_draw_dish_artwork(self, def, icon_box.grow(-10.0), unlocked)

	# Shape indicator under icon
	var sh_lbl: String = "1×1 单格"
	if def.shape_kind == V2Types.ShapeKind.BAR_1X2:
		sh_lbl = "1×2 长条"
	elif def.shape_kind == V2Types.ShapeKind.L_3:
		sh_lbl = "L形 3格"
	elif def.shape_kind == V2Types.ShapeKind.SQUARE_2X2:
		sh_lbl = "2×2 大方"
	var sh_r := Rect2(Vector2(icon_box.position.x, icon_box.end.y + 10.0), Vector2(icon_box.size.x, 28.0))
	UiThemeV2.draw_rounded_box(self, sh_r, UiThemeV2.CREAM_BG, UiThemeV2.WOOD_MID, 10.0, 1.5)
	draw_string(f_bold, Vector2(sh_r.position.x, sh_r.position.y + 20.0), sh_lbl if unlocked else "未知形态", HORIZONTAL_ALIGNMENT_CENTER, sh_r.size.x, 13, UiThemeV2.COCOA_DARK)

	var tx: float = icon_box.end.x + 20.0
	var tw: float = _detail_rect.end.x - tx - 20.0

	if unlocked:
		draw_string(f_bold, Vector2(tx, _detail_rect.position.y + 42.0), "%s（%s · %s）" % [def.display_name, V2Types.archetype_label(def.archetype), V2Types.rarity_label(def.rarity)], HORIZONTAL_ALIGNMENT_LEFT, tw, 21, UiThemeV2.COCOA_DARK)
		var stat_parts: Array[String] = [
			"冷却 %.2fs" % def.cooldown,
			"火候 -%.2f" % def.stamina_cost if def.stamina_cost > 0.0 else "0耗火候",
		]
		if def.stamina_gain > 0.0:
			stat_parts.append("回能 +%.2f" % def.stamina_gain)
		if def.base_damage > 0.0:
			if def.hit_count > 1:
				stat_parts.append("总美味 %.0f(%d×%.0f)" % [def.base_damage, def.hit_count, def.base_damage / float(def.hit_count)])
			else:
				stat_parts.append("美味 %.0f" % def.base_damage)
		if def.shield_gain > 0.0:
			stat_parts.append("护盾 +%.0f" % def.shield_gain)
		if def.gold_gain > 0:
			stat_parts.append("掉金 +%d" % def.gold_gain)
		var stats_bar := Rect2(Vector2(tx, _detail_rect.position.y + 54.0), Vector2(tw, 30.0))
		UiThemeV2.draw_rounded_box(self, stats_bar, UiThemeV2.CREAM_BG, UiThemeV2.WOOD_LIGHT, 10.0, 1.5)
		draw_string(f_bold, Vector2(stats_bar.position.x + 10.0, stats_bar.position.y + 21.0), " · ".join(stat_parts), HORIZONTAL_ALIGNMENT_LEFT, stats_bar.size.x - 20.0, 13, UiThemeV2.COCOA_MID)

		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(tx, _detail_rect.position.y + 108.0), UiThemeV2.strip_emojis(def.description), HORIZONTAL_ALIGNMENT_LEFT, tw, 15, 3, UiThemeV2.COCOA_DARK)

		if def.is_fusion:
			var da: V2Types.DishDef = catalog.get_dish(def.fusion_a)
			var db: V2Types.DishDef = catalog.get_dish(def.fusion_b)
			var f_line: String = "融合配方：【%s】 + 【%s】" % [da.display_name if da != null else def.fusion_a, db.display_name if db != null else def.fusion_b]
			draw_string(f_bold, Vector2(tx, _detail_rect.end.y - 22.0), f_line, HORIZONTAL_ALIGNMENT_LEFT, tw, 14, UiThemeV2.RARITY_LEGEND_BORDER.darkened(0.20))
		else:
			var recs_in: Array[V2Types.FusionRecipe] = catalog.get_recipes_involving(def.id)
			var r_hint: String = "可参与 %d 条传说跨食材融合配方！" % recs_in.size() if not recs_in.is_empty() else "基础招牌料理（商店可购入并升星）"
			draw_string(f_bold, Vector2(tx, _detail_rect.end.y - 22.0), r_hint, HORIZONTAL_ALIGNMENT_LEFT, tw, 14, UiThemeV2.COL_BAKERY)
	else:
		draw_string(f_bold, Vector2(tx, _detail_rect.position.y + 42.0), "尚未发现的料理（%s · %s）" % [V2Types.archetype_label(def.archetype), V2Types.rarity_label(def.rarity)], HORIZONTAL_ALIGNMENT_LEFT, tw, 20, UiThemeV2.COCOA_MID)
		var hint_msg: String = ""
		if def.is_fusion:
			var da: V2Types.DishDef = catalog.get_dish(def.fusion_a)
			var db: V2Types.DishDef = catalog.get_dish(def.fusion_b)
			hint_msg = "神秘传说料理！\n线索：在便当盘将【%s】与一件【%s】料理正交相邻，拉出金色融合线后战后进化（或花 2 金催熟）即可永久收录图鉴。" % [
				da.display_name if da != null else "神秘素材",
				V2Types.archetype_label(db.archetype) if db != null else "未知流派",
			]
		else:
			hint_msg = "尚未在营业中获得该料理。\n线索：营业商店第 %d 阶起可刷新购入（%s流派主厨更容易刷到），入手即可点亮图鉴并查看星标联动与融合信息。" % [
				def.tier,
				V2Types.archetype_label(def.archetype),
			]
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(tx, _detail_rect.position.y + 82.0), hint_msg, HORIZONTAL_ALIGNMENT_LEFT, tw, 15, 5, UiThemeV2.COCOA_DARK)
