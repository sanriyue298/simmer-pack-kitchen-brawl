class_name DishTileV2
extends Control

signal tile_pressed(uid: int)

var instance: V2Types.DishInstance = null
var dish_def: V2Types.DishDef = null
var catalog: ItemCatalog = null

var cell_px: float = 84.0
var occupied_offsets: Array[Vector2i] = [Vector2i(0, 0)]
var grid_span: Vector2i = Vector2i(1, 1)
var star_offsets_rotated: Array[Vector2i] = []
var star_active_flags: Array[bool] = []

var cooldown_ratio: float = 0.0
var battle_active: bool = false
var show_name_tag: bool = true
var show_star_hints: bool = true
var highlight_fusion_gold: bool = false
var is_selected: bool = false
var highlight_star_target: bool = false
var interactive: bool = true

# Live animation timers
var _anim_time: float = 0.0
var _fire_pop: float = 0.0
var _fire_crit: bool = false
var _stall_flash: float = 0.0
var _stall_label_timer: float = 0.0
var _tex_primary: Texture2D = null
var _tex_secondary: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE


func set_interactive(enabled: bool) -> void:
	interactive = enabled
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE


func set_selected_state(sel: bool) -> void:
	if is_selected != sel:
		is_selected = sel
		queue_redraw()


func set_star_target_highlight(active: bool) -> void:
	if highlight_star_target != active:
		highlight_star_target = active
		queue_redraw()


func setup(
	p_inst: V2Types.DishInstance,
	p_def: V2Types.DishDef,
	p_catalog: ItemCatalog,
	p_cell_px: float = 84.0
) -> void:
	instance = p_inst
	dish_def = p_def
	catalog = p_catalog
	cell_px = maxf(44.0, p_cell_px)

	var rot: int = instance.rotation if instance != null else 0
	var shape_k: int = dish_def.shape_kind if dish_def != null else V2Types.ShapeKind.CELL_1X1
	occupied_offsets = V2Types.rotate_shape(shape_k, rot)
	if occupied_offsets.is_empty():
		occupied_offsets = [Vector2i(0, 0)]

	var max_x: int = 0
	var max_y: int = 0
	for c: Vector2i in occupied_offsets:
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
	grid_span = Vector2i(max_x + 1, max_y + 1)

	var tile_size := Vector2(float(grid_span.x) * cell_px, float(grid_span.y) * cell_px)
	custom_minimum_size = tile_size
	size = tile_size
	pivot_offset = _compute_visual_center()

	star_offsets_rotated.clear()
	star_active_flags.clear()
	if dish_def != null and not dish_def.star_offsets.is_empty():
		star_offsets_rotated = V2Types.rotate_star_offsets(dish_def.star_offsets, dish_def.shape_kind, rot)
		for _i: int in range(star_offsets_rotated.size()):
			star_active_flags.append(false)

	_load_textures()
	queue_redraw()


func _load_textures() -> void:
	_tex_primary = null
	_tex_secondary = null
	if dish_def == null:
		return
	_tex_primary = UiThemeV2.load_texture_cached(dish_def.sprite_path)
	if _tex_primary == null and dish_def.is_fusion:
		var path_a: String = "res://assets/sprites/dishes/%s.png" % dish_def.fusion_a
		var path_b: String = "res://assets/sprites/dishes/%s.png" % dish_def.fusion_b
		_tex_primary = UiThemeV2.load_texture_cached(path_a)
		_tex_secondary = UiThemeV2.load_texture_cached(path_b)


func set_star_active_mask(mask: Array[bool]) -> void:
	star_active_flags.clear()
	for i: int in range(star_offsets_rotated.size()):
		var act: bool = (i < mask.size() and mask[i])
		star_active_flags.append(act)
	queue_redraw()


func set_battle_mode(active: bool) -> void:
	battle_active = active
	if not active:
		cooldown_ratio = 0.0
		_fire_pop = 0.0
		_stall_flash = 0.0
		_stall_label_timer = 0.0
	queue_redraw()


func set_cooldown_ratio(ratio: float) -> void:
	cooldown_ratio = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func trigger_fire(is_crit: bool = false) -> void:
	_fire_pop = 1.0
	_fire_crit = is_crit
	queue_redraw()


func trigger_stamina_stall() -> void:
	_stall_flash = 1.0
	_stall_label_timer = 0.95
	queue_redraw()


func get_launch_global_pos() -> Vector2:
	return global_position + _compute_visual_center()


