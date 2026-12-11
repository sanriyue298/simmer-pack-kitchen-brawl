class_name RunStateV2
extends RefCounted

enum Phase {
	PREP = 0,
	PLACE_POUCH = 1,
	BATTLE = 2,
	RELIC_SELECT = 3,
	VICTORY = 4,
	GAME_OVER = 5,
	EVENT_SELECT = 6,
}

const SHOP_DISH_SLOTS: int = 4
const SHOP_POUCH_SLOT: int = 4
const SHOP_GARNISH_SLOT: int = 5
const SHOP_TOTAL_SLOTS: int = 6 # 4 dishes + 1 pouch slot + 1 garnish bottle slot
const MAX_GARNISH_PANTRY: int = 6
const INITIAL_GOLD: int = 12
const BASE_REROLL_COST: int = 2
const INSTANT_FUSE_COST: int = 2
const MAX_BOARD_UNDO_STEPS: int = 16

var catalog: ItemCatalog
var grid: BagGrid
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var run_seed: int = 0
var chef_id: String = "bobo"
var stage: int = 1
var ascension_level: int = 0
var hearts: int = V2Types.MAX_HEARTS
var max_hearts: int = V2Types.MAX_HEARTS
var gold: int = INITIAL_GOLD
var reroll_cost: int = BASE_REROLL_COST
var free_reroll_available: bool = false
var endless_mode: bool = false
var phase: int = Phase.PREP

var relics: Array[String] = []
var meta_bonuses: Dictionary = {}
var pending_relic_choices: Array[String] = []
var pending_pouch_id: String = ""
var pending_event_id: String = ""
var next_battle_modifiers: Dictionary = {}
var events_seen: Array[String] = []
var shop_offers: Array[Dictionary] = []
var garnish_pantry: Array[String] = [] # Unapplied garnish bottle IDs
var active_bounty: V2Types.BountyOrder = null
var last_bounty_summary: Dictionary = {}
var bounties_completed: int = 0

var battles_won: int = 0
var battles_lost: int = 0
var highest_cleared_stage: int = 0
var total_fusions: int = 0
var fusions_recorded_count: int = 0
var highest_combo: int = 0
var discovered_fusions: Array[String] = []
var stars_settled_total: int = 0
var victory_recorded: bool = false
var run_recorded: bool = false
var last_battle_result: V2Types.BattleResult = null
var active_battle: BattleSim = null

var _next_uid: int = 1
var _board_undo_stack: Array[Dictionary] = []


# --- Single-Turn Prep Board Undo Stack (Strictly layout-only; cleared on any shop/gold/RNG action) ---

func push_board_undo_snapshot() -> void:
	if phase != Phase.PREP or grid == null:
		return
	var snap: Dictionary = grid.to_dict()
	if not _board_undo_stack.is_empty():
		var top: Dictionary = _board_undo_stack[_board_undo_stack.size() - 1]
		if JSON.stringify(top) == JSON.stringify(snap):
			return
	_board_undo_stack.append(snap)
	if _board_undo_stack.size() > MAX_BOARD_UNDO_STEPS:
		_board_undo_stack.pop_front()


func can_undo_board() -> bool:
	return phase == Phase.PREP and not _board_undo_stack.is_empty()


func get_board_undo_count() -> int:
	return _board_undo_stack.size() if phase == Phase.PREP else 0


func clear_board_undo_history() -> void:
	_board_undo_stack.clear()


func undo_last_board_action() -> bool:
	if not can_undo_board():
		return false
	var snap: Dictionary = _board_undo_stack.pop_back() as Dictionary
	if snap.is_empty():
		return false
	grid.from_dict(snap)
	return true


func _init(p_catalog: ItemCatalog = null) -> void:
	catalog = p_catalog if p_catalog != null else ItemCatalog.new()
	grid = BagGrid.new(catalog)


func start_new_run(
	p_chef_id: String = "bobo",
	seed_value: int = 0,
	p_meta_bonuses: Dictionary = {},
	p_ascension: int = 0
) -> void:
	if seed_value == 0:
		rng.randomize()
		run_seed = int(rng.randi())
		rng.seed = run_seed
	else:
		run_seed = seed_value
		rng.seed = run_seed

	meta_bonuses = p_meta_bonuses.duplicate(true)
	ascension_level = clampi(p_ascension, 0, V2Types.MAX_ASCENSION)
	var asc_def: Dictionary = ItemCatalog.get_ascension_def(ascension_level)
	var chef: V2Types.ChefDef = catalog.get_chef(p_chef_id)
	var bonus_gold: int = maxi(0, int(meta_bonuses.get("bonus_gold", 0)))
	var reroll_disc: int = maxi(0, int(meta_bonuses.get("reroll_discount", 0)))
	var reroll_extra: int = maxi(0, int(asc_def.get("reroll_extra", 0)))
	chef_id = chef.id
	stage = 1
	max_hearts = clampi(int(asc_def.get("max_hearts", V2Types.MAX_HEARTS)), 1, V2Types.MAX_HEARTS)
	hearts = max_hearts
	gold = INITIAL_GOLD + chef.bonus_gold + bonus_gold
	reroll_cost = maxi(1, BASE_REROLL_COST + reroll_extra - reroll_disc)
	free_reroll_available = (chef_id == "afu")
	endless_mode = false
	phase = Phase.PREP

	relics.clear()
	pending_relic_choices.clear()
	pending_pouch_id = ""
	pending_event_id = ""
	next_battle_modifiers.clear()
	events_seen.clear()
	shop_offers.clear()
	garnish_pantry.clear()
	active_bounty = null
	last_bounty_summary.clear()
	bounties_completed = 0

	battles_won = 0
	battles_lost = 0
	highest_cleared_stage = 0
	total_fusions = 0
	fusions_recorded_count = 0
	highest_combo = 0
	discovered_fusions.clear()
	stars_settled_total = 0
	victory_recorded = false
	run_recorded = false
	last_battle_result = null
	active_battle = null
	_next_uid = 1
	clear_board_undo_history()

	grid.reset_initial_board(chef.starter_cell_kind)

	# Place the Chef's 2 signature starter dishes adjacent in center 3x3
	var start_positions: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 2)]
	for i: int in range(mini(chef.starter_dishes.size(), start_positions.size())):
		var inst: V2Types.DishInstance = create_dish_instance(chef.starter_dishes[i], 1)
		if not grid.place_item(inst, start_positions[i], 0):
			grid.try_place_auto(inst)

	roll_shop(false)


