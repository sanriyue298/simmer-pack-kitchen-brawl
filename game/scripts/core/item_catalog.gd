class_name ItemCatalog
extends RefCounted

const STAGE_HUNGERS: Array[float] = [
	320.0, 840.0, 2120.0, 4400.0, 8000.0,
	13800.0, 22200.0, 33600.0, 47600.0, 65000.0,
]
const ENDLESS_HUNGER_FACTOR: float = 1.30

var _dishes: Dictionary = {} # id -> V2Types.DishDef
var _base_dish_order: Array[String] = []
var _fusion_dish_order: Array[String] = []
var _pouches: Dictionary = {} # id -> V2Types.PouchDef
var _pouch_order: Array[String] = []
var _recipes: Array[V2Types.FusionRecipe] = []
var _chefs: Dictionary = {} # id -> V2Types.ChefDef
var _chef_order: Array[String] = []
var _relics: Dictionary = {} # id -> V2Types.RelicDef
var _relic_order: Array[String] = []
var _customers: Array[V2Types.CustomerDef] = []
var _events: Dictionary = {} # id -> V2Types.KitchenEventDef
var _event_order: Array[String] = []
var _garnishes: Dictionary = {} # id -> V2Types.GarnishDef
var _garnish_order: Array[String] = []
var _synergies: Dictionary = {} # id -> V2Types.CourseSynergyDef
var _synergy_order: Array[String] = []


func _init() -> void:
	_register_base_dishes()
	_register_fusion_dishes_and_recipes()
	_register_pouches()
	_register_chefs()
	_register_relics()
	_register_garnishes()
	_register_course_synergies()
	_register_customers()
	_register_events()


func _make_dish(cfg: Dictionary) -> V2Types.DishDef:
	var d := V2Types.DishDef.new()
	d.id = str(cfg.get("id", ""))
	d.display_name = str(cfg.get("name", ""))
	d.archetype = int(cfg.get("arch", V2Types.Archetype.BAKERY))
	d.rarity = int(cfg.get("rarity", V2Types.Rarity.COMMON))
	d.tier = int(cfg.get("tier", 1))
	d.cost = int(cfg.get("cost", 3))
	d.shape_kind = int(cfg.get("shape", V2Types.ShapeKind.CELL_1X1))
	d.is_fusion = bool(cfg.get("is_fusion", false))
	d.fusion_a = str(cfg.get("fusion_a", ""))
	d.fusion_b = str(cfg.get("fusion_b", ""))

	d.cooldown = float(cfg.get("cd", 2.4))
	d.stamina_cost = float(cfg.get("stam_cost", 0.5))
	d.stamina_gain = float(cfg.get("stam_gain", 0.0))
	d.base_damage = float(cfg.get("dmg", 10.0))
	d.hit_count = int(cfg.get("hits", 1))
	d.shield_gain = float(cfg.get("shield", 0.0))
	d.heal_hp = float(cfg.get("heal", 0.0))
	d.heat_gain = int(cfg.get("heat", 0))
	d.sweet_gain = int(cfg.get("sweet", 0))
	d.spice_inflict = int(cfg.get("spice", 0))
	d.luck_gain = int(cfg.get("luck", 0))
	d.gold_gain = int(cfg.get("gold", 0))
	d.cleanse_chill = int(cfg.get("cleanse", 0))
	d.detonate_spice_mult = float(cfg.get("det_spice", 0.0))
	d.detonate_heat_cost = int(cfg.get("det_heat_cost", 0))
	d.detonate_heat_bonus = float(cfg.get("det_heat_bonus", 0.0))
	d.perm_dmg_growth = float(cfg.get("perm_dmg", 0.0))
	d.crit_bonus_per_gold = float(cfg.get("crit_gold", 0.0))
	d.stamina_overflow_dmg = float(cfg.get("stam_over", 0.0))

	var raw_stars: Array = cfg.get("stars", []) as Array
	for s: Variant in raw_stars:
		d.star_offsets.append(s as Vector2i)
	d.star_target_archetype = int(cfg.get("star_arch", -1))
	d.star_haste_to_neighbors = float(cfg.get("star_nb_haste", 0.0))
	d.star_dmg_to_neighbors = float(cfg.get("star_nb_dmg", 0.0))
	d.star_spice_to_neighbors = int(cfg.get("star_nb_spice", 0))
	d.star_self_dmg_per_filled = float(cfg.get("star_self_dmg", 0.0))
	d.star_self_haste_per_filled = float(cfg.get("star_self_haste", 0.0))
	d.star_neighbor_perm_growth = float(cfg.get("star_nb_perm", 0.0))

	var raw_relays: Array = cfg.get("relay", []) as Array
	for r_v: Variant in raw_relays:
		d.relay_offsets.append(r_v as Vector2i)
	d.relay_cd_boost = float(cfg.get("relay_boost", 0.0))

	d.description = str(cfg.get("desc", ""))
	d.sprite_path = "res://assets/sprites/dishes/%s.png" % d.id
	return d


