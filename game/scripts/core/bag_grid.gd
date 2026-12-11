class_name BagGrid
extends RefCounted

var catalog: ItemCatalog
var cells: Dictionary = {} # Vector2i -> int (V2Types.CellKind, only unlocked cells stored)
var cell_to_uid: Dictionary = {} # Vector2i -> int
var items: Dictionary = {} # uid -> V2Types.DishInstance
var _item_cells: Dictionary = {} # uid -> Array[Vector2i]
var storage: Array[V2Types.DishInstance] = []


func _init(p_catalog: ItemCatalog) -> void:
	catalog = p_catalog
	reset_initial_board(V2Types.CellKind.NORMAL)


func reset_initial_board(starter_special_kind: int = V2Types.CellKind.NORMAL) -> void:
	cells.clear()
	cell_to_uid.clear()
	items.clear()
	_item_cells.clear()
	storage.clear()
	# 6x5 bag: initial central 3x3 unlocked at x in 1..3, y in 1..3
	for y: int in range(1, 4):
		for x: int in range(1, 4):
			cells[Vector2i(x, y)] = V2Types.CellKind.NORMAL
	# Upgrade 2 center cells to the Chef's signature pouch kind
	if starter_special_kind != V2Types.CellKind.NORMAL and starter_special_kind != V2Types.CellKind.LOCKED:
		cells[Vector2i(1, 2)] = starter_special_kind
		cells[Vector2i(2, 2)] = starter_special_kind


func is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < V2Types.GRID_COLS and pos.y >= 0 and pos.y < V2Types.GRID_ROWS


func is_unlocked(pos: Vector2i) -> bool:
	return cells.has(pos)


func get_cell_kind(pos: Vector2i) -> int:
	if cells.has(pos):
		return int(cells[pos])
	return V2Types.CellKind.LOCKED


func get_unlocked_count() -> int:
	return cells.size()


func get_locked_count() -> int:
	return (V2Types.GRID_COLS * V2Types.GRID_ROWS) - cells.size()


# --- Pouch Expansion ---

func get_pouch_cells_for(pouch: V2Types.PouchDef, pos: Vector2i, rotation: int) -> Array[Vector2i]:
	if pouch == null:
		return []
	var offsets: Array[Vector2i] = V2Types.rotate_shape(pouch.shape_kind, rotation)
	var out: Array[Vector2i] = []
	for off: Vector2i in offsets:
		out.append(pos + off)
	return out


func can_place_pouch(pouch: V2Types.PouchDef, pos: Vector2i, rotation: int) -> bool:
	if pouch == null:
		return false
	var target_cells: Array[Vector2i] = get_pouch_cells_for(pouch, pos, rotation)
	if target_cells.is_empty():
		return false
	var touches_unlocked: bool = false
	for c: Vector2i in target_cells:
		if not is_in_bounds(c) or is_unlocked(c):
			return false
		for d: Vector2i in V2Types.ORTHO_DIRS:
			if is_unlocked(c + d):
				touches_unlocked = true
	return touches_unlocked


func place_pouch(pouch: V2Types.PouchDef, pos: Vector2i, rotation: int) -> bool:
	var rot: int = posmod(rotation, 4)
	if not can_place_pouch(pouch, pos, rot):
		return false
	var target_cells: Array[Vector2i] = get_pouch_cells_for(pouch, pos, rot)
	for c: Vector2i in target_cells:
		cells[c] = pouch.cell_kind
	return true


func find_auto_pouch_placement(pouch: V2Types.PouchDef) -> Dictionary:
	if pouch == null:
		return {}
	var best_pos := Vector2i(-1, -1)
	var best_rot: int = 0
	var best_score: float = 99999.0
	for rot: int in range(4):
		for y: int in range(V2Types.GRID_ROWS):
			for x: int in range(V2Types.GRID_COLS):
				var pos := Vector2i(x, y)
				if can_place_pouch(pouch, pos, rot):
					var pcells: Array[Vector2i] = get_pouch_cells_for(pouch, pos, rot)
					var dist_sum: float = 0.0
					for c: Vector2i in pcells:
						var dx: float = float(c.x) - 2.5
						var dy: float = float(c.y) - 2.0
						dist_sum += dx * dx + dy * dy
					if dist_sum < best_score:
						best_score = dist_sum
						best_pos = pos
						best_rot = rot
	if best_pos.x < 0:
		return {}
	return {"pos": best_pos, "rot": best_rot}


# --- Dish Placement, Rotation & Merging ---

func get_occupied_cells_for(dish_id: String, pos: Vector2i, rotation: int) -> Array[Vector2i]:
	var def: V2Types.DishDef = catalog.get_dish(dish_id)
	if def == null:
		return []
	var offsets: Array[Vector2i] = V2Types.rotate_shape(def.shape_kind, rotation)
	var out: Array[Vector2i] = []
	for off: Vector2i in offsets:
		out.append(pos + off)
	return out