func create_dish_instance(dish_id: String, star: int = 1) -> V2Types.DishInstance:
	var inst := V2Types.DishInstance.new()
	inst.uid = _next_uid
	_next_uid += 1
	inst.dish_id = dish_id
	inst.star = clampi(star, 1, V2Types.MAX_STAR)
	inst.rotation = 0
	inst.grid_pos = Vector2i(-1, -1)
	return inst


func get_chef() -> V2Types.ChefDef:
	return catalog.get_chef(chef_id)


func get_current_customer() -> V2Types.CustomerDef:
	var c: V2Types.CustomerDef = catalog.get_customer_for_stage(stage, ascension_level)
	if c != null and next_battle_modifiers.has("enemy_hunger_mult"):
		var hm: float = maxf(0.5, float(next_battle_modifiers.get("enemy_hunger_mult", 1.0)))
		c.target_hunger = roundf(c.target_hunger * hm)
	return c


func get_sell_value(inst: V2Types.DishInstance) -> int:
	if inst == null:
		return 0
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null:
		return 1
	var std_val: int = maxi(1, int(floorf(float(def.cost * inst.star) * 0.6)))
	# Prevent 50% OFF buy-and-sell infinite gold arbitrage (for both 1★ & 2★ offers) while preserving legacy saves (paid_cost == -1)
	if inst.paid_cost > 0:
		return maxi(1, mini(std_val, inst.paid_cost))
	return std_val


# --- Shop Economy (Lock, Sale, Rarity, Pouch Slot) ---

func roll_shop(charge_gold: bool = true) -> bool:
	if charge_gold and phase != Phase.PREP:
		return false
	if charge_gold:
		if free_reroll_available:
			free_reroll_available = false
		else:
			if gold < reroll_cost:
				return false
			gold -= reroll_cost
	clear_board_undo_history()

	# Ensure shop_offers array has SHOP_TOTAL_SLOTS entries
	while shop_offers.size() < SHOP_TOTAL_SLOTS:
		shop_offers.append({"locked": false, "sold": true})

	var pool: Array[V2Types.DishDef] = _build_weighted_dish_pool()
	var sale_bonus: float = maxf(0.0, float(meta_bonuses.get("sale_chance_bonus", 0.0)))
	var sale_chance: float = minf(0.75, (0.30 if relics.has("golden_membership") else 0.15) + sale_bonus)
	var star2_chance: float = 0.0
	if stage >= 10:
		star2_chance = 0.14
	elif stage >= 7:
		star2_chance = 0.10
	elif stage >= 4:
		star2_chance = 0.06

	for i: int in range(SHOP_DISH_SLOTS):
		var existing: Dictionary = shop_offers[i]
		if bool(existing.get("locked", false)) and not bool(existing.get("sold", false)):
			continue
		if pool.is_empty():
			continue
		var pick: V2Types.DishDef = pool[rng.randi_range(0, pool.size() - 1)]
		var offer_star: int = 2 if (star2_chance > 0.0 and rng.randf() < star2_chance) else 1
		var base_c: int = pick.cost
		if offer_star == 2:
			base_c = maxi(2, pick.cost * 2)
		if relics.has("golden_membership"):
			base_c = maxi(1, base_c - 1)
		var on_sale: bool = rng.randf() < sale_chance
		var final_c: int = maxi(1, int(floorf(float(base_c) * 0.5))) if on_sale else base_c
		shop_offers[i] = {
			"kind": "dish",
			"item_id": pick.id,
			"star": offer_star,
			"base_cost": base_c,
			"cost": final_c,
			"on_sale": on_sale,
			"locked": false,
			"sold": false,
		}

	# Slot 4: Dedicated Bag Pouch slot (only offer pouches that actually fit on the current board!)
	var pouch_slot: Dictionary = shop_offers[SHOP_DISH_SLOTS]
	var keep_locked_pouch: bool = false
	if bool(pouch_slot.get("locked", false)) and not bool(pouch_slot.get("sold", false)):
		var locked_pdef: V2Types.PouchDef = catalog.get_pouch(str(pouch_slot.get("item_id", "")))
		if locked_pdef != null and not grid.find_auto_pouch_placement(locked_pdef).is_empty():
			keep_locked_pouch = true
	if not keep_locked_pouch:
		var fit_pouch_ids: Array[String] = _get_placeable_pouch_ids()
		if fit_pouch_ids.is_empty():
			shop_offers[SHOP_DISH_SLOTS] = {
				"kind": "pouch",
				"item_id": "pouch_wood",
				"base_cost": 3,
				"cost": 3,
				"on_sale": false,
				"locked": false,
				"sold": true,
			}
		else:
			var p_pick_id: String = _roll_weighted_pouch_id(fit_pouch_ids)
			var pdef: V2Types.PouchDef = catalog.get_pouch(p_pick_id)
			var p_cost: int = pdef.cost if pdef != null else 4
			var p_sale: bool = rng.randf() < sale_chance
			var p_final: int = maxi(1, int(floorf(float(p_cost) * 0.5))) if p_sale else p_cost
			shop_offers[SHOP_DISH_SLOTS] = {
				"kind": "pouch",
				"item_id": p_pick_id,
				"base_cost": p_cost,
				"cost": p_final,
				"on_sale": p_sale,
				"locked": false,
				"sold": false,
			}

	# Slot 5: Dedicated Garnish Bottle slot (50% chance Stage 1, 85% Stage 2+)
	var g_slot: Dictionary = shop_offers[SHOP_GARNISH_SLOT]
	var keep_locked_garnish: bool = (bool(g_slot.get("locked", false)) and not bool(g_slot.get("sold", false)) and str(g_slot.get("kind", "")) == "garnish")
	if not keep_locked_garnish:
		var g_ids: Array[String] = catalog.get_all_garnish_ids()
		var spawn_chance: float = 0.50 if stage <= 1 else 0.85
		if not g_ids.is_empty() and rng.randf() < spawn_chance:
			var g_pick_id: String = g_ids[rng.randi_range(0, g_ids.size() - 1)]
			var gdef: V2Types.GarnishDef = catalog.get_garnish(g_pick_id)
			var g_base: int = gdef.cost if gdef != null else 4
			if relics.has("golden_membership"):
				g_base = maxi(1, g_base - 1)
			var g_sale: bool = rng.randf() < sale_chance
			var g_final: int = maxi(1, int(floorf(float(g_base) * 0.5))) if g_sale else g_base
			shop_offers[SHOP_GARNISH_SLOT] = {
				"kind": "garnish",
				"item_id": g_pick_id,
				"base_cost": g_base,
				"cost": g_final,
				"on_sale": g_sale,
				"locked": false,
				"sold": false,
			}
		else:
			shop_offers[SHOP_GARNISH_SLOT] = {
				"kind": "garnish",
				"item_id": g_ids[0] if not g_ids.is_empty() else "garnish_torch",
				"base_cost": 4,
				"cost": 4,
				"on_sale": false,
				"locked": false,
				"sold": true,
			}
	return true