func _register_base_dishes() -> void:
	var B: int = V2Types.Archetype.BAKERY
	var D: int = V2Types.Archetype.DESSERT
	var S: int = V2Types.Archetype.SPICE
	var F: int = V2Types.Archetype.FORTUNE
	var C: int = V2Types.Rarity.COMMON
	var R: int = V2Types.Rarity.RARE
	var E: int = V2Types.Rarity.EPIC
	var S1: int = V2Types.ShapeKind.CELL_1X1
	var S2: int = V2Types.ShapeKind.BAR_1X2
	var SL: int = V2Types.ShapeKind.L_3
	var UP := Vector2i(0, -1)
	var RT := Vector2i(1, 0)
	var DN := Vector2i(0, 1)
	var LT := Vector2i(-1, 0)

	var defs: Array[Dictionary] = [
		# --- 烘焙快攻流 (BAKERY, 6) ---
		{
			"id": "mini_stove", "name": "迷你烘焙炉", "arch": B, "rarity": C, "tier": 1, "cost": 3, "shape": S1,
			"cd": 2.4, "stam_cost": 0.0, "stam_gain": 0.35, "dmg": 7.0, "heat": 1, "cleanse": 1,
			"stars": [UP, RT, DN, LT], "star_nb_haste": 0.16,
			"relay": [RT], "relay_boost": 0.20,
			"desc": "核心火源：0耗火候，叠1层🔥炙烤并驱散凉掉；★位加速+16%，触发向右传导+20%冷却！",
		},
		{
			"id": "butter_splitter", "name": "黄油分流块", "arch": B, "rarity": C, "tier": 1, "cost": 4, "shape": S1,
			"cd": 2.5, "stam_cost": 0.0, "stam_gain": 0.65, "dmg": 6.0, "heat": 1,
			"stars": [LT, RT], "star_nb_dmg": 4.0, "star_nb_haste": 0.10,
			"relay": [LT, RT], "relay_boost": 0.18,
			"desc": "丝滑黄油引擎：回火候+叠炙烤；左右★位+4美味加速+10%，并向左右传导+18%冷却！",
		},
		{
			"id": "croissant_bridge", "name": "可颂酥桥", "arch": B, "rarity": C, "tier": 1, "cost": 4, "shape": S2,
			"cd": 2.2, "stam_cost": 0.85, "dmg": 15.0, "heat": 1, "cleanse": 1,
			"stars": [Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1)], "star_self_dmg": 4.5,
			"desc": "1×2主力输出：上下★位每有1件料理，自身额外 +4.5 美味值。",
		},
		{
			"id": "caramel_pudding", "name": "焦糖烤布丁", "arch": B, "rarity": R, "tier": 2, "cost": 5, "shape": S1,
			"cd": 2.6, "stam_cost": 0.9, "dmg": 17.0, "det_heat_cost": 2, "det_heat_bonus": 16.0,
			"stars": [UP, DN], "star_self_haste": 0.12,
			"desc": "热能引爆：若拥有2层🔥炙烤则消耗之额外砸出 +16 美味；上下★位助自身提速。",
		},
		{
			"id": "whirl_whisk", "name": "旋风打蛋器", "arch": B, "rarity": R, "tier": 2, "cost": 6, "shape": S1,
			"cd": 1.65, "stam_cost": 0.65, "dmg": 11.0, "heat": 1,
			"stars": [UP, RT, LT], "star_nb_haste": 0.14, "star_self_haste": 0.10,
			"relay": [UP], "relay_boost": 0.22,
			"desc": "极速连打器：1.65s超快冷却，三向★位双向提速，触发向上传导+22%冷却！",
		},
		{
			"id": "magic_skillet", "name": "魔法铸铁锅", "arch": B, "rarity": E, "tier": 3, "cost": 8, "shape": SL,
			"cd": 2.5, "stam_cost": 1.25, "dmg": 26.0, "hits": 2, "heat": 2, "cleanse": 2,
			"stars": [Vector2i(1, 1), Vector2i(2, 0), Vector2i(0, 2)], "star_self_dmg": 7.0,
			"desc": "L形重炮铁锅：每次双连击并叠2层🔥炙烤，吃满★位火力惊人。",
		},

		# --- 甜品护盾暴击流 (DESSERT, 5) ---
		{
			"id": "strawberry_mochi", "name": "草莓大福", "arch": D, "rarity": C, "tier": 1, "cost": 3, "shape": S1,
			"cd": 2.3, "stam_cost": 0.4, "stam_gain": 0.45, "dmg": 10.0, "shield": 5.0, "sweet": 1,
			"stars": [UP, RT, DN, LT], "star_arch": D, "star_self_dmg": 4.0,
			"desc": "软糯攻防一体：叠🍯甜蜜+5护盾；周围每相邻1件甜品自身 +4 美味。",
		},
		{
			"id": "cream_puff", "name": "奶油泡芙", "arch": D, "rarity": C, "tier": 1, "cost": 4, "shape": S1,
			"cd": 2.2, "stam_cost": 0.0, "stam_gain": 0.95, "dmg": 7.0, "shield": 7.0, "sweet": 1,
			"stars": [RT, DN], "star_nb_haste": 0.14,
			"relay": [RT], "relay_boost": 0.20,
			"desc": "甜品回能盾牌：0耗回+0.95火候、+7护盾，★位提速并向右传导+20%冷却！",
		},
		{
			"id": "honey_jar", "name": "百花蜂蜜罐", "arch": D, "rarity": R, "tier": 2, "cost": 5, "shape": S1,
			"cd": 2.6, "stam_cost": 0.0, "stam_gain": 1.25, "dmg": 6.0, "shield": 6.0, "heal": 4.0, "sweet": 2,
			"stars": [UP, RT, DN, LT], "star_nb_dmg": 5.0,
			"desc": "全能甜蜜永动机：大幅回火候+回口碑+叠2层甜蜜，四向★位 +5 美味。",
		},
		{
			"id": "blueberry_jam", "name": "蓝莓果酱瓶", "arch": D, "rarity": R, "tier": 2, "cost": 6, "shape": S2,
			"cd": 2.4, "stam_cost": 0.75, "dmg": 16.0, "shield": 10.0, "sweet": 2, "luck": 1,
			"stars": [Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1)], "star_arch": D, "star_self_dmg": 6.0,
			"desc": "1×2厚重果酱：+10护盾与幸运暴击，周围甜品越多威力越猛。",
		},
		{
			"id": "macaron_tower", "name": "马卡龙甜点塔", "arch": D, "rarity": E, "tier": 3, "cost": 8, "shape": S1,
			"cd": 2.5, "stam_cost": 0.9, "dmg": 24.0, "shield": 12.0, "sweet": 3, "luck": 2,
			"stars": [UP, RT, DN, LT], "star_self_haste": 0.12, "star_self_dmg": 6.0,
			"desc": "史诗甜品塔：高额护盾+甜蜜+幸运，四周摆满料理急速起飞。",
		},

		# --- 香料灼烧暴击流 (SPICE, 5) ---
		{
			"id": "cinnamon_stick", "name": "肉桂香气棒", "arch": S, "rarity": C, "tier": 1, "cost": 4, "shape": S1,
			"cd": 2.3, "stam_cost": 0.3, "dmg": 8.0, "spice": 2,
			"stars": [LT, RT], "star_nb_spice": 1,
			"relay": [RT], "relay_boost": 0.22,
			"desc": "挂2层🌶️辛香灼烧；左右★位附带+1辛香，触发向右传导+22%冷却！",
		},
		{
			"id": "vanilla_pod", "name": "香草荚精华", "arch": S, "rarity": C, "tier": 1, "cost": 4, "shape": S1,
			"cd": 2.2, "stam_cost": 0.2, "stam_gain": 0.4, "dmg": 8.0, "spice": 1, "luck": 2,
			"stars": [UP, RT], "star_nb_haste": 0.12,
			"desc": "优雅暴击香料：叠2层🍀幸运(+10%暴击)，并加速右上★位料理。",
		},
		{
			"id": "chili_oil", "name": "红油辣椒碟", "arch": S, "rarity": R, "tier": 2, "cost": 5, "shape": S1,
			"cd": 2.6, "stam_cost": 0.85, "dmg": 12.0, "spice": 3, "det_spice": 2.2,
			"stars": [UP, DN], "star_nb_spice": 1,
			"desc": "叠3层🌶️辛香并立刻按食客辛香层数引爆 2.2× 额外爆辣伤害！",
		},
		{
			"id": "matcha_foam", "name": "宇治抹茶奶盖", "arch": S, "rarity": R, "tier": 2, "cost": 6, "shape": S2,
			"cd": 2.3, "stam_cost": 0.0, "stam_gain": 1.35, "dmg": 12.0, "luck": 2, "stam_over": 9.0,
			"stars": [Vector2i(-1, 0), Vector2i(2, 0)], "star_nb_haste": 0.18,
			"relay": [Vector2i(2, 0)], "relay_boost": 0.24,
			"desc": "1×2顶级回能茶饮：狂回火候+溢出+9美味，触发向右传导+24%冷却！",
		},
		{
			"id": "gold_frosting", "name": "金箔糖霜星", "arch": S, "rarity": E, "tier": 3, "cost": 8, "shape": S1,
			"cd": 2.7, "stam_cost": 0.9, "dmg": 22.0, "spice": 2, "luck": 3, "det_spice": 3.0,
			"stars": [UP, RT, DN, LT], "star_nb_dmg": 7.0,
			"desc": "史诗金箔核弹：高暴击+3×引爆辛香，四向★位料理 +7 美味。",
		},

		# --- 招财成长流 (FORTUNE, 4) ---
		{
			"id": "lucky_taiyaki", "name": "招财鲷鱼烧", "arch": F, "rarity": C, "tier": 1, "cost": 3, "shape": S1,
			"cd": 2.8, "stam_cost": 0.35, "dmg": 9.0, "gold": 1, "perm_dmg": 1.5,
			"stars": [RT, DN], "star_self_haste": 0.10,
			"desc": "前期理财神器：每次触发掉 +1 金币并跨关永久 +1.5 美味值。",
		},
		{
			"id": "golden_ladle", "name": "黄金汤勺", "arch": F, "rarity": R, "tier": 2, "cost": 5, "shape": S2,
			"cd": 2.6, "stam_cost": 0.65, "dmg": 16.0, "gold": 1, "luck": 1, "perm_dmg": 2.2,
			"stars": [Vector2i(0, -1), Vector2i(1, -1)], "star_nb_dmg": 5.0,
			"desc": "1×2金勺：产金币+永久成长，并强化上方★位料理 +5 美味。",
		},
		{
			"id": "fortune_cookie", "name": "幸运曲奇", "arch": F, "rarity": R, "tier": 2, "cost": 5, "shape": S1,
			"cd": 2.9, "stam_cost": 0.0, "stam_gain": 0.6, "dmg": 9.0, "gold": 2, "luck": 2,
			"stars": [LT, RT], "star_self_haste": 0.12,
			"desc": "0耗火候招财饼：单次掉落 +2 金币并叠 2 层🍀幸运暴击。",
		},
		{
			"id": "chef_grimoire", "name": "主厨秘传食谱", "arch": F, "rarity": E, "tier": 3, "cost": 8, "shape": S1,
			"cd": 2.7, "stam_cost": 0.6, "dmg": 18.0, "gold": 1, "luck": 2, "perm_dmg": 3.0,
			"stars": [UP, RT, DN, LT], "star_nb_perm": 1.2,
			"desc": "史诗成长圣书：每次触发使自身与四向★位料理跨关永久增伤！",
		},
	]

	for cfg: Dictionary in defs:
		var dish: V2Types.DishDef = _make_dish(cfg)
		_dishes[dish.id] = dish
		_base_dish_order.append(dish.id)


