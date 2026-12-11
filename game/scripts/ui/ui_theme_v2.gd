class_name UiThemeV2
extends RefCounted

# Warm storybook bakery palette (aligned with #4B2E20 warm cocoa lineart)
const COCOA_DARK: Color = Color(0.294, 0.180, 0.125, 1.0) # #4B2E20
const COCOA_MID: Color = Color(0.455, 0.306, 0.220, 1.0) # #744E38
const COCOA_SOFT: Color = Color(0.620, 0.455, 0.345, 1.0)
const CREAM_BG: Color = Color(1.0, 0.973, 0.933, 1.0) # #FFF8EE
const CREAM_CARD: Color = Color(0.996, 0.949, 0.875, 1.0) # #FEF2DF
const CREAM_WARM: Color = Color(0.976, 0.902, 0.788, 1.0)
const WOOD_LIGHT: Color = Color(0.914, 0.788, 0.608, 1.0)
const WOOD_MID: Color = Color(0.788, 0.588, 0.376, 1.0)
const WOOD_DARK: Color = Color(0.553, 0.357, 0.204, 1.0)

const SHADOW_SOFT: Color = Color(0.294, 0.180, 0.125, 0.20)
const SHADOW_DEEP: Color = Color(0.220, 0.125, 0.080, 0.34)

# Archetype colors
const COL_BAKERY: Color = Color(0.918, 0.498, 0.216, 1.0) # Caramel orange
const COL_DESSERT: Color = Color(0.902, 0.412, 0.565, 1.0) # Strawberry pink
const COL_SPICE: Color = Color(0.847, 0.275, 0.220, 1.0) # Chili red
const COL_FORTUNE: Color = Color(0.898, 0.651, 0.125, 1.0) # Lucky gold

# Rarity colors
const RARITY_COMMON_BG: Color = Color(0.996, 0.953, 0.886, 1.0)
const RARITY_COMMON_BORDER: Color = Color(0.647, 0.498, 0.380, 1.0)
const RARITY_RARE_BG: Color = Color(0.922, 0.969, 1.0, 1.0)
const RARITY_RARE_BORDER: Color = Color(0.286, 0.596, 0.851, 1.0)
const RARITY_EPIC_BG: Color = Color(0.965, 0.925, 1.0, 1.0)
const RARITY_EPIC_BORDER: Color = Color(0.620, 0.341, 0.835, 1.0)
const RARITY_LEGEND_BG: Color = Color(1.0, 0.961, 0.820, 1.0)
const RARITY_LEGEND_BORDER: Color = Color(0.957, 0.690, 0.118, 1.0)
const RARITY_LEGEND_GLOW: Color = Color(1.0, 0.847, 0.278, 1.0)

# Combat & status colors
const COL_HP_BAR: Color = Color(0.910, 0.345, 0.333, 1.0)
const COL_HP_BAR_HI: Color = Color(0.980, 0.502, 0.439, 1.0)
const COL_SHIELD: Color = Color(0.294, 0.659, 0.910, 1.0)
const COL_HUNGER: Color = Color(0.961, 0.635, 0.200, 1.0)
const COL_HUNGER_HI: Color = Color(1.0, 0.788, 0.322, 1.0)
const COL_STAMINA: Color = Color(0.965, 0.525, 0.180, 1.0)
const COL_STAMINA_LOW: Color = Color(0.878, 0.243, 0.220, 1.0)
const COL_DANGER: Color = Color(0.875, 0.235, 0.220, 1.0)
const COL_SUCCESS: Color = Color(0.267, 0.686, 0.420, 1.0)
const COL_CRIT_GOLD: Color = Color(1.0, 0.835, 0.188, 1.0)
const COL_CRIT_RED: Color = Color(0.945, 0.239, 0.165, 1.0)