func _process(delta: float) -> void:
	_anim_time += delta
	var needs_redraw: bool = false

	if _fire_pop > 0.0:
		_fire_pop = maxf(0.0, _fire_pop - delta * 3.6)
		needs_redraw = true
	if _stall_flash > 0.0:
		_stall_flash = maxf(0.0, _stall_flash - delta * 2.4)
		needs_redraw = true
	if _stall_label_timer > 0.0:
		_stall_label_timer = maxf(0.0, _stall_label_timer - delta)
		needs_redraw = true

	var is_leg: bool = (dish_def != null and (dish_def.is_fusion or dish_def.rarity == V2Types.Rarity.LEGENDARY))
	if is_leg or highlight_fusion_gold or is_selected or highlight_star_target or battle_active:
		needs_redraw = true

	if needs_redraw:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and instance != null:
			tile_pressed.emit(instance.uid)


func _compute_visual_center() -> Vector2:
	if occupied_offsets.is_empty():
		return size * 0.5
	var sum := Vector2.ZERO
	for c: Vector2i in occupied_offsets:
		sum += Vector2((float(c.x) + 0.5) * cell_px, (float(c.y) + 0.5) * cell_px)
	var centroid: Vector2 = sum / float(occupied_offsets.size())
	# For L-shapes, nudge slightly toward the elbow cell so sprites sit solidly inside the piece
	if dish_def != null and dish_def.shape_kind == V2Types.ShapeKind.L_3:
		var elbow: Vector2 = _find_l_elbow_center()
		centroid = centroid.lerp(elbow, 0.42)
	return centroid


func _find_l_elbow_center() -> Vector2:
	for c: Vector2i in occupied_offsets:
		var adj: int = 0
		for other: Vector2i in occupied_offsets:
			if absi(c.x - other.x) + absi(c.y - other.y) == 1:
				adj += 1
		if adj >= 2:
			return Vector2((float(c.x) + 0.5) * cell_px, (float(c.y) + 0.5) * cell_px)
	return Vector2(cell_px * 0.5, cell_px * 0.5)