func _register_fusion_dishes_and_recipes() -> void:
	var B: int = V2Types.Archetype.BAKERY
	var D: int = V2Types.Archetype.DESSERT
	var S: int = V2Types.Archetype.SPICE
	var F: int = V2Types.Archetype.FORTUNE
	var L: int = V2Types.Rarity.LEGENDARY
	var S1: int = V2Types.ShapeKind.CELL_1X1
	var S2: int = V2Types.ShapeKind.BAR_1X2
	var SL: int = V2Types.ShapeKind.L_3
	var UP := Vector2i(0, -1)
	var RT := Vector2i(1, 0)
	var DN := Vector2i(0, 1)
	var LT := Vector2i(-1, 0)

	var fusions: Array[Dictionary] = [
		{
			"id": "molten_butter_oven", "name": "熔岩黄油烤炉", "arch": B, "rarity": L, "tier": 4, "cost": 10, "shape": S1,
			"is_fusion": true, "fusion_a": "mini_stove", "fusion_b": "butter_splitter",
			"cd": 2.0, "stam_cost": 0.0, "stam_gain": 0.9, "dmg": 16.0, "hits": 2, "heat": 2, "cleanse": 2,
			"stars": [UP, RT, DN, LT], "star_nb_haste": 0.28, "star_nb_dmg": 6.0,
			"relay": [LT, RT], "relay_boost": 0.26,
			"desc": "【传说融合】0耗回火候+双发火球+2🔥炙烤；四向★位+28%速，向左右传导+26%冷却！",
		},
		{
			"id": "caramel_mille_feuille", "name": "法式焦糖酥塔", "arch": B, "rarity": L, "tier": 4, "cost": 11, "shape": S2,
			"is_fusion": true, "fusion_a": "croissant_bridge", "fusion_b": "caramel_pudding",
			"cd": 2.1, "stam_cost": 1.0, "dmg": 22.0, "hits": 3, "det_heat_cost": 3, "det_heat_bonus": 34.0,
			"stars": [Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1)], "star_self_dmg": 7.0,
			"desc": "【传说融合】1×2三连弹幕，消耗3层🔥炙烤额外引爆 +34 巨额焦糖美味！",
		},
		{
			"id": "hurricane_skillet", "name": "飓风铁板魔锅", "arch": B, "rarity": L, "tier": 4, "cost": 14, "shape": SL,
			"is_fusion": true, "fusion_a": "whirl_whisk", "fusion_b": "magic_skillet",
			"cd": 1.45, "stam_cost": 1.1, "dmg": 24.0, "hits": 2, "heat": 3, "cleanse": 3,
			"stars": [Vector2i(1, 1), Vector2i(2, 0), Vector2i(0, 2)], "star_nb_haste": 0.22, "star_self_haste": 0.14,
			"relay": [Vector2i(2, 0), Vector2i(0, 2)], "relay_boost": 0.24,
			"desc": "【传说融合】1.45s超频铁锅双连击，狂叠3🔥炙烤并向外端传导+24%冷却！",
		},
		{
			"id": "berry_cloud_sundae", "name": "莓果云朵圣代", "arch": D, "rarity": L, "tier": 4, "cost": 10, "shape": S1,
			"is_fusion": true, "fusion_a": "strawberry_mochi", "fusion_b": "cream_puff",
			"cd": 2.0, "stam_cost": 0.0, "stam_gain": 1.15, "dmg": 19.0, "hits": 2, "shield": 10.0, "sweet": 3,
			"stars": [UP, RT, DN, LT], "star_nb_haste": 0.18, "star_self_dmg": 5.0,
			"desc": "【传说融合】0耗狂回火候+10护盾+3层🍯甜蜜，双发草莓云朵轰炸！",
		},
		{
			"id": "forest_honey_jelly", "name": "森之秘蜜果冻塔", "arch": D, "rarity": L, "tier": 4, "cost": 12, "shape": S2,
			"is_fusion": true, "fusion_a": "honey_jar", "fusion_b": "blueberry_jam",
			"cd": 2.2, "stam_cost": 0.0, "stam_gain": 1.4, "dmg": 26.0, "shield": 13.0, "heal": 6.0, "sweet": 4, "luck": 2,
			"stars": [Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1)], "star_nb_dmg": 8.0,
			"desc": "【传说融合】回火候+回口碑+13护盾+4层甜蜜，四向★位 +8 美味！",
		},
		{
			"id": "royal_gold_palace", "name": "皇家金箔甜品殿", "arch": D, "rarity": L, "tier": 4, "cost": 16, "shape": S1,
			"is_fusion": true, "fusion_a": "macaron_tower", "fusion_b": "gold_frosting",
			"cd": 2.2, "stam_cost": 0.9, "dmg": 34.0, "hits": 3, "shield": 18.0, "sweet": 4, "luck": 4, "det_spice": 3.5,
			"stars": [UP, RT, DN, LT], "star_nb_dmg": 11.0, "star_self_haste": 0.14,
			"desc": "【终极融合】三连糖霜流星雨！高暴击高护盾并 3.5× 引爆食客辛香！",
		},
		{
			"id": "star_spice_mill", "name": "星辰香料研磨壶", "arch": S, "rarity": L, "tier": 4, "cost": 10, "shape": S1,
			"is_fusion": true, "fusion_a": "cinnamon_stick", "fusion_b": "vanilla_pod",
			"cd": 1.9, "stam_cost": 0.15, "stam_gain": 0.5, "dmg": 18.0, "spice": 4, "luck": 3,
			"stars": [UP, RT, DN, LT], "star_nb_spice": 2, "star_nb_haste": 0.15,
			"relay": [RT, DN], "relay_boost": 0.25,
			"desc": "【传说融合】叠4🌶️辛香+3🍀幸运，四向★位+2辛香，向右下传导+25%冷却！",
		},
		{
			"id": "inferno_chili_wok", "name": "地狱爆炒辣锅", "arch": S, "rarity": L, "tier": 4, "cost": 11, "shape": S1,
			"is_fusion": true, "fusion_a": "chili_oil", "fusion_b": "mini_stove",
			"cd": 2.2, "stam_cost": 0.75, "dmg": 24.0, "heat": 2, "spice": 5, "det_spice": 3.4, "cleanse": 2,
			"stars": [UP, RT, DN, LT], "star_nb_spice": 1, "star_nb_haste": 0.14,
			"desc": "【传说融合】炽烤×爆辣双修！叠5层🌶️辛香并 3.4× 引爆全额辛香层数！",
		},
		{
			"id": "kyoto_matcha_cup", "name": "京都抹茶流心杯", "arch": S, "rarity": L, "tier": 4, "cost": 12, "shape": S2,
			"is_fusion": true, "fusion_a": "matcha_foam", "fusion_b": "honey_jar",
			"cd": 2.0, "stam_cost": 0.0, "stam_gain": 2.1, "dmg": 24.0, "shield": 10.0, "heal": 5.0, "luck": 3, "stam_over": 18.0,
			"stars": [Vector2i(-1, 0), Vector2i(2, 0), Vector2i(0, -1), Vector2i(1, -1)], "star_nb_haste": 0.24,
			"relay": [Vector2i(-1, 0), Vector2i(2, 0)], "relay_boost": 0.28,
			"desc": "【传说融合】终极火候永动机！溢出+18美味，向左右传导+28%冷却！",
		},
		{
			"id": "fortune_treasure_boat", "name": "满福招财宝船", "arch": F, "rarity": L, "tier": 4, "cost": 10, "shape": S1,
			"is_fusion": true, "fusion_a": "lucky_taiyaki", "fusion_b": "fortune_cookie",
			"cd": 2.3, "stam_cost": 0.0, "stam_gain": 0.65, "dmg": 20.0, "gold": 3, "luck": 3, "perm_dmg": 3.0, "crit_gold": 0.015,
			"stars": [UP, RT, DN, LT], "star_self_haste": 0.12,
			"desc": "【传说融合】每次掉 +3 金币并永久 +3 美味；你持有的每1金币提供 +1.5% 暴击率！",
		},
		{
			"id": "michelin_codex", "name": "米其林黄金圣典", "arch": F, "rarity": L, "tier": 4, "cost": 14, "shape": S2,
			"is_fusion": true, "fusion_a": "golden_ladle", "fusion_b": "chef_grimoire",
			"cd": 2.2, "stam_cost": 0.5, "dmg": 34.0, "gold": 2, "luck": 3, "perm_dmg": 5.0,
			"stars": [Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1)], "star_nb_dmg": 10.0, "star_nb_perm": 2.5,
			"desc": "【终极融合】每次触发自身永久 +5、上下★位料理永久 +2.5 美味值并掉金币！",
		},
		{
			"id": "uji_berry_parfait", "name": "和风宇治莓莓芭菲", "arch": D, "rarity": L, "tier": 4, "cost": 11, "shape": S2,
			"is_fusion": true, "fusion_a": "strawberry_mochi", "fusion_b": "matcha_foam",
			"cd": 2.0, "stam_cost": 0.0, "stam_gain": 1.35, "dmg": 26.0, "hits": 2, "shield": 12.0, "sweet": 2, "spice": 2, "luck": 3,
			"stars": [Vector2i(0, -1), Vector2i(1, -1)], "star_nb_haste": 0.20,
			"desc": "【传说融合】甜品×抹茶跨流派神菜：回火候+双连暴击+护盾+挂辛香！",
		},
	]

	for cfg: Dictionary in fusions:
		var dish: V2Types.DishDef = _make_dish(cfg)
		_dishes[dish.id] = dish
		_fusion_dish_order.append(dish.id)

		var rec := V2Types.FusionRecipe.new()
		rec.id = "recipe_" + dish.id
		rec.ingredient_a = dish.fusion_a
		rec.ingredient_b = dish.fusion_b
		rec.result_dish_id = dish.id
		rec.display_name = dish.display_name
		rec.summary = dish.description
		_recipes.append(rec)


