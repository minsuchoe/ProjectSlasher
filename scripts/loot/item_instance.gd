class_name ItemInstance
extends RefCounted
## 드롭된 실제 아이템 1개: 기반 + 등급 + 아이템 레벨 + 굴려진 옵션.

const SAVE_VERSION: int = 1

var base: ItemBase = null
var rarity: Rarity.Tier = Rarity.Tier.COMMON
var item_level: int = 1
var affixes: Array[RolledAffix] = []


func get_display_name() -> String:
	return "%s %s" % [Rarity.get_tier_name(rarity), base.item_name]


func get_slot() -> ItemBase.Slot:
	return base.slot


## 이 아이템이 장착되었을 때 붙일 수정자 (source = 이 아이템).
func get_modifiers() -> Array[StatModifier]:
	var mods: Array[StatModifier] = []
	for stat: String in base.implicit_flat.keys():
		mods.append(StatModifier.new(stat, StatModifier.Type.FLAT, base.get_implicit_value(stat, item_level), self))
	for rolled: RolledAffix in affixes:
		mods.append(StatModifier.new(rolled.affix.stat, rolled.affix.mod_type, rolled.value, self))
	return mods


func get_tooltip_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append(get_display_name())
	lines.append("%s · 아이템 레벨 %d" % [ItemBase.SLOT_NAMES[base.slot], item_level])
	for stat: String in base.implicit_flat.keys():
		lines.append(StatIds.format_flat(stat, base.get_implicit_value(stat, item_level)))
	for rolled: RolledAffix in affixes:
		lines.append("  %s  (T%d, %d%%)" % [rolled.get_text(), rolled.tier_index + 1, roundi(rolled.get_roll_quality() * 100.0)])
	return lines


## old_item(장착 중) 대신 new_item을 장착할 때의 변화량 (스탯·수정자 종류별 합의 차이).
## 반환: [{"text": String, "delta": float}, ...] — 변화 없는 항목은 제외.
static func compare(new_item: ItemInstance, old_item: ItemInstance) -> Array[Dictionary]:
	var totals: Dictionary = {}
	var order: Array[String] = []
	_accumulate(totals, order, new_item, 1.0)
	if old_item != null:
		_accumulate(totals, order, old_item, -1.0)

	var result: Array[Dictionary] = []
	for key: String in order:
		var delta: float = float(totals[key])
		if absf(delta) < 0.0001:
			continue
		var parts: PackedStringArray = key.split("|")
		var mod_type: StatModifier.Type = int(parts[1]) as StatModifier.Type
		result.append({"text": StatIds.format_delta(parts[0], mod_type, delta), "delta": delta})
	return result


static func _accumulate(totals: Dictionary, order: Array[String], item: ItemInstance, sign_value: float) -> void:
	for mod: StatModifier in item.get_modifiers():
		var key: String = "%s|%d" % [mod.stat, int(mod.type)]
		if not totals.has(key):
			totals[key] = 0.0
			order.append(key)
		totals[key] = float(totals[key]) + mod.value * sign_value


func to_dict() -> Dictionary:
	var affix_list: Array[Dictionary] = []
	for rolled: RolledAffix in affixes:
		affix_list.append({"id": rolled.affix.id, "tier": rolled.tier_index, "value": rolled.value})
	return {
		"v": SAVE_VERSION,
		"base": base.id,
		"rarity": int(rarity),
		"ilvl": item_level,
		"affixes": affix_list,
	}


## 저장 데이터 복원. 테이블에서 사라진 기반이면 null, 사라진 옵션은 건너뛴다.
static func from_dict(data: Dictionary, table: LootTable) -> ItemInstance:
	var found_base: ItemBase = table.find_base(String(data.get("base", "")))
	if found_base == null:
		return null

	var item: ItemInstance = ItemInstance.new()
	item.base = found_base
	item.rarity = clampi(int(data.get("rarity", 0)), 0, Rarity.NAMES.size() - 1) as Rarity.Tier
	item.item_level = maxi(int(data.get("ilvl", 1)), 1)

	var affix_list: Array = data.get("affixes", []) as Array
	for entry: Variant in affix_list:
		if not (entry is Dictionary):
			continue
		var entry_dict: Dictionary = entry as Dictionary
		var affix: AffixData = table.find_affix(String(entry_dict.get("id", "")))
		if affix == null or affix.tiers.is_empty():
			continue
		var tier_index: int = clampi(int(entry_dict.get("tier", 0)), 0, affix.tiers.size() - 1)
		item.affixes.append(RolledAffix.new(affix, tier_index, float(entry_dict.get("value", 0.0))))
	return item
