extends SceneTree
## 루트(무작위 옵션 장비) 시스템 스모크 테스트 (헤드리스).
## 실행: "$GODOT" --headless --path . --script res://tests/loot_smoke_test.gd

const TABLE_PATH: String = "res://resources/loot/loot_table.tres"
const STASH_TEST_PATH: String = "user://stash_test.json"
const SAMPLE_COUNT: int = 5000

var failures: int = 0
var table: LootTable = null


func _initialize() -> void:
	table = load(TABLE_PATH) as LootTable
	_check(table != null and table.bases.size() == 8 and table.affixes.size() == 18, "루트 테이블 로드 (기반 8, 옵션 18)")
	if table == null:
		_finish()
		return
	_test_stat_block()
	_test_generation_rules()
	_test_item_level_gating()
	_test_magic_find()
	_test_drop_rules()
	_test_serialization()
	_test_equipment()
	_test_stash()
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failure(s))" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   - ", label)
	else:
		failures += 1
		print("  FAIL - ", label)


func _test_stat_block() -> void:
	var block: StatBlock = StatBlock.new()
	var source_a: RefCounted = RefCounted.new()
	var source_b: RefCounted = RefCounted.new()
	block.set_base(StatIds.ATTACK_POWER, 25.0)
	block.add_modifier(StatModifier.new(StatIds.ATTACK_POWER, StatModifier.Type.FLAT, 10.0, source_a))
	block.add_modifier(StatModifier.new(StatIds.ATTACK_POWER, StatModifier.Type.PERCENT, 0.2, source_a))
	block.add_modifier(StatModifier.new(StatIds.ATTACK_POWER, StatModifier.Type.PERCENT, 0.3, source_b))
	_check(is_equal_approx(block.get_stat(StatIds.ATTACK_POWER), 52.5), "StatBlock: (25+10)×(1+0.2+0.3) = 52.5")
	_check(block.remove_modifiers_from_source(source_a) == 2, "StatBlock: 출처별 수정자 제거")
	_check(is_equal_approx(block.get_stat(StatIds.ATTACK_POWER), 32.5), "StatBlock: 제거 후 캐시 갱신 (25×1.3)")
	_check(is_equal_approx(block.get_stat(StatIds.MOVE_SPEED), 380.0), "StatBlock: 기본값 380 이동 속도")


func _test_generation_rules() -> void:
	var gen: LootGenerator = LootGenerator.new(table, 1234)
	var rarity_counts: Array[int] = [0, 0, 0, 0, 0]
	var bad_count: int = 0
	var bad_group: int = 0
	var bad_value: int = 0
	var bad_tier: int = 0
	var legendary_not_top: int = 0
	var item_level: int = 10

	for i: int in range(SAMPLE_COUNT):
		var item: ItemInstance = gen.generate(item_level)
		rarity_counts[item.rarity] += 1
		var n: int = item.affixes.size()
		if n < mini(Rarity.AFFIX_COUNT_MIN[item.rarity], 4) or n > Rarity.AFFIX_COUNT_MAX[item.rarity]:
			bad_count += 1
		var groups: Array[String] = []
		for rolled: RolledAffix in item.affixes:
			var group: String = rolled.affix.get_group()
			if group in groups or not (int(item.base.slot) in rolled.affix.allowed_slots):
				bad_group += 1
			groups.append(group)
			var tier: Vector3 = rolled.affix.tiers[rolled.tier_index]
			if rolled.value < tier.y - 0.0001 or rolled.value > tier.z + 0.0001:
				bad_value += 1
			if int(tier.x) > item.item_level:
				bad_tier += 1
			if item.rarity == Rarity.Tier.LEGENDARY and rolled.tier_index != rolled.affix.get_eligible_tier_count(item_level) - 1:
				legendary_not_top += 1

	print("  info - 등급 분포 (ilvl %d, %d개): %s" % [item_level, SAMPLE_COUNT, str(rarity_counts)])
	var ordered: bool = rarity_counts[0] > rarity_counts[1] and rarity_counts[1] > rarity_counts[2] \
		and rarity_counts[2] > rarity_counts[3] and rarity_counts[3] > rarity_counts[4] and rarity_counts[4] > 0
	_check(ordered, "등급 분포: 일반 > 고급 > 희귀 > 영웅 > 전설 > 0")
	_check(bad_count == 0, "등급별 옵션 개수 범위 준수")
	_check(bad_group == 0, "옵션 그룹 중복 없음 + 슬롯 허용 옵션만")
	_check(bad_value == 0, "옵션 수치가 티어 범위 안")
	_check(bad_tier == 0, "아이템 레벨보다 높은 티어 없음")
	_check(legendary_not_top == 0, "전설은 항상 최고 가용 티어")


func _test_item_level_gating() -> void:
	var gen: LootGenerator = LootGenerator.new(table, 99)
	var high_tier_at_low_level: int = 0
	var amulet_at_low_level: int = 0
	for i: int in range(1000):
		var item: ItemInstance = gen.generate(1, 0.0, Rarity.Tier.EPIC)
		if item.base.id == "amulet":
			amulet_at_low_level += 1
		for rolled: RolledAffix in item.affixes:
			if rolled.tier_index > 0 or rolled.affix.id == "dash_charges":
				high_tier_at_low_level += 1
	_check(high_tier_at_low_level == 0, "ilvl 1: T1 옵션만, 대시 횟수 옵션 없음")
	_check(amulet_at_low_level == 0, "ilvl 1: 최소 레벨 3 기반(목걸이) 미드롭")