func _register_pouches() -> void:
	var defs: Array[Dictionary] = [
		{
			"id": "pouch_wood", "name": "暖木双格", "cost": 3,
			"shape": V2Types.ShapeKind.BAR_1X2, "cell": V2Types.CellKind.NORMAL, "rarity": V2Types.Rarity.COMMON,
			"desc": "扩展 2 个暖木便当格，性价比最高的扩容选择。",
		},
		{
			"id": "pouch_haste", "name": "疾风烤盘", "cost": 5,
			"shape": V2Types.ShapeKind.BAR_1X2, "cell": V2Types.CellKind.HASTE, "rarity": V2Types.Rarity.RARE,
			"desc": "扩展 2 个疾风格：放在其上的料理冷却速度 +15%！",
		},
		{
			"id": "pouch_sweet", "name": "糖霜托盘", "cost": 5,
			"shape": V2Types.ShapeKind.BAR_1X2, "cell": V2Types.CellKind.SWEET, "rarity": V2Types.Rarity.RARE,
			"desc": "扩展 2 个糖霜格：开战时每有1格放了料理就 +6 甜蜜护盾。",
		},
		{
			"id": "pouch_fortune", "name": "聚宝木盒", "cost": 6,
			"shape": V2Types.ShapeKind.L_3, "cell": V2Types.CellKind.FORTUNE, "rarity": V2Types.Rarity.EPIC,
			"desc": "扩展 L 形 3 个聚宝格：战后每有1格放了料理额外产出 +1 金币！",
		},
		{
			"id": "pouch_spice", "name": "铁板烤盘", "cost": 5,
			"shape": V2Types.ShapeKind.BAR_1X2, "cell": V2Types.CellKind.SPICE_GRILL, "rarity": V2Types.Rarity.RARE,
			"desc": "扩展 2 个猛火铁板格：放在其上的料理每次触发额外给食客叠 +1 层辛香！",
		},
	]
	for d: Dictionary in defs:
		var p := V2Types.PouchDef.new()
		p.id = str(d["id"])
		p.display_name = str(d["name"])
		p.cost = int(d["cost"])
		p.shape_kind = int(d["shape"])
		p.cell_kind = int(d["cell"])
		p.rarity = int(d["rarity"])
		p.description = str(d["desc"])
		_pouches[p.id] = p
		_pouch_order.append(p.id)


func _register_chefs() -> void:
	var c1 := V2Types.ChefDef.new()
	c1.id = "bobo"
	c1.display_name = "波波"
	c1.title = "焦糖烘焙学徒"
	c1.archetype_focus = V2Types.Archetype.BAKERY
	c1.bonus_gold = 0
	c1.starter_cell_kind = V2Types.CellKind.HASTE
	c1.starter_dishes = ["mini_stove", "croissant_bridge"]
	c1.passive_desc = "自带2格疾风烤盘；战斗中每累计叠加 5 层🔥炙烤，立即发射 1 发 20 美味火球！"
	c1.ult_name = "炽焰爆炒"
	c1.ult_desc = "净化全部凉掉与霜冻，获得 +6 层炙烤，连射 3 发焦糖火球，且 3.5 秒内全体料理 0 耗火候！"
	c1.portrait_path = "res://assets/sprites/chefs/bobo.png"
	_chefs[c1.id] = c1
	_chef_order.append(c1.id)

	var c2 := V2Types.ChefDef.new()
	c2.id = "lulu"
	c2.display_name = "露露"
	c2.title = "甜点护盾魔女"
	c2.archetype_focus = V2Types.Archetype.DESSERT
	c2.bonus_gold = 0
	c2.starter_cell_kind = V2Types.CellKind.SWEET
	c2.starter_dishes = ["strawberry_mochi", "cream_puff"]
	c2.passive_desc = "自带2格糖霜托盘；每吸收 28 点护盾即反击 16 美味值并获得 1 层🍀幸运（单次受击最多触发 2 次）！"
	c2.ult_name = "圣霜甜盾"
	c2.ult_desc = "立刻获得甜蜜护盾、恢复 10 口碑与 +3 层幸运，并将当前护盾 36% 转化为反击美味！"
	c2.portrait_path = "res://assets/sprites/chefs/lulu.png"
	_chefs[c2.id] = c2
	_chef_order.append(c2.id)

	var c3 := V2Types.ChefDef.new()
	c3.id = "afu"
	c3.display_name = "阿福"
	c3.title = "招财金牌掌柜"
	c3.archetype_focus = V2Types.Archetype.FORTUNE
	c3.bonus_gold = 4
	c3.starter_cell_kind = V2Types.CellKind.FORTUNE
	c3.starter_dishes = ["lucky_taiyaki", "vanilla_pod"]
	c3.passive_desc = "开局多 +4 金币且每关首次刷新免费；每持有 8 金币全队美味伤害 +8%（最高 +48%）！"
	c3.ult_name = "金雨满堂"
	c3.ult_desc = "撒出漫天金币雨！依据持有金币砸出必爆巨额美味冲击，并立刻额外掉落 +3 战中金币！"
	c3.portrait_path = "res://assets/sprites/chefs/afu.png"
	_chefs[c3.id] = c3
	_chef_order.append(c3.id)

	var c4 := V2Types.ChefDef.new()
	c4.id = "ajiao"
	c4.display_name = "阿椒"
	c4.title = "爆炒川湘小当家"
	c4.archetype_focus = V2Types.Archetype.SPICE
	c4.bonus_gold = 0
	c4.starter_cell_kind = V2Types.CellKind.SPICE_GRILL
	c4.starter_dishes = ["cinnamon_stick", "vanilla_pod"]
	c4.passive_desc = "自带2格猛火铁板格；食客每有 1 层🌶️辛香，全队暴击伤害倍率 +0.02×（最高 +0.60×）！"
	c4.ult_name = "红油爆锅"
	c4.ult_desc = "瞬间引爆食客当前辛香层数，造成 2× 辛香爆发美味（不清空层数）并附赠 +3 层🌶️辛香！"
	c4.portrait_path = "res://assets/sprites/chefs/ajiao.png"
	_chefs[c4.id] = c4
	_chef_order.append(c4.id)


