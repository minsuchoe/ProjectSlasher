class_name EquipmentComponent
extends Node
## 장비 슬롯 관리 (무기 2 / 보조 1 / 장신구 4). 활성 무기와 나머지 장착 아이템의 수정자를 StatBlock에 반영한다.
## 비활성 무기 슬롯의 아이템은 스탯에 반영하지 않는다.

signal equipment_changed(equip_slot: int, item: ItemInstance)
signal active_weapon_changed(equip_slot: int)

enum EquipSlot { WEAPON_1, WEAPON_2, OFFHAND, TRINKET_1, TRINKET_2, TRINKET_3, TRINKET_4 }

const SLOT_TYPES: Dictionary = {
	EquipSlot.WEAPON_1: ItemBase.Slot.WEAPON,
	EquipSlot.WEAPON_2: ItemBase.Slot.WEAPON,
	EquipSlot.OFFHAND: ItemBase.Slot.OFFHAND,
	EquipSlot.TRINKET_1: ItemBase.Slot.TRINKET,
	EquipSlot.TRINKET_2: ItemBase.Slot.TRINKET,
	EquipSlot.TRINKET_3: ItemBase.Slot.TRINKET,
	EquipSlot.TRINKET_4: ItemBase.Slot.TRINKET,
}

var stat_block: StatBlock = null
var active_weapon: EquipSlot = EquipSlot.WEAPON_1

var _items: Dictionary = {}
var _applied: Array[ItemInstance] = []


func bind_stat_block(block: StatBlock) -> void:
	if stat_block != null:
		_clear_applied()
	stat_block = block
	_refresh_modifiers()


func can_equip(item: ItemInstance, equip_slot: EquipSlot) -> bool:
	return item != null and item.base != null and int(SLOT_TYPES[equip_slot]) == int(item.base.slot)


func get_item(equip_slot: EquipSlot) -> ItemInstance:
	return _items.get(equip_slot, null) as ItemInstance


func get_active_weapon_item() -> ItemInstance:
	return get_item(active_weapon)


## 장착하고 기존 아이템을 반환한다(없으면 null). 장착 불가면 item을 그대로 돌려준다.
func equip(item: ItemInstance, equip_slot: EquipSlot) -> ItemInstance:
	if not can_equip(item, equip_slot):
		return item
	var previous: ItemInstance = get_item(equip_slot)
	_items[equip_slot] = item
	_refresh_modifiers()
	equipment_changed.emit(equip_slot, item)
	return previous


func unequip(equip_slot: EquipSlot) -> ItemInstance:
	var previous: ItemInstance = get_item(equip_slot)
	if previous == null:
		return null
	_items.erase(equip_slot)
	_refresh_modifiers()
	equipment_changed.emit(equip_slot, null)
	return previous


## 아이템 종류에 맞는 빈 슬롯 (없으면 -1).
func find_free_slot(item: ItemInstance) -> int:
	for equip_slot: int in SLOT_TYPES.keys():
		if can_equip(item, equip_slot as EquipSlot) and get_item(equip_slot as EquipSlot) == null:
			return equip_slot
	return -1


## 주운 아이템이 들어갈 슬롯: 빈 슬롯 우선(무기는 활성 슬롯 먼저),
## 가득 차면 무기 = 활성 무기, 장신구 = 등급·아이템 레벨이 가장 낮은 것.
func get_target_slot(item: ItemInstance) -> EquipSlot:
	match item.base.slot:
		ItemBase.Slot.WEAPON:
			var other: EquipSlot = EquipSlot.WEAPON_2 if active_weapon == EquipSlot.WEAPON_1 else EquipSlot.WEAPON_1
			if get_item(active_weapon) != null and get_item(other) == null:
				return other
			return active_weapon
		ItemBase.Slot.OFFHAND:
			return EquipSlot.OFFHAND
		_:
			var trinket_slots: Array[EquipSlot] = [EquipSlot.TRINKET_1, EquipSlot.TRINKET_2, EquipSlot.TRINKET_3, EquipSlot.TRINKET_4]
			var weakest: EquipSlot = EquipSlot.TRINKET_1
			var weakest_score: int = 1 << 30
			for trinket_slot: EquipSlot in trinket_slots:
				var equipped: ItemInstance = get_item(trinket_slot)
				if equipped == null:
					return trinket_slot
				var score: int = int(equipped.rarity) * 1000 + equipped.item_level
				if score < weakest_score:
					weakest_score = score
					weakest = trinket_slot
			return weakest


func swap_weapons() -> void:
	active_weapon = EquipSlot.WEAPON_2 if active_weapon == EquipSlot.WEAPON_1 else EquipSlot.WEAPON_1
	_refresh_modifiers()
	active_weapon_changed.emit(active_weapon)


func get_all_items() -> Array[ItemInstance]:
	var result: Array[ItemInstance] = []
	for equip_slot: int in SLOT_TYPES.keys():
		var item: ItemInstance = get_item(equip_slot as EquipSlot)
		if item != null:
			result.append(item)
	return result


func _is_slot_active(equip_slot: EquipSlot) -> bool:
	if equip_slot == EquipSlot.WEAPON_1 or equip_slot == EquipSlot.WEAPON_2:
		return equip_slot == active_weapon
	return true


func _refresh_modifiers() -> void:
	if stat_block == null:
		return
	_clear_applied()
	for equip_slot: int in SLOT_TYPES.keys():
		var item: ItemInstance = get_item(equip_slot as EquipSlot)
		if item != null and _is_slot_active(equip_slot as EquipSlot):
			stat_block.add_modifiers(item.get_modifiers())
			_applied.append(item)


func _clear_applied() -> void:
	for item: ItemInstance in _applied:
		stat_block.remove_modifiers_from_source(item)
	_applied.clear()
