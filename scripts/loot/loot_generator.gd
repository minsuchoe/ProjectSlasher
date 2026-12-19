class_name LootGenerator
extends RefCounted
## 아이템 생성기: 등급 → 기반 → 옵션 개수 → 옵션·티어·수치 순으로 굴린다 (docs/loot_system.md 3장).

enum DropSource { NORMAL, ELITE, CHEST, BOSS }

## chance: 드롭 확률, count: 드롭 개수, min_rarity: 보장 최저 등급.
const DROP_RULES: Dictionary = {
	DropSource.NORMAL: {"chance": 0.08, "count": 1, "min_rarity": Rarity.Tier.COMMON},
	DropSource.ELITE: {"chance": 0.6, "count": 1, "min_rarity": Rarity.Tier.UNCOMMON},
	DropSource.CHEST: {"chance": 1.0, "count": 2, "min_rarity": Rarity.Tier.UNCOMMON},
	DropSource.BOSS: {"chance": 1.0, "count": 2, "min_rarity": Rarity.Tier.RARE},
}

var table: LootTable = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


## seed_value < 0이면 무작위 시드.
func _init(p_table: LootTable = null, seed_value: int = -1) -> void:
	table = p_table
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


func roll_drops(source: DropSource, item_level: int, magic_find: float = 0.0) -> Array[ItemInstance]:
	var drops: Array[ItemInstance] = []
	var rule: Dictionary = DROP_RULES[source]
	if rng.randf() >= float(rule["chance"]):
		return drops
	for i: int in range(int(rule["count"])):
		var item: ItemInstance = generate(item_level, magic_find, int(rule["min_rarity"]))
		if item != null:
			drops.append(item)
	return drops


## 보상 선택지(n택1)용: 출처의 최저 등급을 보장하고, 가능하면 서로 다른 기반으로 count개를 만든다.
func roll_choices(source: DropSource, count: int, item_level: int, magic_find: float = 0.0) -> Array[ItemInstance]:
	const MAX_ATTEMPTS_PER_ITEM: int = 8
	var choices: Array[ItemInstance] = []
	var used_bases: Array[String] = []
	var min_rarity: int = int(DROP_RULES[source]["min_rarity"])
	for i: int in range(count):
		var item: ItemInstance = null
		for attempt: int in range(MAX_ATTEMPTS_PER_ITEM):
			item = generate(item_level, magic_find, min_rarity)
			if item == null or not used_bases.has(item.base.id):
				break
		if item == null:
			break
		used_bases.append(item.base.id)
		choices.append(item)
	return choices


func generate(item_level: int, magic_find: float = 0.0, min_rarity: int = Rarity.Tier.COMMON, forced_base: ItemBase = null) -> ItemInstance:
	var base: ItemBase = forced_base if forced_base != null else pick_base(item_level)
	if base == null:
		return null

	var item: ItemInstance = ItemInstance.new()
	item.base = base
	item.item_level = maxi(item_level, 1)
	item.rarity = roll_rarity(magic_find, min_rarity) as Rarity.Tier
	_roll_affixes(item)
	return item


func roll_rarity(magic_find: float = 0.0, min_rarity: int = Rarity.Tier.COMMON) -> int:
	return _pick_weighted_index(Rarity.get_weights(magic_find, min_rarity))


func pick_base(item_level: int) -> ItemBase:
	var candidates: Array[ItemBase] = []
	var weights: Array[float] = []
	for base: ItemBase in table.bases:
		if base.min_item_level <= item_level and base.drop_weight > 0:
			candidates.append(base)
			weights.append(float(base.drop_weight))
	var index: int = _pick_weighted_index(weights)
	return null if index < 0 else candidates[index]


func _roll_affixes(item: ItemInstance) -> void:
	var pool: Array[AffixData] = []
	for affix: AffixData in table.affixes:
		if affix.weight > 0 and affix.is_allowed_for(item.base.slot, item.item_level):
			pool.append(affix)

	var count: int = rng.randi_range(Rarity.AFFIX_COUNT_MIN[item.rarity], Rarity.AFFIX_COUNT_MAX[item.rarity])
	while item.affixes.size() < count and not pool.is_empty():
		var weights: Array[float] = []
		for affix: AffixData in pool:
			weights.append(float(affix.weight))
		var picked: AffixData = pool[_pick_weighted_index(weights)]
		var picked_group: String = picked.get_group()
		var remaining: Array[AffixData] = []
		for affix: AffixData in pool:
			if affix.get_group() != picked_group:
				remaining.append(affix)
		pool = remaining

		var tier_index: int = _roll_tier(picked, item)
		item.affixes.append(RolledAffix.new(picked, tier_index, picked.roll_value(tier_index, rng)))


## 사용 가능한 티어 n개 중 높은 티어일수록 드물게 (가중치 n, n-1, …, 1). 전설은 최고 티어 고정.
func _roll_tier(affix: AffixData, item: ItemInstance) -> int:
	var eligible: int = affix.get_eligible_tier_count(item.item_level)
	if item.rarity == Rarity.Tier.LEGENDARY:
		return eligible - 1
	var weights: Array[float] = []
	for i: int in range(eligible):
		weights.append(float(eligible - i))
	return _pick_weighted_index(weights)


func _pick_weighted_index(weights: Array[float]) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += w
	if total <= 0.0:
		return -1
	var roll: float = rng.randf() * total
	for i: int in range(weights.size()):
		roll -= weights[i]
		if roll < 0.0:
			return i
	# 부동소수 오차 대비: 마지막 양수 가중치
	for i: int in range(weights.size() - 1, -1, -1):
		if weights[i] > 0.0:
			return i
	return -1