func get_item_cells(inst: V2Types.DishInstance) -> Array[Vector2i]:
	if inst == null or inst.grid_pos.x < 0:
		return []
	if _item_cells.has(inst.uid):
		return _item_cells[inst.uid] as Array[Vector2i]
	return get_occupied_cells_for(inst.dish_id, inst.grid_pos, inst.rotation)


func count_item_cell_kind(inst: V2Types.DishInstance, kind: int) -> int:
	var count: int = 0
	for c: Vector2i in get_item_cells(inst):
		if get_cell_kind(c) == kind:
			count += 1
	return count


func can_place(inst: V2Types.DishInstance, pos: Vector2i, rotation: int, ignore_uid: int = -1) -> bool:
	if inst == null:
		return false
	var target_cells: Array[Vector2i] = get_occupied_cells_for(inst.dish_id, pos, rotation)
	if target_cells.is_empty():
		return false
	for c: Vector2i in target_cells:
		if not is_in_bounds(c) or not is_unlocked(c):
			return false
		if cell_to_uid.has(c):
			var occ: int = int(cell_to_uid[c])
			if occ != ignore_uid and occ != inst.uid:
				return false
	return true


func can_merge_at(inst: V2Types.DishInstance, pos: Vector2i) -> V2Types.DishInstance:
	if inst == null or inst.star >= V2Types.MAX_STAR:
		return null
	var target: V2Types.DishInstance = get_item_at(pos)
	if target == null or target.uid == inst.uid:
		return null
	if target.dish_id == inst.dish_id and target.star == inst.star and target.star < V2Types.MAX_STAR:
		return target
	return null


func place_item(inst: V2Types.DishInstance, pos: Vector2i, rotation: int) -> bool:
	if inst == null:
		return false
	var rot: int = posmod(rotation, 4)
	if not can_place(inst, pos, rot, inst.uid):
		return false
	if items.has(inst.uid):
		_clear_item_cells(inst.uid)
	_remove_from_storage_internal(inst.uid)

	inst.grid_pos = pos
	inst.rotation = rot
	items[inst.uid] = inst
	var occ: Array[Vector2i] = get_occupied_cells_for(inst.dish_id, pos, rot)
	_item_cells[inst.uid] = occ
	for c: Vector2i in occ:
		cell_to_uid[c] = inst.uid
	return true


func try_place_auto(inst: V2Types.DishInstance) -> bool:
	if inst == null:
		return false
	for rot: int in range(4):
		for y: int in range(V2Types.GRID_ROWS):
			for x: int in range(V2Types.GRID_COLS):
				var pos := Vector2i(x, y)
				if can_place(inst, pos, rot, inst.uid):
					return place_item(inst, pos, rot)
	return false


func _sim_can_place(dish_id: String, pos: Vector2i, rot: int, sim_occ: Dictionary) -> bool:
	var occ_cells: Array[Vector2i] = get_occupied_cells_for(dish_id, pos, rot)
	if occ_cells.is_empty():
		return false
	for c: Vector2i in occ_cells:
		if not is_in_bounds(c) or not is_unlocked(c) or sim_occ.has(c):
			return false
	return true