const COL_STATUS_HEAT: Color = Color(0.949, 0.427, 0.129, 1.0)
const COL_STATUS_SWEET: Color = Color(0.945, 0.690, 0.157, 1.0)
const COL_STATUS_SPICE: Color = Color(0.851, 0.231, 0.188, 1.0)
const COL_STATUS_LUCK: Color = Color(0.247, 0.702, 0.408, 1.0)
const COL_STATUS_CHILL: Color = Color(0.282, 0.694, 0.859, 1.0)
const COL_STATUS_GOLD: Color = Color(0.890, 0.635, 0.102, 1.0)

const FONT_BODY_REG_PATH: String = "res://assets/fonts/SimmerBody-Medium.otf"
const FONT_BODY_BOLD_PATH: String = "res://assets/fonts/SimmerBody-Bold.otf"
const FONT_DISPLAY_PATH: String = "res://assets/fonts/SimmerDisplay-Heavy.ttf"

const TEX_PAPER_PATH: String = "res://assets/textures/tex_paper_grain.png"
const TEX_WOOD_PATH: String = "res://assets/textures/tex_wood_grain.png"
const TEX_GINGHAM_PATH: String = "res://assets/textures/tex_gingham_cloth.png"
const TEX_VIGNETTE_PATH: String = "res://assets/textures/tex_warm_vignette.png"
const SHADER_FOIL_CARD_PATH: String = "res://assets/shaders/foil_card_2d.gdshader"

static var _font_regular: Font = null
static var _font_bold: Font = null
static var _font_display: Font = null
static var _sys_fallback_reg: SystemFont = null
static var _sys_fallback_bold: SystemFont = null
static var _app_theme: Theme = null
static var _tex_cache: Dictionary = {} # String -> Texture2D
static var _rounded_box_cache: Dictionary = {} # String -> StyleBoxFlat
static var _foil_shader: Shader = null


static func _make_system_fallback(weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"Noto Sans CJK SC",
		"Noto Sans SC",
		"MiSans",
		"HarmonyOS Sans SC",
		"PingFang SC",
		"Microsoft YaHei UI",
		"Microsoft YaHei",
		"Droid Sans Fallback",
		"SimHei",
	])
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f


static func _load_embedded_font(path: String, fallback_list: Array[Font]) -> Font:
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		var ff: FontFile = res as FontFile
		if ff != null:
			var fv := FontVariation.new()
			fv.base_font = ff
			fv.fallbacks = fallback_list
			return fv
	return fallback_list[0] if not fallback_list.is_empty() else _make_system_fallback(500)


static func get_font_regular() -> Font:
	if _font_regular == null:
		if _sys_fallback_reg == null:
			_sys_fallback_reg = _make_system_fallback(500)
		var fbs: Array[Font] = [_sys_fallback_reg]
		_font_regular = _load_embedded_font(FONT_BODY_REG_PATH, fbs)
	return _font_regular


static func get_font_bold() -> Font:
	if _font_bold == null:
		if _sys_fallback_bold == null:
			_sys_fallback_bold = _make_system_fallback(700)
		var fbs: Array[Font] = [_sys_fallback_bold]
		_font_bold = _load_embedded_font(FONT_BODY_BOLD_PATH, fbs)
	return _font_bold


static func get_font_display() -> Font:
	if _font_display == null:
		var bold_f: Font = get_font_bold()
		if _sys_fallback_bold == null:
			_sys_fallback_bold = _make_system_fallback(800)
		var fbs: Array[Font] = [bold_f, _sys_fallback_bold]
		_font_display = _load_embedded_font(FONT_DISPLAY_PATH, fbs)
	return _font_display


static func load_foil_shader() -> Shader:
	if _foil_shader == null and ResourceLoader.exists(SHADER_FOIL_CARD_PATH):
		var res: Resource = ResourceLoader.load(SHADER_FOIL_CARD_PATH)
		_foil_shader = res as Shader
	return _foil_shader


static func create_foil_material(strength: float = 0.72, tint: Color = Color(1.0, 0.87, 0.42, 1.0), time_offset: float = 0.0) -> ShaderMaterial:
	var sh: Shader = load_foil_shader()
	if sh == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("foil_strength", clampf(strength, 0.0, 1.0))
	mat.set_shader_parameter("foil_tint", tint)
	mat.set_shader_parameter("time_offset", time_offset)
	return mat