func _register_relics() -> void:
	var list: Array[Array] = [
		["turbo_oven", "涡轮猛火", V2Types.Rarity.RARE, "全体料理基础冷却速度永久 +14%。"],
		["stamina_spring", "源源火候", V2Types.Rarity.RARE, "基础火候恢复速度 +0.65/秒，火候上限 +2.0。"],
		["crit_feast", "星厨暴击", V2Types.Rarity.EPIC, "开战自带 4 层🍀幸运，暴击倍率由 1.75× 提升至 2.10×。"],
		["spice_overload", "爆辣美学", V2Types.Rarity.RARE, "食客身上的🌶️辛香灼烧伤害提升 +55%。"],
		["golden_membership", "贵宾黑卡", V2Types.Rarity.EPIC, "商店料理售价 -1 金（最低 1），半价特惠出现率翻倍。"],
		["sweet_fortress", "奶油城堡", V2Types.Rarity.RARE, "开战自带 22 点甜蜜护盾，每获得护盾额外 +25%。"],
		["fusion_catalyst", "秘传融炉", V2Types.Rarity.LEGENDARY, "所有【传说融合】料理伤害与护盾效果额外 +25%。"],
		["golden_interest", "聚宝生息", V2Types.Rarity.RARE, "过关利息上限提高至 +8 金，战斗掉金额外 +1。"],
	]
	for item: Array in list:
		var r := V2Types.RelicDef.new()
		r.id = str(item[0])
		r.display_name = str(item[1])
		r.rarity = int(item[2])
		r.description = str(item[3])
		_relics[r.id] = r
		_relic_order.append(r.id)


func _register_garnishes() -> void:
	var list: Array[Dictionary] = [
		{
			"id": "garnish_torch", "name": "焦糖喷枪", "tag": "炙", "cost": 4,
			"rarity": V2Types.Rarity.RARE, "accent": "bakery",
			"desc": "不占格附魔：该料理每次触发额外叠 +1 层🔥炙烤并驱散 1 层凉掉。",
		},
		{
			"id": "garnish_goldleaf", "name": "金箔镊子", "tag": "金", "cost": 4,
			"rarity": V2Types.Rarity.RARE, "accent": "fortune",
			"desc": "不占格附魔：该料理暴击率 +6%，暴击时有 35% 概率额外掉落 +1 战中金币。",
		},
		{
			"id": "garnish_chili", "name": "特辣干碟", "tag": "辣", "cost": 4,
			"rarity": V2Types.Rarity.RARE, "accent": "spice",
			"desc": "不占格附魔：该料理每次触发额外给食客叠 +2 层🌶️辛香灼烧。",
		},
		{
			"id": "garnish_honey", "name": "蜜糖滴管", "tag": "蜜", "cost": 4,
			"rarity": V2Types.Rarity.RARE, "accent": "dessert",
			"desc": "不占格附魔：该料理每次触发额外获得 +6 甜蜜护盾与 +1 层🍯甜蜜。",
		},
		{
			"id": "garnish_double", "name": "双倍份贴纸", "tag": "双", "cost": 5,
			"rarity": V2Types.Rarity.EPIC, "accent": "legend",
			"desc": "不占格附魔：该料理每次触发额外回 +0.30 火候，且 22% 概率追加一次 65% 威力连击！",
		},
		{
			"id": "garnish_aroma", "name": "扩香石", "tag": "星", "cost": 5,
			"rarity": V2Types.Rarity.EPIC, "accent": "legend",
			"desc": "不占格附魔：为该料理随机焊接 1 个新外缘★星标方向（并赋予自身星标加速/增伤）。",
		},
		{
			"id": "garnish_pepper", "name": "黑胡椒磨瓶", "tag": "速", "cost": 4,
			"rarity": V2Types.Rarity.RARE, "accent": "bakery",
			"desc": "不占格附魔：该料理基础冷却速度永久 +14% 且基础美味 +4。",
		},
	]
	for d: Dictionary in list:
		var g := V2Types.GarnishDef.new()
		g.id = str(d["id"])
		g.display_name = str(d["name"])
		g.short_tag = str(d["tag"])
		g.cost = int(d["cost"])
		g.rarity = int(d["rarity"])
		g.accent_key = str(d["accent"])
		g.description = str(d["desc"])
		_garnishes[g.id] = g
		_garnish_order.append(g.id)


func _register_course_synergies() -> void:
	var list: Array[Dictionary] = [
		{
			"id": "course_bakery", "name": "焦香烘焙坊", "short": "烘焙4+", "accent": "bakery",
			"req": "盘面拥有 ≥4 道烘焙料理",
			"bonus": "战斗中每 4 秒额外恢复 +1.2 火候并叠 +1 层炙烤。",
		},
		{
			"id": "course_dessert", "name": "甜蜜下午茶", "short": "甜品4+", "accent": "dessert",
			"req": "盘面拥有 ≥4 道甜品料理",
			"bonus": "开战自带 +12 甜蜜护盾，且护盾存在时全体料理冷却速度 +8%。",
		},
		{
			"id": "course_spice", "name": "滚烫川湘宴", "short": "辛香4+", "accent": "spice",
			"req": "盘面拥有 ≥4 道辛香料理",
			"bonus": "辛香灼烧跳伤间隔缩短至 1.1 秒，且全队暴击率 +10%。",
		},
		{
			"id": "course_feast", "name": "满汉全席", "short": "四系齐聚", "accent": "legend",
			"req": "烘焙 / 甜品 / 辛香 / 招财 4 系各 ≥1 道",
			"bonus": "所有【传说融合】料理触发时，额外追加 1 发全属性美味彩弹！",
		},
		{
			"id": "course_chef_select", "name": "主厨精选", "short": "精锐大菜", "accent": "fortune",
			"req": "盘面料理 ≤5 道且总占格 ≥14 格",
			"bonus": "所有多格大菜（≥2格）暴击率 +20% 且最终美味伤害 +28%！",
		},
	]
	for d: Dictionary in list:
		var s := V2Types.CourseSynergyDef.new()
		s.id = str(d["id"])
		s.display_name = str(d["name"])
		s.short_label = str(d["short"])
		s.accent_key = str(d["accent"])
		s.requirement_desc = str(d["req"])
		s.bonus_desc = str(d["bonus"])
		_synergies[s.id] = s
		_synergy_order.append(s.id)


