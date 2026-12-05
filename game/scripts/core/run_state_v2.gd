class_name RunStateV2
extends RefCounted

enum Phase {
	PREP = 0,
	PLACE_POUCH = 1,
	BATTLE = 2,
	RELIC_SELECT = 3,
	VICTORY = 4,
	GAME_OVER = 5,
}

const SHOP_DISH_SLOTS: int = 4
const SHOP_TOTAL_SLOTS: int = 5 # 4 dishes + 1 pouch slot
const INITIAL_GOLD: int = 12
const BASE_REROLL_COST: int = 2
const INSTANT_FUSE_COST: int = 2

var catalog: ItemCatalog
var grid: BagGrid
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var run_seed: int = 0
var chef_id: String = "bobo"
var stage: int = 1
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
var shop_offers: Array[Dictionary] = []

var battles_won: int = 0
var battles_lost: int = 0
var total_fusions: int = 0
var highest_combo: int = 0
var discovered_fusions: Array[String] = []
var stars_settled_total: int = 0
var victory_recorded: bool = false
var run_recorded: bool = false
var last_battle_result: V2Types.BattleResult = null
var active_battle: BattleSim = null

var _next_uid: int = 1


func _init(p_catalog: ItemCatalog = null) -> void:
	catalog = p_catalog if p_catalog != null else ItemCatalog.new()
	grid = BagGrid.new(catalog)


func start_new_run(p_chef_id: String = "bobo", seed_value: int = 0, p_meta_bonuses: Dictionary = {}) -> void:
	if seed_value == 0:
		rng.randomize()
		run_seed = int(rng.randi())
		rng.seed = run_seed
	else:
		run_seed = seed_value
		rng.seed = run_seed

	meta_bonuses = p_meta_bonuses.duplicate(true)
	var chef: V2Types.ChefDef = catalog.get_chef(p_chef_id)
	var bonus_gold: int = maxi(0, int(meta_bonuses.get("bonus_gold", 0)))
	var reroll_disc: int = maxi(0, int(meta_bonuses.get("reroll_discount", 0)))
	chef_id = chef.id
	stage = 1
	max_hearts = V2Types.MAX_HEARTS
	hearts = max_hearts
	gold = INITIAL_GOLD + chef.bonus_gold + bonus_gold
	reroll_cost = maxi(1, BASE_REROLL_COST - reroll_disc)
	free_reroll_available = (chef_id == "afu")
	endless_mode = false
	phase = Phase.PREP

	relics.clear()
	pending_relic_choices.clear()
	pending_pouch_id = ""
	shop_offers.clear()

	battles_won = 0
	battles_lost = 0
	total_fusions = 0
	highest_combo = 0
	discovered_fusions.clear()
	stars_settled_total = 0
	victory_recorded = false
	run_recorded = false
	last_battle_result = null
	active_battle = null
	_next_uid = 1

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
	return catalog.get_customer_for_stage(stage)