static func draw_tiled_texture(
	canvas: CanvasItem,
	rect: Rect2,
	tex_path: String,
	tint: Color = Color(1.0, 1.0, 1.0, 1.0)
) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0 or tint.a <= 0.004:
		return
	var tex: Texture2D = load_texture_cached(tex_path)
	if tex == null:
		return
	var tw: float = maxf(16.0, float(tex.get_width()))
	var th: float = maxf(16.0, float(tex.get_height()))
	var y: float = rect.position.y
	var end_x: float = rect.end.x
	var end_y: float = rect.end.y
	while y < end_y - 0.5:
		var sh: float = minf(th, end_y - y)
		var x: float = rect.position.x
		while x < end_x - 0.5:
			var sw: float = minf(tw, end_x - x)
			canvas.draw_texture_rect_region(tex, Rect2(Vector2(x, y), Vector2(sw, sh)), Rect2(Vector2.ZERO, Vector2(sw, sh)), tint)
			x += tw
		y += th


static func draw_vignette_overlay(canvas: CanvasItem, rect: Rect2, alpha: float = 0.55) -> void:
	if alpha <= 0.005:
		return
	var tex: Texture2D = load_texture_cached(TEX_VIGNETTE_PATH)
	if tex != null:
		canvas.draw_texture_rect(tex, rect, false, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))


static func get_theme() -> Theme:
	if _app_theme != null:
		return _app_theme
	var t := Theme.new()
	var f_reg: Font = get_font_regular()
	var f_bold: Font = get_font_bold()
	t.default_font = f_reg
	t.default_font_size = 18

	t.set_color("font_color", "Label", COCOA_DARK)
	t.set_font("font", "Label", f_reg)

	t.set_font("font", "Button", f_bold)
	t.set_font_size("font_size", "Button", 18)
	t.set_color("font_color", "Button", COCOA_DARK)
	t.set_color("font_hover_color", "Button", COCOA_DARK)
	t.set_color("font_pressed_color", "Button", COCOA_DARK)
	t.set_color("font_disabled_color", "Button", COCOA_SOFT)

	t.set_stylebox("normal", "Button", make_button_style(CREAM_CARD, COCOA_DARK, 12, 2))
	t.set_stylebox("hover", "Button", make_button_style(Color(1.0, 0.975, 0.925, 1.0), COCOA_DARK, 12, 2))
	t.set_stylebox("pressed", "Button", make_button_style(CREAM_WARM, COCOA_DARK, 12, 2))
	t.set_stylebox("disabled", "Button", make_button_style(Color(0.92, 0.87, 0.80, 0.8), COCOA_SOFT, 12, 2))

	_app_theme = t
	return _app_theme