func plan_swap_place(inst: V2Types.DishInstance, pos: Vector2i, rotation: int) -> Dictionary:
	if inst == null:
		return {"ok": false}
	var rot: int = posmod(rotation, 4)
	var target_cells: Array[Vector2i] = get_occupied_cells_for(inst.dish_id, pos, rot)
	if target_cells.is_empty():
		return {"ok": false}
	var overlapped_uids: Array[int] = []
	for c: Vector2i in target_cells:
		if not is_in_bounds(c) or not is_unlocked(c):
			return {"ok": false}
		if cell_to_uid.has(c):
			var occ_uid: int = int(cell_to_uid[c])
			if occ_uid != inst.uid and not overlapped_uids.has(occ_uid):
				overlapped_uids.append(occ_uid)
	if overlapped_uids.is_empty():
		return {"ok": true, "is_swap": false, "pos": pos, "rot": rot, "displaced": [], "overlapped_uids": []}

	var from_board: bool = items.has(inst.uid)
	var from_storage: bool = false
	for st: V2Types.DishInstance in storage:
		if st.uid == inst.uid:
			from_storage = true
			break
	var orig_pos: Vector2i = inst.grid_pos if from_board else Vector2i(-1, -1)

	# Simulate board occupancy after lifting inst & all overlapped dishes and placing inst at target
	var sim_occ: Dictionary = cell_to_uid.duplicate()
	if from_board:
		for oc: Vector2i in get_item_cells(inst):
			sim_occ.erase(oc)
	var overlapped_items: Array[V2Types.DishInstance] = []
	for ouid: int in overlapped_uids:
		if not items.has(ouid):
			return {"ok": false}
		var oinst: V2Types.DishInstance = items[ouid] as V2Types.DishInstance
		overlapped_items.append(oinst)
		for oc2: Vector2i in get_item_cells(oinst):
			sim_occ.erase(oc2)
	for tc: Vector2i in target_cells:
		sim_occ[tc] = inst.uid

	var avail_storage: int = maxi(0, V2Types.STORAGE_CAPACITY - storage.size()) + (1 if from_storage else 0)
	var moves: Array[Dictionary] = []

	for b: V2Types.DishInstance in overlapped_items:
		# When dragging from Storage onto a single board dish, swapping the board dish into Storage is intuitive & seamless
		if from_storage and overlapped_items.size() == 1 and avail_storage > 0:
			avail_storage -= 1
			moves.append({"inst": b, "to_storage": true, "pos": Vector2i(-1, -1), "rot": b.rotation})
			continue

		var found: bool = false
		var found_pos: Vector2i = Vector2i(-1, -1)
		var found_rot: int = b.rotation
		# STRICTLY preserve b.rotation — never silently flip horizontal <-> vertical during swap!
		var rots_try: Array[int] = [b.rotation]

		# 1. Prefer inst's original position and its immediate neighborhood (for crisp 1-for-1 visual swap)
		if from_board and orig_pos.x >= 0:
			var local_offsets: Array[Vector2i] = [
				Vector2i(0, 0),
				Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
				Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
			]
			for off: Vector2i in local_offsets:
				var cand: Vector2i = orig_pos + off
				for r_try: int in rots_try:
					if _sim_can_place(b.dish_id, cand, r_try, sim_occ):
						found = true
						found_pos = cand
						found_rot = r_try
						break
				if found:
					break

		# 2. Fallback: nearest open slot on board (sorted by distance to orig_pos or b's old pos)
		if not found:
			var ref_p: Vector2i = orig_pos if (from_board and orig_pos.x >= 0) else b.grid_pos
			var best_dist: int = 9999
			for y: int in range(V2Types.GRID_ROWS):
				for x: int in range(V2Types.GRID_COLS):
					var cand2 := Vector2i(x, y)
					var dist: int = absi(cand2.x - ref_p.x) + absi(cand2.y - ref_p.y)
					if dist >= best_dist:
						continue
					for r_try2: int in rots_try:
						if _sim_can_place(b.dish_id, cand2, r_try2, sim_occ):
							found = true
							found_pos = cand2
							found_rot = r_try2
							best_dist = dist
							break

		if found:
			for bc: Vector2i in get_occupied_cells_for(b.dish_id, found_pos, found_rot):
				sim_occ[bc] = b.uid
			moves.append({"inst": b, "to_storage": false, "pos": found_pos, "rot": found_rot})
		elif avail_storage > 0:
			avail_storage -= 1
			moves.append({"inst": b, "to_storage": true, "pos": Vector2i(-1, -1), "rot": b.rotation})
		else:
			return {"ok": false}

	return {
		"ok": true,
		"is_swap": true,
		"pos": pos,
		"rot": rot,
		"displaced": moves,
		"overlapped_uids": overlapped_uids,
	}


func execute_swap_place(inst: V2Types.DishInstance, pos: Vector2i, rotation: int) -> Dictionary:
	var plan: Dictionary = plan_swap_place(inst, pos, rotation)
	if not bool(plan.get("ok", false)):
		return plan
	var rot: int = int(plan.get("rot", posmod(rotation, 4)))
	if not bool(plan.get("is_swap", false)):
		var placed_ok: bool = place_item(inst, pos, rot)
		plan["ok"] = placed_ok
		return plan

	var moves: Array = plan.get("displaced", []) as Array
	# Lift inst & all displaced items first so placements cannot collide with old footprints
	remove_anywhere(inst.uid)
	for m_v: Variant in moves:
		var m: Dictionary = m_v as Dictionary
		var b: V2Types.DishInstance = m["inst"] as V2Types.DishInstance
		remove_anywhere(b.uid)

	place_item(inst, pos, rot)
	for m_v2: Variant in moves:
		var m2: Dictionary = m_v2 as Dictionary
		var b2: V2Types.DishInstance = m2["inst"] as V2Types.DishInstance
		if bool(m2.get("to_storage", false)):
			b2.grid_pos = Vector2i(-1, -1)
			storage.append(b2)
		else:
			place_item(b2, m2["pos"] as Vector2i, int(m2["rot"]))
	return plan


func rotate_placed_item(uid: int) -> bool:
	if not items.has(uid):
		return false
	var inst: V2Types.DishInstance = items[uid] as V2Types.DishInstance
	var new_rot: int = posmod(inst.rotation + 1, 4)
	var nudges: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(-1, 0),
		Vector2i(0, -1),
		Vector2i(1, 0),
		Vector2i(0, 1),
	]
	for n: Vector2i in nudges:
		var cand: Vector2i = inst.grid_pos + n
		if can_place(inst, cand, new_rot, inst.uid):
			return place_item(inst, cand, new_rot)
	return false