func toggle_offer_lock(offer_index: int) -> bool:
	if phase != Phase.PREP:
		return false
	if offer_index < 0 or offer_index >= shop_offers.size():
		return false
	var offer: Dictionary = shop_offers[offer_index]
	if bool(offer.get("sold", false)):
		return false
	offer["locked"] = not bool(offer.get("locked", false))
	shop_offers[offer_index] = offer
	return true


func buy_offer(offer_index: int) -> Dictionary:
	if phase != Phase.PREP:
		return {}
	if offer_index < 0 or offer_index >= shop_offers.size():
		return {}
	var offer: Dictionary = shop_offers[offer_index]
	if bool(offer.get("sold", false)):
		return {}
	var cost: int = int(offer.get("cost", 999))
	if gold < cost:
		return {}

	var kind: String = str(offer.get("kind", "dish"))
	var item_id: String = str(offer.get("item_id", ""))

	if kind == "pouch":
		var pdef: V2Types.PouchDef = catalog.get_pouch(item_id)
		if pdef == null or grid.find_auto_pouch_placement(pdef).is_empty():
			return {}
		gold -= cost
		offer["sold"] = true
		offer["locked"] = false
		shop_offers[offer_index] = offer
		pending_pouch_id = item_id
		phase = Phase.PLACE_POUCH
		clear_board_undo_history()
		return {"kind": "pouch", "pouch_id": item_id}

	if kind == "garnish":
		if catalog.get_garnish(item_id) == null or garnish_pantry.size() >= MAX_GARNISH_PANTRY:
			return {}
		gold -= cost
		offer["sold"] = true
		offer["locked"] = false
		shop_offers[offer_index] = offer
		garnish_pantry.append(item_id)
		clear_board_undo_history()
		return {"kind": "garnish", "garnish_id": item_id}

	# Dish purchase (supports both 1★ and low-chance 2★ upgraded shop offers!)
	var offer_star: int = clampi(int(offer.get("star", 1)), 1, V2Types.MAX_STAR)
	var can_storage: bool = grid.storage.size() < V2Types.STORAGE_CAPACITY
	var merge_tgt: V2Types.DishInstance = _find_mergeable_copy(item_id, offer_star)
	if not can_storage and merge_tgt == null:
		return {}

	gold -= cost
	offer["sold"] = true
	offer["locked"] = false
	shop_offers[offer_index] = offer

	var inst: V2Types.DishInstance = create_dish_instance(item_id, offer_star)
	inst.paid_cost = cost
	clear_board_undo_history()
	if can_storage:
		grid.move_to_storage(inst)
		return {"kind": "dish", "instance": inst, "auto_merged": false}
	grid.merge_items(inst, merge_tgt)
	return {"kind": "dish", "instance": merge_tgt, "auto_merged": true}


func buy_offer_to_board(offer_index: int, cell: Vector2i, rotation: int) -> Dictionary:
	if phase != Phase.PREP:
		return {}
	if offer_index < 0 or offer_index >= shop_offers.size():
		return {}
	var offer: Dictionary = shop_offers[offer_index]
	if bool(offer.get("sold", false)) or str(offer.get("kind", "dish")) != "dish":
		return {}
	var cost: int = int(offer.get("cost", 999))
	if gold < cost:
		return {}
	var item_id: String = str(offer.get("item_id", ""))
	var offer_star: int = clampi(int(offer.get("star", 1)), 1, V2Types.MAX_STAR)
	var rot: int = posmod(rotation, 4)

	# Check if dropping onto a same-star merge target directly (1★+1★->2★ or 2★+2★->3★)
	var existing_at: V2Types.DishInstance = grid.get_item_at(cell) if grid.is_in_bounds(cell) else null
	if existing_at != null and existing_at.dish_id == item_id and existing_at.star == offer_star and existing_at.star < V2Types.MAX_STAR:
		gold -= cost
		offer["sold"] = true
		offer["locked"] = false
		shop_offers[offer_index] = offer
		var tmp_inst: V2Types.DishInstance = create_dish_instance(item_id, offer_star)
		tmp_inst.paid_cost = cost
		clear_board_undo_history()
		grid.merge_items(tmp_inst, existing_at)
		return {"kind": "dish", "instance": existing_at, "auto_merged": true, "placed_on_board": true}

	# Direct placement onto empty board cells (works even when storage bench is 4/4 full!)
	var probe := V2Types.DishInstance.new()
	probe.uid = -999
	probe.dish_id = item_id
	probe.star = offer_star
	if not grid.can_place(probe, cell, rot, -1):
		return {}

	gold -= cost
	offer["sold"] = true
	offer["locked"] = false
	shop_offers[offer_index] = offer
	var inst: V2Types.DishInstance = create_dish_instance(item_id, offer_star)
	inst.paid_cost = cost
	clear_board_undo_history()
	grid.place_item(inst, cell, rot)
	return {"kind": "dish", "instance": inst, "auto_merged": false, "placed_on_board": true}


func buy_garnish_offer_to_dish(offer_index: int, dish_uid: int) -> Dictionary:
	if phase != Phase.PREP:
		return {}
	if offer_index < 0 or offer_index >= shop_offers.size():
		return {}
	var offer: Dictionary = shop_offers[offer_index]
	if bool(offer.get("sold", false)) or str(offer.get("kind", "")) != "garnish":
		return {}
	var cost: int = int(offer.get("cost", 999))
	if gold < cost:
		return {}
	var gid: String = str(offer.get("item_id", ""))
	var inst: V2Types.DishInstance = grid.get_item_by_uid(dish_uid)
	if inst == null or not grid.can_apply_garnish(inst, gid):
		return {}
	gold -= cost
	offer["sold"] = true
	offer["locked"] = false
	shop_offers[offer_index] = offer
	clear_board_undo_history()
	grid.apply_garnish_to_dish(inst, gid, rng)
	return {"kind": "garnish", "garnish_id": gid, "dish_uid": dish_uid, "applied": true}


