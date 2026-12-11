class_name V2Types
extends RefCounted

enum Archetype {
	BAKERY = 0,
	DESSERT = 1,
	SPICE = 2,
	FORTUNE = 3,
}

enum Rarity {
	COMMON = 0,
	RARE = 1,
	EPIC = 2,
	LEGENDARY = 3,
}

enum ShapeKind {
	CELL_1X1 = 0,
	BAR_1X2 = 1,
	L_3 = 2,
	SQUARE_2X2 = 3,
}

enum CellKind {
	LOCKED = 0,
	NORMAL = 1,
	HASTE = 2,
	SWEET = 3,
	FORTUNE = 4,
	SPICE_GRILL = 5,
}

enum Status {
	HEAT = 0,
	SWEET = 1,
	SPICE = 2,
	LUCK = 3,
	CHILL = 4,
}

const GRID_COLS: int = 6
const GRID_ROWS: int = 5
const STORAGE_CAPACITY: int = 4
const MAX_STAR: int = 3
const MAX_HEARTS: int = 5
const MAX_STORY_STAGE: int = 10
const MAX_ASCENSION: int = 5
const FRENZY_START_SEC: float = 18.0
const ASC5_FRENZY_START_SEC: float = 15.0
const MAX_BATTLE_SEC: float = 45.0
const BOSS_FROST_DURATION: float = 3.5
const ULTIMATE_MAX_CHARGE: float = 100.0
const MAX_GARNISHES_PER_DISH: int = 2
const MAX_RELAY_PER_SEC: int = 3

const ORTHO_DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
]


static func shape_base_cells(kind: int) -> Array[Vector2i]:
	match kind:
		ShapeKind.BAR_1X2:
			return [Vector2i(0, 0), Vector2i(1, 0)]
		ShapeKind.L_3:
			return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]
		ShapeKind.SQUARE_2X2:
			return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
		_:
			return [Vector2i(0, 0)]


static func _rotate_point_cw(p: Vector2i, quarter_turns: int) -> Vector2i:
	var turns: int = posmod(quarter_turns, 4)
	var cur: Vector2i = p
	for _i: int in range(turns):
		cur = Vector2i(-cur.y, cur.x)
	return cur


static func _shape_min_corner_after_rot(kind: int, quarter_turns: int) -> Vector2i:
	var cells: Array[Vector2i] = shape_base_cells(kind)
	var min_x: int = 999
	var min_y: int = 999
	for c: Vector2i in cells:
		var rp: Vector2i = _rotate_point_cw(c, quarter_turns)
		min_x = mini(min_x, rp.x)
		min_y = mini(min_y, rp.y)
	return Vector2i(min_x, min_y)


static func rotate_shape(kind: int, quarter_turns: int) -> Array[Vector2i]:
	var turns: int = posmod(quarter_turns, 4)
	var cells: Array[Vector2i] = shape_base_cells(kind)
	if turns == 0:
		return cells
	var min_corner: Vector2i = _shape_min_corner_after_rot(kind, turns)
	var out: Array[Vector2i] = []
	for c: Vector2i in cells:
		var rp: Vector2i = _rotate_point_cw(c, turns)
		out.append(rp - min_corner)
	return out


static func rotate_star_offsets(offsets: Array[Vector2i], shape_kind: int, quarter_turns: int) -> Array[Vector2i]:
	var turns: int = posmod(quarter_turns, 4)
	if turns == 0:
		return offsets.duplicate()
	var min_corner: Vector2i = _shape_min_corner_after_rot(shape_kind, turns)
	var out: Array[Vector2i] = []
	for off: Vector2i in offsets:
		var rp: Vector2i = _rotate_point_cw(off, turns)
		out.append(rp - min_corner)
	return out


static func archetype_label(arch: int) -> String:
	match arch:
		Archetype.BAKERY:
			return "烘焙"
		Archetype.DESSERT:
			return "甜品"
		Archetype.SPICE:
			return "香料"
		Archetype.FORTUNE:
			return "招财"
		_:
			return "通用"


static func rarity_label(rarity: int) -> String:
	match rarity:
		Rarity.COMMON:
			return "普通"
		Rarity.RARE:
			return "稀有"
		Rarity.EPIC:
			return "史诗"
		Rarity.LEGENDARY:
			return "传说"
		_:
			return "普通"


static func cell_kind_label(kind: int) -> String:
	match kind:
		CellKind.HASTE:
			return "疾风烤盘"
		CellKind.SWEET:
			return "糖霜托盘"
		CellKind.FORTUNE:
			return "聚宝木盒"
		CellKind.SPICE_GRILL:
			return "猛火铁板"
		CellKind.NORMAL:
			return "暖木格"
		_:
			return "未解锁"