static func load_texture_cached(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	var tex: Texture2D = res as Texture2D
	if tex != null:
		_tex_cache[path] = tex
	return tex


static func make_panel_style(
	bg_color: Color,
	border_color: Color = COCOA_DARK,
	radius: int = 14,
	border_w: int = 2,
	shadow_size: int = 0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	if shadow_size > 0:
		sb.shadow_color = SHADOW_SOFT
		sb.shadow_size = shadow_size
		sb.shadow_offset = Vector2(0.0, 2.0)
	return sb


static func make_button_style(
	bg_color: Color,
	border_color: Color = COCOA_DARK,
	radius: int = 12,
	border_w: int = 2,
	pressed: bool = false
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	# Tactile 3D clay/cookie bottom lip that physically depresses on press!
	sb.border_width_bottom = border_w if pressed else (border_w + 3)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = SHADOW_SOFT
	sb.shadow_size = 1 if pressed else 4
	sb.shadow_offset = Vector2(0.0, 1.0 if pressed else 2.5)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0 if pressed else 5.0
	sb.content_margin_bottom = 4.0 if pressed else 7.0
	return sb


static func style_action_button(btn: Button, bg: Color, hover_bg: Color, text_col: Color = CREAM_BG) -> void:
	if btn == null:
		return
	btn.add_theme_font_override("font", get_font_bold())
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_stylebox_override("normal", make_button_style(bg, COCOA_DARK, 14, 2, false))
	btn.add_theme_stylebox_override("hover", make_button_style(hover_bg, COCOA_DARK, 14, 2, false))
	btn.add_theme_stylebox_override("pressed", make_button_style(bg.darkened(0.10), COCOA_DARK, 14, 2, true))


static func draw_soft_pill(
	ci: CanvasItem,
	rect: Rect2,
	bg_col: Color,
	rim_col: Color = Color(0.70, 0.56, 0.42, 0.42),
	radius: float = 11.0,
	with_shadow: bool = false
) -> void:
	if with_shadow:
		draw_rounded_box(ci, Rect2(rect.position + Vector2(0.0, 2.0), rect.size), Color(0.28, 0.17, 0.10, 0.12), Color(0, 0, 0, 0), radius, 0.0)
	draw_rounded_box(ci, rect, bg_col, rim_col, radius, 1.2)


static func draw_glossy_bar(
	ci: CanvasItem,
	rect: Rect2,
	ratio: float,
	ghost_ratio: float,
	fill_col: Color,
	hi_col: Color,
	track_col: Color = Color(0.24, 0.15, 0.11, 0.88),
	rim_col: Color = COCOA_DARK,
	radius: float = 11.0,
	border_w: float = 2.0
) -> void:
	draw_rounded_box(ci, rect, track_col, rim_col, radius, border_w)
	var pad: float = 3.0
	var inner_w: float = maxf(0.0, rect.size.x - pad * 2.0)
	var inner_h: float = maxf(2.0, rect.size.y - pad * 2.0)
	var r_in: float = maxf(4.0, radius - 3.0)
	var r_main: float = clampf(ratio, 0.0, 1.0)
	var r_ghost: float = clampf(ghost_ratio, 0.0, 1.0)

	# Trailing white-gold catch-up ghost bar (Miisan liquid-UI impact feel!)
	if r_ghost > r_main + 0.008:
		var gr := Rect2(rect.position + Vector2(pad, pad), Vector2(inner_w * r_ghost, inner_h))
		draw_rounded_box(ci, gr, Color(1.0, 0.96, 0.84, 0.72), Color(0, 0, 0, 0), r_in, 0.0)
	if r_main > 0.005:
		var fr := Rect2(rect.position + Vector2(pad, pad), Vector2(inner_w * r_main, inner_h))
		draw_rounded_box(ci, fr, fill_col, Color(0, 0, 0, 0), r_in, 0.0)
		# Lush top jelly specular highlight band
		if fr.size.x > 10.0:
			var hi_r := Rect2(fr.position + Vector2(4.0, 1.8), Vector2(fr.size.x - 8.0, maxf(3.0, inner_h * 0.34)))
			draw_rounded_box(ci, hi_r, Color(hi_col.r, hi_col.g, hi_col.b, 0.52), Color(0, 0, 0, 0), maxf(2.0, r_in * 0.5), 0.0)


static func get_archetype_color(arch: int) -> Color:
	match arch:
		V2Types.Archetype.BAKERY:
			return COL_BAKERY
		V2Types.Archetype.DESSERT:
			return COL_DESSERT
		V2Types.Archetype.SPICE:
			return COL_SPICE
		V2Types.Archetype.FORTUNE:
			return COL_FORTUNE
		_:
			return WOOD_MID


static func get_rarity_bg(rarity: int) -> Color:
	match rarity:
		V2Types.Rarity.RARE:
			return RARITY_RARE_BG
		V2Types.Rarity.EPIC:
			return RARITY_EPIC_BG
		V2Types.Rarity.LEGENDARY:
			return RARITY_LEGEND_BG
		_:
			return RARITY_COMMON_BG


static func get_rarity_border(rarity: int) -> Color:
	match rarity:
		V2Types.Rarity.RARE:
			return RARITY_RARE_BORDER
		V2Types.Rarity.EPIC:
			return RARITY_EPIC_BORDER
		V2Types.Rarity.LEGENDARY:
			return RARITY_LEGEND_BORDER
		_:
			return RARITY_COMMON_BORDER


static func get_cell_fill(cell_kind: int) -> Color:
	match cell_kind:
		V2Types.CellKind.HASTE:
			return Color(1.0, 0.902, 0.808, 1.0)
		V2Types.CellKind.SWEET:
			return Color(1.0, 0.898, 0.937, 1.0)
		V2Types.CellKind.FORTUNE:
			return Color(1.0, 0.949, 0.788, 1.0)
		V2Types.CellKind.SPICE_GRILL:
			return Color(1.0, 0.865, 0.835, 1.0)
		V2Types.CellKind.NORMAL:
			return Color(0.957, 0.878, 0.761, 1.0)
		_:
			return Color(0.878, 0.796, 0.690, 0.55)


static func get_cell_accent(cell_kind: int) -> Color:
	match cell_kind:
		V2Types.CellKind.HASTE:
			return COL_BAKERY
		V2Types.CellKind.SWEET:
			return COL_DESSERT
		V2Types.CellKind.FORTUNE:
			return COL_FORTUNE
		V2Types.CellKind.SPICE_GRILL:
			return COL_SPICE
		V2Types.CellKind.NORMAL:
			return WOOD_MID
		_:
			return Color(0.678, 0.580, 0.478, 0.55)


static func get_chef_color(chef_id: String) -> Color:
	match chef_id:
		"lulu":
			return COL_DESSERT
		"afu":
			return COL_FORTUNE
		"ajiao":
			return COL_SPICE
		_:
			return COL_BAKERY


static func get_chef_portrait_path(chef_id: String) -> String:
	var cid: String = chef_id if (chef_id == "lulu" or chef_id == "afu" or chef_id == "ajiao") else "bobo"
	return "res://assets/sprites/chefs/%s.png" % cid


static func get_accent_color(accent_key: String) -> Color:
	match accent_key:
		"bakery":
			return COL_BAKERY
		"dessert":
			return COL_DESSERT
		"spice":
			return COL_SPICE
		"fortune":
			return COL_FORTUNE
		"legend":
			return RARITY_LEGEND_BORDER
		_:
			return WOOD_MID


static func load_chef_portrait(chef_id: String) -> Texture2D:
	return load_texture_cached(get_chef_portrait_path(chef_id))


static func get_status_color(status_key: String) -> Color:
	match status_key:
		"heat":
			return COL_STATUS_HEAT
		"sweet":
			return COL_STATUS_SWEET
		"spice":
			return COL_STATUS_SPICE
		"luck":
			return COL_STATUS_LUCK
		"chill":
			return COL_STATUS_CHILL
		"gold":
			return COL_STATUS_GOLD
		_:
			return COCOA_MID


static func get_status_short_name(status_key: String) -> String:
	match status_key:
		"heat":
			return "炙烤"
		"sweet":
			return "甜蜜"
		"spice":
			return "辛香"
		"luck":
			return "幸运"
		"chill":
			return "凉掉"
		"gold":
			return "招财"
		_:
			return ""


# --- Vector Storybook Icon Drawing Helpers (Zero-Emoji, Zero-Tofu) ---

static func draw_rounded_box(
	canvas: CanvasItem,
	rect: Rect2,
	fill_col: Color,
	border_col: Color,
	radius: float = 10.0,
	border_w: float = 2.0
) -> void:
	var r_i: int = int(roundf(radius))
	var bw_i: int = int(roundf(border_w))
	var key: String = "%d_%d_%d_%d" % [fill_col.to_rgba32(), border_col.to_rgba32(), r_i, bw_i]
	var sb: StyleBoxFlat = null
	if _rounded_box_cache.has(key):
		sb = _rounded_box_cache[key] as StyleBoxFlat
	else:
		if _rounded_box_cache.size() >= 384:
			_rounded_box_cache.clear()
		sb = StyleBoxFlat.new()
		sb.bg_color = fill_col
		sb.border_color = border_col
		sb.set_border_width_all(bw_i)
		sb.set_corner_radius_all(r_i)
		_rounded_box_cache[key] = sb
	canvas.draw_style_box(sb, rect)
	# Subtle cold-press watercolor paper tooth for medium/large parchment & cream cards
	if border_w >= 1.0 and fill_col.a >= 0.88 and rect.size.x >= 100.0 and rect.size.y >= 68.0:
		var luma: float = fill_col.r * 0.299 + fill_col.g * 0.587 + fill_col.b * 0.114
		if luma >= 0.78:
			var inset: float = clampf(radius * 0.45, 4.0, 14.0)
			var inner_r := Rect2(rect.position + Vector2(inset, inset), rect.size - Vector2(inset * 2.0, inset * 2.0))
			if inner_r.size.x > 12.0 and inner_r.size.y > 12.0:
				draw_tiled_texture(canvas, inner_r, TEX_PAPER_PATH, Color(1.0, 1.0, 1.0, 0.52))


static func draw_star(
	canvas: CanvasItem,
	center: Vector2,
	outer_r: float,
	fill_col: Color,
	outline_col: Color = COCOA_DARK,
	filled: bool = true,
	outline_w: float = 1.6
) -> void:
	var inner_r: float = outer_r * 0.45
	var pts := PackedVector2Array()
	for i: int in range(10):
		var ang: float = -PI * 0.5 + float(i) * PI / 5.0
		var r: float = outer_r if (i % 2 == 0) else inner_r
		pts.append(center + Vector2(cos(ang), sin(ang)) * r)
	if filled:
		canvas.draw_colored_polygon(pts, fill_col)
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	canvas.draw_polyline(closed, outline_col, outline_w, true)


static func draw_sparkle(canvas: CanvasItem, center: Vector2, r: float, col: Color) -> void:
	var ir: float = r * 0.28
	var pts := PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(ir, -ir),
		center + Vector2(r, 0.0),
		center + Vector2(ir, ir),
		center + Vector2(0.0, r),
		center + Vector2(-ir, ir),
		center + Vector2(-r, 0.0),
		center + Vector2(-ir, -ir),
	])
	canvas.draw_colored_polygon(pts, col)


static func draw_heart(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_col: Color,
	outline_col: Color = COCOA_DARK,
	filled: bool = true
) -> void:
	var s: float = size * 0.5
	var pts := PackedVector2Array([
		center + Vector2(0.0, s * 0.95),
		center + Vector2(-s * 0.95, s * 0.05),
		center + Vector2(-s * 0.95, -s * 0.45),
		center + Vector2(-s * 0.50, -s * 0.85),
		center + Vector2(0.0, -s * 0.35),
		center + Vector2(s * 0.50, -s * 0.85),
		center + Vector2(s * 0.95, -s * 0.45),
		center + Vector2(s * 0.95, s * 0.05),
	])
	if filled:
		canvas.draw_colored_polygon(pts, fill_col)
	else:
		canvas.draw_colored_polygon(pts, Color(0.84, 0.76, 0.68, 0.55))
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	canvas.draw_polyline(closed, outline_col, 1.8, true)


static func draw_shield(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_col: Color = COL_SHIELD,
	outline_col: Color = COCOA_DARK
) -> void:
	var s: float = size * 0.5
	var pts := PackedVector2Array([
		center + Vector2(0.0, -s * 0.95),
		center + Vector2(s * 0.85, -s * 0.55),
		center + Vector2(s * 0.72, s * 0.25),
		center + Vector2(0.0, s * 0.98),
		center + Vector2(-s * 0.72, s * 0.25),
		center + Vector2(-s * 0.85, -s * 0.55),
	])
	canvas.draw_colored_polygon(pts, fill_col)
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	canvas.draw_polyline(closed, outline_col, 1.8, true)


static func draw_music_icon(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	col: Color = COCOA_DARK,
	muted: bool = false
) -> void:
	var r: float = radius
	var ic: Color = COCOA_SOFT if muted else col
	# Beamed eighth notes (storybook crisp vector, zero emoji)
	var left_head: Vector2 = center + Vector2(-r * 0.42, r * 0.52)
	var right_head: Vector2 = center + Vector2(r * 0.48, r * 0.34)
	var left_top: Vector2 = center + Vector2(-r * 0.16, -r * 0.64)
	var right_top: Vector2 = center + Vector2(r * 0.72, -r * 0.82)
	canvas.draw_line(left_head + Vector2(r * 0.24, -r * 0.05), left_top, ic, 2.2, true)
	canvas.draw_line(right_head + Vector2(r * 0.22, -r * 0.05), right_top, ic, 2.2, true)
	canvas.draw_line(left_top, right_top, ic, 3.0, true)
	canvas.draw_circle(left_head, r * 0.30, ic)
	canvas.draw_circle(right_head, r * 0.30, ic)
	if muted:
		canvas.draw_line(center + Vector2(-r * 0.92, -r * 0.82), center + Vector2(r * 0.92, r * 0.82), COL_DANGER, 2.6, true)


static func draw_speaker_icon(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	col: Color = COCOA_DARK,
	muted: bool = false
) -> void:
	var r: float = radius
	var ic: Color = COCOA_SOFT if muted else col
	var cone := PackedVector2Array([
		center + Vector2(-r * 0.85, -r * 0.30),
		center + Vector2(-r * 0.40, -r * 0.30),
		center + Vector2(r * 0.14, -r * 0.78),
		center + Vector2(r * 0.14, r * 0.78),
		center + Vector2(-r * 0.40, r * 0.30),
		center + Vector2(-r * 0.85, r * 0.30),
	])
	canvas.draw_colored_polygon(cone, ic)
	if not muted:
		canvas.draw_arc(center + Vector2(r * 0.22, 0.0), r * 0.42, -0.78, 0.78, 10, ic, 2.0, true)
		canvas.draw_arc(center + Vector2(r * 0.22, 0.0), r * 0.76, -0.75, 0.75, 12, ic, 2.0, true)
	else:
		canvas.draw_line(center + Vector2(-r * 0.92, -r * 0.82), center + Vector2(r * 0.92, r * 0.82), COL_DANGER, 2.6, true)


static func draw_status_icon(canvas: CanvasItem, status_key: String, center: Vector2, radius: float) -> void:
	var r: float = radius
	match status_key:
		"heat":
			var flame := PackedVector2Array([
				center + Vector2(0.0, -r),
				center + Vector2(r * 0.68, -r * 0.15),
				center + Vector2(r * 0.75, r * 0.45),
				center + Vector2(0.0, r * 0.95),
				center + Vector2(-r * 0.75, r * 0.45),
				center + Vector2(-r * 0.62, -r * 0.25),
			])
			canvas.draw_colored_polygon(flame, COL_STATUS_HEAT)
			var inner := PackedVector2Array([
				center + Vector2(0.0, -r * 0.35),
				center + Vector2(r * 0.35, r * 0.30),
				center + Vector2(0.0, r * 0.72),
				center + Vector2(-r * 0.35, r * 0.30),
			])
			canvas.draw_colored_polygon(inner, Color(1.0, 0.88, 0.38, 1.0))
			var closed := PackedVector2Array(flame)
			closed.append(flame[0])
			canvas.draw_polyline(closed, COCOA_DARK, 1.4, true)
		"sweet":
			var drop := PackedVector2Array([
				center + Vector2(0.0, -r),
				center + Vector2(r * 0.68, r * 0.15),
				center + Vector2(r * 0.55, r * 0.75),
				center + Vector2(0.0, r * 0.95),
				center + Vector2(-r * 0.55, r * 0.75),
				center + Vector2(-r * 0.68, r * 0.15),
			])
			canvas.draw_colored_polygon(drop, COL_STATUS_SWEET)
			canvas.draw_circle(center + Vector2(-r * 0.18, r * 0.22), r * 0.20, Color(1.0, 0.97, 0.80, 0.9))
			var closed := PackedVector2Array(drop)
			closed.append(drop[0])
			canvas.draw_polyline(closed, COCOA_DARK, 1.4, true)
		"spice":
			var chili := PackedVector2Array([
				center + Vector2(r * 0.62, -r * 0.65),
				center + Vector2(r * 0.78, 0.0),
				center + Vector2(r * 0.28, r * 0.75),
				center + Vector2(-r * 0.65, r * 0.85),
				center + Vector2(-r * 0.20, r * 0.25),
				center + Vector2(r * 0.12, -r * 0.48),
			])
			canvas.draw_colored_polygon(chili, COL_STATUS_SPICE)
			var closed := PackedVector2Array(chili)
			closed.append(chili[0])
			canvas.draw_polyline(closed, COCOA_DARK, 1.4, true)
			canvas.draw_line(center + Vector2(r * 0.35, -r * 0.55), center + Vector2(r * 0.65, -r * 0.95), COL_STATUS_LUCK, 2.2, true)
		"luck":
			var d: float = r * 0.38
			var lr: float = r * 0.42
			canvas.draw_circle(center + Vector2(0.0, -d), lr, COL_STATUS_LUCK)
			canvas.draw_circle(center + Vector2(d, 0.0), lr, COL_STATUS_LUCK)
			canvas.draw_circle(center + Vector2(0.0, d), lr, COL_STATUS_LUCK)
			canvas.draw_circle(center + Vector2(-d, 0.0), lr, COL_STATUS_LUCK)
			canvas.draw_circle(center, r * 0.20, Color(0.82, 0.98, 0.74, 1.0))
			canvas.draw_arc(center + Vector2(0.0, -d), lr, 0.0, TAU, 12, COCOA_DARK, 1.2, true)
		"chill":
			var c_col: Color = COL_STATUS_CHILL
			for k: int in range(3):
				var ang: float = float(k) * PI / 3.0
				var v := Vector2(cos(ang), sin(ang)) * r * 0.92
				canvas.draw_line(center - v, center + v, c_col, 2.6, true)
			canvas.draw_circle(center, r * 0.32, Color(0.86, 0.97, 1.0, 1.0))
			canvas.draw_arc(center, r * 0.32, 0.0, TAU, 12, COCOA_DARK, 1.2, true)
		"gold":
			canvas.draw_circle(center, r * 0.88, COL_STATUS_GOLD)
			canvas.draw_circle(center, r * 0.60, Color(1.0, 0.86, 0.36, 1.0))
			canvas.draw_arc(center, r * 0.88, 0.0, TAU, 18, COCOA_DARK, 1.6, true)
			var sq := Rect2(center - Vector2(r * 0.22, r * 0.22), Vector2(r * 0.44, r * 0.44))
			canvas.draw_rect(sq, COL_STATUS_GOLD, false, 1.6)
		_:
			canvas.draw_circle(center, r * 0.65, COCOA_SOFT)


static func strip_emojis(text: String) -> String:
	var out: String = text
	var tokens: Array[String] = ["🔥", "🍯", "🌶️", "🌶", "🍀", "🧊", "🪙", "⚔️", "🛡", "✨", "⭐"]
	for tok: String in tokens:
		out = out.replace(tok, "")
	out = out.replace("★位", "星标位")
	out = out.replace("★", "星标")
	out = out.replace("？", "?")
	return out


static func draw_cjk_multiline(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	text: String,
	align: HorizontalAlignment,
	width: float,
	font_size: int,
	max_lines: int,
	modulate: Color
) -> void:
	var brk: int = (
		TextServer.BREAK_MANDATORY
		| TextServer.BREAK_WORD_BOUND
		| TextServer.BREAK_GRAPHEME_BOUND
		| TextServer.BREAK_ADAPTIVE
	)
	canvas.draw_multiline_string(font, pos, text, align, width, font_size, max_lines, modulate, brk)


static func draw_outlined_text(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	text: String,
	align: HorizontalAlignment,
	width: float,
	font_size: int,
	fill_col: Color,
	outline_col: Color = COCOA_DARK,
	outline_size: int = 4
) -> void:
	if font == null or text.is_empty():
		return
	canvas.draw_string_outline(font, pos, text, align, width, font_size, outline_size, outline_col)
	canvas.draw_string(font, pos, text, align, width, font_size, fill_col)