func _test_magic_find() -> void:
	var gen_plain: LootGenerator = LootGenerator.new(table, 7)
	var gen_mf: LootGenerator = LootGenerator.new(table, 7)
	var rare_plain: int = 0
	var rare_mf: int = 0
	for i: int in range(SAMPLE_COUNT):
		if gen_plain.roll_rarity(0.0) >= Rarity.Tier.RARE:
			rare_plain += 1
		if gen_mf.roll_rarity(1.0) >= Rarity.Tier.RARE:
			rare_mf += 1
	print("  info - 희귀 이상: 발견 0%% = %d, 발견 100%% = %d" % [rare_plain, rare_mf])
	_check(rare_mf > rare_plain * 1.5, "아이템 발견 100%: 희귀 이상 비율 1.5배 이상")


func _test_drop_rules() -> void:
	var gen: LootGenerator = LootGenerator.new(table, 42)
	var boss_ok: bool = true
	for i: int in range(200):
		var drops: Array[ItemInstance] = gen.roll_drops(LootGenerator.DropSource.BOSS, 5)
		if drops.size() != 2:
			boss_ok = false
		for item: ItemInstance in drops:
			if item.rarity < Rarity.Tier.RARE:
				boss_ok = false
	_check(boss_ok, "보스 드롭: 항상 2개, 희귀 이상")

	var normal_drops: int = 0
	for i: int in range(SAMPLE_COUNT):
		normal_drops += gen.roll_drops(LootGenerator.DropSource.NORMAL, 5).size()
	var rate: float = float(normal_drops) / float(SAMPLE_COUNT)
	_check(rate > 0.05 and rate < 0.11, "일반 적 드롭률 약 8%% (실측 %.1f%%)" % (rate * 100.0))


func _test_serialization() -> void:
	var gen: LootGenerator = LootGenerator.new(table, 2024)
	var item: ItemInstance = gen.generate(12, 0.0, Rarity.Tier.LEGENDARY)
	var json_text: String = JSON.stringify(item.to_dict())
	var restored: ItemInstance = ItemInstance.from_dict(JSON.parse_string(json_text) as Dictionary, table)
	var same: bool = restored != null and restored.base == item.base and restored.rarity == item.rarity \
		and restored.item_level == item.item_level and restored.affixes.size() == item.affixes.size()
	if same:
		for i: int in range(item.affixes.size()):
			if restored.affixes[i].affix != item.affixes[i].affix or not is_equal_approx(restored.affixes[i].value, item.affixes[i].value):
				same = false
	_check(same, "JSON 저장 → 복원 일치")
	for line: String in item.get_tooltip_lines():
		print("  info - ", line)


func _test_equipment() -> void:
	var block: StatBlock = StatBlock.new()
	var equipment: EquipmentComponent = EquipmentComponent.new()
	equipment.bind_stat_block(block)
	var sword: ItemInstance = _make_plain_item("sword")
	var greatsword: ItemInstance = _make_plain_item("greatsword")
	var ring: ItemInstance = _make_plain_item("ring")

	_check(equipment.equip(ring, EquipmentComponent.EquipSlot.WEAPON_1) == ring, "장착 불가 슬롯이면 아이템 그대로 반환")
	equipment.equip(sword, EquipmentComponent.EquipSlot.WEAPON_1)
	equipment.equip(greatsword, EquipmentComponent.EquipSlot.WEAPON_2)
	_check(is_equal_approx(block.get_stat(StatIds.ATTACK_POWER), 25.0), "활성 무기(한손검)만 반영: 공격력 25")
	equipment.swap_weapons()
	_check(is_equal_approx(block.get_stat(StatIds.ATTACK_POWER), 40.0), "무기 교체 후 대검 반영: 공격력 40")
	var replaced: ItemInstance = equipment.equip(sword, EquipmentComponent.EquipSlot.WEAPON_2)
	_check(replaced == greatsword, "같은 슬롯 장착 시 기존 아이템 반환")
	equipment.unequip(EquipmentComponent.EquipSlot.WEAPON_2)
	equipment.unequip(EquipmentComponent.EquipSlot.WEAPON_1)
	_check(block.get_modifier_count() == 0, "전부 해제 시 수정자 0개")
	equipment.free()


## 옵션 없는 일반 등급 아이템 (ilvl 1).
func _make_plain_item(base_id: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new()
	item.base = table.find_base(base_id)
	return item


func _test_stash() -> void:
	var gen: LootGenerator = LootGenerator.new(table, 77)
	var stash: ItemStash = ItemStash.new()
	for i: int in range(ItemStash.CAPACITY):
		stash.add(gen.generate(6))
	_check(stash.is_full() and not stash.add(gen.generate(6)), "보관함 용량 %d 제한" % ItemStash.CAPACITY)
	_check(stash.save_to_file(STASH_TEST_PATH) == OK, "보관함 저장")
	var loaded: ItemStash = ItemStash.new()
	_check(loaded.load_from_file(table, STASH_TEST_PATH) == OK and loaded.items.size() == ItemStash.CAPACITY, "보관함 불러오기")
	_check(ItemStash.get_carry_out_limit(false) == 1 and ItemStash.get_carry_out_limit(true) == 2, "반출 한도: 사망 1 / 클리어 2")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STASH_TEST_PATH))
