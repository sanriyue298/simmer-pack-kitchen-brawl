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


# --- Star-Slot Synergy Graph ---

func get_star_cells(inst: V2Types.DishInstance) -> Array[Vector2i]:
	if inst == null or inst.grid_pos.x < 0:
		return []
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def == null or def.star_offsets.is_empty():
		return []
	var rotated: Array[Vector2i] = V2Types.rotate_star_offsets(def.star_offsets, def.shape_kind, inst.rotation)
	var out: Array[Vector2i] = []
	for off: Vector2i in rotated:
		var world_c: Vector2i = inst.grid_pos + off
		if is_in_bounds(world_c):
			out.append(world_c)
	return out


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

	remove_anywhere(a.uid)
	remove_anywhere(b.uid)

	var fused := V2Types.DishInstance.new()
	fused.uid = new_uid
	fused.dish_id = link.recipe.result_dish_id
	fused.star = fused_star
	fused.rotation = rot_a
	fused.perm_dmg_bonus = fused_perm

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
		move_to_storage(inst)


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
