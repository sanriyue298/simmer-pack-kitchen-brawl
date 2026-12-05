class_name ItemCatalog
extends RefCounted

const STAGE_HUNGERS: Array[float] = [
	280.0, 620.0, 1300.0, 2500.0, 4400.0,
	7200.0, 11200.0, 16500.0, 23000.0, 31500.0,
]
const ENDLESS_HUNGER_FACTOR: float = 1.32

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


func _init() -> void:
	_register_base_dishes()
	_register_fusion_dishes_and_recipes()
	_register_pouches()
	_register_chefs()
	_register_relics()
	_register_customers()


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
			"desc": "核心火源：0耗火候，叠1层🔥炙烤并驱散凉掉；★位料理加速 +16%。",
		},
		{
			"id": "butter_splitter", "name": "黄油分流块", "arch": B, "rarity": C, "tier": 1, "cost": 4, "shape": S1,
			"cd": 2.5, "stam_cost": 0.0, "stam_gain": 0.65, "dmg": 6.0, "heat": 1,
			"stars": [LT, RT], "star_nb_dmg": 4.0, "star_nb_haste": 0.10,
			"desc": "丝滑黄油引擎：回火候+叠炙烤；左右★位料理 +4美味并加速 +10%。",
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
			"desc": "极速连打器：1.65s超快冷却，与三向★位双向提速！",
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
			"desc": "甜品回能盾牌：0耗火候并恢复 +0.95 火候、+7 护盾，为★位提速。",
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
			"desc": "挂2层🌶️辛香灼烧；左右★位料理命中时额外附带 +1 层辛香！",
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
			"desc": "1×2顶级回能茶饮：狂回火候+幸运；火候溢出时额外砸出 +9 美味！",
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
			"desc": "【传说融合】0耗回火候+双发黄油火球+2层🔥炙烤；四向★位加速 +28% 且 +6 美味！",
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
			"desc": "【传说融合】1.45s超频铁锅双连击，狂叠3层🔥炙烤并全面净化凉掉！",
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
			"desc": "【传说融合】高频叠4层🌶️辛香+3层🍀幸运，四向★位料理全部附魔 +2 辛香！",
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
			"desc": "【传说融合】终极火候永动机！火候溢出转化 +18 美味爆伤，周围提速 +24%！",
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
	c2.passive_desc = "自带2格糖霜托盘；每吸收 22 点护盾即反击 22 美味值并获得 1 层🍀幸运（单次受击最多触发 2 次）！"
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
	c3.portrait_path = "res://assets/sprites/chefs/afu.png"
	_chefs[c3.id] = c3
	_chef_order.append(c3.id)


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


func _register_customers() -> void:
	var defs: Array[Dictionary] = [
		{
			"stage": 1, "id": "pudding_slime", "name": "布丁史莱姆", "boss": false,
			"cd": 3.8, "atk": 15.0, "chill": 0, "shield": 10.0,
			"skill_id": "", "desc": "软萌食客：每隔 3.8s 轻轻催一次单，轻松热身！",
		},
		{
			"stage": 2, "id": "mochi_hamster", "name": "团子仓鼠", "boss": false,
			"cd": 3.5, "atk": 22.0, "chill": 0, "shield": 25.0,
			"skill_id": "", "desc": "爱囤食物的小仓鼠：催单时会鼓起 25 点小挑剔盾。",
		},
		{
			"stage": 3, "id": "sweet_cat_boss", "name": "嗜甜猫团子", "boss": true,
			"cd": 3.2, "atk": 30.0, "chill": 2, "shield": 48.0,
			"skill_id": "picky_chill", "desc": "挑食 Boss：每次嫌弃会施加 2 层🧊凉掉减速并生成 48 点挑剔盾！",
		},
		{
			"stage": 4, "id": "cloud_sheep", "name": "云朵绵羊", "boss": false,
			"cd": 3.1, "atk": 36.0, "chill": 1, "shield": 68.0,
			"skill_id": "", "desc": "软绵绵却很挑口感：每次催单吹出 1 层凉风并叠 68 盾。",
		},
		{
			"stage": 5, "id": "caramel_bear", "name": "焦糖小熊", "boss": false,
			"cd": 2.8, "atk": 54.0, "chill": 2, "shield": 120.0,
			"skill_id": "", "desc": "食量渐大的大胃小熊，催单节奏更快！",
		},
		{
			"stage": 6, "id": "ember_dragon_boss", "name": "喷火小幼龙", "boss": true,
			"cd": 2.6, "atk": 72.0, "chill": 3, "shield": 190.0,
			"skill_id": "dragon_roar", "desc": "挑食 Boss：高频咆哮猛扣口碑并叠 190 盾，考验爆发与护盾！",
		},
		{
			"stage": 7, "id": "starlight_unicorn", "name": "星空独角兽", "boss": false,
			"cd": 2.6, "atk": 84.0, "chill": 3, "shield": 250.0,
			"skill_id": "", "desc": "高贵食客：自带厚重星光挑剔盾，推荐融合传说大菜破防！",
		},
		{
			"stage": 8, "id": "sweet_cat_boss", "name": "皇家猫团子·真", "boss": true,
			"cd": 2.4, "atk": 102.0, "chill": 4, "shield": 340.0,
			"skill_id": "royal_chill", "desc": "精英 Boss：强力 4 层🧊冰冷挑剔，急需炽热烘焙或传说融合破局！",
		},
		{
			"stage": 9, "id": "caramel_bear", "name": "美食评审熊", "boss": false,
			"cd": 2.3, "atk": 118.0, "chill": 3, "shield": 430.0,
			"skill_id": "", "desc": "严苛的米其林评审员，全维度检验你的背包构筑！",
		},
		{
			"stage": 10, "id": "cake_dragon_boss", "name": "大胃王蛋糕龙", "boss": true,
			"cd": 2.1, "atk": 142.0, "chill": 5, "shield": 580.0,
			"skill_id": "final_feast", "desc": "终极 Boss：终极食神考验！高频猛击+580盾+5层凉掉，用满编传说大菜喂饱它！",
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


func get_customer_for_stage(stage: int) -> V2Types.CustomerDef:
	var s: int = maxi(1, stage)
	if s <= _customers.size():
		return _customers[s - 1]
	var tpl: V2Types.CustomerDef = _customers[posmod(s - 1, _customers.size())]
	var e := V2Types.CustomerDef.new()
	e.stage = s
	e.id = tpl.id
	e.display_name = "%s · 无尽%d" % [tpl.display_name, s - _customers.size()]
	e.is_boss = tpl.is_boss
	e.boss_skill_id = tpl.boss_skill_id
	e.boss_skill_desc = tpl.boss_skill_desc
	e.sprite_path = tpl.sprite_path
	var h: float = STAGE_HUNGERS[STAGE_HUNGERS.size() - 1]
	var atk: float = tpl.attack_damage
	var sh: float = tpl.shield_per_attack
	for _k: int in range(s - _customers.size()):
		h *= ENDLESS_HUNGER_FACTOR
		atk *= 1.12
		sh *= 1.18
	e.target_hunger = roundf(h)
	e.attack_cd = maxf(2.2, tpl.attack_cd - float(s - _customers.size()) * 0.06)
	e.attack_damage = roundf(atk)
	e.chill_per_attack = tpl.chill_per_attack
	e.shield_per_attack = roundf(sh)
	return e