func apply_pantry_garnish(pantry_index: int, dish_uid: int) -> bool:
	if phase != Phase.PREP:
		return false
	if pantry_index < 0 or pantry_index >= garnish_pantry.size():
		return false
	var gid: String = garnish_pantry[pantry_index]
	var inst: V2Types.DishInstance = grid.get_item_by_uid(dish_uid)
	if inst == null or not grid.can_apply_garnish(inst, gid):
		return false
	if not grid.apply_garnish_to_dish(inst, gid, rng):
		return false
	garnish_pantry.remove_at(pantry_index)
	clear_board_undo_history()
	return true


func grant_garnish_to_pantry(garnish_id: String = "") -> String:
	var gid: String = garnish_id
	if gid.is_empty():
		var all_g: Array[String] = catalog.get_all_garnish_ids()
		if all_g.is_empty():
			return ""
		gid = all_g[rng.randi_range(0, all_g.size() - 1)]
	if catalog.get_garnish(gid) == null:
		return ""
	if garnish_pantry.size() < MAX_GARNISH_PANTRY:
		garnish_pantry.append(gid)
		return gid
	gold += 3
	return ""


func place_pending_pouch(pos: Vector2i, rotation: int) -> bool:
	if phase != Phase.PLACE_POUCH or pending_pouch_id.is_empty():
		return false
	var pdef: V2Types.PouchDef = catalog.get_pouch(pending_pouch_id)
	if pdef == null:
		return false
	if not grid.place_pouch(pdef, pos, rotation):
		return false
	pending_pouch_id = ""
	phase = Phase.PREP
	clear_board_undo_history()
	return true


func auto_place_pending_pouch() -> bool:
	if phase != Phase.PLACE_POUCH or pending_pouch_id.is_empty():
		return false
	var pdef: V2Types.PouchDef = catalog.get_pouch(pending_pouch_id)
	var spot: Dictionary = grid.find_auto_pouch_placement(pdef)
	if spot.is_empty():
		pending_pouch_id = ""
		phase = Phase.PREP
		return false
	return place_pending_pouch(spot["pos"] as Vector2i, int(spot["rot"]))


func sell_item(uid: int) -> int:
	if phase != Phase.PREP:
		return 0
	var inst: V2Types.DishInstance = grid.get_item_by_uid(uid)
	if inst == null:
		return 0
	var refund: int = get_sell_value(inst)
	clear_board_undo_history()
	grid.remove_anywhere(uid)
	gold += refund
	return refund


func merge_by_uids(source_uid: int, target_uid: int) -> bool:
	if phase != Phase.PREP:
		return false
	var src: V2Types.DishInstance = grid.get_item_by_uid(source_uid)
	var tgt: V2Types.DishInstance = grid.get_item_by_uid(target_uid)
	return grid.merge_items(src, tgt)


func instant_fuse_link(link_index: int) -> V2Types.DishInstance:
	if phase != Phase.PREP or gold < INSTANT_FUSE_COST:
		return null
	var links: Array[V2Types.FusionLink] = grid.detect_fusion_links()
	if link_index < 0 or link_index >= links.size():
		return null
	gold -= INSTANT_FUSE_COST
	clear_board_undo_history()
	var fused: V2Types.DishInstance = grid.execute_fusion_link(links[link_index], _next_uid)
	if fused != null:
		_next_uid += 1
		_record_fusion_discovery(fused.dish_id)
	return fused


# --- Live Battle Lifecycle & 5-Heart Life System ---

func begin_battle(p_auto_ult: bool = false) -> BattleSim:
	if phase != Phase.PREP:
		return null
	clear_board_undo_history()
	phase = Phase.BATTLE
	var sim := BattleSim.new()
	var battle_seed: int = int(rng.randi())
	sim.start_battle(
		grid,
		catalog,
		get_current_customer(),
		get_chef(),
		relics,
		gold,
		battle_seed,
		true,
		meta_bonuses,
		ascension_level,
		next_battle_modifiers,
		p_auto_ult
	)
	active_battle = sim
	return sim


func resolve_battle_instant(p_auto_ult: bool = true) -> Dictionary:
	var sim: BattleSim = begin_battle(p_auto_ult)
	if sim == null:
		return {}
	var res: V2Types.BattleResult = sim.run_to_completion()
	return commit_battle_result(res)


func commit_battle_result(result: V2Types.BattleResult) -> Dictionary:
	active_battle = null
	last_battle_result = result
	if result == null:
		phase = Phase.PREP
		return {}

	next_battle_modifiers.clear()
	highest_combo = maxi(highest_combo, result.max_combo)
	gold += result.gold_earned

	# Interest income (1 gold per 10 held, cap 5 or 8 with relic)
	var interest_cap: int = 8 if relics.has("golden_interest") else 5
	var interest: int = mini(interest_cap, int(gold / 10))

	# Auto-forge all active cross-recipe fusion links after every round!
	var newly_fused: Array[V2Types.DishInstance] = []
	var links: Array[V2Types.FusionLink] = grid.detect_fusion_links()
	for lk: V2Types.FusionLink in links:
		var fused: V2Types.DishInstance = grid.execute_fusion_link(lk, _next_uid)
		if fused != null:
			_next_uid += 1
			newly_fused.append(fused)
			_record_fusion_discovery(fused.dish_id)

	var reward_gold: int = 0
	var heart_lost: bool = false
	var asc_def: Dictionary = ItemCatalog.get_ascension_def(ascension_level)
	last_bounty_summary = _evaluate_bounty(result)

	if result.won:
		battles_won += 1
		var cleared_stage: int = stage
		highest_cleared_stage = maxi(highest_cleared_stage, cleared_stage)
		reward_gold = 7 + mini(5, int(stage / 2)) + interest
		gold += reward_gold

		if cleared_stage == V2Types.MAX_STORY_STAGE and not endless_mode:
			active_bounty = null
			phase = Phase.VICTORY
		else:
			stage = cleared_stage + 1
			active_bounty = _roll_bounty_for_stage(stage)
			free_reroll_available = (chef_id == "afu")
			var is_relic_stage: bool = (
				cleared_stage == 3
				or cleared_stage == 6
				or cleared_stage == 8
				or (cleared_stage > V2Types.MAX_STORY_STAGE and cleared_stage % 3 == 0)
			)
			var is_event_stage: bool = (
				cleared_stage == 2
				or cleared_stage == 4
				or cleared_stage == 7
				or (cleared_stage > V2Types.MAX_STORY_STAGE and cleared_stage % 4 == 1)
			)
			if is_relic_stage:
				pending_relic_choices = _roll_relic_choices(3)
			if not pending_relic_choices.is_empty():
				phase = Phase.RELIC_SELECT
			elif is_event_stage:
				pending_event_id = _roll_event_id()
				if not pending_event_id.is_empty():
					phase = Phase.EVENT_SELECT
				else:
					phase = Phase.PREP
					roll_shop(false)
			else:
				phase = Phase.PREP
				roll_shop(false)
	else:
		battles_lost += 1
		hearts = maxi(0, hearts - 1)
		heart_lost = true
		if hearts <= 0:
			phase = Phase.GAME_OVER
		else:
			# Consolation gold so player can strengthen bag & rematch!
			var cons_delta: int = int(asc_def.get("consolation_delta", 0))
			reward_gold = maxi(2, 6 + mini(4, int(stage / 2)) + cons_delta) + interest
			gold += reward_gold
			free_reroll_available = (chef_id == "afu")
			phase = Phase.PREP
			roll_shop(false)

	return {
		"won": result.won,
		"reward_gold": reward_gold,
		"interest_gold": interest,
		"battle_gold": result.gold_earned,
		"heart_lost": heart_lost,
		"hearts_left": hearts,
		"newly_fused": newly_fused,
		"bounty_result": last_bounty_summary.duplicate(true),
	}