func _draw() -> void:
	if dish_def == null:
		return

	var visual_center: Vector2 = _compute_visual_center()
	var shake_x: float = sin(_stall_flash * 26.0) * 4.5 * _stall_flash
	var pop_scale: float = 1.0 + sin(_fire_pop * PI) * (0.14 if _fire_crit else 0.09)
	var draw_offset := Vector2(shake_x, 0.0)

	# Apply squash/pop transform around visual_center
	draw_set_transform(
		visual_center + draw_offset - visual_center * pop_scale,
		0.0,
		Vector2(pop_scale, pop_scale)
	)

	var is_fusion: bool = dish_def.is_fusion
	var rarity: int = dish_def.rarity
	var bg_col: Color = UiThemeV2.get_rarity_bg(rarity)
	var border_col: Color = UiThemeV2.get_rarity_border(rarity)
	var arch_col: Color = UiThemeV2.get_archetype_color(dish_def.archetype)
	var pad: float = 3.5

	# 1. Soft drop shadow + Legendary outer aura
	for c: Vector2i in occupied_offsets:
		var r := Rect2(
			Vector2(float(c.x) * cell_px + pad, float(c.y) * cell_px + pad),
			Vector2(cell_px - pad * 2.0, cell_px - pad * 2.0)
		)
		var sh := Rect2(r.position + Vector2(0.0, 3.0), r.size)
		UiThemeV2.draw_rounded_box(self, sh, UiThemeV2.SHADOW_SOFT, Color(0, 0, 0, 0), 13.0, 0.0)
		if is_fusion or highlight_fusion_gold:
			var pulse: float = 0.45 + 0.35 * sin(_anim_time * 4.2)
			var aura_r := r.grow(2.5)
			UiThemeV2.draw_rounded_box(
				self,
				aura_r,
				Color(1.0, 0.85, 0.25, 0.22 * pulse),
				Color(1.0, 0.80, 0.18, 0.85 * pulse),
				15.0,
				2.5
			)
		elif is_selected:
			var sp: float = 0.72 + 0.28 * sin(_anim_time * 6.0)
			var sel_r := r.grow(3.0)
			UiThemeV2.draw_rounded_box(
				self,
				sel_r,
				Color(1.0, 0.94, 0.65, 0.20 * sp),
				Color(1.0, 0.76, 0.16, 0.95 * sp),
				15.0,
				3.0
			)
		elif highlight_star_target:
			var tp: float = 0.60 + 0.40 * sin(_anim_time * 5.2)
			var st_r := r.grow(2.0)
			UiThemeV2.draw_rounded_box(
				self,
				st_r,
				Color(1.0, 0.92, 0.45, 0.16 * tp),
				Color(1.0, 0.82, 0.22, 0.88 * tp),
				14.0,
				2.4
			)

	# 2. Unified shape body (cells + connectors between adjacent cells)
	for c: Vector2i in occupied_offsets:
		var r := Rect2(
			Vector2(float(c.x) * cell_px + pad, float(c.y) * cell_px + pad),
			Vector2(cell_px - pad * 2.0, cell_px - pad * 2.0)
		)
		var bw: float = 3.0 if is_fusion else 2.2
		UiThemeV2.draw_rounded_box(self, r, bg_col, border_col, 13.0, bw)

	# Fill seams between orthogonally adjacent cells inside this tile so 1x2 / L3 look unified
	for c: Vector2i in occupied_offsets:
		if occupied_offsets.has(c + Vector2i(1, 0)):
			var bridge_h := Rect2(
				Vector2(float(c.x + 1) * cell_px - pad - 4.0, float(c.y) * cell_px + pad + 3.0),
				Vector2((pad + 4.0) * 2.0, cell_px - pad * 2.0 - 6.0)
			)
			draw_rect(bridge_h, bg_col, true)
		if occupied_offsets.has(c + Vector2i(0, 1)):
			var bridge_v := Rect2(
				Vector2(float(c.x) * cell_px + pad + 3.0, float(c.y + 1) * cell_px - pad - 4.0),
				Vector2(cell_px - pad * 2.0 - 6.0, (pad + 4.0) * 2.0)
			)
			draw_rect(bridge_v, bg_col, true)

	# Inner legendary gilded frame accent
	if is_fusion:
		for c: Vector2i in occupied_offsets:
			var inner_r := Rect2(
				Vector2(float(c.x) * cell_px + pad + 3.5, float(c.y) * cell_px + pad + 3.5),
				Vector2(cell_px - (pad + 3.5) * 2.0, cell_px - (pad + 3.5) * 2.0)
			)
			UiThemeV2.draw_rounded_box(
				self,
				inner_r,
				Color(1.0, 0.94, 0.65, 0.18),
				UiThemeV2.RARITY_LEGEND_GLOW,
				10.0,
				1.5
			)

	# Archetype subtle corner tint band at top of first cell
	var top_cell: Vector2i = occupied_offsets[0]
	var strip_rect := Rect2(
		Vector2(float(top_cell.x) * cell_px + pad + 8.0, float(top_cell.y) * cell_px + pad + 2.5),
		Vector2(cell_px - (pad + 8.0) * 2.0, 4.0)
	)
	draw_rect(strip_rect, Color(arch_col.r, arch_col.g, arch_col.b, 0.72), true)

	# 3. Dish art (Single sprite OR Legendary Dual-Sprite Overlay!)
	_draw_dish_artwork(visual_center, is_fusion)

	# 4. Live Battle Cooldown Wave + Radial Sweep
	if battle_active:
		_draw_cooldown_overlay(visual_center, pad)

	# 5. Fire flash / Stamina stall crimson pulse
	if _fire_pop > 0.0:
		var flash_col: Color = Color(1.0, 0.92, 0.45, _fire_pop * 0.55) if _fire_crit else Color(1.0, 0.98, 0.86, _fire_pop * 0.42)
		for c: Vector2i in occupied_offsets:
			var r := Rect2(
				Vector2(float(c.x) * cell_px + pad, float(c.y) * cell_px + pad),
				Vector2(cell_px - pad * 2.0, cell_px - pad * 2.0)
			)
			UiThemeV2.draw_rounded_box(self, r, flash_col, UiThemeV2.COL_CRIT_GOLD, 13.0, 3.0)

	if _stall_flash > 0.0:
		var stall_col := Color(0.92, 0.18, 0.16, 0.30 * _stall_flash)
		var stall_rim := Color(0.92, 0.18, 0.16, 0.95 * _stall_flash)
		for c: Vector2i in occupied_offsets:
			var r := Rect2(
				Vector2(float(c.x) * cell_px + pad, float(c.y) * cell_px + pad),
				Vector2(cell_px - pad * 2.0, cell_px - pad * 2.0)
			)
			UiThemeV2.draw_rounded_box(self, r, stall_col, stall_rim, 13.0, 3.2)

	# 6. Legendary sparkles + Fusion badge + Star level badge + Short Name
	if is_fusion:
		_draw_legendary_decorations(visual_center)

	_draw_star_level_badge()
	if show_name_tag:
		_draw_name_pill()

	# 7. Directional ★ Star-slot hints on outer edges
	if show_star_hints and not star_offsets_rotated.is_empty():
		_draw_star_hints()

	# 8. Floating "缺火候" bubble when stamina stalled
	if _stall_label_timer > 0.0:
		_draw_stall_bubble(visual_center)

	# Reset transform cleanly
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_dish_artwork(center: Vector2, is_fusion: bool) -> void:
	var min_dim: float = cell_px
	if is_fusion and _tex_primary != null and _tex_secondary == null:
		# Bespoke hand-painted legendary fusion sprite + radiant golden aura
		var halo_r: float = min_dim * (0.48 if (grid_span.x >= 2 or grid_span.y >= 2) else 0.42)
		draw_circle(center - Vector2(0.0, 2.0), halo_r, Color(1.0, 0.89, 0.44, 0.34))
		draw_circle(center - Vector2(0.0, 2.0), halo_r * 0.72, Color(1.0, 0.97, 0.82, 0.48))

		var scale_factor: float = 0.82
		if dish_def.shape_kind == V2Types.ShapeKind.L_3:
			scale_factor = 0.96
		elif grid_span.x >= 2 or grid_span.y >= 2:
			scale_factor = 0.92
		var icon_sz: float = min_dim * scale_factor
		var rect := Rect2(center - Vector2(icon_sz, icon_sz) * 0.5 - Vector2(0.0, 3.0), Vector2(icon_sz, icon_sz))
		draw_texture_rect(_tex_primary, rect, false, Color.WHITE)

		var sp_r: float = 6.5 + 1.8 * sin(_anim_time * 5.2)
		UiThemeV2.draw_sparkle(self, rect.position + Vector2(rect.size.x * 0.88, rect.size.y * 0.16), sp_r, Color(1.0, 0.96, 0.65, 0.95))
	elif is_fusion and _tex_primary != null and _tex_secondary != null:
		# Fallback dual-sprite composition if bespoke texture is unavailable
		var halo_r: float = min_dim * 0.44
		draw_circle(center, halo_r, Color(1.0, 0.89, 0.46, 0.38))
		draw_circle(center, halo_r * 0.72, Color(1.0, 0.97, 0.82, 0.50))

		var icon_sz: float = min_dim * (0.64 if grid_span.x == 1 and grid_span.y == 1 else (0.86 if dish_def.shape_kind == V2Types.ShapeKind.L_3 else 0.78))
		var sep: float = icon_sz * (0.30 if dish_def.shape_kind == V2Types.ShapeKind.L_3 else 0.24)
		var pos_a: Vector2 = center + Vector2(-sep, sep * 0.42)
		var pos_b: Vector2 = center + Vector2(sep, -sep * 0.48)

		var rect_b := Rect2(pos_b - Vector2(icon_sz, icon_sz) * 0.5, Vector2(icon_sz, icon_sz))
		draw_texture_rect(_tex_secondary, rect_b, false, Color(1.0, 1.0, 1.0, 0.96))

		var front_sz: float = icon_sz * 1.06
		var rect_a := Rect2(pos_a - Vector2(front_sz, front_sz) * 0.5, Vector2(front_sz, front_sz))
		draw_texture_rect(_tex_primary, rect_a, false, Color.WHITE)

		var sp_r: float = 8.0 + 2.0 * sin(_anim_time * 5.2)
		UiThemeV2.draw_sparkle(self, center, sp_r, Color(1.0, 0.96, 0.65, 0.95))
	elif _tex_primary != null:
		var scale_factor: float = 0.74
		if grid_span.x >= 2 or grid_span.y >= 2:
			scale_factor = 0.88
		var icon_sz: float = min_dim * scale_factor
		var rect := Rect2(center - Vector2(icon_sz, icon_sz) * 0.5 - Vector2(0.0, 4.0), Vector2(icon_sz, icon_sz))
		draw_texture_rect(_tex_primary, rect, false, Color.WHITE)