func _register_customers() -> void:
	var defs: Array[Dictionary] = [
		{
			"stage": 1, "id": "pudding_slime", "name": "布丁史莱姆", "boss": false,
			"cd": 3.8, "atk": 15.0, "chill": 0, "shield": 12.0,
			"skill_id": "", "desc": "软萌食客：每隔 3.8s 轻轻催一次单，轻松热身！",
		},
		{
			"stage": 2, "id": "mochi_hamster", "name": "团子仓鼠", "boss": false,
			"cd": 3.5, "atk": 24.0, "chill": 0, "shield": 28.0,
			"skill_id": "", "desc": "爱囤食物的小仓鼠：催单时会鼓起 28 点小挑剔盾。",
		},
		{
			"stage": 3, "id": "sweet_cat_boss", "name": "嗜甜猫团子", "boss": true,
			"cd": 3.1, "atk": 34.0, "chill": 2, "shield": 62.0,
			"skill_id": "picky_chill", "desc": "挑食首领：每 2 次催单霜冻随机 2 件料理 3.5s（减速 55%，炙烤可融冰）并叠 62 盾！",
		},
		{
			"stage": 4, "id": "cloud_sheep", "name": "云朵绵羊", "boss": false,
			"cd": 3.0, "atk": 42.0, "chill": 1, "shield": 85.0,
			"skill_id": "", "desc": "软绵绵却很挑口感：每次催单吹出 1 层凉风并叠 85 盾。",
		},
		{
			"stage": 5, "id": "caramel_bear", "name": "焦糖小熊", "boss": false,
			"cd": 2.75, "atk": 70.0, "chill": 2, "shield": 145.0,
			"skill_id": "", "desc": "食量渐大的大胃小熊，催单节奏更快、盾更厚！",
		},
		{
			"stage": 6, "id": "ember_dragon_boss", "name": "喷火小幼龙", "boss": true,
			"cd": 2.55, "atk": 94.0, "chill": 3, "shield": 230.0,
			"skill_id": "dragon_roar", "desc": "挑食首领：饱食过半触发【龙息咆哮】，清 5 层炙烤、砸出重击并立刻叠 140 蓝盾！",
		},
		{
			"stage": 7, "id": "starlight_unicorn", "name": "星空独角兽", "boss": false,
			"cd": 2.5, "atk": 110.0, "chill": 3, "shield": 300.0,
			"skill_id": "", "desc": "高贵食客：自带厚重星光挑剔盾，推荐融合传说大菜破防！",
		},
		{
			"stage": 8, "id": "sweet_cat_boss", "name": "皇家猫团子·真", "boss": true,
			"cd": 2.35, "atk": 132.0, "chill": 4, "shield": 400.0,
			"skill_id": "royal_chill", "desc": "精英首领：蓝盾存续期间每受击 3 次反弹 1 层凉掉，急需爆发破盾或必杀破局！",
		},
		{
			"stage": 9, "id": "caramel_bear", "name": "美食评审熊", "boss": false,
			"cd": 2.25, "atk": 154.0, "chill": 4, "shield": 510.0,
			"skill_id": "", "desc": "严苛的米其林评审员，全维度检验你的背包构筑！",
		},
		{
			"stage": 10, "id": "cake_dragon_boss", "name": "大胃王蛋糕龙", "boss": true,
			"cd": 2.05, "atk": 182.0, "chill": 5, "shield": 660.0,
			"skill_id": "final_feast", "desc": "终极首领：饱食过半进入【暴食二阶段】提速 18% 并叠 280 盾，但受暴击伤害 +25%！",
		},
	]
	for i: int in range(defs.size()):
		var d: Dictionary = defs[i]
		var c := V2Types.CustomerDef.new()
		c.stage = int(d["stage"])
		c.id = str(d["id"])
		c.display_name = str(d["name"])
		c.is_boss = bool(d["boss"])
		c.target_hunger = STAGE_HUNGERS[i]
		c.attack_cd = float(d["cd"])
		c.attack_damage = float(d["atk"])
		c.chill_per_attack = int(d["chill"])
		c.shield_per_attack = float(d["shield"])
		c.boss_skill_id = str(d["skill_id"])
		c.boss_skill_desc = str(d["desc"])
		c.sprite_path = "res://assets/sprites/customers/%s.png" % c.id
		_customers.append(c)


func get_dish(id: String) -> V2Types.DishDef:
	if _dishes.has(id):
		return _dishes[id] as V2Types.DishDef
	return null


func get_all_base_dish_ids() -> Array[String]:
	return _base_dish_order.duplicate()


func get_all_fusion_dish_ids() -> Array[String]:
	return _fusion_dish_order.duplicate()


func get_all_dish_ids() -> Array[String]:
	var all: Array[String] = _base_dish_order.duplicate()
	for fid: String in _fusion_dish_order:
		all.append(fid)
	return all


func get_shop_dish_pool(max_tier: int) -> Array[V2Types.DishDef]:
	var out: Array[V2Types.DishDef] = []
	for id: String in _base_dish_order:
		var def: V2Types.DishDef = _dishes[id] as V2Types.DishDef
		if def.tier <= max_tier:
			out.append(def)
	return out


func get_pouch(id: String) -> V2Types.PouchDef:
	if _pouches.has(id):
		return _pouches[id] as V2Types.PouchDef
	return null


func get_all_pouch_ids() -> Array[String]:
	return _pouch_order.duplicate()


func get_all_recipes() -> Array[V2Types.FusionRecipe]:
	return _recipes.duplicate()


func find_recipe_for_pair(id_a: String, id_b: String) -> V2Types.FusionRecipe:
	for rec: V2Types.FusionRecipe in _recipes:
		if (rec.ingredient_a == id_a and rec.ingredient_b == id_b) or (rec.ingredient_a == id_b and rec.ingredient_b == id_a):
			return rec
	return null


func get_recipes_involving(dish_id: String) -> Array[V2Types.FusionRecipe]:
	var out: Array[V2Types.FusionRecipe] = []
	for rec: V2Types.FusionRecipe in _recipes:
		if rec.ingredient_a == dish_id or rec.ingredient_b == dish_id:
			out.append(rec)
	return out


func get_chef(id: String) -> V2Types.ChefDef:
	if _chefs.has(id):
		return _chefs[id] as V2Types.ChefDef
	return _chefs["bobo"] as V2Types.ChefDef


func get_all_chef_ids() -> Array[String]:
	return _chef_order.duplicate()


func get_relic(id: String) -> V2Types.RelicDef:
	if _relics.has(id):
		return _relics[id] as V2Types.RelicDef
	return null


func get_all_relic_ids() -> Array[String]:
	return _relic_order.duplicate()


func get_garnish(id: String) -> V2Types.GarnishDef:
	if _garnishes.has(id):
		return _garnishes[id] as V2Types.GarnishDef
	return null


func get_all_garnish_ids() -> Array[String]:
	return _garnish_order.duplicate()


func get_course_synergy(id: String) -> V2Types.CourseSynergyDef:
	if _synergies.has(id):
		return _synergies[id] as V2Types.CourseSynergyDef
	return null


func get_all_course_synergy_ids() -> Array[String]:
	return _synergy_order.duplicate()


