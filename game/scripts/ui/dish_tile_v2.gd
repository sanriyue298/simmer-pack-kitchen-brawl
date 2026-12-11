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
var relay_offsets_rotated: Array[Vector2i] = []

var cooldown_ratio: float = 0.0
var frost_ratio: float = 0.0
var battle_active: bool = false
var show_name_tag: bool = true
var show_star_hints: bool = true
var highlight_fusion_gold: bool = false
var is_selected: bool = false
var highlight_star_target: bool = false
var interactive: bool = true

# Live animation timers & spring physics
var _anim_time: float = 0.0
var _idle_redraw_accum: float = 0.0
var _fire_pop: float = 0.0
var _fire_crit: bool = false
var _stall_flash: float = 0.0
var _stall_label_timer: float = 0.0
var _tex_primary: Texture2D = null
var _tex_secondary: Texture2D = null
var _spring_scale: SpringDynamicsV2 = SpringDynamicsV2.new(6.8, 0.50, 1.35, 1.0, Vector2.ONE)
var _foil_mat: ShaderMaterial = null
var _drag_tilt: Vector2 = Vector2.ZERO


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
	relay_offsets_rotated.clear()
	if dish_def != null:
		var combined_stars: Array[Vector2i] = dish_def.star_offsets.duplicate()
		if instance != null:
			for ex_off: Vector2i in instance.extra_star_offsets:
				if not combined_stars.has(ex_off):
					combined_stars.append(ex_off)
		if not combined_stars.is_empty():
			star_offsets_rotated = V2Types.rotate_star_offsets(combined_stars, dish_def.shape_kind, rot)
			for _i: int in range(star_offsets_rotated.size()):
				star_active_flags.append(false)
		if not dish_def.relay_offsets.is_empty() and dish_def.relay_cd_boost > 0.0:
			relay_offsets_rotated = V2Types.rotate_star_offsets(dish_def.relay_offsets, dish_def.shape_kind, rot)

	_load_textures()
	_refresh_foil_material()
	queue_redraw()


func _refresh_foil_material() -> void:
	if dish_def == null:
		material = null
		_foil_mat = null
		return
	var star_lv: int = instance.star if instance != null else 1
	var is_leg: bool = (dish_def.is_fusion or dish_def.rarity == V2Types.Rarity.LEGENDARY)
	var want_foil: bool = (is_leg or star_lv >= 2 or highlight_fusion_gold or _drag_tilt.length_squared() > 0.0004)
	if not want_foil:
		material = null
		_foil_mat = null
		return
	var strength: float = 0.82 if is_leg else (0.58 if star_lv >= 3 else (0.44 if star_lv == 2 else (0.38 if highlight_fusion_gold else 0.22)))
	var tint: Color = Color(1.0, 0.86, 0.36, 1.0) if (is_leg or star_lv >= 2) else Color(1.0, 0.92, 0.55, 1.0)
	if _foil_mat == null:
		var uid_seed: float = float((instance.uid * 37) % 628) * 0.01 if instance != null else 0.0
		_foil_mat = UiThemeV2.create_foil_material(strength, tint, uid_seed)
		material = _foil_mat
	else:
		_foil_mat.set_shader_parameter("foil_strength", strength)
		_foil_mat.set_shader_parameter("foil_tint", tint)
	if _foil_mat != null:
		_foil_mat.set_shader_parameter("tilt_x", clampf(_drag_tilt.x, -1.0, 1.0))
		_foil_mat.set_shader_parameter("tilt_y", clampf(_drag_tilt.y, -1.0, 1.0))


func set_foil_tilt(tx: float, ty: float) -> void:
	_drag_tilt = Vector2(clampf(tx, -1.0, 1.0), clampf(ty, -1.0, 1.0))
	if _foil_mat == null and _drag_tilt.length_squared() > 0.0004:
		_refresh_foil_material()
	elif _foil_mat != null:
		_foil_mat.set_shader_parameter("tilt_x", _drag_tilt.x)
		_foil_mat.set_shader_parameter("tilt_y", _drag_tilt.y)


func play_drop_bounce(strength: float = 1.0) -> void:
	var s: float = clampf(strength, 0.3, 1.8)
	_spring_scale.reset_v2(Vector2(1.0 + 0.11 * s, 1.0 - 0.10 * s))
	_spring_scale.impulse_v2(Vector2(-2.2 * s, 2.4 * s))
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
		frost_ratio = 0.0
		_fire_pop = 0.0
		_stall_flash = 0.0
		_stall_label_timer = 0.0
	queue_redraw()