func _draw_cooldown_overlay(center: Vector2, pad: float) -> void:
	# Water-wave rising charge fill + subtle top highlight wave line
	var ratio: float = clampf(cooldown_ratio, 0.0, 1.0)
	var arch_col: Color = UiThemeV2.get_archetype_color(dish_def.archetype)
	var fill_col := Color(arch_col.r, arch_col.g, arch_col.b, 0.27)
	var wave_line_col := Color(1.0, 0.98, 0.88, 0.90)

	for c: Vector2i in occupied_offsets:
		var inner := Rect2(
			Vector2(float(c.x) * cell_px + pad + 2.0, float(c.y) * cell_px + pad + 2.0),
			Vector2(cell_px - (pad + 2.0) * 2.0, cell_px - (pad + 2.0) * 2.0)
		)
		var h: float = inner.size.y * ratio
		if h > 1.0:
			var y_top: float = inner.end.y - h
			draw_rect(Rect2(Vector2(inner.position.x, y_top), Vector2(inner.size.x, h)), fill_col, true)
			# Soft sinusoidal wave crest
			var pts := PackedVector2Array()
			var segs: int = 8
			for s: int in range(segs + 1):
				var t: float = float(s) / float(segs)
				var wx: float = inner.position.x + inner.size.x * t
				var wy: float = y_top + sin(t * TAU + _anim_time * 7.5) * 1.8
				pts.append(Vector2(wx, wy))
			draw_polyline(pts, wave_line_col, 2.0, true)

	# Radial pie-sweep ring centered on the dish so players immediately read exact CD progress
	var ring_r: float = minf(cell_px * 0.35, 31.0)
	var start_ang: float = -PI * 0.5
	var end_ang: float = start_ang + TAU * ratio
	draw_arc(center, ring_r, 0.0, TAU, 28, Color(0.294, 0.180, 0.125, 0.32), 4.6, true)
	if ratio > 0.01:
		var sweep_col: Color = UiThemeV2.COL_CRIT_GOLD if ratio >= 0.85 else Color(1.0, 0.97, 0.84, 0.96)
		draw_arc(center, ring_r, start_ang, end_ang, maxi(6, int(ratio * 28.0)), sweep_col, 3.8, true)
		# Leading bright comet dot on the radial sweep
		var tip: Vector2 = center + Vector2(cos(end_ang), sin(end_ang)) * ring_r
		draw_circle(tip, 4.0, UiThemeV2.COCOA_DARK)
		draw_circle(tip, 2.8, Color(1.0, 1.0, 0.94, 1.0))