func merge_items(source: V2Types.DishInstance, target: V2Types.DishInstance) -> bool:
	if source == null or target == null or source.uid == target.uid:
		return false
	if source.dish_id != target.dish_id or source.star != target.star:
		return false
	if target.star >= V2Types.MAX_STAR:
		return false
	remove_anywhere(source.uid)
	target.star += 1
	target.perm_dmg_bonus += source.perm_dmg_bonus
	if target.paid_cost > 0 and source.paid_cost > 0:
		target.paid_cost = target.paid_cost + source.paid_cost
	else:
		target.paid_cost = -1
	# Inherit distinct garnishes from merged copy up to MAX_GARNISHES_PER_DISH
	for gid: String in source.garnishes:
		if target.garnishes.size() >= V2Types.MAX_GARNISHES_PER_DISH:
			break
		if not target.garnishes.has(gid):
			target.garnishes.append(gid)
	if target.garnishes.has("garnish_aroma") and target.extra_star_offsets.is_empty():
		for ex_off: Vector2i in source.extra_star_offsets:
			if not target.extra_star_offsets.has(ex_off):
				target.extra_star_offsets.append(ex_off)
	return true


func remove_from_board(uid: int) -> V2Types.DishInstance:
	if not items.has(uid):
		return null
	var inst: V2Types.DishInstance = items[uid] as V2Types.DishInstance
	_clear_item_cells(uid)
	items.erase(uid)
	inst.grid_pos = Vector2i(-1, -1)
	return inst


func move_to_storage(inst: V2Types.DishInstance) -> bool:
	if inst == null:
		return false
	for existing: V2Types.DishInstance in storage:
		if existing.uid == inst.uid:
			return true
	if storage.size() >= V2Types.STORAGE_CAPACITY:
		return false
	if items.has(inst.uid):
		remove_from_board(inst.uid)
	inst.grid_pos = Vector2i(-1, -1)
	storage.append(inst)
	return true


func remove_anywhere(uid: int) -> V2Types.DishInstance:
	var b: V2Types.DishInstance = remove_from_board(uid)
	if b != null:
		return b
	return _remove_from_storage_internal(uid)


func get_item_at(pos: Vector2i) -> V2Types.DishInstance:
	if not cell_to_uid.has(pos):
		return null
	var uid: int = int(cell_to_uid[pos])
	if items.has(uid):
		return items[uid] as V2Types.DishInstance
	return null


func get_item_by_uid(uid: int) -> V2Types.DishInstance:
	if items.has(uid):
		return items[uid] as V2Types.DishInstance
	for s: V2Types.DishInstance in storage:
		if s.uid == uid:
			return s
	return null


func get_all_board_items() -> Array[V2Types.DishInstance]:
	var arr: Array[V2Types.DishInstance] = []
	for key: Variant in items.keys():
		arr.append(items[key] as V2Types.DishInstance)
	arr.sort_custom(_sort_items)
	return arr


func get_all_items() -> Array[V2Types.DishInstance]:
	var arr: Array[V2Types.DishInstance] = get_all_board_items()
	for s: V2Types.DishInstance in storage:
		arr.append(s)
	return arr


# --- Star-Slot Synergy & Wok-Hei Relay Graph ---

func get_effective_star_offsets(inst: V2Types.DishInstance) -> Array[Vector2i]:
	if inst == null or catalog == null:
		return []
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null:
		return []
	var out: Array[Vector2i] = def.star_offsets.duplicate()
	for ex: Vector2i in inst.extra_star_offsets:
		if not out.has(ex):
			out.append(ex)
	return out


func get_star_cells(inst: V2Types.DishInstance) -> Array[Vector2i]:
	if inst == null or inst.grid_pos.x < 0:
		return []
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null:
		return []
	var eff_offsets: Array[Vector2i] = get_effective_star_offsets(inst)
	if eff_offsets.is_empty():
		return []
	var rotated: Array[Vector2i] = V2Types.rotate_star_offsets(eff_offsets, def.shape_kind, inst.rotation)
	var out: Array[Vector2i] = []
	for off: Vector2i in rotated:
		var world_c: Vector2i = inst.grid_pos + off
		if is_in_bounds(world_c):
			out.append(world_c)
	return out


func get_relay_cells(inst: V2Types.DishInstance) -> Array[Vector2i]:
	if inst == null or inst.grid_pos.x < 0 or catalog == null:
		return []
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null or def.relay_offsets.is_empty() or def.relay_cd_boost <= 0.0:
		return []
	var rotated: Array[Vector2i] = V2Types.rotate_star_offsets(def.relay_offsets, def.shape_kind, inst.rotation)
	var out: Array[Vector2i] = []
	for off: Vector2i in rotated:
		var world_c: Vector2i = inst.grid_pos + off
		if is_in_bounds(world_c):
			out.append(world_c)
	return out


func get_relay_targets(inst: V2Types.DishInstance) -> Array[V2Types.DishInstance]:
	if inst == null or inst.grid_pos.x < 0:
		return []
	var found: Dictionary = {}
	for rc: Vector2i in get_relay_cells(inst):
		var nb: V2Types.DishInstance = get_item_at(rc)
		if nb != null and nb.uid != inst.uid:
			found[nb.uid] = nb
	var out: Array[V2Types.DishInstance] = []
	for key: Variant in found.keys():
		out.append(found[key] as V2Types.DishInstance)
	out.sort_custom(_sort_items)
	return out