func resolve_event_choice(option_index: int) -> Dictionary:
	if phase != Phase.EVENT_SELECT or pending_event_id.is_empty():
		return {"ok": false, "summary": ""}
	var ev: V2Types.KitchenEventDef = catalog.get_event(pending_event_id)
	if ev == null or option_index < 0 or option_index >= ev.options.size():
		return {"ok": false, "summary": ""}
	var opt: V2Types.KitchenEventOption = ev.options[option_index]
	if opt.gold_cost > 0 and gold < opt.gold_cost:
		return {"ok": false, "summary": "金币不足（需要 %d 金）" % opt.gold_cost}

	gold -= opt.gold_cost
	if not events_seen.has(ev.id):
		events_seen.append(ev.id)
	var summary: String = ""
	var enter_relic: bool = false
	var enter_pouch: bool = false

	match opt.id:
		"upgrade_2_free":
			var up2: Array[Vector2i] = grid.upgrade_random_normal_cells(2, rng)
			if up2.is_empty():
				gold += 5
				summary = "盘面暖木格已全改造！工匠改赠 +5 金币"
			else:
				summary = "改造成功！%d 格暖木格已升级为高级功能格！" % up2.size()
		"upgrade_3_paid":
			var up3: Array[Vector2i] = grid.upgrade_random_normal_cells(3, rng)
			if up3.is_empty():
				gold += opt.gold_cost + 4
				summary = "盘面已无普通暖木格！退还费用并赠 +4 金"
			else:
				summary = "精工改造完成！%d 格已变为疾风/糖霜/聚宝格！" % up3.size()
		"take_gold":
			gold += 5
			summary = "收下工匠小费 +5 金币"
		"buy_epic_half":
			var epic_inst: V2Types.DishInstance = _grant_random_dish_by_rarity(V2Types.Rarity.EPIC)
			if epic_inst != null:
				var edef: V2Types.DishDef = catalog.get_dish(epic_inst.dish_id)
				summary = "深夜淘到史诗料理【%s】！" % (edef.display_name if edef != null else epic_inst.dish_id)
			else:
				gold += 8
				summary = "商贩缺货，退赔 +8 金币"
		"free_rare":
			var rare_inst: V2Types.DishInstance = _grant_random_dish_by_rarity(V2Types.Rarity.RARE)
			if rare_inst != null:
				var rdef: V2Types.DishDef = catalog.get_dish(rare_inst.dish_id)
				summary = "免费带走稀有料理【%s】！" % (rdef.display_name if rdef != null else rare_inst.dish_id)
			else:
				gold += 5
				summary = "改领 +5 金币"
		"free_reroll_gold":
			gold += 4
			free_reroll_available = true
			summary = "获得 +4 金币 与 1 次免费商店刷新！"
		"heal_heart":
			if hearts < max_hearts:
				hearts = mini(max_hearts, hearts + 1)
				summary = "熟客五星好评！恢复 +1 颗口碑红心（当前 %d/%d）" % [hearts, max_hearts]
			else:
				gold += 10
				summary = "口碑红心已满！熟客改赠 +10 金币礼金"
		"next_shield":
			next_battle_modifiers["bonus_shield"] = float(next_battle_modifiers.get("bonus_shield", 0.0)) + 42.0
			summary = "下一场战斗开局自带 +42 点甜蜜护盾！"
		"take_tip":
			gold += 7
			summary = "收下熟客丰厚小费 +7 金币"
		"buff_two":
			var items_b: Array[V2Types.DishInstance] = grid.get_all_board_items()
			var picked: int = 0
			while picked < 2 and not items_b.is_empty():
				var idx: int = rng.randi_range(0, items_b.size() - 1)
				items_b[idx].perm_dmg_bonus += 6.0
				items_b.remove_at(idx)
				picked += 1
			summary = "打磨完成！%d 件料理永久 +6 美味值！" % picked
		"buff_ace":
			var ace: V2Types.DishInstance = _find_ace_board_dish()
			if ace != null:
				ace.perm_dmg_bonus += 12.0
				var adef: V2Types.DishDef = catalog.get_dish(ace.dish_id)
				summary = "王牌料理【%s】永久 +12 美味值！" % (adef.display_name if adef != null else ace.dish_id)
			else:
				gold += 6
				summary = "盘面暂无料理，改领 +6 金币"
		"sell_stone":
			gold += 6
			summary = "磨刀石售出 +6 金币"
		"fuse_or_gift":
			var links: Array[V2Types.FusionLink] = grid.detect_fusion_links()
			if not links.is_empty():
				var fcnt: int = 0
				for lk: V2Types.FusionLink in links:
					var fused: V2Types.DishInstance = grid.execute_fusion_link(lk, _next_uid)
					if fused != null:
						_next_uid += 1
						_record_fusion_discovery(fused.dish_id)
						fcnt += 1
				summary = "黄金坩埚启动！免费催熟了 %d 道传说料理！" % fcnt
			else:
				var gift_id: String = _find_fusion_partner_for_board()
				if not gift_id.is_empty():
					var g_inst: V2Types.DishInstance = create_dish_instance(gift_id, 1)
					if not grid.try_place_auto(g_inst):
						grid.storage.append(g_inst)
					var gdef: V2Types.DishDef = catalog.get_dish(gift_id)
					summary = "坩埚赠你融合素材【%s】，快摆到相邻格拉金线吧！" % (gdef.display_name if gdef != null else gift_id)
				else:
					gold += 7
					summary = "坩埚化为 +7 金币"
		"heat_luck_buff":
			next_battle_modifiers["bonus_heat"] = int(next_battle_modifiers.get("bonus_heat", 0)) + 5
			next_battle_modifiers["bonus_luck"] = int(next_battle_modifiers.get("bonus_luck", 0)) + 3
			summary = "下一场战斗开局自带 +5 层炙烤与 +3 层幸运！"
		"skim_gold":
			gold += 6
			summary = "从坩埚捞出 +6 金币"
		"accept_bet":
			next_battle_modifiers["enemy_hunger_mult"] = float(next_battle_modifiers.get("enemy_hunger_mult", 1.0)) * 1.25
			pending_relic_choices = _roll_relic_choices(3)
			if not pending_relic_choices.is_empty():
				enter_relic = true
				summary = "接下赌约！下关饱食度 +25%，立刻挑选额外主厨秘技！"
			else:
				gold += 12
				summary = "已集齐全部秘技，评审改赠 +12 金币！"
		"half_bet":
			var ace2: V2Types.DishInstance = _find_ace_board_dish()
			if ace2 != null:
				ace2.perm_dmg_bonus += 10.0
			next_battle_modifiers["bonus_luck"] = int(next_battle_modifiers.get("bonus_luck", 0)) + 3
			summary = "王牌料理永久 +10 美味，且下关开局自带 +3 层幸运！"
		"decline_bet":
			gold += 5
			summary = "稳健经营，领取 +5 金币"
		"stam_boost":
			next_battle_modifiers["bonus_stam_regen"] = float(next_battle_modifiers.get("bonus_stam_regen", 0.0)) + 0.85
			next_battle_modifiers["bonus_stam_max"] = float(next_battle_modifiers.get("bonus_stam_max", 0.0)) + 2.0
			summary = "下一场战斗火候回复 +0.85/秒 且上限 +2.0！"
		"crit_spice":
			next_battle_modifiers["bonus_luck"] = int(next_battle_modifiers.get("bonus_luck", 0)) + 5
			next_battle_modifiers["bonus_enemy_spice"] = int(next_battle_modifiers.get("bonus_enemy_spice", 0)) + 6
			var granted_g: String = grant_garnish_to_pantry("")
			var g_obj: V2Types.GarnishDef = catalog.get_garnish(granted_g) if not granted_g.is_empty() else null
			if g_obj != null:
				summary = "获赠调味瓶【%s】！且下关自带 +5 幸运、食客挂 6 层辛香！" % g_obj.display_name
			else:
				summary = "下一场战斗开局自带 +5 层幸运，且食客先挂 6 层辛香！（调味架满改赠+3金）"
		"sell_jars":
			gold += 6
			summary = "售出调味罐获得 +6 金币"
		"free_pouch":
			var fit_ids: Array[String] = _get_placeable_pouch_ids()
			if not fit_ids.is_empty():
				pending_pouch_id = _roll_weighted_pouch_id(fit_ids)
				enter_pouch = true
				var pdef: V2Types.PouchDef = catalog.get_pouch(pending_pouch_id)
				summary = "免费获得【%s】，请立即拼装到便当盘！" % (pdef.display_name if pdef != null else "格子袋")
			else:
				gold += 9
				summary = "便当盘已满格！工坊改为折现 +9 金币"
		"liquidation":
			if grid.storage.is_empty():
				gold += 6
				summary = "备菜区为空，领取保底 +6 金币"
			else:
				var gained: int = 0
				var sold_cnt: int = 0
				while not grid.storage.is_empty():
					var st_item: V2Types.DishInstance = grid.storage[0]
					var val: int = maxi(2, int(roundf(float(get_sell_value(st_item)) * 1.5)))
					grid.remove_anywhere(st_item.uid)
					gained += val
					sold_cnt += 1
				gold += gained
				summary = "高价清仓备菜区 %d 件料理，共入账 +%d 金币！" % [sold_cnt, gained]
		"take_coins":
			gold += 5
			free_reroll_available = true
			summary = "获得工坊补贴 +5 金币 与 1 次免费商店刷新！"
		_:
			gold += 5
			summary = "奇遇完成，获得 +5 金币"

	pending_event_id = ""
	if enter_relic:
		phase = Phase.RELIC_SELECT
	elif enter_pouch:
		phase = Phase.PLACE_POUCH
		roll_shop(false)
	else:
		phase = Phase.PREP
		roll_shop(false)
	return {"ok": true, "summary": summary, "next_phase": phase}