func _draw_legendary_decorations(center: Vector2) -> void:
	var t: float = _anim_time * 3.2
	var s1: float = 5.5 + 2.2 * sin(t)
	var s2: float = 4.5 + 2.0 * cos(t * 1.3 + 1.0)
	UiThemeV2.draw_sparkle(self, center + Vector2(-cell_px * 0.32, -cell_px * 0.28), s1, UiThemeV2.RARITY_LEGEND_GLOW)
	UiThemeV2.draw_sparkle(self, center + Vector2(cell_px * 0.34, -cell_px * 0.22), s2, Color(1.0, 0.98, 0.85, 0.95))

	# Top-right mini "传说" golden pill
	var top_right_cell: Vector2i = occupied_offsets[0]
	for c: Vector2i in occupied_offsets:
		if c.x > top_right_cell.x or (c.x == top_right_cell.x and c.y < top_right_cell.y):
			top_right_cell = c
	var badge_rect := Rect2(
		Vector2(float(top_right_cell.x + 1) * cell_px - 36.0, float(top_right_cell.y) * cell_px + 4.0),
		Vector2(32.0, 16.0)
	)
	UiThemeV2.draw_rounded_box(self, badge_rect, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.COCOA_DARK, 7.0, 1.4)
	var f_bold: Font = UiThemeV2.get_font_bold()
	draw_string(
		f_bold,
		Vector2(badge_rect.position.x, badge_rect.position.y + 12.5),
		"传说",
		HORIZONTAL_ALIGNMENT_CENTER,
		badge_rect.size.x,
		10,
		UiThemeV2.CREAM_BG
	)


func _draw_star_level_badge() -> void:
	var star_lv: int = instance.star if instance != null else 1
	var anchor_cell: Vector2i = occupied_offsets[0]
	for c: Vector2i in occupied_offsets:
		if c.y < anchor_cell.y or (c.y == anchor_cell.y and c.x < anchor_cell.x):
			anchor_cell = c
	var base_x: float = float(anchor_cell.x) * cell_px + 12.0
	var base_y: float = float(anchor_cell.y) * cell_px + 13.0
	for i: int in range(star_lv):
		var sc := Vector2(base_x + float(i) * 11.5, base_y)
		UiThemeV2.draw_star(self, sc, 5.5, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 1.3)