func set_cooldown_ratio(ratio: float) -> void:
	cooldown_ratio = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func set_frost_ratio(ratio: float) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if not is_equal_approx(frost_ratio, clamped):
		frost_ratio = clamped
		queue_redraw()


func trigger_fire(is_crit: bool = false) -> void:
	_fire_pop = 1.0
	_fire_crit = is_crit
	var k: float = 1.35 if is_crit else 0.85
	_spring_scale.impulse_v2(Vector2(1.9 * k, -1.5 * k))
	queue_redraw()


func trigger_stamina_stall() -> void:
	_stall_flash = 1.0
	_stall_label_timer = 0.95
	queue_redraw()


func get_launch_global_pos() -> Vector2:
	return global_position + _compute_visual_center()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_anim_time += delta
	var urgent_redraw: bool = false

	if _fire_pop > 0.0:
		_fire_pop = maxf(0.0, _fire_pop - delta * 3.6)
		urgent_redraw = true
	if _stall_flash > 0.0:
		_stall_flash = maxf(0.0, _stall_flash - delta * 2.4)
		urgent_redraw = true
	if _stall_label_timer > 0.0:
		_stall_label_timer = maxf(0.0, _stall_label_timer - delta)
		urgent_redraw = true
	if not _spring_scale.is_settled_v2(Vector2.ONE, 0.002, 0.015):
		_spring_scale.step_v2(delta, Vector2.ONE)
		urgent_redraw = true
	else:
		_spring_scale.reset_v2(Vector2.ONE)

	if urgent_redraw or battle_active:
		queue_redraw()
		return

	var is_leg: bool = (dish_def != null and (dish_def.is_fusion or dish_def.rarity == V2Types.Rarity.LEGENDARY))
	if is_leg or highlight_fusion_gold or is_selected or highlight_star_target:
		_idle_redraw_accum += delta
		if _idle_redraw_accum >= 0.055:
			_idle_redraw_accum = 0.0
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


func _is_rect_shape() -> bool:
	return occupied_offsets.size() == (grid_span.x * grid_span.y) and occupied_offsets.size() > 0


