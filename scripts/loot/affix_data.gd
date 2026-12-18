class_name AffixData
extends Resource
## 무작위 부가 옵션 정의. 티어가 높을수록 요구 아이템 레벨과 수치 범위가 올라간다.

@export var id: String = ""
@export var stat: String = ""
@export var mod_type: StatModifier.Type = StatModifier.Type.FLAT
## 붙을 수 있는 ItemBase.Slot 값 목록.
@export var allowed_slots: Array[int] = []
## 같은 그룹 옵션은 한 아이템에 하나만 붙는다. 비우면 id를 그룹으로 쓴다.
@export var group: String = ""
@export var weight: int = 100
## 티어 목록 (요구 레벨 오름차순). x = 최소 아이템 레벨, y = 최솟값, z = 최댓값.
@export var tiers: Array[Vector3] = []
## 굴림 단위 (1 = 정수, 0.01 = 1%p).
@export var value_step: float = 1.0
## 표시 배율 (비율 옵션은 100).
@export var display_scale: float = 1.0
## %s 자리에 수치가 들어간다. 예: "공격력 +%s%%"
@export var display_format: String = "%s"


func get_group() -> String:
	return id if group.is_empty() else group


## 해당 아이템 레벨에서 사용 가능한 티어 개수 (앞에서부터).
func get_eligible_tier_count(item_level: int) -> int:
	var count: int = 0
	for tier: Vector3 in tiers:
		if int(tier.x) <= item_level:
			count += 1
	return count


func is_allowed_for(slot: int, item_level: int) -> bool:
	return slot in allowed_slots and get_eligible_tier_count(item_level) > 0


func roll_value(tier_index: int, rng: RandomNumberGenerator) -> float:
	var tier: Vector3 = tiers[tier_index]
	var steps: int = maxi(roundi((tier.z - tier.y) / value_step), 0)
	return snappedf(tier.y + float(rng.randi_range(0, steps)) * value_step, value_step)


## 0.0(최저 굴림) ~ 1.0(최고 굴림).
func get_roll_quality(tier_index: int, value: float) -> float:
	var tier: Vector3 = tiers[tier_index]
	if is_equal_approx(tier.y, tier.z):
		return 1.0
	return clampf((value - tier.y) / (tier.z - tier.y), 0.0, 1.0)


func format_value(value: float) -> String:
	return display_format % format_number(value * display_scale)


## 소수점 둘째 자리까지, 불필요한 0 제거 (14.0 → "14", 3.50 → "3.5").
static func format_number(number: float) -> String:
	var snapped_number: float = snappedf(number, 0.01)
	if is_equal_approx(snapped_number, roundf(snapped_number)):
		return str(roundi(snapped_number))
	return String.num(snapped_number, 2)