func _draw_name_pill() -> void:
	var bottom_cell: Vector2i = occupied_offsets[0]
	for c: Vector2i in occupied_offsets:
		if c.y > bottom_cell.y or (c.y == bottom_cell.y and c.x < bottom_cell.x):
			bottom_cell = c
	# If 1x2 horizontal, span both columns for a nicer name pill
	var span_cols: int = 1
	if occupied_offsets.has(bottom_cell + Vector2i(1, 0)):
		span_cols = 2
	var pill_w: float = float(span_cols) * cell_px - 12.0
	var pill_h: float = 17.0
	var pill_x: float = float(bottom_cell.x) * cell_px + 6.0
	var pill_y: float = float(bottom_cell.y + 1) * cell_px - pill_h - 4.5
	var pill_rect := Rect2(Vector2(pill_x, pill_y), Vector2(pill_w, pill_h))
	var pill_bg: Color = Color(0.294, 0.180, 0.125, 0.84) if not dish_def.is_fusion else Color(0.420, 0.235, 0.075, 0.90)
	UiThemeV2.draw_rounded_box(self, pill_rect, pill_bg, Color(1.0, 0.93, 0.78, 0.55), 7.0, 1.0)

	var label_txt: String = dish_def.display_name
	var f_size: int = 11
	if span_cols == 1:
		if label_txt.length() >= 7:
			f_size = 9
		elif label_txt.length() == 6:
			f_size = 10
	var f_bold: Font = UiThemeV2.get_font_bold()
	draw_string(
		f_bold,
		Vector2(pill_rect.position.x + 1.0, pill_rect.position.y + 12.8),
		label_txt,
		HORIZONTAL_ALIGNMENT_CENTER,
		pill_rect.size.x - 2.0,
		f_size,
		UiThemeV2.CREAM_BG
	)


func _draw_star_hints() -> void:
	# Place each directional star indicator cleanly along the border pointing toward its target neighbor cell
	for i: int in range(star_offsets_rotated.size()):
		var target_cell: Vector2i = star_offsets_rotated[i]
		var nearest_own: Vector2i = occupied_offsets[0]
		var best_dist: int = 999
		for own: Vector2i in occupied_offsets:
			var d: int = absi(target_cell.x - own.x) + absi(target_cell.y - own.y)
			if d < best_dist:
				best_dist = d
				nearest_own = own
		var dir := Vector2(float(target_cell.x - nearest_own.x), float(target_cell.y - nearest_own.y))
		if dir.length_squared() < 0.01:
			continue
		var unit_dir: Vector2 = dir.normalized()
		var own_center := Vector2((float(nearest_own.x) + 0.5) * cell_px, (float(nearest_own.y) + 0.5) * cell_px)
		var star_pos: Vector2 = own_center + unit_dir * (cell_px * 0.44)
		var is_active: bool = (i < star_active_flags.size() and star_active_flags[i])
		var star_col: Color = UiThemeV2.COL_CRIT_GOLD if is_active else Color(1.0, 0.96, 0.88, 0.85)
		var r: float = 6.2 if is_active else 5.0
		if is_active:
			draw_circle(star_pos, r + 2.5, Color(1.0, 0.84, 0.24, 0.38))
		UiThemeV2.draw_star(self, star_pos, r, star_col, UiThemeV2.COCOA_DARK, is_active, 1.3)


func _draw_stall_bubble(center: Vector2) -> void:
	var alpha: float = clampf(_stall_label_timer * 1.4, 0.0, 1.0)
	var rise: float = (1.0 - _stall_label_timer) * 14.0
	var bw: float = 54.0
	var bh: float = 18.0
	var r := Rect2(Vector2(center.x - bw * 0.5, center.y - cell_px * 0.42 - rise), Vector2(bw, bh))
	UiThemeV2.draw_rounded_box(
		self,
		r,
		Color(0.88, 0.20, 0.18, 0.92 * alpha),
		Color(1.0, 0.94, 0.86, 0.9 * alpha),
		8.0,
		1.5
	)
	var f_bold: Font = UiThemeV2.get_font_bold()
	draw_string(
		f_bold,
		Vector2(r.position.x, r.position.y + 13.5),
		"缺火候",
		HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x,
		11,
		Color(1.0, 0.98, 0.92, alpha)
	)