func get_sell_value(inst: V2Types.DishInstance) -> int:
	if inst == null:
		return 0
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null:
		return 1
	return maxi(1, int(floorf(float(def.cost * inst.star) * 0.6)))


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

	# Ensure shop_offers array has SHOP_TOTAL_SLOTS entries
	while shop_offers.size() < SHOP_TOTAL_SLOTS:
		shop_offers.append({"locked": false, "sold": true})

	var pool: Array[V2Types.DishDef] = _build_weighted_dish_pool()
	var sale_bonus: float = maxf(0.0, float(meta_bonuses.get("sale_chance_bonus", 0.0)))
	var sale_chance: float = minf(0.75, (0.30 if relics.has("golden_membership") else 0.15) + sale_bonus)

	for i: int in range(SHOP_DISH_SLOTS):
		var existing: Dictionary = shop_offers[i]
		if bool(existing.get("locked", false)) and not bool(existing.get("sold", false)):
			continue
		if pool.is_empty():
			continue
		var pick: V2Types.DishDef = pool[rng.randi_range(0, pool.size() - 1)]
		var base_c: int = pick.cost
		if relics.has("golden_membership"):
			base_c = maxi(1, base_c - 1)
		var on_sale: bool = rng.randf() < sale_chance
		var final_c: int = maxi(1, int(floorf(float(base_c) * 0.5))) if on_sale else base_c
		shop_offers[i] = {
			"kind": "dish",
			"item_id": pick.id,
			"base_cost": base_c,
			"cost": final_c,
			"on_sale": on_sale,
			"locked": false,
			"sold": false,
		}

	# Slot 4: Dedicated Bag Pouch slot
	var pouch_slot: Dictionary = shop_offers[SHOP_DISH_SLOTS]
	if not (bool(pouch_slot.get("locked", false)) and not bool(pouch_slot.get("sold", false))):
		var pouch_ids: Array[String] = catalog.get_all_pouch_ids()
		var p_pick_id: String = _roll_weighted_pouch_id(pouch_ids)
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
			"sold": grid.get_locked_count() < 2,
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
		return {"kind": "pouch", "pouch_id": item_id}

	# Dish purchase
	var can_storage: bool = grid.storage.size() < V2Types.STORAGE_CAPACITY
	var merge_tgt: V2Types.DishInstance = _find_mergeable_copy(item_id, 1)
	if not can_storage and merge_tgt == null:
		return {}

	gold -= cost
	offer["sold"] = true
	offer["locked"] = false
	shop_offers[offer_index] = offer

	var inst: V2Types.DishInstance = create_dish_instance(item_id, 1)
	if can_storage:
		grid.move_to_storage(inst)
		return {"kind": "dish", "instance": inst, "auto_merged": false}
	grid.merge_items(inst, merge_tgt)
	return {"kind": "dish", "instance": merge_tgt, "auto_merged": true}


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
	var fused: V2Types.DishInstance = grid.execute_fusion_link(links[link_index], _next_uid)
	if fused != null:
		_next_uid += 1
		_record_fusion_discovery(fused.dish_id)
	return fused


# --- Live Battle Lifecycle & 5-Heart Life System ---

func begin_battle() -> BattleSim:
	if phase != Phase.PREP:
		return null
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
		meta_bonuses
	)
	active_battle = sim
	return sim


func resolve_battle_instant() -> Dictionary:
	var sim: BattleSim = begin_battle()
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

	if result.won:
		battles_won += 1
		reward_gold = 7 + mini(5, int(stage / 2)) + interest
		gold += reward_gold

		var cleared_stage: int = stage
		if cleared_stage == V2Types.MAX_STORY_STAGE and not endless_mode:
			phase = Phase.VICTORY
		else:
			stage = cleared_stage + 1
			free_reroll_available = (chef_id == "afu")
			if cleared_stage == 3 or cleared_stage == 6 or cleared_stage == 8 or (cleared_stage > V2Types.MAX_STORY_STAGE and cleared_stage % 3 == 0):
				pending_relic_choices = _roll_relic_choices(3)
			if not pending_relic_choices.is_empty():
				phase = Phase.RELIC_SELECT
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
			reward_gold = 6 + mini(4, int(stage / 2)) + interest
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
	}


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
		"version": 2,
		"run_seed": run_seed,
		"chef_id": chef_id,
		"stage": stage,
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
		"shop_offers": shop_offers.duplicate(true),
		"battles_won": battles_won,
		"battles_lost": battles_lost,
		"total_fusions": total_fusions,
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
	chef_id = str(d.get("chef_id", "bobo"))
	stage = maxi(1, int(d.get("stage", 1)))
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

	shop_offers.clear()
	for o: Variant in (d.get("shop_offers", []) as Array):
		shop_offers.append((o as Dictionary).duplicate(true))

	battles_won = int(d.get("battles_won", 0))
	battles_lost = int(d.get("battles_lost", 0))
	total_fusions = int(d.get("total_fusions", 0))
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

	grid.from_dict(d.get("grid", {}) as Dictionary)
	return true


func _record_fusion_discovery(dish_id: String) -> void:
	total_fusions += 1
	if not discovered_fusions.has(dish_id):
		discovered_fusions.append(dish_id)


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