func get_all_relay_links() -> Array[Dictionary]:
	var links: Array[Dictionary] = []
	for inst: V2Types.DishInstance in get_all_board_items():
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
		if def == null or def.relay_offsets.is_empty() or def.relay_cd_boost <= 0.0:
			continue
		for tgt: V2Types.DishInstance in get_relay_targets(inst):
			links.append({
				"source_uid": inst.uid,
				"target_uid": tgt.uid,
				"boost": def.relay_cd_boost,
			})
	return links


# --- Dish Garnishes (Zero-Slot Flavor Enchantments) ---

func can_apply_garnish(inst: V2Types.DishInstance, garnish_id: String) -> bool:
	if inst == null or catalog == null:
		return false
	if catalog.get_garnish(garnish_id) == null:
		return false
	if inst.garnishes.size() >= V2Types.MAX_GARNISHES_PER_DISH:
		return false
	if inst.garnishes.has(garnish_id):
		return false
	return true


func _weld_extra_star_offset(inst: V2Types.DishInstance, rng: RandomNumberGenerator = null) -> bool:
	if inst == null or catalog == null:
		return false
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null:
		return false
	var base_cells: Array[Vector2i] = V2Types.shape_base_cells(def.shape_kind)
	var existing: Array[Vector2i] = get_effective_star_offsets(inst)
	var candidates: Array[Vector2i] = []
	for bc: Vector2i in base_cells:
		for d: Vector2i in V2Types.ORTHO_DIRS:
			var cand: Vector2i = bc + d
			if not base_cells.has(cand) and not existing.has(cand) and not candidates.has(cand):
				candidates.append(cand)
	if candidates.is_empty():
		return false
	var idx: int = rng.randi_range(0, candidates.size() - 1) if rng != null else 0
	inst.extra_star_offsets.append(candidates[idx])
	return true


func apply_garnish_to_dish(inst: V2Types.DishInstance, garnish_id: String, rng: RandomNumberGenerator = null) -> bool:
	if not can_apply_garnish(inst, garnish_id):
		return false
	inst.garnishes.append(garnish_id)
	if garnish_id == "garnish_aroma":
		_weld_extra_star_offset(inst, rng)
	return true


# --- Course Menu Synergies (5 Board-Wide Set Bonuses) ---

func compute_course_synergies() -> Array[Dictionary]:
	var board_items: Array[V2Types.DishInstance] = get_all_board_items()
	var cnt_bakery: int = 0
	var cnt_dessert: int = 0
	var cnt_spice: int = 0
	var cnt_fortune: int = 0
	var occupied_cells: int = 0

	for inst: V2Types.DishInstance in board_items:
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
		if def == null:
			continue
		match def.archetype:
			V2Types.Archetype.BAKERY:
				cnt_bakery += 1
			V2Types.Archetype.DESSERT:
				cnt_dessert += 1
			V2Types.Archetype.SPICE:
				cnt_spice += 1
			V2Types.Archetype.FORTUNE:
				cnt_fortune += 1
		occupied_cells += get_item_cells(inst).size()

	var distinct_arch: int = (1 if cnt_bakery > 0 else 0) + (1 if cnt_dessert > 0 else 0) + (1 if cnt_spice > 0 else 0) + (1 if cnt_fortune > 0 else 0)
	var dish_count: int = board_items.size()
	var chef_select_ok: bool = (dish_count >= 1 and dish_count <= 5 and occupied_cells >= 14)

	var out: Array[Dictionary] = []
	var rows: Array[Array] = [
		["course_bakery", cnt_bakery >= 4, cnt_bakery, 4, "%d/4" % cnt_bakery],
		["course_dessert", cnt_dessert >= 4, cnt_dessert, 4, "%d/4" % cnt_dessert],
		["course_spice", cnt_spice >= 4, cnt_spice, 4, "%d/4" % cnt_spice],
		["course_feast", distinct_arch >= 4, distinct_arch, 4, "%d/4系" % distinct_arch],
		["course_chef_select", chef_select_ok, occupied_cells, 14, "%d菜·%d/14格" % [dish_count, occupied_cells]],
	]
	for r: Array in rows:
		var sid: String = str(r[0])
		out.append({
			"id": sid,
			"def": catalog.get_course_synergy(sid) if catalog != null else null,
			"active": bool(r[1]),
			"progress": int(r[2]),
			"target": int(r[3]),
			"status_text": str(r[4]),
		})
	return out


func get_active_synergy_ids() -> Array[String]:
	var ids: Array[String] = []
	for s: Dictionary in compute_course_synergies():
		if bool(s.get("active", false)):
			ids.append(str(s.get("id", "")))
	return ids