func _register_events() -> void:
	var raw_events: Array[Dictionary] = [
		{
			"id": "stove_upgrade",
			"title": "铁匠灶台改造师",
			"subtitle": "便当盘功能格升级",
			"story": "一位戴着护目镜的烘焙工匠敲开了后厨门，愿意趁打烊间隙把你的普通暖木格改造成魔法功能格！",
			"accent": "bakery",
			"options": [
				{"id": "upgrade_2_free", "title": "免费改造 2 格", "desc": "将盘面 2 格普通暖木格随机升格为疾风/糖霜/聚宝格。", "tag": "免费", "cost": 0},
				{"id": "upgrade_3_paid", "title": "精工改造 3 格", "desc": "花费 4 金，一口气将 3 格暖木格升格为高级功能格！", "tag": "-4金", "cost": 4},
				{"id": "take_gold", "title": "婉拒并收下小费", "desc": "暂不改造，直接领取 +5 金币充实货架预算。", "tag": "+5金", "cost": 0},
			],
		},
		{
			"id": "midnight_market",
			"title": "深夜秘密食材摊",
			"subtitle": "稀有货源限时淘货",
			"story": "月光下推着小木车的神秘商贩掀开餐布，里面摆着平时商店难得一见的顶级食材！",
			"accent": "fortune",
			"options": [
				{"id": "buy_epic_half", "title": "4金盲抽史诗料理", "desc": "花费 4 金直接获得 1 件随机史诗料理（原价 8 金，自动落盘或入备菜区）！", "tag": "-4金", "cost": 4},
				{"id": "free_rare", "title": "免费试吃稀有料理", "desc": "不花一分钱，随机带走 1 件当前阶段可用的稀有料理。", "tag": "免费", "cost": 0},
				{"id": "free_reroll_gold", "title": "换取熟客代金券", "desc": "获得 +4 金币，且本轮获得 1 次免费商店刷新！", "tag": "+4金+刷新", "cost": 0},
			],
		},
		{
			"id": "warm_regular",
			"title": "暖心熟客回访",
			"subtitle": "口碑修复与补给",
			"story": "之前光顾过的老食客专程送来感谢信和手作花束，整个烘焙屋都暖洋洋的！",
			"accent": "dessert",
			"options": [
				{"id": "heal_heart", "title": "收下五星好评", "desc": "立刻恢复 +1 颗口碑红心（若红心已满，改为领取 +10 金币）！", "tag": "+1红心", "cost": 0},
				{"id": "next_shield", "title": "甜品祝福护盾", "desc": "下一场战斗开局自带 +42 点甜蜜护盾，稳扛高压挑食！", "tag": "下关+42盾", "cost": 0},
				{"id": "take_tip", "title": "收下丰厚小费", "desc": "立刻获得 +7 金币，快速凑齐下一道传说融合。", "tag": "+7金", "cost": 0},
			],
		},
		{
			"id": "chef_whetstone",
			"title": "传世厨神磨刀石",
			"subtitle": "永久强化招牌料理",
			"story": "你在旧橱柜深处找到一块散发焦糖香气的磨刀石，用它打磨的厨具能永久提升料理风味！",
			"accent": "spice",
			"options": [
				{"id": "buff_two", "title": "均衡打磨 2 件料理", "desc": "使盘面随机 2 件料理永久 +6 美味值（融合也能完整继承）！", "tag": "2件永久+6伤", "cost": 0},
				{"id": "buff_ace", "title": "极致强化王牌主菜", "desc": "使盘面星级/价值最高的 1 件料理永久 +12 美味值！", "tag": "王牌永久+12伤", "cost": 0},
				{"id": "sell_stone", "title": "转卖给收藏家", "desc": "立刻获得 +6 金币，直接去商店扩充阵型。", "tag": "+6金", "cost": 0},
			],
		},
		{
			"id": "fusion_cauldron",
			"title": "神秘融合坩埚",
			"subtitle": "传说融合加速器",
			"story": "一口咕嘟冒泡的黄金坩埚出现在料理台中央，仿佛在呼唤两件食材碰撞出奇迹！",
			"accent": "legend",
			"options": [
				{"id": "fuse_or_gift", "title": "启动黄金坩埚", "desc": "立刻免费催熟盘面全部金色融合线；若暂无融合线，则赠你 1 件可与当前盘面融合的配方素材！", "tag": "融合/送素材", "cost": 0},
				{"id": "heat_luck_buff", "title": "汲取坩埚余温", "desc": "下一场战斗开局自带 +5 层炙烤与 +3 层幸运！", "tag": "下关强Buff", "cost": 0},
				{"id": "skim_gold", "title": "捞取锅底金币", "desc": "稳妥捞出 +6 金币收入囊中。", "tag": "+6金", "cost": 0},
			],
		},
		{
			"id": "michelin_bet",
			"title": "米其林暗访赌局",
			"subtitle": "高风险换高回报",
			"story": "戴着高帽的神秘评审向你下战书：敢不敢接下加量订单，赢下额外主厨秘技?",
			"accent": "spice",
			"options": [
				{"id": "accept_bet", "title": "接下加量赌约！", "desc": "下一关食客饱食度 +25%，但你立刻额外进入一次【主厨秘技 3 选 1】！", "tag": "立刻选秘技", "cost": 0},
				{"id": "half_bet", "title": "先付 5 金买秘籍", "desc": "花费 5 金稳妥换取 +10 美味给王牌料理 + 下关开战 3 层幸运。", "tag": "-5金强强化", "cost": 5},
				{"id": "decline_bet", "title": "稳健经营为上", "desc": "婉拒赌约，安稳领取 +5 金币继续运营。", "tag": "+5金", "cost": 0},
			],
		},
		{
			"id": "spice_jar",
			"title": "时光调味罐",
			"subtitle": "战前秘制调料",
			"story": "架子上三只发光的玻璃调味罐微微震动，撒一点就能让下一场对局火力全开！",
			"accent": "bakery",
			"options": [
				{"id": "stam_boost", "title": "猛火浓缩油", "desc": "下一场战斗火候回复速度 +0.85/秒 且上限 +2.0，高频连射绝不卡火！", "tag": "下关强回能", "cost": 0},
				{"id": "crit_spice", "title": "星光椒盐粉", "desc": "下一场战斗开局自带 +5 层幸运（+25%暴击）并给食客先挂 6 层辛香！", "tag": "下关暴击灼烧", "cost": 0},
				{"id": "sell_jars", "title": "打包卖掉调味罐", "desc": "稳稳换取 +6 金币投入商店运营。", "tag": "+6金", "cost": 0},
			],
		},
		{
			"id": "pouch_workshop",
			"title": "便当工坊特惠",
			"subtitle": "格子袋扩容专场",
			"story": "木工师傅刚做好一批崭新的便当功能格，愿意优先送给手艺最好的主厨！",
			"accent": "dessert",
			"options": [
				{"id": "free_pouch", "title": "免费领随机格子袋", "desc": "立刻免费获得 1 个可用功能格子袋并进入拼装（若盘面已满改为 +9 金）！", "tag": "免费拼袋", "cost": 0},
				{"id": "liquidation", "title": "高价清仓备菜区", "desc": "将备菜区全部料理按 150% 高价收购（若备菜区为空则保底 +6 金）！", "tag": "150%收购", "cost": 0},
				{"id": "take_coins", "title": "直接领工坊补贴", "desc": "领取 +5 金币，并获得 1 次免费刷新商店机会。", "tag": "+5金+刷新", "cost": 0},
			],
		},
	]
	for raw: Dictionary in raw_events:
		var ev := V2Types.KitchenEventDef.new()
		ev.id = str(raw["id"])
		ev.title = str(raw["title"])
		ev.subtitle = str(raw["subtitle"])
		ev.story = str(raw["story"])
		ev.accent_key = str(raw["accent"])
		var opts: Array = raw["options"] as Array
		for o_raw_v: Variant in opts:
			var o_raw: Dictionary = o_raw_v as Dictionary
			var opt := V2Types.KitchenEventOption.new()
			opt.id = str(o_raw["id"])
			opt.title = str(o_raw["title"])
			opt.desc = str(o_raw["desc"])
			opt.tag = str(o_raw["tag"])
			opt.gold_cost = int(o_raw["cost"])
			ev.options.append(opt)
		_events[ev.id] = ev
		_event_order.append(ev.id)


func get_event(id: String) -> V2Types.KitchenEventDef:
	if _events.has(id):
		return _events[id] as V2Types.KitchenEventDef
	return null


func get_all_event_ids() -> Array[String]:
	return _event_order.duplicate()


func get_all_events() -> Array[V2Types.KitchenEventDef]:
	var out: Array[V2Types.KitchenEventDef] = []
	for eid: String in _event_order:
		out.append(_events[eid] as V2Types.KitchenEventDef)
	return out