func choose_relic(relic_id: String) -> bool:
	if phase != Phase.RELIC_SELECT:
		return false
	if not pending_relic_choices.has(relic_id):
		return false
	if not relics.has(relic_id):
		relics.append(relic_id)
	pending_relic_choices.clear()
	phase = Phase.PREP
	free_reroll_available = (chef_id == "afu")
	roll_shop(false)
	return true


func enter_endless_mode() -> bool:
	if phase != Phase.VICTORY:
		return false
	endless_mode = true
	stage = V2Types.MAX_STORY_STAGE + 1
	hearts = mini(max_hearts, hearts + 2)
	pending_relic_choices = _roll_relic_choices(3)
	if not pending_relic_choices.is_empty():
		phase = Phase.RELIC_SELECT
	else:
		phase = Phase.PREP
		roll_shop(false)
	return true


# --- Serialization ---

func to_dict() -> Dictionary:
	return {
		"version": 4,
		"run_seed": run_seed,
		"rng_state": str(rng.state),
		"chef_id": chef_id,
		"stage": stage,
		"ascension_level": ascension_level,
		"hearts": hearts,
		"max_hearts": max_hearts,
		"gold": gold,
		"reroll_cost": reroll_cost,
		"free_reroll_available": free_reroll_available,
		"endless_mode": endless_mode,
		"phase": phase,
		"relics": relics.duplicate(),
		"meta_bonuses": meta_bonuses.duplicate(true),
		"pending_relic_choices": pending_relic_choices.duplicate(),
		"pending_pouch_id": pending_pouch_id,
		"pending_event_id": pending_event_id,
		"next_battle_modifiers": next_battle_modifiers.duplicate(true),
		"events_seen": events_seen.duplicate(),
		"shop_offers": shop_offers.duplicate(true),
		"garnish_pantry": garnish_pantry.duplicate(),
		"active_bounty": active_bounty.to_dict() if active_bounty != null else {},
		"bounties_completed": bounties_completed,
		"battles_won": battles_won,
		"battles_lost": battles_lost,
		"highest_cleared_stage": highest_cleared_stage,
		"total_fusions": total_fusions,
		"fusions_recorded_count": fusions_recorded_count,
		"highest_combo": highest_combo,
		"discovered_fusions": discovered_fusions.duplicate(),
		"stars_settled_total": stars_settled_total,
		"victory_recorded": victory_recorded,
		"run_recorded": run_recorded,
		"next_uid": _next_uid,
		"grid": grid.to_dict(),
	}