func get_star_targets(inst: V2Types.DishInstance) -> Array[V2Types.DishInstance]:
	if inst == null or inst.grid_pos.x < 0:
		return []
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null:
		return []
	var found: Dictionary = {}
	for sc: Vector2i in get_star_cells(inst):
		var nb: V2Types.DishInstance = get_item_at(sc)
		if nb == null or nb.uid == inst.uid:
			continue
		if def.star_target_archetype >= 0:
			var nb_def: V2Types.DishDef = catalog.get_dish(nb.dish_id)
			if nb_def == null or nb_def.archetype != def.star_target_archetype:
				continue
		found[nb.uid] = nb
	var out: Array[V2Types.DishInstance] = []
	for key: Variant in found.keys():
		out.append(found[key] as V2Types.DishInstance)
	out.sort_custom(_sort_items)
	return out


func get_orthogonal_neighbors(inst: V2Types.DishInstance) -> Array[V2Types.DishInstance]:
	var found: Dictionary = {}
	for c: Vector2i in get_item_cells(inst):
		for d: Vector2i in V2Types.ORTHO_DIRS:
			var nb: V2Types.DishInstance = get_item_at(c + d)
			if nb != null and nb.uid != inst.uid:
				found[nb.uid] = nb
	var out: Array[V2Types.DishInstance] = []
	for key: Variant in found.keys():
		out.append(found[key] as V2Types.DishInstance)
	out.sort_custom(_sort_items)
	return out


# --- Cross-Recipe Fusion Detection & Execution ---

func detect_fusion_links() -> Array[V2Types.FusionLink]:
	var links: Array[V2Types.FusionLink] = []
	var used_uids: Dictionary = {}
	var board_items: Array[V2Types.DishInstance] = get_all_board_items()
	for a: V2Types.DishInstance in board_items:
		if used_uids.has(a.uid):
			continue
		var neighbors: Array[V2Types.DishInstance] = get_orthogonal_neighbors(a)
		for b: V2Types.DishInstance in neighbors:
			if b.uid <= a.uid or used_uids.has(b.uid):
				continue
			var rec: V2Types.FusionRecipe = catalog.find_recipe_for_pair(a.dish_id, b.dish_id)
			if rec != null:
				var lk := V2Types.FusionLink.new()
				lk.recipe = rec
				lk.uid_a = a.uid
				lk.uid_b = b.uid
				links.append(lk)
				used_uids[a.uid] = true
				used_uids[b.uid] = true
				break
	return links


func execute_fusion_link(link: V2Types.FusionLink, new_uid: int) -> V2Types.DishInstance:
	if link == null or link.recipe == null:
		return null
	var a: V2Types.DishInstance = get_item_by_uid(link.uid_a)
	var b: V2Types.DishInstance = get_item_by_uid(link.uid_b)
	if a == null or b == null:
		return null
	var pos_a: Vector2i = a.grid_pos
	var pos_b: Vector2i = b.grid_pos
	var rot_a: int = a.rotation
	var fused_star: int = maxi(a.star, b.star)
	var fused_perm: float = a.perm_dmg_bonus + b.perm_dmg_bonus
	var inherited_garnishes: Array[String] = []
	for g_a: String in a.garnishes:
		if inherited_garnishes.size() < V2Types.MAX_GARNISHES_PER_DISH and not inherited_garnishes.has(g_a):
			inherited_garnishes.append(g_a)
	for g_b: String in b.garnishes:
		if inherited_garnishes.size() < V2Types.MAX_GARNISHES_PER_DISH and not inherited_garnishes.has(g_b):
			inherited_garnishes.append(g_b)

	remove_anywhere(a.uid)
	remove_anywhere(b.uid)

	var fused := V2Types.DishInstance.new()
	fused.uid = new_uid
	fused.dish_id = link.recipe.result_dish_id
	fused.star = fused_star
	fused.rotation = rot_a
	fused.perm_dmg_bonus = fused_perm
	fused.garnishes = inherited_garnishes
	if fused.garnishes.has("garnish_aroma"):
		_weld_extra_star_offset(fused, null)

	# Prefer placing onto the exact freed cells of ingredients A or B
	var anchors: Array[Vector2i] = [pos_a, pos_b]
	for anc: Vector2i in anchors:
		if anc.x < 0:
			continue
		for r_off: int in range(4):
			var r: int = posmod(rot_a + r_off, 4)
			if can_place(fused, anc, r, fused.uid):
				place_item(fused, anc, r)
				return fused

	if try_place_auto(fused):
		return fused
	# Fallback to storage if board is somehow tight
	storage.append(fused)
	return fused


func has_storage_overflow() -> bool:
	return storage.size() > V2Types.STORAGE_CAPACITY