class DishDef extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var archetype: int = Archetype.BAKERY
	var rarity: int = Rarity.COMMON
	var tier: int = 1
	var cost: int = 3
	var shape_kind: int = ShapeKind.CELL_1X1

	# Fusion metadata (for legendary cross-recipe dishes)
	var is_fusion: bool = false
	var fusion_a: String = ""
	var fusion_b: String = ""

	# Real-time autobattler stats
	var cooldown: float = 2.4
	var stamina_cost: float = 0.6
	var stamina_gain: float = 0.0
	var base_damage: float = 10.0
	var hit_count: int = 1
	var shield_gain: float = 0.0
	var heal_hp: float = 0.0
	var heat_gain: int = 0
	var sweet_gain: int = 0
	var spice_inflict: int = 0
	var luck_gain: int = 0
	var gold_gain: int = 0
	var cleanse_chill: int = 0
	var detonate_spice_mult: float = 0.0
	var detonate_heat_cost: int = 0
	var detonate_heat_bonus: float = 0.0
	var perm_dmg_growth: float = 0.0
	var crit_bonus_per_gold: float = 0.0
	var stamina_overflow_dmg: float = 0.0

	# Star-slot spatial synergy (Backpack Battles core!)
	var star_offsets: Array[Vector2i] = []
	var star_target_archetype: int = -1 # -1 = any dish
	var star_haste_to_neighbors: float = 0.0
	var star_dmg_to_neighbors: float = 0.0
	var star_spice_to_neighbors: int = 0
	var star_self_dmg_per_filled: float = 0.0
	var star_self_haste_per_filled: float = 0.0
	var star_neighbor_perm_growth: float = 0.0

	# Wok-Hei heat relay pipeline (directional cooldown push)
	var relay_offsets: Array[Vector2i] = []
	var relay_cd_boost: float = 0.0

	var description: String = ""
	var sprite_path: String = ""


class DishInstance extends RefCounted:
	var uid: int = 0
	var dish_id: String = ""
	var star: int = 1
	var rotation: int = 0
	var grid_pos: Vector2i = Vector2i(-1, -1)
	var perm_dmg_bonus: float = 0.0
	var paid_cost: int = -1 # -1 = legacy save / starter / merged / fused
	var garnishes: Array[String] = [] # Up to MAX_GARNISHES_PER_DISH distinct garnish IDs
	var extra_star_offsets: Array[Vector2i] = [] # Welded outer star offsets (base rot 0)

	func star_scale() -> float:
		if star <= 1:
			return 1.0
		if star == 2:
			return 1.55
		return 2.35

	func duplicate_instance() -> DishInstance:
		var c := DishInstance.new()
		c.uid = uid
		c.dish_id = dish_id
		c.star = star
		c.rotation = rotation
		c.grid_pos = grid_pos
		c.perm_dmg_bonus = perm_dmg_bonus
		c.paid_cost = paid_cost
		c.garnishes = garnishes.duplicate()
		c.extra_star_offsets = extra_star_offsets.duplicate()
		return c

	func to_dict() -> Dictionary:
		var extra_list: Array[Array] = []
		for off: Vector2i in extra_star_offsets:
			extra_list.append([off.x, off.y])
		return {
			"uid": uid,
			"dish_id": dish_id,
			"star": star,
			"rotation": rotation,
			"grid_x": grid_pos.x,
			"grid_y": grid_pos.y,
			"perm_dmg_bonus": perm_dmg_bonus,
			"paid_cost": paid_cost,
			"garnishes": garnishes.duplicate(),
			"extra_star_offsets": extra_list,
		}

	static func from_dict(d: Dictionary) -> DishInstance:
		var inst := DishInstance.new()
		inst.uid = int(d.get("uid", 0))
		inst.dish_id = str(d.get("dish_id", ""))
		inst.star = clampi(int(d.get("star", 1)), 1, V2Types.MAX_STAR)
		inst.rotation = posmod(int(d.get("rotation", 0)), 4)
		inst.grid_pos = Vector2i(int(d.get("grid_x", -1)), int(d.get("grid_y", -1)))
		inst.perm_dmg_bonus = float(d.get("perm_dmg_bonus", 0.0))
		inst.paid_cost = int(d.get("paid_cost", -1))
		var raw_g: Variant = d.get("garnishes", [])
		if raw_g is Array:
			for gv: Variant in (raw_g as Array):
				var gid: String = str(gv)
				if not gid.is_empty() and not inst.garnishes.has(gid) and inst.garnishes.size() < V2Types.MAX_GARNISHES_PER_DISH:
					inst.garnishes.append(gid)
		var raw_es: Variant = d.get("extra_star_offsets", [])
		if raw_es is Array:
			for ev: Variant in (raw_es as Array):
				if ev is Array:
					var ea: Array = ev as Array
					if ea.size() >= 2:
						var off := Vector2i(int(ea[0]), int(ea[1]))
						if not inst.extra_star_offsets.has(off):
							inst.extra_star_offsets.append(off)
		return inst


