class_name LootTable
extends Resource
## 드롭 가능한 아이템 기반과 옵션 전체 목록. 저장 데이터 복원 시 ID 조회에도 쓴다.

@export var bases: Array[ItemBase] = []
@export var affixes: Array[AffixData] = []


func find_base(base_id: String) -> ItemBase:
	for base: ItemBase in bases:
		if base.id == base_id:
			return base
	return null


func find_affix(affix_id: String) -> AffixData:
	for affix: AffixData in affixes:
		if affix.id == affix_id:
			return affix
	return null