func upgrade_random_normal_cells(count: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var normals: Array[Vector2i] = []
	for k: Variant in cells.keys():
		if int(cells[k]) == V2Types.CellKind.NORMAL:
			normals.append(k as Vector2i)
	var upgraded: Array[Vector2i] = []
	var kinds: Array[int] = [V2Types.CellKind.HASTE, V2Types.CellKind.SWEET, V2Types.CellKind.FORTUNE, V2Types.CellKind.SPICE_GRILL]
	while upgraded.size() < count and not normals.is_empty():
		var idx: int = rng.randi_range(0, normals.size() - 1) if rng != null else 0
		var pos: Vector2i = normals[idx]
		normals.remove_at(idx)
		var new_kind: int = kinds[rng.randi_range(0, kinds.size() - 1)] if rng != null else V2Types.CellKind.HASTE
		cells[pos] = new_kind
		upgraded.append(pos)
	return upgraded


func compute_dish_live_stats(
	inst: V2Types.DishInstance,
	relics: Array[String],
	held_gold: int,
	chef: V2Types.ChefDef
) -> Dictionary:
	if inst == null or catalog == null:
		return {}
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null:
		return {}
	var on_board: bool = (inst.grid_pos.x >= 0 and items.has(inst.uid))
	var scale: float = inst.star_scale()
	var incoming_haste: float = 0.0
	var incoming_dmg: float = 0.0
	var incoming_spice: int = 0
	var buff_sources: Array[String] = []
	var star_targets: Array[V2Types.DishInstance] = []

	if on_board:
		star_targets = get_star_targets(inst)
		for other: V2Types.DishInstance in get_all_board_items():
			if other.uid == inst.uid:
				continue
			var odef: V2Types.DishDef = catalog.get_dish(other.dish_id)
			if odef == null:
				continue
			var o_targets: Array[V2Types.DishInstance] = get_star_targets(other)
			var hits_self: bool = false
			for t: V2Types.DishInstance in o_targets:
				if t.uid == inst.uid:
					hits_self = true
					break
			if hits_self:
				var oscale: float = other.star_scale()
				if odef.star_haste_to_neighbors > 0.0:
					incoming_haste += odef.star_haste_to_neighbors
					buff_sources.append("%s (+%d%%速)" % [odef.display_name, int(roundf(odef.star_haste_to_neighbors * 100.0))])
				if odef.star_dmg_to_neighbors > 0.0:
					var d_add: float = odef.star_dmg_to_neighbors * oscale
					incoming_dmg += d_add
					buff_sources.append("%s (+%.0f伤)" % [odef.display_name, d_add])
				if odef.star_spice_to_neighbors > 0:
					incoming_spice += odef.star_spice_to_neighbors
					buff_sources.append("%s (+%d辛香)" % [odef.display_name, odef.star_spice_to_neighbors])

	var haste_cells: int = count_item_cell_kind(inst, V2Types.CellKind.HASTE) if on_board else 0
	var sweet_cells: int = count_item_cell_kind(inst, V2Types.CellKind.SWEET) if on_board else 0
	var fort_cells: int = count_item_cell_kind(inst, V2Types.CellKind.FORTUNE) if on_board else 0
	var spice_cells: int = count_item_cell_kind(inst, V2Types.CellKind.SPICE_GRILL) if on_board else 0

	var cell_haste: float = minf(0.30, float(haste_cells) * 0.15)
	if cell_haste > 0.001:
		buff_sources.append("疾风烤盘 (+%d%%速)" % int(roundf(cell_haste * 100.0)))
	if sweet_cells > 0:
		buff_sources.append("糖霜托盘 (开战+%d盾)" % (sweet_cells * 6))
	if fort_cells > 0:
		buff_sources.append("聚宝木盒 (战后+%d金)" % fort_cells)
	if spice_cells > 0:
		incoming_spice += spice_cells
		buff_sources.append("猛火铁板 (+%d辛香)" % spice_cells)

	var garnish_haste: float = 0.0
	var garnish_dmg: float = 0.0
	var garnish_shield: float = 0.0
	for gid: String in inst.garnishes:
		var gdef: V2Types.GarnishDef = catalog.get_garnish(gid)
		if gdef != null:
			buff_sources.append("附魔·%s" % gdef.display_name)
		match gid:
			"garnish_pepper":
				garnish_haste += 0.14
				garnish_dmg += 4.0 * scale
			"garnish_chili":
				incoming_spice += 2
			"garnish_honey":
				garnish_shield += 6.0 * scale
			"garnish_aroma":
				var has_innate_star: bool = (
					def.star_haste_to_neighbors > 0.0
					or def.star_dmg_to_neighbors > 0.0
					or def.star_spice_to_neighbors > 0
					or def.star_self_dmg_per_filled > 0.0
					or def.star_self_haste_per_filled > 0.0
					or def.star_neighbor_perm_growth > 0.0
				)
				if not has_innate_star and star_targets.size() > 0:
					garnish_haste += float(star_targets.size()) * 0.10
					garnish_dmg += float(star_targets.size()) * 3.0 * scale

	var self_star_haste: float = float(star_targets.size()) * def.star_self_haste_per_filled
	var self_star_dmg: float = float(star_targets.size()) * def.star_self_dmg_per_filled * scale
	var relic_haste: float = 0.14 if relics.has("turbo_oven") else 0.0
	var total_haste: float = cell_haste + incoming_haste + self_star_haste + relic_haste + garnish_haste

	var base_cd: float = maxf(0.65, def.cooldown)
	var eff_cd: float = base_cd / maxf(0.35, 1.0 + total_haste)

	var fusion_mult: float = 1.25 if (def.is_fusion and relics.has("fusion_catalyst")) else 1.0
	var chef_mult: float = 1.0
	if chef != null and chef.id == "afu":
		chef_mult += minf(0.48, float(int(maxi(0, held_gold) / 8)) * 0.08)
	var syn_mult: float = 1.0
	if on_board and get_item_cells(inst).size() >= 2 and get_active_synergy_ids().has("course_chef_select"):
		syn_mult = 1.28
		buff_sources.append("主厨精选 (+28%伤/+20%暴)")

	var base_dmg: float = def.base_damage * scale
	var flat_bonus: float = inst.perm_dmg_bonus + incoming_dmg + self_star_dmg + garnish_dmg
	var eff_total_dmg: float = (base_dmg + flat_bonus) * fusion_mult * chef_mult * syn_mult
	var hits: int = maxi(1, def.hit_count)
	var eff_shield: float = (def.shield_gain * scale * fusion_mult + garnish_shield) * (1.25 if relics.has("sweet_fortress") else 1.0)
	var relay_targets: Array[V2Types.DishInstance] = get_relay_targets(inst) if on_board else []

	return {
		"on_board": on_board,
		"base_cd": base_cd,
		"eff_cd": eff_cd,
		"total_haste_pct": int(roundf(total_haste * 100.0)),
		"base_dmg": base_dmg,
		"eff_total_dmg": eff_total_dmg,
		"eff_per_hit": eff_total_dmg / float(hits),
		"hits": hits,
		"perm_dmg_bonus": inst.perm_dmg_bonus,
		"eff_shield": eff_shield,
		"extra_spice": incoming_spice,
		"filled_stars": star_targets.size(),
		"total_stars": get_effective_star_offsets(inst).size(),
		"relay_boost_pct": int(roundf(def.relay_cd_boost * 100.0)),
		"relay_targets_count": relay_targets.size(),
		"garnishes": inst.garnishes.duplicate(),
		"buff_sources": buff_sources,
	}


# --- Serialization ---

func to_dict() -> Dictionary:
	var cell_list: Array[Array] = []
	for k: Variant in cells.keys():
		var v: Vector2i = k as Vector2i
		cell_list.append([v.x, v.y, int(cells[k])])
	var board_list: Array[Dictionary] = []
	for inst: V2Types.DishInstance in get_all_board_items():
		board_list.append(inst.to_dict())
	var storage_list: Array[Dictionary] = []
	for inst: V2Types.DishInstance in storage:
		storage_list.append(inst.to_dict())
	return {
		"cells": cell_list,
		"board": board_list,
		"storage": storage_list,
	}


func from_dict(d: Dictionary) -> void:
	cells.clear()
	cell_to_uid.clear()
	items.clear()
	_item_cells.clear()
	storage.clear()

	var raw_cells: Array = d.get("cells", []) as Array
	for entry: Variant in raw_cells:
		var arr: Array = entry as Array
		if arr.size() >= 3:
			cells[Vector2i(int(arr[0]), int(arr[1]))] = int(arr[2])
	if cells.is_empty():
		reset_initial_board(V2Types.CellKind.NORMAL)
		return

	var raw_board: Array = d.get("board", []) as Array
	for item_raw: Variant in raw_board:
		var inst: V2Types.DishInstance = V2Types.DishInstance.from_dict(item_raw as Dictionary)
		place_item(inst, inst.grid_pos, inst.rotation)

	var raw_storage: Array = d.get("storage", []) as Array
	for item_raw: Variant in raw_storage:
		var inst: V2Types.DishInstance = V2Types.DishInstance.from_dict(item_raw as Dictionary)
		inst.grid_pos = Vector2i(-1, -1)
		var dup: bool = false
		for ex: V2Types.DishInstance in storage:
			if ex.uid == inst.uid:
				dup = true
				break
		if not dup:
			storage.append(inst)


func _clear_item_cells(uid: int) -> void:
	if _item_cells.has(uid):
		var cached: Array[Vector2i] = _item_cells[uid] as Array[Vector2i]
		for pos: Vector2i in cached:
			if cell_to_uid.has(pos) and int(cell_to_uid[pos]) == uid:
				cell_to_uid.erase(pos)
		_item_cells.erase(uid)
		return
	var to_erase: Array[Vector2i] = []
	for pos: Variant in cell_to_uid.keys():
		if int(cell_to_uid[pos]) == uid:
			to_erase.append(pos as Vector2i)
	for pos: Vector2i in to_erase:
		cell_to_uid.erase(pos)


func _remove_from_storage_internal(uid: int) -> V2Types.DishInstance:
	for i: int in range(storage.size()):
		if storage[i].uid == uid:
			var removed: V2Types.DishInstance = storage[i]
			storage.remove_at(i)
			return removed
	return null


static func _sort_items(a: V2Types.DishInstance, b: V2Types.DishInstance) -> bool:
	if a.grid_pos.y != b.grid_pos.y:
		return a.grid_pos.y < b.grid_pos.y
	if a.grid_pos.x != b.grid_pos.x:
		return a.grid_pos.x < b.grid_pos.x
	return a.uid < b.uid