func from_dict(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	run_seed = int(d.get("run_seed", 1))
	rng.seed = run_seed
	var raw_rng_state: String = str(d.get("rng_state", ""))
	if not raw_rng_state.is_empty() and raw_rng_state.is_valid_int():
		rng.state = int(raw_rng_state)
	chef_id = str(d.get("chef_id", "bobo"))
	stage = maxi(1, int(d.get("stage", 1)))
	ascension_level = clampi(int(d.get("ascension_level", 0)), 0, V2Types.MAX_ASCENSION)
	max_hearts = maxi(1, int(d.get("max_hearts", V2Types.MAX_HEARTS)))
	hearts = clampi(int(d.get("hearts", max_hearts)), 0, max_hearts)
	gold = maxi(0, int(d.get("gold", INITIAL_GOLD)))
	reroll_cost = maxi(1, int(d.get("reroll_cost", BASE_REROLL_COST)))
	free_reroll_available = bool(d.get("free_reroll_available", false))
	endless_mode = bool(d.get("endless_mode", false))
	phase = int(d.get("phase", Phase.PREP))
	if phase == Phase.BATTLE:
		phase = Phase.PREP

	relics.clear()
	for r: Variant in (d.get("relics", []) as Array):
		relics.append(str(r))
	var raw_mb: Variant = d.get("meta_bonuses", {})
	if raw_mb is Dictionary:
		meta_bonuses = (raw_mb as Dictionary).duplicate(true)
	else:
		meta_bonuses = {}
	pending_relic_choices.clear()
	for rc: Variant in (d.get("pending_relic_choices", []) as Array):
		pending_relic_choices.append(str(rc))
	pending_pouch_id = str(d.get("pending_pouch_id", ""))
	pending_event_id = str(d.get("pending_event_id", ""))
	if phase == Phase.EVENT_SELECT and (pending_event_id.is_empty() or catalog.get_event(pending_event_id) == null):
		phase = Phase.PREP
	var raw_mods: Variant = d.get("next_battle_modifiers", {})
	if raw_mods is Dictionary:
		next_battle_modifiers = (raw_mods as Dictionary).duplicate(true)
	else:
		next_battle_modifiers = {}
	events_seen.clear()
	for ev_s: Variant in (d.get("events_seen", []) as Array):
		events_seen.append(str(ev_s))

	shop_offers.clear()
	for o: Variant in (d.get("shop_offers", []) as Array):
		shop_offers.append((o as Dictionary).duplicate(true))
	while shop_offers.size() < SHOP_TOTAL_SLOTS:
		shop_offers.append({"kind": "garnish", "item_id": "garnish_torch", "base_cost": 4, "cost": 4, "on_sale": false, "locked": false, "sold": true})

	garnish_pantry.clear()
	var raw_gp: Variant = d.get("garnish_pantry", [])
	if raw_gp is Array:
		for gpv: Variant in (raw_gp as Array):
			var gpid: String = str(gpv)
			if not gpid.is_empty() and garnish_pantry.size() < MAX_GARNISH_PANTRY:
				garnish_pantry.append(gpid)

	var raw_bounty: Variant = d.get("active_bounty", {})
	if raw_bounty is Dictionary and not (raw_bounty as Dictionary).is_empty():
		active_bounty = V2Types.BountyOrder.from_dict(raw_bounty as Dictionary)
	else:
		active_bounty = null
	last_bounty_summary.clear()
	bounties_completed = maxi(0, int(d.get("bounties_completed", 0)))

	battles_won = int(d.get("battles_won", 0))
	battles_lost = int(d.get("battles_lost", 0))
	highest_cleared_stage = maxi(0, int(d.get("highest_cleared_stage", maxi(0, stage - 1))))
	total_fusions = int(d.get("total_fusions", 0))
	fusions_recorded_count = clampi(int(d.get("fusions_recorded_count", 0)), 0, total_fusions)
	highest_combo = int(d.get("highest_combo", 0))
	discovered_fusions.clear()
	for df: Variant in (d.get("discovered_fusions", []) as Array):
		discovered_fusions.append(str(df))
	stars_settled_total = maxi(0, int(d.get("stars_settled_total", 0)))
	victory_recorded = bool(d.get("victory_recorded", false))
	run_recorded = bool(d.get("run_recorded", false))
	_next_uid = maxi(1, int(d.get("next_uid", 1)))
	active_battle = null
	last_battle_result = null
	clear_board_undo_history()

	grid.from_dict(d.get("grid", {}) as Dictionary)
	return true


func _record_fusion_discovery(dish_id: String) -> void:
	total_fusions += 1
	if not discovered_fusions.has(dish_id):
		discovered_fusions.append(dish_id)


func _get_placeable_pouch_ids() -> Array[String]:
	var out: Array[String] = []
	for pid: String in catalog.get_all_pouch_ids():
		var pdef: V2Types.PouchDef = catalog.get_pouch(pid)
		if pdef != null and not grid.find_auto_pouch_placement(pdef).is_empty():
			out.append(pid)
	return out


func _roll_event_id() -> String:
	var all_ids: Array[String] = catalog.get_all_event_ids()
	if all_ids.is_empty():
		return ""
	var unseen: Array[String] = []
	for eid: String in all_ids:
		if not events_seen.has(eid):
			unseen.append(eid)
	var pool: Array[String] = unseen if not unseen.is_empty() else all_ids
	return pool[rng.randi_range(0, pool.size() - 1)]


func _grant_random_dish_by_rarity(target_rarity: int) -> V2Types.DishInstance:
	var pool: Array[String] = []
	for did: String in catalog.get_all_base_dish_ids():
		var d: V2Types.DishDef = catalog.get_dish(did)
		if d != null and d.rarity == target_rarity:
			pool.append(did)
	if pool.is_empty():
		return null
	var pick_id: String = pool[rng.randi_range(0, pool.size() - 1)]
	var inst: V2Types.DishInstance = create_dish_instance(pick_id, 1)
	if not grid.try_place_auto(inst):
		grid.storage.append(inst)
	return inst


func _find_ace_board_dish() -> V2Types.DishInstance:
	var best: V2Types.DishInstance = null
	var best_score: int = -1
	for inst: V2Types.DishInstance in grid.get_all_board_items():
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
		var sc: int = inst.star * 100 + (def.cost if def != null else 0) + (50 if (def != null and def.is_fusion) else 0)
		if sc > best_score:
			best_score = sc
			best = inst
	return best


func _find_fusion_partner_for_board() -> String:
	for inst: V2Types.DishInstance in grid.get_all_board_items():
		var recs: Array[V2Types.FusionRecipe] = catalog.get_recipes_involving(inst.dish_id)
		if not recs.is_empty():
			var rec: V2Types.FusionRecipe = recs[rng.randi_range(0, recs.size() - 1)]
			return rec.ingredient_b if rec.ingredient_a == inst.dish_id else rec.ingredient_a
	return "mini_stove"


func _build_weighted_dish_pool() -> Array[V2Types.DishDef]:
	var max_tier: int = 1
	if stage >= 2:
		max_tier = 2
	if stage >= 5:
		max_tier = 3

	var pool: Array[V2Types.DishDef] = []
	var chef: V2Types.ChefDef = get_chef()
	for def: V2Types.DishDef in catalog.get_shop_dish_pool(max_tier):
		var w: int = 2
		if def.tier == 1:
			w = 5 if stage <= 3 else 3
		elif def.tier == 2:
			w = 3 if stage <= 5 else 4
		else:
			w = 2 if stage <= 6 else 4
		# Gentle bias (+1 weight) toward Chef's focus archetype for cohesive builds
		if def.archetype == chef.archetype_focus:
			w += 1
		for _k: int in range(w):
			pool.append(def)
	return pool


func _roll_weighted_pouch_id(pouch_ids: Array[String]) -> String:
	if pouch_ids.is_empty():
		return "pouch_wood"
	var weighted: Array[String] = []
	for pid: String in pouch_ids:
		var w: int = 3 if pid == "pouch_wood" else (2 if stage >= 2 else 1)
		if pid == "pouch_fortune" and stage < 3:
			w = 1
		for _k: int in range(w):
			weighted.append(pid)
	return weighted[rng.randi_range(0, weighted.size() - 1)]


func _roll_relic_choices(count: int) -> Array[String]:
	var avail: Array[String] = []
	for rid: String in catalog.get_all_relic_ids():
		if not relics.has(rid):
			avail.append(rid)
	var out: Array[String] = []
	while out.size() < count and not avail.is_empty():
		var idx: int = rng.randi_range(0, avail.size() - 1)
		out.append(avail[idx])
		avail.remove_at(idx)
	return out


func _find_mergeable_copy(dish_id: String, star: int) -> V2Types.DishInstance:
	if star >= V2Types.MAX_STAR:
		return null
	for inst: V2Types.DishInstance in grid.get_all_items():
		if inst.dish_id == dish_id and inst.star == star:
			return inst
	return null


# --- Customer Bounty Orders (Optional Stage 2-9 Tip Box Challenges) ---

func _roll_bounty_for_stage(p_stage: int) -> V2Types.BountyOrder:
	if p_stage < 2 or p_stage > 9:
		return null
	var kinds: Array[String] = ["fast_clear", "combo_reach", "high_hp", "crit_reach"]
	var pick_kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
	var b := V2Types.BountyOrder.new()
	b.id = "bounty_s%d_%s" % [p_stage, pick_kind]
	b.kind = pick_kind
	match pick_kind:
		"fast_clear":
			var sec_lim: float = 11.5 if p_stage <= 5 else 13.0
			b.title = "闪电上菜"
			b.desc = "%.1f 秒内喂饱本关食客" % sec_lim
			b.target_value = sec_lim
		"combo_reach":
			var c_lim: int = 18 if p_stage <= 5 else 24
			b.title = "行云流水"
			b.desc = "单场累计达成 ≥%d 连击" % c_lim
			b.target_value = float(c_lim)
		"high_hp":
			b.title = "五星口碑"
			b.desc = "保留 ≥70% 口碑值获胜"
			b.target_value = 0.70
		_:
			var cr_lim: int = 5 if p_stage <= 5 else 8
			b.title = "星厨暴击"
			b.desc = "单场触发 ≥%d 次美味暴击" % cr_lim
			b.target_value = float(cr_lim)

	var all_g: Array[String] = catalog.get_all_garnish_ids()
	if not all_g.is_empty() and rng.randf() < 0.60:
		b.reward_kind = "garnish"
		b.reward_garnish_id = all_g[rng.randi_range(0, all_g.size() - 1)]
		b.reward_gold = 0
	else:
		b.reward_kind = "gold"
		b.reward_garnish_id = ""
		b.reward_gold = 3
	b.completed = false
	return b


func _evaluate_bounty(result: V2Types.BattleResult) -> Dictionary:
	if active_bounty == null or result == null:
		return {}
	var b: V2Types.BountyOrder = active_bounty
	var met: bool = false
	if result.won and not b.completed:
		match b.kind:
			"fast_clear":
				met = result.duration <= b.target_value + 0.001
			"combo_reach":
				met = float(result.max_combo) >= b.target_value
			"high_hp":
				var hp_ratio: float = result.chef_hp_left / maxf(1.0, result.chef_max_hp)
				met = hp_ratio >= b.target_value - 0.001
			"crit_reach":
				met = float(result.total_crits) >= b.target_value

	var reward_text: String = ""
	var granted_garnish: String = ""
	var granted_gold: int = 0
	if met:
		b.completed = true
		bounties_completed += 1
		if b.reward_kind == "garnish" and not b.reward_garnish_id.is_empty():
			var got_g: String = grant_garnish_to_pantry(b.reward_garnish_id)
			if not got_g.is_empty():
				granted_garnish = got_g
				var gdef: V2Types.GarnishDef = catalog.get_garnish(got_g)
				reward_text = "小费礼盒：调味瓶【%s】" % (gdef.display_name if gdef != null else got_g)
			else:
				granted_gold = 3
				reward_text = "小费礼盒：+3 金币（调味架满折现）"
		else:
			granted_gold = maxi(1, b.reward_gold)
			gold += granted_gold
			reward_text = "小费礼盒：+%d 金币" % granted_gold
	return {
		"had_bounty": true,
		"title": b.title,
		"desc": b.desc,
		"completed": met,
		"reward_text": reward_text,
		"granted_garnish_id": granted_garnish,
		"granted_gold": granted_gold,
	}