static func get_ascension_def(level: int) -> Dictionary:
	var lv: int = clampi(level, 0, V2Types.MAX_ASCENSION)
	match lv:
		1:
			return {
				"level": 1, "name": "1★ 挑剔食客",
				"short": "饱食+18% · 蓝盾+20%",
				"desc": "食客胃口与挑剔盾全面提升（饱食+18%、蓝盾+20%），厨神星收益 +20%。",
				"hunger_mult": 1.18, "atk_mult": 1.0, "shield_mult": 1.20,
				"max_hearts": 5, "start_chill": 0, "reroll_extra": 0, "consolation_delta": 0,
				"frenzy_sec": V2Types.FRENZY_START_SEC, "star_mult": 1.20,
			}
		2:
			return {
				"level": 2, "name": "2★ 严苛口碑",
				"short": "4红心 · 催单+15%",
				"desc": "继承 1★；初始与上限红心降至 4 颗，食客催单伤害 +15%，厨神星收益 +40%。",
				"hunger_mult": 1.18, "atk_mult": 1.15, "shield_mult": 1.20,
				"max_hearts": 4, "start_chill": 0, "reroll_extra": 0, "consolation_delta": 0,
				"frenzy_sec": V2Types.FRENZY_START_SEC, "star_mult": 1.40,
			}
		3:
			return {
				"level": 3, "name": "3★ 冰霜厨房",
				"short": "开战2凉掉 · Boss强化",
				"desc": "继承 2★；每场开战自带 2 层凉掉且 4 大 Boss 机制全面增强，厨神星收益 +60%。",
				"hunger_mult": 1.24, "atk_mult": 1.18, "shield_mult": 1.28,
				"max_hearts": 4, "start_chill": 2, "reroll_extra": 0, "consolation_delta": 0,
				"frenzy_sec": V2Types.FRENZY_START_SEC, "star_mult": 1.60,
			}
		4:
			return {
				"level": 4, "name": "4★ 物价飞涨",
				"short": "刷新+1金 · 安慰-2金",
				"desc": "继承 3★；商店基础刷新 +1 金且败北安慰金 -2 金，考验极致运营，厨神星收益 +85%。",
				"hunger_mult": 1.28, "atk_mult": 1.22, "shield_mult": 1.32,
				"max_hearts": 4, "start_chill": 2, "reroll_extra": 1, "consolation_delta": -2,
				"frenzy_sec": V2Types.FRENZY_START_SEC, "star_mult": 1.85,
			}
		5:
			return {
				"level": 5, "name": "5★ 终极米其林",
				"short": "饱食+38% · 15s狂热",
				"desc": "终极厨王试炼！饱食 +38%、攻击 +30%、蓝盾 +40% 且 15 秒提前进入狂热，厨神星收益 +120%！",
				"hunger_mult": 1.38, "atk_mult": 1.30, "shield_mult": 1.40,
				"max_hearts": 4, "start_chill": 2, "reroll_extra": 1, "consolation_delta": -2,
				"frenzy_sec": V2Types.ASC5_FRENZY_START_SEC, "star_mult": 2.20,
			}
		_:
			return {
				"level": 0, "name": "0★ 常规营业",
				"short": "标准难度 · 5颗红心",
				"desc": "标准 10 关主线与 4 大 Boss 机制挑战；通关后解锁 1★ 米其林进阶难度！",
				"hunger_mult": 1.0, "atk_mult": 1.0, "shield_mult": 1.0,
				"max_hearts": 5, "start_chill": 0, "reroll_extra": 0, "consolation_delta": 0,
				"frenzy_sec": V2Types.FRENZY_START_SEC, "star_mult": 1.0,
			}


static func get_status_encyclopedia(status_key: String) -> Dictionary:
	match status_key:
		"heat":
			return {
				"title": "炙烤（全队加速）",
				"formula": "每 1 层使全体料理冷却速度 +3%（上限 +150%）。",
				"tip": "烘焙料理可高频叠层；触发带炙烤的料理还能加速融化 Boss 霜冻；波波每叠 5 层发射焦糖火球！",
			}
		"sweet":
			return {
				"title": "甜蜜（甜品增伤）",
				"formula": "每 1 层使所有【甜品】流派料理每次触发额外 +1.5 基础美味值。",
				"tip": "甜品料理常同步叠加护盾与甜蜜，搭配露露护盾反击流越打越疼！",
			}
		"spice":
			return {
				"title": "辛香（灼烧持续伤害）",
				"formula": "挂在食客身上：每 1.5 秒造成「层数 × 2.5」美味灼烧伤害（并减少 1 层）。",
				"tip": "红油辣椒碟、金箔糖霜星与传说辣锅可直接按当前层数 2.2×～3.5× 瞬间引爆巨额伤害！",
			}
		"luck":
			return {
				"title": "幸运（暴击率提升）",
				"formula": "基础暴击率 8%，每 1 层幸运额外 +5% 暴击率（最高 90%），默认暴击倍率 1.75×。",
				"tip": "搭配秘技【星厨暴击】可将暴击倍率提升至 2.10×，轻松炸出满屏金红暴击大字！",
			}
		"chill":
			return {
				"title": "凉掉（负面减速）",
				"formula": "食客挑食施加的减益：每 1 层使全体料理减速 -4%（上限 -45%）。",
				"tip": "迷你烘焙炉、可颂酥桥、魔法铸铁锅与波波必杀技均可主动驱散凉掉层数！",
			}
		"gold":
			return {
				"title": "招财（战中掉金）",
				"formula": "战斗中由招财料理、聚宝木盒或阿福必杀产出的金币，战后 100% 计入钱包并吃利息！",
				"tip": "每持有 10 金过关 +1 利息（上限 +5，秘技可提至 +8）；阿福持有金币越高全队伤害越猛！",
			}
		_:
			return {"title": "状态说明", "formula": "战斗实时状态。", "tip": ""}


func get_customer_for_stage(stage: int, ascension: int = 0) -> V2Types.CustomerDef:
	var s: int = maxi(1, stage)
	var asc_def: Dictionary = get_ascension_def(ascension)
	var h_mult: float = float(asc_def.get("hunger_mult", 1.0))
	var atk_mult: float = float(asc_def.get("atk_mult", 1.0))
	var sh_mult: float = float(asc_def.get("shield_mult", 1.0))

	var base_c: V2Types.CustomerDef = null
	if s <= _customers.size():
		var src: V2Types.CustomerDef = _customers[s - 1]
		base_c = V2Types.CustomerDef.new()
		base_c.stage = src.stage
		base_c.id = src.id
		base_c.display_name = src.display_name
		base_c.is_boss = src.is_boss
		base_c.target_hunger = roundf(src.target_hunger * h_mult)
		base_c.attack_cd = src.attack_cd
		base_c.attack_damage = roundf(src.attack_damage * atk_mult)
		base_c.chill_per_attack = src.chill_per_attack
		base_c.shield_per_attack = roundf(src.shield_per_attack * sh_mult)
		base_c.boss_skill_id = src.boss_skill_id
		base_c.boss_skill_desc = src.boss_skill_desc
		base_c.sprite_path = src.sprite_path
		return base_c

	# Endless mode (Stage 11+): scale smoothly from Stage 10 baseline (fixing v1.0.0 drop-off bug!)
	var k: int = s - _customers.size()
	var tpl: V2Types.CustomerDef = _customers[posmod(s - 1, _customers.size())]
	var s10: V2Types.CustomerDef = _customers[_customers.size() - 1]
	var e := V2Types.CustomerDef.new()
	e.stage = s
	e.id = tpl.id
	e.display_name = "%s · 无尽%d" % [tpl.display_name, k]
	e.is_boss = tpl.is_boss
	e.boss_skill_id = tpl.boss_skill_id
	e.boss_skill_desc = tpl.boss_skill_desc
	e.sprite_path = tpl.sprite_path

	var h: float = s10.target_hunger * pow(ENDLESS_HUNGER_FACTOR, float(k)) * h_mult
	var atk: float = s10.attack_damage * pow(1.11, float(k)) * atk_mult
	var sh: float = s10.shield_per_attack * pow(1.15, float(k)) * sh_mult
	e.target_hunger = roundf(h)
	e.attack_cd = maxf(1.65, s10.attack_cd - float(k) * 0.04)
	e.attack_damage = roundf(atk)
	e.chill_per_attack = s10.chill_per_attack + int(k / 3)
	e.shield_per_attack = roundf(sh)
	return e