func _get_shape_rects(pad: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if occupied_offsets.is_empty():
		return out
	if _is_rect_shape():
		out.append(Rect2(
			Vector2(pad, pad),
			Vector2(float(grid_span.x) * cell_px - pad * 2.0, float(grid_span.y) * cell_px - pad * 2.0)
		))
		return out
	# L-shape (3 cells): decompose into 2 clean overlapping rectangular arms so zero pinched seams appear!
	var min_x_row: Dictionary = {}
	var max_x_row: Dictionary = {}
	for c: Vector2i in occupied_offsets:
		if not min_x_row.has(c.y):
			min_x_row[c.y] = c.x
			max_x_row[c.y] = c.x
		else:
			min_x_row[c.y] = mini(int(min_x_row[c.y]), c.x)
			max_x_row[c.y] = maxi(int(max_x_row[c.y]), c.x)
	var row_keys: Array = min_x_row.keys()
	for rk: Variant in row_keys:
		var ry: int = int(rk)
		var x0: int = int(min_x_row[ry])
		var x1: int = int(max_x_row[ry])
		if x1 > x0:
			out.append(Rect2(
				Vector2(float(x0) * cell_px + pad, float(ry) * cell_px + pad),
				Vector2(float(x1 - x0 + 1) * cell_px - pad * 2.0, cell_px - pad * 2.0)
			))
	# Vertical 2-cell arm
	var min_y_col: Dictionary = {}
	var max_y_col: Dictionary = {}
	for c2: Vector2i in occupied_offsets:
		if not min_y_col.has(c2.x):
			min_y_col[c2.x] = c2.y
			max_y_col[c2.x] = c2.y
		else:
			min_y_col[c2.x] = mini(int(min_y_col[c2.x]), c2.y)
			max_y_col[c2.x] = maxi(int(max_y_col[c2.x]), c2.y)
	for ck: Variant in min_y_col.keys():
		var cx: int = int(ck)
		var y0: int = int(min_y_col[cx])
		var y1: int = int(max_y_col[cx])
		if y1 > y0:
			out.append(Rect2(
				Vector2(float(cx) * cell_px + pad, float(y0) * cell_px + pad),
				Vector2(cell_px - pad * 2.0, float(y1 - y0 + 1) * cell_px - pad * 2.0)
			))
	if out.is_empty():
		for c3: Vector2i in occupied_offsets:
			out.append(Rect2(
				Vector2(float(c3.x) * cell_px + pad, float(c3.y) * cell_px + pad),
				Vector2(cell_px - pad * 2.0, cell_px - pad * 2.0)
			))
	return out


func _draw() -> void:
	if dish_def == null:
		return

	var visual_center: Vector2 = _compute_visual_center()
	var shake_x: float = sin(_stall_flash * 26.0) * 4.5 * _stall_flash
	var pop_scale: float = 1.0 + sin(_fire_pop * PI) * (0.14 if _fire_crit else 0.09)
	var sp_v: Vector2 = _spring_scale.value_v2
	var total_scale := Vector2(
		clampf(sp_v.x * pop_scale, 0.78, 1.28),
		clampf(sp_v.y * pop_scale, 0.78, 1.28)
	)
	var draw_offset := Vector2(shake_x, 0.0)

	# Apply squash/pop spring transform around visual_center
	draw_set_transform(
		visual_center + draw_offset - Vector2(visual_center.x * total_scale.x, visual_center.y * total_scale.y),
		0.0,
		total_scale
	)

	var is_fusion: bool = dish_def.is_fusion
	var rarity: int = dish_def.rarity
	var bg_col: Color = UiThemeV2.get_rarity_bg(rarity)
	var border_col: Color = UiThemeV2.get_rarity_border(rarity)
	var arch_col: Color = UiThemeV2.get_archetype_color(dish_def.archetype)
	var pad: float = 2.8
	var shape_rects: Array[Rect2] = _get_shape_rects(pad)
	var is_single_rect: bool = (shape_rects.size() == 1)

	# 1. Soft drop shadow + 3D tactile bottom lip + Legendary/Selection outer aura
	for r: Rect2 in shape_rects:
		var sh := Rect2(r.position + Vector2(0.0, 3.8), r.size)
		UiThemeV2.draw_rounded_box(self, sh, Color(0.24, 0.14, 0.08, 0.26), Color(0, 0, 0, 0), 13.0, 0.0)
		if is_fusion or highlight_fusion_gold:
			var pulse: float = 0.45 + 0.35 * sin(_anim_time * 4.2)
			UiThemeV2.draw_rounded_box(
				self, r.grow(2.6),
				Color(1.0, 0.85, 0.25, 0.20 * pulse),
				Color(1.0, 0.80, 0.18, 0.88 * pulse),
				15.0, 2.5
			)
		elif is_selected:
			var sp: float = 0.72 + 0.28 * sin(_anim_time * 6.0)
			UiThemeV2.draw_rounded_box(
				self, r.grow(3.0),
				Color(1.0, 0.94, 0.65, 0.22 * sp),
				Color(1.0, 0.76, 0.16, 0.96 * sp),
				15.0, 3.0
			)
		elif highlight_star_target:
			var tp: float = 0.60 + 0.40 * sin(_anim_time * 5.2)
			UiThemeV2.draw_rounded_box(
				self, r.grow(2.2),
				Color(1.0, 0.92, 0.45, 0.16 * tp),
				Color(1.0, 0.82, 0.22, 0.88 * tp),
				14.0, 2.4
			)

	# 2. Seamless Unified Shape Body (zero pinched notches or middle split seams!)
	var bw: float = 3.0 if is_fusion else 2.2
	if is_single_rect:
		var ur: Rect2 = shape_rects[0]
		# 3D bottom lip for tactile wooden/clay piece feel
		var lip_r := Rect2(ur.position + Vector2(0.0, 2.5), ur.size)
		UiThemeV2.draw_rounded_box(self, lip_r, border_col.darkened(0.22), Color(0, 0, 0, 0), 13.0, 0.0)
		# Main unified body
		UiThemeV2.draw_rounded_box(self, ur, bg_col, border_col, 13.0, bw)
		# Subtle top creamy highlight stripe for depth
		var hi_r := Rect2(Vector2(ur.position.x + 8.0, ur.position.y + 3.0), Vector2(ur.size.x - 16.0, 4.5))
		UiThemeV2.draw_rounded_box(self, hi_r, Color(1.0, 1.0, 1.0, 0.55), Color(0, 0, 0, 0), 3.0, 0.0)
		# Unified inner legendary gilded frame (one continuous rectangle — zero center split line!)
		if is_fusion:
			var inner_u := ur.grow(-4.0)
			UiThemeV2.draw_rounded_box(self, inner_u, Color(1.0, 0.94, 0.65, 0.16), UiThemeV2.RARITY_LEGEND_GLOW, 9.5, 1.6)
		# Full-width top archetype accent bar
		var bar_w: float = maxf(18.0, ur.size.x - 24.0)
		var strip_r := Rect2(Vector2(ur.position.x + 12.0, ur.position.y + 2.2), Vector2(bar_w, 3.6))
		UiThemeV2.draw_rounded_box(self, strip_r, Color(arch_col.r, arch_col.g, arch_col.b, 0.68), Color(0, 0, 0, 0), 2.0, 0.0)
	else:
		# L-shape: draw outer borders first, then unified interior fills so zero internal seam line appears!
		for r_b: Rect2 in shape_rects:
			var lip_l := Rect2(r_b.position + Vector2(0.0, 2.5), r_b.size)
			UiThemeV2.draw_rounded_box(self, lip_l, border_col.darkened(0.22), Color(0, 0, 0, 0), 13.0, 0.0)
		for r_o: Rect2 in shape_rects:
			UiThemeV2.draw_rounded_box(self, r_o, border_col, border_col, 13.0, bw)
		for r_i: Rect2 in shape_rects:
			UiThemeV2.draw_rounded_box(self, r_i.grow(-bw), bg_col, Color(0, 0, 0, 0), 10.5, 0.0)
		if is_fusion:
			for r_g: Rect2 in shape_rects:
				UiThemeV2.draw_rounded_box(self, r_g.grow(-5.5), Color(1.0, 0.94, 0.65, 0.16), Color(0, 0, 0, 0), 8.5, 0.0)

	# 3. Dish art (Single sprite OR Legendary Dual-Sprite Overlay!)
	_draw_dish_artwork(visual_center, is_fusion)

	# 4. Live Battle Cooldown Wave + Radial Sweep
	if battle_active:
		_draw_cooldown_overlay(visual_center, pad)

	# 5. Fire flash / Stamina stall crimson pulse (unified across shape_rects!)
	if _fire_pop > 0.0:
		var flash_col: Color = Color(1.0, 0.92, 0.45, _fire_pop * 0.55) if _fire_crit else Color(1.0, 0.98, 0.86, _fire_pop * 0.42)
		for r_f: Rect2 in shape_rects:
			UiThemeV2.draw_rounded_box(self, r_f, flash_col, UiThemeV2.COL_CRIT_GOLD, 13.0, 3.0)

	if _stall_flash > 0.0:
		var stall_col := Color(0.92, 0.18, 0.16, 0.30 * _stall_flash)
		var stall_rim := Color(0.92, 0.18, 0.16, 0.95 * _stall_flash)
		for r_s: Rect2 in shape_rects:
			UiThemeV2.draw_rounded_box(self, r_s, stall_col, stall_rim, 13.0, 3.2)

	# 5b. Boss Frost Overlay when frozen by Boss skill (picky_chill)
	if frost_ratio > 0.01:
		for r_fr: Rect2 in shape_rects:
			UiThemeV2.draw_rounded_box(self, r_fr, Color(0.42, 0.84, 1.0, 0.34), Color(0.28, 0.72, 0.96, 0.95), 13.0, 3.0)
		UiThemeV2.draw_status_icon(self, "chill", visual_center - Vector2(0.0, 8.0), 11.0)

	# 6. Legendary sparkles + Fusion badge + Star level badge + Short Name
	if is_fusion:
		_draw_legendary_decorations(visual_center)

	_draw_star_level_badge()
	_draw_garnish_badges()
	if show_name_tag:
		_draw_name_pill()

	# 7. Directional ★ Star-slot & Wok-Hei Relay hints on outer edges
	if show_star_hints and not star_offsets_rotated.is_empty():
		_draw_star_hints()
	if show_star_hints and not relay_offsets_rotated.is_empty():
		_draw_relay_edge_hints()

	# 8. Floating "缺火候" bubble when stamina stalled
	if _stall_label_timer > 0.0:
		_draw_stall_bubble(visual_center)

	# Reset transform cleanly
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_dish_artwork(center: Vector2, is_fusion: bool) -> void:
	var min_dim: float = cell_px
	var is_wide: bool = (grid_span.x >= 2 or grid_span.y >= 2)
	if is_fusion and _tex_primary != null and _tex_secondary == null:
		var halo_r: float = min_dim * (0.56 if is_wide else 0.44)
		draw_circle(center - Vector2(0.0, 2.0), halo_r, Color(1.0, 0.89, 0.44, 0.36))
		draw_circle(center - Vector2(0.0, 2.0), halo_r * 0.72, Color(1.0, 0.97, 0.82, 0.50))

		var scale_factor: float = 0.84
		if dish_def.shape_kind == V2Types.ShapeKind.L_3:
			scale_factor = 1.02
		elif is_wide:
			scale_factor = 0.98
		var icon_sz: float = min_dim * scale_factor
		var rect := Rect2(center - Vector2(icon_sz, icon_sz) * 0.5 - Vector2(0.0, 3.0), Vector2(icon_sz, icon_sz))
		draw_texture_rect(_tex_primary, rect, false, Color.WHITE)

		var sp_r: float = 6.5 + 1.8 * sin(_anim_time * 5.2)
		UiThemeV2.draw_sparkle(self, rect.position + Vector2(rect.size.x * 0.88, rect.size.y * 0.16), sp_r, Color(1.0, 0.96, 0.65, 0.95))
	elif is_fusion and _tex_primary != null and _tex_secondary != null:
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
		if is_wide:
			draw_circle(center - Vector2(0.0, 2.0), min_dim * 0.44, Color(1.0, 0.96, 0.88, 0.46))
		var scale_factor: float = 0.78
		if is_wide:
			scale_factor = 0.96
		var icon_sz: float = min_dim * scale_factor
		var rect := Rect2(center - Vector2(icon_sz, icon_sz) * 0.5 - Vector2(0.0, 4.0), Vector2(icon_sz, icon_sz))
		draw_texture_rect(_tex_primary, rect, false, Color.WHITE)


func _draw_cooldown_overlay(center: Vector2, pad: float) -> void:
	# Seamless water-wave rising charge fill across unified shape rects
	var ratio: float = clampf(cooldown_ratio, 0.0, 1.0)
	var arch_col: Color = UiThemeV2.get_archetype_color(dish_def.archetype)
	var fill_col := Color(arch_col.r, arch_col.g, arch_col.b, 0.27)
	var wave_line_col := Color(1.0, 0.98, 0.88, 0.90)

	for inner: Rect2 in _get_shape_rects(pad + 2.0):
		var h: float = inner.size.y * ratio
		if h > 1.0:
			var y_top: float = inner.end.y - h
			draw_rect(Rect2(Vector2(inner.position.x, y_top), Vector2(inner.size.x, h)), fill_col, true)
			var pts := PackedVector2Array()
			var segs: int = 10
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
	var star_lv: int = clampi(instance.star if instance != null else 1, 1, V2Types.MAX_STAR)
	var anchor_cell: Vector2i = occupied_offsets[0]
	for c: Vector2i in occupied_offsets:
		if c.y < anchor_cell.y or (c.y == anchor_cell.y and c.x < anchor_cell.x):
			anchor_cell = c
	var step_x: float = 11.5
	var pill_w: float = 10.0 + float(star_lv) * step_x
	var pill_h: float = 17.5
	var px: float = float(anchor_cell.x) * cell_px + 5.0
	var py: float = float(anchor_cell.y) * cell_px + 5.0
	var pill_r := Rect2(Vector2(px, py), Vector2(pill_w, pill_h))

	# Distinct tiered pill backing so upgrade stars NEVER confuse with edge synergy stars!
	var pill_bg: Color = Color(0.36, 0.24, 0.16, 0.90) # 1-star warm cocoa
	var pill_rim: Color = Color(0.86, 0.72, 0.52, 0.95)
	var star_col: Color = Color(1.0, 0.88, 0.45, 1.0)
	if star_lv == 2:
		pill_bg = Color(0.76, 0.42, 0.08, 0.96) # 2-star gleaming amber gold
		pill_rim = Color(1.0, 0.90, 0.42, 1.0)
		star_col = Color(1.0, 0.95, 0.58, 1.0)
	elif star_lv >= 3:
		pill_bg = Color(0.62, 0.16, 0.42, 0.96) # 3-star royal magenta-gold crown
		pill_rim = UiThemeV2.COL_CRIT_GOLD
		star_col = UiThemeV2.COL_CRIT_GOLD

	UiThemeV2.draw_rounded_box(self, pill_r, pill_bg, pill_rim, 8.5, 1.5)
	var start_x: float = pill_r.position.x + 10.5
	var cy: float = pill_r.position.y + pill_h * 0.5
	for i: int in range(star_lv):
		var sc := Vector2(start_x + float(i) * step_x, cy)
		UiThemeV2.draw_star(self, sc, 5.2, star_col, UiThemeV2.COCOA_DARK, true, 1.0)


func _draw_garnish_badges() -> void:
	if instance == null or instance.garnishes.is_empty() or catalog == null:
		return
	var top_right_cell: Vector2i = occupied_offsets[0]
	for c: Vector2i in occupied_offsets:
		if c.x > top_right_cell.x or (c.x == top_right_cell.x and c.y < top_right_cell.y):
			top_right_cell = c
	var f_bold: Font = UiThemeV2.get_font_bold()
	var y_off: float = 22.0 if (dish_def != null and dish_def.is_fusion) else 5.0
	var bx_right: float = float(top_right_cell.x + 1) * cell_px - 5.0
	var by_top: float = float(top_right_cell.y) * cell_px + y_off
	for i: int in range(mini(2, instance.garnishes.size())):
		var gid: String = instance.garnishes[i]
		var gdef: V2Types.GarnishDef = catalog.get_garnish(gid)
		var tag_txt: String = gdef.short_tag if gdef != null else "调"
		var acc_c: Color = UiThemeV2.get_accent_color(gdef.accent_key) if gdef != null else UiThemeV2.COL_FORTUNE
		var r_sz: float = 17.0
		var rx: float = bx_right - r_sz - float(i) * (r_sz + 2.5)
		var br := Rect2(Vector2(rx, by_top), Vector2(r_sz, r_sz))
		UiThemeV2.draw_rounded_box(self, br, acc_c, UiThemeV2.COCOA_DARK, 8.5, 1.4)
		draw_string(f_bold, Vector2(br.position.x, br.position.y + 12.5), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 10, UiThemeV2.CREAM_BG)


func _draw_relay_edge_hints() -> void:
	for target_cell: Vector2i in relay_offsets_rotated:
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
		var u: Vector2 = dir.normalized()
		var perp := Vector2(-u.y, u.x)
		var own_center := Vector2((float(nearest_own.x) + 0.5) * cell_px, (float(nearest_own.y) + 0.5) * cell_px)
		var tip: Vector2 = own_center + u * (cell_px * 0.47)
		var base: Vector2 = tip - u * 8.0
		var tri := PackedVector2Array([tip, base + perp * 5.2, base - perp * 5.2])
		draw_colored_polygon(tri, Color(1.0, 0.78, 0.16, 0.96))
		var poly := PackedVector2Array([tip, base + perp * 5.2, base - perp * 5.2, tip])
		draw_polyline(poly, UiThemeV2.COCOA_DARK, 1.3, true)


func _draw_name_pill() -> void:
	var bottom_cell: Vector2i = occupied_offsets[0]
	for c: Vector2i in occupied_offsets:
		if c.y > bottom_cell.y or (c.y == bottom_cell.y and c.x < bottom_cell.x):
			bottom_cell = c
	# If 1x2 horizontal, span both columns for a nicer name pill
	var span_cols: int = 1
	if occupied_offsets.has(bottom_cell + Vector2i(1, 0)):
		span_cols = 2
	var label_txt: String = dish_def.display_name
	var f_size: int = 11
	var margin_x: float = 6.0
	if span_cols == 1:
		if label_txt.length() >= 7:
			f_size = 8
			margin_x = 2.0
		elif label_txt.length() == 6:
			f_size = 9
			margin_x = 3.0
	var pill_w: float = float(span_cols) * cell_px - margin_x * 2.0
	var pill_h: float = 17.0
	var pill_x: float = float(bottom_cell.x) * cell_px + margin_x
	var pill_y: float = float(bottom_cell.y + 1) * cell_px - pill_h - 4.5
	var pill_rect := Rect2(Vector2(pill_x, pill_y), Vector2(pill_w, pill_h))
	var pill_bg: Color = Color(0.294, 0.180, 0.125, 0.84) if not dish_def.is_fusion else Color(0.420, 0.235, 0.075, 0.90)
	UiThemeV2.draw_rounded_box(self, pill_rect, pill_bg, Color(1.0, 0.93, 0.78, 0.55), 7.0, 1.0)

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