class PouchDef extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var cost: int = 3
	var shape_kind: int = ShapeKind.BAR_1X2
	var cell_kind: int = CellKind.NORMAL
	var rarity: int = Rarity.COMMON
	var description: String = ""


class FusionRecipe extends RefCounted:
	var id: String = ""
	var ingredient_a: String = ""
	var ingredient_b: String = ""
	var result_dish_id: String = ""
	var display_name: String = ""
	var summary: String = ""


class FusionLink extends RefCounted:
	var recipe: FusionRecipe = null
	var uid_a: int = -1
	var uid_b: int = -1


class ChefDef extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var title: String = ""
	var archetype_focus: int = Archetype.BAKERY
	var bonus_gold: int = 0
	var starter_cell_kind: int = CellKind.HASTE
	var starter_dishes: Array[String] = []
	var passive_desc: String = ""
	var ult_name: String = ""
	var ult_desc: String = ""
	var portrait_path: String = ""


class RelicDef extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var rarity: int = Rarity.RARE
	var description: String = ""


class GarnishDef extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var short_tag: String = ""
	var rarity: int = Rarity.RARE
	var cost: int = 4
	var accent_key: String = "bakery"
	var description: String = ""


class CourseSynergyDef extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var short_label: String = ""
	var accent_key: String = "bakery"
	var requirement_desc: String = ""
	var bonus_desc: String = ""


class BountyOrder extends RefCounted:
	var id: String = ""
	var kind: String = ""
	var title: String = ""
	var desc: String = ""
	var target_value: float = 0.0
	var reward_kind: String = "gold" # "garnish" | "gold"
	var reward_garnish_id: String = ""
	var reward_gold: int = 3
	var completed: bool = false

	func to_dict() -> Dictionary:
		return {
			"id": id,
			"kind": kind,
			"title": title,
			"desc": desc,
			"target_value": target_value,
			"reward_kind": reward_kind,
			"reward_garnish_id": reward_garnish_id,
			"reward_gold": reward_gold,
			"completed": completed,
		}

	static func from_dict(d: Dictionary) -> BountyOrder:
		if d.is_empty():
			return null
		var b := BountyOrder.new()
		b.id = str(d.get("id", ""))
		b.kind = str(d.get("kind", ""))
		b.title = str(d.get("title", ""))
		b.desc = str(d.get("desc", ""))
		b.target_value = float(d.get("target_value", 0.0))
		b.reward_kind = str(d.get("reward_kind", "gold"))
		b.reward_garnish_id = str(d.get("reward_garnish_id", ""))
		b.reward_gold = maxi(0, int(d.get("reward_gold", 3)))
		b.completed = bool(d.get("completed", false))
		return b


class KitchenEventOption extends RefCounted:
	var id: String = ""
	var title: String = ""
	var desc: String = ""
	var tag: String = ""
	var gold_cost: int = 0


class KitchenEventDef extends RefCounted:
	var id: String = ""
	var title: String = ""
	var subtitle: String = ""
	var story: String = ""
	var accent_key: String = "bakery"
	var options: Array[KitchenEventOption] = []


class CustomerDef extends RefCounted:
	var stage: int = 1
	var id: String = ""
	var display_name: String = ""
	var is_boss: bool = false
	var target_hunger: float = 95.0
	var attack_cd: float = 4.2
	var attack_damage: float = 12.0
	var chill_per_attack: int = 0
	var shield_per_attack: float = 0.0
	var boss_skill_id: String = ""
	var boss_skill_desc: String = ""
	var sprite_path: String = ""


class BattleEvent extends RefCounted:
	var time: float = 0.0
	var kind: String = ""
	var source_uid: int = -1
	var target_uid: int = -1
	var dish_id: String = ""
	var damage: float = 0.0
	var is_crit: bool = false
	var shield: float = 0.0
	var heal: float = 0.0
	var gold: int = 0
	var status_id: int = -1
	var status_delta: int = 0
	var note: String = ""


class ItemBattleStat extends RefCounted:
	var uid: int = -1
	var dish_id: String = ""
	var star: int = 1
	var triggers: int = 0
	var total_damage: float = 0.0
	var total_shield: float = 0.0
	var total_gold: int = 0
	var crits: int = 0
	var stamina_stalls: int = 0


class BattleResult extends RefCounted:
	var won: bool = false
	var duration: float = 0.0
	var final_hunger: float = 0.0
	var target_hunger: float = 0.0
	var chef_hp_left: float = 0.0
	var chef_max_hp: float = 100.0
	var chef_shield_left: float = 0.0
	var gold_earned: int = 0
	var max_combo: int = 0
	var total_crits: int = 0
	var max_spice_reached: int = 0
	var total_relays_triggered: int = 0
	var frenzy_reached: bool = false
	var ultimate_used: bool = false
	var boss_skills_triggered: int = 0
	var active_synergy_ids: Array[String] = []
	var item_stats: Array[ItemBattleStat] = []
	var events: Array[BattleEvent] = []
